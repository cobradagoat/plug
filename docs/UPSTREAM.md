# Upstream copy manifest

`mkz-lena/DopaminePlus` was **not modified**. The following files were copied byte-for-byte from it at commit `8439a5f` (branch `main`) into `Sources/`:

| File | Origin | Notes |
|---|---|---|
| `facetime_escape.{h,m}` | `Xen0n/` | CVE-2026-132466 FaceTime OOB escape |
| `tcc_race_escape.{h,m}` | `Xen0n/` | CVE-2026-132413 TCC race escape |
| `BQCore.{h,m}`, `BQUI.{h,m}`, `respring.html` | `Xen0n/` | KAMUI class-7 MCM escape, as carried by Xen0n |

`UPSTREAM.sha256` records the SHA-256 of every copied file. Run:

```sh
python3 tools/verify_upstream.py
```


## KAMUI attribution

`BQCore.{h,m}`, `BQUI.{h,m}` and `respring.html` originate from KAMUI (神威), MIT licensed:

- upstream: `Asuka4scape-team/kamui-escape`
- commit: `b53259242b43fd11a14542d8aff48c4a5f74ccc0`
- license: MIT

The copies in this repository are the Xen0n-carried versions, so their hashes differ from the KAMUI upstream commit; they match the Xen0n commit above.

## Licensing

- The copied Xen0n files retain the LENCE LICENSE. This repository is therefore kept private; do not publish or redistribute those files without the owner's written exception.
- KAMUI files retain the MIT license.
