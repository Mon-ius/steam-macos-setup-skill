#!/bin/bash
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
GD="$ROOT/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Everything is Crab"
GEXE="$GD/Everything is Crab.exe"
echo 3526710 > "$GD/steam_appid.txt"
pkill -9 -f 'Everything is Crab' 2>/dev/null; pkill -9 -f 'lldb' 2>/dev/null
read -t 1 _ </dev/null 2>/dev/null || true
WINEDEBUG=-all bash "$RUN" "$GEXE" -force-d3d12 -logFile "$ROOT/build/lldb.player.log" >/tmp/lldb.stderr 2>&1 &
PID=""
for i in $(seq 1 80); do
  read -t 0.15 _ </dev/null 2>/dev/null || true
  PID=$(pgrep -f 'Everything is Crab.exe' | head -1)
  [ -n "${PID:-}" ] && break
done
echo "game pid=$PID"
[ -z "${PID:-}" ] && exit 1
cat > /tmp/lldb.cmds <<LL
process attach -p $PID
breakpoint set -n pthread_setname_np
breakpoint set -n cerror_nocancel
continue
LL
exec lldb -b -s /tmp/lldb.cmds \
  -o "bt" -o "frame select 1" -o "disassemble -F att -c 3 -s \$pc" \
  -o "p/x \$gs" \
  -o "memory read --size 8 --count 1 --format x \$gs+0x0" \
  -o "memory read --size 8 --count 1 --format x \$gs+0x30" \
  -o "detach" -o "quit"
