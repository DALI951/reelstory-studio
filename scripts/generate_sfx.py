#!/usr/bin/env python3
"""Procedurally generate crisp iOS/messaging-style pop_in.wav and pop_out.wav SFX files."""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path


def _write_chirp_wav(
    path: Path,
    *,
    f_start: float,
    f_end: float,
    duration_sec: float,
    sample_rate: int = 44100,
    amplitude: float = 0.42,
) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    num_samples = int(sample_rate * duration_sec)
    frames = bytearray()
    phase = 0.0

    for i in range(num_samples):
        t = i / sample_rate
        progress = i / max(1, num_samples - 1)
        # Smooth exponential-like pitch glide
        freq = f_start + (f_end - f_start) * (progress ** 0.75)
        phase += 2.0 * math.pi * freq / sample_rate

        # Fast attack (6ms) and clean exponential decay envelope
        attack = min(1.0, t / 0.006)
        decay = math.exp(-progress * 5.2)
        # Fundamental + subtle second harmonic for a soft glassy pop
        sample = amplitude * attack * decay * (
            0.82 * math.sin(phase) + 0.18 * math.sin(2.0 * phase)
        )
        clamped = max(-1.0, min(1.0, sample))
        frames.extend(struct.pack("<h", int(clamped * 32767)))

    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(bytes(frames))


def generate_sfx_files(sfx_dir: Path) -> tuple[Path, Path]:
    pop_in = sfx_dir / "pop_in.wav"
    pop_out = sfx_dir / "pop_out.wav"

    # Incoming message: bright upward soft pop (520 Hz -> 940 Hz, 110 ms)
    _write_chirp_wav(pop_in, f_start=520.0, f_end=940.0, duration_sec=0.11, amplitude=0.40)
    # Outgoing message: crisp higher swoosh-pop (680 Hz -> 1180 Hz, 95 ms)
    _write_chirp_wav(pop_out, f_start=680.0, f_end=1180.0, duration_sec=0.095, amplitude=0.38)
    return pop_in, pop_out


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    sfx_dir = repo_root / "renderer" / "public" / "sfx"
    pop_in, pop_out = generate_sfx_files(sfx_dir)
    print(f"Generated {pop_in} ({pop_in.stat().st_size} bytes)")
    print(f"Generated {pop_out} ({pop_out.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
