#!/usr/bin/env python3
"""Take cloth off the arm bones of a rigged class GLB.

Why this exists: the auto-rig paints skin weights by distance in the bind
pose, where the hands hang beside the hips. Tabards, skirts and cape tails
that hang near a hand get hand and forearm weight, so the cloth flies up
with the arms in every swing. This tool keeps arm weight only on vertices
that sit on the arm itself and hands the rest to the body.

Usage:
    python tools/fix_cloth_weights.py <in.glb> <out.glb>
        [--hand 0.03] [--forearm 0.065] [--arm 0.2]

Each radius is the distance from the bone, in model units (the body is 1
unit tall), inside which a vertex keeps its full weight on that part of
the arm. The weight fades to nothing at 1.5 times the radius. The upper
arm radius is wide on purpose: shoulder armor rides on that bone. Freed
weight goes to the vertex's other bones when they already carry a fifth
of it, and otherwise to the two nearest of the hips, spine and leg bones.
The fingers rest on the thighs in the bind pose, so thigh armor can also
carry finger weight inside those radii. A vertex with both hand and leg
weight on one side goes wholly to the side that carries more of it, and a
hand vertex whose mesh neighbours mostly follow the leg follows the leg
too, as does a hand island that touches the leg more than it is big.
Triangles still welding a hand vertex to a leg vertex are collapsed.
Otherwise a raised hand pulls a strip of thigh up with it.
Vertex and index data are rewritten in place; nothing else in the file
changes.
Prints how many vertices changed per arm part. Exits non-zero when
nothing changed.
"""

import json
import math
import struct
import sys

MAGIC = 0x46546C67
JSON_TYPE = 0x4E4F534A
BIN_TYPE = 0x004E4942
FMT = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
FADE = 1.5
OWN_SHARE = 0.2
BODY = [("Hips", "Spine"), ("Spine", "Spine1"), ("Spine1", "Spine2"), ("Spine2", "Neck"),
        ("LeftUpLeg", "LeftLeg"), ("LeftLeg", "LeftFoot"), ("RightUpLeg", "RightLeg"), ("RightLeg", "RightFoot")]


def read_glb(path):
    with open(path, "rb") as handle:
        data = handle.read()
    if len(data) < 20 or struct.unpack("<I", data[:4])[0] != MAGIC:
        raise ValueError("not a GLB file")
    json_len, json_type = struct.unpack("<II", data[12:20])
    if json_type != JSON_TYPE:
        raise ValueError("first chunk is not JSON")
    gltf = json.loads(data[20:20 + json_len])
    bin_off = 20 + json_len + ((4 - json_len % 4) % 4)
    bin_len, bin_type = struct.unpack("<II", data[bin_off:bin_off + 8])
    if bin_type != BIN_TYPE:
        raise ValueError("second chunk is not BIN")
    return gltf, bytearray(data[bin_off + 8:bin_off + 8 + bin_len])


def write_glb(path, gltf, bin_chunk):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bytes(bin_chunk) + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    with open(path, "wb") as handle:
        handle.write(struct.pack("<III", MAGIC, 2, 12 + 8 + len(json_bytes) + 8 + len(bin_padded)))
        handle.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        handle.write(json_bytes)
        handle.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
        handle.write(bin_padded)


class Column:
    """One vertex attribute, read and written where it lies."""

    def __init__(self, gltf, chunk, index):
        acc = gltf["accessors"][index]
        view = gltf["bufferViews"][acc["bufferView"]]
        self.chunk = chunk
        self.code, self.size = FMT[acc["componentType"]]
        self.width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
        self.start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        self.stride = view.get("byteStride") or self.size * self.width
        self.count = acc["count"]
        self.unit = {"B": 255.0, "H": 65535.0}.get(self.code) if acc.get("normalized") else None

    def get(self, row):
        values = struct.unpack_from("<%d%s" % (self.width, self.code), self.chunk, self.start + row * self.stride)
        return [v / self.unit for v in values] if self.unit else list(values)

    def put(self, row, values):
        if self.unit:
            values = [int(round(v * self.unit)) for v in values]
        struct.pack_into("<%d%s" % (self.width, self.code), self.chunk, self.start + row * self.stride, *values)


def bind_position(matrix):
    """Where a joint sits in the bind pose, from its inverse bind matrix."""
    rows = [[matrix[0], matrix[4], matrix[8]], [matrix[1], matrix[5], matrix[9]], [matrix[2], matrix[6], matrix[10]]]
    move = [matrix[12], matrix[13], matrix[14]]
    scale = rows[0][0] ** 2 + rows[1][0] ** 2 + rows[2][0] ** 2
    return [-(rows[0][k] * move[0] + rows[1][k] * move[1] + rows[2][k] * move[2]) / scale for k in range(3)]


