#!/usr/bin/env python3
"""Generate Media/SquareMinimap/*.tga - the square minimap's border and mask.

The border is the minimap ring's bronze band laid out as a square with rounded
corners. WoW Forever's ring isn't in the client's art export, so its band was
measured off an in-game screenshot instead: radial profiles from all around the
ring, away from the ornaments and buttons, give the colors below, outside edge
first. Each step is one UI unit, the same as one texel of the 253x253 ring.

Textures are drawn at SCALE texels per UI unit, supersampled, so the rounded
corners stay smooth:

  Corner.tga  the top left corner piece, mirrored in game for the other three
  Edge.tga    a strip across the top edge, stretched along each side in game
  Mask.tga    the map's mask: white rounded square, corners hidden under the band

Usage:  python tools/build_square_minimap.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import texio

SCALE = 4           # texels per UI unit
PAD = 2             # units of soft shadow outside the frame edge
PIECE = 16          # units each corner piece covers, shadow pad included
RADIUS = 12         # outer corner radius, in units

# The ring's band, outside in: dark outline, bright bevel, bronze falling off, dark inner line.
BAND = [
    (0x2A, 0x16, 0x06),
    (0xC4, 0xAB, 0x83),
    (0xB3, 0x96, 0x69),
    (0xA3, 0x82, 0x5A),
    (0x95, 0x74, 0x4D),
    (0x7A, 0x5D, 0x41),
    (0x3A, 0x2A, 0x1E),
]
WIDTH = len(BAND)   # band thickness in units; the map runs under its middle

MASK_SIZE = 256
SAMPLES = 4         # supersamples per texel along each axis


def band(d):
    """Color and alpha at depth d units inside the frame's outer edge."""
    if d < 0:
        a = max(0.0, 0.55 * (1 + d / PAD))      # soft shadow outside
        return (0, 0, 0, a)
    if d >= WIDTH:
        return (0, 0, 0, 0.0)
    # Blend between the measured rows, each taken at the middle of its unit, so the bevel shades smoothly.
    f = min(max(d - 0.5, 0.0), WIDTH - 1.0)
    i = min(int(f), WIDTH - 2)
    t = f - i
    lo, hi = BAND[i], BAND[i + 1]
    return tuple(lo[k] + (hi[k] - lo[k]) * t for k in range(3)) + (1.0,)


def corner_depth(x, y):
    """Depth inside a rounded corner whose outer edge runs along x = 0 and y = 0."""
    if x < RADIUS and y < RADIUS:
        return RADIUS - math.hypot(RADIUS - x, RADIUS - y)
    return min(x, y)


def render(width, height, depth):
    rows = []
    for ty in range(height):
        row = []
        for tx in range(width):
            r = g = b = a = 0.0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    ux = (tx + (sx + 0.5) / SAMPLES) / SCALE - PAD
                    uy = (ty + (sy + 0.5) / SAMPLES) / SCALE - PAD
                    cr, cg, cb, ca = band(depth(ux, uy))
                    r += cr * ca
                    g += cg * ca
                    b += cb * ca
                    a += ca
            n = SAMPLES * SAMPLES
            if a > 0:
                row.append((round(r / a), round(g / a), round(b / a), round(255 * a / n)))
            else:
                row.append((0, 0, 0, 0))
        rows.append(row)
    return rows


def mask(map_size_units):
    """White rounded square. The map's corner radius is the band's, less the part of the band the map runs under."""
    inset = WIDTH / 2
    radius = (RADIUS - inset) / map_size_units * MASK_SIZE
    rows = []
    for ty in range(MASK_SIZE):
        row = []
        for tx in range(MASK_SIZE):
            hits = 0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    x = tx + (sx + 0.5) / SAMPLES
                    y = ty + (sy + 0.5) / SAMPLES
                    dx = max(radius - x, 0, x - (MASK_SIZE - radius))
                    dy = max(radius - y, 0, y - (MASK_SIZE - radius))
                    if dx * dx + dy * dy <= radius * radius:
                        hits += 1
            v = round(255 * hits / (SAMPLES * SAMPLES))
            row.append((255, 255, 255, v))
        rows.append(row)
    return rows


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    dest = os.path.normpath(os.path.join(here, os.pardir, "Media", "SquareMinimap"))
    os.makedirs(dest, exist_ok=True)

    size = PIECE * SCALE
    texio.write_tga(os.path.join(dest, "Corner.tga"), render(size, size, corner_depth))
    texio.write_tga(os.path.join(dest, "Edge.tga"), render(8, size, lambda x, y: y))
    # The map fills the ring's 253 unit square, less half the band on each side.
    texio.write_tga(os.path.join(dest, "Mask.tga"), mask(253 - WIDTH))
    print(f"Corner.tga {size}x{size}, Edge.tga 8x{size}, Mask.tga {MASK_SIZE}x{MASK_SIZE}")


if __name__ == "__main__":
    main()
