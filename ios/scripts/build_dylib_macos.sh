#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/FcodegramTweak.dylib"
mkdir -p "$ROOT/build"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
clang \
  -arch arm64 \
  -isysroot "$SDK" \
  -mios-version-min=15.0 \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -install_name "@executable_path/Frameworks/FcodegramTweak.dylib" \
  -framework Foundation \
  -framework UIKit \
  "$ROOT/src/fcodegram_ios_tl.c" \
  "$ROOT/src/FcodegramMTProtoHook.m" \
  "$ROOT/src/FcodegramMenuController.m" \
  -o "$OUT"

codesign -f -s - "$OUT" || true
ls -lh "$OUT"
echo "Built iOS dylib -> $OUT"
