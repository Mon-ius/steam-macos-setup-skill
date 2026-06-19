#!/bin/bash
# Launch the Steam CLIENT under GPTK's own (CrossOver-derived) Wine in prefix-gptk.
#
# WHY: the game "Everything is Crab" requires SteamAPI_Init() to connect to a running,
# logged-in Steam client IN THE SAME WINE PREFIX (DRM co-residency). The game only runs
# under GPTK Wine (the %gs wall). Two different Wine builds can't share one prefix/wineserver,
# so the Steam client must also run under GPTK Wine here -- this is that client.
#
# The Steam install was cloned from the working Wine-11 prefix (steamapps is symlinked back
# to reuse the 1GB download); config.vdf + MachineGuid + HKCU\Valve\Steam were carried over to
# maximise a headless auto-login (we only need the steamclient BACKEND logged in; the CEF UI
# need not render for SteamAPI_Init to succeed).
#
# CAVEAT vs launch-steam.sh: the Wine-11 build has a patched kernelbase that injects
# --in-process-gpu into steamwebhelper.exe so the CEF login renders. GPTK Wine 7.7 lacks that
# patch, so we cannot inject those flags -- if an INTERACTIVE login is required the window may
# render blank. The plan leans on auto-login (no UI needed). d3d/dxgi are disabled so Chromium's
# GPU init never dlopens D3DMetal (which NULL-derefs); -cef-disable-gpu keeps it pure software.
#
#   scripts/gptk-steam.sh            # auto-login, minimized (-silent)
#   scripts/gptk-steam.sh -login     # force the login window (no -silent), for first sign-in
#   scripts/gptk-steam.sh -tcp       # force TCP content path
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
APP="/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
WINE="$APP/bin/wine64"
export WINEPREFIX="$ROOT/prefix-gptk"
STEAM="C:\\Program Files (x86)\\Steam\\steam.exe"
LOG="$ROOT/build/gptk-steam.log"

export PATH="$APP/bin:$PATH"
export DYLD_FALLBACK_LIBRARY_PATH="$APP/lib:$APP/lib/external:/usr/lib"
export D3DMETAL_FRAMEWORK_PATH="$APP/lib/external/D3DMetal.framework/D3DMetal"
export D3DM_SUPPORT_DXR=1 ROSETTA_ADVERTISE_AVX=1 D3DM_ENABLE_METALFX=1
export WINEMSYNC=1 WINEESYNC=0
export WINEDEBUG="${WINEDEBUG:--all}"

# Steam client: disable D3DMetal builtins (pure-CPU CEF) + never block on mono/gecko.
# userenv=n,b loads our proxy userenv.dll (cef.win64) into steamwebhelper.exe ONLY -- it
# IAT-hooks GetCommandLineW to append --disable-software-rasterizer, the flag GPTK Wine 7.7
# can't otherwise inject (no kernelbase cmdline patch). Without it Chromium 126's in-process
# GPU thread takes the SwiftShader software path -> "Failed creating offscreen shared JS
# context" assert -> steamwebhelper crash-loops -> no login UI. Other procs (steam.exe) find
# no native userenv.dll in their app dir, so they fall back to builtin: scoped to the helper.
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-d3d10=;d3d11=;d3d12=;dxgi=;nvapi64=;nvngx=;mscoree=;mshtml=;userenv=n,b}"

STEAM_ARGS=( -no-cef-sandbox -cef-disable-occlusion -cef-force-opaque-backgrounds
             -cef-disable-browser-underlays -cef-disable-gpu -cef-disable-gpu-compositor )
silent=1
for a in "$@"; do
  case "$a" in
    -login) silent=0 ;;
    -tcp)   STEAM_ARGS+=( -tcp ) ;;
  esac
done
[ "$silent" -eq 1 ] && STEAM_ARGS+=( -silent )

echo "== launching Steam under GPTK Wine ($(date +%H:%M:%S)) ==" | tee "$LOG"
echo "prefix : $WINEPREFIX" | tee -a "$LOG"
echo "args   : ${STEAM_ARGS[*]}" | tee -a "$LOG"
echo "d3d    : $WINEDLLOVERRIDES" | tee -a "$LOG"
"$WINE" "$STEAM" "${STEAM_ARGS[@]}" >>"$LOG" 2>&1 &
echo "wine launcher pid: $!" | tee -a "$LOG"
echo "Steam starting; watch $LOG and the prefix-gptk Steam logs/." | tee -a "$LOG"
