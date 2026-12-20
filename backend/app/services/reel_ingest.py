"""Reel ingestion service: downloads Instagram Reels via yt-dlp and extracts WAV audio via FFmpeg."""

from __future__ import annotations

import math
import shutil
import struct
import subprocess
import wave
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse


@dataclass(frozen=True)
class IngestedReel:
    video_path: Path
    audio_path: Path
    source_url: str


def validate_reel_url(url: str) -> str:
    cleaned = url.strip()
    parsed = urlparse(cleaned)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise ValueError(f"Invalid Reel URL: {url!r}")
    return cleaned


def _write_mock_wav(path: Path, duration_sec: float = 6.0, sample_rate: int = 16000) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    num_samples = int(sample_rate * duration_sec)
    frames = bytearray()
    for i in range(num_samples):
        t = i / sample_rate
        # Two distinct harmonic bands simulating two speakers across first/second half
        freq = 210.0 if t < duration_sec / 2.0 else 330.0
        val = 0.25 * math.sin(2.0 * math.pi * freq * t)
        frames.extend(struct.pack("<h", int(val * 32767)))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(bytes(frames))
    return path


def download_reel(
    reel_url: str,
    work_dir: Path,
    *,
    mock_mode: bool = False,
) -> IngestedReel:
    """Download a Reel video and extract a clean mono WAV track for diarization."""
    cleaned_url = validate_reel_url(reel_url)
    work_dir.mkdir(parents=True, exist_ok=True)
    video_path = work_dir / "original_reel.mp4"
    audio_path = work_dir / "reel_audio.wav"

    if mock_mode:
        # In deterministic CI mode, avoid external Instagram network calls.
        video_path.write_bytes(b"MOCK_REEL_MP4_PLACEHOLDER")
        _write_mock_wav(audio_path, duration_sec=8.0)
        return IngestedReel(video_path=video_path, audio_path=audio_path, source_url=cleaned_url)

    yt_dlp_bin = shutil.which("yt-dlp")
    if yt_dlp_bin:
        cmd = [
            yt_dlp_bin,
            "--no-playlist",
            "--merge-output-format",
            "mp4",
            "-f",
            "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
            "-o",
            str(video_path),
            cleaned_url,
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0:
            raise RuntimeError(f"yt-dlp failed ({proc.returncode}): {proc.stderr.strip()}")
    else:
        # Fallback to Python yt_dlp module API if CLI wrapper is not on PATH
        import yt_dlp

        ydl_opts = {
            "outtmpl": str(video_path),
            "format": "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
            "merge_output_format": "mp4",
            "noplaylist": True,
            "quiet": True,
        }
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            ydl.download([cleaned_url])

    if not video_path.exists():
        raise FileNotFoundError(f"Downloaded Reel video not found at {video_path}")

    extract_audio_wav(video_path, audio_path)
    return IngestedReel(video_path=video_path, audio_path=audio_path, source_url=cleaned_url)


def extract_audio_wav(video_path: Path, audio_out_path: Path, sample_rate: int = 16000) -> Path:
    """Extract mono PCM WAV audio from an MP4 video via FFmpeg."""
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError("ffmpeg is required to extract audio from Reels but was not found on PATH.")

    audio_out_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        ffmpeg_bin,
        "-y",
        "-i",
        str(video_path),
        "-vn",
        "-ac",
        "1",
        "-ar",
        str(sample_rate),
        "-c:a",
        "pcm_s16le",
        str(audio_out_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"FFmpeg audio extraction failed ({proc.returncode}): {proc.stderr.strip()}")
    return audio_out_path
