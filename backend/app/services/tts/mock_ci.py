"""Pure-Python deterministic WAV generator for CI tests and zero-key smoke renders."""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path
from typing import Optional

from app.models.schema import CharacterGender
from app.services.tts.base import TTSProvider


class MockCITTSProvider(TTSProvider):
    """Generates real playable PCM WAV clips using only Python's standard `wave` module."""

    name = "mock_ci"
    supports_cloning = True

    def __init__(self, sample_rate: int = 24000) -> None:
        self.sample_rate = sample_rate

    def _base_frequency(self, character_id: str, gender: CharacterGender) -> float:
        offset = (sum(ord(ch) for ch in character_id) % 5) * 18.0
        if gender == "female":
            return 340.0 + offset
        if gender == "male":
            return 190.0 + offset
        return 260.0 + offset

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
        del voice_ref_path, voice_id, style
        output_wav_path.parent.mkdir(parents=True, exist_ok=True)

        # Deterministic duration between 0.65s and 1.85s based on character count
        word_count = max(1, len(text.split()))
        duration_sec = round(max(0.65, min(1.85, 0.45 + word_count * 0.11)), 3)
        num_samples = int(self.sample_rate * duration_sec)
        base_freq = self._base_frequency(character_id, gender)

        frames = bytearray()
        for i in range(num_samples):
            t = i / self.sample_rate
            # Subtle cadence modulation so the tone resembles speech syllables
            envelope = 0.55 + 0.45 * math.sin(2.0 * math.pi * 4.5 * t)
            fade_in = min(1.0, t / 0.025)
            fade_out = min(1.0, max(0.0, (duration_sec - t) / 0.035))
            pitch = base_freq * (1.0 + 0.04 * math.sin(2.0 * math.pi * 2.1 * t))
            sample = 0.28 * fade_in * fade_out * envelope * (
                0.75 * math.sin(2.0 * math.pi * pitch * t)
                + 0.25 * math.sin(4.0 * math.pi * pitch * t)
            )
            clamped = max(-1.0, min(1.0, sample))
            frames.extend(struct.pack("<h", int(clamped * 32767)))

        with wave.open(str(output_wav_path), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(self.sample_rate)
            wf.writeframes(bytes(frames))

        return output_wav_path
