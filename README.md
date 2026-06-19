# steam-macos-setup-skill

Run **x64 Steam** — and get an owned x64 **Unity / IL2CPP** Steam game to actually
launch, render, and take mouse input — on **Apple Silicon (M-series) macOS**, using a
**self-built Wine 11 + [Apple Game Porting Toolkit (GPTK) v4 beta] D3DMetal** stack.

This repository is the **scripts + documentation + a reusable Claude Code skill** that
capture the whole pipeline. It is the distilled, de-personalized result of getting a
specific x64 Unity 6 title booting and playable on an M4 / macOS 26.

> **No Whisky, no CrossOver-the-app.** The whole point was to build a solution from
> upstream Wine + Apple's GPTK redistributable directly. Whisky/CrossOver are out of
> scope by design.

[Apple Game Porting Toolkit (GPTK) v4 beta]: https://developer.apple.com/games/game-porting-toolkit/

---

## ⚠️ Scope & legal note (read first)

- This repo contains **only source: shell scripts, a few small C/Python helpers, and
  docs.** It contains **no game binaries, no Wine/GPTK binaries, and no Steam
  credentials.** Those are produced or supplied locally and are `.gitignore`d.
- Everything here is for **interoperability / personal use with software you legally
  own** — getting a game *you bought* to run on hardware the publisher doesn't target.
- The `steam_api64.dll` compatibility shim (`scripts/steam_shim_core.c`) is a hand-written
  Steamworks **API stub** so a locally-installed, **owned** game can initialize
  Steamworks when no Steam client can run co-resident under GPTK's Wine. It performs no
  network activity and ships with **placeholder** SteamID / persona / AppID values you
  must replace with your own. Do not use it to run software you do not own.
- Not affiliated with or endorsed by Valve, Apple, CodeWeavers, or the Wine project.
  "Steam" is a trademark of Valve Corporation.

---

## Why two Wines?

GPTK v4 beta is **D3DMetal only** (a D3DMetal framework + a Windows-DLL redist; *no* Wine
loader). It overlays onto a Wine you provide. Two different Wines end up doing two jobs:

| Job | Wine used | Why |
| --- | --------- | --- |
| **Steam client** | self-built **Wine 11** (`dist/wine-gptk`) | modern Wine renders the Steam client; needs the CEF/GPU workarounds below |
| **The game** | **GPTK's own Wine 7.7** (CrossOver-derived, shipped inside `Game Porting Toolkit.app`) | the x64 Unity title crashes under Wine 11 at D3D11 device-create (the `%gs`/TLS threading wall under Rosetta); it runs under GPTK's Wine |

Steam itself only has to be *logged in* to own the library; the game is launched against
GPTK's Wine where D3DMetal actually drives the GPU.

---

## Repository layout

```
scripts/                     the pipeline + fixes (self-locating; set STEAM_MACOS_ROOT to override)
  build-x86deps.sh           build x86_64 deps from source (Homebrew ships arm64 only)
  build-wine.sh              build Wine 11 (the Steam-client Wine)
  extract-gptk-redist.sh     extract D3DMetal from your own GPTK DMG -> dist/gptk-redist (git-ignored)
  overlay-d3dmetal.sh        overlay GPTK v4 beta D3DMetal onto the built Wine
  install-steam.sh           install the Steam client into the prefix
  launch-steam.sh            launch Steam with the CEF / in-process-GPU / rasterizer fixes
  gptk-app-run.sh            run an arbitrary exe under GPTK's own Wine 7.7 + D3DMetal
  gptk-game.sh               launch the game (virtual-desktop mode fixes focus-loss loop)
  build_pointer_fix.sh       STATIC half of the mouse fix: patch user32 pointer APIs to succeed
  pe_patch_body.py           overwrite an existing PE export's code body with raw bytes
  pe_add_export.py           append a new export to a PE
  build_steam_shim.sh        build the Steamworks compatibility shim (steam_api64.dll)
  steam_shim_core.c          the shim core + RUNTIME half of the mouse fix (WM_POINTER subclass)
  ...                        plus diagnostic scripts kept as a research log
tools/                       capwin.c, pthread_setname_shim.c (small native helpers)
vendor/gptk-redist/          Apple's GPTK D3DMetal redist, bundled NON-COMMERCIALLY under
                             Apple's GPTK SLA (NOT MIT) -- see vendor/gptk-redist/NOTICE.md
.claude/skills/gptk-steam-game/SKILL.md   the full runbook as an installable Claude Code skill
```

