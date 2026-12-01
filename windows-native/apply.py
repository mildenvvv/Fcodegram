#!/usr/bin/env python3
"""
Applies Fcodegram native Windows overlay (patches, C++ fcodegram module,
Light & Dark macOS-inspired themes, and airplane icons) onto a checked-out
AyuGramDesktop source tree.
"""
import glob
import os
import shutil
import subprocess
import sys


def run(cmd, cwd=None):
    print("+", " ".join(cmd))
    subprocess.run(cmd, cwd=cwd, check=True)


def main():
    if len(sys.argv) < 2:
        print("Usage: apply.py <path-to-AyuGramDesktop>")
        sys.exit(1)

    target = os.path.abspath(sys.argv[1])
    win_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(win_dir)

    # 1. Copy Fcodegram C++ module into Telegram/SourceFiles/fcodegram/
    src_mod = os.path.join(win_dir, "fcodegram")
    dst_mod = os.path.join(target, "Telegram", "SourceFiles", "fcodegram")
    if os.path.exists(dst_mod):
        shutil.rmtree(dst_mod)
    shutil.copytree(src_mod, dst_mod)
    print(f"Copied {src_mod} -> {dst_mod}")

    # 2. Apply ordered patches
    patches = sorted(glob.glob(os.path.join(win_dir, "patches", "*.patch")))
    for patch in patches:
        run(["git", "apply", "--whitespace=nowarn", patch], cwd=target)

    # 3. Generate and install Fcodegram Light & Dark themes
    res_dir = os.path.join(target, "Telegram", "Resources")
    themes_tmp = os.path.join(target, "_fcodegram_themes_tmp")
    run([sys.executable, os.path.join(win_dir, "themes", "build_themes.py"), res_dir, themes_tmp])
    shutil.copy2(
        os.path.join(themes_tmp, "fcodegram-dark.tdesktop-theme"),
        os.path.join(res_dir, "night.tdesktop-theme"),
    )
    shutil.copy2(
        os.path.join(themes_tmp, "fcodegram-light.tdesktop-theme"),
        os.path.join(res_dir, "day-blue.tdesktop-theme"),
    )
    shutil.rmtree(themes_tmp)

    # 4. Generate and install Fcodegram airplane icons
    icons_tmp = os.path.join(target, "_fcodegram_icons_tmp")
    run([sys.executable, os.path.join(repo_root, "scripts", "generate_airplane_icon.py"), "windows", icons_tmp])
    art_dir = os.path.join(res_dir, "art")
    shutil.copy2(os.path.join(icons_tmp, "icon.ico"), os.path.join(art_dir, "icon256.ico"))
    for sz in (128, 256, 512):
        dst_png = os.path.join(art_dir, f"icon{sz}.png")
        if os.path.exists(dst_png):
            shutil.copy2(os.path.join(icons_tmp, f"icon{sz}.png"), dst_png)
    for logo_name in ("logo_256.png", "logo_256_no_margin.png"):
        dst_logo = os.path.join(art_dir, logo_name)
        if os.path.exists(dst_logo):
            shutil.copy2(os.path.join(icons_tmp, "icon256.png"), dst_logo)
    ayu_default_dir = os.path.join(art_dir, "ayu", "default")
    if os.path.isdir(ayu_default_dir):
        ico_dst = os.path.join(ayu_default_dir, "app_icon.ico")
        if os.path.exists(ico_dst):
            shutil.copy2(os.path.join(icons_tmp, "icon.ico"), ico_dst)
        png_dst = os.path.join(ayu_default_dir, "app.png")
        if os.path.exists(png_dst):
            shutil.copy2(os.path.join(icons_tmp, "icon512.png"), png_dst)
    shutil.rmtree(icons_tmp)

    print("Fcodegram Windows overlay applied successfully!")


if __name__ == "__main__":
    main()
