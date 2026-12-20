"""Parkour background clip management & URL downloader for ReelStory Studio."""

from __future__ import annotations

import logging
import re
import shutil
import subprocess
from pathlib import Path
from urllib.parse import urlparse

import httpx

logger = logging.getLogger(__name__)

CURATED_PARKOUR_SOURCES = [
    {
        "id": "pexels_minecraft",
        "title": "Pexels — Free Vertical Gaming & Parkour Clips",
        "subtitle": "Royalty-free 9:16 portrait MP4 downloads (no account needed)",
        "url": "https://www.pexels.com/search/videos/minecraft%20parkour/?orientation=portrait",
    },
    {
        "id": "youtube_ncg",
        "title": "YouTube — 9:16 No-Copyright 60fps Minecraft Parkour",
        "subtitle": "Copy any free-to-use Shorts/gameplay link and paste below to import directly",
        "url": "https://www.youtube.com/results?search_query=vertical+minecraft+parkour+gameplay+9+16+no+copyright+60fps",
    },
    {
        "id": "pixabay_vertical",
        "title": "Pixabay — Free Vertical Gaming Backgrounds",
        "subtitle": "Free HD vertical MP4 background clips",
        "url": "https://pixabay.com/videos/search/minecraft%20parkour/",
    },
]


def _safe_clip_filename(name: str, fallback: str = "parkour_clip") -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]", "_", (name or "").strip())
    cleaned = cleaned.strip("._-") or fallback
    if not cleaned.lower().endswith(".mp4"):
        cleaned = f"{cleaned}.mp4"
    return cleaned


def _ensure_vertical_mp4(raw_path: Path, final_mp4: Path) -> Path:
    """Ensure imported clip is standard H.264 9:16 MP4 (crops horizontal 16:9 to 9:16 if needed)."""
    ffprobe_bin = shutil.which("ffprobe")
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffprobe_bin or not ffmpeg_bin:
        if raw_path != final_mp4:
            shutil.move(str(raw_path), str(final_mp4))
        return final_mp4

    probe = subprocess.run(
        [
            ffprobe_bin,
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=width,height,codec_name",
            "-of",
            "csv=p=0",
            str(raw_path),
        ],
        capture_output=True,
        text=True,
    )
    parts = [p.strip() for p in probe.stdout.strip().split(",") if p.strip()]
    already_vertical_h264 = False
    if len(parts) >= 3:
        try:
            w, h = int(parts[0]), int(parts[1])
            codec = parts[2].lower()
            already_vertical_h264 = h > w and codec == "h264" and raw_path.suffix.lower() == ".mp4"
        except ValueError:
            pass

    if already_vertical_h264:
        if raw_path != final_mp4:
            shutil.move(str(raw_path), str(final_mp4))
        return final_mp4

    # Center-crop & scale to crisp 1080x1920 vertical 9:16 MP4 (muted background)
    vf = "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,format=yuv420p"
    cmd = [
        ffmpeg_bin,
        "-y",
        "-i",
        str(raw_path),
        "-vf",
        vf,
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "24",
        "-pix_fmt",
        "yuv420p",
        "-movflags",
        "+faststart",
        str(final_mp4),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"FFmpeg vertical conversion failed ({proc.returncode}): {proc.stderr.strip()}")
    if raw_path != final_mp4:
        raw_path.unlink(missing_ok=True)
    return final_mp4


def download_parkour_from_url(
    url: str,
    parkour_dir: Path,
    *,
    filename: str | None = None,
    mock_mode: bool = False,
) -> Path:
    """Download a Minecraft parkour background clip from YouTube/TikTok/direct MP4 URL into `parkour_dir`."""
    cleaned_url = (url or "").strip()
    parsed = urlparse(cleaned_url)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise ValueError(f"Invalid parkour video URL: {url!r}")

    parkour_dir.mkdir(parents=True, exist_ok=True)
    target_name = _safe_clip_filename(
        filename or Path(parsed.path).stem or "minecraft_parkour",
        fallback="minecraft_parkour",
    )
    final_mp4 = parkour_dir / target_name

    if mock_mode:
        final_mp4.write_bytes(b"\x00\x00\x00\x18ftypmp42MOCK_PARKOUR")
        return final_mp4

    tmp_raw = parkour_dir / f".tmp_{final_mp4.stem}.mp4"
    tmp_raw.unlink(missing_ok=True)

    # Direct MP4 link? Stream straight with httpx
    if parsed.path.lower().endswith(".mp4"):
        with httpx.stream("GET", cleaned_url, follow_redirects=True, timeout=180.0) as resp:
            resp.raise_for_status()
            with tmp_raw.open("wb") as out:
                for chunk in resp.iter_bytes():
                    out.write(chunk)
        return _ensure_vertical_mp4(tmp_raw, final_mp4)

    # Otherwise use yt-dlp (supports YouTube, TikTok, Instagram, Vimeo, etc.)
    yt_dlp_bin = shutil.which("yt-dlp")
    if yt_dlp_bin:
        cmd = [
            yt_dlp_bin,
            "--no-playlist",
            "--no-warnings",
            "--extractor-retries",
            "3",
            "--merge-output-format",
            "mp4",
            "-f",
            "bv*[height<=1920][ext=mp4]/b[ext=mp4]/b",
            "-o",
            str(tmp_raw),
            cleaned_url,
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0 or not tmp_raw.exists():
            raise RuntimeError(
                f"Failed to download parkour clip from URL ({proc.returncode}): {proc.stderr.strip()}"
            )
    else:
        import yt_dlp

        ydl_opts = {
            "outtmpl": str(tmp_raw),
            "format": "bv*[height<=1920][ext=mp4]/b[ext=mp4]/b",
            "merge_output_format": "mp4",
            "noplaylist": True,
            "quiet": True,
        }
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            ydl.download([cleaned_url])

    if not tmp_raw.exists() or tmp_raw.stat().st_size == 0:
        raise FileNotFoundError("Downloaded parkour clip was empty or missing.")

    return _ensure_vertical_mp4(tmp_raw, final_mp4)


def generate_starter_parkour_clip(
    parkour_dir: Path,
    *,
    duration_sec: float = 20.0,
    mock_mode: bool = False,
) -> Path:
    """Generate a ready-to-use 9:16 60fps starter background loop using FFmpeg."""
    parkour_dir.mkdir(parents=True, exist_ok=True)
    out = parkour_dir / "starter_parkour_9x16.mp4"
    if mock_mode:
        out.write_bytes(b"\x00\x00\x00\x18ftypmp42STARTER_PARKOUR")
        return out

    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError(
            "ffmpeg is not installed on this backend host. Upload a 9:16 MP4 or run the Docker backend."
        )

    vf = (
        f"testsrc2=size=1080x1920:rate=60:duration={duration_sec},"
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
        vf,
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-crf",
        "26",
        "-pix_fmt",
        "yuv420p",
        "-movflags",
        "+faststart",
        str(out),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"FFmpeg starter clip generation failed: {proc.stderr.strip()}")
    return out
