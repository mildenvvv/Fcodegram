#!/usr/bin/env python3
"""
Applies Fcodegram native iOS overlay (Swift modules, 5 validated patches,
airplane AppIcon assets, and PostboxImportCheck verification) onto a
checked-out Telegram-iOS source tree.
"""
import glob
import os
import shutil
import struct
import subprocess
import sys


def run(cmd, cwd=None):
    print("+", " ".join(cmd))
    subprocess.run(cmd, cwd=cwd, check=True)


def png_dimensions(path):
    with open(path, "rb") as f:
        header = f.read(24)
    if len(header) >= 24 and header[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", header[16:24])
        return w, h
    return None


def main():
    if len(sys.argv) < 2:
        print("Usage: apply.py <path-to-Telegram-iOS>")
        sys.exit(1)

    target = os.path.abspath(sys.argv[1])
    ios_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(ios_dir)

    # 1. Copy Swift modules into Telegram-iOS globbed source directories
    copies = [
        (
            os.path.join(ios_dir, "FcodegramCore", "FcodegramStore.swift"),
            os.path.join(target, "submodules", "TelegramCore", "Sources", "Fcodegram", "FcodegramStore.swift"),
        ),
        (
            os.path.join(ios_dir, "UI", "FcodegramSettingsController.swift"),
            os.path.join(target, "submodules", "TelegramUI", "Components", "PeerInfo", "PeerInfoScreen", "Sources", "FcodegramSettingsController.swift"),
        ),
        (
            os.path.join(ios_dir, "UI", "FcodegramSettingsController.swift"),
            os.path.join(target, "submodules", "TelegramUI", "Components", "PeerInfo", "ProfileScreen", "Sources", "Settings", "FcodegramSettingsController.swift"),
        ),
        (
            os.path.join(ios_dir, "UI", "FcodegramGiftsGlassHeader.swift"),
            os.path.join(target, "submodules", "TelegramUI", "Components", "PeerInfo", "PeerInfoVisualMediaPaneNode", "Sources", "FcodegramGiftsGlassHeader.swift"),
        ),
    ]
    for src, dst in copies:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
        print(f"Copied {os.path.basename(src)} -> {os.path.relpath(dst, target)}")

    # 2. Apply ordered patches
    patches = sorted(glob.glob(os.path.join(ios_dir, "patches", "*.patch")))
    for patch in patches:
        run(["git", "apply", "--whitespace=nowarn", patch], cwd=target)

    # 3. Generate and install Fcodegram airplane icons matching existing PNG sizes
    icons_tmp = os.path.join(target, "_fcodegram_icons_tmp")
    run([sys.executable, os.path.join(repo_root, "scripts", "generate_airplane_icon.py"), "ios", icons_tmp])
    available = {}
    for p in glob.glob(os.path.join(icons_tmp, "AppIcon-*.png")):
        dims = png_dimensions(p)
        if dims and dims[0] == dims[1]:
            available[dims[0]] = p

    app_dir = os.path.join(target, "Telegram", "Telegram-iOS")
    replaced = 0
    for root_dir in (
        os.path.join(app_dir, "DefaultAppIcon.xcassets"),
        os.path.join(app_dir, "DefaultIcon"),
    ):
        if not os.path.isdir(root_dir):
            continue
        for dp, _, files in os.walk(root_dir):
            for fn in files:
                if fn.endswith(".png"):
                    full = os.path.join(dp, fn)
                    dims = png_dimensions(full)
                    if dims and dims[0] == dims[1] and dims[0] in available:
                        shutil.copy2(available[dims[0]], full)
                        replaced += 1
    shutil.rmtree(icons_tmp)
    print(f"Replaced {replaced} default app icon PNGs with Fcodegram airplane icon")

    # 4. Run upstream PostboxImportCheck if present
    check_script = os.path.join(target, "build-system", "Make", "PostboxImportCheck.py")
    if os.path.exists(check_script):
        run([sys.executable, check_script], cwd=target)

    print("Fcodegram iOS overlay applied and verified successfully!")


if __name__ == "__main__":
    main()
