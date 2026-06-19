#!/bin/bash
# Launch the game under GPTK Wine and determine whether IL2CPP (GameAssembly.dll)
# now loads after the apisetschema swap (robuffer-l1-1-0 -> wintypes.dll). Does NOT
# kill Steam (that wedged startup before). Watches the GPTK-prefix Player.log and a
# module trace filtered to the winrt apisets / wintypes / il2cpp.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-app-run.sh"
export WINEPREFIX="$ROOT/prefix-gptk"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
# GPTK prefix default user is "crossover"
PLOG="$ROOT/prefix-gptk/drive_c/users/crossover/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log"
SLOG="$ROOT/build/il2cpp-test.stderr.log"
: > "$SLOG"

echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Everything is Crab.exe' 2>/dev/null
read -t 2 _ </dev/null 2>/dev/null || true
PRE=$(stat -f '%m' "$PLOG" 2>/dev/null || echo 0)

echo "== il2cpp test launch $(date +%H:%M:%S) =="
# +module to see the loader resolve api-ms-win-core-winrt-robuffer -> wintypes
WINEDEBUG='+module' bash "$RUN" "$GEXE" >>"$SLOG" 2>&1 &
WPID=$!

GOT=""
for i in $(seq 1 50); do   # ~25s
  read -t 0.5 _ </dev/null 2>/dev/null || true
  if grep -qi 'Failed to load il2cpp\|il2cpp.*fail' "$SLOG" "$PLOG" 2>/dev/null; then GOT="IL2CPP-FAIL"; break; fi
  if grep -qi 'robuffer' "$SLOG" 2>/dev/null && grep -qiE 'GfxDevice|Initialize engine|D3D12|creating device|Renderer:|Direct3D' "$PLOG" 2>/dev/null; then GOT="GFX-REACHED"; break; fi
  if grep -qiE 'GfxDevice|Initialize engine version|creating device client|Direct3D 12' "$PLOG" 2>/dev/null; then GOT="GFX-REACHED"; break; fi
  if ! pgrep -f 'Everything is Crab.exe' >/dev/null 2>&1 && [ $i -gt 6 ]; then GOT="PROC-GONE"; break; fi
done

echo "---- VERDICT: ${GOT:-TIMEOUT} (after ~$((i/2))s) ----"
echo "== module trace: robuffer / winrt / wintypes resolution =="
grep -iE 'robuffer|winrt|wintypes|GameAssembly|il2cpp' "$SLOG" 2>/dev/null | grep -iE 'load|not found|builtin|wintypes|robuffer|il2cpp|GameAssembly' | sort -u | head -40
echo "== 'not found' modules (any) =="
grep -i 'not found' "$SLOG" 2>/dev/null | sed -E 's/^[0-9a-f]+:[0-9a-f]+://' | sort -u | head -30
echo "== Player.log tail (GPTK prefix, user=crossover) =="
POST=$(stat -f '%m' "$PLOG" 2>/dev/null || echo 0)
echo "(Player.log advanced this run: $([ "$POST" != "$PRE" ] && echo YES || echo NO))"
tail -25 "$PLOG" 2>/dev/null
echo "== leaving process running for on-screen check; pid=$WPID =="