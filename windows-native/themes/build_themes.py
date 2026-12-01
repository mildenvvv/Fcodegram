#!/usr/bin/env python3
"""
Builds Fcodegram Dark & Fcodegram Light .tdesktop-theme archives from upstream
AyuGramDesktop/tdesktop base palettes, replacing core surfaces with a clean
macOS/Benzinogram-inspired aesthetic while preserving every required palette key.
"""
import os
import re
import struct
import sys
import zipfile
import zlib


DARK_OVERRIDES = {
    "windowBg": "#12151a",
    "windowFg": "#eef2f7",
    "windowBgOver": "#1d232d",
    "windowBgRipple": "#252d3a",
    "windowFgOver": "#ffffff",
    "windowSubTextFg": "#8b98ab",
    "windowSubTextFgOver": "#a9b6c8",
    "windowBoldFg": "#f5f8fc",
    "windowBoldFgOver": "#ffffff",
    "windowBgActive": "#3b82f6",
    "windowFgActive": "#ffffff",
    "windowActiveTextFg": "#60a5fa",
    "windowShadowFg": "#000000",
    "windowShadowFgFallback": "#0c0f13",
    "shadowFg": "#00000066",
    "dialogsBg": "#14181f",
    "dialogsBgOver": "#1c222c",
    "dialogsBgRipple": "#232b38",
    "dialogsBgActive": "#2563eb",
    "dialogsNameFg": "#edf2f7",
    "dialogsNameFgOver": "#ffffff",
    "dialogsNameFgActive": "#ffffff",
    "dialogsTextFg": "#8a97aa",
    "dialogsTextFgOver": "#a5b2c5",
    "dialogsTextFgActive": "#e0ecff",
    "dialogsDateFg": "#738196",
    "dialogsDateFgOver": "#8d9cb1",
    "dialogsDateFgActive": "#dbeafe",
    "dialogsUnreadBg": "#3b82f6",
    "dialogsUnreadBgMuted": "#334155",
    "dialogsUnreadFg": "#ffffff",
    "topBarBg": "#151a22",
    "titleBg": "#11151b",
    "titleBgActive": "#11151b",
    "titleFg": "#8b98ab",
    "titleFgActive": "#eef2f7",
    "historyComposeAreaBg": "#151a22",
    "historyComposeAreaFg": "#eef2f7",
    "msgInBg": "#1b212b",
    "msgInBgSelected": "#26354d",
    "msgOutBg": "#1f3a60",
    "msgOutBgSelected": "#2b4d7d",
    "msgInShadow": "#00000033",
    "msgOutShadow": "#00000033",
    "msgInDateFg": "#7e8da3",
    "msgOutDateFg": "#9ec5fe",
    "msgInServiceFg": "#60a5fa",
    "msgOutServiceFg": "#93c5fd",
    "historyTextInFg": "#eef2f7",
    "historyTextOutFg": "#f5f9ff",
    "historyLinkInFg": "#60a5fa",
    "historyLinkOutFg": "#93c5fd",
    "menuBg": "#181d26",
    "menuBgOver": "#232b38",
    "menuBgRipple": "#2c3647",
    "menuFg": "#edf2f7",
    "menuSeparatorFg": "#252e3c",
    "sideBarBg": "#0f1318",
    "sideBarBgActive": "#1b2330",
    "sideBarBgRipple": "#202938",
    "sideBarTextFg": "#8694a8",
    "sideBarTextFgActive": "#60a5fa",
    "sideBarIconFg": "#7c8ba1",
    "sideBarIconFgActive": "#60a5fa",
    "scrollBarBg": "#ffffff26",
    "scrollBarBgOver": "#ffffff44",
}

