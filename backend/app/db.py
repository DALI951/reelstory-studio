"""SQLite job persistence store for ReelStory Studio."""

from __future__ import annotations

import json
import sqlite3
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional

from app.models.schema import ChatTheme, JobMode, JobRecord, JobStatus


class JobStore:
    """Thread-safe SQLite store tracking background render jobs and stage progress."""

    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(str(self.db_path), check_same_thread=False)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_schema(self) -> None:
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS jobs (
                    job_id TEXT PRIMARY KEY,
                    mode TEXT NOT NULL,
                    status TEXT NOT NULL,
                    progress INTEGER NOT NULL DEFAULT 0,
                    stage TEXT NOT NULL DEFAULT 'Queued',
                    title TEXT,
                    theme TEXT NOT NULL DEFAULT 'imessage',
                    error TEXT,
                    manifest_path TEXT,
                    output_video_path TEXT,
                    output_video_url TEXT,
                    request_json TEXT NOT NULL DEFAULT '{}',
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                )
                """
            )
            conn.commit()

    def create_job(
        self,
        *,
        job_id: str,
        mode: JobMode,
        theme: ChatTheme,
        request_payload: dict[str, Any],
        title: Optional[str] = None,
    ) -> JobRecord:
        now = datetime.now(timezone.utc).isoformat()
        record = JobRecord(
            job_id=job_id,
            mode=mode,
            status="queued",
            progress=0,
            stage="Queued",
            title=title,
            theme=theme,
            created_at=now,
            updated_at=now,
        )
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                INSERT INTO jobs (
                    job_id, mode, status, progress, stage, title, theme,
                    error, manifest_path, output_video_path, output_video_url,
                    request_json, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    record.job_id,
                    record.mode,
                    record.status,
                    record.progress,
                    record.stage,
                    record.title,
                    record.theme,
                    record.error,
                    record.manifest_path,
                    record.output_video_path,
                    record.output_video_url,
                    json.dumps(request_payload),
                    record.created_at,
                    record.updated_at,
                ),
            )
            conn.commit()
        return record

    def update_job(
        self,
        job_id: str,
        *,
        status: Optional[JobStatus] = None,
        progress: Optional[int] = None,
        stage: Optional[str] = None,
        title: Optional[str] = None,
        error: Optional[str] = None,
        manifest_path: Optional[str] = None,
        output_video_path: Optional[str] = None,
        output_video_url: Optional[str] = None,
    ) -> Optional[JobRecord]:
        updates: dict[str, Any] = {"updated_at": datetime.now(timezone.utc).isoformat()}
        if status is not None:
            updates["status"] = status
        if progress is not None:
            updates["progress"] = max(0, min(100, int(progress)))
        if stage is not None:
            updates["stage"] = stage
        if title is not None:
            updates["title"] = title
        if error is not None:
            updates["error"] = error
        if manifest_path is not None:
            updates["manifest_path"] = manifest_path
        if output_video_path is not None:
            updates["output_video_path"] = output_video_path
        if output_video_url is not None:
            updates["output_video_url"] = output_video_url

        assignments = ", ".join(f"{col} = ?" for col in updates.keys())
        values = list(updates.values()) + [job_id]

        with self._lock, self._connect() as conn:
            conn.execute(f"UPDATE jobs SET {assignments} WHERE job_id = ?", values)
            conn.commit()
        return self.get_job(job_id)

    def get_job(self, job_id: str) -> Optional[JobRecord]:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT * FROM jobs WHERE job_id = ?", (job_id,)).fetchone()
        if row is None:
            return None
        return self._row_to_record(row)

    def list_jobs(self, limit: int = 50) -> list[JobRecord]:
        with self._lock, self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM jobs ORDER BY created_at DESC LIMIT ?",
                (limit,),
            ).fetchall()
        return [self._row_to_record(r) for r in rows]

    def delete_job(self, job_id: str) -> bool:
        with self._lock, self._connect() as conn:
            cursor = conn.execute("DELETE FROM jobs WHERE job_id = ?", (job_id,))
            conn.commit()
            return cursor.rowcount > 0

    @staticmethod
    def _row_to_record(row: sqlite3.Row) -> JobRecord:
        return JobRecord(
            job_id=row["job_id"],
            mode=row["mode"],
            status=row["status"],
            progress=row["progress"],
            stage=row["stage"],
            title=row["title"],
            theme=row["theme"],
            error=row["error"],
            manifest_path=row["manifest_path"],
            output_video_path=row["output_video_path"],
            output_video_url=row["output_video_url"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )
