---
name: gptk-steam-game
description: >-
  Build and run x64 Steam — and get an owned x64 Unity/IL2CPP Steam game to actually
  launch, render, and take mouse input — on Apple Silicon (M-series) macOS, using a
  self-built Wine 11 + GPTK v4 beta D3DMetal stack (NOT Whisky/CrossOver). Covers the full
  pipeline (x86 deps → Wine 11 → D3DMetal overlay → Steam client) AND the game-enablement
  fixes under GPTK's own Wine: the 3 boot patches, the hand-written steam_api64 DRM shim,
  and the WM_POINTER frozen-mouse fix. Use this when setting up the GPTK Steam environment,
  launching the game, re-applying fixes after a GPTK reinstall/update, debugging a "click
  Play, nothing happens" / "menu renders but mouse is frozen" Unity game under Wine on Mac,
  or enabling a new x64 Unity Steam title in this workspace.
---

# GPTK Steam + game runbook (Apple Silicon / macOS 26)

Run x64 Steam and owned x64 Unity games on Apple M-series under a hand-built **Wine 11 +
GPTK v4 beta D3DMetal** stack. This skill is the master runbook; it orchestrates the scripts
in `scripts/` and encodes the non-obvious fixes that cost real debugging time. Deep rationale
lives in the project memory files referenced at the bottom — read them before changing a step.

Workspace root (all paths absolute): `$STEAM_MACOS_ROOT` (`$ROOT`).

## Architecture — the two-Wine split (do not "simplify" this)

| Job | Wine | Why |
|-----|------|-----|
| **Steam client UI** | self-built **Wine 11** (`dist/wine-gptk`) via `gptk-run.sh` | CEF software-renders; vanilla Wine 11 is fine and we control the build |
| **The actual D3D game** | **GPTK's own Wine 7.7** (GCenX cask, `/Applications/Game Porting Toolkit.app/.../wine`) via `gptk-app-run.sh` | The game's D3D11/D3DMetal render thread hits a `%gs`/TSD threading wall on vanilla Wine 11 (instant crash at device creation); only CrossOver-derived GPTK Wine has the comprehensive `%gs` switching. The game runs in prefix `prefix-gptk`. |

GPTK v4 beta is **D3DMetal only (no Wine loader)** — it overlays onto whichever Wine you build/use.

## Hard constraints (binding — these come from the user's standing goal)

- **Only GPTK v4 beta.** Do NOT propose or use Whisky or CrossOver-the-app. (Using GCenX's
  `game-porting-toolkit` cask as the game-Wine is explicitly sanctioned by Apple's own GPTK 4.0
  Read Me — it is "a custom version of the Wine translation environment", not CrossOver-the-product.)
- **No sudo / interactive only.** `/usr/local` isn't writable; Homebrew ships only arm64 bottles,
  so every x86_64 runtime dep is built from source under `arch -x86_64`.
- **Verify on-screen state via the USER, not self-capture.** `screencapture` returns bare wallpaper
  and `osascript`/Quartz are TCC-blocked in this CLI session — confirm "does it render / does the
  mouse work" by ASKING the user (AskUserQuestion), never by screenshotting.
- Commits in this repo: no `Co-Authored-By` trailers (global user rule).

---

## PHASE A — Build the Wine 11 + GPTK stack (one-time)

Prereqs: the two GPTK 4.0 beta 1 DMGs in `~/Downloads` (`Game_Porting_Toolkit_4.0_beta_1.dmg`,
`Evaluation_environment_for_Windows_games_4.0_beta_1.dmg`); cross-tools (mingw-w64, bison) from
arm64 `/opt/homebrew`. Run **in order** (each is idempotent-ish; see `gptk4-steam-build-status` memory):

```bash
cd $STEAM_MACOS_ROOT
bash scripts/build-x86deps.sh      # x86_64 gmp→nettle→libtasn1→gnutls + freetype from source → x86deps/
bash scripts/build-wine.sh         # wine-11.0 --enable-archs=i386,x86_64 (new WoW64) → dist/wine-gptk/, ad-hoc signed
bash scripts/overlay-d3dmetal.sh   # symlink-faithful overlay of GPTK v4 redist (D3DMetal.framework + d3d/dxgi builtins)
```

## PHASE B — Install & run the Steam client (Wine 11)

