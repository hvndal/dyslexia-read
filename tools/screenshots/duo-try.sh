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
for scene in reading; do
  xcrun simctl terminate "$UDID" $BUNDLE 2>/dev/null
  xcrun simctl launch "$UDID" $BUNDLE -AppleLanguages "(en)" -AppleLocale en_US -LagomShot $scene
  sleep 20; shot $scene
done
# Every command that could open the phone, with its help, and then a try with each likely word.
H="$OUT/help.txt"; D="xcrun devicectl"
subs() { "$@" --help 2>/dev/null | sed -n '/SUBCOMMANDS/,$p' | grep -oE '^  [a-zA-Z-]+' | tr -d ' ' | grep -v '^help$'; }
for one in simulate orientation settings appResize capture info; do
  echo "##### $one" >> "$H"; $D device $one --help >> "$H" 2>&1
  for two in $(subs $D device $one); do
    echo "##### $one $two" >> "$H"; $D device $one $two --help >> "$H" 2>&1
    for three in $(subs $D device $one $two); do echo "##### $one $two $three" >> "$H"; $D device $one $two $three --help >> "$H" 2>&1; done
  done
done
grep -iE '#####|fold|hinge|pose|posture|angle|open' "$H" | head -80
xcrun simctl launch "$UDID" $BUNDLE -AppleLanguages "(en)" -AppleLocale en_US -LagomShot reading; sleep 15
for command in $(grep -oE '^##### .*' "$H" | sed 's/##### //' | grep -iE 'fold|hinge|pose|posture' | tr ' ' '/'); do
  for word in open opened unfolded flat fullyOpen 180; do
    for form in "$word" "--pose $word" "--posture $word" "--angle $word" "--state $word"; do
      if $D device ${command//\// } --device "$UDID" $form >> "$OUT/tries.txt" 2>&1; then echo "WORKED: $command $form" | tee -a "$OUT/worked.txt"; sleep 10; shot "open-$word"; break 2; fi
    done
  done
done
for f in "$OUT"/*.png; do echo "$f $(sips -g pixelWidth -g pixelHeight "$f" | grep -oE '[0-9]+$' | tr '\n' ' ')"; done | tee "$OUT/sizes.txt"
exit 0
