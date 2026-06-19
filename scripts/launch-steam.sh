#!/bin/bash
# Launch x64 Steam under our custom-built Wine 11 + GPTK v4 D3DMetal.
# Steam is a long-lived GUI app that first self-updates (downloads the full client
# over TLS -> needs our x86_64 gnutls), then shows the login/store UI via CEF.
#
#   ./launch-steam.sh             # normal launch (login window) -- WORKS, renders the login
#   GPTK_HUD=1 ./launch-steam.sh  # with Metal performance HUD
#   ./launch-steam.sh -tcp        # force TCP if UDP content servers misbehave
#   ./launch-steam.sh -desktop    # run inside a Wine virtual desktop (debug only)
#   ./launch-steam.sh -gpu        # opt back into the CEF GPU path (D3DMetal; currently crashes)
#
# WHY THE LOGIN RENDERS (the hard-won part):
#   The Steam client UI is CEF/Chromium. By default Chromium composites the login in a
#   separate gpu-process and presents it CROSS-PROCESS into the browser-owned window.
#   Under winemac.drv a window surface lives only in the process that owns the Cocoa
#   window, and flush_window_surfaces() only ever walks the CURRENT process's surfaces --
#   so a cross-process present never triggers the owning window's macdrv flush and the
#   window stays blank/black. The fix is to make Chromium composite-and-present IN the
#   same process that owns the window, with NO GPU and NO SwiftShader:
#     * rootless (NOT a Wine virtual desktop) so the "Sign in to Steam" SDL_app window is
#       its OWN top-level Cocoa window owned by steamwebhelper -- not a child collapsed
#       into an explorer-owned desktop surface.
#     * --in-process-gpu so Viz's display compositor runs in that browser process and
#       SoftwareOutputDevice presents locally into the window's macdrv surface.
#     * --disable-software-rasterizer so Chromium does NOT fall back to SwiftShader, whose
#       x86 JIT trips a STATUS_BREAKPOINT under Rosetta and would crash-loop the whole
#       browser. Disabling it forces pure-CPU Skia software compositing (no GL context).
#     * d3d/dxgi builtins disabled (below) so the in-process GPU thread never dlopens
#       D3DMetal (which NULL-derefs inside Metal). Games re-enable D3DMetal separately.
#   Result: the 705x440 login renders fully (~99% opaque) and stays live. Verified visually.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
STEAM="C:\\Program Files (x86)\\Steam\\steam.exe"
LOG="$ROOT/build/steam-run.log"

# Steam + CEF launch flags (Valve-supported client switches):
#  -no-cef-sandbox        : no Linux namespaces under wine.
#  -cef-disable-gpu(-compositor): software-render the client's 2D CEF chrome (no D3DMetal).
#  -cef-disable-occlusion : winemac.drv mis-detects the Cocoa login window as fully occluded;
#     Chromium would mark the compositor hidden and STOP producing frames -> blank.
#  -cef-force-opaque-backgrounds : the frameless login window is created TRANSPARENT (rounded
#     corners); winemac can't honour that, so force a solid backing to paint onto.
#  -cef-disable-browser-underlays : transparent CEF content composites via a native "underlay"
#     window that doesn't display under winemac; disable so content paints into the surface.
STEAM_ARGS=( -no-cef-sandbox -cef-disable-occlusion -cef-force-opaque-backgrounds -cef-disable-browser-underlays )
use_gpu=0
use_desktop=0   # rootless by default -- REQUIRED for the in-process present to reach the screen
DESKTOP_SIZE="${DESKTOP_SIZE:-1440x900}"
for a in "$@"; do
  case "$a" in
    -tcp) STEAM_ARGS+=( -tcp ) ;;
    -gpu) use_gpu=1 ;;
    -desktop) use_desktop=1 ;;
    -nodesktop) use_desktop=0 ;;  # kept for back-compat; rootless is already the default
  esac
done
[ "$use_gpu" -eq 0 ] && STEAM_ARGS+=( -cef-disable-gpu -cef-disable-gpu-compositor )

# Virtual desktop is OFF by default. A Wine virtual desktop collapses every window into one
# explorer-owned root surface, which puts the login window's surface in a DIFFERENT process
# from steamwebhelper's in-process compositor -> cross-process present -> blank again. Only
# enable it (-desktop) for debugging window topology.
DESKTOP_ARGS=()
[ "$use_desktop" -eq 1 ] && DESKTOP_ARGS=( explorer "/desktop=Steam,${DESKTOP_SIZE}" )

# Disable the GPTK D3DMetal builtins FOR THE STEAM CLIENT ONLY.
# The client is pure CEF/Chromium and issues no D3D itself, but Chromium's GPU init dlopens
# D3DMetal, which NULL-derefs inside Metal (D3D11CreateDevice faults at fixed dyld-cache
# addresses) and aborts. With d3d/dxgi left disabled, no D3DMetal load is attempted and the
# in-process GPU thread stays pure-CPU software. (Games that need real D3DMetal re-enable it
# via WINEDLLOVERRIDES=...=b -- a separate path.) Override-able via the environment.
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-d3d10=;d3d11=;d3d12=;dxgi=;nvapi64=;nvngx=;mscoree=;mshtml=}"

# Inject the compositor flags into the steamwebhelper.exe BROWSER process only.
# Our patched kernelbase (append_extra_cmdline) appends WINE_CMDLINE_APPEND to a process's
# command line when its image base name matches WINE_CMDLINE_APPEND_IMAGE and the command
# line has no "--type=" (i.e. it's the browser, not a Chromium child). We can't pass these
# via steam.exe args (Steam builds steamwebhelper's command line itself) nor wrap the exe
# (CRC-verified and restored on launch), so Wine's command-line setup is the clean hook.
#   --in-process-gpu            : run Viz in the window-owning browser process (local present).
#   --disable-software-rasterizer: no SwiftShader fallback (its Rosetta x86 JIT crash-loops).
#   --disable-gpu-compositing   : keep compositing on the CPU (Skia), no GL context.
#   --disable-gpu-watchdog      : the in-process GPU thread shares the browser; don't let the
#                                 watchdog kill the whole browser during slow software paints.
export WINE_CMDLINE_APPEND_IMAGE="${WINE_CMDLINE_APPEND_IMAGE:-steamwebhelper.exe}"
export WINE_CMDLINE_APPEND="${WINE_CMDLINE_APPEND:---in-process-gpu --disable-gpu-watchdog --disable-software-rasterizer --disable-gpu-compositing}"

echo "== launching Steam ($(date +%H:%M:%S)) ==" | tee "$LOG"
echo "prefix : $WINEPREFIX" | tee -a "$LOG"
echo "args   : ${STEAM_ARGS[*]}" | tee -a "$LOG"
echo "d3d    : $WINEDLLOVERRIDES" | tee -a "$LOG"
echo "inject : $WINE_CMDLINE_APPEND_IMAGE += $WINE_CMDLINE_APPEND" | tee -a "$LOG"
echo "desktop: ${DESKTOP_ARGS[*]:-<rootless>}" | tee -a "$LOG"
WINEPREFIX="$WINEPREFIX" bash "$RUN" ${DESKTOP_ARGS[@]+"${DESKTOP_ARGS[@]}"} "$STEAM" "${STEAM_ARGS[@]}" >>"$LOG" 2>&1 &
WINE_PID=$!
echo "wine launcher pid: $WINE_PID" | tee -a "$LOG"
echo "Steam starting in background; watch $LOG and prefix logs/ for progress." | tee -a "$LOG"
