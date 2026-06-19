#!/bin/bash
# Launch the GPTK-Wine Steam client with remote network DENIED (sandbox-exec), forcing it to
# fall back to OFFLINE MODE using the cached offline ticket in userdata/<id>/config/localconfig.vdf.
# Goal: get the steam.exe BACKEND "logged on (offline)" with NO CEF UI and NO online login, so the
# game's SteamAPI_Init connects (DRM co-residency) even though steamwebhelper can't render here.
# Local IPC (unix sockets / loopback) stays allowed so client<->game IPC still works.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
APP="/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
WINE="$APP/bin/wine64"
export WINEPREFIX="$ROOT/prefix-gptk"
STEAM="C:\\Program Files (x86)\\Steam\\steam.exe"
LOG="$ROOT/build/gptk-steam-offline.log"
SB="$ROOT/build/offline.sb"

cat > "$SB" <<'PROFILE'
(version 1)
(allow default)
(deny network-outbound (remote ip))
(allow network-outbound (remote ip "localhost:*"))
PROFILE

export PATH="$APP/bin:$PATH"
export DYLD_FALLBACK_LIBRARY_PATH="$APP/lib:$APP/lib/external:/usr/lib"
export D3DMETAL_FRAMEWORK_PATH="$APP/lib/external/D3DMetal.framework/D3DMetal"
export D3DM_SUPPORT_DXR=1 ROSETTA_ADVERTISE_AVX=1 D3DM_ENABLE_METALFX=1
export WINEMSYNC=1 WINEESYNC=0
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-d3d10=;d3d11=;d3d12=;dxgi=;nvapi64=;nvngx=;mscoree=;mshtml=;userenv=n,b}"

# -silent: no UI; offline backend is all we need. -no-cef-* keep CEF pure-CPU if it does spawn.
STEAM_ARGS=( -no-cef-sandbox -cef-disable-gpu -cef-disable-gpu-compositor -silent )

echo "== launching OFFLINE Steam under GPTK Wine ($(date +%H:%M:%S)) ==" | tee "$LOG"
echo "prefix : $WINEPREFIX" | tee -a "$LOG"
echo "sandbox: remote network DENIED -> forces offline" | tee -a "$LOG"
sandbox-exec -f "$SB" "$WINE" "$STEAM" "${STEAM_ARGS[@]}" >>"$LOG" 2>&1 &
echo "wine launcher pid: $!" | tee -a "$LOG"
echo "watch $LOG" | tee -a "$LOG"
