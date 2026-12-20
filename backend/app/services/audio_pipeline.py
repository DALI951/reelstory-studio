"""Audio isolation and speaker reference extraction pipeline.

Uses `gemini-transcribe-1` (`v1beta`) speaker diarization + word-level timestamps to locate
clean 5-10s vocal segments per speaker, then slices them with FFmpeg. Optionally runs Demucs
vocal separation when `ENABLE_DEMUCS=true` and `requirements-gpu.txt` is installed.
"""

from __future__ import annotations

import logging
import re
import shutil
import subprocess
import wave
from pathlib import Path
from typing import Any, Iterable

from app.config import Settings
from app.models.schema import CharacterGender, ExtractedSpeakerClip, SpeakerSegment

logger = logging.getLogger(__name__)

MIN_CLIP_SEC = 5.0
MAX_CLIP_SEC = 10.0


def parse_offset_seconds(raw: Any) -> float:
    """Parse Gemini WordInfo offset strings like '1.25s', '450ms', or numeric seconds."""
    if raw is None:
        return 0.0
    if isinstance(raw, (int, float)):
        return max(0.0, float(raw))
    text = str(raw).strip().lower()
    if not text:
        return 0.0
    if text.endswith("ms"):
        return max(0.0, float(text[:-2]) / 1000.0)
    if text.endswith("s"):
        return max(0.0, float(text[:-1]))
    match = re.match(r"^(\d+(?:\.\d+)?)$", text)
    if match:
        return max(0.0, float(match.group(1)))
    return 0.0


def build_speaker_segments_from_words(
    words: Iterable[dict[str, Any]],
    max_gap_sec: float = 0.65,
) -> list[SpeakerSegment]:
    """Merge consecutive words belonging to the same speaker into continuous segments."""
    segments: list[SpeakerSegment] = []
    cur_speaker: str | None = None
    cur_start = 0.0
    cur_end = 0.0
    cur_tokens: list[str] = []

    for word in words:
        speaker = str(word.get("speaker") or "spk_1").strip()
        start = parse_offset_seconds(word.get("start_offset"))
        end = parse_offset_seconds(word.get("end_offset"))
        if end <= start:
            end = start + 0.15
        token = str(word.get("text") or "").strip()

        if (
            cur_speaker is None
            or speaker != cur_speaker
            or (start - cur_end) > max_gap_sec
        ):
            if cur_speaker is not None and cur_end > cur_start:
                segments.append(
                    SpeakerSegment(
                        speaker=cur_speaker,
                        start_sec=round(cur_start, 3),
                        end_sec=round(cur_end, 3),
                        text=" ".join(cur_tokens).strip(),
                    )
                )
            cur_speaker = speaker
            cur_start = start
            cur_end = end
            cur_tokens = [token] if token else []
        else:
            cur_end = max(cur_end, end)
            if token:
                cur_tokens.append(token)

    if cur_speaker is not None and cur_end > cur_start:
        segments.append(
            SpeakerSegment(
                speaker=cur_speaker,
                start_sec=round(cur_start, 3),
                end_sec=round(cur_end, 3),
                text=" ".join(cur_tokens).strip(),
            )
        )
    return segments


def select_best_window_for_speaker(
    segments: list[SpeakerSegment],
    *,
    min_sec: float = MIN_CLIP_SEC,
    max_sec: float = MAX_CLIP_SEC,
) -> tuple[float, float] | None:
    """Pick the cleanest 5-10s window for a speaker from their diarized segments."""
    if not segments:
        return None
    # Prefer the longest contiguous segment, clamped to max_sec.
    best = max(segments, key=lambda s: s.duration_sec)
    if best.duration_sec >= min_sec:
        end_sec = min(best.end_sec, best.start_sec + max_sec)
        return (best.start_sec, round(end_sec, 3))
    # Fallback: span earliest-to-latest segment if still reasonable, else longest segment.
    start = best.start_sec
    end = min(best.end_sec, start + max_sec)
    return (start, round(end, 3))


