"""Application configuration loaded from environment variables and `.env`."""

from __future__ import annotations

from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

REPO_ROOT = Path(__file__).resolve().parents[2]
BACKEND_ROOT = Path(__file__).resolve().parents[1]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(str(REPO_ROOT / ".env"), str(BACKEND_ROOT / ".env")),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: str = Field(default="development")
    host: str = Field(default="0.0.0.0")
    port: int = Field(default=8000)
    cors_origins: str = Field(default="*")

    # Storage paths
    data_dir: Path = Field(default=BACKEND_ROOT / "data")
    parkour_dir: Path = Field(default=REPO_ROOT / "assets" / "parkour")
    renderer_dir: Path = Field(default=REPO_ROOT / "renderer")

    # Gemini API (google-genai Interactions API)
    gemini_api_key: str = Field(default="")
    gemini_model: str = Field(default="gemini-4-hydrogen")
    gemini_transcribe_model: str = Field(default="gemini-transcribe-1")
    gemini_tts_model: str = Field(default="gemini-3.8-flash-tts")

    # TTS providers
    default_reel_tts_provider: Literal[
        "elevenlabs_clone", "edge_free", "gemini_tts", "qwen3_local", "mock_ci"
    ] = Field(default="elevenlabs_clone")
    default_story_tts_provider: Literal[
        "elevenlabs_clone", "edge_free", "gemini_tts", "qwen3_local", "mock_ci"
    ] = Field(default="edge_free")
    elevenlabs_api_key: str = Field(default="")
    elevenlabs_model_id: str = Field(default="eleven_multilingual_v2")
    elevenlabs_cleanup_cloned_voices: bool = Field(default=True)

    # Optional local GPU features (isolated behind requirements-gpu.txt)
    enable_demucs: bool = Field(default=False)
    demucs_model: str = Field(default="htdemucs")
    qwen3_tts_model: str = Field(default="Qwen/Qwen3-TTS-12Hz-1.7B-Base")

    # Deterministic offline CI mode
    mock_mode: bool = Field(default=False)

    @property
    def jobs_dir(self) -> Path:
        return self.data_dir / "jobs"

    @property
    def outputs_dir(self) -> Path:
        return self.data_dir / "outputs"

    @property
    def db_path(self) -> Path:
        return self.data_dir / "reelstory.db"

    @property
    def cors_origin_list(self) -> list[str]:
        raw = self.cors_origins.strip()
        if not raw or raw == "*":
            return ["*"]
        return [item.strip() for item in raw.split(",") if item.strip()]

    def ensure_directories(self) -> None:
        self.data_dir.mkdir(parents=True, exist_ok=True)
        self.jobs_dir.mkdir(parents=True, exist_ok=True)
        self.outputs_dir.mkdir(parents=True, exist_ok=True)
        self.parkour_dir.mkdir(parents=True, exist_ok=True)


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    settings = Settings()
    settings.ensure_directories()
    return settings
