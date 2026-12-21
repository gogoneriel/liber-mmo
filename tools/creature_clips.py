#!/usr/bin/env python3
"""Make a tower creature's grafted clips playable by the pawn.

Why this exists: the class bodies go through tools/polish_clips.gd, which
knows each class's weapon and hero pose. A tower creature has no separate
weapon and no hero pose to rebuild, so it needs only the two generic parts
of that step:

- Root travel. The vendor clips walk the hips across the floor, and the
  pawn's physics already owns movement. Dropping the whole hips track
  (tools/graft_animations.py without --keep-root) also drops its height,
  so a death fall would leave the body hovering at standing height. Here
  the hips keep their vertical track and their X/Z are pinned to the rest
  pose.
- Strike length. The pawn squeezes the whole strike clip into 1.1 s
  (scripts/player.gd _play_attack_anim). The vendor's slash runs several
  seconds with long holds, so `--trim strike=<from>:<to>` cuts it to the
  real swing first.

Usage:
    python tools/creature_clips.py <model.glb> [--trim <clip>=<from>:<to> ...]

Run it on a file grafted with `--keep-root` and renamed to idle, walk, run,
strike, hit and death. Accessor bytes are appended; nothing else changes.
"""

import math
import struct
import sys

from graft_animations import FLOAT, read_glb, root_joint_names, write_glb

COMPONENTS = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}
EXTRA_HIP_NAMES = {"Hip", "Hips", "mixamorig:Hips"}


def _qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def _qrot(q, v):
    qx, qy, qz, qw = q
    vx, vy, vz = v
    tx = 2.0 * (qy * vz - qz * vy)
    ty = 2.0 * (qz * vx - qx * vz)
    tz = 2.0 * (qx * vy - qy * vx)
    return (
        vx + qw * tx + qy * tz - qz * ty,
        vy + qw * ty + qz * tx - qx * tz,
        vz + qw * tz + qx * ty - qy * tx,
    )


def _parent_world_up(gltf, node_idx):
    """World +Y unit vector expressed in node_idx's parent local frame."""
    nodes = gltf.get("nodes", [])
    parents = {}
    for idx, node in enumerate(nodes):
        for child in node.get("children", []):
            parents[child] = idx
    chain = []
    cur = parents.get(node_idx)
    seen = set()
    while cur is not None and cur not in seen:
        seen.add(cur)
        chain.append(cur)
        cur = parents.get(cur)
    q = (0.0, 0.0, 0.0, 1.0)
    for idx in reversed(chain):
        r = nodes[idx].get("rotation")
        if r:
            q = _qmul(q, tuple(r))
    # Inverse rotation of unit quaternion is its conjugate.
    q_inv = (-q[0], -q[1], -q[2], q[3])
    ux, uy, uz = _qrot(q_inv, (0.0, 1.0, 0.0))
    n = math.sqrt(ux * ux + uy * uy + uz * uz) or 1.0
    return (ux / n, uy / n, uz / n)


def read_accessor(gltf, bin_chunk, index):
    acc = gltf["accessors"][index]
    if acc.get("componentType") != FLOAT:
        raise ValueError("only float accessors are supported")
    comp = COMPONENTS[acc["type"]]
    view = gltf["bufferViews"][acc["bufferView"]]
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 0) or comp * 4
    return [list(struct.unpack_from("<%df" % comp, bin_chunk, base + i * stride)) for i in range(acc["count"])]


