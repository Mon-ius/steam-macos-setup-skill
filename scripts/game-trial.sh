#!/bin/bash
# Run "Everything is Crab" under one graphics config, watch ~30s, print a VERDICT.
# Decisive success signal (better than the earlier coarse alive/fault counters):
#   * process survives the watch window without a c0000005 access violation, AND
#   * the main thread never enters Unity's "Shutdown handler: initialize" (which
#     only fires when init aborts), AND
#   * Player.log advances PAST the 3-line Input/Physics plateau where it currently dies.
#
#   scripts/game-trial.sh <tag> [extra unity/wine args...]
#     tag = short label for the log files (e.g. d3d11, gfxdirect, d3d11-direct)
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
TAG="${1:?need a tag}"; shift
EXTRA=( "$@" )
SLOG="$ROOT/build/trial-$TAG.stderr.log"
PLOG="$ROOT/build/trial-$TAG.player.log"
: > "$SLOG"; : > "$PLOG"

echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'winedbg --auto' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null
# brief settle without foreground sleep
read -t 1 _ </dev/null 2>/dev/null || true

echo "== trial '$TAG' args:[${EXTRA[*]:-}] $(date +%H:%M:%S) =="
WINEDEBUG='+seh' bash "$RUN" "$GEXE" ${EXTRA[@]+"${EXTRA[@]}"} -logFile "$PLOG" >>"$SLOG" 2>&1 &
WPID=$!

# poll up to 30s
alive_max=0
for i in $(seq 1 60); do
  read -t 0.5 _ </dev/null 2>/dev/null || true
  if pgrep -f 'Everything is Crab.exe' >/dev/null 2>&1; then
    alive_max=$((i/2))
  fi
done

CRASH=$(grep -c 'c0000005' "$SLOG" 2>/dev/null | tr -d ' ')
SHUT=$(grep -c 'Shutdown handler: initialize' "$SLOG" 2>/dev/null | tr -d ' ')
UPD=$(grep -c 'UPDLAYER' "$SLOG" 2>/dev/null | tr -d ' ')
PLINES=$(wc -l < "$PLOG" 2>/dev/null | tr -d ' ')
ALIVE_NOW=$(pgrep -f 'Everything is Crab.exe' | wc -l | tr -d ' ')

echo "---- VERDICT [$TAG] ----"
echo "alive_at_end   : $ALIVE_NOW  (max_seen≈${alive_max}s)"
echo "c0000005_faults: $CRASH"
echo "shutdown_init  : $SHUT"
echo "updlayer_frames: $UPD"
echo "player_log_line: $PLINES"
echo "---- player.log tail ----"
tail -8 "$PLOG" 2>/dev/null
echo "---- last gfx/d3d/metal lines in stderr ----"
grep -iE 'GfxDevice|Direct3D|d3d1|metal|renderer|graphics|vulkan|gl_|adapter' "$SLOG" 2>/dev/null | grep -v UPDLAYER | head -15 || true

pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'winedbg --auto' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null
true
