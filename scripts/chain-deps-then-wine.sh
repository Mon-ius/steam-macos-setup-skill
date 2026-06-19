#!/bin/bash
# Wait for x86_64 deps to finish, then build Wine. Run in background.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DEPS="$ROOT/x86deps"
LOG="$ROOT/build/chain.log"
: > "$LOG"
echo "$(date +%H:%M:%S) waiting for x86_64 deps (gnutls+freetype)..." >>"$LOG"

# wait until both critical dep dylibs exist AND the deps builder has exited
for i in $(seq 1 240); do   # up to ~40 min
  if [ -f "$DEPS/lib/libgnutls.dylib" ] && [ -f "$DEPS/lib/libfreetype.dylib" ] \
     && ! pgrep -f build-x86deps.sh >/dev/null; then
    echo "$(date +%H:%M:%S) deps ready" >>"$LOG"
    break
  fi
  sleep 10
done

if [ ! -f "$DEPS/lib/libgnutls.dylib" ] || [ ! -f "$DEPS/lib/libfreetype.dylib" ]; then
  echo "$(date +%H:%M:%S) ERROR: deps did not complete; aborting wine build" >>"$LOG"
  echo "Missing:"; ls -la "$DEPS/lib/" >>"$LOG" 2>&1
  exit 1
fi

echo "$(date +%H:%M:%S) launching wine build" >>"$LOG"
bash "$ROOT/scripts/build-wine.sh" >>"$LOG" 2>&1
echo "$(date +%H:%M:%S) wine build script exited: $?" >>"$LOG"
