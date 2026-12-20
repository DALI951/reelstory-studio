#!/usr/bin/env python3
"""Generate a synthetic 1080x1920 @ 60fps Minecraft-inspired placeholder parkour MP4 using FFmpeg."""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


def generate_dummy_parkour(output_path: Path, duration: float = 15.0, fps: int = 60) -> Path:
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError(
            "ffmpeg was not found on PATH. Install FFmpeg to generate placeholder parkour footage."
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)

    # Rich animated gradient + moving test pattern grid at 1080x1920 @ 60fps, silent stereo audio
    video_filter = (
        f"testsrc2=size=1080x1920:rate={fps}:duration={duration},"
        "hue=H=2*PI*t/15,"
        "eq=contrast=1.08:brightness=-0.04:saturation=1.25,"
        "format=yuv420p"
    )

    cmd = [
        ffmpeg_bin,
        "-y",
        "-f",
        "lavfi",
        "-i",
        video_filter,
        "-f",
        "lavfi",
        "-i",
        f"anullsrc=channel_layout=stereo:sample_rate=44100:d={duration}",
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-crf",
        "28",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-b:a",
        "128k",
        "-shortest",
        "-movflags",
        "+faststart",
        str(output_path),
    ]

    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError(f"FFmpeg failed ({result.returncode}): {result.stderr}")

    return output_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate a 1080x1920 dummy parkour MP4.")
    parser.add_argument(
        "--output",
        type=Path,
        default=Path(__file__).resolve().parent.parent / "assets" / "parkour" / "dummy_parkour.mp4",
        help="Destination MP4 file path.",
    )
    parser.add_argument(
        "--duration",
        type=float,
        default=15.0,
        help="Video duration in seconds (default: 15.0).",
    )
    parser.add_argument(
        "--fps",
        type=int,
        default=60,
        help="Frames per second (default: 60).",
    )
    args = parser.parse_args()

    out = generate_dummy_parkour(args.output, duration=args.duration, fps=args.fps)
    print(f"Generated dummy parkour video at: {out} ({out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
