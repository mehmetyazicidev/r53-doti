#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
out="${OUT_DIR:-Build/Once39}"
OUT_DIR="$out" bash build-mac.sh
dst="$out/Catalog/plugins/r53-esle"
mkdir -p "$dst/hooks" "$dst/.codex-plugin" "$out/Catalog/.agents/plugins"
shasum -a 256 "$out/R53 Doti.app/Contents/MacOS/R53Doti" | awk '{print "let macDigest = \"" $1 "\""}' > "$out/Pin.swift"
swiftc -module-cache-path "$TMPDIR/r53-live32-cache" Projects/Projects.swift Projects/Plugin/main.swift iOS/Sources/Protocol.swift "$out/Pin.swift" -o "$dst/hooks/r53-notice"
cp Projects/Plugin/hooks/hooks.json "$dst/hooks/"
cp Projects/Plugin/.codex-plugin/plugin.json "$dst/.codex-plugin/"
cp Projects/marketplace.json "$out/Catalog/.agents/plugins/"
