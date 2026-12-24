#!/usr/bin/env python3
"""Generate macOS AppIcon.icns from the real Mochi pixel-art spritesheet (pure stdlib + iconutil)."""

from __future__ import annotations

import math
import shutil
import struct
import subprocess
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPRITESHEET_PATH = ROOT / "Sources" / "TinyNotchApp" / "Resources" / "Skins" / "mochi" / "spritesheet.png"
ICONSET_DIR = ROOT / "build" / "AppIcon.iconset"
OUTPUT_ICNS = ROOT / "Sources" / "TinyNotchApp" / "Resources" / "AppIcon.icns"
PREVIEW_PNG = ROOT / "build" / "AppIcon-preview.png"

FRAME_W = 20
FRAME_H = 20
COLS = 5

ICONSET_SPECS = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]


def read_png_rgba(path: Path):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG file: {path}")
    pos = 8
    idat = bytearray()
    width = height = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height = struct.unpack(">II", chunk[:8])
        elif ctype == b"IDAT":
            idat.extend(chunk)
    raw = zlib.decompress(bytes(idat))
    stride = width * 4
    rows = []
    for y in range(height):
        start = y * (stride + 1) + 1
        row_bytes = raw[start : start + stride]
        rows.append([(row_bytes[i], row_bytes[i + 1], row_bytes[i + 2], row_bytes[i + 3]) for i in range(0, stride, 4)])
    return width, height, rows


def extract_frame(rows, index: int):
    col = index % COLS
    row = index // COLS
    ox = col * FRAME_W
    oy = row * FRAME_H
    return [rows[oy + y][ox : ox + FRAME_W] for y in range(FRAME_H)]


