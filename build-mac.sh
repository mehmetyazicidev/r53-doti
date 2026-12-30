#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${OUT_DIR:-Build/Once39}/R53 Doti.app"
mkdir -p "$app/Contents/MacOS"
cp Mac/Info.plist "$app/Contents/"
swiftc -swift-version 5 -D DOTI_LIVE_REVIEWED -D DOTI_LIVE_WATCH_REVIEWED -module-cache-path "$TMPDIR/r53-live32-cache" Mac/*.swift Projects/Projects.swift iOS/Sources/{LocalLink,Protocol,BLEWire}.swift -o "$app/Contents/MacOS/R53Doti"
codesign --force --sign "${R53_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
