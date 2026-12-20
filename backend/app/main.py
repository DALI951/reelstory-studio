"""FastAPI entrypoint for ReelStory Studio backend."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app.config import Settings, get_settings
from app.db import JobStore
from app.models.schema import (
    ContinueReelRequest,
    CreateStoryRequest,
    HealthResponse,
    JobRecord,
)
from app.services.tts import list_available_tts_providers
from app.workers.job_queue import JobQueueManager


def create_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or get_settings()
    cfg.ensure_directories()

    store = JobStore(cfg.db_path)
    queue = JobQueueManager(cfg, store)

    app = FastAPI(
        title="ReelStory Studio API",
        version="1.0.0",
        description="AI Story-to-Video backend for Continue a Reel and Create Story from Prompt.",
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=cfg.cors_origin_list,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    app.state.settings = cfg
    app.state.store = store
    app.state.queue = queue

    app.mount("/outputs", StaticFiles(directory=str(cfg.outputs_dir)), name="outputs")

    @app.get("/health", response_model=HealthResponse)
    def health() -> HealthResponse:
        parkour_count = len(list(cfg.parkour_dir.glob("*.mp4")))
        return HealthResponse(
            app_env=cfg.app_env,
            gemini_model=cfg.gemini_model,
            mock_mode=cfg.mock_mode,
            parkour_clips=parkour_count,
            available_tts_providers=list_available_tts_providers(cfg),
        )

    @app.get("/api/providers")
    def get_providers() -> dict[str, Any]:
        return {
            "default_reel_provider": cfg.default_reel_tts_provider,
            "default_story_provider": cfg.default_story_tts_provider,
            "available": list_available_tts_providers(cfg),
            "all": ["elevenlabs_clone", "edge_free", "gemini_tts", "qwen3_local", "mock_ci"],
        }

    @app.post("/api/jobs/continue-reel", response_model=JobRecord, status_code=202)
    async def create_continue_reel_job(payload: ContinueReelRequest) -> JobRecord:
        return queue.submit_continue_reel(payload)

    @app.post("/api/jobs/create-story", response_model=JobRecord, status_code=202)
    async def create_story_job(payload: CreateStoryRequest) -> JobRecord:
        return queue.submit_create_story(payload)

    @app.get("/api/jobs", response_model=list[JobRecord])
    def list_jobs(limit: int = 50) -> list[JobRecord]:
        return store.list_jobs(limit=max(1, min(limit, 200)))

    @app.get("/api/jobs/{job_id}", response_model=JobRecord)
    def get_job(job_id: str) -> JobRecord:
        job = store.get_job(job_id)
        if job is None:
            raise HTTPException(status_code=404, detail=f"Job {job_id!r} not found.")
        return job

    @app.delete("/api/jobs/{job_id}")
    def delete_job(job_id: str) -> dict[str, Any]:
        deleted = store.delete_job(job_id)
        if not deleted:
            raise HTTPException(status_code=404, detail=f"Job {job_id!r} not found.")
        return {"deleted": True, "job_id": job_id}

    @app.get("/api/jobs/{job_id}/manifest")
    def get_job_manifest(job_id: str) -> dict[str, Any]:
        job = store.get_job(job_id)
        if job is None:
            raise HTTPException(status_code=404, detail=f"Job {job_id!r} not found.")
        if not job.manifest_path or not Path(job.manifest_path).exists():
            raise HTTPException(status_code=404, detail="Manifest not generated yet.")
        return json.loads(Path(job.manifest_path).read_text(encoding="utf-8"))

    @app.get("/api/parkour")
    def list_parkour_clips() -> dict[str, Any]:
        clips = []
        for path in sorted(cfg.parkour_dir.glob("*.mp4")):
            clips.append(
                {
                    "filename": path.name,
                    "size_bytes": path.stat().st_size,
                }
            )
        return {"clips": clips}

    @app.post("/api/parkour/upload", status_code=201)
    async def upload_parkour_clip(file: UploadFile = File(...)) -> dict[str, Any]:
        raw_name = Path(file.filename or "parkour.mp4").name
        safe_name = re.sub(r"[^A-Za-z0-9._-]", "_", raw_name)
        if not safe_name.lower().endswith(".mp4"):
            raise HTTPException(status_code=400, detail="Only .mp4 parkour background videos are supported.")

        dest = cfg.parkour_dir / safe_name
        data = await file.read()
        if not data:
            raise HTTPException(status_code=400, detail="Uploaded file is empty.")
        dest.write_bytes(data)
        return {
            "filename": dest.name,
            "size_bytes": len(data),
            "path": str(dest.resolve()),
        }

    return app


app = create_app()
