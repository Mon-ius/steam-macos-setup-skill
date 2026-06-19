#!/bin/bash
# winebus is re-enabled. Capture the REAL fault (registers + rip) at input init with
# +seh, plus the +hid device-enumeration context just before it. Windowed so the cursor
# is never trapped. Short-lived: it crashes (if it still does) within ~seconds of input init.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-app-run.sh"
export WINEPREFIX="$ROOT/prefix-gptk"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
PLOG="$ROOT/prefix-gptk/drive_c/users/crossover/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log"
SLOG="$ROOT/build/hid-trace.stderr.log"; : > "$SLOG"
CH="${CH:-+seh,+hid}"

echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Game Porting Toolkit.app/Contents/Resources/wine' 2>/dev/null
rm -f "$PLOG"
WINEDEBUG="$CH" bash "$RUN" "$GEXE" -force-d3d11 -screen-fullscreen 0 -popupwindow -screen-width 1280 -screen-height 720 >>"$SLOG" 2>&1 &
echo "launched; tracing $CH -> $SLOG"