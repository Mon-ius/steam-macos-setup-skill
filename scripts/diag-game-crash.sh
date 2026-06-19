#!/bin/bash
# Capture the exact crash backtrace when "Everything is Crab" (Unity/D3D12) creates
# its graphics device under D3DMetal. The game's Player.log cuts off right after
# Physics init with NO graphics-device line, and Wine spawns winedbg --auto at that
# instant -> the GfxDevice creation access-violates. We run the game directly (d3d=b,
# D3DMetal enabled) with +seh so the unhandled exception prints a module+offset
# backtrace, AND let winedbg --auto dump its stack, capturing BOTH to one log.
#
#   scripts/diag-game-crash.sh [backend]    # backend = d3d12(default)|d3d11|glcore|vulkan
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
BACKEND="${1:-d3d12}"
LOG="$ROOT/build/game-crash-$BACKEND.log"
: > "$LOG"

# Make direct launch reach graphics init without the Steam relaunch dance.
echo 3526710 > "$GD/steam_appid.txt"

# clean any prior game/crash remnants (NOT the Steam client)
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'winedbg --auto' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null

FORCE=()
case "$BACKEND" in
  d3d12) FORCE=( -force-d3d12 ) ;;
  d3d11) FORCE=( -force-d3d11 ) ;;
  glcore) FORCE=( -force-glcore ) ;;
  vulkan) FORCE=( -force-vulkan ) ;;
esac

echo "== launch $BACKEND $(date +%H:%M:%S) ==" | tee -a "$LOG"
# +seh: print exception + backtrace at the raise point. +tid: thread ids.
# Keep d3d=b (gptk-run default). winedbg --auto output also lands in this log.
WINEDEBUG='+seh' bash "$RUN" "$GEXE" "${FORCE[@]}" -logFile "$ROOT/build/player-$BACKEND.log" >>"$LOG" 2>&1 &
echo "wine pid $!" | tee -a "$LOG"
