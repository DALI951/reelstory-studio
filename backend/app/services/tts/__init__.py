"""TTS provider registry and factory."""

from __future__ import annotations

import importlib.util

from app.config import Settings
from app.models.schema import TTSProviderName
from app.services.tts.base import TTSProvider
from app.services.tts.edge_free import EdgeFreeTTSProvider
from app.services.tts.elevenlabs_clone import ElevenLabsCloneProvider
from app.services.tts.gemini_tts import GeminiTTSProvider
from app.services.tts.mock_ci import MockCITTSProvider
from app.services.tts.qwen3_local import Qwen3LocalTTSProvider


def get_tts_provider(provider_name: TTSProviderName, settings: Settings) -> TTSProvider:
    if settings.mock_mode or provider_name == "mock_ci":
        return MockCITTSProvider()
    if provider_name == "elevenlabs_clone":
        return ElevenLabsCloneProvider(settings)
    if provider_name == "edge_free":
        return EdgeFreeTTSProvider()
    if provider_name == "gemini_tts":
        return GeminiTTSProvider(settings)
    if provider_name == "qwen3_local":
        return Qwen3LocalTTSProvider(settings)
    raise ValueError(f"Unsupported TTS provider: {provider_name!r}")


def list_available_tts_providers(settings: Settings) -> list[str]:
    providers = ["edge_free", "mock_ci"]
    if settings.elevenlabs_api_key:
        providers.insert(0, "elevenlabs_clone")
    if settings.gemini_api_key:
        providers.append("gemini_tts")
    if importlib.util.find_spec("qwen_tts") is not None:
        providers.append("qwen3_local")
    return providers
