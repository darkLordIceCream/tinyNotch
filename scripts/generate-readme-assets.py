#!/usr/bin/env python3
"""Render crisp PNG visual assets for README.md from the real Mochi spritesheet (pure stdlib)."""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPRITESHEET_PATH = ROOT / "Sources" / "TinyNotchApp" / "Resources" / "Skins" / "mochi" / "spritesheet.png"
ASSETS_DIR = ROOT / "docs" / "assets"

FRAME_W = 20
FRAME_H = 20
COLS = 5


def read_png_rgba(path: Path) -> tuple[int, int, list[list[tuple[int, int, int, int]]]]:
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


def extract_frame(rows, index: int) -> list[list[tuple[int, int, int, int]]]:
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


def blend_px(buf: bytearray, w: int, h: int, x: int, y: int, r: int, g: int, b: int, a: float) -> None:
    if not (0 <= x < w and 0 <= y < h) or a <= 0:
        return
    idx = (y * w + x) * 4
    if a >= 0.999:
        buf[idx] = r
        buf[idx + 1] = g
        buf[idx + 2] = b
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


def draw_rounded_rect(buf: bytearray, w: int, h: int, x0: float, y0: float, x1: float, y1: float, r: float, color, alpha: float = 1.0) -> None:
    cr, cg, cb = color
    ix0 = max(0, int(math.floor(x0 - 2)))
    iy0 = max(0, int(math.floor(y0 - 2)))
    ix1 = min(w, int(math.ceil(x1 + 2)))
    iy1 = min(h, int(math.ceil(y1 + 2)))
    for y in range(iy0, iy1):
        py = y + 0.5
        for x in range(ix0, ix1):
            px = x + 0.5
            d = sd_rounded_rect(px, py, x0, y0, x1, y1, r)
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov > 0:
                blend_px(buf, w, h, x, y, cr, cg, cb, cov * alpha)


def draw_rounded_border(buf: bytearray, w: int, h: int, x0: float, y0: float, x1: float, y1: float, r: float, thickness: float, color, alpha: float = 1.0) -> None:
    cr, cg, cb = color
    ix0 = max(0, int(math.floor(x0 - 2)))
    iy0 = max(0, int(math.floor(y0 - 2)))
    ix1 = min(w, int(math.ceil(x1 + 2)))
    iy1 = min(h, int(math.ceil(y1 + 2)))
    for y in range(iy0, iy1):
        py = y + 0.5
        for x in range(ix0, ix1):
            px = x + 0.5
            d = abs(sd_rounded_rect(px, py, x0, y0, x1, y1, r)) - thickness * 0.5
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov > 0:
                blend_px(buf, w, h, x, y, cr, cg, cb, cov * alpha)


def draw_circle(buf: bytearray, w: int, h: int, cx: float, cy: float, radius: float, color, alpha: float = 1.0) -> None:
    cr, cg, cb = color
    ix0 = max(0, int(math.floor(cx - radius - 2)))
    iy0 = max(0, int(math.floor(cy - radius - 2)))
    ix1 = min(w, int(math.ceil(cx + radius + 2)))
    iy1 = min(h, int(math.ceil(cy + radius + 2)))
    for y in range(iy0, iy1):
        py = y + 0.5
        for x in range(ix0, ix1):
            px = x + 0.5
            d = math.hypot(px - cx, py - cy) - radius
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov > 0:
                blend_px(buf, w, h, x, y, cr, cg, cb, cov * alpha)


def blit_sprite_nearest(buf: bytearray, w: int, h: int, frame, ox: int, oy: int, scale: int) -> None:
    for y in range(FRAME_H):
        for x in range(FRAME_W):
            r, g, b, a = frame[y][x]
            if a == 0:
                continue
            af = a / 255.0
            for sy in range(scale):
                for sx in range(scale):
                    blend_px(buf, w, h, ox + x * scale + sx, oy + y * scale + sy, r, g, b, af)


