#!/bin/bash
# Launch "Everything is Crab" (x64 Unity/IL2CPP, appid 3526710) under GPTK Wine.
# This is the WORKING games path: self-built Wine 11 runs the Steam client; GPTK's own
# CrossOver-derived Wine + D3DMetal runs the actual D3D game. Two fixes make this game boot:
#   1) winebus disabled (Start=4) -> avoids the Wine 7.0 HID OOB crash at input init.
#   2) user32.dll patched to export IsMouseInPointerEnabled -> FALSE (was a missing import
#      that Wine bound to an abort-stub; Unity calls it during pointer-input init).
# Plus apisetschema.dll swapped to Wine 11's so IL2CPP's robuffer->wintypes apiset resolves.
#
# Runs WINDOWED by default so the fullscreen Unity surface can't capture/trap the cursor.
#   scripts/gptk-game.sh                 # windowed 1280x720
#   FULLSCREEN=1 scripts/gptk-game.sh    # native fullscreen (WILL capture the mouse)
#   W=1600 H=900 scripts/gptk-game.sh    # custom windowed size
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-app-run.sh"
export WINEPREFIX="$ROOT/prefix-gptk"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
W="${W:-1280}"; H="${H:-720}"

echo 3526710 > "$GD/steam_appid.txt"
ARGS=( -force-d3d11 )
if [ "${FULLSCREEN:-0}" = "1" ]; then
  ARGS+=( -screen-fullscreen 1 )
elif [ "${DESKTOP:-0}" = "1" ]; then
  # Run inside a single Wine virtual desktop: one activatable Cocoa window that holds
  # keyboard+mouse focus and contains the cursor -> fixes the winemac.drv borderless-popup
  # focus-loss loop + dead mouse. NOT -popupwindow here (the desktop IS the frame).
  ARGS+=( -screen-fullscreen 0 -screen-width "$W" -screen-height "$H" )
else
  ARGS+=( -screen-fullscreen 0 -popupwindow -screen-width "$W" -screen-height "$H" )
fi

if [ "${DESKTOP:-0}" = "1" ] && [ "${FULLSCREEN:-0}" != "1" ]; then
  echo "launching in Wine virtual desktop ${W}x${H}; quit: pkill -9 -f 'Everything is Crab'"
  exec bash "$RUN" explorer "/desktop=Crab,${W}x${H}" "$GEXE" "${ARGS[@]}" "$@"
fi

echo "launching windowed=${FULLSCREEN:+0}${FULLSCREEN:-1} ${W}x${H}; quit with Alt+F4 or:  pkill -9 -f 'Everything is Crab'"
exec bash "$RUN" "$GEXE" "${ARGS[@]}" "$@"
