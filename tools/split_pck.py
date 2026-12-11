#!/usr/bin/env python3
"""Split a Godot 4.6 PCK v3 into a small code/UI main .pck (~8 MB) and a
deterministic heavy assets .pck (~1.16 GB) so frequent gameplay/UI updates only
ship a few megabytes while clients keep their cached assets pack.

Usage:
  python3 tools/split_pck.py <input.pck> <out_code.pck> <out_assets.pck>
  python3 tools/split_pck.py --self-test
"""

from __future__ import annotations

import hashlib
import os
import struct
import sys
import tempfile

HEADER_SIZE = 112
ALIGN = 32
PACK_REL_FILEBASE = 1 << 1
COPY_CHUNK = 4 * 1024 * 1024

# Keep ether_tower.jpg in the code pack because scripts/tower_card.gd preloads it
# at compile time; every other .godot/imported/* blob lives in the heavy assets pack.
CODE_IMPORTED_KEEP_PREFIXES = (
    ".godot/imported/ether_tower.jpg",
)


def is_heavy_asset_entry(path: str) -> bool:
    norm = path.lstrip("/")
    if not norm.startswith(".godot/imported/"):
        return False
    for prefix in CODE_IMPORTED_KEEP_PREFIXES:
        if norm.startswith(prefix):
            return False
    return True


def read_pck_index(src_path: str) -> tuple[tuple[int, int, int, int, int, int], list[dict]]:
    with open(src_path, "rb") as f:
        hdr = f.read(HEADER_SIZE)
        if len(hdr) < 40:
            raise ValueError(f"truncated PCK header in {src_path}")
        magic, ver, maj, minor, patch, flags, file_base, dir_offset = struct.unpack("<4s5IQQ", hdr[:40])
        if magic != b"GDPC":
            raise ValueError(f"not a Godot PCK: {magic!r}")
        if ver != 3:
            raise ValueError(f"expected PCK v3 (Godot 4.6), got v{ver}")
        f.seek(dir_offset)
        count = struct.unpack("<I", f.read(4))[0]
        entries: list[dict] = []
        for _ in range(count):
            plen = struct.unpack("<I", f.read(4))[0]
            raw_path = f.read(plen)
            path = raw_path.rstrip(b"\x00").decode("utf-8")
            ofs, sz = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16)
            eflags = struct.unpack("<I", f.read(4))[0]
            abs_ofs = (file_base + ofs) if (flags & PACK_REL_FILEBASE) else ofs
            entries.append({
                "path": path,
                "raw_path": raw_path,
                "abs_ofs": abs_ofs,
                "size": sz,
                "md5": md5,
                "eflags": eflags,
            })
    meta = (ver, maj, minor, patch, flags | PACK_REL_FILEBASE, file_base)
    return meta, entries


def _align_up(val: int, align: int = ALIGN) -> int:
    rem = val % align
    return val if rem == 0 else val + (align - rem)


def _pad_path(path: str) -> bytes:
    raw = path.encode("utf-8")
    pad = (4 - (len(raw) % 4)) % 4
    return raw + (b"\x00" * pad)


def write_subset_pck(src_path: str, out_path: str, meta: tuple[int, int, int, int, int, int], entries: list[dict]) -> None:
    ver, maj, minor, patch, flags, _old_base = meta
    # Deterministic sort by path guarantees identical SHA-256 when assets do not change.
    ordered = sorted(entries, key=lambda e: e["path"])
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    tmp_path = out_path + ".tmp"
    new_records: list[tuple[bytes, int, int, bytes, int]] = []
    with open(src_path, "rb") as src, open(tmp_path, "wb") as dst:
        dst.write(b"\x00" * HEADER_SIZE)
        pos = HEADER_SIZE
        for entry in ordered:
            aligned = _align_up(pos, ALIGN)
            if aligned > pos:
                dst.write(b"\x00" * (aligned - pos))
                pos = aligned
            rel_ofs = pos - HEADER_SIZE
            sz = entry["size"]
            src.seek(entry["abs_ofs"])
            remaining = sz
            while remaining > 0:
                chunk = src.read(min(COPY_CHUNK, remaining))
                if not chunk:
                    raise EOFError(f"unexpected EOF reading {entry['path']}")
                dst.write(chunk)
                remaining -= len(chunk)
            pos += sz
            new_records.append((
                _pad_path(entry["path"]),
                rel_ofs,
                sz,
                entry["md5"],
                entry["eflags"],
            ))
        dir_offset = _align_up(pos, ALIGN)
        if dir_offset > pos:
            dst.write(b"\x00" * (dir_offset - pos))
        dst.write(struct.pack("<I", len(new_records)))
        for raw_path, rel_ofs, sz, md5, eflags in new_records:
            dst.write(struct.pack("<I", len(raw_path)))
            dst.write(raw_path)
            dst.write(struct.pack("<QQ", rel_ofs, sz))
            dst.write(md5)
            dst.write(struct.pack("<I", eflags))
        dst.seek(0)
        hdr = struct.pack("<4s5IQQ", b"GDPC", ver, maj, minor, patch, flags, HEADER_SIZE, dir_offset)
        dst.write(hdr)
        dst.write(b"\x00" * (HEADER_SIZE - len(hdr)))
    os.replace(tmp_path, out_path)


