#!/usr/bin/env python3
"""Re-pose a grafted idle clip so a standing character looks alive.

Why this exists: the vendor's retarget clips graft cleanly onto the model
(tools/graft_animations.py), but the `idle` clip barely leaves the skeleton's
A-pose rest — arms stay within ~10 degrees of rest and the torso holds within
~3 degrees, so a standing pawn renders as a frozen A-pose. The `walk` clip
from the same rig is healthy: arms hang at the sides and swing properly.

Usage:
  python tools/fix_idle_pose.py <model.glb>

Per bone of the idle clip:
- Arm chain (mixamorig_{Left,Right}{Shoulder,Arm,ForeArm,Hand}): every key is
  re-anchored onto the walk clip's mean local orientation, keeping the idle
  clip's own small variation:
      q_new = (q_idle * q_idle_mean^-1) * q_walk_mean
  so the arms hang like they do mid-walk instead of sticking out at the rest
  A-pose. Fingers are untouched (their rest curl is fine).
- Torso (Hips, Spine, Spine1, Spine2, Neck, Head): each key's angular delta
  from the clip mean is rescaled by AMPLIFY so the breathing reads on screen.
- Legs and every other bone keep their idle keys unchanged (standing legs
  near rest is correct).

Only the idle clip's rotation output bytes are rewritten, in place and at the
same length; the JSON chunk is untouched. Exits non-zero on any inconsistency
so a pipeline mistake cannot pass silently.
"""

import json
import math
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'
FLOAT = 5126
AMPLIFY = 2.5  # torso sway multiplier

# Mixamo node names in the model GLB use the "mixamorig:" prefix; Godot's
# importer turns the colon into an underscore for the skeleton bone names.
BONE_PREFIX = "mixamorig:"
ARM_CHAIN = {f"{BONE_PREFIX}{side}{bone}"
             for side in ("Left", "Right")
             for bone in ("Shoulder", "Arm", "ForeArm", "Hand")}
TORSO = {f"{BONE_PREFIX}{bone}"
         for bone in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head")}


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
            raise ValueError("second chunk is BIN missing")
        bin_chunk = data[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path, gltf, bin_chunk):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + 8 + len(bin_padded)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", MAGIC, 2, total))
        f.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
        f.write(bin_padded)


# --- small quaternion helpers (x, y, z, w tuples) ---------------------------

def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def qconj(q):
    return (-q[0], -q[1], -q[2], q[3])


def qnorm(q):
    n = math.sqrt(sum(v * v for v in q))
    if n < 1e-12:
        raise ValueError("degenerate quaternion")
    return tuple(v / n for v in q)


def qdot(a, b):
    return sum(x * y for x, y in zip(a, b))


def qangle(a, b):
    d = min(1.0, abs(qdot(qnorm(a), qnorm(b))))
    return 2.0 * math.degrees(math.acos(d))


def qmean(quats):
    """Mean orientation of a clustered set: sign-aligned normalized sum."""
    if not quats:
        raise ValueError("no quaternions to average")
    ref = quats[0]
    acc = [0.0, 0.0, 0.0, 0.0]
    for q in quats:
        q = q if qdot(q, ref) >= 0.0 else tuple(-v for v in q)
        for i in range(4):
            acc[i] += q[i]
    return qnorm(acc)


def qscale_angle(q, factor):
    """Rescale a quaternion's rotation angle, keeping its axis."""
    x, y, z, w = qnorm(q)
    angle = 2.0 * math.acos(min(1.0, abs(w)))
    if angle < 1e-9 or angle > math.pi - 1e-9:
        return qnorm(q)
    s = math.sqrt(max(0.0, 1.0 - w * w))
    axis = (x / s, y / s, z / s)
    half = angle * factor * 0.5
    sin = math.sin(half)
    return qnorm((axis[0] * sin, axis[1] * sin, axis[2] * sin, math.cos(half)))


# --- accessor plumbing --------------------------------------------------------

def accessor_region(gltf, accessor_index):
    """(base, stride, count, comp_size) of an accessor's data inside BIN."""
    acc = gltf["accessors"][accessor_index]
    if acc.get("componentType") != FLOAT:
        raise ValueError("only float accessors are supported")
    if acc.get("type") != "VEC4":
        raise ValueError("only VEC4 rotation outputs are supported")
    view = gltf["bufferViews"][acc["bufferView"]]
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 0) or 16
    return base, stride, acc["count"], 16


