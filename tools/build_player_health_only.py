#!/usr/bin/env python3
"""Generate Media/PlayerHealthOnly/Frame.tga - a bronze Player Frame with one opening instead of two.

WoW Forever's Player Frame art is drawn from a file the client's art export doesn't include. HUD/UIUnitFrame2x holds
the round ring unit frame it's made from, in grey and gold with the ring on the right. This script cuts that frame
out whole (ring included), removes the line between the health and power bar openings, turns it so the ring is on
the left like Forever's, and recolors it bronze. For Only Show Health Bar, Features/PlayerHealthOnly.lua draws this
copy in place of Blizzard's frame art, with the ring around the portrait and the health bar filling the opening.

The line is two bright rows with shading above and below it (rows TOP+1 .. BOTTOM-1). In the opening, each column
there is rebuilt as a blend of the plain opening just above and just below, so the opening's own shading carries
straight through. The left border continues straight down. Where the line runs into the ring, only its grey and
black pixels are replaced; the ring is kept.

The power bar's opening curved in under the ring, further left than the health bar's straight edge, so the joined
opening had a curved corner below the ring. That corner is painted over: each of its columns continues the ring
straight down from the row just above the corner (one row for all, so the edge reads as one band), so the ring's right edge drops straight to the bottom border and the
opening is as straight at the ring as Blizzard's health bar opening.

The opening is then cleared. On the sheet it holds a see-through black (alpha 102, darker toward its edges, its inner
shadow), and the frame art is drawn over the health bar, so that black dimmed the bar and left dark bands around
it. Cleared, the bar fills the opening right up to the bronze; Features/PlayerHealthOnly.lua puts the same black
under the bar instead, for the empty part.

Bronze: the colors come from Forever's own bronze art, the action button borders on HUD/UIActionBar2xc60 (the sheet
with the bronze gryphons). Their pixels are grouped by brightness, and the median color of each group becomes the
color for that brightness, so shadows, faces and bevels get the bronze Blizzard painted at the same brightness.
Every pixel of the frame brighter than the dark openings is recolored by its brightness, the gold ring too, so the
whole frame is one bronze. The dark openings are copied unchanged.

Three more textures are cut to the same frame, so everything Blizzard draws on the frame fits it:
  Glow.tga    the combat and threat glow (Blizzard's FrameFlash): a soft glow outside the frame's outline
  Status.tga  the resting and in-combat pulse (Blizzard's StatusTexture): a glow inside the ring and on the name plate
  Mask.tga    the health bar trim (Blizzard's HealthBarMask, which also trims incoming heals and absorbs): white
              exactly where the opening is
They're white, because Blizzard tints the glows itself. They share one layout: the frame's top left corner is PAD pixels
in from the texture's top left corner, and the whole 512x256 texture is used.

The source is the art export the client writes with "ExportInterfaceFiles art" from the console at the login screen.
The layout numbers Features/PlayerHealthOnly.lua needs (ring center, opening) are printed at the end.

Usage:  python tools/build_player_health_only.py [BlizzardInterfaceArt folder]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import texio

DEFAULT_ART = r"G:\World of Warcraft\_forever_\BlizzardInterfaceArt"
SOURCE = os.path.join("Interface", "HUD", "UIUnitFrame2x.BLP")

# The round ring frame on the 2048x1024 sheet (drawn at 2x), whole: from its left border to the ring's shadow, and
# from the studs to the bottom of the ring. The art on either side and below belongs to other frames.
CROP_X0, CROP_Y0, CROP_X1, CROP_Y1 = 1210, 0, 1602, 162
OUT_W, OUT_H = 512, 256  # WoW wants power-of-two sizes; the art sits in the top left corner

# Sheet coordinates of the line between the openings and what's around it.
TOP, BOTTOM = 98, 113           # rows just above and below the line and its shading
BORDER_END = 1215               # columns before this: the left border, straight vertical art
LINE_END = 1459                 # the line stops at the ring; nothing to the right is touched
RING_EDGE = ((1450, 103), (1450, 104))  # where the line met the ring's anti-aliased edge
RING_EDGE_COLOR = (112, 82, 30, 244)    # the ring edge's color just above and below

# Sheet coordinates of the opening, where the health bar goes: left, top, right, bottom (exclusive).
OPENING = (1218, 63, 1448, 125)
# A pixel inside the ring's hole, where the portrait shows (sheet coordinates); the hole is found from it.
RING_HOLE_SEED = (1522, 81)

STRAIGHT_X = 155        # in the turned copy: the health opening's straight edge at the ring; the corner left of it goes

PAD = 16                # Glow, Status and Mask: pixels of room around the frame, for the glow outside it
GLOW_REACH = 7          # how far the combat glow reaches outside the frame, in pixels (box blur radius, 3 passes)
STATUS_REACH = 6        # how far the pulse glows in from the edges of the ring's hole and the name plate

FILL_CEILING = 0x22     # at or below this brightness: the openings and their shading, left as they are

# Where the bronze comes from: the plain action button borders on the bronze action bar sheet (1024x1024). The gold
# border on the same sheet (the highlighted state) is left out.
PALETTE_SOURCE = os.path.join("Interface", "HUD", "UIActionBar2xc60.BLP")
PALETTE_BOXES = [(0, 690, 95, 785), (0, 885, 95, 980), (128, 562, 196, 655)]
PALETTE_BIN = 16        # brightness steps grouped together


def is_opening(p):
    return p[0] < 20 and p[1] < 20 and p[2] < 20 and 60 < p[3] < 200


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(4))


def remove_line(sheet):
    for x in range(CROP_X0, BORDER_END):
        for y in range(TOP + 1, BOTTOM):
            sheet[y][x] = sheet[TOP][x]

    for x in range(BORDER_END, LINE_END):
        a, b = sheet[TOP][x], sheet[BOTTOM][x]
        if is_opening(a) and is_opening(b):
            for y in range(TOP + 1, BOTTOM):
                sheet[y][x] = lerp(a, b, (y - TOP) / (BOTTOM - TOP))
        elif is_opening(b):
            for y in range(TOP + 1, BOTTOM):
                p = sheet[y][x]
                grey = p[3] > 200 and abs(p[0] - p[2]) < 25 and p[0] > 50
                shade = p[0] < 20 and p[1] < 20 and p[2] < 20
                if grey or shade:
                    sheet[y][x] = b

    for x, y in RING_EDGE:
        sheet[y][x] = RING_EDGE_COLOR


def bronze_ramp(sheet):
    """256 colors, one per brightness: the median bronze of the palette pixels at each brightness, in between
    interpolated, beyond the ends held."""
    groups = {}
    for x0, y0, x1, y1 in PALETTE_BOXES:
        for y in range(y0, y1):
            for x in range(x0, x1):
                r, g, b, a = sheet[y][x]
                if a >= 250:
                    groups.setdefault((r + g + b) // 3 // PALETTE_BIN, []).append((r, g, b))
    points = []  # (brightness, color)
    for key in sorted(groups):
        colors = sorted(groups[key], key=sum)
        points.append((key * PALETTE_BIN + PALETTE_BIN / 2, colors[len(colors) // 2]))
    ramp = []
    for v in range(256):
        if v <= points[0][0]:
            ramp.append(points[0][1])
        elif v >= points[-1][0]:
            ramp.append(points[-1][1])
        else:
            for (va, ca), (vb, cb) in zip(points, points[1:]):
                if va <= v <= vb:
                    t = (v - va) / (vb - va)
                    ramp.append(tuple(round(ca[i] + (cb[i] - ca[i]) * t) for i in range(3)))
                    break
    return ramp


def recolor(art, ramp):
    for row in art:
        for x, (r, g, b, a) in enumerate(row):
            v = (r + g + b) // 3
            if a and v > FILL_CEILING:
                row[x] = ramp[v] + (a,)


def blur(field, radius):
    """Three box blurs in each direction: close to a gaussian."""
    h, w = len(field), len(field[0])
    for _ in range(3):
        rows = []
        for row in field:
            prefix = [0.0]
            for v in row:
                prefix.append(prefix[-1] + v)
            rows.append([(prefix[min(w, x + radius + 1)] - prefix[max(0, x - radius)]) / (2 * radius + 1)
                         for x in range(w)])
        field = rows
        cols = []
        for x in range(w):
            prefix = [0.0]
            for y in range(h):
                prefix.append(prefix[-1] + field[y][x])
            cols.append([(prefix[min(h, y + radius + 1)] - prefix[max(0, y - radius)]) / (2 * radius + 1)
                         for y in range(h)])
        field = [[cols[x][y] for x in range(w)] for y in range(h)]
    return field


def fill(inside, seed):
    """The connected area of cells where inside(x, y) holds, from seed."""
    found, todo = set(), [seed]
    while todo:
        x, y = todo.pop()
        if (x, y) in found or not inside(x, y):
            continue
        found.add((x, y))
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return found


def white(alpha_field):
    return [[(255, 255, 255, max(0, min(255, round(a * 255)))) for a in row] for row in alpha_field]


def extras(art, opening_pixels):
    """Glow, Status and Mask, in the padded layout, from the finished (turned) frame art."""
    w, h = len(art[0]), len(art)
    def at(x, y):
        return art[y - PAD][x - PAD] if PAD <= x < PAD + w and PAD <= y < PAD + h else (0, 0, 0, 0)

    # The ring's hole: the see-through area around the seed (turned like the art).
    hx, hy = turned_x(RING_HOLE_SEED[0]) - 1 + PAD, RING_HOLE_SEED[1] - CROP_Y0 + PAD
    hole = fill(lambda x, y: 0 <= x < OUT_W and 0 <= y < OUT_H and at(x, y)[3] < 8, (hx, hy))
    assert len(hole) < 20000, "the ring's hole leaked out of the ring"

    left, top, right, bottom = OPENING
    opening = {(x + PAD, y + PAD) for x, y in opening_pixels}

    # The name plate: the bronze face above the opening, between the ring and the frame's right end.
    plate_left = turned_x(right) + PAD
    plate_right = max(x for x, y in opening)
    plate_bottom = min(y for x, y in opening)
    column = (plate_left + plate_right) // 2
    plate_top = plate_bottom
    while plate_top > 0 and at(column, plate_top - 1)[3] > 200:
        plate_top -= 1
    plate = {(x, y) for x in range(plate_left, plate_right + 1) for y in range(plate_top + 2, plate_bottom)}

    # Everything inside the outline counts, the see-through opening and hole too: the glow is only outside.
    solid = [[1.0 if at(x, y)[3] >= 8 or (x, y) in hole or (x, y) in opening else 0.0 for x in range(OUT_W)] for y in range(OUT_H)]
    spread = blur(solid, GLOW_REACH)
    glow = [[min(1.0, spread[y][x] * 2.2) * (1 - solid[y][x]) for x in range(OUT_W)] for y in range(OUT_H)]

    region = [[1.0 if (x, y) in hole or (x, y) in plate else 0.0 for x in range(OUT_W)] for y in range(OUT_H)]
    inward = blur(region, STATUS_REACH)
    soft = blur(region, 1)
    status = [[min(1.0, soft[y][x] * (0.12 + 1.3 * (1 - inward[y][x]))) * region[y][x] ** 0.5
               for x in range(OUT_W)] for y in range(OUT_H)]

    mask = [[1.0 if (x, y) in opening else 0.0 for x in range(OUT_W)] for y in range(OUT_H)]
    return white(glow), white(status), white(mask)


def opening_of(art):
    """The opening's pixels in the turned copy: dark and half see-through, joined to the opening's middle."""
    left, top, right, bottom = OPENING
    w, h = len(art[0]), len(art)
    def inside(x, y):
        if not (0 <= x < w and 0 <= y < h):
            return False
        r, g, b, a = art[y][x]
        return 0 < a < 250 and r + g + b < 3 * 0x30
    return fill(inside, (turned_x((left + right) // 2), (top + bottom) // 2 - CROP_Y0))


def straighten(art):
    corner = {(x, y) for x, y in opening_of(art) if x < STRAIGHT_X}
    reference = min(y for _, y in corner) - 1  # the ring's edge just above the corner, straight across
    for x, y in corner:
        art[y][x] = art[reference][x]


def turned_x(x):
    """A sheet column's position in the turned copy, in pixels from its left edge."""
    return CROP_X1 - x


