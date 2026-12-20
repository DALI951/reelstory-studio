"""Expressive Gemini 3.8 Flash TTS provider using the google-genai Interactions API (v1beta)."""

from __future__ import annotations

import asyncio
import base64
from pathlib import Path
from typing import Optional

from app.config import Settings
from app.models.schema import CharacterGender
from app.services.tts.base import TTSProvider

GEMINI_VOICE_POOL: dict[CharacterGender, list[str]] = {
    "female": ["Kore", "Aoede", "Leda", "Zephyr"],
    "male": ["Puck", "Charon", "Fenrir", "Orus"],
    "neutral": ["Zephyr", "Puck"],
}


class GeminiTTSProvider(TTSProvider):
    name = "gemini_tts"
    supports_cloning = False

    def __init__(self, settings: Settings) -> None:
        self.api_key = settings.gemini_api_key
        self.model = settings.gemini_tts_model
        self._character_voice_map: dict[str, str] = {}
        self._gender_counters: dict[CharacterGender, int] = {"female": 0, "male": 0, "neutral": 0}

    def _pick_voice(
        self,
        character_id: str,
        gender: CharacterGender,
        voice_id: Optional[str],
    ) -> str:
        if voice_id:
            return voice_id
        if character_id not in self._character_voice_map:
            pool = GEMINI_VOICE_POOL.get(gender, GEMINI_VOICE_POOL["neutral"])
            idx = self._gender_counters.get(gender, 0) % len(pool)
            self._gender_counters[gender] = self._gender_counters.get(gender, 0) + 1
            self._character_voice_map[character_id] = pool[idx]
        return self._character_voice_map[character_id]

    def _synthesize_sync(
        self,
        *,
        text: str,
        output_wav_path: Path,
        voice: str,
        style: Optional[str],
    ) -> Path:
        if not self.api_key:
            raise RuntimeError("GEMINI_API_KEY is required to use the gemini_tts provider.")

        from google import genai

        client = genai.Client(
            api_key=self.api_key,
            http_options={"api_version": "v1beta"},
        )
        content_item: dict[str, object] = {"type": "text", "text": text}
        if style:
            content_item["annotations"] = [{"type": "speech_metadata", "style": style}]

        interaction = client.interactions.create(
            model=self.model,
            input=[{"type": "user_input", "content": [content_item]}],
            response_format={"type": "audio"},
            generation_config={"speech_config": [{"voice": voice}]},
        )
        if not interaction.output_audio or not interaction.output_audio.data:
            raise RuntimeError("Gemini TTS returned no audio output.")

        output_wav_path.parent.mkdir(parents=True, exist_ok=True)
        output_wav_path.write_bytes(base64.b64decode(interaction.output_audio.data))
        return output_wav_path

    async def synthesize(
        self,
        *,
        text: str,
        output_wav_path: Path,
        character_id: str,
        gender: CharacterGender = "neutral",
        voice_ref_path: Optional[str] = None,
        voice_id: Optional[str] = None,
        style: Optional[str] = None,
    ) -> Path:
        del voice_ref_path
        voice = self._pick_voice(character_id, gender, voice_id)
        return await asyncio.to_thread(
            self._synthesize_sync,
            text=text,
            output_wav_path=output_wav_path,
            voice=voice,
            style=style,
        )
