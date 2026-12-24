#!/usr/bin/env bash
# Builds the bundled Plug tweak dylibs for arm64 iOS into Sources/Tweaks so
# XcodeGen picks them up as app resources. Run before `xcodegen generate`.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/Sources/Tweaks"
SRC_DIR="$ROOT/Tweaks"
mkdir -p "$OUT"

if ! command -v xcrun >/dev/null 2>&1; then
  echo "build_tweaks.sh: xcrun not available; keeping any prebuilt tweak libraries in $OUT" >&2
  exit 0
fi

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
for src in "$SRC_DIR"/*.m; do
  [ -e "$src" ] || continue
  name="$(basename "$src" .m)"
  out="$OUT/$name.pluglib"
  echo "building tweak dylib: $name -> $name.pluglib"
  xcrun --sdk iphoneos clang -arch arm64 \
    -miphoneos-version-min=15.0 \
    -dynamiclib -fobjc-arc -O2 \
    -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
    -isysroot "$SDK" \
    "$src" -o "$out"
  # Ad-hoc sign so the dylib is loadable inside the unsigned/CI IPA.
  codesign --force --sign - "$out" >/dev/null 2>&1 || true
done

ls -lh "$OUT"/*.pluglib
