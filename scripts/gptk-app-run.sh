#!/bin/bash
# Run a Windows .exe under Apple/GCenX's GPTK-bundled Wine (the CrossOver-derived
# wine the D3DMetal bridge was built for) -- used for D3D12 GAMES, which the self-built
# vanilla Wine 11 can't run (the %gs/TSD threading wall). The Steam *client* keeps using
# our Wine 11; this is the games path. See memory gptk-games-wine-decision.
#
#   scripts/gptk-app-run.sh /unix/path/to/game.exe [args...]
#   GPTK_HUD=1 ...            # Metal performance HUD
#   WINEPREFIX=... ...        # default: $ROOT/prefix-gptk (separate from the Wine 11 prefix)
#   D3DMETAL=beta1|stock      # which D3DMetal to use (default stock = the cask's bundled one)
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
APP="/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
WINE="$APP/bin/wine64"

export WINEPREFIX="${WINEPREFIX:-$ROOT/prefix-gptk}"
export PATH="$APP/bin:$PATH"
# the cask bundles its own gnutls/freetype/MoltenVK/etc under lib/ + external/
export DYLD_FALLBACK_LIBRARY_PATH="$APP/lib:$APP/lib/external:/usr/lib"

# D3DMetal framework binary path (dlopen'd verbatim by libd3dshared). Default: the
# cask's stock (matched) D3DMetal. D3DMETAL=beta1 -> our overlaid GPTK 4.0 beta1 copy.
case "${D3DMETAL:-stock}" in
  beta1) export D3DMETAL_FRAMEWORK_PATH="$APP/lib/external-beta1/D3DMetal.framework/D3DMetal" ;;
  *)     export D3DMETAL_FRAMEWORK_PATH="$APP/lib/external/D3DMetal.framework/D3DMetal" ;;
esac

# Official GPTK env (same tuning as gptk-run.sh, for Apple M-series / macOS 26)
export D3DM_SUPPORT_DXR="${D3DM_SUPPORT_DXR:-1}"
export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}"
export D3DM_ENABLE_METALFX="${D3DM_ENABLE_METALFX:-1}"
export WINEMSYNC="${WINEMSYNC:-1}"
export WINEESYNC="${WINEESYNC:-0}"
export WINEDEBUG="${WINEDEBUG:--all}"
# use GPTK's D3D builtins; never block on mono/gecko
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-d3d10,d3d11,d3d12,dxgi,nvapi64,nvngx=b;mscoree=;mshtml=}"
[ "${GPTK_HUD:-0}" = "1" ] && export MTL_HUD_ENABLED=1

exec "$WINE" "$@"
