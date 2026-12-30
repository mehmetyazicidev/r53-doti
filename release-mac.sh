#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Local-safe dry run by default. Never submits to Apple notarization unless
# --notarize is explicitly passed with NOTARY_PROFILE configured.
out="${OUT_DIR:-Build/ReleaseMac}"
identity="${R53_SIGN_IDENTITY:-}"
team_id="${R53_TEAM_ID:-}"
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
rm -rf "$app" "$zip" "$out/Catalog" "$out/Antigravity" "$out/Pin.swift"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Hooks"

cp Mac/Info.plist "$app/Contents/Info.plist"
if [ -f Mac/AppIcon.icns ]; then
  cp Mac/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
fi

short_ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Mac/Info.plist)"
build_num="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Mac/Info.plist)"
plugin_ver="${short_ver}-build.${build_num}"

swiftc -O -swift-version 5 \
  -D DOTI_LIVE_REVIEWED -D DOTI_LIVE_WATCH_REVIEWED \
  -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Mac/*.swift Projects/Projects.swift iOS/Sources/{LocalLink,Protocol,BLEWire}.swift \
  -o "$app/Contents/MacOS/R53Doti"

# Determine Team ID when Developer ID signing is enabled so bundled hooks can
# verify the running R53Doti peer via SecCodeCheckValidity without a hash cycle.
if [ -n "$identity" ] && [ -z "$team_id" ]; then
  team_id="$(printf '%s\n' "$identity" | sed -n 's/.*(\([A-Z0-9]\{10\}\)).*/\1/p')"
fi

dst="$out/Catalog/plugins/r53-esle"
mkdir -p "$dst/hooks" "$dst/.codex-plugin" "$out/Catalog/.agents/plugins" "$out/Antigravity"

if [ -n "$team_id" ]; then
  {
    echo 'let macDigest = ""'
    echo "let macTeamID = \"$team_id\""
  } > "$out/Pin.swift"
else
  pre_digest="$(shasum -a 256 "$app/Contents/MacOS/R53Doti" | awk '{print $1}')"
  {
    echo "let macDigest = \"$pre_digest\""
    echo 'let macTeamID = ""'
  } > "$out/Pin.swift"
fi

# Build companion hook binaries and stamp plugin version to avoid stale Codex cache.
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Projects/Projects.swift Projects/Plugin/main.swift iOS/Sources/Protocol.swift "$out/Pin.swift" \
  -o "$dst/hooks/r53-notice"
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/r53-release-cache" \
  Projects/Projects.swift Projects/Antigravity/main.swift iOS/Sources/Protocol.swift "$out/Pin.swift" \
  -o "$out/Antigravity/r53-doti-agy-hook"
cp Projects/Plugin/hooks/hooks.json "$dst/hooks/"
sed "s/\"version\": \"[^\"]*\"/\"version\": \"${plugin_ver}\"/" Projects/Plugin/.codex-plugin/plugin.json > "$dst/.codex-plugin/plugin.json"
cp Projects/marketplace.json "$out/Catalog/.agents/plugins/"

# Embed companion hooks inside the app bundle for one-click in-app setup.
COPYFILE_DISABLE=1 cp -R "$out/Catalog" "$app/Contents/Resources/Hooks/Catalog"
COPYFILE_DISABLE=1 cp "$out/Antigravity/r53-doti-agy-hook" "$app/Contents/Resources/Hooks/r53-doti-agy-hook"
chmod +x "$app/Contents/Resources/Hooks/r53-doti-agy-hook" \
         "$app/Contents/Resources/Hooks/Catalog/plugins/r53-esle/hooks/r53-notice"

# Sign embedded hook binaries before signing the enclosing app bundle.
if [ -n "$identity" ]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$app/Contents/Resources/Hooks/r53-doti-agy-hook"
  codesign --force --options runtime --timestamp --sign "$identity" "$app/Contents/Resources/Hooks/Catalog/plugins/r53-esle/hooks/r53-notice"
  codesign --force --options runtime --timestamp --sign "$identity" "$dst/hooks/r53-notice"
  codesign --force --options runtime --timestamp --sign "$identity" "$out/Antigravity/r53-doti-agy-hook"
  codesign --force --options runtime --timestamp \
    --entitlements Mac/Mac.entitlements \
    --sign "$identity" "$app"
else
  echo "INFO: R53_SIGN_IDENTITY not set; signing ad-hoc with hardened runtime for local verification."
  codesign --force --options runtime --sign - "$app/Contents/Resources/Hooks/r53-doti-agy-hook"
  codesign --force --options runtime --sign - "$app/Contents/Resources/Hooks/Catalog/plugins/r53-esle/hooks/r53-notice"
  codesign --force --options runtime \
    --entitlements Mac/Mac.entitlements \
    --sign - "$app"
fi

codesign --verify --deep --strict --verbose=2 "$app"

# Package with --keepParent and without AppleDouble/resource forks so Safari
# auto-extract keeps Catalog/.agents/plugins/marketplace.json intact.
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$out/Catalog" "$out/R53-Doti-Hooks-codex.zip"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "$out/Antigravity" "$out/R53-Doti-Hooks-antigravity.zip"
echo "RELEASE_MAC_STAGED: $zip (plugin ${plugin_ver})"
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
  echo "NOTARIZE_OK: $plugin_ver (team=${team_id})"
fi
