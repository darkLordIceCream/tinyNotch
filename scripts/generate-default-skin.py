#!/usr/bin/env python3
"""Generate the built-in Mochi pixel-art kitten skin (pure Python stdlib)."""

from __future__ import annotations

import json
import struct
import zlib
from pathlib import Path

FRAME_W = 20
FRAME_H = 20
COLS = 5
ROWS = 3

OUT_DIR = Path(__file__).resolve().parent.parent / "Sources" / "TinyNotchApp" / "Resources" / "Skins" / "mochi"

# Palette (RGBA)
TRANSPARENT = (0, 0, 0, 0)
FUR = (255, 248, 238, 255)        # #FFF8EE warm cream
FUR_SHADE = (232, 212, 188, 255)  # #E8D4BC soft belly / paw shade
FUR_STRIPE = (221, 182, 138, 255) # #DDB68A cozy warm tabby forehead marks
EAR_INNER = (247, 162, 182, 255)  # #F7A2B6 peach-pink inner ear
CHEEK = (255, 166, 188, 255)      # #FFA6BC soft blush
CHEEK_BRIGHT = (255, 130, 164, 255)
EYE = (38, 26, 30, 255)           # #261A1E warm espresso
SHINE = (255, 255, 255, 255)      # #FFFFFF sparkle
NOSE = (244, 114, 182, 255)       # #F472B6 cute pink nose
WHISKER = (212, 194, 174, 255)    # #D4C2AE delicate whiskers
HEART = (251, 113, 133, 255)      # #FB7185 pixel heart
ZZZ = (147, 197, 253, 255)        # #93C5FD sleepy blue z


def new_frame() -> list[list[tuple[int, int, int, int]]]:
    return [[TRANSPARENT for _ in range(FRAME_W)] for _ in range(FRAME_H)]


def px(frame, x: int, y: int, color):
    if 0 <= x < FRAME_W and 0 <= y < FRAME_H:
        frame[y][x] = color


def rect(frame, x: int, y: int, w: int, h: int, color):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            px(frame, xx, yy, color)


def draw_cat_base(
    frame,
    y_off: int = 0,
    ear_twitch: int = 0,
    bright_blush: bool = False,
    squish: bool = False,
):
    # Sharp pointy kitten ears (symmetric around x=9.5)
    left_y = 3 + y_off + (1 if ear_twitch == -1 else 0)
    right_y = 3 + y_off + (1 if ear_twitch == 1 else 0)

    # Left pointy ear (cols 3..6)
    px(frame, 3, left_y, FUR)
    rect(frame, 3, left_y + 1, 2, 1, FUR)
    rect(frame, 3, left_y + 2, 3, 1, FUR)
    rect(frame, 3, left_y + 3, 4, 2, FUR)
    px(frame, 4, left_y + 2, EAR_INNER)
    rect(frame, 4, left_y + 3, 2, 1, EAR_INNER)

    # Right pointy ear (cols 13..16)
    px(frame, 16, right_y, FUR)
    rect(frame, 15, right_y + 1, 2, 1, FUR)
    rect(frame, 14, right_y + 2, 3, 1, FUR)
    rect(frame, 13, right_y + 3, 4, 2, FUR)
    px(frame, 15, right_y + 2, EAR_INNER)
    rect(frame, 14, right_y + 3, 2, 1, EAR_INNER)

    # Rounded chubby kitten head (x=2..17, symmetric around x=9.5)
    head_top = 7 + y_off
    head_h = 8 if not squish else 7
    rect(frame, 4, head_top, 12, head_h, FUR)
    rect(frame, 3, head_top + 1, 14, head_h - 2, FUR)
    rect(frame, 2, head_top + 2, 16, head_h - 4, FUR)

    # Symmetric cute tabby forehead stripes (centered on x=9..10)
    px(frame, 7, head_top, FUR_STRIPE)
    rect(frame, 9, head_top, 2, 2, FUR_STRIPE)
    px(frame, 12, head_top, FUR_STRIPE)

    # Soft bottom chin shadow
    rect(frame, 4, head_top + head_h - 1, 12, 1, FUR_SHADE)

    # Cute tiny outer whiskers (subtle warm tint on face sides)
    wy = head_top + (4 if not squish else 3)
    px(frame, 2, wy, WHISKER)
    px(frame, 17, wy, WHISKER)

    # Rosy cheeks (tucked cleanly under outer edges of eyes)
    cheek_col = CHEEK_BRIGHT if bright_blush else CHEEK
    cheek_y = head_top + (5 if not squish else 4)
    rect(frame, 3, cheek_y, 2, 1, cheek_col)
    rect(frame, 15, cheek_y, 2, 1, cheek_col)

    # Tiny centered pink nose
    nose_y = cheek_y
    rect(frame, 9, nose_y, 2, 1, NOSE)

    # Cute little paws resting flush at bottom edge
    paw_y = head_top + head_h
    rect(frame, 5, paw_y, 3, 2, FUR)
    rect(frame, 5, paw_y + 1, 3, 1, FUR_SHADE)
    rect(frame, 12, paw_y, 3, 2, FUR)
    rect(frame, 12, paw_y + 1, 3, 1, FUR_SHADE)


def draw_open_eyes(frame, y_off: int = 0, ex_shift: int = 0, ey_shift: int = 0):
    # Centered crisp 2x2 dark eyes at x=5..6 and x=13..14 -> leaves wide room for nose/cheeks!
    ey = 10 + y_off
    for lx in (5, 13):
        x = lx + ex_shift
        rect(frame, x, ey, 2, 2, EYE)
        # Move specular dot to subtly sell gaze direction without breaking eye shape
        sx = x if ex_shift <= 0 else x + 1
        sy = ey if ey_shift <= 0 else ey + 1
        px(frame, sx, sy, SHINE)