```bash
bash scripts/install-steam.sh      # wineboot --init, win10, SteamSetup.exe /S → prefix/drive_c/Program Files (x86)/Steam/steam.exe
bash scripts/launch-steam.sh       # runs steam.exe; user logs in
```

Two runtime fixes are baked into the launch scripts — **keep them**:
1. `WINEDLLOVERRIDES="...=b;mscoree=;mshtml="` on EVERY wine call (incl. wineboot): disables .NET/gecko
   so headless wineboot doesn't hang forever on the wine-mono installer dialog.
2. Steam launches with `-no-cef-sandbox -cef-disable-gpu -cef-disable-gpu-compositor`, runs **rootless**
   (no virtual desktop), and injects into `steamwebhelper.exe`:
   `--in-process-gpu --disable-gpu-watchdog --disable-software-rasterizer --disable-gpu-compositing`.
   The keystone is `--disable-software-rasterizer`: without it Chromium falls back to SwiftShader whose
   x86 JIT trips `STATUS_BREAKPOINT` under Rosetta and crash-loops the whole browser. With it, the login
   UI software-composites and renders stably. (Full story in `gptk4-steam-build` memory.)

The 32-bit bootstrapper downloads the x64 client (~570 MB) over our gnutls, then renders the login.
Benign noise to ignore: `Steam Service (GLE 126)`, `WSALookupServiceBegin failed: 8`, Vulkan-topology
failure. Log in and **Steam > Exit** (not Sign Out) if you need offline creds later.

## PHASE C — Enable & run an owned x64 Unity game under GPTK Wine

Reference game: **"Everything is Crab"** (appid 3526710, Unity 6000.2.15f1 IL2CPP, x64). The game files
live in the Wine-11 `prefix` at `…/Steam/steamapps/common/Everything is Crab` and are symlinked into
`prefix-gptk`. The game runs under **GPTK Wine** via `scripts/gptk-app-run.sh`.

### C1. Install GPTK's game-Wine (once)
```bash
brew install --cask --no-quarantine gcenx/wine/game-porting-toolkit
# → /Applications/Game Porting Toolkit.app/Contents/Resources/wine/  (Wine 7.7, CrossOver-derived)
```

### C2. Three boot patches (so the engine starts) — see `gptk-game-launch-fixes` memory
All target the GPTK app bundle / `prefix-gptk`; all keep backups.
1. **apisetschema.dll** in `lib/wine/x86_64-windows/` AND `i386-windows/` swapped to Wine 11's
   (from `dist/wine-gptk`) so the IL2CPP `api-ms-win-core-winrt-robuffer` apiset resolves. Wine loads
   apisetschema from the **install dir**, not the prefix. (Backup: `apisetschema.dll.gptk77.bak`.)
2. **Disable winebus** (avoids the Wine 7.0 HID OOB crash at input init):
   ```bash
   WINEPREFIX="$ROOT/prefix-gptk" '/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64' \
     reg add 'HKLM\System\CurrentControlSet\Services\winebus' /v Start /t REG_DWORD /d 4 /f
   ```
3. **user32 pointer exports** — now handled entirely by `build_pointer_fix.sh` in C4 (it supersedes the
   original "IsMouseInPointerEnabled→FALSE" boot patch).

