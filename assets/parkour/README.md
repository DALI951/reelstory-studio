# Minecraft Parkour Background Footage (`assets/parkour/`)

Drop one or more **9:16 vertical (1080×1920)** Minecraft parkour `.mp4` clips in this folder.

## Requirements
- **Aspect ratio:** 9:16 vertical (recommended `1080x1920`, `30fps` or `60fps`).
- **Format:** H.264 `.mp4` (audio track is automatically muted by the renderer).
- **Duration:** Longer clips (60s–300s) allow the backend to pick a fresh random starting offset (`background_start_sec`) for every generated story so videos never look repetitive.

## Generating a Local/CI Placeholder Clip
If you don't have parkour footage handy yet, generate a synthetic 15-second 1080×1920 @ 60fps placeholder video using FFmpeg:

```bash
python scripts/generate_dummy_parkour.py --output assets/parkour/dummy_parkour.mp4 --duration 15
```

You can also upload parkour `.mp4` clips directly from the **Settings** tab in the ReelStory Studio Flutter app (`POST /api/parkour/upload`).