> Build outputs (`build/`, `dist/`, `src/`, `x86deps/`) and Wine prefixes
> (`prefix/`, `prefix-gptk/`) are produced locally and are git-ignored.

---

## Prerequisites

- Apple Silicon Mac (built/tested on **M4, macOS 26**).
- **Xcode Command Line Tools**, Rosetta 2.
- **Apple Game Porting Toolkit v4 beta** — the D3DMetal redist is **bundled** under
  [`vendor/gptk-redist/`](vendor/gptk-redist/NOTICE.md) for **non-commercial use** (Apple's
  GPTK SLA permits redistributing the Redistributables non-commercially). For **commercial**
  use, download it yourself from Apple instead (see below).
- `x86_64-w64-mingw32-gcc` (mingw-w64) to build the shim/helpers.
- For the game side: GPTK's own Wine (ships as a Homebrew cask / inside
  `Game Porting Toolkit.app`).
- Steam account that **owns** the title you intend to run.

Set `STEAM_MACOS_ROOT` to the workspace you want the scripts to operate in (defaults to
the repo root):

```bash
export STEAM_MACOS_ROOT="$HOME/steam-macos"
```

### The GPTK D3DMetal redist (bundled, non-commercial — or download your own)

The D3DMetal redistributables that `overlay-d3dmetal.sh` needs are **bundled** in this repo
under [`vendor/gptk-redist/`](vendor/gptk-redist/NOTICE.md). Apple's **GPTK Software License
Agreement (§2A/§2C)** explicitly permits redistributing the `/redist` Redistributables and
the `D3DMetal.framework` *separately from the bundle* — **provided it is non-commercial and
all of Apple's notices travel with the files** (they do: `Apple-GPTK-SLA.txt`,
`Acknowledgements.txt`). These files are **© Apple Inc.**, are **not** covered by this repo's
MIT license, and may be used **non-commercially only**.

- **Non-commercial use:** nothing to download — `overlay-d3dmetal.sh` uses `vendor/gptk-redist/`
  automatically.
- **Commercial use (or to use a newer beta):** do **not** use the bundled copy. Download
  GPTK yourself from
  **[Apple Developer → Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/)**
  under your own license and run `scripts/extract-gptk-redist.sh` (it populates the
  git-ignored `dist/gptk-redist/`, which `overlay-d3dmetal.sh` prefers over the bundled copy).

SHA-256 of the beta this was built against (verify your own download):

| File | Size | SHA-256 |
| ---- | ---- | ------- |
| `Game_Porting_Toolkit_4.0_beta_1.dmg` | 100 MB | `db2ad97ae9f3d066bf3873cf4889396b2bf3fcf17d30d6f0daa2fb5c21bc47d7` |
| `Evaluation_environment_for_Windows_games_4.0_beta_1.dmg` | 25 MB | `4272f3bf08a62138dc6c8c4d421b8b165f8e08d52f64f45cb87cdd9acec6c4ba` |

