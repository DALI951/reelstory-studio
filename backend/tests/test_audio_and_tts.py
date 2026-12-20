"""Unit tests for audio diarization/slicing pipeline and pluggable TTS providers."""

from __future__ import annotations

import wave
from pathlib import Path

import pytest

from app.config import Settings
from app.services.audio_pipeline import (
    build_speaker_segments_from_words,
    extract_speaker_voice_clips,
    parse_offset_seconds,
    select_best_window_for_speaker,
)
from app.services.reel_ingest import (
    build_yt_dlp_strategies,
    detect_video_platform,
    download_reel,
    extract_clean_url,
    validate_reel_url,
)
from app.services.render_runner import build_remotion_command
from app.services.tts import get_tts_provider
from app.services.tts.edge_free import EdgeFreeTTSProvider
from app.services.tts.elevenlabs_clone import ElevenLabsCloneProvider
from app.services.tts.gemini_tts import GeminiTTSProvider
from app.services.tts.mock_ci import MockCITTSProvider
from app.services.tts.qwen3_local import Qwen3LocalTTSProvider


def test_parse_offset_seconds() -> None:
    assert parse_offset_seconds("1.25s") == pytest.approx(1.25)
    assert parse_offset_seconds("450ms") == pytest.approx(0.45)
    assert parse_offset_seconds(3.5) == pytest.approx(3.5)
    assert parse_offset_seconds(None) == 0.0


def test_diarization_word_grouping_and_window_selection() -> None:
    words = [
        {"speaker": "spk_1", "start_offset": "0.2s", "end_offset": "2.5s", "text": "Hello there"},
        {"speaker": "spk_1", "start_offset": "2.7s", "end_offset": "6.8s", "text": "did you hear that"},
        {"speaker": "spk_2", "start_offset": "7.1s", "end_offset": "13.6s", "text": "no I was outside"},
    ]
    segments = build_speaker_segments_from_words(words)
    assert len(segments) == 2
    assert segments[0].speaker == "spk_1"
    assert segments[0].duration_sec == pytest.approx(6.6, abs=0.01)
    assert segments[1].speaker == "spk_2"

    window1 = select_best_window_for_speaker([segments[0]])
    assert window1 is not None
    assert window1[0] == pytest.approx(0.2)
    assert window1[1] == pytest.approx(6.8)


def test_mock_reel_ingest_and_speaker_clip_extraction(test_settings: Settings, tmp_path: Path) -> None:
    ingested = download_reel(
        "https://www.instagram.com/reel/C9ExampleReel123/",
        tmp_path / "ingest",
        mock_mode=True,
    )
    assert ingested.video_path.exists()
    assert ingested.audio_path.exists()

    clips = extract_speaker_voice_clips(ingested.audio_path, tmp_path / "audio", test_settings)
    assert len(clips) == 2
    assert Path(clips[0].clip_path).name == "female_1.wav"
    assert Path(clips[1].clip_path).name == "male_1.wav"
    for clip in clips:
        assert Path(clip.clip_path).exists()
        with wave.open(clip.clip_path, "rb") as wf:
            assert wf.getnframes() > 0


def test_single_speaker_graceful_fallback_without_api_key(tmp_path: Path) -> None:
    non_mock_settings = Settings(
        data_dir=tmp_path / "data",
        parkour_dir=tmp_path / "parkour",
        mock_mode=False,
        gemini_api_key="",
        enable_demucs=False,
    )
    ingested = download_reel(
        "https://www.instagram.com/reel/C9FallbackTest/",
        tmp_path / "ingest",
        mock_mode=True,
    )
    clips = extract_speaker_voice_clips(ingested.audio_path, tmp_path / "audio", non_mock_settings)
    assert len(clips) == 1
    assert clips[0].speaker_label == "spk_1"
    assert Path(clips[0].clip_path).exists()


def test_validate_reel_url_rejects_invalid() -> None:
    with pytest.raises(ValueError, match="Invalid video URL"):
        validate_reel_url("not-a-valid-url")