### C3. Steam DRM shim (so SteamAPI_Init succeeds without a logged-in Steam) — `gptk-game-steam-shim` memory
Real Steam logon is **impossible** under GPTK Wine 7.7 (CEF won't render, logon is UI-gated) — don't
chase it. Instead, the user OWNS the game, so we satisfy the DRM locally with a hand-written, fully
auditable `steam_api64.dll` (nothing networks):
```bash
bash scripts/build_steam_shim.sh   # extracts 943 SteamAPI_* symbols from GameAssembly.dll, hand-impls ~57,
                                   # stubs the rest; installs to game …_Data/Plugins/x86_64 + game root.
```
Critical: every `*GetISteam*` accessor MUST return non-null or Steamworks.NET `CSteamAPIContext.Init()`
bails. The shim's `steam_shim_core.c` and the generator handle this. This same shim also hosts the mouse
fix (C4). Backup of the real DLL: `steam_api64.dll.valve.orig`.

### C4. Frozen-mouse fix (WM_POINTER emulation) — `gptk-game-mouse-fix` memory
Symptom: menu renders but the mouse is frozen / doesn't track. Root cause is **Unity-specific, not the
driver** (verify: a plain `notepad` in the same Wine has a working mouse). Unity 6's new Input System
calls `EnableMouseInPointer(TRUE)` then drives the mouse from `WM_POINTER*` messages; under Wine those
APIs are stubs (`Player.log: "EnableMouseInPointer failed … Call not implemented"`) so Unity is starved.
Fix = replicate the community Wine patch in **user space** (their prebuilt CX26 binaries would crash GPTK
7.7, and our Wine 11 can't run the game). Two halves:

```bash
bash scripts/build_pointer_fix.sh  # STATIC: rebuild GPTK user32 from .preexport.bak so the pointer calls
                                   # SUCCEED — EnableMouseInPointer→TRUE, IsMouseInPointerEnabled→TRUE,
                                   # GetPointerType→PT_MOUSE. (uses scripts/pe_patch_body.py + pe_add_export.py)
# RUNTIME half is already in the shim (C3): a thread subclasses the game window and synthesises
# WM_POINTER* from WM_MOUSE* (screen coords from GetMessagePos in lParam, id+flags in wParam).
```
If you rebuild the shim, it must link `-luser32` (already set in `build_steam_shim.sh`).

### C5. Launch the game
```bash
DESKTOP=1 W=1280 H=720 bash scripts/gptk-game.sh
```
`DESKTOP=1` (Wine virtual desktop) is **required** — it fixes the borderless-popup focus-loss loop. Do
NOT rely on the Mac Driver `UseConfinementCursorClipping`/`CursorClippingLocksWindows` regkeys for the
mouse — that's a red herring (cursor-clip only engages on captured cursors, not on a menu).
Quit: `pkill -9 -f 'Everything is Crab'`.

---

## Daily use (everything already built)

```bash
cd $STEAM_MACOS_ROOT
DESKTOP=1 W=1280 H=720 bash scripts/gptk-game.sh        # play the game
# After a GPTK reinstall/update, re-apply the user-space fixes (idempotent):
bash scripts/build_pointer_fix.sh && bash scripts/build_steam_shim.sh
```

## Verification (ask the user — never self-capture)

- Steam client renders the login → ask the user (or check `prefix/.../Steam/logs/*`, htmlcache).
- Game booted → `Player.log` at
  `prefix-gptk/drive_c/users/crossover/AppData/LocalLow/Odd Dreams Digital/Everything is Crab/Player.log`
  reaches the menu scene; `EnableMouseInPointer failed` must be **absent** after the fix.
- Shim/DRM + mouse → the game passes its Steamworks gate and reaches the menu instead of self-closing;
  the cursor tracks and menu buttons respond. (The shim writes no log of its own — it's silent by design.)
- "Does the cursor track / do buttons click?" → **AskUserQuestion**, with a discriminating fallback
  (launch `notepad` in the same Wine virtual desktop to isolate driver-vs-engine).

## Dead ends — do NOT re-chase (each cost hours)

- Real Steam logon under GPTK Wine 7.7 (CEF dead, logon UI-gated, offline ticket stale). → use the shim.
- Running the GAME under our Wine 11 (instant crash at D3D11 device creation — the `%gs`/TSD wall).
- Dropping the community fix's prebuilt CX26 `win32u/user32` onto GPTK 7.7 (ABI mismatch → conhost
  spawn-loop). → replicate in user space instead.
- Mac Driver cursor-clip regkeys / TCC permissions for the frozen menu cursor (wrong layer).

## Enabling a DIFFERENT Unity Steam game in this workspace

Re-point the game dir in `scripts/gptk-game.sh`, `build_steam_shim.sh`, `build_pointer_fix.sh` (they
hardcode the "Everything is Crab" path), then run C2–C5. Re-extract the shim symbols (`build_steam_shim.sh`
reads that game's `GameAssembly.dll`). If `Player.log` shows the same `EnableMouseInPointer failed`, the
mouse fix applies as-is; if the game uses `GetPointerInfo` (check its `UnityPlayer.dll` imports/strings),
extend the shim with a `GetPointerInfo` hook returning a cached frame.

## Deep-detail memory pointers
`gptk4-steam-build` · `gptk4-steam-build-status` · `gptk-games-wine-decision` ·
`gptk-game-launch-fixes` · `gptk-game-steam-shim` · `gptk-game-mouse-fix` · `gptk-steam-offline-login`.
