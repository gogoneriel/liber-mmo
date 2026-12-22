#!/usr/bin/env python3
"""Synthesize clean procedural skeletal animations (idle, walk, strike, hit, death)
directly into any rigged Tripo GLB (e.g. non-biped 'others' / 'serpentine' rigs)
relative to each bone's rest pose.

Usage:
    python3 tools/synth_monster_glb_anims.py <rigged.glb> [clip1,clip2,...]

If a clip list is omitted, replaces all animations with: idle, walk, strike, hit, death.
If a clip list is provided, appends/replaces only those clips (preserving existing ones).
"""
import json
import math
import struct
import sys


def q_mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ]


def q_euler(rx, ry, rz):
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    return [
        sx * cy * cz - cx * sy * sz,
        cx * sy * cz + sx * cy * sz,
        cx * cy * sz - sx * sy * cz,
        cx * cy * cz + sx * sy * sz,
    ]


def q_norm(q):
    m = math.sqrt(sum(c * c for c in q)) or 1.0
    return [c / m for c in q]


def load_glb(path):
    with open(path, "rb") as f:
        magic, version, total_len = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", "Not a GLB file"
        json_len, json_type = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(json_len).decode("utf-8"))
        bin_data = bytearray()
        if f.tell() < total_len:
            bin_len, bin_type = struct.unpack("<II", f.read(8))
            bin_data = bytearray(f.read(bin_len))
    return gltf, bin_data


def save_glb(path, gltf, bin_data):
    while len(bin_data) % 4 != 0:
        bin_data.append(0)
    if "buffers" in gltf and gltf["buffers"]:
        gltf["buffers"][0]["byteLength"] = len(bin_data)
    json_bytes = bytearray(json.dumps(gltf, separators=(",", ":")).encode("utf-8"))
    while len(json_bytes) % 4 != 0:
        json_bytes.append(0x20)
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_data)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_data), 0x004E4942))
        f.write(bin_data)


def append_accessor(gltf, bin_data, values, acc_type):
    while len(bin_data) % 4 != 0:
        bin_data.append(0)
    offset = len(bin_data)
    flat = []
    if acc_type == "SCALAR":
        flat = [float(v) for v in values]
        mins = [min(flat)]
        maxs = [max(flat)]
    else:
        ncomp = len(values[0])
        mins = [min(v[i] for v in values) for i in range(ncomp)]
        maxs = [max(v[i] for v in values) for i in range(ncomp)]
        for v in values:
            flat.extend(float(c) for c in v)
    raw = struct.pack("<%df" % len(flat), *flat)
    bin_data.extend(raw)

    bv_idx = len(gltf.setdefault("bufferViews", []))
    gltf["bufferViews"].append({
        "buffer": 0,
        "byteOffset": offset,
        "byteLength": len(raw),
    })
    acc_idx = len(gltf.setdefault("accessors", []))
    acc = {
        "bufferView": bv_idx,
        "componentType": 5126,
        "count": len(values),
        "type": acc_type,
        "min": mins,
        "max": maxs,
    }
    gltf["accessors"].append(acc)
    return acc_idx


def collect_skeleton(gltf):
    skins = gltf.get("skins", [])
    assert skins, "GLB has no skin"
    joints = set(skins[0]["joints"])
    nodes = gltf["nodes"]
    parent_of = {}
    for idx, n in enumerate(nodes):
        for ch in n.get("children", []):
            parent_of[ch] = idx
    roots = [j for j in joints if parent_of.get(j) not in joints]
    root = roots[0] if roots else skins[0]["joints"][0]

    # Walk chains from root: record (node_idx, chain_id, depth)
    info = {root: (0, 0)}
    children = nodes[root].get("children", [])
    for chain_id, ch in enumerate(children, start=1):
        stack = [(ch, 1)]
        while stack:
            nid, depth = stack.pop()
            if nid in joints:
                info[nid] = (chain_id, depth)
            for nxt in nodes[nid].get("children", []):
                stack.append((nxt, depth + 1))
    return root, info


