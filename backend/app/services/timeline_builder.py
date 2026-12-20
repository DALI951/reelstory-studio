"""Audio-first timeline calculator that compiles synthesized WAV clips into `render_manifest.json`."""

from __future__ import annotations

import json
import random
import shutil
import subprocess
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from app.models.schema import (
    CharacterSpec,
    ChatTheme,
    MessageItem,
    RenderManifest,
    SfxCue,
)

INITIAL_LEAD_SEC = 0.40
MESSAGE_GAP_SEC = 0.35
TRAILING_PAD_SEC = 0.65


@dataclass(frozen=True)
class SynthesizedLine:
    character_id: str
    side: str
    text: str
    audio_path: Path


def probe_media_duration_sec(media_path: Path) -> float:
    """Measure exact media duration in seconds using `ffprobe`, falling back to `wave` for WAVs."""
    ffprobe_bin = shutil.which("ffprobe")
    if ffprobe_bin and media_path.exists():
        cmd = [
            ffprobe_bin,
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(media_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode == 0 and proc.stdout.strip():
            try:
                val = float(proc.stdout.strip())
                if val > 0:
                    return round(val, 4)
            except ValueError:
                pass

    if media_path.suffix.lower() == ".wav" and media_path.exists():
        with wave.open(str(media_path), "rb") as wf:
            frames = wf.getnframes()
            rate = wf.getframerate()
            if rate > 0 and frames > 0:
                return round(frames / float(rate), 4)

    raise RuntimeError(f"Could not determine exact audio/media duration for {media_path}")


def pick_parkour_background(
    parkour_dir: Path,
    *,
    requested_filename: Optional[str] = None,
    total_duration_sec: float = 10.0,
    rng: Optional[random.Random] = None,
) -> tuple[Path, float]:
    """Select a 9:16 parkour background video and safe random `background_start_sec`."""
    rng = rng or random.Random()
    if requested_filename:
        candidate = Path(requested_filename)
        if not candidate.is_absolute():
            candidate = parkour_dir / requested_filename
        if candidate.exists():
            return candidate.resolve(), _safe_start_offset(candidate, total_duration_sec, rng)

    mp4s = sorted(
        p for p in parkour_dir.glob("*.mp4") if p.is_file()
    )
    if not mp4s:
        # Return deterministic placeholder path if no MP4 exists yet (unit tests / skip_render)
        return (parkour_dir / "dummy_parkour.mp4").resolve(), 0.0

    chosen = rng.choice(mp4s).resolve()
    return chosen, _safe_start_offset(chosen, total_duration_sec, rng)


def _safe_start_offset(video_path: Path, total_duration_sec: float, rng: random.Random) -> float:
    try:
        clip_dur = probe_media_duration_sec(video_path)
    except Exception:
        return 0.0
    headroom = clip_dur - total_duration_sec - 0.5
    if headroom <= 0.5:
        return 0.0
    return round(rng.uniform(0.0, headroom), 2)


def build_render_manifest(
    *,
    job_id: str,
    theme: ChatTheme,
    chat_title: str,
    characters: list[CharacterSpec],
    synthesized_lines: list[SynthesizedLine],
    parkour_dir: Path,
    requested_background: Optional[str] = None,
    stitch_original_reel_path: Optional[Path] = None,
    manifest_output_path: Optional[Path] = None,
    fps: int = 60,
    width: int = 1080,
    height: int = 1920,
    gap_sec: float = MESSAGE_GAP_SEC,
    initial_lead_sec: float = INITIAL_LEAD_SEC,
    trailing_pad_sec: float = TRAILING_PAD_SEC,
    rng: Optional[random.Random] = None,
) -> RenderManifest:
    """Build the exact audio-synced `RenderManifest` from measured `.wav` durations."""
    if not synthesized_lines:
        raise ValueError("Cannot build a render manifest with zero messages.")

    cursor = initial_lead_sec
    messages: list[MessageItem] = []

    for idx, line in enumerate(synthesized_lines, start=1):
        duration = probe_media_duration_sec(line.audio_path)
        sfx: SfxCue = "pop_in" if line.side == "left" else "pop_out"
        messages.append(
            MessageItem(
                id=idx,
                character_id=line.character_id,
                side="right" if line.side == "right" else "left",
                text=line.text,
                audio_path=str(line.audio_path.resolve()),
                start_sec=round(cursor, 3),
                duration_sec=round(duration, 3),
                sfx=sfx,
            )
        )
        cursor += duration + gap_sec

    total_duration_sec = round(cursor - gap_sec + trailing_pad_sec, 3)

    bg_path, bg_start = pick_parkour_background(
        parkour_dir,
        requested_filename=requested_background,
        total_duration_sec=total_duration_sec,
        rng=rng,
    )

    manifest = RenderManifest(
        job_id=job_id,
        theme=theme,
        chat_title=chat_title,
        fps=fps,
        width=width,
        height=height,
        background_video_path=str(bg_path),
        background_start_sec=bg_start,
        stitch_original_reel_path=(
            str(stitch_original_reel_path.resolve()) if stitch_original_reel_path else None
        ),
        total_duration_sec=total_duration_sec,
        characters=characters,
        messages=messages,
    )

    if manifest_output_path is not None:
        manifest_output_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_output_path.write_text(
            json.dumps(manifest.model_dump(mode="json"), indent=2),
            encoding="utf-8",
        )

    return manifest
