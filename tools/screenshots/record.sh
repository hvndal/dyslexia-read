#!/bin/bash
# Record the real app in the simulator while UITests/PreviewTour drives it, then cut an App Store preview.
# Usage: record.sh <device name pattern> <width> <height> <out.mp4>   (needs xcodegen project from preview.yml, ffmpeg)
set -euo pipefail
PATTERN="$1"; W="$2"; H="$3"; OUT="$4"
UDID=$(xcrun simctl list devices available | grep -E "$PATTERN" | head -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$UDID" ] || { echo "no simulator matches $PATTERN"; exit 1; }
DEST="platform=iOS Simulator,id=$UDID"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcodebuild -project DyslexiaRead.xcodeproj -scheme Preview -destination "$DEST" -derivedDataPath build CODE_SIGNING_ALLOWED=NO build-for-testing | tail -n 5
rm -f /tmp/lagom_tour.txt raw.mp4
xcrun simctl io "$UDID" recordVideo --codec=h264 --force raw.mp4 & REC=$!
sleep 2; REC_START=$(date +%s)
xcodebuild -project DyslexiaRead.xcodeproj -scheme Preview -destination "$DEST" -derivedDataPath build CODE_SIGNING_ALLOWED=NO -only-testing:LagomUITests/PreviewTour test-without-building | grep -E "PreviewTour|error:|TEST" || true
sleep 1; kill -INT $REC; wait $REC || true
read -r START END < /tmp/lagom_tour.txt || [ -n "$START" ]   # the file has no final newline
OFFSET=$(python3 -c "print(max(0, $START - $REC_START))")
LEN=$(python3 -c "print(min(29, max(16, $END - $START)))")   # Apple: 15 to 30 seconds
mkdir -p "$(dirname "$OUT")"
# Apple wants 30 fps H.264 with a stereo audio track; the simulator records no sound, so the track is silent.
ffmpeg -y -loglevel error -ss "$OFFSET" -i raw.mp4 -f lavfi -i anullsrc=r=44100:cl=stereo \
  -vf "fps=30,scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,tpad=stop_mode=clone:stop_duration=15" \
  -t "$LEN" -c:v libx264 -profile:v high -level 4.0 -pix_fmt yuv420p -b:v 10M -c:a aac -b:a 256k "$OUT"
echo "wrote $OUT ($LEN s from offset $OFFSET s)"