def render_hero(rows) -> None:
    w, h = 1120, 340
    buf = bytearray(w * h * 4)

    # Outer frame bounds (rounded MacBook top viewport floating on transparent canvas)
    fx0, fy0, fx1, fy1, fr = 0.0, 0.0, float(w), float(h), 24.0

    # Paint sleek dark-aurora macOS wallpaper inside rounded frame
    for y in range(h):
        py = y + 0.5
        ty = y / max(1, h - 1)
        for x in range(w):
            px = x + 0.5
            d = sd_rounded_rect(px, py, fx0, fy0, fx1, fy1, fr)
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov <= 0:
                continue

            tx = x / max(1, w - 1)
            # Deep base slate-indigo gradient
            r = 22.0 + 18.0 * tx + 6.0 * (1.0 - ty)
            g = 28.0 + 10.0 * (1.0 - ty) + 12.0 * ty
            b = 54.0 + 28.0 * (1.0 - ty) + 16.0 * tx

            # Soft aurora radial glows
            g1 = math.exp(-((tx - 0.16) ** 2 / 0.09 + (ty - 0.28) ** 2 / 0.26))
            g2 = math.exp(-((tx - 0.85) ** 2 / 0.10 + (ty - 0.24) ** 2 / 0.24))
            g3 = math.exp(-((tx - 0.52) ** 2 / 0.18 + (ty - 1.02) ** 2 / 0.30))

            r += g1 * 62.0 + g2 * 116.0 + g3 * 24.0
            g += g1 * 96.0 + g2 * 56.0 + g3 * 124.0
            b += g1 * 172.0 + g2 * 158.0 + g3 * 136.0

            idx = (y * w + x) * 4
            buf[idx] = clamp_byte(r)
            buf[idx + 1] = clamp_byte(g)
            buf[idx + 2] = clamp_byte(b)
            buf[idx + 3] = clamp_byte(cov * 255.0)

    # Subtle outer glass border
    draw_rounded_border(buf, w, h, 0.75, 0.75, w - 0.75, h - 0.75, fr, 1.5, (255, 255, 255), 0.14)

    # Translucent macOS menu bar (68px tall at 2x Retina scale -> 34pt)
    mb_h = 68
    for y in range(mb_h):
        for x in range(w):
            d = sd_rounded_rect(x + 0.5, y + 0.5, fx0, fy0, fx1, fy1, fr)
            if d > 0.5:
                continue
            cov = max(0.0, min(1.0, 0.5 - d))
            blend_px(buf, w, h, x, y, 14, 18, 30, 0.48 * cov)
    for x in range(w):
        if sd_rounded_rect(x + 0.5, mb_h + 0.5, fx0, fy0, fx1, fy1, fr) <= 0:
            blend_px(buf, w, h, x, mb_h, 255, 255, 255, 0.11)

    # Minimal crisp menu bar placeholders (left: Apple dot + app pills; right: status pills)
    draw_circle(buf, w, h, 36, 34, 8, (255, 255, 255), 0.85)
    draw_rounded_rect(buf, w, h, 62, 27, 118, 41, 6, (255, 255, 255), 0.82)
    draw_rounded_rect(buf, w, h, 136, 29, 174, 39, 5, (255, 255, 255), 0.42)
    draw_rounded_rect(buf, w, h, 192, 29, 228, 39, 5, (255, 255, 255), 0.42)
    draw_rounded_rect(buf, w, h, 246, 29, 286, 39, 5, (255, 255, 255), 0.42)

    draw_rounded_rect(buf, w, h, w - 92, 27, w - 30, 41, 6, (255, 255, 255), 0.72)
    draw_rounded_rect(buf, w, h, w - 144, 24, w - 108, 44, 5, (255, 255, 255), 0.55)
    draw_rounded_rect(buf, w, h, w - 110, 30, w - 105, 38, 2, (255, 255, 255), 0.48)
    draw_circle(buf, w, h, w - 166, 34, 7, (255, 255, 255), 0.55)
    draw_circle(buf, w, h, w - 196, 34, 7, (255, 255, 255), 0.42)

    # Subtle decorative desktop window card hint below the menu bar
    wx0, wy0, wx1, wy1 = 152.0, 128.0, w - 152.0, h + 30.0
    # Soft drop shadow (wide margin so Gaussian falloff never clips)
    for y in range(84, h):
        for x in range(100, w - 100):
            d = sd_rounded_rect(x + 0.5, y + 0.5, wx0, wy0, wx1, wy1, 20.0)
            if d > 0:
                sa = math.exp(-d * d / 260.0) * 0.24
                blend_px(buf, w, h, x, y, 0, 0, 0, sa)
    draw_rounded_rect(buf, w, h, wx0, wy0, wx1, wy1, 20.0, (255, 255, 255), 0.08)
    draw_rounded_border(buf, w, h, wx0, wy0, wx1, wy1, 20.0, 1.5, (255, 255, 255), 0.14)
    # Window traffic lights
    draw_circle(buf, w, h, wx0 + 28, wy0 + 24, 6, (255, 95, 87), 0.85)
    draw_circle(buf, w, h, wx0 + 50, wy0 + 24, 6, (254, 188, 46), 0.85)
    draw_circle(buf, w, h, wx0 + 72, wy0 + 24, 6, (40, 200, 64), 0.85)
    # Window divider + clean skeleton lines
    for x in range(int(wx0) + 1, int(wx1)):
        blend_px(buf, w, h, x, int(wy0) + 48, 255, 255, 255, 0.10)
    draw_rounded_rect(buf, w, h, wx0 + 36, wy0 + 82, wx0 + 240, wy0 + 96, 6, (255, 255, 255), 0.24)
    draw_rounded_rect(buf, w, h, wx0 + 36, wy0 + 114, wx0 + 430, wy0 + 126, 6, (255, 255, 255), 0.14)
    draw_rounded_rect(buf, w, h, wx0 + 36, wy0 + 142, wx0 + 360, wy0 + 154, 6, (255, 255, 255), 0.14)
    draw_rounded_rect(buf, w, h, wx0 + 36, wy0 + 170, wx0 + 280, wy0 + 182, 6, (255, 255, 255), 0.10)

    # Physical MacBook notch (312px wide at 2x = 156pt) + seamless 76px right ear (38pt)
    notch_w = 358  # 179pt @ 2x (exact match to user's 1470x956 MacBook!)
    ear_w = 76     # 38pt @ 2x
    nh = 69        # 34.5pt @ 2x (flush top + 1pt downward bleed visual feel)
    sr = 20.0      # 10pt concave shoulder radius @ 2x
    cr = 20.0      # 10pt bottom corner radius @ 2x

    notch_x0 = (w - notch_w) / 2.0
    body_x0 = notch_x0
    body_x1 = notch_x0 + notch_w + ear_w

    # Subtle ambient shadow under the notch body
    for y in range(0, nh + 26):
        for x in range(int(body_x0 - sr - 20), int(body_x1 + sr + 20)):
            d = sd_rounded_rect(x + 0.5, y + 0.5, body_x0, -24.0, body_x1, float(nh), cr)
            if d > 0:
                sa = math.exp(-d * d / 240.0) * 0.30
                blend_px(buf, w, h, x, y, 0, 0, 0, sa)

    # Pure #000000 notch + seamless right ear body
    draw_rounded_rect(buf, w, h, body_x0, -24.0, body_x1, float(nh), cr, (0, 0, 0), 1.0)

    # Left concave shoulder fillet hugging the top bezel (0..sr, 0..sr)
    for y in range(0, int(sr) + 2):
        py = y + 0.5
        for x in range(int(body_x0 - sr) - 2, int(body_x0) + 1):
            px = x + 0.5
            # Outside circle centered at (body_x0 - sr, sr) with radius sr
            dist = math.hypot(px - (body_x0 - sr), py - sr)
            cov = max(0.0, min(1.0, dist - (sr - 0.5)))
            if cov > 0:
                blend_px(buf, w, h, x, y, 0, 0, 0, cov)

    # Right concave shoulder fillet hugging the top bezel
    for y in range(0, int(sr) + 2):
        py = y + 0.5
        for x in range(int(body_x1) - 1, int(body_x1 + sr) + 2):
            px = x + 0.5
            dist = math.hypot(px - (body_x1 + sr), py - sr)
            cov = max(0.0, min(1.0, dist - (sr - 0.5)))
            if cov > 0:
                blend_px(buf, w, h, x, y, 0, 0, 0, cov)

    # Subtle webcam lens dead-center inside physical notch housing
    cam_cx = w / 2.0
    cam_cy = 34.0
    draw_circle(buf, w, h, cam_cx, cam_cy, 10.0, (18, 22, 34), 1.0)
    draw_circle(buf, w, h, cam_cx, cam_cy, 5.2, (24, 52, 118), 0.72)
    draw_circle(buf, w, h, cam_cx - 1.8, cam_cy - 1.8, 1.8, (147, 197, 253), 0.55)

    # Real pixel-crisp Mochi kitten (frame 9: happy petted heart!) inside the right ear
    #Wait: frame 0 (idle) looks iconic in hero, with tiny cute sparkle — let's use frame 9? No, frame 0 is classic quiet charm, frame 9 shows joy! Let's show frame 9 (petted heart) in hero so personality pops instantly!
    mochi_scale = 3  # 20*3 = 60px inside 76x69 ear
    mochi_frame = extract_frame(rows, 9)
    mochi_ox = int(notch_x0 + notch_w + (ear_w - FRAME_W * mochi_scale) / 2)
    mochi_oy = int(nh - FRAME_H * mochi_scale - 4)
    blit_sprite_nearest(buf, w, h, mochi_frame, mochi_ox, mochi_oy, mochi_scale)

    out_path = ASSETS_DIR / "hero-preview.png"
    write_png_rgba(out_path, w, h, buf)
    print(f"Wrote {out_path} ({w}x{h})")


