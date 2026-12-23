# Third-party notices

Plug's original app and KFD27-derived integration code are MIT licensed (see `LICENSE`). The following components keep their own licenses.

## AirLift / legacy toggles

The AirLift option in `Sources/Airlift/`, `scripts/fetch_airlift.sh` and the pinned `AirliftFFI` binary are distributed under the GNU General Public License v3.0 or later (`LICENSE-AIRLIFT`).

### Vendored binary and header

`scripts/fetch_airlift.sh` downloads these files from `iOSVNNews/M7C10` at commit `de592e4e9abbcc66ec8ea4d8221f90bc24565774`:

- `vendor/AirliftFFI/ios-arm64/libairlift_ffi.a` (arm64 device static library)
- `vendor/AirliftFFI/ios-arm64/Headers/airlift.h`

`M7C10` is GPL-3.0-or-later and is itself a fork/adaptation of `WQFiles` and the AirLift FFI work from `Mak5er/AirCard-iOS` (MIT) and the original AirLift research by `0xjohnnydev` (`https://github.com/0xjohnnydev/airlift`). The Rust core includes `idevice` / `idevice-ffi` and other crates whose licenses are retained by their authors.

### MIT-licensed source adapted into this repository

`Sources/Airlift/GrappaHelper.h` and `GrappaHelper.m` are taken from `Mak5er/AirCard-iOS` (`ios-app/GrappaHelper.*`). `PairingController.swift`, `Utilities.swift`, `NetworkStatus.swift` and `AirliftClient.swift` adapt the pairing host, Local Network probe, audio keep-alive, interface detection and FFI wrapper patterns from AirCard-iOS / FlagLift, which in turn adapted the pairing code from SideInstaller's `pairing.rs`.

```text
MIT License

Copyright (c) 2026 Johnny Franks

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### AirLift research

- `0xjohnnydev/airlift` — AirTraffic/ATAirlock Books-sync sandbox escape for iOS 27.0.
- `jiutinglifeng/airbeep-calltone-research` — `airlift-read-file.patch`, the `al_exploit_read_file` design and read-channel failure notes.
- `LinkPass888/AirBeep` — field reports of the AirTraffic read-channel failure; write-channel-first behavior informed the unverified-write fallback.
- `FlagLift` (`jaycetheog081-ux/flaglift`) — the prior implementation from which the pairing, VPN status and FeatureFlags editor files were carried.

## hotd0g / WQ Files / worse_query

`Sources/System/WQHotdog.{h,m}`, `WQAccess.h`, `WQAccessSafety.h`, `WQLocalization.{h,m}`, `WQSupport.m` and `SolariumManager.swift` come from WQ Files / M7C10 via `flaglift`, licensed GPL-3.0-or-later. `FLWorseQuery.{h,m}` adapts `forcequitOS/worse_query` (Taj C, GPL-3.0-or-later) and App Group selection from WQFiles.

- hotd0g — Simon Münch (`lostfnm`, `https://github.com/lostfnm/hotd0g`), GPL-3.0-or-later.
- WQ Files / M7C10 — `https://github.com/kolbicz/WQFiles`, `https://github.com/iOSVNNews/M7C10`, GPL-3.0-or-later.
- worse_query — Taj C (`forcequitOS/worse_query`), GPL-3.0-or-later.
- Solarium/Liquid Glass preference key catalog and cfprefsd synchronization pattern — M7C10/Samae, Nugget, lara, Facet, WorkPlot, GoldenNugget (GPL-3.0-or-later).

The combined binary is distributed under GPL-3.0-or-later because of these components; see `LICENSE-AIRLIFT`.

## Kernel PoCs

`Sources/kfd27.{h,m}`, `kfd27_support.m`, `KernelModel.swift`, `KernelPocsView.swift` and the copied `Sources/ave_exploit.*`, `kread_chain.*`, `vmcopy_kwrite.*`, `igmp_uaf.*`, `kernel_layout.*`, `fscomp_kread.*`, `lograce_kread.*`, `gpu_kptr.*` carry the KFD27 kernel chain. The Vuln PoCs remain under their upstream Xen0n terms; see `docs/UPSTREAM.md`.

## Xen0n / KAMUI

- Copied Xen0n files — LENCE LICENSE, private repository only.
- KAMUI (神威) — MIT.
- Full provenance: `docs/UPSTREAM.md`.
