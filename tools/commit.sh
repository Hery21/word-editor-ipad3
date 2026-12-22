#!/usr/bin/env bash
# [RED=1] tools/commit.sh "message" files...
# Commits only if formatting and the Core tests pass. RED=1 allows failing tests, for the "write a
# failing test" step.
set -euo pipefail
cd "$(dirname "$0")/.."
export THEOS="${THEOS:-$HOME/theos}"
message="$1"
shift
make --no-print-directory format-check
if ! out=$(make --no-print-directory test-core 2>&1); then
    [ "${RED:-}" = 1 ] || { echo "$out" | tail -15; echo "NOT COMMITTED: tests fail" >&2; exit 1; }
fi
git add -- "$@"
git -c user.name=Hery21 -c user.email=Hery21@users.noreply.github.com commit -q -m "$message" \
    -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
echo "$out" | grep 'tests,' || true
git log --oneline -1