def build_clip(gltf, bin_data, root, info, name):
    nodes = gltf["nodes"]
    if name == "idle":
        duration, steps = 2.4, 25
    elif name == "walk":
        duration, steps = 1.2, 25
    elif name == "strike":
        duration, steps = 0.85, 18
    elif name == "hit":
        duration, steps = 0.55, 13
    elif name == "death":
        duration, steps = 1.6, 21
    else:
        raise ValueError(f"Unknown clip {name}")

    times = [duration * i / (steps - 1) for i in range(steps)]
    time_acc = append_accessor(gltf, bin_data, times, "SCALAR")

    channels = []
    samplers = []

    for nid, (chain_id, depth) in sorted(info.items()):
        n = nodes[nid]
        t_rest = list(n.get("translation", [0.0, 0.0, 0.0]))
        r_rest = list(n.get("rotation", [0.0, 0.0, 0.0, 1.0]))

        rots = []
        trans = []
        phase = chain_id * 0.95 + depth * 0.55

        for i in range(steps):
            u = i / (steps - 1)
            ang = 2.0 * math.pi * u
            rx = ry = rz = 0.0
            dx = dy = dz = 0.0

            if name == "idle":
                if nid == root:
                    dy = 0.025 * math.sin(ang)
                    rx = 0.04 * math.sin(ang)
                    ry = 0.05 * math.cos(ang)
                else:
                    amp = min(0.20, 0.06 + 0.03 * depth)
                    rx = amp * math.sin(ang + phase)
                    rz = (amp * 0.65) * math.cos(ang + phase)
            elif name == "walk":
                if nid == root:
                    dy = 0.05 * abs(math.sin(ang))
                    rx = 0.09 * math.sin(ang)
                    rz = 0.08 * math.cos(ang)
                else:
                    amp = min(0.32, 0.11 + 0.045 * depth)
                    rx = amp * math.sin(2.0 * ang + phase)
                    ry = (amp * 0.55) * math.cos(ang + phase)
            elif name == "strike":
                # Windup (0..0.28), lunge (0.28..0.55), recover (0.55..1.0)
                if u < 0.28:
                    k = math.sin((u / 0.28) * math.pi * 0.5)
                    if nid == root:
                        dy = 0.08 * k
                        rx = -0.22 * k
                    else:
                        rx = -0.25 * k
                        rz = 0.14 * k * (1 if chain_id % 2 == 0 else -1)
                elif u < 0.55:
                    k = (u - 0.28) / 0.27
                    s = math.sin(k * math.pi)
                    if nid == root:
                        dy = 0.04 * (1.0 - k)
                        dz = -0.18 * s
                        rx = -0.22 * (1.0 - k) + 0.34 * s
                    else:
                        rx = 0.38 * s
                        rz = -0.20 * s * (1 if chain_id % 2 == 0 else -1)
                else:
                    k = 1.0 - (u - 0.55) / 0.45
                    if nid == root:
                        rx = 0.08 * k
                    else:
                        rx = 0.10 * k
            elif name == "hit":
                s = math.sin(u * math.pi) * math.exp(-2.0 * u)
                if nid == root:
                    dz = 0.12 * s
                    rx = -0.28 * s
                    ry = 0.22 * math.sin(u * math.pi * 2.0) * (1.0 - u)
                else:
                    rx = -0.32 * s
                    rz = 0.24 * s * (1 if chain_id % 2 == 0 else -1)
            elif name == "death":
                k = min(1.0, u * 1.25)
                ease = 1.0 - (1.0 - k) ** 3
                if nid == root:
                    dy = -0.35 * ease
                    rx = 0.95 * ease
                    rz = 0.55 * ease
                else:
                    rx = 0.30 * ease * (1 if depth % 2 == 0 else -0.6)
                    rz = 0.25 * ease * (1 if chain_id % 2 == 0 else -1)

            q = q_norm(q_mul(r_rest, q_euler(rx, ry, rz)))
            rots.append(q)
            if nid == root:
                trans.append([t_rest[0] + dx, t_rest[1] + dy, t_rest[2] + dz])

        rot_acc = append_accessor(gltf, bin_data, rots, "VEC4")
        s_idx = len(samplers)
        samplers.append({"input": time_acc, "interpolation": "LINEAR", "output": rot_acc})
        channels.append({"sampler": s_idx, "target": {"node": nid, "path": "rotation"}})

        if nid == root:
            tr_acc = append_accessor(gltf, bin_data, trans, "VEC3")
            s_idx = len(samplers)
            samplers.append({"input": time_acc, "interpolation": "LINEAR", "output": tr_acc})
            channels.append({"sampler": s_idx, "target": {"node": nid, "path": "translation"}})

    return {"name": name, "channels": channels, "samplers": samplers}


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: synth_monster_glb_anims.py <rigged.glb> [clip1,clip2,...]")
    path = sys.argv[1]
    clip_names = sys.argv[2].split(",") if len(sys.argv) >= 3 else ["idle", "walk", "strike", "hit", "death"]
    gltf, bin_data = load_glb(path)
    root, info = collect_skeleton(gltf)

    existing = gltf.get("animations", [])
    if len(sys.argv) < 3:
        anims = []
    else:
        anims = [a for a in existing if a.get("name") not in clip_names]

    for cname in clip_names:
        anims.append(build_clip(gltf, bin_data, root, info, cname))

    gltf["animations"] = anims
    save_glb(path, gltf, bin_data)
    print(f"synth_monster_glb_anims: wrote {[a['name'] for a in anims]} into {path} ({len(info)} bones)")


if __name__ == "__main__":
    main()
