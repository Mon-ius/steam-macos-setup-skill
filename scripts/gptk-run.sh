#!/bin/bash
# gptk-run — run a Windows .exe under our custom-built Wine 11 + GPTK v4 D3DMetal.
#   ./gptk-run.sh /path/to/Setup.exe
#   ./gptk-run.sh 'C:\Program Files (x86)\Steam\steam.exe'
#   GPTK_HUD=1 ./gptk-run.sh ...          # Metal performance HUD
#   WINEPREFIX=~/other ./gptk-run.sh ...  # alternate prefix
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
DEPS="$ROOT/x86deps"

export WINEPREFIX="${WINEPREFIX:-$ROOT/prefix}"
export PATH="$DIST/bin:$PATH"

# runtime dylib resolution: our x86_64 freetype/gnutls + bundled deps + D3DMetal
export DYLD_FALLBACK_LIBRARY_PATH="$DIST/lib:$DEPS/lib:/usr/lib"
# D3DMetal uses D3DMETAL_FRAMEWORK_PATH *verbatim* as the dlopen() argument for its
# Mach-O bridge binary (confirmed by disassembly of libd3dshared D3DRMDispatch_Init:
# `dlopen(getenv("D3DMETAL_FRAMEWORK_PATH"), RTLD_NOW)`), NOT as a directory to which
# it appends D3DMetal.framework/D3DMetal. Pointing it at the directory made every
# D3D init abort with `Failed to dlopen D3DMetal` (shared.mm:1629). It must be the
# full path to the framework binary. Override-able from the environment.
export D3DMETAL_FRAMEWORK_PATH="${D3DMETAL_FRAMEWORK_PATH:-$DIST/lib/external/D3DMetal.framework/D3DMetal}"

# --- Official GPTK env vars (eval-env Read Me), tuned for Apple M4 / macOS 26 Tahoe ---
export D3DM_SUPPORT_DXR="${D3DM_SUPPORT_DXR:-1}"            # DXR on (M3+)
export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}" # advertise AVX/AVX2 to games
export D3DM_ENABLE_METALFX="${D3DM_ENABLE_METALFX:-1}"     # Tahoe: DLSS -> MetalFX
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEMSYNC="${WINEMSYNC:-1}"                         # mach-semaphore sync (macOS)

# use Apple's D3DMetal builtins for the D3D entry points it provides;
# disable mscoree (.NET/wine-mono) + mshtml (wine-gecko) so wineboot never blocks
# on their installers — Steam needs neither, and the mono prompt hangs headless.
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-d3d10,d3d11,d3d12,dxgi,nvapi64,nvngx=b;mscoree=;mshtml=}"

[ "${GPTK_HUD:-0}" = "1" ] && export MTL_HUD_ENABLED=1

WINE="$DIST/bin/wine"
[ -x "$WINE" ] || WINE="$DIST/bin/wine64"
exec "$WINE" "$@"
