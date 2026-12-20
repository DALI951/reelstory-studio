"""Short-video ingestion service supporting Instagram Reels, TikTok, and YouTube Shorts.

Auto-detects the platform from any pasted URL or share caption, runs resilient multi-strategy
`yt-dlp` downloads with platform-specific fallbacks, normalizes codecs for FFmpeg/Gemini,
and extracts clean mono WAV audio for speaker diarization.
"""

from __future__ import annotations

import logging
import math
import re
import shutil
import struct
import subprocess
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Literal
from urllib.parse import urlparse

logger = logging.getLogger(__name__)

VideoPlatform = Literal["instagram", "tiktok", "youtube_shorts", "generic"]

_URL_RE = re.compile(r"https?://[^\s<>\"']+", re.IGNORECASE)
_TRAILING_PUNCT = ".,);!?]}>\"'"


@dataclass(frozen=True)
class IngestedReel:
    video_path: Path
    audio_path: Path
    source_url: str
    platform: VideoPlatform = "instagram"


def extract_clean_url(raw_text: str) -> str:
    """Extract the first HTTP(S) URL from a pasted URL or mobile share caption."""
    match = _URL_RE.search((raw_text or "").strip())
    if not match:
        raise ValueError(f"Invalid video URL: {raw_text!r}")
    return match.group(0).rstrip(_TRAILING_PUNCT)


def detect_video_platform(url: str) -> VideoPlatform:
    """Auto-detect whether a URL is Instagram Reels, TikTok, YouTube Shorts, or generic."""
    parsed = urlparse(url)
    host = (parsed.netloc or "").lower()
    path = (parsed.path or "").lower()

    if "instagram.com" in host or "instagr.am" in host:
        return "instagram"
    if "tiktok.com" in host:
        return "tiktok"
    if "youtu.be" in host or "youtube.com" in host:
        if "/shorts/" in path or "youtu.be" in host or "/watch" in path:
            return "youtube_shorts"
        return "youtube_shorts"
    return "generic"


def validate_reel_url(url: str) -> str:
    """Extract and validate any supported short-video URL (Instagram, TikTok, YouTube Shorts)."""
    cleaned = extract_clean_url(url)
    parsed = urlparse(cleaned)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise ValueError(f"Invalid Reel URL: {url!r}")
    return cleaned


def build_yt_dlp_strategies(
    url: str,
    platform: VideoPlatform,
    output_template: Path,
) -> list[list[str]]:
    """Build ordered platform-specific yt-dlp argument lists for automatic error recovery."""
    base = [
        "--no-playlist",
        "--no-warnings",
        "--extractor-retries",
        "3",
        "--retries",
        "3",
        "--merge-output-format",
        "mp4",
        "-o",
        str(output_template),
    ]

    if platform == "tiktok":
        return [
            base + [
                "-f",
                "bv*[vcodec^=avc1][ext=mp4]+ba[ext=m4a]/b[vcodec^=avc1][ext=mp4]/b[ext=mp4]/b",
                "--user-agent",
                "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Mobile Safari/537.36",
                url,
            ],
            base + ["-f", "b[ext=mp4]/b", url],
        ]

    if platform == "youtube_shorts":
        return [
            base + [
                "--extractor-args",
                "youtube:player_client=android,ios,web",
                "-f",
                "bv*[height<=1920][ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
                url,
            ],
            base + [
                "--extractor-args",
                "youtube:player_client=ios,mweb",
                "-f",
                "b[ext=mp4]/b",
                url,
            ],
        ]

    # Instagram Reels & generic short-video links
    return [
        base + [
            "-f",
            "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
            url,
        ],
        base + ["-f", "b/best", url],
    ]


def _write_mock_wav(path: Path, duration_sec: float = 6.0, sample_rate: int = 16000) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    num_samples = int(sample_rate * duration_sec)
    frames = bytearray()
    for i in range(num_samples):
        t = i / sample_rate
        freq = 210.0 if t < duration_sec / 2.0 else 330.0
        val = 0.25 * math.sin(2.0 * math.pi * freq * t)
        frames.extend(struct.pack("<h", int(val * 32767)))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(bytes(frames))
    return path


