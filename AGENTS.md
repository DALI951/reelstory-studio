# ReelStory Studio — Workspace Rules (`AGENTS.md`)

## Architecture Overview
ReelStory Studio is a 3-package monorepo turning Instagram Reels or text prompts into 9:16 (1080×1920 @ 60fps) synced chat-story videos over Minecraft parkour footage:
- `backend/`: Python 3.12 + FastAPI + SQLite async job processor (`yt-dlp`, `ffmpeg`/`ffprobe`, `google-genai` Interactions API, pluggable TTS providers).
- `renderer/`: Node 22/24 + TypeScript + Remotion 4 video composition engine consuming `render_manifest.json`.
- `app/`: Flutter 3.x client targeting Android (with native Kotlin `MethodChannel("reelstory/share")` for `ACTION_SEND`), Windows, and Web.
- `assets/parkour/`: Drop folder for user-supplied 9:16 Minecraft parkour MP4 clips.
- `scripts/`: Utility scripts (`generate_dummy_parkour.py`, `generate_sfx.py`, `smoke_render.py`).

## Locked-In Constraints
- **Core Data Contract**: Both `continue_reel` and `create_story` modes MUST compile down to the exact `render_manifest.json` schema (`backend/app/models/schema.py` ↔ `renderer/src/types.ts`). Never drift field names or types between Python and TypeScript.
- **Audio-First Timing**: Always compute message timings from actual synthesized `.wav` durations using `ffprobe` (or pure-Python `wave` fallback when `ffprobe` is unavailable in unit tests). Never estimate durations from word counts.
- **Lean CPU Container**: Keep `backend/requirements.txt` CPU-only and lightweight. Heavy GPU libraries (`demucs`, `qwen-tts`, `torch`) belong strictly in `backend/requirements-gpu.txt` behind `ENABLE_DEMUCS=false` / `TTS_PROVIDER` toggles.
- **Gemini SDK**: Use `google-genai` (`from google import genai`) and the **Interactions API** (`client.interactions.create`). Never use deprecated `google-generativeai` or `gemini-2.5-*` / `gemini-2.0-*` / `gemini-1.5-*` models. Default `GEMINI_MODEL=gemini-4-hydrogen`.
- **Android Share Receiver**: Use the native Kotlin `MethodChannel("reelstory/share")` in `app/android/app/src/main/kotlin/com/reelstory/reelstory_studio/MainActivity.kt` + `AndroidManifest.xml`. Do NOT add `receive_sharing_intent`.

## Common Commands

### Backend (Python 3.12)
```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate  |  Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
pytest -v
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

### Renderer (Node 22/24 + Remotion 4)
```bash
cd renderer
npm ci
npm run typecheck
npm run studio
```

### Flutter Client (Flutter 3.x)
```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```

### Utilities & CI Smoke Render
```bash
python scripts/generate_sfx.py
python scripts/generate_dummy_parkour.py --output assets/parkour/dummy_parkour.mp4 --duration 15
python scripts/smoke_render.py
```

## Coding Conventions
- Keep modules focused on a single responsibility; prefer typed Pydantic models (`backend`), strict TypeScript interfaces (`renderer`), and null-safe Dart models (`app`).
- All external subprocesses (`yt-dlp`, `ffmpeg`, `ffprobe`, `npx remotion`) must check exit codes and raise descriptive errors with stderr context.
- Every new service or API route must include `pytest` coverage using `mock_ci` mode so CI runs deterministically without API keys.
