#!/usr/bin/env python3
"""
Repack Kurganium.ipa into Fcodegram.ipa:
  1. Rebrands CFBundleDisplayName / CFBundleName -> Fcodegram (keeps Kurganium's native ProfileMaskStore & GiftSlugRenderer).
  2. Injects compiled FcodegramTweak.dylib into Payload/Telegram.app/Frameworks/ and adds LC_LOAD_DYLIB to Payload/Telegram.app/Telegram.
  3. Optionally replaces AppIcon*.png when --icon <png> is passed.
"""
import argparse
import plistlib
import struct
import zipfile
from pathlib import Path

MH_MAGIC_64 = 0xFEEDFACF
LC_LOAD_DYLIB = 0xC
LC_SEGMENT_64 = 0x19


def inject_lc_load_dylib(macho: bytes, dylib_path: str) -> bytes:
    """Append an LC_LOAD_DYLIB load command into the 64-bit Mach-O header padding space."""
    if dylib_path.encode("utf-8") in macho[:16384]:
        print(f"LC_LOAD_DYLIB already present for {dylib_path}")
        return macho

    buf = bytearray(macho)
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from("<IIIIIIII", buf, 0)
    if magic != MH_MAGIC_64:
        raise ValueError(f"Expected 64-bit Mach-O (0xfeedfacf), got {hex(magic)}")

    # Find lowest non-zero section file offset in __TEXT to verify free header padding
    off = 32
    min_sec_off = len(buf)
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", buf, off)
        if cmd == LC_SEGMENT_64:
            segname = buf[off + 8 : off + 24].split(b"\x00", 1)[0]
            nsects = struct.unpack_from("<I", buf, off + 64)[0]
            if segname == b"__TEXT":
                sec_off = off + 72
                for _ in range(nsects):
                    file_off = struct.unpack_from("<I", buf, sec_off + 48)[0]
                    if file_off > 0 and file_off < min_sec_off:
                        min_sec_off = file_off
                    sec_off += 80
        off += cmdsize

    path_bytes = dylib_path.encode("utf-8") + b"\x00"
    raw_size = 24 + len(path_bytes)
    cmdsize = (raw_size + 7) & ~7
    insert_at = 32 + sizeofcmds
    if insert_at + cmdsize > min_sec_off:
        raise RuntimeError(f"Not enough Mach-O header padding ({min_sec_off - insert_at} < {cmdsize})")

    lc = bytearray(cmdsize)
    struct.pack_into("<IIIIII", lc, 0, LC_LOAD_DYLIB, cmdsize, 24, 2, 0x00010000, 0x00010000)
    lc[24 : 24 + len(path_bytes)] = path_bytes
    buf[insert_at : insert_at + cmdsize] = lc

    # Update header ncmds + sizeofcmds
    struct.pack_into("<II", buf, 16, ncmds + 1, sizeofcmds + cmdsize)
    print(f"Injected LC_LOAD_DYLIB ({cmdsize}B): {dylib_path}")
    return bytes(buf)


def repack(base_ipa: Path, out_ipa: Path, dylib: Path | None, icon_png: Path | None, app_name: str) -> None:
    icon_img = None
    if icon_png and icon_png.exists():
        from PIL import Image
        icon_img = Image.open(icon_png).convert("RGBA")

    dylib_rel = "Payload/Telegram.app/Frameworks/FcodegramTweak.dylib"
    dylib_load = "@executable_path/Frameworks/FcodegramTweak.dylib"

    with zipfile.ZipFile(base_ipa, "r") as zin, zipfile.ZipFile(out_ipa, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
        for item in zin.infolist():
            name = item.filename
            # Drop old Apple code signatures so AltStore/SideStore/TrollStore/ESign can sign cleanly
            if "/_CodeSignature/" in name or name.endswith("embedded.mobileprovision"):
                continue

            data = zin.read(name)

            if name == "Payload/Telegram.app/Info.plist":
                pl = plistlib.loads(data)
                pl["CFBundleDisplayName"] = app_name
                pl["CFBundleName"] = app_name
                # Strip foreign AltStore Team ID suffix (e.g. app.missed.messenger.7JUF8P4UF8 -> app.missed.messenger)
                alt_bid = pl.pop("ALTBundleIdentifier", None)
                if alt_bid:
                    pl["CFBundleIdentifier"] = alt_bid
                # Switch default primary icon from bear -> sleek dark Telegram paper plane (BlackClassicIcon)
                if icon_png is None and isinstance(pl.get("CFBundleIcons"), dict):
                    pl["CFBundleIcons"]["CFBundlePrimaryIcon"] = {
                        "CFBundleIconFiles": [
                            "BlackClassicIcon",
                            "BlackClassicIconIpad",
                            "BlackClassicIconLargeIpad",
                            "BlackClassicNotificationIcon",
                        ]
                    }
                    if isinstance(pl.get("CFBundleIcons~ipad"), dict):
                        pl["CFBundleIcons~ipad"]["CFBundlePrimaryIcon"] = pl["CFBundleIcons"]["CFBundlePrimaryIcon"]
                data = plistlib.dumps(pl, fmt=plistlib.FMT_BINARY)
            elif name == "Payload/Telegram.app/Telegram" and dylib and dylib.exists():
                data = inject_lc_load_dylib(data, dylib_load)
            elif icon_img is not None and name.startswith("Payload/Telegram.app/AppIcon") and name.endswith(".png"):
                import io
                from PIL import Image
                try:
                    orig = Image.open(io.BytesIO(data))
                    resized = icon_img.resize(orig.size, Image.Resampling.LANCZOS)
                    buf = io.BytesIO()
                    resized.save(buf, format="PNG")
                    data = buf.getvalue()
                except Exception:
                    pass

            zi = zipfile.ZipInfo(name, date_time=item.date_time)
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = item.external_attr
            zout.writestr(zi, data)

        if dylib and dylib.exists():
            zi = zipfile.ZipInfo(dylib_rel)
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o100755 << 16
            zout.writestr(zi, dylib.read_bytes())
            print(f"Added {dylib_rel} ({dylib.stat().st_size} bytes)")

    print(f"DONE -> {out_ipa} ({out_ipa.stat().st_size / 1024 / 1024:.2f} MB)")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, type=Path, help="Base Kurganium.ipa path")
    ap.add_argument("--out", required=True, type=Path, help="Output Fcodegram.ipa path")
    ap.add_argument("--dylib", type=Path, default=None, help="Compiled arm64 FcodegramTweak.dylib")
    ap.add_argument("--icon", type=Path, default=None, help="Optional custom 1024x1024 PNG icon")
    ap.add_argument("--name", default="Fcodegram", help="App display name")
    args = ap.parse_args()
    repack(args.base, args.out, args.dylib, args.icon, args.name)


if __name__ == "__main__":
    main()
