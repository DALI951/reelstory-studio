"""ElevenLabs Instant Voice Cloning (IVC) + TTS provider for CPU cloud hosts."""

from __future__ import annotations

import logging
import shutil
import subprocess
from pathlib import Path
from typing import Optional

import httpx

from app.config import Settings
from app.models.schema import CharacterGender
from app.services.tts.base import TTSProvider

logger = logging.getLogger(__name__)

# Prebuilt ElevenLabs voice IDs used when no voice_ref_path is supplied
DEFAULT_ELEVENLABS_VOICES: dict[CharacterGender, str] = {
    "female": "21m00Tcm4TlvDq8ikWAM",  # Rachel
    "male": "TxGEqnHWrfWFTfGW9XjX",    # Josh
    "neutral": "EXAVITQu4vr4xnSDxMaL", # Bella
}


class ElevenLabsCloneProvider(TTSProvider):
    name = "elevenlabs_clone"
    supports_cloning = True

    def __init__(self, settings: Settings) -> None:
        self.api_key = settings.elevenlabs_api_key
        self.model_id = settings.elevenlabs_model_id
        self.cleanup_cloned = settings.elevenlabs_cleanup_cloned_voices
        self.base_url = "https://api.elevenlabs.io/v1"
        self._cloned_voices: dict[str, str] = {}

    def _headers(self) -> dict[str, str]:
        if not self.api_key:
            raise RuntimeError(
                "ELEVENLABS_API_KEY is not set. Configure it in .env or choose edge_free / gemini_tts / mock_ci."
            )
        return {"xi-api-key": self.api_key}

    async def _get_or_clone_voice(
        self,
        *,
        client: httpx.AsyncClient,
        character_id: str,
        gender: CharacterGender,
        voice_ref_path: Optional[str],
        voice_id: Optional[str],
    ) -> str:
        if voice_id:
            return voice_id
        if voice_ref_path and Path(voice_ref_path).exists():
            cache_key = str(Path(voice_ref_path).resolve())
            if cache_key in self._cloned_voices:
                return self._cloned_voices[cache_key]

            ref_file = Path(voice_ref_path)
            with ref_file.open("rb") as fh:
                files = [("files", (ref_file.name, fh.read(), "audio/wav"))]
            resp = await client.post(
                f"{self.base_url}/voices/add",
                headers=self._headers(),
                data={
                    "name": f"reelstory_{character_id}_{ref_file.stem}",
                    "description": "Temporary ReelStory Studio speaker voice clone",
                },
                files=files,
                timeout=60.0,
            )
            resp.raise_for_status()
            cloned_id = resp.json()["voice_id"]
            self._cloned_voices[cache_key] = cloned_id
            return cloned_id

        return DEFAULT_ELEVENLABS_VOICES.get(gender, DEFAULT_ELEVENLABS_VOICES["neutral"])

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
        del style  # ElevenLabs style is controlled via voice_settings
        output_wav_path.parent.mkdir(parents=True, exist_ok=True)

        async with httpx.AsyncClient() as client:
            resolved_voice_id = await self._get_or_clone_voice(
                client=client,
                character_id=character_id,
                gender=gender,
                voice_ref_path=voice_ref_path,
                voice_id=voice_id,
            )
            resp = await client.post(
                f"{self.base_url}/text-to-speech/{resolved_voice_id}",
                headers={**self._headers(), "Accept": "audio/mpeg", "Content-Type": "application/json"},
                json={
                    "text": text,
                    "model_id": self.model_id,
                    "voice_settings": {
                        "stability": 0.45,
                        "similarity_boost": 0.82,
                        "style": 0.35,
                        "use_speaker_boost": True,
                    },
                },
                timeout=60.0,
            )
            resp.raise_for_status()

        tmp_mp3 = output_wav_path.with_suffix(".mp3")
        tmp_mp3.write_bytes(resp.content)
        try:
            _convert_mp3_to_wav(tmp_mp3, output_wav_path)
        finally:
            tmp_mp3.unlink(missing_ok=True)
        return output_wav_path

    async def cleanup(self) -> None:
        if not self.cleanup_cloned or not self._cloned_voices or not self.api_key:
            return
        async with httpx.AsyncClient() as client:
            for cloned_id in list(self._cloned_voices.values()):
                try:
                    await client.delete(
                        f"{self.base_url}/voices/{cloned_id}",
                        headers=self._headers(),
                        timeout=20.0,
                    )
                except Exception as exc:
                    logger.warning("Failed to delete temporary ElevenLabs voice %s: %s", cloned_id, exc)
        self._cloned_voices.clear()


def _convert_mp3_to_wav(mp3_path: Path, wav_path: Path) -> None:
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError("ffmpeg is required to transcode TTS audio to WAV.")
    cmd = [
        ffmpeg_bin,
        "-y",
        "-i",
        str(mp3_path),
        "-ac",
        "1",
        "-ar",
        "44100",
        "-c:a",
        "pcm_s16le",
        str(wav_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"FFmpeg MP3->WAV conversion failed: {proc.stderr.strip()}")
