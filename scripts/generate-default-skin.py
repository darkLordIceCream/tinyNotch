#!/usr/bin/env python3
"""Generate built-in tinyNotch pixel-art skins: Mochi, Kuro, and Shiba (pure Python stdlib)."""

from __future__ import annotations

import json
import struct
import zlib
from dataclasses import dataclass
from pathlib import Path

FRAME_W = 20
FRAME_H = 20
COLS = 5
ROWS = 4

SKINS_ROOT = Path(__file__).resolve().parent.parent / "Sources" / "TinyNotchApp" / "Resources" / "Skins"

TRANSPARENT = (0, 0, 0, 0)
SHINE = (255, 255, 255, 255)
HEART = (251, 113, 133, 255)
ZZZ = (147, 197, 253, 255)
YAWN_INNER = (236, 102, 136, 255)
YAWN_TONGUE = (255, 168, 190, 255)


@dataclass(frozen=True)
class SkinPalette:
    id: str
    name: str
    species: str  # "cat" | "shiba"
    fur: tuple[int, int, int, int]
    fur_shade: tuple[int, int, int, int]
    accent: tuple[int, int, int, int]  # tabby stripes / rim highlight / ear tip shade
    ear_inner: tuple[int, int, int, int]
    cheek: tuple[int, int, int, int]
    cheek_bright: tuple[int, int, int, int]
    eye: tuple[int, int, int, int]
    nose: tuple[int, int, int, int]
    whisker: tuple[int, int, int, int]
    muzzle: tuple[int, int, int, int] | None = None
    brows: tuple[int, int, int, int] | None = None


PALETTES = [
    SkinPalette(
        id="mochi",
        name="Mochi",
        species="cat",
        fur=(255, 248, 238, 255),          # warm cream
        fur_shade=(232, 212, 188, 255),    # soft chin/paw shade
        accent=(221, 182, 138, 255),       # tabby forehead marks
        ear_inner=(247, 162, 182, 255),    # peach-pink inner ear
        cheek=(255, 166, 188, 255),
        cheek_bright=(255, 130, 164, 255),
        eye=(38, 26, 30, 255),
        nose=(244, 114, 182, 255),
        whisker=(212, 194, 174, 255),
    ),
    SkinPalette(
        id="kuro",
        name="Kuro",
        species="cat",
        # Charcoal-slate fur pops cleanly against pure #000000 notch background.
        fur=(58, 54, 72, 255),
        fur_shade=(40, 36, 52, 255),
        accent=(92, 86, 114, 255),         # soft rim/tuft highlight
        ear_inner=(218, 128, 152, 255),    # dusty rose inner ear
        cheek=(236, 128, 158, 255),
        cheek_bright=(255, 136, 172, 255),
        eye=(251, 191, 36, 255),           # warm golden amber eyes
        nose=(244, 114, 182, 255),
        whisker=(116, 110, 140, 255),
    ),
    SkinPalette(
        id="shiba",
        name="Shiba",
        species="shiba",
        fur=(232, 156, 76, 255),           # honey-tan shiba coat
        fur_shade=(196, 120, 50, 255),     # warm shaded rim
        accent=(178, 102, 42, 255),        # ear tips
        ear_inner=(255, 232, 206, 255),    # pale cream inner ear
        cheek=(255, 158, 160, 255),
        cheek_bright=(255, 122, 138, 255),
        eye=(36, 24, 22, 255),
        nose=(44, 30, 28, 255),
        whisker=(196, 120, 50, 255),
        muzzle=(255, 244, 224, 255),       # bright cream cheeks & snout
        brows=(255, 244, 224, 255),        # iconic Shiba eyebrow dots
    ),
]


def new_frame():
    return [[TRANSPARENT for _ in range(FRAME_W)] for _ in range(FRAME_H)]


def px(frame, x: int, y: int, color):
    if 0 <= x < FRAME_W and 0 <= y < FRAME_H:
        frame[y][x] = color


def rect(frame, x: int, y: int, w: int, h: int, color):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            px(frame, xx, yy, color)