def run_optional_demucs(audio_path: Path, work_dir: Path, settings: Settings) -> Path:
    """Optionally isolate vocals with Demucs when ENABLE_DEMUCS=true and demucs is installed."""
    if not settings.enable_demucs:
        return audio_path

    demucs_bin = shutil.which("demucs")
    if not demucs_bin:
        logger.warning(
            "ENABLE_DEMUCS=true but 'demucs' CLI is not installed (install backend/requirements-gpu.txt). "
            "Continuing with raw extracted WAV."
        )
        return audio_path

    out_dir = work_dir / "demucs_out"
    cmd = [
        demucs_bin,
        "--two-stems=vocals",
        "-n",
        settings.demucs_model,
        "-o",
        str(out_dir),
        str(audio_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        logger.warning("Demucs failed (%s); falling back to original audio.", proc.stderr.strip())
        return audio_path

    vocals_path = out_dir / settings.demucs_model / audio_path.stem / "vocals.wav"
    return vocals_path if vocals_path.exists() else audio_path


def _extract_word_infos_from_interaction(interaction: Any) -> list[dict[str, Any]]:
    """Extract WordInfo dictionaries from a google-genai Interactions response."""
    words: list[dict[str, Any]] = []
    steps = getattr(interaction, "steps", None) or []
    for step in steps:
        if getattr(step, "type", None) != "model_output":
            continue
        for item in getattr(step, "content", None) or []:
            if getattr(item, "type", None) != "text":
                continue
            for ann in getattr(item, "annotations", None) or []:
                if getattr(ann, "type", None) == "word_info":
                    words.append(
                        {
                            "speaker": getattr(ann, "speaker", None) or "spk_1",
                            "start_offset": getattr(ann, "start_offset", None),
                            "end_offset": getattr(ann, "end_offset", None),
                            "text": getattr(ann, "text", None) or "",
                        }
                    )
    return words


def diarize_with_gemini_transcribe(
    audio_path: Path,
    settings: Settings,
) -> list[SpeakerSegment]:
    """Run speaker diarization + word timestamps via Gemini Transcribe 1 (`v1beta`)."""
    if not settings.gemini_api_key:
        logger.info("GEMINI_API_KEY not configured; falling back to single-speaker segment.")
        return []

    from google import genai

    client = genai.Client(
        api_key=settings.gemini_api_key,
        http_options={"api_version": "v1beta"},
    )
    uploaded = client.files.upload(file=str(audio_path))
    try:
        interaction = client.interactions.create(
            model=settings.gemini_transcribe_model,
            input=[
                {
                    "type": "audio",
                    "uri": uploaded.uri,
                    "mime_type": uploaded.mime_type or "audio/wav",
                }
            ],
            generation_config={
                "transcription_config": {
                    "mode": {
                        "type": "verbatim",
                        "diarization_mode": "speaker",
                        "timestamp_granularities": ["word"],
                    }
                }
            },
        )
    finally:
        try:
            client.files.delete(name=uploaded.name)
        except Exception:
            pass

    words = _extract_word_infos_from_words_or_interaction(interaction)
    return build_speaker_segments_from_words(words)


def _extract_word_infos_from_words_or_interaction(interaction: Any) -> list[dict[str, Any]]:
    return _extract_word_infos_from_interaction(interaction)


def _wav_duration_python(audio_path: Path) -> float:
    try:
        with wave.open(str(audio_path), "rb") as wf:
            frames = wf.getnframes()
            rate = wf.getframerate()
            return frames / float(rate) if rate > 0 else 0.0
    except Exception:
        return 0.0


def slice_wav_segment(
    source_wav: Path,
    output_wav: Path,
    start_sec: float,
    end_sec: float,
) -> Path:
    """Slice a speaker reference clip [start_sec, end_sec] using FFmpeg, or pure-Python wave fallback."""
    output_wav.parent.mkdir(parents=True, exist_ok=True)
    duration = max(0.5, end_sec - start_sec)

    ffmpeg_bin = shutil.which("ffmpeg")
    if ffmpeg_bin:
        cmd = [
            ffmpeg_bin,
            "-y",
            "-ss",
            f"{start_sec:.3f}",
            "-i",
            str(source_wav),
            "-t",
            f"{duration:.3f}",
            "-ac",
            "1",
            "-ar",
            "24000",
            "-c:a",
            "pcm_s16le",
            str(output_wav),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode == 0 and output_wav.exists():
            return output_wav
        logger.warning("FFmpeg slice failed (%s); falling back to pure-Python wave slice.", proc.stderr)

    # Pure-Python wave slicing fallback (also enables local unit tests without FFmpeg)
    with wave.open(str(source_wav), "rb") as src:
        params = src.getparams()
        start_frame = max(0, int(start_sec * params.framerate))
        frame_count = max(1, int(duration * params.framerate))
        src.setpos(min(start_frame, max(0, params.nframes - 1)))
        raw_frames = src.readframes(frame_count)

    with wave.open(str(output_wav), "wb") as dst:
        dst.setparams(params)
        dst.writeframes(raw_frames)
    return output_wav


def extract_speaker_voice_clips(
    audio_path: Path,
    work_dir: Path,
    settings: Settings,
) -> list[ExtractedSpeakerClip]:
    """Isolate vocals (optional) and slice clean 5-10s reference `.wav` clips per detected speaker."""
    clips_dir = work_dir / "speaker_refs"
    clips_dir.mkdir(parents=True, exist_ok=True)

    clean_audio = run_optional_demucs(audio_path, work_dir, settings)
    total_dur = _wav_duration_python(clean_audio) or 8.0

    if settings.mock_mode:
        half = max(1.0, min(total_dur / 2.0, 4.0))
        segments = [
            SpeakerSegment(speaker="spk_1", start_sec=0.0, end_sec=half, text="Mock speaker one."),
            SpeakerSegment(
                speaker="spk_2",
                start_sec=half,
                end_sec=min(total_dur, half * 2.0),
                text="Mock speaker two.",
            ),
        ]
    else:
        try:
            segments = diarize_with_gemini_transcribe(clean_audio, settings)
        except Exception as exc:
            logger.warning("Gemini diarization failed (%s); using single-speaker fallback.", exc)
            segments = []

    by_speaker: dict[str, list[SpeakerSegment]] = {}
    for seg in segments:
        by_speaker.setdefault(seg.speaker, []).append(seg)

    # Graceful fallback when only 0 or 1 speaker is detected
    if not by_speaker:
        end_sec = min(total_dur, MAX_CLIP_SEC)
        clip_path = slice_wav_segment(clean_audio, clips_dir / "female_1.wav", 0.0, max(1.0, end_sec))
        return [
            ExtractedSpeakerClip(
                speaker_label="spk_1",
                gender_hint="female",
                clip_path=str(clip_path.resolve()),
                start_sec=0.0,
                end_sec=round(max(1.0, end_sec), 3),
                duration_sec=round(max(1.0, end_sec), 3),
            )
        ]

    # Stable gender-labeled filenames (`female_1.wav`, `male_1.wav`, `speaker_3.wav`, ...)
    default_genders: list[tuple[CharacterGender, str]] = [
        ("female", "female_1.wav"),
        ("male", "male_1.wav"),
    ]
    extracted: list[ExtractedSpeakerClip] = []

    for idx, (speaker_label, spk_segments) in enumerate(by_speaker.items()):
        window = select_best_window_for_speaker(spk_segments)
        if window is None:
            continue
        start_sec, end_sec = window
        if idx < len(default_genders):
            gender_hint, filename = default_genders[idx]
        else:
            gender_hint, filename = "neutral", f"speaker_{idx + 1}.wav"

        out_path = slice_wav_segment(clean_audio, clips_dir / filename, start_sec, end_sec)
        extracted.append(
            ExtractedSpeakerClip(
                speaker_label=speaker_label,
                gender_hint=gender_hint,
                clip_path=str(out_path.resolve()),
                start_sec=round(start_sec, 3),
                end_sec=round(end_sec, 3),
                duration_sec=round(max(0.1, end_sec - start_sec), 3),
            )
        )

    return extracted