def render_states_strip(rows) -> None:
    frames_to_show = [0, 2, 7, 9, 11]  # idle, blink, glance_down_right, petted, sleep
    card_w, card_h = 188, 188
    gap = 20
    pad = 16
    w = pad * 2 + card_w * len(frames_to_show) + gap * (len(frames_to_show) - 1)
    h = pad * 2 + card_h
    buf = bytearray(w * h * 4)

    scale = 6  # 20x20 -> 120x120 crisp pixel cat per tile
    for i, frame_idx in enumerate(frames_to_show):
        x0 = float(pad + i * (card_w + gap))
        y0 = float(pad)
        x1 = x0 + card_w
        y1 = y0 + card_h

        # Soft shadow under each tile
        for y in range(int(y0 - 4), min(h, int(y1 + 14))):
            for x in range(max(0, int(x0 - 8)), min(w, int(x1 + 8))):
                d = sd_rounded_rect(x + 0.5, y + 0.5, x0, y0 + 4, x1, y1 + 4, 24.0)
                if d > 0:
                    blend_px(buf, w, h, x, y, 0, 0, 0, math.exp(-d * d / 70.0) * 0.20)

        # Pure notch-black rounded card
        draw_rounded_rect(buf, w, h, x0, y0, x1, y1, 24.0, (0, 0, 0), 1.0)
        draw_rounded_border(buf, w, h, x0 + 0.75, y0 + 0.75, x1 - 0.75, y1 - 0.75, 24.0, 1.5, (255, 255, 255), 0.16)

        # Subtle highlight halo for petted frame
        if frame_idx == 9:
            cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
            for y in range(int(y0) + 2, int(y1) - 2):
                for x in range(int(x0) + 2, int(x1) - 2):
                    r2 = ((x - cx) ** 2 + (y - cy) ** 2) / (86.0 ** 2)
                    if r2 < 1.0:
                        blend_px(buf, w, h, x, y, 251, 113, 133, (1.0 - r2) * 0.12)
        elif frame_idx == 11:
            cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
            for y in range(int(y0) + 2, int(y1) - 2):
                for x in range(int(x0) + 2, int(x1) - 2):
                    r2 = ((x - cx) ** 2 + (y - cy) ** 2) / (86.0 ** 2)
                    if r2 < 1.0:
                        blend_px(buf, w, h, x, y, 147, 197, 253, (1.0 - r2) * 0.11)

        frame = extract_frame(rows, frame_idx)
        ox = int(x0 + (card_w - FRAME_W * scale) / 2)
        oy = int(y0 + (card_h - FRAME_H * scale) / 2)
        blit_sprite_nearest(buf, w, h, frame, ox, oy, scale)

    out_path = ASSETS_DIR / "mochi-states.png"
    write_png_rgba(out_path, w, h, buf)
    print(f"Wrote {out_path} ({w}x{h})")


def main() -> None:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    _, _, rows = read_png_rgba(SPRITESHEET_PATH)
    render_hero(rows)
    render_states_strip(rows)


if __name__ == "__main__":
    main()
