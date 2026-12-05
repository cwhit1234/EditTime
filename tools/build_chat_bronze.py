#!/usr/bin/env python3
"""Generate Media/ChatBronze/*.tga - bronze copies of Blizzard's chat art.

Blizzard draws the chat tabs, edit box and chat buttons in one texture each,
with the grey border, the dark fill and (on the menu button) the icon all baked
in together. Tinting can't turn a 25% grey into bronze, so EditTime swaps in
these copies instead. Every border pixel keeps its exact place; only its color
changes.

A pixel counts as border when it is grey (its channels within GREY_SPREAD of
each other) and brighter than the near-black fill. Its brightness is mapped
onto a bronze ramp: mid-grey becomes BRONZE, darker greys darken toward black,
and the light bevel lines fade toward a pale gold highlight, so the bevel still
reads. Colored pixels (icons) and the fill are copied unchanged.

The source is the art export the client writes with
"ExportInterfaceFiles art" from the console at the login screen.

Usage:  python tools/build_chat_bronze.py [BlizzardInterfaceArt folder]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import texio

DEFAULT_ART = r"G:\World of Warcraft\_forever_\BlizzardInterfaceArt"

# The median bronze of the unit frame borders and bag bar, as in Features/ChatBronze.lua.
BRONZE = (0xB0, 0x90, 0x55)
HIGHLIGHT = (0xEE, 0xD8, 0xA2)

GREY_SPREAD = 0x1A      # max channel difference for a pixel to count as grey
FILL_CEILING = 0x22     # greys at or below this are fill or shadow, not border
BRONZE_AT = 0x60        # this grey maps to BRONZE exactly
HIGHLIGHT_AT = 0xB8     # this grey and brighter map to HIGHLIGHT

# (source path inside the art export, output name)
SOURCES = [
    (r"Interface\ChatFrame\ChatFrameTab-BGLeft.blp", "TabLeft"),
    (r"Interface\ChatFrame\ChatFrameTab-BGMid.blp", "TabMid"),
    (r"Interface\ChatFrame\ChatFrameTab-BGRight.blp", "TabRight"),
    (r"Interface\ChatFrame\ChatFrameTab-BGLeft-min.blp", "TabLeftMin"),
    (r"Interface\ChatFrame\ChatFrameTab-BGMid-min.blp", "TabMidMin"),
    (r"Interface\ChatFrame\ChatFrameTab-BGRight-min.blp", "TabRightMin"),
    (r"Interface\ChatFrame\UI-ChatInputBorder-Left2.blp", "EditLeft"),
    (r"Interface\ChatFrame\UI-ChatInputBorder-Mid2.blp", "EditMid"),
    (r"Interface\ChatFrame\UI-ChatInputBorder-Right2.blp", "EditRight"),
    (r"Interface\ChatFrame\UI-ChatIcon-Chat-Up.blp", "MenuUp"),
    (r"Interface\ChatFrame\UI-ChatIcon-Chat-Down.blp", "MenuDown"),
    (r"Interface\ChatFrame\UI-ChatIcon-Minimize-Up.blp", "MinimizeUp"),
    (r"Interface\ChatFrame\UI-ChatIcon-Minimize-Down.blp", "MinimizeDown"),
    (r"Interface\ChatFrame\UI-ChatIcon-Maximize-Up.blp", "MaximizeUp"),
    (r"Interface\ChatFrame\UI-ChatIcon-Maximize-Down.blp", "MaximizeDown"),
    # The sheet behind the chatframe-button-up/down atlases (channel, voice and text to speech buttons).
    (r"Interface\ChatFrame\ChatFrame.BLP", "ButtonSheet"),
    # The sheet behind the quickjoin-button-* atlases (the social button and its group and quick join states).
    # The group icon is a pale grey-blue, so only a band along each button's edge is recolored.
    (r"Interface\FriendsFrame\SocialQueuingToast.BLP", "SocialSheet", 4),
]


def edge_mask(rows, band):
    """True for pixels within `band` of the bounding box of the shape they belong to."""
    height, width = len(rows), len(rows[0])
    solid = [[rows[y][x][3] > 0x40 for x in range(width)] for y in range(height)]
    mask = [[False] * width for _ in range(height)]
    seen = [[False] * width for _ in range(height)]
    for sy in range(height):
        for sx in range(width):
            if not solid[sy][sx] or seen[sy][sx]:
                continue
            stack, pixels = [(sx, sy)], []
            seen[sy][sx] = True
            while stack:
                x, y = stack.pop()
                pixels.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < width and 0 <= ny < height and solid[ny][nx] and not seen[ny][nx]:
                        seen[ny][nx] = True
                        stack.append((nx, ny))
            x0 = min(p[0] for p in pixels) - 1
            x1 = max(p[0] for p in pixels) + 1
            y0 = min(p[1] for p in pixels) - 1
            y1 = max(p[1] for p in pixels) + 1
            for y in range(max(0, y0), min(height, y1 + 1)):
                for x in range(max(0, x0), min(width, x1 + 1)):
                    if x - x0 <= band or x1 - x <= band or y - y0 <= band or y1 - y <= band:
                        mask[y][x] = True
    return mask


def lerp(a, b, t):
    return round(a + (b - a) * t)


def bronze(v):
    if v <= BRONZE_AT:
        t = (v - FILL_CEILING) / (BRONZE_AT - FILL_CEILING)
        t = 0.25 + 0.75 * max(0.0, t)
        return tuple(round(c * t) for c in BRONZE)
    t = min(1.0, (v - BRONZE_AT) / (HIGHLIGHT_AT - BRONZE_AT))
    return tuple(lerp(BRONZE[i], HIGHLIGHT[i], t) for i in range(3))


def recolor(rows, band=None):
    mask = edge_mask(rows, band) if band else None
    out = []
    for y, row in enumerate(rows):
        new = []
        for x, (r, g, b, a) in enumerate(row):
            hi, lo = max(r, g, b), min(r, g, b)
            if a and hi - lo <= GREY_SPREAD and hi > FILL_CEILING and (mask is None or mask[y][x]):
                v = (r + g + b) / 3
                new.append(bronze(v) + (a,))
            else:
                new.append((r, g, b, a))
        out.append(new)
    return out


def main():
    art = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_ART
    here = os.path.dirname(os.path.abspath(__file__))
    dest = os.path.normpath(os.path.join(here, os.pardir, "Media", "ChatBronze"))
    os.makedirs(dest, exist_ok=True)
    for source, name, *band in SOURCES:
        rows = texio.read_image(os.path.join(art, source))
        texio.write_tga(os.path.join(dest, name + ".tga"), recolor(rows, band[0] if band else None))
        print(f"{name}.tga  {len(rows[0])}x{len(rows)}")


if __name__ == "__main__":
    main()
