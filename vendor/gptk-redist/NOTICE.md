# NOTICE — Apple Game Porting Toolkit Redistributables

**These files are NOT covered by this repository's MIT license.** They are
**© Apple Inc.** (and the third-party authors named in `Acknowledgements.txt`) and are
redistributed here under the terms of the **Apple Game Porting Toolkit Software License
Agreement** (full text: [`Apple-GPTK-SLA.txt`](./Apple-GPTK-SLA.txt)).

## What's here

The "Redistributables" and "Framework" from the `/redist` directory of **Game Porting
Toolkit 4.0 beta 1** (specifically, the *Evaluation environment for Windows games 4.0
beta 1* image):

- `external/D3DMetal.framework` — Apple's Direct3D→Metal translation Framework
  (bundles xxHash, BSD-2-Clause — see `D3DMetal-bundled-xxHash-LICENSE.txt`; and the
  Metal shader/DXC converters)
- `external/libd3dshared.dylib` — the shared D3DMetal bridge library
- `wine/x86_64-unix/*.so`, `wine/x86_64-windows/*.dll` — the D3D/DXGI/NVAPI/NVNGX
  builtins (Wine-derived, LGPL-2.1; see `Acknowledgements.txt`) that bind the Windows
  side to D3DMetal

## Why redistribution here is permitted

The Apple GPTK SLA (`Apple-GPTK-SLA.txt`) **§2A** and **§2C** grant a license to
distribute the Framework in its entirety and any part of the Redistributables
**separately from the bundle**, and require that all copyright/proprietary notices be
reproduced on each copy. Those notices are included in this directory
(`Apple-GPTK-SLA.txt`, `Acknowledgements.txt`, the bundled component license).

## ⚠️ The grant is NON-COMMERCIAL ONLY

The same SLA (**§2A(iii)**, reiterated in §2C) restricts **all** distribution and use of
this software to **non-commercial purposes**. Therefore:

- You may use and redistribute the contents of this `vendor/gptk-redist/` directory
  **only for non-commercial purposes** (e.g. personal use, evaluation, testing), on
  **Apple-branded hardware**, and subject to the export-control and other terms in the SLA.
- **For any commercial use, do NOT use these vendored files.** Download Game Porting
  Toolkit yourself from
  [Apple Developer](https://developer.apple.com/games/game-porting-toolkit/) under your
  own license, and run `scripts/extract-gptk-redist.sh` to populate
  `dist/gptk-redist/` from your own copy.
- Apple retains all rights not expressly granted. This redistribution is not endorsed by
  or affiliated with Apple. Apple may update or revoke the beta and its terms at any time;
  read `Apple-GPTK-SLA.txt` in full before relying on it.

If Apple requests removal, these files will be deleted from the repository.
