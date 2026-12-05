#!/usr/bin/env python3
"""Put a weapon model into grip space so the pawn can hang it on a bone.

Why this exists: the class bodies no longer carry their weapons inside the
skinned mesh (the rig bent and shrank a fused blade). Each weapon is its own
static GLB that scripts/class_gear.gd attaches to a hand or forearm bone.
The generator returns a weapon in whatever pose and size it likes, so this
tool finds the weapon's own axes and rewrites the vertices into one fixed
frame, in body units (the class bodies stand 1 unit tall):

  sword   origin = middle of the handle, +Y = toward the tip,
          X = across the blade (the cutting edges), Z = the flat faces
  shield  origin = middle of the back face, +Z = out of the front face,
          +Y = toward the wide top edge
  bow     origin = the middle of the handle, +Y = the arrow line (the way
          the arrow flies, from the string through the belly), X = the
          limb span, Z = the thickness normal of the bow's plane
  staff   origin = the grip point on the shaft (grip-at counts from the
          butt), +Y = toward the head end, X and Z = across the shaft

Usage:
  python tools/prep_weapon.py <in.glb> <out.glb> --kind sword --length 0.62
  python tools/prep_weapon.py <in.glb> <out.glb> --kind shield --length 0.36
  python tools/prep_weapon.py <in.glb> <out.glb> --kind bow --length 0.62
  python tools/prep_weapon.py <in.glb> <out.glb> --kind staff --length 1.1 --grip-at 0.65
      [--grip-at 0.5] [--flip-tip] [--flip-face] [--keep-half]

`--length` is the full length along +Y after scaling. `--grip-at` moves the
sword's origin along the handle, 0 at the pommel and 1 at the guard, so a
two-handed sword can put the leading hand near the guard. `--flip-tip` swaps
which end is the tip (or the shield's top), `--flip-face` swaps the front
and back when the guess is wrong; check the printed facts and a picture.
`--keep-half` drops the vertices on one side of the wide axis before the
frame is built, so a mesh that came back as two copies fused side by side
keeps a single copy. Triangles that cross the cut are dropped.

Only POSITION, NORMAL and TANGENT bytes are rewritten, in place; textures
and indices are untouched. Every mesh node must sit at the scene root with
its own transform, which is baked into the vertices and then cleared.
Exits non-zero on anything it does not understand.
"""

import json
import math
import struct
import sys

MAGIC = 0x46546C67
JSON_TYPE = 0x4E4F534A
BIN_TYPE = 0x004E4942
FLOAT = 5126
SLICES = 96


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


# --- small vector helpers ----------------------------------------------------

def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    length = math.sqrt(dot(a, a))
    if length < 1e-12:
        raise ValueError("degenerate axis")
    return mul(a, 1.0 / length)


def mat_vec(m, v):
    return (dot(m[0], v), dot(m[1], v), dot(m[2], v))


def principal_axes(points):
    """Three orthonormal axes of the point cloud, largest spread first."""
    n = float(len(points))
    center = (sum(p[0] for p in points) / n, sum(p[1] for p in points) / n, sum(p[2] for p in points) / n)
    cov = [[0.0] * 3 for _ in range(3)]
    for p in points:
        d = sub(p, center)
        for i in range(3):
            for j in range(3):
                cov[i][j] += d[i] * d[j]
    axes = []
    for _ in range(2):
        v = unit((1.0, 0.7, 0.3))
        for _ in range(200):
            w = mat_vec(cov, v)
            for done in axes:
                w = sub(w, mul(done, dot(w, done)))
            v = unit(w)
        axes.append(v)
    axes.append(unit(cross(axes[0], axes[1])))
    return center, axes


# --- node and accessor plumbing ----------------------------------------------

def node_matrix(node):
    """Row-major 3x4 of a root node's own transform."""
    if "matrix" in node:
        m = node["matrix"]
        return [[m[0], m[4], m[8], m[12]], [m[1], m[5], m[9], m[13]], [m[2], m[6], m[10], m[14]]]
    x, y, z, w = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
    sx, sy, sz = node.get("scale", [1.0, 1.0, 1.0])
    tx, ty, tz = node.get("translation", [0.0, 0.0, 0.0])
    rot = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    return [[rot[r][0] * sx, rot[r][1] * sy, rot[r][2] * sz, (tx, ty, tz)[r]] for r in range(3)]


def region(gltf, index, kind):
    acc = gltf["accessors"][index]
    if acc.get("componentType") != FLOAT or acc.get("type") != kind:
        raise ValueError("accessor %d is not float %s (dequantize the file first)" % (index, kind))
    view = gltf["bufferViews"][acc["bufferView"]]
    comp = {"VEC3": 3, "VEC4": 4}[kind]
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return acc, base, view.get("byteStride", 0) or comp * 4, comp


