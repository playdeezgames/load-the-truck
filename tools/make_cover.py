#!/usr/bin/env python3
"""Draws assets/cover.png (630 by 500, itch.io's cover size): the game's own picture of a half-loaded truck
(tools/make_shots.sh passes it in, 960 by 600) under the title in the game's font. Needs PIL."""
import os
import sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG = (5, 10, 7)
scene = Image.open(sys.argv[1]).convert("RGB")
font = Image.open(os.path.join(ROOT, "assets", "font", "m5x7.png")).convert("RGBA").getchannel("A")


def title(text, scale, color):
    """The text in m5x7: 8 by 9 cells, 16 to a row, from the space on."""
    glyphs, width = [], 0
    for ch in text:
        i = ord(ch) - 32
        cell = font.crop((i % 16 * 8, i // 16 * 9, i % 16 * 8 + 8, i // 16 * 9 + 9))
        box = cell.getbbox()
        glyphs.append((cell, width))
        width += (box[2] + 1) if box else 3
    mask = Image.new("L", (width - 1, 9))
    for cell, x in glyphs:
        mask.paste(255, (x, 0), cell)
    mask = mask.crop(mask.getbbox()).resize([n * scale for n in mask.crop(mask.getbbox()).size], Image.NEAREST)
    return Image.new("RGB", mask.size, color), mask


cover = Image.new("RGB", (630, 500), BG)
cover.paste(scene.crop((165, 40, 795, 448)), (0, 92))
picture, mask = title("LOAD THE TRUCK", 7, (255, 255, 255))
cover.paste(picture, ((630 - mask.width) // 2, (92 - mask.height) // 2), mask)
out = os.path.join(ROOT, "assets", "cover.png")
cover.save(out, optimize=True)
print("wrote", out, "title width", mask.width)