def append_accessor(gltf, bin_chunk, values, kind):
    comp = COMPONENTS[kind]
    bin_chunk += b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    offset = len(bin_chunk)
    blob = b"".join(struct.pack("<%df" % comp, *value) for value in values)
    bin_chunk += blob
    gltf["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(blob)})
    entry = {"bufferView": len(gltf["bufferViews"]) - 1, "componentType": FLOAT, "count": len(values), "type": kind}
    if kind == "SCALAR":
        entry["min"] = [min(v[0] for v in values)]
        entry["max"] = [max(v[0] for v in values)]
    gltf["accessors"].append(entry)
    return len(gltf["accessors"]) - 1, bin_chunk


def pin_root(gltf, bin_chunk, anim, roots):
    nodes = gltf["nodes"]
    pin_names = set(roots) | EXTRA_HIP_NAMES
    for channel in anim["channels"]:
        target = channel["target"]
        node_idx = target["node"]
        node = nodes[node_idx]
        if target["path"] != "translation" or str(node.get("name", "")) not in pin_names:
            continue
        rest = node.get("translation", [0.0, 0.0, 0.0])
        sampler = anim["samplers"][channel["sampler"]]
        values = read_accessor(gltf, bin_chunk, sampler["output"])
        ux, uy, uz = _parent_world_up(gltf, node_idx)
        pinned = []
        travel = 0.0
        for v in values:
            dx, dy, dz = v[0] - rest[0], v[1] - rest[1], v[2] - rest[2]
            h = dx * ux + dy * uy + dz * uz
            px = rest[0] + h * ux
            py = rest[1] + h * uy
            pz = rest[2] + h * uz
            pinned.append([px, py, pz])
            horiz = math.sqrt(max(0.0, (dx * dx + dy * dy + dz * dz) - h * h))
            travel = max(travel, horiz)
        sampler["output"], bin_chunk = append_accessor(gltf, bin_chunk, pinned, "VEC3")
        print("  %s: %s travel pinned (was %.3f), height kept" % (anim["name"], node["name"], travel))
    return bin_chunk


def trim(gltf, bin_chunk, anim, start, end):
    inputs = {}
    for sampler in anim["samplers"]:
        times = [v[0] for v in read_accessor(gltf, bin_chunk, sampler["input"])]
        keep = [i for i, t in enumerate(times) if start - 1e-4 <= t <= end + 1e-4]
        if len(keep) < 2:
            raise ValueError("%s: fewer than two keys in %.2f..%.2f" % (anim["name"], start, end))
        key = (sampler["input"], keep[0], keep[-1])
        if key not in inputs:
            shifted = [[times[i] - times[keep[0]]] for i in keep]
            inputs[key], bin_chunk = append_accessor(gltf, bin_chunk, shifted, "SCALAR")
        values = read_accessor(gltf, bin_chunk, sampler["output"])
        kind = gltf["accessors"][sampler["output"]]["type"]
        sampler["output"], bin_chunk = append_accessor(gltf, bin_chunk, [values[i] for i in keep], kind)
        sampler["input"] = inputs[key]
    print("  %s: trimmed to %.2f..%.2f s" % (anim["name"], start, end))
    return bin_chunk


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    path = argv[1]
    trims = {}
    rest = argv[2:]
    while rest:
        if rest[0] != "--trim" or len(rest) < 2:
            print(__doc__)
            return 2
        name, window = rest[1].split("=", 1)
        start, end = (float(x) for x in window.split(":", 1))
        if end <= start:
            raise ValueError("trim %s: end must be after start" % name)
        trims[name] = (start, end)
        rest = rest[2:]
    gltf, bin_chunk = read_glb(path)
    roots = root_joint_names(gltf)
    names = [str(a.get("name")) for a in gltf.get("animations", [])]
    missing = set(trims) - set(names)
    if missing:
        raise ValueError("no clip named %s" % sorted(missing))
    print(path)
    for anim in gltf.get("animations", []):
        bin_chunk = pin_root(gltf, bin_chunk, anim, roots)
        if anim["name"] in trims:
            bin_chunk = trim(gltf, bin_chunk, anim, *trims[anim["name"]])
    gltf["buffers"][0]["byteLength"] = len(bin_chunk)
    write_glb(path, gltf, bin_chunk)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except (ValueError, OSError, KeyError) as exc:
        print("creature_clips: ERROR %s" % exc)
        sys.exit(1)