def split_pck(src_path: str, code_out: str, assets_out: str) -> dict:
    meta, entries = read_pck_index(src_path)
    code_entries: list[dict] = []
    asset_entries: list[dict] = []
    for e in entries:
        if is_heavy_asset_entry(e["path"]):
            asset_entries.append(e)
        else:
            code_entries.append(e)
    write_subset_pck(src_path, code_out, meta, code_entries)
    write_subset_pck(src_path, assets_out, meta, asset_entries)
    return {
        "total_entries": len(entries),
        "code_entries": len(code_entries),
        "asset_entries": len(asset_entries),
        "code_bytes": os.path.getsize(code_out),
        "asset_bytes": os.path.getsize(assets_out),
    }


def _sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def _self_test() -> int:
    with tempfile.TemporaryDirectory(prefix="liber-split-pck-") as tmp:
        sample = os.path.join(tmp, "full.pck")
        code_a = os.path.join(tmp, "code_a.pck")
        assets_a = os.path.join(tmp, "assets_a.pck")
        code_b = os.path.join(tmp, "code_b.pck")
        assets_b = os.path.join(tmp, "assets_b.pck")

        # Build a synthetic PCK v3 matching Godot 4.6 layout.
        files = [
            ("project.binary", b"PROJ"),
            ("scripts/game.gd", b"const BUILD_ID := \"10\"\n"),
            (".godot/imported/ether_tower.jpg-abc.ctex", b"TOWER_UI"),
            (".godot/imported/knight.glb-123.scn", b"MESH_DATA_123456"),
            (".godot/imported/albedo.png-999.ctex", b"TEX_DATA_987654321"),
        ]
        records = []
        with open(sample, "wb") as f:
            f.write(b"\x00" * HEADER_SIZE)
            pos = HEADER_SIZE
            for p, data in files:
                rel = pos - HEADER_SIZE
                f.write(data)
                pos += len(data)
                records.append((_pad_path(p), rel, len(data), hashlib.md5(data).digest(), 0))
            dir_ofs = pos
            f.write(struct.pack("<I", len(records)))
            for rp, rel, sz, md5, ef in records:
                f.write(struct.pack("<I", len(rp)) + rp + struct.pack("<QQ", rel, sz) + md5 + struct.pack("<I", ef))
            f.seek(0)
            hdr = struct.pack("<4s5IQQ", b"GDPC", 3, 4, 6, 3, PACK_REL_FILEBASE, HEADER_SIZE, dir_ofs)
            f.write(hdr + b"\x00" * (HEADER_SIZE - len(hdr)))

        info1 = split_pck(sample, code_a, assets_a)
        info2 = split_pck(sample, code_b, assets_b)
        assert info1["code_entries"] == 3, info1
        assert info1["asset_entries"] == 2, info1
        assert _sha256(code_a) == _sha256(code_b), "non-deterministic code pck"
        assert _sha256(assets_a) == _sha256(assets_b), "non-deterministic assets pck"

        _, c_idx = read_pck_index(code_a)
        _, a_idx = read_pck_index(assets_a)
        c_paths = {e["path"] for e in c_idx}
        a_paths = {e["path"] for e in a_idx}
        assert "scripts/game.gd" in c_paths and ".godot/imported/ether_tower.jpg-abc.ctex" in c_paths
        assert ".godot/imported/knight.glb-123.scn" in a_paths and ".godot/imported/albedo.png-999.ctex" in a_paths
        with open(assets_a, "rb") as f:
            for e in a_idx:
                f.seek(e["abs_ofs"])
                got = f.read(e["size"])
                assert hashlib.md5(got).digest() == e["md5"]
    print("split_pck self-test: ok")
    return 0


def main() -> int:
    if len(sys.argv) == 2 and sys.argv[1] == "--self-test":
        return _self_test()
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        return 2
    src, code_out, assets_out = sys.argv[1], sys.argv[2], sys.argv[3]
    info = split_pck(src, code_out, assets_out)
    print(
        f"split_pck: total={info['total_entries']} "
        f"code={info['code_entries']} ({info['code_bytes'] / 1048576:.2f} MB) "
        f"assets={info['asset_entries']} ({info['asset_bytes'] / 1048576:.2f} MB)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
