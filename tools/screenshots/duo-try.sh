#!/bin/bash
# Pictures of the app on an open iPhone Duo simulator (UITests/DuoShots.swift). Needs Xcode 27.3 and `xcodegen generate --spec preview.yml`.
# Usage: duo-try.sh <out dir>
set -uo pipefail
OUT="$1"; mkdir -p "$OUT"; rm -rf /tmp/lagom-duo
UDID=$(xcrun simctl list devices available | grep 'iPhone Duo' | tail -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}')
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
( while sleep 20; do xcrun simctl io "$UDID" screenshot --display=3 "$OUT/seen-$(date +%H%M%S).png" >/dev/null 2>&1; done ) & WATCH=$!
xcodebuild -project DyslexiaRead.xcodeproj -scheme Preview -destination "id=$UDID" -derivedDataPath build/app CODE_SIGNING_ALLOWED=NO \
  ONLY_ACTIVE_ARCH=YES 'OTHER_SWIFT_FLAGS=$(inherited) -D DUO' -only-testing:LagomUITests/DuoShots test > "$OUT/log.txt" 2>&1
kill $WATCH
grep -E "error:|DUO |TEST |Failed|unavailable" "$OUT/log.txt" | sort -u | head -60
cp /tmp/lagom-duo/*.png "$OUT"/
for f in "$OUT"/*.png; do echo "$(basename "$f") $(sips -g pixelWidth -g pixelHeight "$f" | grep -oE '[0-9]+$' | tr '\n' ' ')"; done
exit 0
