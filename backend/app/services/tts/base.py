"""Abstract base interface for pluggable TTS & voice-cloning providers."""

from __future__ import annotations

from abc import ABC, abstractmethod
from pathlib import Path
from typing import Optional

from app.models.schema import CharacterGender


class TTSProvider(ABC):
    """Base contract implemented by every ReelStory Studio TTS backend."""

    name: str = "base"
    supports_cloning: bool = False

    @abstractmethod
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
        """Synthesize speech for `text` and write a valid `.wav` file to `output_wav_path`."""

    async def cleanup(self) -> None:
        """Optional hook to release temporary cloned voices or GPU resources after a job."""
        return None
