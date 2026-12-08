#!/usr/bin/env python3
"""Synthesize the four economy cues. Run once; the wav files are committed."""

import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")


def _env(i, n, attack, release):
    if n <= 1:
        return 0.0
    attack_n = max(1.0, attack * RATE)
    release_n = max(1.0, release * RATE)
    rise = min(1.0, i / attack_n)
    fall = min(1.0, (n - 1 - i) / release_n)
    return rise * fall


def tone(freq, dur, vol=0.4, attack=0.006, release=0.08, harm=0.25):
    n = max(1, int(RATE * dur))
    out = []
    for i in range(n):
        t = i / RATE
        sample = math.sin(2.0 * math.pi * freq * t)
        sample += harm * math.sin(2.0 * math.pi * freq * 2.0 * t)
        out.append(sample * vol * _env(i, n, attack, release))
    return out


def drop(start, dur, vol=0.45):
    n = max(1, int(RATE * dur))
    out = []
    for i in range(n):
        t = i / RATE
        freq = start * (1.0 - 0.55 * (t / dur))
        sample = math.sin(2.0 * math.pi * freq * t)
        out.append(sample * vol * _env(i, n, 0.004, dur * 0.45))
    return out


def noise(dur, vol=0.08):
    rng = random.Random(7)
    n = max(1, int(RATE * dur))
    out = []
    for i in range(n):
        out.append((rng.random() * 2.0 - 1.0) * vol * _env(i, n, 0.002, dur * 0.5))
    return out


def silence(dur):
    return [0.0] * int(RATE * dur)


def concat(parts):
    out = []
    for part in parts:
        out.extend(part)
    return out


def mix_at(base, extra, at):
    start = int(RATE * at)
    for i, sample in enumerate(extra):
        index = start + i
        if index >= len(base):
            base.append(0.0)
        base[index] += sample
    return base


def write(name, samples):
    peak = max(abs(sample) for sample in samples) if samples else 1.0
    scale = 0.9 / peak if peak > 0.9 else 1.0
    path = os.path.join(OUT, name)
    with wave.open(path, "w") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        frames = b"".join(
            struct.pack("<h", max(-32767, min(32767, int(sample * scale * 32767))))
            for sample in samples
        )
        handle.writeframes(frames)
    print(path)


def main():
    os.makedirs(OUT, exist_ok=True)
    coin = concat([
        tone(988.0, 0.09, 0.5, 0.003, 0.07, 0.35),
        silence(0.018),
        tone(1318.0, 0.18, 0.46, 0.003, 0.12, 0.4),
    ])
    write("coin_pickup.wav", coin)

    drink = concat([
        drop(420.0, 0.11, 0.5),
        silence(0.03),
        drop(360.0, 0.16, 0.42),
    ])
    mix_at(drink, noise(0.1, 0.05), 0.0)
    mix_at(drink, noise(0.1, 0.04), 0.14)
    write("potion_drink.wav", drink)

    buy = concat([
        tone(784.0, 0.07, 0.35, 0.004, 0.05, 0.2),
        silence(0.01),
        tone(1046.0, 0.14, 0.4, 0.004, 0.09, 0.3),
    ])
    write("shop_buy.wav", buy)

    opened = concat([
        tone(659.0, 0.1, 0.32, 0.008, 0.08, 0.15),
        silence(0.02),
        tone(880.0, 0.16, 0.3, 0.008, 0.12, 0.2),
    ])
    write("shop_open.wav", opened)


if __name__ == "__main__":
    main()
