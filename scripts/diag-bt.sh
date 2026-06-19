#!/bin/bash
# Capture a real backtrace of the pthread_setname_np crash using winedbg in batch.
# We launch the game under winedbg and feed it commands over stdin: continue until
# the unhandled access violation, then dump the faulting thread's stack and all
# threads, so we can see WHO calls pthread_setname_np (Wine ntdll? D3DMetal? Metal?
# libdispatch?) and via what path it bypasses the dyld interpose.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
DEPS="$ROOT/x86deps"
export WINEPREFIX="$ROOT/prefix"
export PATH="$DIST/bin:$PATH"
export DYLD_FALLBACK_LIBRARY_PATH="$DIST/lib:$DEPS/lib:/usr/lib"
export D3DMETAL_FRAMEWORK_PATH="$DIST/lib/external/D3DMetal.framework/D3DMetal"
export D3DM_SUPPORT_DXR=1 ROSETTA_ADVERTISE_AVX=1 D3DM_ENABLE_METALFX=1 WINEMSYNC=1
export WINEDLLOVERRIDES='d3d10,d3d11,d3d12,dxgi,nvapi64,nvngx=b;mscoree=;mshtml='
export WINEDEBUG=-all
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
BT="$ROOT/build/bt.log"
: > "$BT"

echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'winedbg' 2>/dev/null
read -t 1 _ </dev/null 2>/dev/null || true

# Feed winedbg: continue (run to the unhandled exception), then backtrace the
# crashing thread + all threads, list loaded modules, quit. Multiple 'cont' lines
# absorb any earlier first-chance stops; once stopped on the AV, 'bt' is meaningful.
{
  printf 'cont\n'
  printf 'bt\n'
  printf 'info thread\n'
  printf 'bt all\n'
  printf 'info share\n'
  printf 'quit\n'
} | "$DIST/bin/wine" winedbg "$GEXE" -force-d3d12 -logFile "$ROOT/build/bt.player.log" >>"$BT" 2>&1 &
echo "winedbg pid $!"
