#!/bin/bash
# Fetches the official Microsoft ONNX Runtime (the natural voice needs it) into Packages/OnnxRuntimeLocal.
# Every build needs this once, before `xcodegen generate`. Runs on macOS and Linux; needs curl, unzip and tar.
set -euo pipefail
cd "$(dirname "$0")/.."
ORT_VER="1.24.2"
DEST="Packages/OnnxRuntimeLocal"
if [ -d "$DEST/onnxruntime.xcframework" ] && [ -f "$DEST/objectivec/cxx_api.h" ]; then
  echo "== ONNX Runtime is already there"
  exit 0
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== Downloading official Microsoft.ML.OnnxRuntime ${ORT_VER} from NuGet"
curl -fsSL --retry 4 --retry-delay 3 \
  -o "$TMP/ort.nupkg" \
  "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/${ORT_VER}/microsoft.ml.onnxruntime.${ORT_VER}.nupkg"
unzip -q -o "$TMP/ort.nupkg" "runtimes/ios/native/onnxruntime.xcframework.zip" -d "$TMP/nupkg"
rm -rf "$DEST/onnxruntime.xcframework"
unzip -q -o "$TMP/nupkg/runtimes/ios/native/onnxruntime.xcframework.zip" -d "$TMP/xcf"
XCF_FOUND="$(find "$TMP/xcf" -maxdepth 3 -type d -name "onnxruntime.xcframework" | head -n 1)"
test -n "$XCF_FOUND"
mv "$XCF_FOUND" "$DEST/onnxruntime.xcframework"
test -d "$DEST/onnxruntime.xcframework"

echo "== Downloading official microsoft/onnxruntime v${ORT_VER} objectivec wrapper"
curl -fsSL --retry 4 --retry-delay 3 \
  -o "$TMP/ort-src.tar.gz" \
  "https://codeload.github.com/microsoft/onnxruntime/tar.gz/refs/tags/v${ORT_VER}"
rm -rf "$DEST/objectivec"
mkdir -p "$DEST/objectivec"
tar -xzf "$TMP/ort-src.tar.gz" -C "$DEST/objectivec" --strip-components=2 "onnxruntime-${ORT_VER}/objectivec"
test -f "$DEST/objectivec/cxx_api.h"
ls -la "$DEST/onnxruntime.xcframework"