def draw_ears(frame, pal: SkinPalette, y_off: int = 0, ear_twitch: int = 0):
    left_y = 3 + y_off + (1 if ear_twitch == -1 else 0)
    right_y = 3 + y_off + (1 if ear_twitch == 1 else 0)

    if pal.species == "cat":
        # Left pointy kitten ear (cols 3..6)
        px(frame, 3, left_y, pal.fur)
        rect(frame, 3, left_y + 1, 2, 1, pal.fur)
        rect(frame, 3, left_y + 2, 3, 1, pal.fur)
        rect(frame, 3, left_y + 3, 4, 2, pal.fur)
        px(frame, 4, left_y + 2, pal.ear_inner)
        rect(frame, 4, left_y + 3, 2, 1, pal.ear_inner)

        # Right pointy kitten ear (cols 13..16)
        px(frame, 16, right_y, pal.fur)
        rect(frame, 15, right_y + 1, 2, 1, pal.fur)
        rect(frame, 14, right_y + 2, 3, 1, pal.fur)
        rect(frame, 13, right_y + 3, 4, 2, pal.fur)
        px(frame, 15, right_y + 2, pal.ear_inner)
        rect(frame, 14, right_y + 3, 2, 1, pal.ear_inner)
    else:
        # Slightly broader cute Shiba ears
        rect(frame, 3, left_y + 1, 2, 1, pal.accent)
        rect(frame, 3, left_y + 2, 3, 2, pal.fur)
        rect(frame, 3, left_y + 3, 4, 2, pal.fur)
        rect(frame, 4, left_y + 3, 2, 1, pal.ear_inner)

        rect(frame, 15, right_y + 1, 2, 1, pal.accent)
        rect(frame, 14, right_y + 2, 3, 2, pal.fur)
        rect(frame, 13, right_y + 3, 4, 2, pal.fur)
        rect(frame, 14, right_y + 3, 2, 1, pal.ear_inner)


def draw_base(
    frame,
    pal: SkinPalette,
    y_off: int = 0,
    ear_twitch: int = 0,
    bright_blush: bool = False,
    squish: bool = False,
    wide_paws: bool = False,
    hide_nose: bool = False,
    show_paws: bool = True,
):
    draw_ears(frame, pal, y_off=y_off, ear_twitch=ear_twitch)

    head_top = 7 + y_off
    head_h = 8 if not squish else 7
    rect(frame, 4, head_top, 12, head_h, pal.fur)
    rect(frame, 3, head_top + 1, 14, head_h - 2, pal.fur)
    rect(frame, 2, head_top + 2, 16, head_h - 4, pal.fur)

    if pal.species == "cat":
        # Symmetric tabby forehead marks (or subtle rim highlight for Kuro)
        if pal.id == "kuro":
            rect(frame, 4, head_top, 12, 1, pal.accent)
        else:
            px(frame, 7, head_top, pal.accent)
            rect(frame, 9, head_top, 2, 2, pal.accent)
            px(frame, 12, head_top, pal.accent)
        wy = head_top + (4 if not squish else 3)
        px(frame, 2, wy, pal.whisker)
        px(frame, 17, wy, pal.whisker)
    else:
        # Shiba bright cream lower muzzle/cheeks + iconic eyebrow dots
        assert pal.muzzle is not None and pal.brows is not None
        muzzle_y = head_top + (4 if not squish else 3)
        rect(frame, 4, muzzle_y, 12, head_h - (muzzle_y - head_top), pal.muzzle)
        rect(frame, 3, muzzle_y + 1, 14, max(1, head_h - (muzzle_y - head_top) - 1), pal.muzzle)
        px(frame, 6, head_top + 2, pal.brows)
        px(frame, 13, head_top + 2, pal.brows)

    # Bottom chin shadow
    chin_shade = pal.muzzle if (pal.species == "shiba" and pal.muzzle is not None) else pal.fur_shade
    rect(frame, 4, head_top + head_h - 1, 12, 1, chin_shade if pal.species == "cat" else pal.fur_shade)

    cheek_col = pal.cheek_bright if bright_blush else pal.cheek
    cheek_y = head_top + (5 if not squish else 4)
    rect(frame, 3, cheek_y, 2, 1, cheek_col)
    rect(frame, 15, cheek_y, 2, 1, cheek_col)

    if not hide_nose:
        rect(frame, 9, cheek_y, 2, 1, pal.nose)

    if show_paws:
        paw_y = head_top + head_h
        if wide_paws:
            rect(frame, 2, paw_y, 4, 2, pal.fur)
            rect(frame, 2, paw_y + 1, 4, 1, pal.fur_shade)
            rect(frame, 14, paw_y, 4, 2, pal.fur)
            rect(frame, 14, paw_y + 1, 4, 1, pal.fur_shade)
        else:
            paw_col = pal.muzzle if (pal.species == "shiba" and pal.muzzle is not None) else pal.fur
            rect(frame, 5, paw_y, 3, 2, paw_col)
            rect(frame, 5, paw_y + 1, 3, 1, pal.fur_shade)
            rect(frame, 12, paw_y, 3, 2, paw_col)
            rect(frame, 12, paw_y + 1, 3, 1, pal.fur_shade)


