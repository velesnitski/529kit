#!/usr/bin/env bash
# Stop a local model server when swap grows too far. macOS only (reads vm.swapusage).
#
# A model that does not fit does not fail: it pushes everything else into swap and the whole
# machine turns sluggish. Run this next to any load you have not measured yet; if it trips, that
# placement does not fit your machine as you actually use it.
#
#   ./bench/swap-guard.sh                      # watch "llama-server", stop it at +1500 MB
#   ./bench/swap-guard.sh 800 'unsloth run'    # tighter limit, another process pattern
set -euo pipefail

LIMIT="${1:-1500}"
PATTERN="${2:-llama-server}"

used() { sysctl -n vm.swapusage | sed -E 's/.*used = ([0-9]+)\..*/\1/'; }

BASE="$(used)"
echo "swap-guard: baseline ${BASE} MB, limit +${LIMIT} MB, watching '${PATTERN}'"
while pgrep -f "$PATTERN" >/dev/null 2>&1; do
    NOW="$(used)"
    if (( NOW - BASE > LIMIT )); then
        pkill -f "$PATTERN" || true
        echo "swap-guard: STOPPED '${PATTERN}', swap ${BASE} -> ${NOW} MB"
        exit 1
    fi
    sleep 1
done
echo "swap-guard: process gone, swap ${BASE} -> $(used) MB"
