#!/usr/bin/env python3
"""Split each shipped class GLB into two skinned meshes: `Body` and `Helmet`.

Why this exists:
  Tripo class meshes ship as a single skinned mesh where the class helmet,
  hood, or mask is fused into the body vertices. Splitting the triangle index
  list into two sibling skinned MeshInstance3D nodes (`Body` and `Helmet`)
  sharing the exact same Skeleton3D, vertex buffer, textures, and animations
  means:
    - hide_helmet == false -> renders pixel-for-pixel identically to the
      shipped hero mesh with zero seam or alignment drift.
    - hide_helmet == true  -> hides `Helmet` and shows `CharacterHead`
      attached to `mixamorig:Head`, letting players see their custom face.

Upgraded with connected-component shard cleanup so zero stray helmet wings,
hair locks, hood flaps, or earrings remain attached to `Body` around the neck.

Idempotent: running again merges existing `Body` + `Helmet` triangles first
before re-partitioning, so cut thresholds can be tuned safely.

Usage:
    python3 tools/split_class_helmets.py [class_key ...]
"""

import json
import os
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'

IDXFMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
COMPS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

# Per-class neck cut thresholds in normalized GLB rig space (y in [0, 1],
# facing +X, shoulders along +-Z).
# A triangle belongs to `Helmet` when its centroid is above `cut_y` and:
#   - within the neck/head column (`|z| <= z_neck` when below `force_y`), AND
#   - weighted to Head/Neck (`>= weight_min`), OR strictly above `force_y`
#     within `|z| <= z_core` (captures helmet wings/horns/hood crowns).
#   - optional `center_cut_y` / `z_center`: strips central neck stumps cleanly.
CLASS_SPECS = {
    "paladin": {
        "path": "assets/characters/paladin/Paladin.glb",
        "cut_y": 0.798,
        "weight_min": 0.24,
        "z_neck": 0.068,
        "force_y": 0.852,
        "z_core": 0.095,
        "center_cut_y": 0.806,
        "z_center": 0.048,
    },
    "paladin_female": {
        "path": "assets/characters/paladin/Paladin_female.glb",
        "cut_y": 0.805,
        "weight_min": 0.24,
        "z_neck": 0.066,
        "force_y": 0.858,
        "z_core": 0.092,
        "center_cut_y": 0.812,
        "z_center": 0.046,
    },
    "warrior": {
        "path": "assets/characters/warrior/Warrior.glb",
        "cut_y": 0.834,
        "weight_min": 0.24,
        "z_neck": 0.064,
        "force_y": 0.884,
        "z_core": 0.072,
        "center_cut_y": 0.840,
        "z_center": 0.046,
    },
    "warrior_female": {
        "path": "assets/characters/warrior/Warrior_female.glb",
        "cut_y": 0.824,
        "weight_min": 0.24,
        "z_neck": 0.066,
        "force_y": 0.874,
        "z_core": 0.076,
        "center_cut_y": 0.830,
        "z_center": 0.046,
    },
    "assassin": {
        "path": "assets/characters/assassin/Assassin.glb",
        "cut_y": 0.832,
        "weight_min": 0.20,
        "z_neck": 0.082,
        "force_y": 0.868,
        "z_core": 0.086,
        "center_cut_y": 0.836,
        "z_center": 0.052,
    },
    "assassin_male": {
        "path": "assets/characters/assassin/Assassin_male.glb",
        "cut_y": 0.826,
        "weight_min": 0.20,
        "z_neck": 0.082,
        "force_y": 0.866,
        "z_core": 0.088,
        "center_cut_y": 0.832,
        "z_center": 0.052,
    },
    "archer": {
        "path": "assets/characters/archer/Archer.glb",
        "cut_y": 0.830,
        "weight_min": 0.30,
        "z_neck": 0.068,
        "force_y": 0.870,
        "z_core": 0.076,
        "center_cut_y": 0.836,
        "z_center": 0.044,
    },
    "archer_male": {
        "path": "assets/characters/archer/Archer_male.glb",
        "cut_y": 0.826,
        "weight_min": 0.22,
        "z_neck": 0.080,
        "force_y": 0.866,
        "z_core": 0.086,
        "center_cut_y": 0.832,
        "z_center": 0.050,
    },
    "white_mage": {
        "path": "assets/characters/white_mage/WhiteMage.glb",
        "cut_y": 0.824,
        "weight_min": 0.16,
        "z_neck": 0.092,
        "force_y": 0.858,
        "z_core": 0.096,
        "center_cut_y": 0.832,
        "z_center": 0.058,
    },
    "white_mage_male": {
        "path": "assets/characters/white_mage/WhiteMage_male.glb",
        "cut_y": 0.822,
        "weight_min": 0.20,
        "z_neck": 0.084,
        "force_y": 0.862,
        "z_core": 0.090,
        "center_cut_y": 0.830,
        "z_center": 0.052,
    },
    "black_mage": {
        "path": "assets/characters/black_mage/BlackMage.glb",
        "cut_y": 0.824,
        "weight_min": 0.18,
        "z_neck": 0.080,
        "force_y": 0.858,
        "z_core": 0.084,
        "center_cut_y": 0.830,
        "z_center": 0.052,
    },
    "black_mage_female": {
        "path": "assets/characters/black_mage/BlackMage_female.glb",
        "cut_y": 0.824,
        "weight_min": 0.18,
        "z_neck": 0.082,
        "force_y": 0.860,
        "z_core": 0.086,
        "center_cut_y": 0.830,
        "z_center": 0.052,
    },
}


