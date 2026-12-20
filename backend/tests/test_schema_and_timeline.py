"""Unit tests for the exact render_manifest.json contract and audio-first timeline builder."""

from __future__ import annotations

import json
import random
from pathlib import Path

import pytest

from app.models.schema import CharacterSpec, RenderManifest
from app.services.timeline_builder import (
    INITIAL_LEAD_SEC,
    MESSAGE_GAP_SEC,
    TRAILING_PAD_SEC,
    SynthesizedLine,
    build_render_manifest,
    probe_media_duration_sec,
)
from app.services.tts.mock_ci import MockCITTSProvider


@pytest.mark.asyncio
async def test_audio_first_timeline_and_exact_manifest_contract(tmp_path: Path) -> None:
    tts = MockCITTSProvider()
    parkour_dir = tmp_path / "parkour"
    parkour_dir.mkdir()
    dummy_bg = parkour_dir / "minecraft_01.mp4"
    dummy_bg.write_bytes(b"fake-mp4")

    wav1 = await tts.synthesize(
        text="Wait... did you just hear that upstairs?",
        output_wav_path=tmp_path / "msg_001.wav",
        character_id="char_1",
        gender="female",
    )
    wav2 = await tts.synthesize(
        text="I am literally at the grocery store right now.",
        output_wav_path=tmp_path / "msg_002.wav",
        character_id="char_2",
        gender="male",
    )

    dur1 = probe_media_duration_sec(wav1)
    dur2 = probe_media_duration_sec(wav2)
    assert dur1 > 0.5
    assert dur2 > 0.5

    manifest_file = tmp_path / "render_manifest.json"
    manifest = build_render_manifest(
        job_id="job_001",
        theme="imessage",
        chat_title="Maya",
        characters=[
            CharacterSpec(
                id="char_1",
                name="Maya",
                gender="female",
                side="left",
                voice_ref_path=str(tmp_path / "female_1.wav"),
            ),
            CharacterSpec(
                id="char_2",
                name="Alex",
                gender="male",
                side="right",
                voice_ref_path=str(tmp_path / "male_1.wav"),
            ),
        ],
        synthesized_lines=[
            SynthesizedLine(
                character_id="char_1",
                side="left",
                text="Wait... did you just hear that upstairs?",
                audio_path=wav1,
            ),
            SynthesizedLine(
                character_id="char_2",
                side="right",
                text="I am literally at the grocery store right now.",
                audio_path=wav2,
            ),
        ],
        parkour_dir=parkour_dir,
        manifest_output_path=manifest_file,
        rng=random.Random(42),
    )

    assert manifest_file.exists()
    raw = json.loads(manifest_file.read_text(encoding="utf-8"))

    # Verify exact top-level keys of the Core Data Contract
    expected_keys = {
        "job_id",
        "theme",
        "chat_title",
        "fps",
        "width",
        "height",
        "background_video_path",
        "background_start_sec",
        "stitch_original_reel_path",
        "total_duration_sec",
        "characters",
        "messages",
    }
    assert set(raw.keys()) == expected_keys
    assert raw["fps"] == 60
    assert raw["width"] == 1080
    assert raw["height"] == 1920
    assert raw["stitch_original_reel_path"] is None

    # Verify exact audio-first timing math with 0.35s gap
    msg1, msg2 = manifest.messages
    assert msg1.start_sec == pytest.approx(INITIAL_LEAD_SEC, abs=1e-3)
    assert msg1.duration_sec == pytest.approx(dur1, abs=1e-3)
    assert msg1.sfx == "pop_in"

    expected_msg2_start = INITIAL_LEAD_SEC + dur1 + MESSAGE_GAP_SEC
    assert msg2.start_sec == pytest.approx(expected_msg2_start, abs=1e-3)
    assert msg2.duration_sec == pytest.approx(dur2, abs=1e-3)
    assert msg2.sfx == "pop_out"

    expected_total = expected_msg2_start + dur2 + TRAILING_PAD_SEC
    assert manifest.total_duration_sec == pytest.approx(expected_total, abs=1e-2)

    # Re-validate JSON roundtrip
    reloaded = RenderManifest.model_validate(raw)
    assert reloaded.job_id == "job_001"
    assert len(reloaded.characters) == 2
    assert len(reloaded.messages) == 2


def test_timeline_rejects_empty_messages(tmp_path: Path) -> None:
    with pytest.raises(ValueError, match="zero messages"):
        build_render_manifest(
            job_id="empty_job",
            theme="whatsapp",
            chat_title="Empty",
            characters=[],
            synthesized_lines=[],
            parkour_dir=tmp_path,
        )