def to_segment(point, start, end):
    along = [end[k] - start[k] for k in range(3)]
    span = sum(v * v for v in along)
    at = 0.0 if span == 0.0 else max(0.0, min(1.0, sum((point[k] - start[k]) * along[k] for k in range(3)) / span))
    return math.dist(point, [start[k] + along[k] * at for k in range(3)])


def limb_of(name):
    """("Left", "hand") for a hand, finger or forearm joint, ("Left", "leg") for a thigh or shin."""
    for side in ("Left", "Right"):
        if name.startswith(side + "Hand") or name == side + "ForeArm":
            return side, "hand"
        if name in (side + "UpLeg", side + "Leg"):
            return side, "leg"
    return None


def split_hand_leg(gltf, chunk, prim, names, joints, weights):
    """Give each vertex one owner between a hand and the leg it rests on."""
    shares = []
    for row in range(joints.count):
        share = {}
        for joint, weight in zip(joints.get(row), weights.get(row)):
            if weight > 0.0:
                share[names[joint]] = share.get(names[joint], 0.0) + weight
        shares.append(share)

    def limb_total(share, side, limb):
        return sum(v for n, v in share.items() if limb_of(n) == (side, limb))

    def owner(share):
        for side in ("Left", "Right"):
            for limb in ("hand", "leg"):
                if limb_total(share, side, limb) > 0.5 * sum(share.values()):
                    return side, limb
        return None

    def move(share, side, from_limb, to_limb, template=None):
        source = template or share
        targets = {n: v for n, v in source.items() if limb_of(n) == (side, to_limb) and v > 0.0}
        freed = limb_total(share, side, from_limb)
        if not targets or freed <= 0.0:
            return False
        for name in list(share):
            if limb_of(name) == (side, from_limb):
                del share[name]
        grow = sum(targets.values())
        for name, value in targets.items():
            share[name] = share.get(name, 0.0) + freed * value / grow
        return True

    dirty = set()
    for row, share in enumerate(shares):
        for side in ("Left", "Right"):
            hand, leg = limb_total(share, side, "hand"), limb_total(share, side, "leg")
            if hand > 0.0 and leg > 0.0:
                if move(share, side, "hand", "leg") if leg >= hand else move(share, side, "leg", "hand"):
                    dirty.add(row)

    index = Column(gltf, chunk, prim["indices"])
    near = [set() for _ in shares]
    for tri in range(0, index.count - 2, 3):
        corner = [index.get(tri + k)[0] for k in range(3)]
        for a in corner:
            near[a].update(c for c in corner if c != a)
    for _ in range(4):
        owners = [owner(share) for share in shares]
        flipped = 0
        for row, share in enumerate(shares):
            mine = owners[row]
            if mine is None or mine[1] != "hand":
                continue
            legs = [n for n in near[row] if owners[n] == (mine[0], "leg")]
            known = [n for n in near[row] if owners[n] is not None]
            if known and len(legs) * 2 > len(known):
                template = {}
                for n in legs:
                    for name, value in shares[n].items():
                        template[name] = template.get(name, 0.0) + value
                if move(share, mine[0], "hand", "leg", template):
                    dirty.add(row)
                    flipped += 1
        if flipped == 0:
            break

    owners = [owner(share) for share in shares]
    seen = set()
    for start in range(len(shares)):
        mine = owners[start]
        if start in seen or mine is None or mine[1] != "hand":
            continue
        island, stack = [], [start]
        seen.add(start)
        while stack:
            row = stack.pop()
            island.append(row)
            for n in near[row]:
                if n not in seen and owners[n] == mine:
                    seen.add(n)
                    stack.append(n)
        links = [n for row in island for n in near[row] if owners[n] == (mine[0], "leg")]
        if len(links) * 2 < len(island):
            continue
        template = {}
        for n in links:
            for name, value in shares[n].items():
                template[name] = template.get(name, 0.0) + value
        for row in island:
            if move(shares[row], mine[0], "hand", "leg", template):
                dirty.add(row)

    owners = [owner(share) for share in shares]
    for row, share in enumerate(shares):
        if owners[row] is None and share.get("Hips", 0.0) > 0.5 * sum(share.values()):
            owners[row] = "hips"
    for tri in range(0, index.count - 2, 3):
        corner = [index.get(tri + k)[0] for k in range(3)]
        limbs = {owners[c] for c in corner} - {None}
        if any((side, "hand") in limbs and ((side, "leg") in limbs or "hips" in limbs) for side in ("Left", "Right")):
            for k in range(3):
                index.put(tri + k, [corner[0]])

    counts = {}
    slot = {name: i for i, name in enumerate(names)}
    for row in dirty:
        best = sorted(((v, n) for n, v in shares[row].items() if v > 0.0), reverse=True)[:4]
        scale = sum(v for v, _ in best)
        joints.put(row, [slot[n] for _, n in best] + [0] * (4 - len(best)))
        weights.put(row, [v / scale for v, _ in best] + [0.0] * (4 - len(best)))
        side = next((limb_of(n)[0] for _, n in best if limb_of(n)), "Right")
        counts[side] = counts.get(side, 0) + 1
    return counts


