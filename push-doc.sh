#!/usr/bin/env bash
# Put .docx files in the app's Inbox on the USB-connected iPad: ./push-doc.sh file.docx...
# The app takes them in the next time it comes to the front.
set -euo pipefail
[ $# -gt 0 ] || { echo "usage: $0 file.docx..." >&2; exit 2; }
ipad=
for udid in $(idevice_id -l); do
    case "$(ideviceinfo -u "$udid" -k ProductType 2>/dev/null)" in iPad3,*) ipad=$udid ;; esac
done
[ -n "$ipad" ] || { echo "No iPad 3 found over USB. Plug it in and unlock it." >&2; exit 1; }
afcclient -u "$ipad" mkdir /WordEditor >/dev/null 2>&1 || true
afcclient -u "$ipad" mkdir /WordEditor/Inbox >/dev/null 2>&1 || true
for file; do
    afcclient -u "$ipad" put "$file" "/WordEditor/Inbox/$(basename "$file")"
done