LIGHT_OVERRIDES = {
    "windowBg": "#ffffff",
    "windowFg": "#111827",
    "windowBgOver": "#f1f5f9",
    "windowBgRipple": "#e2e8f0",
    "windowFgOver": "#0f172a",
    "windowSubTextFg": "#64748b",
    "windowSubTextFgOver": "#475569",
    "windowBoldFg": "#0f172a",
    "windowBoldFgOver": "#020617",
    "windowBgActive": "#2563eb",
    "windowFgActive": "#ffffff",
    "windowActiveTextFg": "#2563eb",
    "dialogsBg": "#f7f9fc",
    "dialogsBgOver": "#edf2f8",
    "dialogsBgRipple": "#e2eaf4",
    "dialogsBgActive": "#2563eb",
    "dialogsNameFg": "#0f172a",
    "dialogsNameFgOver": "#020617",
    "dialogsNameFgActive": "#ffffff",
    "dialogsTextFg": "#64748b",
    "dialogsTextFgOver": "#475569",
    "dialogsTextFgActive": "#e0ecff",
    "dialogsDateFg": "#94a3b8",
    "dialogsDateFgOver": "#64748b",
    "dialogsDateFgActive": "#dbeafe",
    "dialogsUnreadBg": "#2563eb",
    "dialogsUnreadBgMuted": "#cbd5e1",
    "dialogsUnreadFg": "#ffffff",
    "topBarBg": "#fafbfd",
    "titleBg": "#f3f6fa",
    "titleBgActive": "#f3f6fa",
    "titleFg": "#64748b",
    "titleFgActive": "#0f172a",
    "historyComposeAreaBg": "#ffffff",
    "historyComposeAreaFg": "#0f172a",
    "msgInBg": "#ffffff",
    "msgInBgSelected": "#dbeafe",
    "msgOutBg": "#e6f0ff",
    "msgOutBgSelected": "#cfe2ff",
    "msgInShadow": "#0f172a12",
    "msgOutShadow": "#2563eb18",
    "msgInDateFg": "#94a3b8",
    "msgOutDateFg": "#5b82c4",
    "msgInServiceFg": "#2563eb",
    "msgOutServiceFg": "#1d4ed8",
    "historyTextInFg": "#0f172a",
    "historyTextOutFg": "#0f172a",
    "historyLinkInFg": "#2563eb",
    "historyLinkOutFg": "#1d4ed8",
    "menuBg": "#ffffff",
    "menuBgOver": "#f1f5f9",
    "menuBgRipple": "#e2e8f0",
    "menuFg": "#0f172a",
    "menuSeparatorFg": "#e5e9f0",
    "sideBarBg": "#eef2f7",
    "sideBarBgActive": "#e2e8f0",
    "sideBarBgRipple": "#d8e0eb",
    "sideBarTextFg": "#64748b",
    "sideBarTextFgActive": "#2563eb",
    "sideBarIconFg": "#64748b",
    "sideBarIconFgActive": "#2563eb",
    "scrollBarBg": "#0f172a22",
    "scrollBarBgOver": "#0f172a40",
}


def make_gradient_png(width, height, top_rgb, bot_rgb):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    for y in range(height):
        t = y / max(1, height - 1)
        r = int(top_rgb[0] + (bot_rgb[0] - top_rgb[0]) * t)
        g = int(top_rgb[1] + (bot_rgb[1] - top_rgb[1]) * t)
        b = int(top_rgb[2] + (bot_rgb[2] - top_rgb[2]) * t)
        raw.append(0)
        raw.extend(bytes([r, g, b]) * width)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def patch_palette_text(base_text, overrides):
    lines = base_text.splitlines()
    seen = set()
    out = []
    key_re = re.compile(r"^([A-Za-z0-9_]+)\s*:\s*([^;]+);(.*)$")
    for line in lines:
        m = key_re.match(line)
        if m and m.group(1) in overrides:
            k = m.group(1)
            seen.add(k)
            out.append(f"{k}: {overrides[k]};{m.group(3)}")
        else:
            out.append(line)
    for k, v in overrides.items():
        if k not in seen:
            out.append(f"{k}: {v};")
    return "\n".join(out) + "\n"


def build_theme(base_zip_path, out_zip_path, overrides, bg_top, bg_bot):
    with zipfile.ZipFile(base_zip_path, "r") as zin:
        palette_name = next((n for n in zin.namelist() if n.endswith(".tdesktop-theme")), "colors.tdesktop-theme")
        base_text = zin.read(palette_name).decode("utf-8")

    patched = patch_palette_text(base_text, overrides)
    bg_png = make_gradient_png(32, 256, bg_top, bg_bot)

    os.makedirs(os.path.dirname(out_zip_path), exist_ok=True)
    with zipfile.ZipFile(out_zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zout:
        zout.writestr("colors.tdesktop-theme", patched.encode("utf-8"))
        zout.writestr("background.png", bg_png)


def main():
    if len(sys.argv) < 3:
        print("Usage: build_themes.py <upstream_resources_dir> <output_dir>")
        sys.exit(1)
    res_dir = sys.argv[1]
    out_dir = sys.argv[2]

    build_theme(
        os.path.join(res_dir, "night.tdesktop-theme"),
        os.path.join(out_dir, "fcodegram-dark.tdesktop-theme"),
        DARK_OVERRIDES,
        (16, 20, 27),
        (20, 26, 36),
    )
    build_theme(
        os.path.join(res_dir, "day-blue.tdesktop-theme"),
        os.path.join(out_dir, "fcodegram-light.tdesktop-theme"),
        LIGHT_OVERRIDES,
        (238, 243, 250),
        (230, 238, 248),
    )
    print(f"Built Fcodegram Light & Dark themes in {out_dir}")


if __name__ == "__main__":
    main()
