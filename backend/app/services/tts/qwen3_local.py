"""Optional local GPU voice-cloning provider backed by Qwen3-TTS (`requirements-gpu.txt`)."""

from __future__ import annotations

import asyncio
from pathlib import Path
from typing import Any, Optional

from app.config import Settings
from app.models.schema import CharacterGender
from app.services.tts.base import TTSProvider


class Qwen3LocalTTSProvider(TTSProvider):
    name = "qwen3_local"
    supports_cloning = True

    def __init__(self, settings: Settings) -> None:
        self.model_id = settings.qwen3_tts_model
        self._model: Any = None

    def _ensure_model(self) -> Any:
        if self._model is not None:
            return self._model
        try:
            import torch
            from qwen_tts import Qwen3TTSModel
        except ImportError as exc:
            raise RuntimeError(
                "qwen3_local provider requires optional GPU dependencies. "
                "Install them with: pip install -r backend/requirements-gpu.txt"
            ) from exc

        device = "cuda:0" if torch.cuda.is_available() else "cpu"
        dtype = torch.bfloat16 if torch.cuda.is_available() else torch.float32
        self._model = Qwen3TTSModel.from_pretrained(
            self.model_id,
            device_map=device,
            dtype=dtype,
        )
        return self._model

    def _synthesize_sync(
        self,
        *,
        text: str,
        output_wav_path: Path,
        voice_ref_path: Optional[str],
    ) -> Path:
        import soundfile as sf

        model = self._ensure_model()
        output_wav_path.parent.mkdir(parents=True, exist_ok=True)

        if voice_ref_path and Path(voice_ref_path).exists():
            wavs, sr = model.generate_voice_clone(
                text=text,
                language="English",
                ref_audio=str(voice_ref_path),
                x_vector_only_mode=True,
            )
        else:
            wavs, sr = model.generate_custom_voice(
                text=text,
                language="English",
                speaker="Vivian",
            )

        sf.write(str(output_wav_path), wavs[0], sr)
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
        del character_id, gender, voice_id, style
        return await asyncio.to_thread(
            self._synthesize_sync,
            text=text,
            output_wav_path=output_wav_path,
            voice_ref_path=voice_ref_path,
        )
