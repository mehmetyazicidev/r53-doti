#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Builds Garmin Connect IQ release package (.iq) and unit test binary without
# uploading to the Garmin Connect IQ Store.
sdk_bin="${CIQ_SDK_BIN:-}"
dev_key="${CIQ_DEV_KEY:-}"
device="${CIQ_DEVICE:-fenix847mm}"
out="${OUT_DIR:-Build/ReleaseWatch}"

if [ -z "$sdk_bin" ]; then
  if command -v monkeyc >/dev/null 2>&1; then
    sdk_bin="$(dirname "$(command -v monkeyc)")"
  else
    echo "ERROR: Set CIQ_SDK_BIN to your Garmin Connect IQ SDK bin directory." >&2
    exit 1
  fi
fi

if [ -z "$dev_key" ] || [ ! -f "$dev_key" ]; then
  echo "ERROR: Set CIQ_DEV_KEY to your private Garmin developer key (.der) stored outside the repo." >&2
  exit 1
fi

mkdir -p "$out"

"$sdk_bin/monkeyc" -e -f Watch/monkey.jungle -o "$out/R53Doti.iq" -y "$dev_key" -w
"$sdk_bin/monkeyc" -f Watch/monkey.jungle -d "$device" -o "$out/R53DOTI.PRG" -y "$dev_key" -w
"$sdk_bin/monkeyc" -t -f Watch/monkey.jungle -d "$device" -o "$out/UNIT.PRG" -y "$dev_key" -w

shasum -a 256 "$out/R53Doti.iq" "$out/R53DOTI.PRG" "$out/UNIT.PRG"
echo "RELEASE_WATCH_STAGED: $out"
