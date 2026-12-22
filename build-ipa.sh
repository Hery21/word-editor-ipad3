#!/usr/bin/env bash
# Build WordEditor with Theos, check it is 32-bit ARM, and zip it into WordEditor.ipa.
set -euo pipefail
cd "$(dirname "$0")"
export THEOS="${THEOS:-$HOME/theos}"
[ -d "$THEOS" ] || { echo "THEOS ($THEOS) not found - install Theos first" >&2; exit 1; }

make clean
make FINALPACKAGE=1

# The finished bundle. (.theos/obj/armv7/ holds only an intermediate with no Info.plist.)
app=.theos/obj/WordEditor.app
[ -f "$app/Info.plist" ] || { echo "$app/Info.plist not found" >&2; exit 1; }
file "$app/WordEditor" | grep -q 'armv7' || { echo "FAIL: binary is not armv7" >&2; exit 1; }

rm -rf Payload WordEditor.ipa
mkdir Payload
cp -R "$app" Payload/
zip -qr WordEditor.ipa Payload
rm -rf Payload
echo "OK: $(pwd)/WordEditor.ipa"
