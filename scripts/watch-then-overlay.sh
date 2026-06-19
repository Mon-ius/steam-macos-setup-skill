#!/bin/bash
# Wait until the Wine build has installed `wine`, then apply the D3DMetal overlay.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
LOG="$ROOT/build/overlay.log"
: > "$LOG"
echo "$(date +%H:%M:%S) waiting for wine binary + build completion..." >>"$LOG"
for i in $(seq 1 360); do   # up to ~60 min
  if [ -x "$DIST/bin/wine" ] && /usr/bin/grep -qi "wine build script done" "$ROOT/build/chain.log" 2>/dev/null; then
    echo "$(date +%H:%M:%S) wine build complete" >>"$LOG"
    break
  fi
  sleep 10
done
if [ ! -x "$DIST/bin/wine" ]; then
  echo "$(date +%H:%M:%S) ERROR: wine never built" >>"$LOG"; exit 1
fi
echo "$(date +%H:%M:%S) running overlay" >>"$LOG"
bash "$ROOT/scripts/overlay-d3dmetal.sh" >>"$LOG" 2>&1
echo "$(date +%H:%M:%S) overlay exit: $?" >>"$LOG"
