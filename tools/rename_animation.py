#!/usr/bin/env python3
"""Rename animations inside a GLB without touching their bytes.

Why this exists: the Tripo motion catalogue names its sword-swing preset
`slash`, its body-hit reaction `hit_to_body_01` and its fall `fall`, while
the game's clip contract (docs/design/classes.md and the pawn's resolver in
scripts/player.gd) names the grafted clips `idle`, `walk`, `run`, `strike`,
`hit`, `death` — plus `jump`. The retarget clips arrive named after their
presets, so after tools/graft_animations.py grafts them, the strike, hit and
death clips carry preset names the pawn would never resolve.

Usage:
  python tools/rename_animation.py <model.glb> <old=new> [old=new ...]

Only the JSON chunk's animation `name` fields are rewritten; the binary
chunk is preserved untouched. Exits non-zero when a requested old name is
missing, so a pipeline mistake cannot pass silently.
"""

import json
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'


def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 20 or struct.unpack("<I", data[:4])[0] != MAGIC:
        raise ValueError("not a GLB file")
    json_len, json_type = struct.unpack("<II", data[12:20])
    if json_type != JSON_TYPE:
        raise ValueError("first chunk is not JSON")
    gltf = json.loads(data[20 : 20 + json_len])
    json_pad = (4 - json_len % 4) % 4
    bin_off = 20 + json_len + json_pad
    bin_chunk = b""
    if bin_off + 8 <= len(data):
        bin_len, bin_type = struct.unpack("<II", data[bin_off : bin_off + 8])
        if bin_type != BIN_TYPE:
            raise ValueError("second chunk is not BIN")
        bin_chunk = data[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path, gltf, bin_chunk):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    has_bin = len(bin_chunk) > 0
    total = 12 + 8 + len(json_bytes) + (8 + len(bin_padded) if has_bin else 0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", MAGIC, 2, total))
        f.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        f.write(json_bytes)
        if has_bin:
            f.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
            f.write(bin_padded)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    path = argv[1]
    renames = {}
    for pair in argv[2:]:
        if "=" not in pair:
            print(f"{pair}: ERROR expected old=new")
            return 2
        old, new = pair.split("=", 1)
        renames[old] = new
    gltf, bin_chunk = read_glb(path)
    names = [str(a.get("name", "")) for a in gltf.get("animations", [])]
    for old in renames:
        if old not in names:
            print(f"{path}: ERROR no animation named {old!r} (has {names})")
            return 1
    taken = set(names) - set(renames)
    for new in renames.values():
        if new in taken:
            print(f"{path}: ERROR name {new!r} already used by another animation")
            return 1
    for anim in gltf.get("animations", []):
        old = str(anim.get("name", ""))
        if old in renames:
            anim["name"] = renames[old]
            print(f"{path}: renamed animation {old!r} -> {renames[old]!r}")
    write_glb(path, gltf, bin_chunk)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