def keep_half(gltf, bin_chunk):
    """Keep the vertices on one side of the wide axis.

    A generator sometimes returns two copies of a weapon fused side by side.
    The wide axis is that split. Vertices on the negative side go, and so
    does any triangle that crosses the cut. One mesh, one primitive, with
    POSITION, NORMAL and TEXCOORD_0 interleaved in one buffer view.
    """
    mesh = gltf["meshes"][0]
    if len(gltf["meshes"]) != 1 or len(mesh["primitives"]) != 1:
        raise ValueError("keep-half needs one mesh and one primitive")
    prim = mesh["primitives"][0]
    attrs = prim["attributes"]
    for name in ("POSITION", "NORMAL", "TEXCOORD_0"):
        if name not in attrs:
            raise ValueError("keep-half needs %s" % name)
    pos = gltf["accessors"][attrs["POSITION"]]
    view = gltf["bufferViews"][pos["bufferView"]]
    stride = view.get("byteStride", 0) or 12
    if pos.get("componentType") != FLOAT or pos.get("type") != "VEC3":
        raise ValueError("keep-half needs float positions")
    if int(pos.get("byteOffset", 0)) != 0:
        raise ValueError("keep-half needs positions at the start of the stride")
    base = view.get("byteOffset", 0)
    count = pos["count"]
    points = []
    for i in range(count):
        points.append(struct.unpack_from("<3f", bin_chunk, base + i * stride))
    center, axes = principal_axes(points)
    wide = axes[1]
    remap = [-1] * count
    kept = []
    for i, point in enumerate(points):
        if dot(sub(point, center), wide) > 0.0:
            remap[i] = len(kept)
            kept.append(i)
    if len(kept) < count // 5 or len(kept) > count * 4 // 5:
        raise ValueError("keep-half kept %d of %d vertices; the split is not a half" % (len(kept), count))
    idx_acc = gltf["accessors"][prim["indices"]]
    idx_view = gltf["bufferViews"][idx_acc["bufferView"]]
    comp = idx_acc["componentType"]
    if comp == 5123:
        fmt, size = "<H", 2
    elif comp == 5125:
        fmt, size = "<I", 4
    else:
        raise ValueError("keep-half does not understand index type %s" % comp)
    ibase = idx_view.get("byteOffset", 0) + idx_acc.get("byteOffset", 0)
    new_idx = []
    for t in range(0, idx_acc["count"], 3):
        tri = [struct.unpack_from(fmt, bin_chunk, ibase + (t + k) * size)[0] for k in range(3)]
        if all(remap[v] >= 0 for v in tri):
            new_idx.extend(remap[v] for v in tri)
    if len(new_idx) < 30:
        raise ValueError("keep-half left %d indices" % len(new_idx))
    vert_bytes = bytearray()
    for i in kept:
        vert_bytes += bin_chunk[base + i * stride:base + (i + 1) * stride]
    idx_bytes = bytearray()
    for v in new_idx:
        idx_bytes += struct.pack(fmt, v)
    geom_end = base + view["byteLength"]
    if idx_view.get("byteOffset", 0) < geom_end:
        geom_end = max(geom_end, idx_view["byteOffset"] + idx_view["byteLength"])
    # The image bytes sit after the geometry. Keep them, and point every
    # other view at its new offset.
    tail = bytes(bin_chunk[geom_end:])
    pad = (4 - len(vert_bytes) % 4) % 4
    new_bin = bytearray(vert_bytes) + b"\x00" * pad + idx_bytes
    idx_off = len(vert_bytes) + pad
    new_bin += b"\x00" * ((4 - len(new_bin) % 4) % 4)
    tail_off = len(new_bin)
    new_bin += tail
    for i, other in enumerate(gltf["bufferViews"]):
        if i == pos["bufferView"]:
            other["byteOffset"] = 0
            other["byteLength"] = len(vert_bytes)
        elif i == idx_acc["bufferView"]:
            other["byteOffset"] = idx_off
            other["byteLength"] = len(idx_bytes)
        else:
            other["byteOffset"] = other.get("byteOffset", 0) - geom_end + tail_off
    for name in ("POSITION", "NORMAL", "TEXCOORD_0"):
        gltf["accessors"][attrs[name]]["count"] = len(kept)
    idx_acc["count"] = len(new_idx)
    pos.pop("min", None)
    pos.pop("max", None)
    print("prep_weapon: keep-half kept %d of %d vertices, %d triangles" % (len(kept), count, len(new_idx) // 3))
    return gltf, new_bin


def main(argv):
    flags = [a for a in argv[1:] if a.startswith("--")]
    files = []
    kind = ""
    length = 0.0
    grip_at = 0.5
    skip = False
    args = argv[1:]
    for i, arg in enumerate(args):
        if skip:
            skip = False
            continue
        if arg == "--kind":
            kind = args[i + 1]
            skip = True
        elif arg == "--length":
            length = float(args[i + 1])
            skip = True
        elif arg == "--grip-at":
            grip_at = float(args[i + 1])
            skip = True
        elif not arg.startswith("--"):
            files.append(arg)
    if len(files) != 2 or kind not in ("sword", "shield", "bow", "staff") or length <= 0.0:
        print(__doc__)
        return 2
    gltf, bin_chunk = read_glb(files[0])
    if "--keep-half" in flags:
        gltf, bin_chunk = keep_half(gltf, bin_chunk)
    scene = gltf["scenes"][gltf.get("scene", 0)]
    parents = {}
    for idx, node in enumerate(gltf["nodes"]):
        for child in node.get("children", []):
            parents[child] = idx
    jobs = []  # (accessor index, kind, node matrix)
    seen = set()
    for idx, node in enumerate(gltf["nodes"]):
        if "mesh" not in node:
            continue
        chain = [idx]
        while chain[-1] in parents:
            chain.append(parents[chain[-1]])
        if chain[-1] not in scene["nodes"]:
            continue
        matrix = [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0]]
        for link in chain:
            m = node_matrix(gltf["nodes"][link])
            matrix = [[sum(m[r][k] * matrix[k][c] for k in range(3)) + (m[r][3] if c == 3 else 0.0)
                       for c in range(4)] for r in range(3)]
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            for name, vec in (("POSITION", "VEC3"), ("NORMAL", "VEC3"), ("TANGENT", "VEC4")):
                index = prim["attributes"].get(name)
                if index is None:
                    continue
                if index in seen:
                    raise ValueError("an accessor is shared between primitives")
                seen.add(index)
                jobs.append((index, name, vec, matrix))
    if not any(job[1] == "POSITION" for job in jobs):
        raise ValueError("no mesh positions found")

    # World-space points of the whole weapon.
    points = []
    for index, name, vec, matrix in jobs:
        if name != "POSITION":
            continue
        acc, base, stride, _ = region(gltf, index, vec)
        for i in range(acc["count"]):
            p = struct.unpack_from("<3f", bin_chunk, base + i * stride)
            points.append(tuple(dot(matrix[r][:3], p) + matrix[r][3] for r in range(3)))

    center, axes = principal_axes(points)
    long_axis, wide_axis, thin_axis = axes
    along = [dot(sub(p, center), long_axis) for p in points]
    lo, hi = min(along), max(along)
    span = hi - lo
    step = span / SLICES
    width = [0.0] * SLICES   # half extent across the blade
    radius = [0.0] * SLICES  # farthest point from the long axis
    for p, s in zip(points, along):
        k = min(SLICES - 1, int((s - lo) / step))
        d = sub(p, center)
        w = abs(dot(d, wide_axis))
        t = abs(dot(d, thin_axis))
        width[k] = max(width[k], w)
        radius[k] = max(radius[k], math.sqrt(w * w + t * t))

    facts = {}
    if kind == "sword":
        # The cross-guard is the widest slice in the outer thirds of the
        # sword; the handle lies between it and the nearer end.
        third = SLICES // 3
        low_guard = max(range(third), key=lambda k: width[k])
        high_guard = max(range(SLICES - third, SLICES), key=lambda k: width[k])
        # A tip tapers to nothing; the pommel end stays thick. The handle
        # end is the one whose last slices are thicker.
        low_end = sum(radius[:3]) / 3.0
        high_end = sum(radius[-3:]) / 3.0
        handle_low = low_end > high_end
        if "--flip-tip" in flags:
            handle_low = not handle_low
        if handle_low:
            guard = low_guard
            run = list(range(0, guard))
        else:
            guard = high_guard
            run = list(range(guard + 1, SLICES))
        if len(run) < 3:
            raise ValueError("no handle found next to the guard")
        # The handle is the longest stretch of even thickness between the
        # guard and the end. A pommel bulges and may end in a spike, so
        # "the thinnest slices" would pick the spike instead.
        grip = []
        for first in run:
            low = high = radius[first]
            last = first
            for k in range(first + 1, run[-1] + 1):
                low = min(low, radius[k])
                high = max(high, radius[k])
                if high > low * 1.35:
                    break
                last = k
            if last - first + 1 > len(grip):
                grip = list(range(first, last + 1))
        if len(grip) < 3:
            raise ValueError("no handle found next to the guard")
        thin = sum(radius[k] for k in grip) / len(grip)
        # Along the handle: 0 at the pommel end, 1 at the guard end.
        pommel_edge = lo + (min(grip) if handle_low else max(grip) + 1) * step
        guard_edge = lo + (max(grip) + 1 if handle_low else min(grip)) * step
        grip_mid = pommel_edge + (guard_edge - pommel_edge) * grip_at
        up = long_axis if handle_low else mul(long_axis, -1.0)
        grip_points = [p for p, s in zip(points, along) if min(SLICES - 1, int((s - lo) / step)) in grip]
        gx = sum(dot(sub(p, center), wide_axis) for p in grip_points) / len(grip_points)
        gz = sum(dot(sub(p, center), thin_axis) for p in grip_points) / len(grip_points)
        origin = add(center, add(mul(long_axis, grip_mid), add(mul(wide_axis, gx), mul(thin_axis, gz))))
        x_axis = wide_axis
        y_axis = up
        z_axis = unit(cross(x_axis, y_axis))
        if "--flip-face" in flags:
            x_axis = mul(x_axis, -1.0)
            z_axis = mul(z_axis, -1.0)
        scale = length / span
        tip = (hi - grip_mid) if handle_low else (grip_mid - lo)
        facts = {
            "source_length": span,
            "length": span * scale,
            "grip_to_tip": tip * scale,
            "grip_to_pommel": (span - tip) * scale,
            "handle_length": len(grip) * step * scale,
            "handle_radius": thin * scale,
            "guard_half_width": width[guard] * scale,
            "blade_half_width": sorted(width)[SLICES // 2] * scale,
        }
    elif kind == "staff":
        # Staff: one uniform shaft with an ornate head on one end. The
        # head end is the outer quarter with the thicker slices; the
        # origin is the grip point at grip_at of the length up from the
        # butt, on the shaft's centerline there.
        quarter = SLICES // 4
        low_head = sum(radius[:quarter]) / quarter
        high_head = sum(radius[-quarter:]) / quarter
        head_high = high_head >= low_head
        if "--flip-tip" in flags:
            head_high = not head_high
        up = long_axis if head_high else mul(long_axis, -1.0)
        x_axis = wide_axis
        y_axis = up
        z_axis = unit(cross(x_axis, y_axis))
        if "--flip-face" in flags:
            x_axis = mul(x_axis, -1.0)
            z_axis = mul(z_axis, -1.0)
        # Centerline at the grip slice: mean of the thin points there.
        # The along values are already center-relative, so the origin's
        # long-axis offset is the slice position itself.
        grip_slice = min(SLICES - 1, int((grip_at - 0.5) * SLICES + SLICES / 2))
        band = [p for p, s_ in zip(points, along)
                if abs(s_ - (lo + (grip_slice + 0.5) * step)) <= step]
        if not band:
            band = points
        gx = sum(dot(sub(p, center), wide_axis) for p in band) / len(band)
        gz = sum(dot(sub(p, center), thin_axis) for p in band) / len(band)
        origin = add(center, add(mul(long_axis, lo + (grip_slice + 0.5) * step),
                                 add(mul(wide_axis, gx), mul(thin_axis, gz))))
        scale = length / span
        to_head = (hi - (lo + (grip_slice + 0.5) * step)) if head_high else ((lo + (grip_slice + 0.5) * step) - lo)
        facts = {
            "source_length": span,
            "length": span * scale,
            "grip_to_tip": to_head * scale,
            "grip_to_pommel": (span - to_head) * scale,
            "shaft_radius": min(radius[quarter:SLICES - quarter]) * scale,
            "head_radius": max(radius) * scale,
        }
    elif kind == "bow":
        # Bow: the long axis is the limb span, the wide axis is the arrow
        # line (the limbs curve along it), the thin axis is the plane
        # normal. The string runs tip to tip on one side; the handle sits
        # on the other, so the arrow points from the tips' chord toward
        # the handle.
        mid = SLICES // 2
        band = max(3, SLICES // 8)
        handle = min(range(mid - band, mid + band + 1), key=lambda k: radius[k])
        grip = [handle]
        tip_slices = list(range(4)) + list(range(SLICES - 4, SLICES))
        w_tip = sum(width[k] for k in tip_slices) / len(tip_slices)
        w_handle = width[handle]
        # width[k] is a half extent around the center; the bow plane
        # curves toward the belly, so the middle slices reach farther on
        # the belly side. Compare signed offsets instead: recompute the
        # mean offset along the wide axis per slice.
        signed = [0.0] * SLICES
        counts = [0] * SLICES
        for p, s_ in zip(points, along):
            k = min(SLICES - 1, int((s_ - lo) / step))
            d = sub(p, center)
            signed[k] += dot(d, wide_axis)
            counts[k] += 1
        off_tip = sum(signed[k] / counts[k] for k in tip_slices) / len(tip_slices)
        off_handle = signed[handle] / counts[handle]
        up = wide_axis if off_handle > off_tip else mul(wide_axis, -1.0)
        if "--flip-tip" in flags:
            up = mul(up, -1.0)
        x_axis = long_axis
        y_axis = up
        z_axis = unit(cross(x_axis, y_axis))
        if "--flip-face" in flags:
            x_axis = mul(x_axis, -1.0)
            z_axis = mul(z_axis, -1.0)
        grip_points = [p for p, s_ in zip(points, along) if min(SLICES - 1, int((s_ - lo) / step)) == handle]
        gx = sum(dot(sub(p, center), wide_axis) for p in grip_points) / len(grip_points)
        gz = sum(dot(sub(p, center), thin_axis) for p in grip_points) / len(grip_points)
        gl = sum(dot(sub(p, center), long_axis) for p in grip_points) / len(grip_points)
        origin = add(center, add(mul(long_axis, gl), add(mul(wide_axis, gx), mul(thin_axis, gz))))
        scale = length / span
        facts = {
            "source_length": span,
            "length": span * scale,
            "brace": abs(off_handle - off_tip) * scale,
            "handle_radius": radius[handle] * scale,
            "half_span": max(width) * scale,
        }
    else:
        # Shield: thin axis is the face normal, long axis runs top to point.
        top_low = sum(width[:SLICES // 4]) > sum(width[-(SLICES // 4):])
        if "--flip-tip" in flags:
            top_low = not top_low
        up = mul(long_axis, -1.0) if top_low else long_axis
        # The face bulges toward the front: the middle of the shield sits
        # in front of its rim.
        rim = sorted(range(len(points)),
                     key=lambda i: -(dot(sub(points[i], center), wide_axis) ** 2 + (along[i] / span * 0.5) ** 2))
        rim = rim[:max(8, len(points) // 10)]
        rim_depth = sum(dot(sub(points[i], center), thin_axis) for i in rim) / len(rim)
        front = thin_axis if rim_depth < 0.0 else mul(thin_axis, -1.0)
        if "--flip-face" in flags:
            front = mul(front, -1.0)
        depth = [dot(sub(p, center), front) for p in points]
        back = min(depth)
        y_axis = up
        z_axis = front
        x_axis = unit(cross(y_axis, z_axis))
        mid = (lo + hi) * 0.5
        origin = add(center, add(mul(long_axis, mid), mul(front, back)))
        scale = length / span
        facts = {
            "source_length": span,
            "length": span * scale,
            "width": 2.0 * max(width) * scale,
            "depth": (max(depth) - back) * scale,
        }

    # One matrix for points (rotate into the frame, then scale) and one for
    # directions (rotate only).
    frame = (x_axis, y_axis, z_axis)
    for index, name, vec, matrix in jobs:
        acc, base, stride, comp = region(gltf, index, vec)
        lows = [1e30] * 3
        highs = [-1e30] * 3
        for i in range(acc["count"]):
            at = base + i * stride
            raw = struct.unpack_from("<%df" % comp, bin_chunk, at)
            world = tuple(dot(matrix[r][:3], raw[:3]) + (matrix[r][3] if name == "POSITION" else 0.0)
                          for r in range(3))
            if name == "POSITION":
                d = sub(world, origin)
                out = tuple(dot(d, axis) * scale for axis in frame)
                for k in range(3):
                    lows[k] = min(lows[k], out[k])
                    highs[k] = max(highs[k], out[k])
            else:
                out = unit(tuple(dot(world, axis) for axis in frame)) if dot(world, world) > 1e-20 else (0.0, 1.0, 0.0)
            struct.pack_into("<3f", bin_chunk, at, *out)
        if name == "POSITION":
            acc["min"] = lows
            acc["max"] = highs
    for node in gltf["nodes"]:
        for key in ("matrix", "rotation", "scale", "translation"):
            node.pop(key, None)
    write_glb(files[1], gltf, bin_chunk)
    print("%s: %s in grip space, %d vertices" % (files[1], kind, len(points)))
    for key, value in facts.items():
        print("  %s %.3f" % (key, value))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except (ValueError, OSError, KeyError, IndexError) as exc:
        print("prep_weapon: ERROR %s" % exc)
        sys.exit(1)
