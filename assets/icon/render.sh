#!/usr/bin/env bash
# Reproducible icon build.  Usage: assets/icon/render.sh
# Renders icon.svg -> 1024x1024 opaque sRGB PNGs (light, dark, tinted) straight into the
# asset catalog, plus the alternate concepts in alt/ as PNG previews.
# Needs: node, python3 + Pillow, Playwright with a Chromium build.
#   PW_MODULES  node_modules dir that holds `playwright` (default: web-reference/node_modules)
#   PLAYWRIGHT_BROWSERS_PATH  default /mnt/storage/dev/tools/pw-browsers
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
export NODE_PATH="${PW_MODULES:-$ROOT/web-reference/node_modules}"
export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/mnt/storage/dev/tools/pw-browsers}"
OUT="$ROOT/DyslexiaRead/Resources/Assets.xcassets/AppIcon.appiconset"
TMP="$(mktemp -d "${TMPDIR:-/mnt/storage/dev/tools/shots}/iconrender.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT" "$HERE/preview"

render() {  # render <svg> <final.png> <variant> [size]
  node "$HERE/render.cjs" "$1" "$TMP/raw.png" "$3" "${4:-1024}"
  python3 "$HERE/finalize.py" "$TMP/raw.png" "$2" --size "${4:-1024}"
}

render "$HERE/icon.svg" "$OUT/AppIcon.png"        light
render "$HERE/icon.svg" "$OUT/AppIcon-Dark.png"   dark
render "$HERE/icon.svg" "$OUT/AppIcon-Tinted.png" tinted

# Preview-only downscales (not shipped): 60 px is the smallest home-screen size on iPhone.
for s in 60 120; do
  render "$HERE/icon.svg" "$HERE/preview/icon-${s}.png" light "$s"
done

# Alternate concepts (previews only, not wired into the catalog).
shopt -s nullglob
for svg in "$HERE"/alt/*.svg; do
  render "$svg" "${svg%.svg}.png" light
done
echo "done"
