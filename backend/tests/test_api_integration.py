"""Integration tests for FastAPI routes, SQLite job queue, and end-to-end mock pipelines."""

from __future__ import annotations

import time
from pathlib import Path

from fastapi.testclient import TestClient


def _wait_until_terminal(client: TestClient, job_id: str, timeout_sec: float = 10.0) -> dict:
    deadline = time.monotonic() + timeout_sec
    while time.monotonic() < deadline:
        resp = client.get(f"/api/jobs/{job_id}")
        assert resp.status_code == 200
        body = resp.json()
        if body["status"] in {"completed", "failed"}:
            return body
        time.sleep(0.05)
    raise AssertionError(f"Job {job_id} did not finish within {timeout_sec}s")


def test_health_and_providers_endpoints(test_client: TestClient) -> None:
    health = test_client.get("/health")
    assert health.status_code == 200
    data = health.json()
    assert data["status"] == "ok"
    assert data["gemini_model"] == "gemini-4-hydrogen"
    assert data["mock_mode"] is True

    providers = test_client.get("/api/providers")
    assert providers.status_code == 200
    assert "mock_ci" in providers.json()["all"]
    assert "elevenlabs_clone" in providers.json()["all"]


def test_parkour_upload_and_listing(test_client: TestClient) -> None:
    bad = test_client.post(
        "/api/parkour/upload",
        files={"file": ("notes.txt", b"not a video", "text/plain")},
    )
    assert bad.status_code == 400

    good = test_client.post(
        "/api/parkour/upload",
        files={"file": ("mc_parkour_01.mp4", b"\x00\x00\x00\x18ftypmp42", "video/mp4")},
    )
    assert good.status_code == 201
    assert good.json()["filename"] == "mc_parkour_01.mp4"

    listed = test_client.get("/api/parkour")
    assert listed.status_code == 200
    assert any(c["filename"] == "mc_parkour_01.mp4" for c in listed.json()["clips"])

    sources = test_client.get("/api/parkour/sources")
    assert sources.status_code == 200
    assert len(sources.json()["sources"]) >= 2

    dl = test_client.post(
        "/api/parkour/download-url",
        json={"url": "https://www.youtube.com/shorts/abc123XYZ", "filename": "yt_parkour"},
    )
    assert dl.status_code == 201
    assert dl.json()["filename"] == "yt_parkour.mp4"

    starter = test_client.post("/api/parkour/generate-starter")
    assert starter.status_code == 201
    assert starter.json()["filename"] == "starter_parkour_9x16.mp4"

    deleted = test_client.delete("/api/parkour/yt_parkour.mp4")
    assert deleted.status_code == 200
    assert deleted.json()["deleted"] is True


def test_continue_reel_end_to_end_mock_job(test_client: TestClient) -> None:
    resp = test_client.post(
        "/api/jobs/continue-reel",
        json={
            "reel_url": "https://www.instagram.com/reel/C8TestReel999/",
            "theme": "instagram_dm",
            "tone": "dramatic",
            "stitch_original_reel": True,
            "message_count": 4,
            "skip_render": True,
        },
    )
    assert resp.status_code == 202
    job_id = resp.json()["job_id"]

    final = _wait_until_terminal(test_client, job_id)
    assert final["status"] == "completed", final.get("error")
    assert final["progress"] == 100
    assert final["stage"] == "Completed"
    assert final["output_video_url"] == f"/outputs/{job_id}.mp4"

    manifest_resp = test_client.get(f"/api/jobs/{job_id}/manifest")
    assert manifest_resp.status_code == 200
    manifest = manifest_resp.json()
    assert manifest["job_id"] == job_id
    assert manifest["theme"] == "instagram_dm"
    assert manifest["stitch_original_reel_path"] is not None
    assert len(manifest["characters"]) == 2
    assert all(c["voice_ref_path"] is not None for c in manifest["characters"])
    assert len(manifest["messages"]) == 4

    # Verify output file is served over static /outputs mount
    video_resp = test_client.get(final["output_video_url"])
    assert video_resp.status_code == 200
    assert len(video_resp.content) > 0


def test_create_story_end_to_end_mock_job_and_delete(test_client: TestClient) -> None:
    resp = test_client.post(
        "/api/jobs/create-story",
        json={
            "prompt": "My neighbor accidentally texted me the secret Wi-Fi password to a hidden bunker.",
            "characters": [
                {"name": "Chloe", "gender": "female", "side": "left"},
                {"name": "Marcus", "gender": "male", "side": "right"},
            ],
            "theme": "whatsapp",
            "tone": "funny",
            "tts_provider": "mock_ci",
            "message_count": 5,
            "skip_render": True,
        },
    )
    assert resp.status_code == 202
    job_id = resp.json()["job_id"]

    final = _wait_until_terminal(test_client, job_id)
    assert final["status"] == "completed", final.get("error")
    assert final["progress"] == 100

    manifest = test_client.get(f"/api/jobs/{job_id}/manifest").json()
    assert manifest["theme"] == "whatsapp"
    assert manifest["stitch_original_reel_path"] is None
    assert len(manifest["messages"]) == 5
    for msg in manifest["messages"]:
        assert Path(msg["audio_path"]).exists()

    jobs = test_client.get("/api/jobs").json()
    assert any(j["job_id"] == job_id for j in jobs)

    deleted = test_client.delete(f"/api/jobs/{job_id}")
    assert deleted.status_code == 200
    assert test_client.get(f"/api/jobs/{job_id}").status_code == 404


def test_unlimited_custom_script_prompt_and_keys_api(test_client: TestClient) -> None:
    tmpl = test_client.get("/api/prompt-template?topic=Haunted+elevator&tone=horror")
    assert tmpl.status_code == 200
    assert "Haunted elevator" in tmpl.json()["prompt"]
    assert "NO message limit" in tmpl.json()["prompt"]

    # 35 messages (> old 20/30 cap!) in plain Speaker: text format
    long_dialogue = "\n".join(
        f"{'Maya' if i % 2 == 0 else 'Alex'}: Message number {i + 1} keeping the story going!"
        for i in range(35)
    )
    resp = test_client.post(
        "/api/jobs/create-from-script",
        json={
            "raw_script": long_dialogue,
            "theme": "imessage",
            "tts_provider": "mock_ci",
            "skip_render": True,
        },
    )
    assert resp.status_code == 202
    job_id = resp.json()["job_id"]
    final = _wait_until_terminal(test_client, job_id)
    assert final["status"] == "completed", final.get("error")

    manifest = test_client.get(f"/api/jobs/{job_id}/manifest").json()
    assert len(manifest["messages"]) == 35

    # Keys API roundtrip
    save = test_client.post(
        "/api/config/keys",
        json={"gemini_api_key": "test-gem-key", "gemini_model": "gemini-3.8-flash"},
    )
    assert save.status_code == 200
    assert save.json()["has_gemini_key"] is True
    assert save.json()["gemini_model"] == "gemini-3.8-flash"

    status = test_client.get("/api/config/keys").json()
    assert status["has_gemini_key"] is True
    assert status["has_elevenlabs_key"] is False
