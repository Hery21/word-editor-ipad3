#!/usr/bin/env bash
# Build WordEditor and install it on the USB-connected iPad. Needs the jailbreak (Carbon) active.
set -euo pipefail
cd "$(dirname "$0")"
# Other devices may be plugged in too: always pick the iPad 3.
ipad=
for udid in $(idevice_id -l); do
    case "$(ideviceinfo -u "$udid" -k ProductType 2>/dev/null)" in iPad3,*) ipad=$udid ;; esac
done
[ -n "$ipad" ] || { echo "No iPad 3 found over USB. Plug it in and unlock it." >&2; exit 1; }
./build-ipa.sh
ideviceinstaller -u "$ipad" install WordEditor.ipa
