#!/usr/bin/env bash
# Fetch what "Send to PC" left on the USB-connected iPad: ./pull-docs.sh [folder]   (default: samples/from-ipad)
set -euo pipefail
cd "$(dirname "$0")"
to="${1:-samples/from-ipad}"
ipad=
for udid in $(idevice_id -l); do
    case "$(ideviceinfo -u "$udid" -k ProductType 2>/dev/null)" in iPad3,*) ipad=$udid ;; esac
done
[ -n "$ipad" ] || { echo "No iPad 3 found over USB. Plug it in and unlock it." >&2; exit 1; }
mkdir -p "$to"
afcclient -u "$ipad" ls /WordEditor/Outbox 2>/dev/null | while IFS= read -r name; do
    case "$name" in *.docx) afcclient -u "$ipad" get -f "/WordEditor/Outbox/$name" "$to/$name" && echo "$to/$name" ;; esac
done
