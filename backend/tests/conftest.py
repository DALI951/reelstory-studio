"""Shared pytest fixtures for ReelStory Studio backend tests."""

from __future__ import annotations

from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


@pytest.fixture
def test_settings(tmp_path: Path) -> Settings:
    settings = Settings(
        app_env="test",
        data_dir=tmp_path / "data",
        parkour_dir=tmp_path / "parkour",
        renderer_dir=Path(__file__).resolve().parents[2] / "renderer",
        mock_mode=True,
        gemini_api_key="",
        elevenlabs_api_key="",
        enable_demucs=False,
    )
    settings.ensure_directories()
    return settings


@pytest.fixture
def test_client(test_settings: Settings) -> TestClient:
    app = create_app(settings=test_settings)
    with TestClient(app) as client:
        yield client
