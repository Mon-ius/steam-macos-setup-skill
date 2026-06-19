#!/bin/bash
# Overlay the GPTK 4.0 beta D3DMetal graphics bridge onto our custom-built Wine,
# preserving Apple's exact on-disk design (verified against the redist's Mach-O):
#
#   wine/x86_64-unix/{d3d10,d3d11,d3d12,dxgi,nvapi64,nvngx}.so
#        are SYMLINKS -> ../../external/libd3dshared.dylib   (one shared lib, 6 names;
#        dyld dedups by realpath, so it loads once. @loader_path resolves to external/.)
#   external/libd3dshared.dylib
#        id @rpath/libd3dshared.dylib, LC_RPATH @loader_path; wants
#        @rpath/D3DMetal.framework/D3DMetal  -> resolves via @loader_path == external/
#        (also honored: $D3DMETAL_FRAMEWORK_PATH, set by gptk-run.sh -> external/)
#   external/D3DMetal.framework/Versions/A/D3DMetal
#        LC_RPATH @loader_path/Resources -> Versions/A/Resources/{libmetalirconverter,
#        libdxccontainer,libdxcompiler,libdxilconv}.dylib + default.metallib
#   wine/x86_64-windows/{...}.dll
#        real PE builtins (the Windows-facing half; talk to the .so via D3DM_WINE_UNIX_CALL)
#
# nvngx-on-metalfx{.so,.dll} is installed as nvngx{.so,.dll} per the official
# GPTK Read Me MetalFX instructions (DLSS -> MetalFX upscaling).
set -euo pipefail

ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
# Source of the GPTK D3DMetal redist, in priority order:
#   1. $GPTK_REDIST                  (explicit override)
#   2. dist/gptk-redist              (YOUR own copy, via scripts/extract-gptk-redist.sh -- use this
#                                     for COMMERCIAL use, downloaded under your own Apple license)
#   3. vendor/gptk-redist            (bundled in this repo, NON-COMMERCIAL only -- see its NOTICE.md)
if [ -n "${GPTK_REDIST:-}" ]; then           REDIST="$GPTK_REDIST"
elif [ -d "$ROOT/dist/gptk-redist/external" ]; then REDIST="$ROOT/dist/gptk-redist"
else                                          REDIST="$ROOT/vendor/gptk-redist"; fi
ULIB="$DIST/lib/wine/x86_64-unix"
WLIB="$DIST/lib/wine/x86_64-windows"
EXT="$DIST/lib/external"

[ -d "$DIST/lib/wine" ]   || { echo "ERROR: wine not installed at $DIST"; exit 1; }
[ -d "$REDIST/external" ] || { echo "ERROR: redist stash missing at $REDIST"; exit 1; }

D3D_LIBS="d3d10 d3d11 d3d12 dxgi nvapi64"   # backed by libd3dshared, plus nvngx below

echo "== 1. canonical external/ : D3DMetal.framework + libd3dshared.dylib =="
mkdir -p "$EXT"
# ditto preserves the framework's internal Versions/Current + D3DMetal symlinks
ditto "$REDIST/external/D3DMetal.framework" "$EXT/D3DMetal.framework"
cp -f "$REDIST/external/libd3dshared.dylib" "$EXT/libd3dshared.dylib"

echo "== 2. clean any prior (flawed) co-located copies in x86_64-unix/ =="
rm -rf "$ULIB/D3DMetal.framework" "$ULIB/libd3dshared.dylib"

echo "== 3. unix .so -> faithful symlinks into ../../external/libd3dshared.dylib =="
mkdir -p "$ULIB"
for so in $D3D_LIBS nvngx; do
  rm -f "$ULIB/$so.so"
  ln -s "../../external/libd3dshared.dylib" "$ULIB/$so.so"
done

echo "== 4. PE .dll builtins (real files), nvngx-on-metalfx.dll -> nvngx.dll =="
mkdir -p "$WLIB"
for dll in $D3D_LIBS; do
  cp -f "$REDIST/wine/x86_64-windows/$dll.dll" "$WLIB/$dll.dll"
done
cp -f "$REDIST/wine/x86_64-windows/nvngx-on-metalfx.dll" "$WLIB/nvngx.dll"

echo "== 5. ad-hoc re-sign the Mach-O bridge libs (codesign survives cp) =="
find "$EXT" -type f \( -name "*.dylib" -o -name "D3DMetal" \) 2>/dev/null | while read -r f; do
  file "$f" 2>/dev/null | /usr/bin/grep -q "Mach-O" && codesign --force -s - "$f" >/dev/null 2>&1 || true
done

echo "== 6. verify the chain resolves =="
echo "-- unix .so are symlinks:"
for so in $D3D_LIBS nvngx; do
  printf "   %-12s -> %s\n" "$so.so" "$(readlink "$ULIB/$so.so")"
done
echo "-- symlink target exists & is x86_64:"
tgt="$ULIB/d3d12.so"
printf "   resolves to: %s  [%s]\n" "$(cd "$ULIB" && readlink d3d12.so | xargs -I{} python3 -c "import os;print(os.path.realpath('{}'))" 2>/dev/null || echo "$EXT/libd3dshared.dylib")" "$(lipo -archs "$tgt" 2>/dev/null)"
echo "-- libd3dshared loads D3DMetal at runtime (dlopen via @rpath / D3DMETAL_FRAMEWORK_PATH):"
strings -a "$EXT/libd3dshared.dylib" | /usr/bin/grep -iE "D3DMetal.framework/D3DMetal|D3DMETAL_FRAMEWORK_PATH" | sort -u | sed 's/^/   ref: /' || true
echo "-- framework present:"; ls -d "$EXT/D3DMetal.framework" >/dev/null 2>&1 && echo "   $EXT/D3DMetal.framework OK"
echo "-- framework binary + converters:"
printf "   D3DMetal               %s\n" "$(lipo -archs "$EXT/D3DMetal.framework/Versions/A/D3DMetal" 2>/dev/null)"
ls "$EXT/D3DMetal.framework/Versions/A/Resources/" 2>/dev/null | /usr/bin/grep -iE "metalirconverter|dxccontainer|default.metallib" | sed 's/^/   have: /'
echo "-- PE builtins:"
for dll in $D3D_LIBS nvngx; do printf "   %-12s %s bytes\n" "$dll.dll" "$(stat -f%z "$WLIB/$dll.dll" 2>/dev/null)"; done

echo "== D3DMetal overlay complete (symlink-faithful) =="