def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 20 or struct.unpack("<I", data[:4])[0] != MAGIC:
        raise ValueError(f"not a GLB file: {path}")
    json_len, json_type = struct.unpack("<II", data[12:20])
    if json_type != JSON_TYPE:
        raise ValueError(f"first chunk is not JSON: {path}")
    gltf = json.loads(data[20 : 20 + json_len])
    bin_off = 20 + json_len + ((4 - json_len % 4) % 4)
    bin_chunk = b""
    if bin_off + 8 <= len(data):
        bin_len, bin_type = struct.unpack("<II", data[bin_off : bin_off + 8])
        if bin_type != BIN_TYPE:
            raise ValueError(f"second chunk is not BIN: {path}")
        bin_chunk = data[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path, gltf, bin_chunk):
    gltf["buffers"][0]["byteLength"] = len(bin_chunk)
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + 8 + len(bin_padded)
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(struct.pack("<III", MAGIC, 2, total))
        f.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
        f.write(bin_padded)
    os.replace(tmp, path)


def read_accessor(gltf, bin_chunk, acc_idx):
    acc = gltf["accessors"][acc_idx]
    view = gltf["bufferViews"][acc["bufferView"]]
    comps = COMPS[acc["type"]]
    fmt = IDXFMT[acc["componentType"]]
    sz = struct.calcsize(fmt)
    stride = view.get("byteStride", comps * sz)
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    out = []
    pack = "<" + fmt * comps
    for i in range(acc["count"]):
        vals = struct.unpack_from(pack, bin_chunk, base + i * stride)
        out.append(vals[0] if comps == 1 else vals)
    return out


def append_indices_accessor(gltf, bin_buf, indices):
    pad = (4 - (len(bin_buf) % 4)) % 4
    if pad:
        bin_buf.extend(b"\x00" * pad)
    use_u32 = (max(indices) if indices else 0) > 65535
    comp_type = 5125 if use_u32 else 5123
    fmt = "<I" if use_u32 else "<H"
    raw = bytearray()
    for idx in indices:
        raw.extend(struct.pack(fmt, idx))
    byte_offset = len(bin_buf)
    bin_buf.extend(raw)
    bv_idx = len(gltf["bufferViews"])
    gltf["bufferViews"].append({
        "buffer": 0,
        "byteOffset": byte_offset,
        "byteLength": len(raw),
        "target": 34963,  # ELEMENT_ARRAY_BUFFER
    })
    acc_idx = len(gltf["accessors"])
    gltf["accessors"].append({
        "bufferView": bv_idx,
        "componentType": comp_type,
        "count": len(indices),
        "type": "SCALAR",
        "min": [min(indices)] if indices else [0],
        "max": [max(indices)] if indices else [0],
    })
    return acc_idx


