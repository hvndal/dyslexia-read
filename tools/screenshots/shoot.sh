#!/bin/bash
# Take native simulator screenshots of the Debug build, every language and scene.
# Usage: shoot.sh <path/to/DyslexiaRead.app> <out dir> <device name pattern> <size label>
# Runs on the macOS CI runner (needs xcrun simctl). Output: <out>/<locale>/<size>/NN-scene.png
set -euo pipefail
APP="$1"; OUT="$2"; PATTERN="$3"; SIZE="$4"
BUNDLE=com.lagomreader.app
# our locale -> "AppleLanguages code|AppleLocale"
LOCALES="en|en|en_US es|es|es_ES fr|fr|fr_FR fr-CA|fr-CA|fr_CA de|de|de_DE it|it|it_IT pt-BR|pt-BR|pt_BR pt-PT|pt-PT|pt_PT nl|nl|nl_NL sv|sv|sv_SE da|da|da_DK nb|nb|nb_NO fi|fi|fi_FI pl|pl|pl_PL cs|cs|cs_CZ sk|sk|sk_SK hu|hu|hu_HU ro|ro|ro_RO hr|hr|hr_HR ca|ca|ca_ES tr|tr|tr_TR id|id|id_ID ms|ms|ms_MY vi|vi|vi_VN et|et|et_EE lv|lv|lv_LV lt|lt|lt_LT"
SCENES="reading comfort listening word dark library settings plus"
UDID=$(xcrun simctl list devices available | grep -E "$PATTERN" | head -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$UDID" ] || { echo "no simulator matches $PATTERN"; xcrun simctl list devices available; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
for entry in $LOCALES; do
  IFS='|' read -r code lang loc <<<"$entry"
  mkdir -p "$OUT/$code/$SIZE"
  xcrun simctl uninstall "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl install "$UDID" "$APP"
  n=0
  for scene in $SCENES; do
    n=$((n+1))
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE" -AppleLanguages "($lang)" -AppleLocale "$loc" -LagomShot "$scene" >/dev/null
    sleep 3
    xcrun simctl io "$UDID" screenshot --type=png "$OUT/$code/$SIZE/0$n-$scene.png"
  done
  echo "done $code"
done