def test_auto_detect_instagram_tiktok_and_youtube_shorts(tmp_path: Path) -> None:
    # Raw share text with extra captions and trailing punctuation
    ig = extract_clean_url("Watch this!! https://www.instagram.com/reel/C8Test123/?igsh=xyz.")
    tt = extract_clean_url("Check out this TikTok: https://vm.tiktok.com/ZM8AbCdEf/!")
    yt = extract_clean_url("OMG https://youtube.com/shorts/dQw4w9WgXcQ?feature=share)")

    assert ig == "https://www.instagram.com/reel/C8Test123/?igsh=xyz"
    assert tt == "https://vm.tiktok.com/ZM8AbCdEf/"
    assert yt == "https://youtube.com/shorts/dQw4w9WgXcQ?feature=share"

    assert detect_video_platform(ig) == "instagram"
    assert detect_video_platform(tt) == "tiktok"
    assert detect_video_platform("https://www.tiktok.com/@creator/video/739000123456") == "tiktok"
    assert detect_video_platform(yt) == "youtube_shorts"
    assert detect_video_platform("https://youtu.be/dQw4w9WgXcQ") == "youtube_shorts"

    tt_strats = build_yt_dlp_strategies(tt, "tiktok", tmp_path / "out.mp4")
    yt_strats = build_yt_dlp_strategies(yt, "youtube_shorts", tmp_path / "out.mp4")
    assert len(tt_strats) >= 2
    assert len(yt_strats) >= 2
    assert any("player_client=android" in arg for arg in yt_strats[0])

    # Verify mock ingest works seamlessly for TikTok & YouTube Shorts
    tt_ingested = download_reel(tt, tmp_path / "tt", mock_mode=True)
    yt_ingested = download_reel(yt, tmp_path / "yt", mock_mode=True)
    assert tt_ingested.platform == "tiktok"
    assert yt_ingested.platform == "youtube_shorts"


@pytest.mark.asyncio
async def test_mock_ci_tts_generates_valid_playable_wav(tmp_path: Path) -> None:
    provider = MockCITTSProvider()
    out_wav = tmp_path / "speech.wav"
    result = await provider.synthesize(
        text="This is a real WAV audio synthesis test!",
        output_wav_path=out_wav,
        character_id="char_1",
        gender="female",
    )
    assert result == out_wav
    assert out_wav.exists()
    with wave.open(str(out_wav), "rb") as wf:
        assert wf.getnchannels() == 1
        assert wf.getsampwidth() == 2
        assert wf.getframerate() == 24000
        assert wf.getnframes() > 10000


def test_tts_provider_factory_and_voice_assignment(tmp_path: Path) -> None:
    cfg = Settings(
        data_dir=tmp_path / "data",
        parkour_dir=tmp_path / "parkour",
        mock_mode=False,
        gemini_api_key="test-key",
        elevenlabs_api_key="test-key",
    )
    assert isinstance(get_tts_provider("elevenlabs_clone", cfg), ElevenLabsCloneProvider)
    assert isinstance(get_tts_provider("edge_free", cfg), EdgeFreeTTSProvider)
    assert isinstance(get_tts_provider("gemini_tts", cfg), GeminiTTSProvider)
    assert isinstance(get_tts_provider("qwen3_local", cfg), Qwen3LocalTTSProvider)
    assert isinstance(get_tts_provider("mock_ci", cfg), MockCITTSProvider)

    edge = EdgeFreeTTSProvider()
    v1 = edge._pick_voice("char_1", "female", None)
    v2 = edge._pick_voice("char_2", "female", None)
    assert v1 != v2  # Distinct voices for distinct female speakers
    assert edge._pick_voice("char_1", "female", None) == v1  # Stable per character


def test_build_remotion_command_contains_required_flags(tmp_path: Path) -> None:
    cmd = build_remotion_command(
        props_path=tmp_path / "props.json",
        output_mp4=tmp_path / "out.mp4",
        concurrency=2,
    )
    assert "remotion" in cmd
    assert "ChatStoryVideo" in cmd
    assert "--codec=h264" in cmd
    assert "--audio-codec=aac" in cmd
    assert "--concurrency=2" in cmd