def sweep_high_body_shards(body_tris, helmet_tris, positions, cut_y, z_core):
    """Move small disconnected `Body` islands sitting above `cut_y` inside the
    head/neck column over to `Helmet` so zero floating collar/earring/hair
    shards survive on `Body`.
    """
    if not body_tris:
        return body_tris, helmet_tris

    parent = {}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb

    for i0, i1, i2 in body_tris:
        for v in (i0, i1, i2):
            if v not in parent:
                parent[v] = v
        union(i0, i1)
        union(i1, i2)

    comps = {}
    for tri in body_tris:
        r = find(tri[0])
        comps.setdefault(r, []).append(tri)

    # Identify largest component (the main body)
    main_root = max(comps, key=lambda r: len(comps[r]))

    kept_body = []
    moved = 0
    for r, tris in comps.items():
        if r == main_root or len(tris) > 280:
            kept_body.extend(tris)
            continue
        ys = [positions[v][1] for t in tris for v in t]
        zs = [abs(positions[v][2]) for t in tris for v in t]
        min_y = min(ys)
        avg_y = sum(ys) / len(ys)
        avg_z = sum(zs) / len(zs)
        if (min_y >= cut_y - 0.015 or avg_y >= cut_y + 0.01) and avg_z <= z_core + 0.03:
            helmet_tris.extend(tris)
            moved += len(tris)
        else:
            kept_body.extend(tris)

    return kept_body, helmet_tris, moved


