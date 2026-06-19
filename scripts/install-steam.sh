#!/bin/bash
# Create a fresh x86_64 Wine prefix and install x64 Steam under GPTK v4 D3DMetal.
set -uo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DIST="$ROOT/dist/wine-gptk"
RUN="$ROOT/scripts/gptk-run.sh"
export WINEPREFIX="$ROOT/prefix"
SETUP="$ROOT/dist/SteamSetup.exe"
LOG="$ROOT/build/steam-install.log"
mkdir -p "$ROOT/build"

wine_do(){ WINEPREFIX="$WINEPREFIX" bash "$RUN" "$@"; }

echo "== 1. Bootstrap 64-bit prefix (win10) ==" | tee "$LOG"
export WINEMSYNC=1
WINEPREFIX="$WINEPREFIX" WINEDEBUG=-all bash "$RUN" wineboot --init >>"$LOG" 2>&1
# wait for wineserver to settle
WINEPREFIX="$WINEPREFIX" "$DIST/bin/wineserver" -w 2>/dev/null || true

echo "== 2. Set Windows version = win10 via registry ==" | tee -a "$LOG"
WINEPREFIX="$WINEPREFIX" WINEDEBUG=-all bash "$RUN" reg add 'HKCU\Software\Wine' /v Version /d win10 /f >>"$LOG" 2>&1 || true

echo "== 3. Fetch SteamSetup.exe (if missing) ==" | tee -a "$LOG"
if [ ! -s "$SETUP" ]; then
  curl -fsSL -o "$SETUP" "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe" \
    || curl -fsSL -o "$SETUP" "https://steamcdn-a.akamaihd.net/client/installer/SteamSetup.exe"
fi
ls -la "$SETUP" | tee -a "$LOG"

echo "== 4. Run Steam installer silently (/S) ==" | tee -a "$LOG"
WINEPREFIX="$WINEPREFIX" WINEDEBUG=-all bash "$RUN" "$SETUP" /S >>"$LOG" 2>&1
WINEPREFIX="$WINEPREFIX" "$DIST/bin/wineserver" -w 2>/dev/null || true

echo "== 5. Locate installed steam.exe ==" | tee -a "$LOG"
STEAM_EXE=""
for p in "drive_c/Program Files (x86)/Steam/steam.exe" "drive_c/Program Files/Steam/steam.exe"; do
  if [ -f "$WINEPREFIX/$p" ]; then STEAM_EXE="$p"; break; fi
done
if [ -n "$STEAM_EXE" ]; then
  echo "Steam installed at: $STEAM_EXE" | tee -a "$LOG"
else
  echo "WARN: steam.exe not found; install log tail:" | tee -a "$LOG"
  tail -20 "$LOG"
fi
echo "== install-steam.sh done =="