def main():
    art_root = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_ART
    sheet = texio.read_image(os.path.join(art_root, SOURCE))
    remove_line(sheet)
    art = [list(reversed(row[CROP_X0:CROP_X1])) for row in sheet[CROP_Y0:CROP_Y1]]  # ring on the left
    recolor(art, bronze_ramp(texio.read_image(os.path.join(art_root, PALETTE_SOURCE))))
    straighten(art)
    opening = opening_of(art)
    for x, y in opening:
        art[y][x] = (0, 0, 0, 0)

    width, height = CROP_X1 - CROP_X0, CROP_Y1 - CROP_Y0
    out = [[(0, 0, 0, 0)] * OUT_W for _ in range(OUT_H)]
    for y, row in enumerate(art):
        out[y][:width] = row

    dest = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Media", "PlayerHealthOnly")
    os.makedirs(dest, exist_ok=True)
    texio.write_tga(os.path.join(dest, "Frame.tga"), out)
    glow, status, mask = extras(art, opening)
    texio.write_tga(os.path.join(dest, "Glow.tga"), glow)
    texio.write_tga(os.path.join(dest, "Status.tga"), status)
    texio.write_tga(os.path.join(dest, "Mask.tga"), mask)

    # In UI units (the art is drawn at 2x), from the copy's top left corner.
    left, top, right, bottom = OPENING
    hx, hy = turned_x(RING_HOLE_SEED[0]) - 1 + PAD, RING_HOLE_SEED[1] - CROP_Y0 + PAD
    hole = fill(lambda x, y: mask_free(art, x - PAD, y - PAD), (hx, hy))
    xs, ys = [x - PAD for x, _ in hole], [y - PAD for _, y in hole]
    print(f"art {width / 2} x {height / 2}, texcoords 0..{width / OUT_W} x 0..{height / OUT_H}, pad {PAD / 2}")
    print(f"ring center {(min(xs) + max(xs) + 1) / 4}, {(min(ys) + max(ys) + 1) / 4}")
    print(f"opening x {turned_x(right) / 2}..{turned_x(left) / 2}, y {(top - CROP_Y0) / 2}..{(bottom - CROP_Y0) / 2}")


def mask_free(art, x, y):
    return 0 <= y < len(art) and 0 <= x < len(art[0]) and art[y][x][3] < 8


if __name__ == "__main__":
    main()
