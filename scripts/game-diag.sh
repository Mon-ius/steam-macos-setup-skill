#!/bin/bash
# Clean, single-process reproduction of the D3D12 device-creation crash, watching
# the REAL Unity Player.log (LocalLow/<publisher>/<game>/Player.log), not -logFile.
# Steam is fully killed first so there is no launcher handoff / second process.
#   scripts/game-diag.sh <tag> [extra wine/unity args...]
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
REAL_PLOG="$ROOT/prefix/drive_c/users/$(whoami)/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log"
TAG="${1:?need a tag}"; shift
EXTRA=( "$@" )
SLOG="$ROOT/build/diag-$TAG.stderr.log"
: > "$SLOG"

echo 3526710 > "$GD/steam_appid.txt"
# full teardown so the game runs as ONE process, no Steam relaunch/handoff
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null
pkill -9 -f 'steamwebhelper' 2>/dev/null
pkill -9 -f 'steam.exe' 2>/dev/null
pkill -9 -f 'steamservice' 2>/dev/null
pkill -9 -f wineserver 2>/dev/null
read -t 3 _ </dev/null 2>/dev/null || true
# snapshot real Player.log mtime so we can tell if THIS run advanced it
PRE_MTIME=$(stat -f '%m' "$REAL_PLOG" 2>/dev/null || echo 0)

echo "== diag '$TAG' args:[${EXTRA[*]:-}] $(date +%H:%M:%S) =="
WINEDEBUG='+seh' bash "$RUN" "$GEXE" ${EXTRA[@]+"${EXTRA[@]}"} >>"$SLOG" 2>&1 &
WPID=$!

for i in $(seq 1 60); do
  read -t 0.5 _ </dev/null 2>/dev/null || true
  if grep -q 'TSD-FAULT DIAG' "$SLOG" 2>/dev/null; then echo "** DIAG captured ~$((i/2))s **"; break; fi
  if grep -q 'creating device client' "$REAL_PLOG" 2>/dev/null && grep -q 'c0000005' "$SLOG" 2>/dev/null; then
    echo "** reached gfx-device crash ~$((i/2))s **"; read -t 2 _ </dev/null 2>/dev/null || true; break
  fi
  if ! pgrep -f 'Everything is Crab.exe' >/dev/null 2>&1 && [ $i -gt 8 ]; then echo "** process gone ~$((i/2))s **"; break; fi
done
read -t 1 _ </dev/null 2>/dev/null || true
pkill -9 -f 'Everything is Crab' 2>/dev/null
pkill -9 -f 'UnityCrashHandler' 2>/dev/null

POST_MTIME=$(stat -f '%m' "$REAL_PLOG" 2>/dev/null || echo 0)
echo "---- VERDICT [$TAG] ----"
echo "real Player.log advanced this run: $([ "$POST_MTIME" != "$PRE_MTIME" ] && echo YES || echo NO)"
echo "c0000005 in stderr            : $(grep -c 'c0000005' "$SLOG" 2>/dev/null | tr -d ' ')"
echo "TSD-FAULT DIAG blocks         : $(grep -c 'TSD-FAULT DIAG:' "$SLOG" 2>/dev/null | tr -d ' ')"
echo "---- real Player.log tail ----"
tail -8 "$REAL_PLOG" 2>/dev/null
echo "---- TSD-FAULT DIAG ----"
awk '/TSD-FAULT DIAG/{p=1} p{print} /END TSD-FAULT DIAG/{p=0}' "$SLOG" 2>/dev/null | head -120
true
