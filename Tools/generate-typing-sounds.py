#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Vorssaint
"""Regenerate Tina's original synthesized typing sounds. No input audio or dependencies."""
from __future__ import annotations

import json
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "Resources" / "TypingSounds"
RATE = 48_000

# Each pair shapes the pitch and body decay of one mechanical gesture.
GESTURES = {
    "keyboard": {
        "default": (980, 0.0053),
        "large": (590, 0.0081),
        "navigation": (1_280, 0.0043),
        "modifier": (790, 0.0066),
    },
    "mouse": {"left": (1_940, 0.0038), "right": (1_650, 0.0044)},
}


def write_sample(path: Path, pitch: float, decay: float, released: bool, seed: int) -> None:
    noise = random.Random(seed)
    phase = noise.uniform(-math.pi, math.pi)
    pitch *= noise.uniform(0.91, 1.09) * (1.18 if released else 1)
    decay *= noise.uniform(0.90, 1.10) * (0.78 if released else 1)
    previous = 0.0
    samples = []
    duration = 0.035 if released else 0.043
    for index in range(round(RATE * duration)):
        t = index / RATE
        n = noise.uniform(-1, 1)
        tick = (n - previous * 0.82) * math.exp(-t / 0.0022)
        previous = n
        body = math.exp(-t / decay) * (
            0.46 * math.sin(math.tau * pitch * t + phase)
            + 0.22 * math.sin(math.tau * pitch * 2.29 * t)
            + 0.09 * math.sin(math.tau * pitch * 3.77 * t)
        )
        shoulder = max(0.0, t - 0.004)
        tail = (0.11 * math.exp(-shoulder / 0.0026) * math.sin(math.tau * pitch * 0.66 * shoulder))
        window = min(1.0, t / 0.0005, (duration - t) / 0.004)
        signal = (0.25 * tick + body + tail) * window * (0.30 if released else 0.44)
        samples.append(round(32_767 * signal))
    with wave.open(str(path), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(struct.pack(f"<{len(samples)}h", *samples))


def main() -> None:
    for category, gestures in GESTURES.items():
        folder = ROOT / category.title()
        folder.mkdir(parents=True, exist_ok=True)
        sounds = {}
        for gesture, (pitch, decay) in gestures.items():
            pairs = {}
            for name, released in (("down", False), ("up", True)):
                names = [
                    f"{gesture}-{name}-{index}.wav"
                    for index in range(1, 3 if not released or gesture == "default" else 2)
                ]
                for filename in names:
                    seed = int.from_bytes(f"Tina factory 2026:{category}:{filename}".encode(), "big")
                    write_sample(folder / filename, pitch, decay, released, seed)
                pairs[name] = names
            sounds[gesture] = pairs
        config = {
            "id": {
                "keyboard": "4023c54d-9bd3-44cc-bdda-b935f2411ce7",
                "mouse": "22bd3b6b-70a8-4613-b5be-06fdf793d020",
            }[category],
            "metadata": {
                "name": "Tina",
                "brand": "Tina",
                "author": "Tina contributors",
                "category": category,
                "supportsKeyUp": True,
            },
            "license": {"type": "CC0-1.0", "url": "https://creativecommons.org/publicdomain/zero/1.0/"},
            "sounds": sounds,
        }
        (folder / "config.json").write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
