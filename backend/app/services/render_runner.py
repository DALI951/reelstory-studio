"""Remotion 4 CLI render runner and FFmpeg original-Reel stitching service."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

from app.models.schema import RenderManifest


def _stage_media_for_remotion(
    manifest: RenderManifest,
    renderer_dir: Path,
) -> tuple[dict[str, object], Path]:
    """Copy manifest media into `renderer/public/_jobs/<job_id>/` so Remotion serves them over HTTP.

    The canonical `render_manifest.json` keeps absolute host paths; this derived props object
    maps those same files to relative `public/` paths for headless Chromium rendering.
    """
    stage_dir = renderer_dir / "public" / "_jobs" / manifest.job_id
    if stage_dir.exists():
        shutil.rmtree(stage_dir)
    stage_dir.mkdir(parents=True, exist_ok=True)

    props = manifest.model_dump(mode="json")

    bg_src = Path(manifest.background_video_path)
    if bg_src.exists():
        bg_dst = stage_dir / f"background{bg_src.suffix or '.mp4'}"
        shutil.copy2(bg_src, bg_dst)
        props["background_video_path"] = f"_jobs/{manifest.job_id}/{bg_dst.name}"
    else:
        props["background_video_path"] = ""

    staged_messages = []
    for msg in props["messages"]:
        msg_copy = dict(msg)
        audio_src = Path(msg["audio_path"])
        if audio_src.exists():
            audio_dst = stage_dir / f"msg_{msg['id']:03d}{audio_src.suffix or '.wav'}"
            shutil.copy2(audio_src, audio_dst)
            msg_copy["audio_path"] = f"_jobs/{manifest.job_id}/{audio_dst.name}"
        else:
            msg_copy["audio_path"] = ""
        staged_messages.append(msg_copy)

    props["messages"] = staged_messages
    return props, stage_dir


def _hidden_subprocess_kwargs() -> dict[str, object]:
    kwargs: dict[str, object] = {"stdin": subprocess.DEVNULL}
    if os.name == "nt":
        kwargs["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000)
    return kwargs


def _detect_browser_executable() -> str | None:
    env_browser = os.environ.get("REMOTION_CHROME_EXECUTABLE", "").strip()
    if env_browser and Path(env_browser).exists():
        return env_browser

    local_app_data = os.environ.get("LOCALAPPDATA", "")
    candidates = [
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe",
        r"C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe",
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
        "/usr/bin/chromium",
        "/usr/bin/chromium-browser",
        "/usr/bin/google-chrome",
        "/usr/bin/brave-browser",
    ]
    if local_app_data:
        candidates.extend(
            [
                str(Path(local_app_data) / "Google" / "Chrome" / "Application" / "chrome.exe"),
                str(Path(local_app_data) / "BraveSoftware" / "Brave-Browser" / "Application" / "brave.exe"),
                str(Path(local_app_data) / "Microsoft" / "Edge" / "Application" / "msedge.exe"),
                str(Path(local_app_data) / "Vivaldi" / "Application" / "vivaldi.exe"),
            ]
        )
    for path in candidates:
        if Path(path).exists():
            return path
    return None


def build_remotion_command(
    *,
    props_path: Path,
    output_mp4: Path,
    concurrency: int | None = None,
    renderer_dir: Path | None = None,
) -> list[str]:
    node_bin = shutil.which("node")
    cli_js = (
        renderer_dir / "node_modules" / "@remotion" / "cli" / "remotion-cli.js"
        if renderer_dir is not None
        else None
    )
    if node_bin and cli_js is not None and cli_js.exists():
        prefix = [node_bin, str(cli_js)]
    else:
        npx_bin = shutil.which("npx") or "npx"
        prefix = [npx_bin, "remotion"]

    cmd = [
        *prefix,
        "render",
        "src/index.ts",
        "ChatStoryVideo",
        str(output_mp4.resolve()),
        f"--props={props_path.resolve()}",
        "--codec=h264",
        "--audio-codec=aac",
        "--pixel-format=yuv420p",
    ]
    browser = _detect_browser_executable()
    if browser:
        cmd.append(f"--browser-executable={browser}")
        # Full desktop browsers (Chrome/Brave/Edge) require chrome-for-testing mode in Remotion 4
        if not browser.lower().endswith("headless-shell") and "headless-shell" not in browser.lower():
            cmd.append("--chrome-mode=chrome-for-testing")
    if concurrency and concurrency > 0:
        cmd.append(f"--concurrency={concurrency}")
    return cmd


def stitch_reel_before_continuation(
    *,
    original_reel_mp4: Path,
    continuation_mp4: Path,
    stitched_out_mp4: Path,
    width: int = 1080,
    height: int = 1920,
    fps: int = 60,
) -> Path:
    """Normalize and concatenate the original Reel right before the rendered chat continuation."""
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError("ffmpeg is required to stitch the original Reel before the continuation.")

    stitched_out_mp4.parent.mkdir(parents=True, exist_ok=True)

    filter_complex = (
        f"[0:v]scale={width}:{height}:force_original_aspect_ratio=decrease,"
        f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:black,setsar=1,fps={fps},format=yuv420p[v0];"
        f"[1:v]scale={width}:{height}:force_original_aspect_ratio=decrease,"
        f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:black,setsar=1,fps={fps},format=yuv420p[v1];"
        "[0:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a0];"
        "[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a1];"
        "[v0][a0][v1][a1]concat=n=2:v=1:a=1[vout][aout]"
    )
    cmd = [
        ffmpeg_bin,
        "-y",
        "-i",
        str(original_reel_mp4),
        "-i",
        str(continuation_mp4),
        "-filter_complex",
        filter_complex,
        "-map",
        "[vout]",
        "-map",
        "[aout]",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "20",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        str(stitched_out_mp4),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, **_hidden_subprocess_kwargs())
    if proc.returncode != 0:
        raise RuntimeError(f"FFmpeg stitching failed ({proc.returncode}): {proc.stderr.strip()}")
    return stitched_out_mp4


def render_video_from_manifest(
    *,
    manifest: RenderManifest,
    renderer_dir: Path,
    work_dir: Path,
    final_output_mp4: Path,
    skip_render: bool = False,
) -> Path:
    """Invoke Remotion 4 CLI to render `ChatStoryVideo` and optionally stitch the original Reel."""
    work_dir.mkdir(parents=True, exist_ok=True)
    final_output_mp4.parent.mkdir(parents=True, exist_ok=True)
    if skip_render:
        # Lightweight placeholder for unit tests that validate pipeline + manifest without Chromium
        final_output_mp4.write_bytes(b"SKIP_RENDER_PLACEHOLDER_MP4")
        return final_output_mp4

    continuation_mp4 = (
        work_dir / "continuation_only.mp4"
        if manifest.stitch_original_reel_path
        else final_output_mp4
    )

    staged_props, stage_dir = _stage_media_for_remotion(manifest, renderer_dir)
    props_path = work_dir / "remotion_props.json"
    props_path.write_text(json.dumps(staged_props, indent=2), encoding="utf-8")

    try:
        default_conc = "1" if os.name == "nt" else "2"
        cmd = build_remotion_command(
            props_path=props_path,
            output_mp4=continuation_mp4,
            concurrency=int(os.environ.get("REMOTION_CONCURRENCY", default_conc)),
            renderer_dir=renderer_dir,
        )
        render_env = {**os.environ, "CI": "true", "NO_COLOR": "1"}
        proc = subprocess.run(
            cmd,
            cwd=str(renderer_dir),
            capture_output=True,
            text=True,
            env=render_env,
            **_hidden_subprocess_kwargs(),
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"Remotion render failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
            )
    finally:
        shutil.rmtree(stage_dir, ignore_errors=True)

    if manifest.stitch_original_reel_path:
        orig_path = Path(manifest.stitch_original_reel_path)
        if orig_path.exists():
            return stitch_reel_before_continuation(
                original_reel_mp4=orig_path,
                continuation_mp4=continuation_mp4,
                stitched_out_mp4=final_output_mp4,
                width=manifest.width,
                height=manifest.height,
                fps=manifest.fps,
            )

    return final_output_mp4