def draw_closed_eyes(frame, y_off: int = 0):
    ey = 11 + y_off
    rect(frame, 5, ey, 3, 1, EYE)
    rect(frame, 12, ey, 3, 1, EYE)


def draw_happy_eyes(frame, y_off: int = 0):
    ey = 10 + y_off
    # Cute ^ ^ smiling eyes
    px(frame, 4, ey + 1, EYE)
    px(frame, 5, ey, EYE)
    px(frame, 6, ey + 1, EYE)
    px(frame, 13, ey + 1, EYE)
    px(frame, 14, ey, EYE)
    px(frame, 15, ey + 1, EYE)


def draw_heart(frame, x: int, y: int):
    # Classic 5x4 pixel heart
    px(frame, x + 1, y, HEART)
    px(frame, x + 3, y, HEART)
    rect(frame, x, y + 1, 5, 1, HEART)
    rect(frame, x + 1, y + 2, 3, 1, HEART)
    px(frame, x + 2, y + 3, HEART)


def draw_z(frame, x: int, y: int, large: bool = False):
    rect(frame, x, y, 4, 1, ZZZ)
    px(frame, x + 2, y + 1, ZZZ)
    px(frame, x + 1, y + 2, ZZZ)
    rect(frame, x, y + 3, 4, 1, ZZZ)


def build_frames():
    frames = []

    # 0: idle_0
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0)
    frames.append(f)

    # 1: idle_1 (gentle cozy breathing)
    f = new_frame()
    draw_cat_base(f, y_off=1)
    draw_open_eyes(f, y_off=1)
    frames.append(f)

    # 2: blink
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_closed_eyes(f, y_off=0)
    frames.append(f)

    # 3: glance_left
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0, ex_shift=-1, ey_shift=0)
    frames.append(f)

    # 4: glance_right
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0, ex_shift=1, ey_shift=0)
    frames.append(f)

    # 5: glance_down_left
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0, ex_shift=-1, ey_shift=1)
    frames.append(f)

    # 6: glance_down
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0, ex_shift=0, ey_shift=1)
    frames.append(f)

    # 7: glance_down_right
    f = new_frame()
    draw_cat_base(f, y_off=0)
    draw_open_eyes(f, y_off=0, ex_shift=1, ey_shift=1)
    frames.append(f)

    # 8: petted_0
    f = new_frame()
    draw_cat_base(f, y_off=0, ear_twitch=-1, bright_blush=True)
    draw_happy_eyes(f, y_off=0)
    draw_heart(f, 7, 1)
    frames.append(f)

    # 9: petted_1
    f = new_frame()
    draw_cat_base(f, y_off=-1, ear_twitch=1, bright_blush=True)
    draw_happy_eyes(f, y_off=-1)
    draw_heart(f, 8, 0)
    frames.append(f)

    # 10: sleep_0
    f = new_frame()
    draw_cat_base(f, y_off=2, squish=True)
    draw_closed_eyes(f, y_off=1)
    draw_z(f, 8, 2, large=True)
    frames.append(f)

    # 11: sleep_1
    f = new_frame()
    draw_cat_base(f, y_off=3, squish=True)
    draw_closed_eyes(f, y_off=2)
    draw_z(f, 9, 1, large=True)
    frames.append(f)

    # 12: sleep_2
    f = new_frame()
    draw_cat_base(f, y_off=2, squish=True)
    draw_closed_eyes(f, y_off=1)
    draw_z(f, 10, 0, large=True)
    frames.append(f)

    return frames


def write_png(path: Path, width: int, height: int, pixels: list[list[tuple[int, int, int, int]]]):
    def chunk(chunk_type: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)

    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b, a in row:
            raw.extend((r, g, b, a))

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", ihdr))
    png.extend(chunk(b"IDAT", zlib.compress(bytes(raw), level=9)))
    png.extend(chunk(b"IEND", b""))
    path.write_bytes(bytes(png))


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    frames = build_frames()

    sheet_w = FRAME_W * COLS
    sheet_h = FRAME_H * ROWS
    sheet = [[TRANSPARENT for _ in range(sheet_w)] for _ in range(sheet_h)]

    for idx, frame in enumerate(frames):
        col = idx % COLS
        row = idx // COLS
        ox = col * FRAME_W
        oy = row * FRAME_H
        for y in range(FRAME_H):
            for x in range(FRAME_W):
                sheet[oy + y][ox + x] = frame[y][x]

    sprite_path = OUT_DIR / "spritesheet.png"
    write_png(sprite_path, sheet_w, sheet_h, sheet)

    manifest = {
        "id": "mochi",
        "name": "Mochi",
        "frameWidth": FRAME_W,
        "frameHeight": FRAME_H,
        "columns": COLS,
        "pixelScale": 1.0,
        "animations": {
            "idle": {"frames": [0, 1], "fps": 1.8, "loop": True},
            "blink": {"frames": [2], "fps": 1.0, "loop": False},
            "glance_left": {"frames": [3], "fps": 1.0, "loop": True},
            "glance_right": {"frames": [4], "fps": 1.0, "loop": True},
            "glance_down_left": {"frames": [5], "fps": 1.0, "loop": True},
            "glance_down": {"frames": [6], "fps": 1.0, "loop": True},
            "glance_down_right": {"frames": [7], "fps": 1.0, "loop": True},
            "petted": {"frames": [8, 9], "fps": 4.5, "loop": True},
            "sleep": {"frames": [10, 11, 12], "fps": 1.2, "loop": True}
        }
    }
    manifest_path = OUT_DIR / "pet.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    print(f"Generated {sprite_path} ({sheet_w}x{sheet_h}, {len(frames)} frames) and {manifest_path}")


if __name__ == "__main__":
    main()