def write_png_rgba(path: Path, width: int, height: int, buf: bytearray) -> None:
    def chunk(ctype: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(buf[start : start + stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), level=6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def clamp_byte(v: float) -> int:
    return 0 if v <= 0 else (255 if v >= 255 else int(v + 0.5))


def blend_px(buf: bytearray, w: int, h: int, x: int, y: int, r: float, g: float, b: float, a: float) -> None:
    if not (0 <= x < w and 0 <= y < h) or a <= 0:
        return
    idx = (y * w + x) * 4
    if a >= 0.999:
        buf[idx] = clamp_byte(r)
        buf[idx + 1] = clamp_byte(g)
        buf[idx + 2] = clamp_byte(b)
        buf[idx + 3] = 255
        return
    dst_a = buf[idx + 3] / 255.0
    out_a = a + dst_a * (1.0 - a)
    if out_a <= 0:
        return
    buf[idx] = clamp_byte((r * a + buf[idx] * dst_a * (1.0 - a)) / out_a)
    buf[idx + 1] = clamp_byte((g * a + buf[idx + 1] * dst_a * (1.0 - a)) / out_a)
    buf[idx + 2] = clamp_byte((b * a + buf[idx + 2] * dst_a * (1.0 - a)) / out_a)
    buf[idx + 3] = clamp_byte(out_a * 255.0)


def sd_rounded_rect(px: float, py: float, x0: float, y0: float, x1: float, y1: float, r: float) -> float:
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    hw = (x1 - x0) * 0.5 - r
    hh = (y1 - y0) * 0.5 - r
    dx = max(abs(px - cx) - hw, 0.0)
    dy = max(abs(py - cy) - hh, 0.0)
    return math.hypot(dx, dy) - r


def render_icon(frame, size: int) -> bytearray:
    buf = bytearray(size * size * 4)

    # Standard macOS squircle proportions (~80.5% inset rounded rect on transparent canvas).
    pad = size * 0.0975
    x0 = pad
    y0 = pad
    x1 = size - pad
    y1 = size - pad
    rect_size = x1 - x0
    radius = rect_size * 0.2237

    # Subtle ambient drop shadow under squircle.
    shadow_offset_y = size * 0.015
    shadow_sigma = max(1.0, size * 0.025)
    for y in range(size):
        py = y + 0.5
        for x in range(size):
            px = x + 0.5
            d = sd_rounded_rect(px, py, x0, y0 + shadow_offset_y, x1, y1 + shadow_offset_y, radius)
            if d < shadow_sigma * 3.0:
                sa = math.exp(-(max(0.0, d) ** 2) / (2.0 * shadow_sigma * shadow_sigma)) * 0.28
                blend_px(buf, size, size, x, y, 0, 0, 0, sa)

    # Pitch-black notch squircle with subtle top glass sheen and refined hairline border.
    border_w = max(0.75, size * 0.004)
    for y in range(size):
        py = y + 0.5
        ty = max(0.0, min(1.0, (py - y0) / max(1.0, rect_size)))
        for x in range(size):
            px = x + 0.5
            d = sd_rounded_rect(px, py, x0, y0, x1, y1, radius)
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov <= 0:
                continue

            # Subtle dark glass sheen near top edge, pure #000000 body below.
            sheen = math.exp(-((ty * 3.2) ** 2)) * 22.0
            # Soft warm-amber/pink ambient glow directly behind Mochi.
            nx = (px - size * 0.5) / (rect_size * 0.42)
            ny = (py - size * 0.52) / (rect_size * 0.42)
            r2 = nx * nx + ny * ny
            glow = max(0.0, 1.0 - r2) * 14.0

            br = min(255.0, sheen * 0.85 + glow * 1.15)
            bg = min(255.0, sheen * 0.90 + glow * 0.80)
            bb = min(255.0, sheen * 1.05 + glow * 0.70)
            blend_px(buf, size, size, x, y, br, bg, bb, cov)

            # Crisp inner hairline rim so icon pops cleanly on dark Finder/Dock backgrounds.
            rim_d = abs(d + border_w * 0.5) - border_w * 0.5
            rim_cov = max(0.0, min(1.0, 0.5 - rim_d))
            if rim_cov > 0 and d <= 0.5:
                blend_px(buf, size, size, x, y, 255, 255, 255, rim_cov * 0.16 * cov)

    # Render Mochi (idle frame 0) centered inside the squircle using exact nearest-neighbor integer scaling.
    target_dim = rect_size * 0.74
    scale = int(target_dim // FRAME_W)
    if scale >= 1:
        sprite_w = FRAME_W * scale
        sprite_h = FRAME_H * scale
        ox = int(round((size - sprite_w) / 2.0))
        oy = int(round((size - sprite_h) / 2.0))
        for fy in range(FRAME_H):
            for fx in range(FRAME_W):
                r, g, b, a = frame[fy][fx]
                if a == 0:
                    continue
                af = a / 255.0
                for sy in range(scale):
                    for sx in range(scale):
                        blend_px(buf, size, size, ox + fx * scale + sx, oy + fy * scale + sy, r, g, b, af)
    else:
        # Very small fallback (16x16): clean area-sampled draw directly into squircle interior.
        sprite_w = target_dim
        sprite_h = target_dim
        ox = (size - sprite_w) / 2.0
        oy = (size - sprite_h) / 2.0
        for y in range(int(math.floor(oy)), int(math.ceil(oy + sprite_h))):
            for x in range(int(math.floor(ox)), int(math.ceil(ox + sprite_w))):
                fx = int((x + 0.5 - ox) / sprite_w * FRAME_W)
                fy = int((y + 0.5 - oy) / sprite_h * FRAME_H)
                if 0 <= fx < FRAME_W and 0 <= fy < FRAME_H:
                    r, g, b, a = frame[fy][fx]
                    if a > 0:
                        blend_px(buf, size, size, x, y, r, g, b, a / 255.0)

    return buf


def main() -> None:
    _, _, rows = read_png_rgba(SPRITESHEET_PATH)
    idle_frame = extract_frame(rows, 0)

    if ICONSET_DIR.exists():
        shutil.rmtree(ICONSET_DIR)
    ICONSET_DIR.mkdir(parents=True, exist_ok=True)
    OUTPUT_ICNS.parent.mkdir(parents=True, exist_ok=True)

    cache: dict[int, bytearray] = {}
    for filename, size in ICONSET_SPECS:
        if size not in cache:
            cache[size] = render_icon(idle_frame, size)
        write_png_rgba(ICONSET_DIR / filename, size, size, cache[size])

    write_png_rgba(PREVIEW_PNG, 512, 512, cache[512])

    subprocess.run(
        ["iconutil", "-c", "icns", str(ICONSET_DIR), "-o", str(OUTPUT_ICNS)],
        check=True,
    )
    shutil.rmtree(ICONSET_DIR)
    print(f"Generated {OUTPUT_ICNS} ({OUTPUT_ICNS.stat().st_size} bytes) and preview {PREVIEW_PNG}")


if __name__ == "__main__":
    main()
