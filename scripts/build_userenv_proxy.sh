#!/bin/bash
# Build the proxy userenv.dll that injects --disable-software-rasterizer into
# steamwebhelper.exe under GPTK Wine (which lacks the Wine-11 kernelbase cmdline patch).
#
#   userenv.dll       <- our proxy: forwards all real exports to userenv_orig.dll,
#                        DllMain IAT-hooks GetCommandLineW in every loaded module of
#                        the steamwebhelper BROWSER process to append the flag.
#   userenv_orig.dll  <- byte copy of the GPTK builtin userenv.dll (forward target).
# Both live in cef.win64 (steamwebhelper's app dir). Enabled only via the Steam
# launcher's WINEDLLOVERRIDES (userenv=n,b) so the game is never affected.
set -euo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
APP="/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
BUILTIN="$APP/lib/wine/x86_64-windows/userenv.dll"
CEF="$ROOT/prefix-gptk/drive_c/Program Files (x86)/Steam/bin/cef/cef.win64"
SRC="$ROOT/scripts/userenv_proxy.c"
DEF="$ROOT/build/userenv_proxy.def"
CC=x86_64-w64-mingw32-gcc

[ -f "$BUILTIN" ] || { echo "FATAL: builtin userenv.dll not found: $BUILTIN"; exit 1; }
[ -d "$CEF" ]     || { echo "FATAL: cef.win64 not found: $CEF"; exit 1; }
mkdir -p "$ROOT/build"

echo "== staging userenv_orig.dll (forward target) =="
cp -f "$BUILTIN" "$CEF/userenv_orig.dll"

echo "== generating forwarder .def from builtin exports =="
{
  echo "LIBRARY userenv.dll"
  echo "EXPORTS"
  # real export lines look like:  [   1] +base[ 139]  0000 CreateAppContainerProfile
  # the '+base[' token is unique to the Ordinal/Name table, so it never matches the
  # trailing .pdata "Function Table" lines (r12, ABSOLUTE, UnwindData, ...).
  x86_64-w64-mingw32-objdump -p "$BUILTIN" \
    | grep -F '+base[' | grep -vF 'Export RVA' \
    | awk '{name=$NF} name ~ /^[A-Za-z_][A-Za-z0-9_]*$/ {print name"=userenv_orig."name}' \
    | sort -u
} > "$DEF"
echo "exports forwarded: $(grep -c '=userenv_orig\.' "$DEF")"
cat "$DEF"

echo "== compiling proxy userenv.dll =="
"$CC" -O2 -shared -o "$CEF/userenv.dll" "$SRC" "$DEF" \
    -Wl,--enable-stdcall-fixup -lkernel32

echo "== verifying export table (should show forwarders) =="
x86_64-w64-mingw32-objdump -p "$CEF/userenv.dll" \
    | awk '/Export Address Table/{f=1;next} /^$/{if(f)exit} f{print}' | head -30

echo
echo "OK: $CEF/userenv.dll  ($(stat -f%z "$CEF/userenv.dll") bytes)"
echo "OK: $CEF/userenv_orig.dll  ($(stat -f%z "$CEF/userenv_orig.dll") bytes)"