def draw_open_eyes(frame, pal: SkinPalette, y_off: int = 0, ex_shift: int = 0, ey_shift: int = 0):
    ey = 10 + y_off
    for lx in (5, 13):
        x = lx + ex_shift
        rect(frame, x, ey, 2, 2, pal.eye)
        sx = x if ex_shift <= 0 else x + 1
        sy = ey if ey_shift <= 0 else ey + 1
        px(frame, sx, sy, SHINE)


def draw_closed_eyes(frame, pal: SkinPalette, y_off: int = 0):
    ey = 11 + y_off
    eye_col = pal.accent if pal.id == "kuro" else pal.eye
    rect(frame, 5, ey, 3, 1, eye_col)
    rect(frame, 12, ey, 3, 1, eye_col)


def draw_happy_eyes(frame, pal: SkinPalette, y_off: int = 0):
    ey = 10 + y_off
    eye_col = pal.eye
    px(frame, 4, ey + 1, eye_col)
    px(frame, 5, ey, eye_col)
    px(frame, 6, ey + 1, eye_col)
    px(frame, 13, ey + 1, eye_col)
    px(frame, 14, ey, eye_col)
    px(frame, 15, ey + 1, eye_col)


def draw_squint_eyes(frame, pal: SkinPalette, y_off: int = 0):
    ey = 10 + y_off
    eye_col = pal.eye
    px(frame, 5, ey, eye_col)
    px(frame, 6, ey + 1, eye_col)
    px(frame, 5, ey + 2, eye_col)
    px(frame, 14, ey, eye_col)
    px(frame, 13, ey + 1, eye_col)
    px(frame, 14, ey + 2, eye_col)


def draw_heart(frame, x: int, y: int):
    px(frame, x + 1, y, HEART)
    px(frame, x + 3, y, HEART)
    rect(frame, x, y + 1, 5, 1, HEART)
    rect(frame, x + 1, y + 2, 3, 1, HEART)
    px(frame, x + 2, y + 3, HEART)


def draw_z(frame, x: int, y: int):
    rect(frame, x, y, 4, 1, ZZZ)
    px(frame, x + 2, y + 1, ZZZ)
    px(frame, x + 1, y + 2, ZZZ)
    rect(frame, x, y + 3, 4, 1, ZZZ)


