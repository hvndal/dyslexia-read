#!/bin/bash
# First look at the app on the iPhone Duo simulator: which screens it has, and a picture of each scene on each of them.
# Usage: duo-try.sh <DyslexiaRead.app> <out dir>
set -uo pipefail
APP="$1"; OUT="$2"; BUNDLE=com.lagomreader.app; mkdir -p "$OUT"
UDID=$(xcrun simctl list devices available | grep 'iPhone Duo' | head -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}')
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl io "$UDID" enumerate | tee "$OUT/displays.txt"
xcrun simctl io "$UDID" screenConfig 2>&1 | tee "$OUT/config.txt"
xcrun devicectl help device 2>&1 | tee "$OUT/devicectl.txt" >/dev/null; xcrun devicectl device --help >> "$OUT/devicectl.txt" 2>&1
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install "$UDID" "$APP"
shot() { for d in $(grep -oE 'Screen ID: *[0-9]+|screenID: *[0-9]+|Screen: *[0-9]+' "$OUT/displays.txt" | grep -oE '[0-9]+' | sort -u) 1 2 internal external; do
  xcrun simctl io "$UDID" screenshot --display="$d" --type=png "$OUT/$1-$d.png" 2>>"$OUT/errors.txt"; done; }
for scene in reading study library report; do
  xcrun simctl terminate "$UDID" $BUNDLE 2>/dev/null
  xcrun simctl launch "$UDID" $BUNDLE -AppleLanguages "(en)" -AppleLocale en_US -LagomShot $scene
  sleep 20; shot $scene
done
# Folded: try to switch the inner screen off.
for d in 1 2; do
  xcrun simctl io "$UDID" screenConfig --display=$d power off 2>&1 | tee -a "$OUT/power.txt"; sleep 8; shot "off$d"
  xcrun simctl io "$UDID" screenConfig --display=$d power on 2>&1 | tee -a "$OUT/power.txt"; sleep 5
done
for f in "$OUT"/*.png; do echo "$f $(sips -g pixelWidth -g pixelHeight "$f" | grep -oE '[0-9]+$' | tr '\n' ' ')"; done | tee "$OUT/sizes.txt"
exit 0
