#!/bin/bash
# Takes real screenshots of the Debug build in the simulator, every language and scene, for carousel.js.
# Usage: shoot.sh <path/to/DyslexiaRead.app> <out dir> <iphone|ipad> ["en de fr"]     (no languages: all of them)
# Needs a Mac (xcrun simctl, sips). Output: <out>/<language>/<iphone|ipad>/NN-scene.png
# The scenes are opened by DyslexiaRead/App/ShotMode.swift, which is only in Debug builds.
set -euo pipefail
APP="$1"; OUT="$2"; DEVICE="$3"; ONLY="${4:-}"
BUNDLE=com.lagomreader.app
SCENES="reading listening report scroll gallery study compare dark library"
# our language -> "AppleLanguages code|AppleLocale"
LANGUAGES="en|en|en_US es|es|es_ES fr|fr|fr_FR fr-CA|fr-CA|fr_CA de|de|de_DE it|it|it_IT pt-BR|pt-BR|pt_BR pt-PT|pt-PT|pt_PT nl|nl|nl_NL sv|sv|sv_SE da|da|da_DK nb|nb|nb_NO fi|fi|fi_FI pl|pl|pl_PL cs|cs|cs_CZ sk|sk|sk_SK hu|hu|hu_HU ro|ro|ro_RO hr|hr|hr_HR ca|ca|ca_ES tr|tr|tr_TR id|id|id_ID ms|ms|ms_MY vi|vi|vi_VN"
case "$DEVICE" in
  iphone) PATTERN='iPhone [0-9]+ Pro Max'; SIZE="1320 2868"; EMPTY=125000;;
  ipad)   PATTERN='iPad Pro 13';           SIZE="2064 2752"; EMPTY=160000;;
  *) echo "The third word must be iphone or ipad"; exit 1;;
esac

UDID=$(xcrun simctl list devices available | grep -E "$PATTERN" | tail -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' || true)
if [ -z "$UDID" ]; then
  TYPE=$(xcrun simctl list devicetypes | grep -E "$PATTERN" | tail -1 | grep -oE 'com\.apple[^)]*')
  RUNTIME=$(xcrun simctl list runtimes available | grep -E '^iOS' | tail -1 | grep -oE 'com\.apple[^ ]*$')
  UDID=$(xcrun simctl create "Lagom $DEVICE" "$TYPE" "$RUNTIME")
fi
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true

for entry in $LANGUAGES; do
  IFS='|' read -r code lang loc <<<"$entry"
  if [ -n "$ONLY" ]; then case " $ONLY " in *" $code "*) ;; *) continue;; esac; fi
  DIR="$OUT/$code/$DEVICE"; mkdir -p "$DIR"
  # A fresh install for each language, so nothing of the last one is left over.
  xcrun simctl uninstall "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl install "$UDID" "$APP"
  n=0
  for scene in $SCENES; do
    n=$((n+1)); FILE="$DIR/$(printf '%02d' $n)-$scene.png"
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE" -AppleLanguages "($lang)" -AppleLocale "$loc" -LagomShot "$scene" >/dev/null
    # The first start of a new install is slower, and the voice needs a moment before it marks a word.
    case "$n$scene" in 1*|*listening) sleep 9;; *) sleep 4;; esac
    xcrun simctl io "$UDID" screenshot --type=png "$FILE" 2>/dev/null
    # A screen that is still empty makes a very small file. A slow Mac may need a minute to open a book.
    waited=0
    while [ "$(stat -f%z "$FILE")" -lt "$EMPTY" ]; do
      if [ $waited -ge 120 ]; then echo "$FILE stayed empty for 2 minutes"; exit 1; fi
      sleep 4; waited=$((waited+4)); xcrun simctl io "$UDID" screenshot --type=png "$FILE" 2>/dev/null
    done
    if [ $waited -gt 0 ]; then
      echo "$code $scene: $waited s until it was on the screen"
      if [ "$scene" = listening ]; then sleep 6; xcrun simctl io "$UDID" screenshot --type=png "$FILE" 2>/dev/null; fi
    fi
    # Nothing in the app moves by itself, so a finished screen looks the same twice. A slow machine gets more time.
    if [ "$scene" != listening ]; then
      for _ in $(seq 40); do
        sleep 2; xcrun simctl io "$UDID" screenshot --type=png "$FILE.next" 2>/dev/null
        # Twice the same, and not twice empty.
        if cmp -s "$FILE" "$FILE.next" && [ "$(stat -f%z "$FILE")" -ge "$EMPTY" ]; then break; fi
        mv "$FILE.next" "$FILE"
      done
      rm -f "$FILE.next"
      if [ "$(stat -f%z "$FILE")" -lt "$EMPTY" ]; then echo "$FILE is empty"; exit 1; fi
    fi
    GOT=$(sips -g pixelWidth -g pixelHeight "$FILE" | awk '/pixel/{printf "%s ", $2}')
    [ "$GOT" = "$SIZE " ] || { echo "$FILE is $GOT, the App Store wants $SIZE: wrong simulator"; exit 1; }
  done
  echo "done $code $DEVICE"
done
