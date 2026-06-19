#!/bin/bash
# Capture Wine's own +seh exception dump (registers + backtrace) at the unhandled
# fault that follows "<RI> Initializing input." Does not kill anything but the prior
# game process. Optional args are passed to the game (e.g. -force-d3d12).
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-app-run.sh"
export WINEPREFIX="$ROOT/prefix-gptk"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
PLOG="$ROOT/prefix-gptk/drive_c/users/crossover/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log"
TAG="${TAG:-seh}"
SLOG="$ROOT/build/$TAG.stderr.log"; : > "$SLOG"

echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Game Porting Toolkit.app/Contents/Resources/wine/bin/.*Everything is Crab' 2>/dev/null
read -t 2 _ </dev/null 2>/dev/null || true

echo "== $TAG launch $(date +%H:%M:%S) args:[$*] =="
WINEDEBUG='+seh,+tid' bash "$RUN" "$GEXE" "$@" >>"$SLOG" 2>&1 &
for i in $(seq 1 50); do
  read -t 0.5 _ </dev/null 2>/dev/null || true
  if grep -q 'Unhandled page fault\|wine: Unhandled\|err:seh' "$SLOG" 2>/dev/null; then echo "** fault captured ~$((i/2))s **"; read -t 2 _ </dev/null 2>/dev/null||true; break; fi
  if ! pgrep -f 'Everything is Crab.exe' >/dev/null 2>&1 && [ $i -gt 6 ]; then echo "** proc gone ~$((i/2))s **"; read -t 1 _ </dev/null||true; break; fi
done
pkill -9 -f 'Game Porting Toolkit.app/Contents/Resources/wine/bin/.*Everything is Crab' 2>/dev/null

echo "==================== SEH / fault region ===================="
grep -nE 'Unhandled page fault|err:seh|trace:seh:dispatch|Backtrace|Register dump|rip:|rsp:|rax:|rbx:|^[0-9a-f]+:[0-9a-f]+ (call|trace):seh' "$SLOG" 2>/dev/null | head -5
# print the block around the first unhandled-fault line with context
awk '/Unhandled page fault|err:seh:.*Exception|Backtrace:/{f=1} f{print} /END OF BACKTRACE|RtlUserThreadStart/{if(f)exit}' "$SLOG" 2>/dev/null | head -80
echo "==================== Player.log last lines ===================="
tail -6 "$PLOG" 2>/dev/null