def main(argv):
    radius = {"hand": 0.03, "forearm": 0.065, "arm": 0.2}
    paths = []
    args = argv[1:]
    while args:
        arg = args.pop(0)
        if arg.startswith("--") and arg[2:] in radius and args:
            radius[arg[2:]] = float(args.pop(0))
        elif arg.startswith("--"):
            raise ValueError("unknown flag %s" % arg)
        else:
            paths.append(arg)
    if len(paths) != 2:
        print(__doc__)
        return 2
    gltf, chunk = read_glb(paths[0])
    skin = gltf["skins"][0]
    names = [str(gltf["nodes"][n].get("name", "")).split(":")[-1] for n in skin["joints"]]
    slot = {name: i for i, name in enumerate(names)}
    inverse = Column(gltf, chunk, skin["inverseBindMatrices"])
    rest = {name: bind_position(inverse.get(i)) for i, name in enumerate(names)}
    parent = {}
    for node in gltf["nodes"]:
        for child in node.get("children", []):
            parent[str(gltf["nodes"][child].get("name", "")).split(":")[-1]] = str(node.get("name", "")).split(":")[-1]

    # Which part of which arm a joint belongs to, and that part's bones.
    part_of = {}
    segments = {}
    for side in ("Left", "Right"):
        for name in names:
            if name == side + "Arm":
                part_of[name] = (side, "arm")
                segments.setdefault((side, "arm"), []).append((rest[name], rest[side + "ForeArm"]))
            elif name == side + "ForeArm":
                part_of[name] = (side, "forearm")
                segments.setdefault((side, "forearm"), []).append((rest[name], rest[side + "Hand"]))
            elif name.startswith(side + "Hand"):
                part_of[name] = (side, "hand")
                if name != side + "Hand":
                    segments.setdefault((side, "hand"), []).append((rest[parent[name]], rest[name]))
    body = [(start, rest[start], rest[end]) for start, end in BODY if start in rest and end in rest]

    changed = {}
    total = 0
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            attrs = prim["attributes"]
            if "JOINTS_0" not in attrs:
                continue
            pos = Column(gltf, chunk, attrs["POSITION"])
            joints = Column(gltf, chunk, attrs["JOINTS_0"])
            weights = Column(gltf, chunk, attrs["WEIGHTS_0"])
            for row in range(pos.count):
                point = pos.get(row)
                share = {}
                for joint, weight in zip(joints.get(row), weights.get(row)):
                    if weight > 0.0:
                        share[names[joint]] = share.get(names[joint], 0.0) + weight
                freed = 0.0
                touched = set()
                reach = {}
                for name in list(share):
                    part = part_of.get(name)
                    if part is None or part not in segments:
                        continue
                    if part not in reach:
                        reach[part] = min(to_segment(point, a, b) for a, b in segments[part])
                    limit = radius[part[1]]
                    keep = max(0.0, min(1.0, (limit * FADE - reach[part]) / (limit * (FADE - 1.0))))
                    if keep < 1.0:
                        freed += share[name] * (1.0 - keep)
                        share[name] *= keep
                        touched.add(part)
                if freed < 0.004:
                    continue
                own = {n: v for n, v in share.items() if n not in part_of and v > 0.0}
                if sum(own.values()) >= OWN_SHARE * sum(share.values()) and own:
                    grow = freed / sum(own.values())
                    for name in own:
                        share[name] += own[name] * grow
                else:
                    near = sorted((max(to_segment(point, a, b), 0.005), name) for name, a, b in body)[:2]
                    pull = [1.0 / (d * d) for d, _ in near]
                    for (_, name), amount in zip(near, pull):
                        share[name] = share.get(name, 0.0) + freed * amount / sum(pull)
                best = sorted(((v, n) for n, v in share.items() if v > 0.0), reverse=True)[:4]
                scale = sum(v for v, _ in best)
                out_joints = [slot[n] for _, n in best] + [0] * (4 - len(best))
                out_weights = [v / scale for v, _ in best] + [0.0] * (4 - len(best))
                joints.put(row, out_joints)
                weights.put(row, out_weights)
                total += 1
                for part in touched:
                    changed[part] = changed.get(part, 0) + 1
            if "indices" in prim:
                for side, count in split_hand_leg(gltf, chunk, prim, names, joints, weights).items():
                    changed[(side, "hand on leg")] = count
                    total += count
    for part in sorted(changed):
        print("%s: %s %s: %d vertices handed to the body" % (paths[1], part[0].lower(), part[1], changed[part]))
    if total == 0:
        print("%s: no cloth on the arm bones, nothing changed" % paths[0])
        return 1
    write_glb(paths[1], gltf, chunk)
    print("%s: %d vertices changed" % (paths[1], total))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except (ValueError, OSError, KeyError) as exc:
        print("fix_cloth_weights: ERROR %s" % exc)
        sys.exit(1)
