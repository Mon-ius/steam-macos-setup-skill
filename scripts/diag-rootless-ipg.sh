#!/bin/bash
# Decisive experiment: rootless + in-process-gpu + software CEF.
# Hypothesis: the login renders when (a) the SDL_app login window is a REAL top-level
# Cocoa window owned by steamwebhelper (rootless, NOT a child of explorer's virtual
# desktop), AND (b) Viz's software display compositor runs IN that same browser process
# (--in-process-gpu), so SoftwareOutputDevice presents locally into the window's own
# macdrv surface instead of cross-process. --disable-gpu-watchdog stops the GPU-init
# watchdog from killing the browser in a crash-loop. d3d builtins stay disabled so the
# in-process GPU thread never touches D3DMetal (which NULL-derefs in Metal).
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-run.sh"
DIST="$ROOT/dist/wine-gptk"
export WINEPREFIX="$ROOT/prefix"
STEAM='C:\Program Files (x86)\Steam\steam.exe'
FLUSH="$ROOT/build/diag-rootless-ipg.flush.log"
: > "$FLUSH"

# --- clean slate ---
"$DIST/bin/wineserver" -k 2>/dev/null
pkill -9 -f 'steamwebhelper|steam.exe|explorer.exe|services.exe|winedevice|plugplay|wineserver' 2>/dev/null
sleep 2

export WINEDLLOVERRIDES='d3d10=;d3d11=;d3d12=;dxgi=;nvapi64=;nvngx=;mscoree=;mshtml='
export WINE_CMDLINE_APPEND_IMAGE='steamwebhelper.exe'
# --in-process-gpu: run Viz in the browser process that OWNS the rootless login window,
#   so SoftwareOutputDevice presents locally (the only way the macdrv surface flushes).
# --disable-software-rasterizer: kill the SwiftShader fallback. SwiftShader is a software
#   *GL* impl whose x86 JIT trips a STATUS_BREAKPOINT under Rosetta and takes down the
#   in-process GPU thread -> whole-browser crash-loop. Disabling it forces pure CPU
#   software *compositing* (Skia SoftwareOutputDevice), which needs no GL context at all.
# --disable-gpu-compositing: ensure compositing path is CPU, not GL.
export WINE_CMDLINE_APPEND='--in-process-gpu --disable-gpu-watchdog --disable-software-rasterizer --disable-gpu-compositing'
export WINEDEBUG='+bitblt'

STEAM_ARGS=( -no-cef-sandbox -cef-disable-occlusion -cef-force-opaque-backgrounds \
             -cef-disable-browser-underlays -cef-disable-gpu -cef-disable-gpu-compositor )

echo "== rootless + in-process-gpu launch $(date +%H:%M:%S) =="
echo "inject: $WINE_CMDLINE_APPEND_IMAGE += $WINE_CMDLINE_APPEND"
# rootless: NO explorer /desktop. Pipe ONLY FLUSHDBG lines to the flush log (drop the
# rest of the +bitblt firehose) so the file stays small. Foreground: keep this process
# alive for the whole session (the caller runs the script in the background).
bash "$RUN" "$STEAM" "${STEAM_ARGS[@]}" 2>&1 | grep --line-buffered FLUSHDBG >> "$FLUSH"
