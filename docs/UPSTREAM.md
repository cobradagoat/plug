# Upstream copy manifest

`mkz-lena/DopaminePlus` was **not modified**. The following files were copied byte-for-byte from it at commit `8439a5f` (branch `main`) into `Sources/`:

| File | Origin | Notes |
|---|---|---|
| `ave_exploit.{h,m}` | `Xen0n/` | CVE-2026-112466 / 112470 AppleAVE2 HEVC |
| `gpu_kptr.{h,m}` | `Xen0n/` | F1OOB GPU cross-object KASLR |
| `kread_chain.{h,m}` | `Xen0n/` | CVE-2026-112477 IOSurface kread chain |
| `vmcopy_kwrite.{h,m}` | `Xen0n/` | `vm_map_copy.cpy_data` kwrite candidate |
| `igmp_uaf.{h,m}` | `Xen0n/` | CVE-2026-65350 IGMP UAF kwrite (v1/v2 gate) |
| `kernel_layout.{h,m}` | `Xen0n/` | CVE-2026-132416 layout leak |
| `fscomp_kread.{h,m}` | `Xen0n/` | CVE-2026-65387 AppleFSCompression OOB read |
| `lograce_kread.{h,m}` | `Xen0n/` | CVE-2026-132508 logging race kread |
| `facetime_escape.{h,m}` | `Xen0n/` | CVE-2026-132466 FaceTime OOB escape |
| `tcc_race_escape.{h,m}` | `Xen0n/` | CVE-2026-132413 TCC race escape |
| `BQCore.{h,m}`, `BQUI.{h,m}`, `respring.html` | `Xen0n/` | KAMUI class-7 MCM escape, as carried by Xen0n |
| `isurf_primitive.h` | `Research/Exploit-Reference/` | header needed by the unchanged `gpu_kptr.m` |

`UPSTREAM.sha256` records the SHA-256 of every copied file. Run:

```sh
python3 tools/verify_upstream.py
```

`isurf_primitive.m` is not copied. `gpu_kptr.m` calls only `isurf_prim_kaslr_kbase_unslid()`, so `Sources/kfd27_support.m` supplies that one symbol using the chip-family table documented in the upstream file.

## KAMUI attribution

`BQCore.{h,m}`, `BQUI.{h,m}` and `respring.html` originate from KAMUI (神威), MIT licensed:

- upstream: `Asuka4scape-team/kamui-escape`
- commit: `b53259242b43fd11a14542d8aff48c4a5f74ccc0`
- license: MIT

The copies in this repository are the Xen0n-carried versions, so their hashes differ from the KAMUI upstream commit; they match the Xen0n commit above.

## Licensing

- The copied Xen0n files retain the LENCE LICENSE. This repository is therefore kept private; do not publish or redistribute those files without the owner's written exception.
- KAMUI files retain the MIT license.
- The KFD27-derived integration code (`kfd27.{h,m}`, `kfd27_support.m`, `mdc_primitive.{h,m}`) and the Plug SwiftUI app, tools and docs are original to this repository lineage and may be licensed by the repository owner.
