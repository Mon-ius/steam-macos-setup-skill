#!/bin/bash
# Extract the D3DMetal redistributable from YOUR OWN licensed copy of Apple's
# Game Porting Toolkit v4 beta DMG into dist/gptk-redist/ (which is .gitignore'd).
#
# WHEN TO USE THIS:
#   This repo BUNDLES the redist under vendor/gptk-redist/ for NON-COMMERCIAL use (Apple's
#   GPTK SLA permits that, with notices). overlay-d3dmetal.sh uses it automatically, so for
#   non-commercial use you do NOT need this script.
#   Use this script for COMMERCIAL use (or to use a newer beta): download GPTK from Apple
#   Developer under your own license, run this once; the bytes land in dist/gptk-redist/
#   (git-ignored) which overlay-d3dmetal.sh PREFERS over the bundled vendor/ copy.
#
# This mounts the DMG READ-ONLY, locates the needed items by name (layout-agnostic, so
# it survives Apple shuffling internal paths between betas), copies them into the exact
# structure overlay-d3dmetal.sh expects, then detaches. Nothing leaves your machine.
#
# Usage:  bash scripts/extract-gptk-redist.sh [path-to-Game_Porting_Toolkit_dmg]
#   env:  GPTK_DMG=...   override the DMG path
#         SKIP_VERIFY=1  skip the SHA-256 match against the known-good 4.0 beta 1
set -euo pipefail

ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
REDIST="$ROOT/dist/gptk-redist"

GPTK_DMG="${1:-${GPTK_DMG:-$HOME/Downloads/Game_Porting_Toolkit_4.0_beta_1.dmg}}"
# SHA-256 of "Game Porting Toolkit 4.0 beta 1" (verify you have the same beta this was built on)
KNOWN_SHA="db2ad97ae9f3d066bf3873cf4889396b2bf3fcf17d30d6f0daa2fb5c21bc47d7"

[ -f "$GPTK_DMG" ] || { echo "ERROR: DMG not found: $GPTK_DMG"; echo "Download it from https://developer.apple.com/games/game-porting-toolkit/ and pass its path."; exit 1; }

echo "== 0. verify the DMG is the expected beta =="
if [ "${SKIP_VERIFY:-0}" = "1" ]; then
  echo "   (SKIP_VERIFY=1 -> skipping checksum)"
else
  got=$(shasum -a 256 "$GPTK_DMG" | awk '{print $1}')
  if [ "$got" = "$KNOWN_SHA" ]; then
    echo "   SHA-256 OK ($KNOWN_SHA)"
  else
    echo "   WARNING: SHA-256 mismatch -- this is not 'Game Porting Toolkit 4.0 beta 1'."
    echo "     expected: $KNOWN_SHA"
    echo "     got     : $got"
    echo "   Layout/paths may differ. Re-run with SKIP_VERIFY=1 to try anyway."
    exit 2
  fi
fi

MP=""
cleanup() { [ -n "$MP" ] && hdiutil detach "$MP" >/dev/null 2>&1 && echo "   detached $MP" || true; }
trap cleanup EXIT

echo "== 1. mount DMG read-only =="
# `yes |` auto-accepts any software license agreement prompt; grab the /Volumes mountpoint
MP=$(yes 2>/dev/null | hdiutil attach -nobrowse -readonly -noautoopen "$GPTK_DMG" 2>/dev/null | grep -o '/Volumes/.*' | head -1)
[ -n "$MP" ] && [ -d "$MP" ] || { echo "ERROR: could not mount $GPTK_DMG"; exit 1; }
echo "   mounted at: $MP"

find_one() { find "$MP" -maxdepth 8 -iname "$1" -print 2>/dev/null | head -1; }

echo "== 2. locate the D3DMetal redist inside the image =="
FW=$(find_one "D3DMetal.framework")
SHARED=$(find_one "libd3dshared.dylib")
[ -n "$FW" ]     || { echo "ERROR: D3DMetal.framework not found in DMG"; exit 3; }
[ -n "$SHARED" ] || { echo "ERROR: libd3dshared.dylib not found in DMG"; exit 3; }
echo "   framework : $FW"
echo "   shared    : $SHARED"

echo "== 3. copy into dist/gptk-redist/ (git-ignored) =="
mkdir -p "$REDIST/external" "$REDIST/wine/x86_64-windows"
# ditto preserves the framework's internal Versions/Current symlinks
ditto "$FW" "$REDIST/external/D3DMetal.framework"
cp -f "$SHARED" "$REDIST/external/libd3dshared.dylib"

# the Windows-facing PE builtins overlay-d3dmetal.sh installs
for dll in d3d10 d3d11 d3d12 dxgi nvapi64 nvngx-on-metalfx; do
  src=$(find_one "$dll.dll")
  if [ -n "$src" ]; then
    cp -f "$src" "$REDIST/wine/x86_64-windows/$dll.dll"
    printf "   PE builtin: %-22s <- %s\n" "$dll.dll" "${src#$MP/}"
  else
    echo "   WARNING: $dll.dll not found in DMG (overlay may warn for this one)"
  fi
done

echo "== 4. done =="
echo "   redist staged at: $REDIST  (NOT committed -- dist/ is .gitignore'd)"
echo "   next: bash scripts/overlay-d3dmetal.sh"
