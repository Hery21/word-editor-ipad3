#!/usr/bin/env bash
# Build WordEditor and install it on the USB-connected iPad. Needs the jailbreak (Carbon) active.
set -euo pipefail
cd "$(dirname "$0")"
./build-ipa.sh
ideviceinstaller install WordEditor.ipa
