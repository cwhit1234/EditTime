#!/usr/bin/env python3
"""Generate Media/TotemGlow/*.tga - the round glow for Totem Range Warning.

Blizzard's spell alert glow is drawn for square action buttons, so the totem
timers get a round one sized to their ring instead. Blizzard's TotemButtonTemplate
gives the ring (UI-HUD-UnitFrame-TotemFrame) 30x30 units around a 22 unit icon,
so the ring's band runs from a radius of about 11 to 15 units.

Both textures are white with soft alpha and are tinted red in game, and cover
SIZE x SIZE units centered on the ring:

  Ring.tga   a soft glow hugging the ring, strongest just inside its outer edge,
             falling off quickly toward the icon and slowly outward
  Spark.tga  two bright comets on the ring with fading tails, turned around it
             by an animation in game

Usage:  python tools/build_totem_glow.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import texio

SIZE = 44          # units covered by each texture
PIXELS = 128       # texture size
PEAK = 14.0        # radius of the glow's brightest point, in units
INNER = 1.6        # how fast the glow falls off toward the icon
OUTER = 3.4        # how fast it falls off outward
SPARK_WIDTH = 1.4  # radial softness of the comets
TAIL = math.radians(140)  # length of each comet's tail
HEAD = math.radians(14)   # soft lead-in ahead of each comet's head
SAMPLES = 4        # supersampling per axis

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media", "TotemGlow")


def ring_alpha(r):
    d = r - PEAK
    width = OUTER if d > 0 else INNER
    return math.exp(-(d / width) ** 2)


def spark_alpha(r, angle):
    radial = math.exp(-((r - (PEAK + 0.5)) / SPARK_WIDTH) ** 2)
    best = 0.0
    for head in (0.0, math.pi):
        # How far behind the comet's head this point is, going against the spin.
        behind = (head - angle) % (2 * math.pi)
        if behind <= TAIL:
            best = max(best, (1 - behind / TAIL) ** 2)
        ahead = (angle - head) % (2 * math.pi)
        if ahead <= HEAD:
            best = max(best, math.cos(ahead / HEAD * math.pi / 2) ** 2)
    return radial * best


def render(alpha_at):
    units_per_pixel = SIZE / PIXELS
    rows = []
    for py in range(PIXELS):
        row = []
        for px in range(PIXELS):
            total = 0.0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    x = (px + (sx + 0.5) / SAMPLES) * units_per_pixel - SIZE / 2
                    y = (py + (sy + 0.5) / SAMPLES) * units_per_pixel - SIZE / 2
                    total += alpha_at(math.hypot(x, y), math.atan2(-y, x))
            a = round(255 * min(1.0, total / (SAMPLES * SAMPLES)))
            row.append((255, 255, 255, a))
        rows.append(row)
    return rows


def main():
    os.makedirs(OUT, exist_ok=True)
    texio.write_tga(os.path.join(OUT, "Ring.tga"), render(lambda r, a: ring_alpha(r)))
    texio.write_tga(os.path.join(OUT, "Spark.tga"), render(spark_alpha))
    print("wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
