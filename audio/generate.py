"""Generate the original, short PCM interface cues used by the Defold game."""

import math
import struct
import wave
from pathlib import Path

RATE = 22050
ROOT = Path(__file__).resolve().parent


def write_cue(name: str, notes: list[tuple[float, float, float]]) -> None:
    samples: list[int] = []
    for frequency, seconds, volume in notes:
        count = round(seconds * RATE)
        for i in range(count):
            t = i / RATE
            envelope = min(1.0, i / (RATE * 0.008)) * max(0.0, 1 - i / count) ** 1.4
            tone = math.sin(2 * math.pi * frequency * t)
            tone += 0.18 * math.sin(2 * math.pi * frequency * 2 * t)
            samples.append(round(32767 * volume * envelope * tone))
    with wave.open(str(ROOT / f"{name}.wav"), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(struct.pack(f"<{len(samples)}h", *samples))


write_cue("tap", [(540, 0.07, 0.25)])
write_cue("path", [(410, 0.09, 0.23), (620, 0.13, 0.23)])
write_cue("surprise", [(390, 0.12, 0.24), (290, 0.17, 0.22)])