def split_class(cls_name, spec):
    path = spec["path"]
    if not os.path.isfile(path):
        print(f"[skip]  {cls_name:16s}: {path} not present yet")
        return
    gltf, bin_chunk = read_glb(path)
    meshes = gltf.get("meshes", [])
    if not meshes:
        raise ValueError(f"{cls_name}: no meshes")

    # Gather all triangles from existing mesh(es) so re-running is idempotent.
    base_prim = meshes[0]["primitives"][0]
    all_indices = []
    for m in meshes:
        for p in m.get("primitives", []):
            all_indices.extend(read_accessor(gltf, bin_chunk, p["indices"]))

    positions = read_accessor(gltf, bin_chunk, base_prim["attributes"]["POSITION"])
    joints_0 = read_accessor(gltf, bin_chunk, base_prim["attributes"]["JOINTS_0"])
    weights_0 = read_accessor(gltf, bin_chunk, base_prim["attributes"]["WEIGHTS_0"])

    skin = gltf["skins"][0]
    joint_names = {
        ji: gltf["nodes"][ni].get("name", "")
        for ji, ni in enumerate(skin["joints"])
    }
    head_joints = {ji for ji, nm in joint_names.items() if "Head" in nm}
    neck_joints = {ji for ji, nm in joint_names.items() if "Neck" in nm}

    v_hn_w = [0.0] * len(positions)
    v_h_w = [0.0] * len(positions)
    for i, (js, ws) in enumerate(zip(joints_0, weights_0)):
        hw = 0.0
        nw = 0.0
        for j, w in zip(js, ws):
            if j in head_joints:
                hw += w
            elif j in neck_joints:
                nw += w
        v_h_w[i] = hw
        v_hn_w[i] = hw + nw

    cut_y = spec["cut_y"]
    w_min = spec["weight_min"]
    z_neck = spec.get("z_neck", 0.075)
    force_y = spec["force_y"]
    z_core = spec["z_core"]
    center_cut_y = spec.get("center_cut_y", cut_y + 0.008)
    z_center = spec.get("z_center", 0.048)

    body_tris = []
    helmet_tris = []

    for t in range(0, len(all_indices), 3):
        i0, i1, i2 = all_indices[t], all_indices[t + 1], all_indices[t + 2]
        p0, p1, p2 = positions[i0], positions[i1], positions[i2]
        cy = (p0[1] + p1[1] + p2[1]) / 3.0
        cz = (p0[2] + p1[2] + p2[2]) / 3.0
        hn = (v_hn_w[i0] + v_hn_w[i1] + v_hn_w[i2]) / 3.0
        hw = (v_h_w[i0] + v_h_w[i1] + v_h_w[i2]) / 3.0

        is_helmet = False
        if cy >= force_y and abs(cz) <= z_core:
            is_helmet = True
        elif cy >= center_cut_y and abs(cz) <= z_center:
            is_helmet = True
        elif cy >= cut_y and abs(cz) <= z_neck:
            if hn >= w_min or hw >= (w_min * 0.78):
                is_helmet = True

        if is_helmet:
            helmet_tris.append((i0, i1, i2))
        else:
            body_tris.append((i0, i1, i2))

    body_tris, helmet_tris, swept = sweep_high_body_shards(
        body_tris, helmet_tris, positions, cut_y, z_core
    )

    body_indices = [idx for tri in body_tris for idx in tri]
    helmet_indices = [idx for tri in helmet_tris for idx in tri]

    if not body_indices or not helmet_indices:
        raise RuntimeError(
            f"{cls_name}: degenerate split body={len(body_tris)} helmet={len(helmet_tris)}"
        )

    bin_buf = bytearray(bin_chunk)
    body_acc = append_indices_accessor(gltf, bin_buf, body_indices)
    helmet_acc = append_indices_accessor(gltf, bin_buf, helmet_indices)

    def make_prim(idx_acc):
        p = {
            "attributes": dict(base_prim["attributes"]),
            "indices": idx_acc,
            "mode": base_prim.get("mode", 4),
        }
        if "material" in base_prim:
            p["material"] = base_prim["material"]
        return p

    gltf["meshes"] = [
        {"name": "Body", "primitives": [make_prim(body_acc)]},
        {"name": "Helmet", "primitives": [make_prim(helmet_acc)]},
    ]

    nodes = gltf["nodes"]
    mesh_node_ids = [i for i, n in enumerate(nodes) if "mesh" in n]
    primary_id = mesh_node_ids[0]
    nodes[primary_id]["name"] = "Body"
    nodes[primary_id]["mesh"] = 0
    nodes[primary_id]["skin"] = 0

    helmet_node_id = None
    for nid in mesh_node_ids[1:]:
        if nodes[nid].get("name") == "Helmet":
            helmet_node_id = nid
            nodes[nid]["mesh"] = 1
            nodes[nid]["skin"] = 0
            break

    if helmet_node_id is None:
        helmet_node_id = len(nodes)
        nodes.append({"name": "Helmet", "mesh": 1, "skin": 0})
        attached = False
        for n in nodes:
            if primary_id in n.get("children", []):
                n["children"].append(helmet_node_id)
                attached = True
                break
        if not attached:
            for sc in gltf.get("scenes", []):
                if primary_id in sc.get("nodes", []):
                    sc["nodes"].append(helmet_node_id)
                    break

    write_glb(path, gltf, bytes(bin_buf))
    total = len(body_tris) + len(helmet_tris)
    pct = 100.0 * len(helmet_tris) / max(1, total)
    print(
        f"[split] {cls_name:16s}: total={total:5d} tris -> Body={len(body_tris):5d}, "
        f"Helmet={len(helmet_tris):4d} ({pct:4.1f}%, swept={swept})"
    )


def main():
    targets = sys.argv[1:] if len(sys.argv) > 1 else list(CLASS_SPECS.keys())
    for cls_name in targets:
        if cls_name not in CLASS_SPECS:
            print(f"unknown class: {cls_name}", file=sys.stderr)
            sys.exit(1)
        split_class(cls_name, CLASS_SPECS[cls_name])


if __name__ == "__main__":
    main()