def read_quats(gltf, bin_chunk, accessor_index):
    base, stride, count, _ = accessor_region(gltf, accessor_index)
    return [struct.unpack_from("<ffff", bin_chunk, base + i * stride)
            for i in range(count)]


def rotation_channels(gltf, anim):
    """{node_name: output_accessor_index} for the rotation channels."""
    nodes = gltf["nodes"]
    out = {}
    for ch in anim.get("channels", []):
        target = ch.get("target", {})
        if target.get("path") != "rotation" or target.get("node") is None:
            continue
        name = str(nodes[target["node"]].get("name", ""))
        if name in out and out[name] != anim["samplers"][ch["sampler"]]["output"]:
            raise ValueError(f"two rotation channels target {name!r}")
        out[name] = anim["samplers"][ch["sampler"]]["output"]
    return out


def rest_rotation(gltf, node_name):
    for node in gltf.get("nodes", []):
        if str(node.get("name", "")) == node_name:
            return tuple(node.get("rotation", [0.0, 0.0, 0.0, 1.0]))
    return None


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    path = argv[1]
    gltf, bin_chunk = read_glb(path)
    anims = {str(a.get("name", "")): a for a in gltf.get("animations", [])}
    if "idle" not in anims or "walk" not in anims:
        print(f"{path}: ERROR needs both 'idle' and 'walk' animations")
        return 1
    idle_ch = rotation_channels(gltf, anims["idle"])
    walk_ch = rotation_channels(gltf, anims["walk"])

    # Compute every rewrite once, then refuse overlapping byte ranges so an
    # unexpected packing cannot corrupt a neighbour's data.
    staged = []  # (bone, base, stride, new_keys)
    report = []
    for bone in sorted(idle_ch):
        if bone in ARM_CHAIN:
            kind = "arm"
        elif bone in TORSO:
            kind = "torso"
        else:
            continue  # legs, fingers and the rest keep their idle keys
        if kind == "arm" and bone not in walk_ch:
            report.append(f"{bone}: no walk channel, left as-is")
            continue
        out_acc = idle_ch[bone]
        base, stride, count, _ = accessor_region(gltf, out_acc)
        keys = read_quats(gltf, bin_chunk, out_acc)
        idle_mean = qmean(keys)
        if kind == "arm":
            walk_mean = qmean(read_quats(gltf, bin_chunk, walk_ch[bone]))
            new_keys = [qnorm(qmul(qmul(q, qconj(idle_mean)), walk_mean))
                        for q in keys]
        else:
            new_keys = [qnorm(qmul(qscale_angle(qmul(q, qconj(idle_mean)),
                                                AMPLIFY), idle_mean))
                        for q in keys]
        staged.append((bone, base, stride, new_keys))
        before_amp = sum(qangle(q, idle_mean) for q in keys) / len(keys)
        after_amp = sum(qangle(q, qmean(new_keys)) for q in new_keys) / len(new_keys)
        rest = rest_rotation(gltf, bone)
        if rest is not None:
            report.append(
                f"{bone}: mean vs rest {qangle(idle_mean, rest):5.1f} deg -> "
                f"{qangle(qmean(new_keys), rest):5.1f} deg, "
                f"sway {before_amp:.2f} -> {after_amp:.2f} deg")
        else:
            report.append(f"{bone}: sway {before_amp:.2f} -> {after_amp:.2f} deg")

    ranges = sorted((base, base + (len(keys) - 1) * stride + 16)
                    for _, base, stride, keys in staged)
    for (a0, a1), (b0, _b1) in zip(ranges, ranges[1:]):
        if a1 > b0:
            print(f"{path}: ERROR accessor bytes overlap at {a1} > {b0}")
            return 1

    # Same-length, in-place rewrite of each staged accessor's bytes.
    mutable = bytearray(bin_chunk)
    for _bone, base, stride, new_keys in staged:
        for i, q in enumerate(new_keys):
            struct.pack_into("<ffff", mutable, base + i * stride, *q)
    changed = bytes(mutable)
    if len(changed) != len(bin_chunk):
        print(f"{path}: ERROR binary length changed {len(bin_chunk)} -> {len(changed)}")
        return 1
    write_glb(path, gltf, changed)
    print(f"{path}: idle re-posed ({len(staged)} rotation tracks rewritten)")
    for line in report:
        print(f"  {line}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