The game-side **GPTK Wine** still comes from the *Evaluation environment* image / Homebrew
cask (see the skill's Phase C) — only the D3DMetal redist is vendored here.

---

## Quick start

### Phase A — build the stack
```bash
bash scripts/build-x86deps.sh        # x86_64 dependencies from source
bash scripts/build-wine.sh           # Wine 11
# (commercial use only) bash scripts/extract-gptk-redist.sh   # use YOUR own GPTK DMG instead of the bundled redist
bash scripts/overlay-d3dmetal.sh     # overlay GPTK v4 beta D3DMetal onto Wine 11
```
> For **non-commercial** use the bundled `vendor/gptk-redist/` is used automatically — skip the
> extract step. For **commercial** use, run `scripts/extract-gptk-redist.sh` first; it mounts your
> own `Game_Porting_Toolkit_4.0_beta_1.dmg`, verifies its SHA-256, and copies the D3DMetal redist
> into the git-ignored `dist/gptk-redist/` (which `overlay-d3dmetal.sh` prefers over the bundle).

### Phase B — Steam client
```bash
bash scripts/install-steam.sh
bash scripts/launch-steam.sh         # disables mscoree/mshtml; CEF --in-process-gpu
                                     # + --disable-software-rasterizer to make the UI render
```
Log in, install your owned game. (Use **Steam → Exit**, not Sign Out, to keep state.)

### Phase C — the game (under GPTK's own Wine)
The three boot patches, the DRM/Steamworks compatibility shim, and the frozen-mouse fix
are documented step-by-step in the skill. In short:
```bash
bash scripts/build_pointer_fix.sh    # static user32 WM_POINTER patch (mouse fix, half 1)
bash scripts/build_steam_shim.sh     # Steamworks shim + WM_POINTER subclass (mouse fix, half 2)
DESKTOP=1 W=1280 H=720 bash scripts/gptk-game.sh
```
Edit the placeholders in `scripts/steam_shim_core.c` (SteamID, persona, AppID) and the
game paths in `scripts/build_steam_shim.sh` / `scripts/gptk-game.sh` to match your title.

---

## The three non-obvious fixes

1. **PE export surgery (no Wine rebuild needed).** GPTK's Wine 7.7 can't be rebuilt
   in-place, so `pe_patch_body.py` / `pe_add_export.py` patch the shipped `user32.dll`
   binary directly: `EnableMouseInPointer` / `IsMouseInPointerEnabled` are made to
   **succeed** and `GetPointerType` returns `PT_MOUSE`.

2. **Steamworks compatibility shim.** A from-scratch `steam_api64.dll` that implements the
   ~57 flat functions an owned Unity/Steamworks.NET game needs to initialize + reach the
   menu, and emits `return 0` stubs for everything else. Key subtlety: Steamworks.NET's
   `CSteamAPIContext.Init()` bails unless every `*GetISteam*` accessor returns **non-null**,
   so those return a static dummy interface pointer.

3. **WM_POINTER frozen-mouse fix (Unity 6 new Input System).** Unity calls
   `EnableMouseInPointer(TRUE)` then drives the mouse purely from `WM_POINTER*` messages —
   which Wine never synthesizes, so the cursor freezes. Fix = make the enable/query APIs
   succeed (fix #1) **plus** a runtime window-subclass (in `steam_shim_core.c`) that
   translates every `WM_MOUSE*` into the matching `WM_POINTER*` and feeds it to Unity's
   wndproc. This mirrors the community Wine source patches
   ([dabielf/crossover-unity-mouse-fix], [kiku-jw/peak-crossover-mouse-fix]) but entirely
   in **user space**, since their prebuilt binaries are a different Wine ABI.

[dabielf/crossover-unity-mouse-fix]: https://github.com/dabielf/crossover-unity-mouse-fix
[kiku-jw/peak-crossover-mouse-fix]: https://github.com/kiku-jw/peak-crossover-mouse-fix

---

## Using the Claude Code skill

`.claude/skills/gptk-steam-game/SKILL.md` is a complete runbook formatted as a
[Claude Code](https://claude.com/claude-code) skill. To use it:

```bash
# project-scoped (when working inside a clone of this repo)
#   -> already at .claude/skills/gptk-steam-game/

# or make it global:
cp -R .claude/skills/gptk-steam-game ~/.claude/skills/
```
Then invoke `/gptk-steam-game` in Claude Code. It covers the full A/B/C pipeline, the
hard constraints, the fixes above, verification steps, and the dead-ends already ruled out.

---

## Credits

- Apple — Game Porting Toolkit / D3DMetal.
- The Wine project.
- Unity-on-Wine mouse fix prior art: [dabielf/crossover-unity-mouse-fix],
  [kiku-jw/peak-crossover-mouse-fix].

## License

The scripts, documentation, and the Claude Code skill in this repository are licensed under
the **[MIT License](LICENSE)** — © 2026 Mon-ius.

**Exception — `vendor/gptk-redist/`:** those files are **© Apple Inc.** (plus the bundled
third-party components listed in their `Acknowledgements.txt`) and are **not** MIT-licensed.
They are redistributed under the **Apple Game Porting Toolkit Software License Agreement**
([`vendor/gptk-redist/Apple-GPTK-SLA.txt`](vendor/gptk-redist/Apple-GPTK-SLA.txt)), which
permits redistribution of the Redistributables/Framework **for non-commercial purposes only**,
with all Apple notices reproduced. See [`vendor/gptk-redist/NOTICE.md`](vendor/gptk-redist/NOTICE.md).
For commercial use, obtain GPTK directly from Apple. Not affiliated with or endorsed by Apple;
files will be removed on Apple's request.
