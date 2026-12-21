#!/usr/bin/env python3
"""Re-pose a grafted idle clip so a standing character reads as alive.

Why this exists: the vendor's retarget clips graft cleanly onto the model
(tools/graft_animations.py), but the `idle` clip barely leaves the skeleton's
A-pose rest — arms stay within ~10 degrees of rest and the torso holds within
~3 degrees — and its sway cycle is 15.3 s long, drifting about one degree per
second. So a standing pawn renders as a frozen A-pose even while the clip
plays. The `walk` clip from the same rig is healthy: arms hang at the sides
and swing properly.

Usage:
  python tools/fix_idle_pose.py <model.glb>

Per bone of the idle clip:
- Arm chain (mixamorig:{Left,Right}{Shoulder,Arm,ForeArm,Hand}): every key is
  re-anchored onto the walk clip's mean local orientation and the idle clip's
  own small variation is rescaled by ARM_AMP:
      q_new = scale(q_idle * q_idle_mean^-1, ARM_AMP) * q_walk_mean
  so the arms hang like they do mid-walk with a visible sway instead of
  sticking out at the rest A-pose. Fingers keep their idle keys.
- Torso (Hips, Spine, Spine1, Spine2, Neck, Head): each key's angular delta
  from the clip mean is rescaled by TORSO_AMP so the breathing reads on
  screen.
- Every idle input time is divided by TIME_SCALE, turning the 15.3 s sway
  cycle into a ~6 s one, applied uniformly across all tracks so legs, torso
  and arms stay in sync. The walk clip is untouched.

Only the idle clip's accessor bytes are rewritten, in place and at the same
length; the JSON chunk is untouched. Exits non-zero on any inconsistency so
a pipeline mistake cannot pass silently.
"""

import json
import math
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'
FLOAT = 5126
TORSO_AMP = 5.0  # torso sway multiplier
ARM_AMP = 4.5  # arm-chain sway multiplier
TIME_SCALE = 3.0  # divide every idle key time by this (15.3 s -> ~5.1 s)

# Mixamo node names in the model GLB use the "mixamorig:" prefix; Godot's
# importer turns the colon into an underscore for the skeleton bone names.
# Tripo's default 78-bone biped rig uses BoneRoot/Hip/L_Upperarm/R_Upperarm.
BONE_PREFIX = "mixamorig:"
ARM_CHAIN = (
    {f"{BONE_PREFIX}{side}{bone}"
     for side in ("Left", "Right")
     for bone in ("Shoulder", "Arm", "ForeArm", "Hand")}
    | {f"{side}_{bone}"
       for side in ("L", "R")
       for bone in ("Clavicle", "Upperarm", "Forearm", "Hand")}
)
TORSO = (
    {f"{BONE_PREFIX}{bone}"
     for bone in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head")}
    | {"Hip", "Pelvis", "Waist", "Spine01", "Spine02", "NeckTwist01", "NeckTwist02", "Head"}
)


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

def accessor_region(gltf, accessor_index, want_type="VEC4"):
    """(base, stride, count, comp_size) of an accessor's data inside BIN."""
    acc = gltf["accessors"][accessor_index]
    if acc.get("componentType") != FLOAT:
        raise ValueError("only float accessors are supported")
    if acc.get("type") != want_type:
        raise ValueError(f"only {want_type} accessors are supported here")
    view = gltf["bufferViews"][acc["bufferView"]]
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    comp = 16 if want_type == "VEC4" else 4
    stride = view.get("byteStride", 0) or comp
    return base, stride, acc["count"], comp


def read_quats(gltf, bin_chunk, accessor_index):
    base, stride, count, _ = accessor_region(gltf, accessor_index)
    return [struct.unpack_from("<ffff", bin_chunk, base + i * stride)
            for i in range(count)]


def channel_inputs(gltf, anim):
    """Distinct sampler input accessor indices of the animation."""
    inputs = {}
    for ch in anim.get("channels", []):
        acc = anim["samplers"][ch["sampler"]]["input"]
        inputs[acc] = True
    return sorted(inputs)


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
    # unexpected packing cannot corrupt a neighbour's data. Staged entries:
    # (label, base, stride, comp, values-as-flat-floats)
    staged = []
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
            new_keys = [qnorm(qmul(qscale_angle(qmul(q, qconj(idle_mean)), ARM_AMP),
                                    walk_mean))
                        for q in keys]
        else:
            new_keys = [qnorm(qmul(qscale_angle(qmul(q, qconj(idle_mean)),
                                                TORSO_AMP), idle_mean))
                        for q in keys]
        staged.append((bone, base, stride, 16, [v for q in new_keys for v in q]))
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

    # Compress the whole idle cycle: every input time divided by TIME_SCALE,
    # once per distinct sampler input so shared accessors are staged once.
    old_len = 0.0
    new_len = 0.0
    for in_acc in channel_inputs(gltf, anims["idle"]):
        base, stride, count, _ = accessor_region(gltf, in_acc, "SCALAR")
        times = [struct.unpack_from("<f", bin_chunk, base + i * stride)[0]
                 for i in range(count)]
        if not all(times[i] <= times[i + 1] for i in range(len(times) - 1)):
            raise ValueError("idle input times are not monotonic")
        new_times = [t / TIME_SCALE for t in times]
        old_len = max(old_len, times[-1])
        new_len = max(new_len, new_times[-1])
        staged.append((f"t#{in_acc}", base, stride, 4, new_times))

    ranges = sorted((base, base + (len(vals) // (comp // 4) - 1) * stride + comp)
                    for _, base, stride, comp, vals in staged)
    for (a0, a1), (b0, _b1) in zip(ranges, ranges[1:]):
        if a1 > b0:
            print(f"{path}: ERROR accessor bytes overlap at {a1} > {b0}")
            return 1

    # Same-length, in-place rewrite of each staged accessor's bytes.
    mutable = bytearray(bin_chunk)
    for _label, base, stride, comp, vals in staged:
        for i in range(len(vals) // (comp // 4)):
            struct.pack_into("<" + "f" * (comp // 4), mutable,
                             base + i * stride,
                             *vals[i * (comp // 4):(i + 1) * (comp // 4)])
    changed = bytes(mutable)
    if len(changed) != len(bin_chunk):
        print(f"{path}: ERROR binary length changed {len(bin_chunk)} -> {len(changed)}")
        return 1
    write_glb(path, gltf, changed)
    print(f"{path}: idle re-posed ({len(staged)} accessors rewritten, "
          f"cycle {old_len:.2f} s -> {new_len:.2f} s)")
    for line in report:
        print(f"  {line}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
