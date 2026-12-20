#!/usr/bin/env python3
"""Standalone Windows/Desktop backend server entrypoint bundled into ReelStory-Studio-Setup.exe.

Automatically locates bundled `bin/` (ffmpeg, ffprobe, node), bundled `renderer/`, and
persistent user data under `%LOCALAPPDATA%/ReelStory Studio/` so the desktop app works
out of the box with zero external Python/Node/FFmpeg installation required.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

import uvicorn


def _resolve_engine_root() -> Path:
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent
    return Path(__file__).resolve().parent


def _load_dotenv_file(env_path: Path) -> None:
    if not env_path.exists():
        return
    for line in env_path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in stripped:
            continue
        key, value = stripped.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip())


def main() -> None:
    engine_root = _resolve_engine_root()
    local_app_data = Path(os.environ.get("LOCALAPPDATA") or Path.home() / ".reelstory_studio")
    user_root = local_app_data / "ReelStory Studio"
    data_dir = user_root / "data"
    parkour_dir = user_root / "parkour"
    data_dir.mkdir(parents=True, exist_ok=True)
    parkour_dir.mkdir(parents=True, exist_ok=True)

    # Under PyInstaller --noconsole on Windows, stdout/stderr can be None (which breaks uvicorn).
    log_file = (data_dir / "engine.log").open("a", encoding="utf-8")
    if sys.stdout is None:
        sys.stdout = log_file
    if sys.stderr is None:
        sys.stderr = log_file

    # Load saved API keys from user's persistent data/.env
    _load_dotenv_file(data_dir / ".env")

    # Prepend bundled bin/ (ffmpeg.exe, ffprobe.exe, node.exe, npx.cmd) to PATH
    bundled_bin = engine_root / "bin"
    if bundled_bin.exists():
        os.environ["PATH"] = f"{bundled_bin}{os.pathsep}{os.environ.get('PATH', '')}"

    # Locate bundled Remotion renderer directory
    renderer_candidates = [
        engine_root / "renderer",
        engine_root.parent / "renderer",
    ]
    renderer_dir = next((p for p in renderer_candidates if p.exists()), renderer_candidates[0])

    os.environ.setdefault("DATA_DIR", str(data_dir))
    os.environ.setdefault("PARKOUR_DIR", str(parkour_dir))
    os.environ.setdefault("RENDERER_DIR", str(renderer_dir))
    os.environ.setdefault("HOST", "0.0.0.0")
    os.environ.setdefault("PORT", "8000")

    from app.config import Settings
    from app.main import create_app

    settings = Settings(
        data_dir=data_dir,
        parkour_dir=parkour_dir,
        renderer_dir=renderer_dir,
    )
    app = create_app(settings=settings)
    uvicorn.run(
        app,
        host=os.environ.get("HOST", "0.0.0.0"),
        port=int(os.environ.get("PORT", "8000")),
        log_level="info",
        log_config=None,
    )


if __name__ == "__main__":
    main()
