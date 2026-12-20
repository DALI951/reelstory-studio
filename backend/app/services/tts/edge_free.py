"""Free CPU TTS provider backed by Microsoft Edge Neural voices (`edge-tts`)."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path
from typing import Optional

from app.models.schema import CharacterGender
from app.services.tts.base import TTSProvider

EDGE_VOICE_POOL: dict[CharacterGender, list[str]] = {
    "female": [
        "en-US-JennyNeural",
        "en-US-AriaNeural",
        "en-US-MichelleNeural",
        "en-GB-SoniaNeural",
    ],
    "male": [
        "en-US-GuyNeural",
        "en-US-AndrewNeural",
        "en-US-ChristopherNeural",
        "en-GB-RyanNeural",
    ],
    "neutral": [
        "en-US-AvaNeural",
        "en-US-BrianNeural",
    ],
}


class EdgeFreeTTSProvider(TTSProvider):
    name = "edge_free"
    supports_cloning = False

    def __init__(self) -> None:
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
            pool = EDGE_VOICE_POOL.get(gender, EDGE_VOICE_POOL["neutral"])
            idx = self._gender_counters.get(gender, 0) % len(pool)
            self._gender_counters[gender] = self._gender_counters.get(gender, 0) + 1
            self._character_voice_map[character_id] = pool[idx]
        return self._character_voice_map[character_id]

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
        del voice_ref_path, style
        import edge_tts

        output_wav_path.parent.mkdir(parents=True, exist_ok=True)
        voice = self._pick_voice(character_id, gender, voice_id)
        tmp_mp3 = output_wav_path.with_suffix(".mp3")

        communicator = edge_tts.Communicate(text=text, voice=voice, rate="+4%")
        await communicator.save(str(tmp_mp3))

        ffmpeg_bin = shutil.which("ffmpeg")
        if not ffmpeg_bin:
            raise RuntimeError("ffmpeg is required to convert edge-tts MP3 output to WAV.")

        try:
            cmd = [
                ffmpeg_bin,
                "-y",
                "-i",
                str(tmp_mp3),
                "-ac",
                "1",
                "-ar",
                "44100",
                "-c:a",
                "pcm_s16le",
                str(output_wav_path),
            ]
            proc = subprocess.run(cmd, capture_output=True, text=True)
            if proc.returncode != 0:
                raise RuntimeError(f"FFmpeg MP3->WAV conversion failed: {proc.stderr.strip()}")
        finally:
            tmp_mp3.unlink(missing_ok=True)

        return output_wav_path
