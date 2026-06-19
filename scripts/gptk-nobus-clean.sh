#!/bin/bash
# DECISIVE clean test: winebus is disabled (Start=4). Fully tear down all GPTK wine
# procs + wineserver, DELETE the Player.log (so we can never read a stale crash), then
# launch the game and watch the FRESH Player.log. Answers one question: with winebus off,
# does the game advance PAST "<RI> Initializing input." without "Crash!!!", and stay alive?
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-app-run.sh"
export WINEPREFIX="$ROOT/prefix-gptk"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
PLOG="$ROOT/prefix-gptk/drive_c/users/crossover/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log"
SLOG="$ROOT/build/nobus-clean.stderr.log"; : > "$SLOG"
ARGS=( "$@" )

echo 3526710 > "$GD/steam_appid.txt"
# total teardown of the GPTK-wine side
pkill -9 -f 'Game Porting Toolkit.app/Contents/Resources/wine' 2>/dev/null
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null
read -t 3 _ </dev/null 2>/dev/null || true
# DELETE the log (not truncate) — guarantees any content we read is from THIS run
rm -f "$PLOG"

echo "== nobus-clean launch $(date +%H:%M:%S) args:[${ARGS[*]:-}] =="
WINEDEBUG='+seh,+tid' bash "$RUN" "$GEXE" ${ARGS[@]+"${ARGS[@]}"} >>"$SLOG" 2>&1 &

REACHED=""; CRASHED=""
for i in $(seq 1 70); do   # ~35s
  read -t 0.5 _ </dev/null 2>/dev/null || true
  if [ -f "$PLOG" ] && grep -q 'Crash!!!' "$PLOG" 2>/dev/null; then CRASHED=1; echo "** Crash!!! in fresh Player.log ~$((i/2))s **"; read -t 1 _ </dev/null||true; break; fi
  if grep -qE 'c0000005|Unhandled page fault' "$SLOG" 2>/dev/null; then CRASHED=2; echo "** c0000005/page-fault in stderr ~$((i/2))s **"; read -t 1 _ </dev/null||true; break; fi
  # advancement markers that appear AFTER input init in a healthy Unity boot
  if [ -f "$PLOG" ] && grep -qiE 'UnloadTime|Begin MonoManager|Loading scene|<RI> Initialized touch|d3d11 device|Direct3D 11|GfxDevice|Setting up .* worker threads|UnityEngine' "$PLOG" 2>/dev/null; then REACHED=1; echo "** advanced past input init ~$((i/2))s **"; read -t 2 _ </dev/null||true; break; fi
  if ! pgrep -f 'Everything is Crab.exe' >/dev/null 2>&1 && [ $i -gt 8 ]; then echo "** proc gone ~$((i/2))s **"; break; fi
done

ALIVE=$(pgrep -f 'Everything is Crab.exe' | head -1)
echo "---- VERDICT ----"
echo "fresh Player.log exists : $([ -f "$PLOG" ] && echo YES || echo NO)"
echo "Crash!!! in Player.log  : $([ -f "$PLOG" ] && grep -c 'Crash!!!' "$PLOG" 2>/dev/null | tr -d ' ' || echo n/a)"
echo "c0000005 in stderr      : $(grep -c 'c0000005' "$SLOG" 2>/dev/null | tr -d ' ')"
echo "reached-past-input flag : ${REACHED:-0}   crashed flag: ${CRASHED:-0}"
echo "game proc alive         : ${ALIVE:-NONE}"
echo "---- fresh Player.log (full) ----"
cat "$PLOG" 2>/dev/null
echo "---- stderr: seh/fault region ----"
grep -nE 'c0000005|Unhandled page fault|err:seh|Initializing input' "$SLOG" 2>/dev/null | head -12
echo "== process left running if alive; pid=${ALIVE:-none} =="