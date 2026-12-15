#!/usr/bin/env python3
"""Locate *candidate chunks* in a saved Horizon world by a block name.

Harness helper for the evidence-only biome-decoration leg. It does not assert
anything about the game: it only turns a pregenerated world's region files into
a short list of chunk coordinates whose saved palette mentions the distinctive
arch crown block. The in-game assertion is made afterwards with `ctl blocks`.

    python3 tools/find-generated-arch.py <region-dir> <block-name> <rx0> <rz0> <rx1> <rz1>
"""
from __future__ import annotations

import sys
import zlib
from pathlib import Path


def chunks(root: Path, want: bytes, rx0: int, rz0: int, rx1: int, rz1: int):
    for rz in range(rz0, rz1 + 1):
        for rx in range(rx0, rx1 + 1):
            path = root / f"r.{rx}.{rz}.mca"
            if not path.is_file():
                continue
            data = path.read_bytes()
            for index in range(1024):
                entry = int.from_bytes(data[4 * index:4 * index + 4], "big")
                offset, sectors = entry >> 8, entry & 0xFF
                if not offset or not sectors:
                    continue
                at = offset * 4096
                if at + 5 > len(data):
                    continue
                length = int.from_bytes(data[at:at + 4], "big")
                if at + 5 + length > len(data):
                    continue
                payload = data[at + 5:at + 5 + length]
                try:
                    raw = zlib.decompress(payload) if data[at + 4] == 2 else payload
                except zlib.error:
                    continue
                if want in raw:
                    yield rx * 32 + index % 32, rz * 32 + index // 32


def main() -> int:
    if len(sys.argv) != 7:
        print(__doc__, file=sys.stderr)
        return 2
    root, name = Path(sys.argv[1]), sys.argv[2].encode()
    bounds = tuple(int(v) for v in sys.argv[3:7])
    for cx, cz in chunks(root, name, *bounds):
        print(f"{cx} {cz}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
