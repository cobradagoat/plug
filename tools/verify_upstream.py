#!/usr/bin/env python3
"""Verify every copied Xen0n/KAMUI source still matches UPSTREAM.sha256."""
import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "UPSTREAM.sha256"
SOURCES = ROOT / "Sources"


def main() -> int:
    bad = 0
    checked = 0
    for raw in MANIFEST.read_text().splitlines():
        raw = raw.strip()
        if not raw:
            continue
        expected, name = raw.split(None, 1)
        name = name.strip()
        path = SOURCES / name
        if not path.is_file():
            print(f"MISSING  {name}")
            bad += 1
            continue
        actual = hashlib.sha256(path.read_bytes()).hexdigest()
        checked += 1
        if actual != expected:
            print(f"CHANGED  {name}\n  expected {expected}\n  actual   {actual}")
            bad += 1
    print(f"checked {checked} copied files, {bad} mismatch(es)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
