#!/usr/bin/env python3
"""
Pure-Python zero-dependency generator for Fcodegram airplane icons (PNG + Windows ICO).
Draws an anti-aliased modern gradient background with a clean geometric paper airplane.
"""
import math
import os
import struct
import sys
import zlib


def point_in_triangle(px, py, ax, ay, bx, by, cx, cy):
    d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
    d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
    d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
    has_neg = (d1 < 0) or (d2 < 0) or (d3 < 0)
    has_pos = (d1 > 0) or (d2 > 0) or (d3 > 0)
    return not (has_neg and has_pos)


def sample_airplane_icon(u, v, rounded_mask=False, badge_mode=False):
    """
    u, v in [0, 1]. Returns (r, g, b, a) in 0..255.
    """
    # Optional rounded-rect alpha mask (for Windows ICO / settings badge)
    alpha = 1.0
    if rounded_mask:
        rad = 0.225
        dx = max(abs(u - 0.5) - (0.5 - rad), 0.0)
        dy = max(abs(v - 0.5) - (0.5 - rad), 0.0)
        dist = math.hypot(dx, dy) - rad
        if dist > 0.008:
            return (0, 0, 0, 0)
        elif dist > -0.008:
            alpha = max(0.0, min(1.0, (0.008 - dist) / 0.016))

    # Background: sleek macOS/Benzinogram blue-to-indigo gradient
    t = 0.35 * u + 0.65 * v
    if badge_mode:
        # Clean graphite-blue badge for Settings entry (no "blue person" icon)
        r = int(28 + (42 - 28) * t)
        g = int(124 + (92 - 124) * t)
        b = int(236 + (214 - 236) * t)
    else:
        r = int(38 + (24 - 38) * t)
        g = int(166 + (108 - 166) * t)
        b = int(246 + (224 - 246) * t)

    # Subtle radial highlight at top-left
    d_hl = math.hypot(u - 0.28, v - 0.22)
    hl = max(0.0, 1.0 - d_hl * 1.45) * 0.18
    r = min(255, int(r + (255 - r) * hl))
    g = min(255, int(g + (255 - g) * hl))
    b = min(255, int(b + (255 - b) * hl))

    # Paper airplane geometry (classic crisp Telegram-style silhouette, slight Fcodegram tilt)
    # Main upper wing
    in_upper = point_in_triangle(u, v, 0.17, 0.49, 0.80, 0.23, 0.42, 0.59)
    # Lower right wing
    in_lower = point_in_triangle(u, v, 0.48, 0.64, 0.80, 0.23, 0.70, 0.78)
    # Inner fold shadow
    in_fold = point_in_triangle(u, v, 0.42, 0.59, 0.80, 0.23, 0.48, 0.64)
    # Tail notch
    in_tail = point_in_triangle(u, v, 0.42, 0.59, 0.48, 0.64, 0.44, 0.76)
    in_tail_hi = point_in_triangle(u, v, 0.44, 0.76, 0.55, 0.68, 0.48, 0.64)

    if in_upper or in_lower:
        r, g, b = 255, 255, 255
    elif in_fold:
        r, g, b = 206, 228, 248
    elif in_tail:
        r, g, b = 178, 210, 240
    elif in_tail_hi:
        r, g, b = 196, 220, 245

    return (r, g, b, int(round(alpha * 255)))


def render_rgba(size, rounded_mask=False, badge_mode=False, ss=2):
    out = bytearray(size * size * 4)
    inv_s = 1.0 / (size * ss)
    inv_ss2 = 1.0 / (ss * ss)
    idx = 0
    for y in range(size):
        for x in range(size):
            sr = sg = sb = sa = 0
            for sy in range(ss):
                v = (y * ss + sy + 0.5) * inv_s
                for sx in range(ss):
                    u = (x * ss + sx + 0.5) * inv_s
                    cr, cg, cb, ca = sample_airplane_icon(u, v, rounded_mask, badge_mode)
                    sr += cr * ca
                    sg += cg * ca
                    sb += cb * ca
                    sa += ca
            a = int(round(sa * inv_ss2))
            if sa > 0:
                r = int(round(sr / sa))
                g = int(round(sg / sa))
                b = int(round(sb / sa))
            else:
                r = g = b = 0
            out[idx] = r
            out[idx + 1] = g
            out[idx + 2] = b
            out[idx + 3] = a
            idx += 4
    return bytes(out)


def encode_png(width, height, rgba_bytes):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type 0
        raw.extend(rgba_bytes[y * stride:(y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def write_png(path, size, rounded_mask=False, badge_mode=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ss = 3 if size <= 128 else 2
    rgba = render_rgba(size, rounded_mask=rounded_mask, badge_mode=badge_mode, ss=ss)
    with open(path, "wb") as f:
        f.write(encode_png(size, size, rgba))


def write_ico(path, sizes=(16, 32, 48, 64, 128, 256)):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    images = []
    for sz in sizes:
        ss = 4 if sz <= 48 else 2
        rgba = render_rgba(sz, rounded_mask=True, badge_mode=False, ss=ss)
        png = encode_png(sz, sz, rgba)
        images.append((sz, png))

    # ICO header: reserved(2), type=1(2), count(2)
    header = struct.pack("<HHH", 0, 1, len(images))
    entries = bytearray()
    offset = 6 + 16 * len(images)
    blobs = bytearray()
    for sz, png in images:
        dim = 0 if sz >= 256 else sz
        entries.extend(struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(png), offset))
        blobs.extend(png)
        offset += len(png)
    with open(path, "wb") as f:
        f.write(header + bytes(entries) + bytes(blobs))


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    out_dir = sys.argv[2] if len(sys.argv) > 2 else "."

    if mode in ("all", "ios"):
        ios_dir = os.path.join(out_dir, "ios-icons") if mode == "all" else out_dir
        for sz in (40, 58, 60, 80, 87, 120, 152, 167, 180, 1024):
            write_png(os.path.join(ios_dir, f"AppIcon-{sz}.png"), sz, rounded_mask=False)
        for scale, sz in ((2, 58), (3, 87)):
            write_png(os.path.join(ios_dir, f"SettingsAirplane@{scale}x.png"), sz, rounded_mask=True, badge_mode=True)

    if mode in ("all", "windows"):
        win_dir = os.path.join(out_dir, "win-icons") if mode == "all" else out_dir
        write_ico(os.path.join(win_dir, "icon.ico"))
        for sz in (128, 256, 512):
            write_png(os.path.join(win_dir, f"icon{sz}.png"), sz, rounded_mask=True)

    print(f"Generated Fcodegram airplane icons ({mode}) into {out_dir}")


if __name__ == "__main__":
    main()
