#!/usr/bin/env python3
"""End-to-end CI smoke render: dummy parkour + mock TTS + timeline + Remotion 4 + ffprobe check."""

from __future__ import annotations

import asyncio
import json
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))
sys.path.insert(0, str(REPO_ROOT / "scripts"))

from app.config import Settings  # noqa: E402
from app.models.schema import CharacterSpec  # noqa: E402
from app.services.render_runner import render_video_from_manifest  # noqa: E402
from app.services.story_llm import generate_story_from_prompt  # noqa: E402
from app.services.timeline_builder import SynthesizedLine, build_render_manifest  # noqa: E402
from app.services.tts.mock_ci import MockCITTSProvider  # noqa: E402
from app.models.schema import CharacterInput  # noqa: E402
from generate_dummy_parkour import generate_dummy_parkour  # noqa: E402


async def run_smoke_render(work_root: Path) -> Path:
    parkour_dir = work_root / "parkour"
    parkour_video = parkour_dir / "dummy_parkour.mp4"
    generate_dummy_parkour(parkour_video, duration=15.0, fps=60)

    settings = Settings(
        data_dir=work_root / "data",
        parkour_dir=parkour_dir,
        renderer_dir=REPO_ROOT / "renderer",
        mock_mode=True,
    )
    settings.ensure_directories()

    script = generate_story_from_prompt(
        prompt="My roommate texted me from inside the locked closet.",
        characters=[
            CharacterInput(name="Maya", gender="female", side="left"),
            CharacterInput(name="Alex", gender="male", side="right"),
        ],
        tone="dramatic",
        message_count=3,
        settings=settings,
    )

    tts = MockCITTSProvider()
    tts_dir = work_root / "tts"
    characters = [
        CharacterSpec(id=c.id, name=c.name, gender=c.gender, side=c.side, voice_ref_path=None)
        for c in script.characters
    ]
    char_map = {c.id: c for c in characters}

    synth_lines: list[SynthesizedLine] = []
    for idx, line in enumerate(script.lines, start=1):
        char = char_map[line.character_id]
        wav_path = tts_dir / f"msg_{idx:03d}.wav"
        await tts.synthesize(
            text=line.text,
            output_wav_path=wav_path,
            character_id=char.id,
            gender=char.gender,
        )
        synth_lines.append(
            SynthesizedLine(
                character_id=char.id,
                side=char.side,
                text=line.text,
                audio_path=wav_path,
            )
        )

    manifest_path = work_root / "render_manifest.json"
    manifest = build_render_manifest(
        job_id="smoke_ci_001",
        theme="imessage",
        chat_title=script.chat_title,
        characters=characters,
        synthesized_lines=synth_lines,
        parkour_dir=parkour_dir,
        manifest_output_path=manifest_path,
    )

    out_mp4 = work_root / "smoke_output.mp4"
    render_video_from_manifest(
        manifest=manifest,
        renderer_dir=settings.renderer_dir,
        work_dir=work_root / "render_work",
        final_output_mp4=out_mp4,
        skip_render=False,
    )
    verify_mp4_streams(out_mp4)
    return out_mp4


def verify_mp4_streams(mp4_path: Path) -> None:
    if not mp4_path.exists() or mp4_path.stat().st_size == 0:
        raise RuntimeError(f"Rendered MP4 missing or empty: {mp4_path}")

    ffprobe_bin = shutil.which("ffprobe")
    if not ffprobe_bin:
        raise RuntimeError("ffprobe not found on PATH.")

    cmd = [
        ffprobe_bin,
        "-v",
        "error",
        "-print_format",
        "json",
        "-show_streams",
        "-show_format",
        str(mp4_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"ffprobe failed: {proc.stderr}")

    info = json.loads(proc.stdout)
    streams = info.get("streams", [])
    video_streams = [s for s in streams if s.get("codec_type") == "video"]
    audio_streams = [s for s in streams if s.get("codec_type") == "audio"]

    if not video_streams:
        raise RuntimeError("Smoke render MP4 has no video stream!")
    if not audio_streams:
        raise RuntimeError("Smoke render MP4 has no audio stream!")

    v = video_streams[0]
    width, height = int(v["width"]), int(v["height"])
    if (width, height) != (1080, 1920):
        raise RuntimeError(f"Expected 1080x1920 video, got {width}x{height}")

    duration = float(info.get("format", {}).get("duration", 0.0))
    if duration <= 1.0:
        raise RuntimeError(f"Unexpectedly short smoke render duration: {duration}s")

    print(
        f"SMOKE RENDER PASSED: {mp4_path} | {width}x{height} | "
        f"{duration:.2f}s | video={v.get('codec_name')} | audio={audio_streams[0].get('codec_name')}"
    )


def main() -> int:
    work_root = REPO_ROOT / "backend" / "data" / "ci_smoke"
    if work_root.exists():
        shutil.rmtree(work_root)
    work_root.mkdir(parents=True, exist_ok=True)
    asyncio.run(run_smoke_render(work_root))
    return 0


if __name__ == "__main__":
    sys.exit(main())