def _normalize_video_mp4_if_needed(raw_video: Path, normalized_mp4: Path) -> Path:
    """Ensure the downloaded clip is H.264/AAC MP4 (prevents TikTok HEVC/ByteVC1 issues)."""
    ffprobe_bin = shutil.which("ffprobe")
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffprobe_bin or not ffmpeg_bin:
        return raw_video

    probe = subprocess.run(
        [
            ffprobe_bin,
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=codec_name",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(raw_video),
        ],
        capture_output=True,
        text=True,
    )
    codec = probe.stdout.strip().lower()
    if codec == "h264" and raw_video.suffix.lower() == ".mp4":
        return raw_video

    cmd = [
        ffmpeg_bin,
        "-y",
        "-i",
        str(raw_video),
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "22",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-ar",
        "44100",
        "-ac",
        "2",
        "-movflags",
        "+faststart",
        str(normalized_mp4),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode == 0 and normalized_mp4.exists():
        return normalized_mp4
    return raw_video


def download_reel(
    reel_url: str,
    work_dir: Path,
    *,
    mock_mode: bool = False,
) -> IngestedReel:
    """Download an Instagram Reel, TikTok, or YouTube Short and extract a clean mono WAV track."""
    cleaned_url = validate_reel_url(reel_url)
    platform = detect_video_platform(cleaned_url)
    work_dir.mkdir(parents=True, exist_ok=True)
    video_path = work_dir / "original_reel.mp4"
    audio_path = work_dir / "reel_audio.wav"

    if mock_mode:
        video_path.write_bytes(b"MOCK_REEL_MP4_PLACEHOLDER")
        _write_mock_wav(audio_path, duration_sec=8.0)
        return IngestedReel(
            video_path=video_path,
            audio_path=audio_path,
            source_url=cleaned_url,
            platform=platform,
        )

    yt_dlp_bin = shutil.which("yt-dlp")
    last_error = ""
    strategies = build_yt_dlp_strategies(cleaned_url, platform, video_path)

    if yt_dlp_bin:
        for idx, args in enumerate(strategies, start=1):
            if video_path.exists():
                video_path.unlink(missing_ok=True)
            proc = subprocess.run([yt_dlp_bin, *args], capture_output=True, text=True)
            if proc.returncode == 0 and video_path.exists() and video_path.stat().st_size > 0:
                last_error = ""
                break
            last_error = proc.stderr.strip() or proc.stdout.strip()
            logger.warning(
                "yt-dlp %s strategy %d/%d failed: %s",
                platform,
                idx,
                len(strategies),
                last_error,
            )
    else:
        import yt_dlp

        format_fallbacks = [
            "bv*[height<=1920][ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
            "b[ext=mp4]/b",
        ]
        for fmt in format_fallbacks:
            try:
                if video_path.exists():
                    video_path.unlink(missing_ok=True)
                ydl_opts = {
                    "outtmpl": str(video_path),
                    "format": fmt,
                    "merge_output_format": "mp4",
                    "noplaylist": True,
                    "quiet": True,
                    "retries": 3,
                    "extractor_retries": 3,
                }
                if platform == "youtube_shorts":
                    ydl_opts["extractor_args"] = {"youtube": {"player_client": ["android", "ios", "web"]}}
                with yt_dlp.YoutubeDL(ydl_opts) as ydl:
                    ydl.download([cleaned_url])
                if video_path.exists() and video_path.stat().st_size > 0:
                    last_error = ""
                    break
            except Exception as exc:
                last_error = str(exc)

    if not video_path.exists() or video_path.stat().st_size == 0:
        raise RuntimeError(
            f"Could not download {platform.replace('_', ' ')} video. "
            f"Make sure the video is public and accessible. Details: {last_error}"
        )

    final_video = _normalize_video_mp4_if_needed(video_path, work_dir / "normalized_reel.mp4")
    extract_audio_wav(final_video, audio_path)
    return IngestedReel(
        video_path=final_video,
        audio_path=audio_path,
        source_url=cleaned_url,
        platform=platform,
    )


def extract_audio_wav(video_path: Path, audio_out_path: Path, sample_rate: int = 16000) -> Path:
    """Extract mono PCM WAV audio from a downloaded video via FFmpeg."""
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError("ffmpeg is required to extract audio from videos but was not found on PATH.")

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
