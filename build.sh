#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo "Apple Silicon macOS required"; exit 1; }
SWIFTC="$(xcrun --find swiftc)"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
TMP="$(mktemp -d /tmp/rgl-camera-build.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/RGL Camera Enhancer.app"
mkdir -p "$APP/Contents/MacOS"
cp -X Resources/Info.plist "$APP/Contents/Info.plist"
"$SWIFTC" -O -sdk "$SDKROOT" -target arm64-apple-macos14.0 Sources/Camera.swift -o "$APP/Contents/MacOS/RGLCameraEnhancer"
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --strict "$APP"
mkdir -p downloads
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" downloads/RGL-Camera-Enhancer-0.1.0-arm64.zip
"$APP/Contents/MacOS/RGLCameraEnhancer" --self-test
(cd downloads; shasum -a 256 RGL-Camera-Enhancer-0.1.0-arm64.zip > SHA256SUMS.txt; shasum -a 256 -c SHA256SUMS.txt)
