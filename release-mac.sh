#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Local-safe dry run by default. Never submits to Apple notarization unless
# --notarize is explicitly passed with NOTARY_PROFILE configured.
out="${OUT_DIR:-Build/ReleaseMac}"
identity="${R53_SIGN_IDENTITY:-}"
notarize=0
profile="${NOTARY_PROFILE:-}"

for arg in "$@"; do
  case "$arg" in
    --notarize) notarize=1 ;;
    *) echo "Unknown flag: $arg" >&2; exit 2 ;;
  esac
done

app="$out/R53 Doti.app"
zip="$out/R53-Doti-macOS.zip"
rm -rf "$app" "$zip"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

cp Mac/Info.plist "$app/Contents/Info.plist"
if [ -f Mac/AppIcon.icns ]; then
  cp Mac/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
fi

swiftc -O -swift-version 5 \
  -D DOTI_LIVE_REVIEWED -D DOTI_LIVE_WATCH_REVIEWED \
  -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Mac/*.swift Projects/Projects.swift iOS/Sources/{LocalLink,Protocol}.swift \
  -o "$app/Contents/MacOS/R53Doti"

if [ -n "$identity" ]; then
  codesign --force --options runtime --timestamp \
    --entitlements Mac/Mac.entitlements \
    --sign "$identity" "$app"
else
  echo "INFO: R53_SIGN_IDENTITY not set; signing ad-hoc with hardened runtime for local verification."
  codesign --force --options runtime \
    --entitlements Mac/Mac.entitlements \
    --sign - "$app"
fi

codesign --verify --deep --strict --verbose=2 "$app"

# Rebuild companion hook binaries pinned to the signed Mac executable digest.
dst="$out/Catalog/plugins/r53-esle"
mkdir -p "$dst/hooks" "$dst/.codex-plugin" "$out/Catalog/.agents/plugins" "$out/Antigravity"
shasum -a 256 "$app/Contents/MacOS/R53Doti" | awk '{print "let macDigest = \"" $1 "\""}' > "$out/Pin.swift"
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Projects/Projects.swift Projects/Plugin/main.swift iOS/Sources/Protocol.swift "$out/Pin.swift" \
  -o "$dst/hooks/r53-notice"
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Projects/Projects.swift Projects/Antigravity/main.swift iOS/Sources/Protocol.swift "$out/Pin.swift" \
  -o "$out/Antigravity/r53-doti-agy-hook"
cp Projects/Plugin/hooks/hooks.json "$dst/hooks/"
cp Projects/Plugin/.codex-plugin/plugin.json "$dst/.codex-plugin/"
cp Projects/marketplace.json "$out/Catalog/.agents/plugins/"

if [ -n "$identity" ]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$dst/hooks/r53-notice"
  codesign --force --options runtime --timestamp --sign "$identity" "$out/Antigravity/r53-doti-agy-hook"
fi

# Package with --keepParent and without AppleDouble/resource forks so Safari
# auto-extract keeps Catalog/.agents/plugins/marketplace.json intact.
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$out/Catalog" "$out/R53-Doti-Hooks-codex.zip"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$out/Antigravity" "$out/R53-Doti-Hooks-antigravity.zip"
echo "RELEASE_MAC_STAGED: $zip"
cat "$out/Pin.swift"

if [ "$notarize" -eq 1 ]; then
  if [ -z "$identity" ] || [ -z "$profile" ]; then
    echo "ERROR: --notarize requires R53_SIGN_IDENTITY and NOTARY_PROFILE." >&2
    exit 1
  fi
  xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  spctl --assess --type execute --verbose=2 "$app"
  after_digest="$(shasum -a 256 "$app/Contents/MacOS/R53Doti" | awk '{print $1}')"
  expected_digest="$(sed -n 's/.*"\([^"]*\)".*/\1/p' "$out/Pin.swift")"
  test "$after_digest" = "$expected_digest"
  echo "NOTARIZE_OK: $after_digest"
fi