def build_frames(pal: SkinPalette):
    frames = []

    # 0: idle_0
    f = new_frame()
    draw_base(f, pal, y_off=0)
    draw_open_eyes(f, pal, y_off=0)
    frames.append(f)

    # 1: idle_1 (cozy breathing)
    f = new_frame()
    draw_base(f, pal, y_off=1)
    draw_open_eyes(f, pal, y_off=1)
    frames.append(f)

    # 2: blink
    f = new_frame()
    draw_base(f, pal, y_off=0)
    draw_closed_eyes(f, pal, y_off=0)
    frames.append(f)

    # 3..7: glance left / right / down_left / down / down_right
    for ex, ey in [(-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]:
        f = new_frame()
        draw_base(f, pal, y_off=0)
        draw_open_eyes(f, pal, y_off=0, ex_shift=ex, ey_shift=ey)
        frames.append(f)

    # 8: petted_0
    f = new_frame()
    draw_base(f, pal, y_off=0, ear_twitch=-1, bright_blush=True)
    draw_happy_eyes(f, pal, y_off=0)
    draw_heart(f, 7, 1)
    frames.append(f)

    # 9: petted_1
    f = new_frame()
    draw_base(f, pal, y_off=-1, ear_twitch=1, bright_blush=True)
    draw_happy_eyes(f, pal, y_off=-1)
    draw_heart(f, 8, 0)
    frames.append(f)

    # 10..12: sleep
    for y_off, eye_y, zx, zy in [(2, 1, 8, 2), (3, 2, 9, 1), (2, 1, 10, 0)]:
        f = new_frame()
        draw_base(f, pal, y_off=y_off, squish=True)
        draw_closed_eyes(f, pal, y_off=eye_y)
        draw_z(f, zx, zy)
        frames.append(f)

    # 13: yawn_0 (small cute yawn starting)
    f = new_frame()
    draw_base(f, pal, y_off=0, bright_blush=True, hide_nose=True)
    draw_closed_eyes(f, pal, y_off=0)
    rect(frame := f, 9, 12, 2, 2, YAWN_INNER)
    px(frame, 9, 13, YAWN_TONGUE)
    frames.append(f)

    # 14: yawn_1 (big cozy yawn!)
    f = new_frame()
    draw_base(f, pal, y_off=-1, bright_blush=True, hide_nose=True)
    draw_squint_eyes(f, pal, y_off=-1)
    rect(f, 8, 11, 4, 3, YAWN_INNER)
    rect(f, 9, 13, 2, 1, YAWN_TONGUE)
    frames.append(f)

    # 15: stretch_0 (dips low, paws spread outward)
    f = new_frame()
    draw_base(f, pal, y_off=2, squish=True, wide_paws=True)
    draw_happy_eyes(f, pal, y_off=2)
    frames.append(f)

    # 16: stretch_1 (extra cozy low stretch)
    f = new_frame()
    draw_base(f, pal, y_off=3, squish=True, wide_paws=True, ear_twitch=-1)
    draw_closed_eyes(f, pal, y_off=2)
    frames.append(f)

    # 17: peek_0 (tucks down toward the notch rim)
    f = new_frame()
    draw_base(f, pal, y_off=4, show_paws=False)
    draw_open_eyes(f, pal, y_off=4)
    frames.append(f)

    # 18: peek_1 (ducks further, mostly ears + curious eyes peeking out!)
    f = new_frame()
    draw_base(f, pal, y_off=6, show_paws=False)
    draw_open_eyes(f, pal, y_off=6, ey_shift=-1)
    frames.append(f)

    return frames


def write_png(path: Path, width: int, height: int, pixels):
    def chunk(chunk_type: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)

    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b, a in row:
            raw.extend((r, g, b, a))

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), level=9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def generate_skin(pal: SkinPalette) -> None:
    out_dir = SKINS_ROOT / pal.id
    out_dir.mkdir(parents=True, exist_ok=True)
    frames = build_frames(pal)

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

    sprite_path = out_dir / "spritesheet.png"
    write_png(sprite_path, sheet_w, sheet_h, sheet)

    manifest = {
        "id": pal.id,
        "name": pal.name,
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
            "sleep": {"frames": [10, 11, 12], "fps": 1.2, "loop": True},
            "yawn": {"frames": [13, 14, 13], "fps": 1.8, "loop": False},
            "stretch": {"frames": [15, 16, 15], "fps": 2.0, "loop": False},
            "peek": {"frames": [17, 18, 17], "fps": 1.8, "loop": False},
        },
    }
    manifest_path = out_dir / "pet.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {sprite_path} ({sheet_w}x{sheet_h}, {len(frames)} frames)")


def main() -> None:
    for pal in PALETTES:
        generate_skin(pal)


if __name__ == "__main__":
    main()
