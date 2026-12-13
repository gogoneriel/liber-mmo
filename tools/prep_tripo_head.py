#!/usr/bin/env python3
"""Normalize a Tripo 3D head+hair GLB with cranium-based proportions, tapered
anatomical neck, white-collar elimination, and baked RGBA region masks.

Outputs a canonical CharacterHead-ready GLB under assets/characters/heads/:
  - Prunes stray disconnected clusters.
  - Bakes node transforms, aligns face to +Z, upright +Y, centers X=0.
  - Measures anatomical cranium landmarks (iris eye-line, chin, facial cheek
    width) from PBR albedo + 3D geometry so every head shares uniform heroic
    cranium height (~0.112 rig units) regardless of tall hair or bust length.
  - Smoothly tapers flared lower-bust / trapezius / shirt-collar vertices
    below the jaw into a clean anatomical neck column that seats seamlessly
    inside every class's PBR armor neckline with zero fake procedural gorget.
  - Bakes per-vertex COLOR_0:
      R = skin mask, G = hair mask, B = orbital eye zone,
      A = 1.0 on face/hair, ramping toward 0.0 on the lower neck collar zone
          so CharacterHead's shader eliminates any baked white mannequin/shirt
          rim and blends smooth shadowed anatomical neck skin.

Usage:
    python3 tools/prep_tripo_head.py <input.glb> <output.glb> [--yaw DEG] [--gender male|female] [--bearded]
"""

import argparse
import colorsys
import io
import json
import math
import os
import struct

from PIL import Image

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A
BIN_TYPE = 0x004E4942
IDXFMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
COMP_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 20 or struct.unpack("<I", data[:4])[0] != MAGIC:
        raise ValueError(f"not a GLB file: {path}")
    json_len, json_type = struct.unpack("<II", data[12:20])
    if json_type != JSON_TYPE:
        raise ValueError("first chunk is not JSON")
    gltf = json.loads(data[20 : 20 + json_len])
    bin_off = 20 + json_len + ((4 - json_len % 4) % 4)
    bin_chunk = b""
    if bin_off + 8 <= len(data):
        bin_len, bin_type = struct.unpack("<II", data[bin_off : bin_off + 8])
        if bin_type != BIN_TYPE:
            raise ValueError("second chunk is not BIN")
        bin_chunk = data[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path, gltf, bin_chunk):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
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


def accessor_unpack(gltf, bin_chunk, acc_idx):
    acc = gltf["accessors"][acc_idx]
    if "bufferView" not in acc:
        raise ValueError(f"accessor {acc_idx} missing bufferView (meshopt compressed?)")
    view = gltf["bufferViews"][acc["bufferView"]]
    comp = COMP_COUNT[acc["type"]]
    fmt = IDXFMT[acc["componentType"]]
    width = struct.calcsize("<" + fmt)
    row_size = comp * width
    stride = view.get("byteStride", 0) or row_size
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    full_fmt = "<" + fmt * comp
    out = []
    for i in range(acc["count"]):
        off = base + i * stride
        vals = struct.unpack_from(full_fmt, bin_chunk, off)
        out.append(vals[0] if comp == 1 else vals)
    return out


def mat4_identity():
    return [
        [1.0, 0.0, 0.0, 0.0],
        [0.0, 1.0, 0.0, 0.0],
        [0.0, 0.0, 1.0, 0.0],
        [0.0, 0.0, 0.0, 1.0],
    ]


def mat4_mul(a, b):
    res = [[0.0] * 4 for _ in range(4)]
    for i in range(4):
        for j in range(4):
            res[i][j] = sum(a[i][k] * b[k][j] for k in range(4))
    return res


def node_local_matrix(node):
    if "matrix" in node:
        m = node["matrix"]
        return [[m[c * 4 + r] for c in range(4)] for r in range(4)]
    tx, ty, tz = node.get("translation", [0.0, 0.0, 0.0])
    qx, qy, qz, qw = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
    sx, sy, sz = node.get("scale", [1.0, 1.0, 1.0])
    xx, yy, zz = qx * qx, qy * qy, qz * qz
    xy, xz, yz = qx * qy, qx * qz, qy * qz
    wx, wy, wz = qw * qx, qw * qy, qw * qz
    return [
        [(1.0 - 2.0 * (yy + zz)) * sx, (2.0 * (xy - wz)) * sy, (2.0 * (xz + wy)) * sz, tx],
        [(2.0 * (xy + wz)) * sx, (1.0 - 2.0 * (xx + zz)) * sy, (2.0 * (yz - wx)) * sz, ty],
        [(2.0 * (xz - wy)) * sx, (2.0 * (yz + wx)) * sy, (1.0 - 2.0 * (xx + yy)) * sz, tz],
        [0.0, 0.0, 0.0, 1.0],
    ]


def compute_node_world_matrices(gltf):
    nodes = gltf.get("nodes", [])
    parents = {}
    for idx, n in enumerate(nodes):
        for c in n.get("children", []):
            parents[c] = idx
    cache = {}

    def world(i):
        if i in cache:
            return cache[i]
        m = node_local_matrix(nodes[i])
        if i in parents:
            m = mat4_mul(world(parents[i]), m)
        cache[i] = m
        return m

    for i in range(len(nodes)):
        world(i)
    return cache


def transform_point(m, p):
    x, y, z = p
    return (
        m[0][0] * x + m[0][1] * y + m[0][2] * z + m[0][3],
        m[1][0] * x + m[1][1] * y + m[1][2] * z + m[1][3],
        m[2][0] * x + m[2][1] * y + m[2][2] * z + m[2][3],
    )


def transform_dir(m, v):
    x, y, z = v
    nx = m[0][0] * x + m[0][1] * y + m[0][2] * z
    ny = m[1][0] * x + m[1][1] * y + m[1][2] * z
    nz = m[2][0] * x + m[2][1] * y + m[2][2] * z
    ln = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
    return (nx / ln, ny / ln, nz / ln)


def load_base_color_image(gltf, bin_chunk, mat_idx):
    mats = gltf.get("materials", [])
    if mat_idx is None or mat_idx >= len(mats):
        return None
    pbr = mats[mat_idx].get("pbrMetallicRoughness", {})
    tex_info = pbr.get("baseColorTexture")
    if not tex_info:
        return None
    tex = gltf["textures"][tex_info["index"]]
    img_def = gltf["images"][tex["source"]]
    if "bufferView" not in img_def:
        return None
    view = gltf["bufferViews"][img_def["bufferView"]]
    off = view.get("byteOffset", 0)
    raw = bin_chunk[off : off + view["byteLength"]]
    return Image.open(io.BytesIO(raw)).convert("RGB")


def prune_triangles(points, tris):
    """Keep largest spatially-connected component (handles UV-seam split vertices)."""
    if not tris or not points:
        return tris
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    zs = [p[2] for p in points]
    diag = math.sqrt((max(xs) - min(xs)) ** 2 + (max(ys) - min(ys)) ** 2 + (max(zs) - min(zs)) ** 2)
    cell = max(1e-4, diag * 0.025)

    n = len(points)
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb

    for a, b, c in tris:
        union(a, b)
        union(b, c)

    grid = {}
    for i, p in enumerate(points):
        key = (int(math.floor(p[0] / cell)), int(math.floor(p[1] / cell)), int(math.floor(p[2] / cell)))
        if key in grid:
            union(i, grid[key])
        else:
            grid[key] = i
    for (gx, gy, gz), rep in grid.items():
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    nb = grid.get((gx + dx, gy + dy, gz + dz))
                    if nb is not None:
                        union(rep, nb)

    counts = {}
    for a, b, c in tris:
        r = find(a)
        counts[r] = counts.get(r, 0) + 1
    best_root = max(counts, key=counts.get)
    return [t for t in tris if find(t[0]) == best_root]


def sample_rgb(img, u, v):
    if img is None:
        return (0.75, 0.65, 0.58)
    w, h = img.size
    uu = u % 1.0
    vv = v % 1.0
    px = min(w - 1, max(0, int(uu * w)))
    py = min(h - 1, max(0, int(vv * h)))
    r, g, b = img.getpixel((px, py))
    return (r / 255.0, g / 255.0, b / 255.0)


def smoothstep(e0, e1, x):
    if e1 == e0:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def percentile(vals, p):
    if not vals:
        return 0.0
    s = sorted(vals)
    idx = max(0, min(len(s) - 1, int(round(p * (len(s) - 1)))))
    return s[idx]


def measure_cranium(unit_pts, rgbs, likeness=False, eye_y_override=None):
    """Measure eye_y, chin_y, and cheek_width in unit (+Z forward, height=1) space.

    Returns (eye_y, cranium_h, face_cx) so all heads scale to identical
    anatomical cranium proportions regardless of tall hair or bust length.

    likeness=True also treats brown/hazel irises as eye landmarks (true-photo
    heads without synthetic sapphire eyes). eye_y_override pins the unit-space
    eye line when albedo landmarks are unreliable.
    """
    iris_ys = []
    iris_xs = []
    front_skin_ys = []
    cheek_xs = []
    front_zs = []

    for (x, y, z), (r, g, b) in zip(unit_pts, rgbs):
        h_frac, s, v = colorsys.rgb_to_hsv(r, g, b)
        h_deg = h_frac * 360.0
        # Iris landmark in upper-front face (sapphire curated heads + brown likeness)
        if z > 0.06 and abs(x) < 0.22 and -0.08 < y < 0.28:
            blue_iris = 185.0 <= h_deg <= 255.0 and s > 0.16 and v > 0.18
            brown_iris = (
                likeness
                and ((h_deg <= 55.0) or (h_deg >= 330.0))
                and 0.18 < s < 0.72
                and 0.12 < v < 0.55
            )
            if blue_iris or brown_iris:
                iris_ys.append(y)
                iris_xs.append(x)
        # Warm skin landmark on front face
        warm_hue = (h_deg <= 52.0) or (h_deg >= 332.0)
        if warm_hue and s > 0.11 and v > 0.20 and z > 0.02:
            if -0.24 < y < 0.34 and abs(x) < 0.26:
                front_zs.append(z)

    z_front_mid = percentile(front_zs, 0.55) if front_zs else 0.12
    if eye_y_override is not None:
        eye_y = float(eye_y_override)
    elif len(iris_ys) >= 6:
        eye_y = percentile(iris_ys, 0.50)
    else:
        eye_y = 0.075
    face_cx = percentile(iris_xs, 0.50) if len(iris_xs) >= 6 else 0.0

    for (x, y, z), (r, g, b) in zip(unit_pts, rgbs):
        h_frac, s, v = colorsys.rgb_to_hsv(r, g, b)
        h_deg = h_frac * 360.0
        warm_hue = (h_deg <= 52.0) or (h_deg >= 332.0)
        if not (warm_hue and s > 0.11 and v > 0.20):
            continue
        # Chin / jaw sits forward in +Z (excludes recessed neck)
        if z >= z_front_mid * 0.90 and abs(x - face_cx) < 0.14 and y < eye_y and y > eye_y - 0.42:
            front_skin_ys.append(y)
        # Cheek/temple width band near eye level
        if z > 0.0 and (eye_y - 0.14) <= y <= (eye_y + 0.08) and abs(x - face_cx) < 0.28:
            cheek_xs.append(x)

    chin_y = percentile(front_skin_ys, 0.04) if len(front_skin_ys) >= 20 else (eye_y - 0.31)
    eye_to_chin = max(0.20, min(0.42, eye_y - chin_y))
    # Human heroic anatomy: eye line sits at ~50% of cranium height (eye-to-chin ≈ 0.49 * cranium_h)
    cranium_h_v = eye_to_chin / 0.49

    if len(cheek_xs) >= 30:
        cheek_w = max(0.28, min(0.60, percentile(cheek_xs, 0.96) - percentile(cheek_xs, 0.04)))
        cranium_h_w = cheek_w / 0.67
        cranium_h = 0.65 * cranium_h_v + 0.35 * cranium_h_w
    else:
        cranium_h = cranium_h_v

    # Clamp cranium_h to sensible bounds within unit bust height so extreme hair never breaks scale
    cranium_h = max(0.48, min(0.76, cranium_h))
    return eye_y, cranium_h, face_cx


def classify_vertex_mask(pos, rgb, is_bearded=False):
    """Return (skin_w, hair_w, eye_zone, neck_clean) from normalized +Z head pos + albedo RGB.

    Coordinate convention after cranium normalization:
      - eyes sit at y ≈ +0.012
      - chin sits at y ≈ -0.044
      - cranium crown sits at y ≈ +0.068
      - neck runs from y ≈ -0.046 down to y ≈ -0.096
    """
    x, y, z = pos
    r, g, b = rgb
    h_frac, s, v = colorsys.rgb_to_hsv(r, g, b)
    h_deg = h_frac * 360.0

    # 1. Orbital eye zone (B channel) for per-pixel 2K iris & sclera detection
    eye_x = smoothstep(0.005, 0.012, abs(x)) * (1.0 - smoothstep(0.032, 0.042, abs(x)))
    eye_y = smoothstep(-0.008, 0.002, y) * (1.0 - smoothstep(0.024, 0.034, y))
    eye_z = smoothstep(0.014, 0.026, z)
    eye_zone = eye_x * eye_y * eye_z

    # 2. Warm skin cue
    warm_hue = (h_deg <= 52.0) or (h_deg >= 332.0)
    warm_sat = smoothstep(0.10, 0.21, s) if warm_hue else 0.0

    # 3. Spatial hair priors: upper crown & back of skull
    crown_prior = smoothstep(0.044, 0.066, y)
    back_prior = smoothstep(-0.004, -0.026, z) * smoothstep(-0.056, -0.016, y)

    # 4. Neutral silver-grey hair cue
    grey_hair = (1.0 - smoothstep(0.10, 0.23, s)) * smoothstep(0.08, 0.20, v)

    # 5. Central facial shield (protects forehead, brow, nose, cheeks, chin from grey-hair misclass)
    if is_bearded:
        # Protect upper face + full forehead (y up to +0.046), leave lower jaw for beard
        face_shield = (
            (1.0 - smoothstep(0.028, 0.040, abs(x)))
            * smoothstep(-0.008, 0.004, y)
            * (1.0 - smoothstep(0.040, 0.052, y))
            * smoothstep(0.010, 0.024, z)
        )
    else:
        face_shield = (
            (1.0 - smoothstep(0.030, 0.042, abs(x)))
            * smoothstep(-0.052, -0.038, y)
            * (1.0 - smoothstep(0.038, 0.050, y))
            * smoothstep(0.010, 0.024, z)
        )

    # 6. Bare neck zone (below jaw, excluding long back hair behind z < -0.032)
    neck_region = smoothstep(-0.044, -0.058, y) * smoothstep(-0.036, -0.012, z)
    # Detect white mannequin/shirt collar at bottom of bust
    white_collar = smoothstep(-0.052, -0.068, y) * (1.0 - smoothstep(0.06, 0.16, s)) * smoothstep(0.55, 0.78, v)
    lower_neck_fade = smoothstep(-0.060, -0.080, y) * smoothstep(-0.040, -0.016, z)
    # Alpha = 1.0 normally, drops toward 0.0 on white-collar / lower-neck rim so shader renders clean skin
    neck_clean_alpha = 1.0 - max(white_collar * neck_region, lower_neck_fade * 0.85)

    # 7. Beard cue on bearded archetype (lower jaw only)
    beard_region = 0.0
    if is_bearded and -0.058 < y < -0.010 and z > 0.006:
        beard_region = grey_hair * smoothstep(-0.010, -0.020, y) * (1.0 - smoothstep(-0.048, -0.058, y))

    hair_w = max(
        crown_prior,
        back_prior * (1.0 - neck_region),
        grey_hair * (1.0 - neck_region) * (1.0 - eye_zone) * (1.0 - face_shield),
        beard_region,
    )
    if warm_sat > 0.35 and crown_prior < 0.85 and back_prior < 0.80:
        hair_w *= (1.0 - warm_sat * 0.85)
    hair_w *= (1.0 - face_shield * 0.96)
    hair_w *= (1.0 - neck_region * 0.98)

    skin_w = max(warm_sat, neck_region, face_shield * (1.0 - eye_zone)) * (1.0 - hair_w * 0.94)

    total = skin_w + hair_w
    if total > 1.0:
        skin_w /= total
        hair_w /= total
    return (skin_w, hair_w, eye_zone, max(0.0, min(1.0, neck_clean_alpha)))


def taper_neck_geometry(npos, masks, is_female=False):
    """Smoothly taper flared bust/trapezius/t-shirt bases below the jaw into a
    clean anatomical neck column so the neck seats cleanly inside every armor collar.
    """
    r_top = 0.025 if is_female else 0.030
    r_bot = 0.028 if is_female else 0.034
    neck_cz = -0.014
    y_start = -0.048
    y_bot = -0.096

    out = []
    for (x, y, z), (skin_w, hair_w, _eye_z, _na) in zip(npos, masks):
        # Preserve long back hair locks behind the neck
        is_back_hair = (hair_w > 0.55 and z < -0.022)
        if y >= y_start or is_back_hair:
            out.append((x, y, z))
            continue

        # Smooth blend weight from jaw base (-0.048) down into lower neck (-0.064)
        t = smoothstep(y_start, -0.064, y)
        depth_t = max(0.0, min(1.0, (y_start - y) / (y_start - y_bot)))
        r_allow = r_top + (r_bot - r_top) * depth_t

        dx = x
        dz = z - neck_cz
        # Slightly oval neck cross-section (wider in X than Z)
        rx = r_allow * 1.04
        rz = r_allow * 0.96
        ell = math.sqrt((dx / rx) ** 2 + (dz / rz) ** 2)
        if ell > 1.0:
            # Smoothly compress excess shoulder/collar flare onto anatomical neck cylinder
            target_ell = 1.0 + 0.08 * math.tanh((ell - 1.0) / 0.35)
            scale_r = 1.0 + t * ((target_ell / ell) - 1.0)
            x = dx * scale_r
            z = neck_cz + dz * scale_r

        # Clamp bottom skirt below -0.096 so nothing pokes through chestplate front/back
        if y < y_bot:
            y = y_bot + (y - y_bot) * 0.15

        out.append((x, y, z))
    return out


def recompute_vertex_normals(pts, tris, orig_nrms, y_blend_start=-0.046):
    """Smoothly blend recomputed normals on tapered lower-neck vertices while
    preserving pristine sculpted Tripo normals on the entire face & hair.
    """
    n = len(pts)
    acc = [[0.0, 0.0, 0.0] for _ in range(n)]
    for a, b, c in tris:
        ax, ay, az = pts[a]
        bx, by, bz = pts[b]
        cx, cy, cz = pts[c]
        ux, uy, uz = bx - ax, by - ay, bz - az
        vx, vy, vz = cx - ax, cy - ay, cz - az
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        for idx in (a, b, c):
            acc[idx][0] += nx
            acc[idx][1] += ny
            acc[idx][2] += nz

    out = []
    for i, p in enumerate(pts):
        nx, ny, nz = acc[i]
        ln = math.sqrt(nx * nx + ny * ny + nz * nz)
        if ln > 1e-8:
            cn = (nx / ln, ny / ln, nz / ln)
        else:
            cn = orig_nrms[i] if orig_nrms is not None else (0.0, 0.0, 1.0)
        if orig_nrms is None:
            out.append(cn)
        else:
            t = smoothstep(y_blend_start, -0.062, p[1])
            ox, oy, oz = orig_nrms[i]
            mx = ox * (1.0 - t) + cn[0] * t
            my = oy * (1.0 - t) + cn[1] * t
            mz = oz * (1.0 - t) + cn[2] * t
            ml = math.sqrt(mx * mx + my * my + mz * mz) or 1.0
            out.append((mx / ml, my / ml, mz / ml))
    return out


def smooth_masks(masks, tris, passes=2):
    """Edge-adjacency Laplacian smoothing on skin/hair/neck-alpha (keeps iris B crisp)."""
    n = len(masks)
    adj = [set() for _ in range(n)]
    for a, b, c in tris:
        adj[a].add(b); adj[a].add(c)
        adj[b].add(a); adj[b].add(c)
        adj[c].add(a); adj[c].add(b)

    cur = list(masks)
    for _ in range(passes):
        nxt = []
        for i in range(n):
            r, g, b, a = cur[i]
            if b > 0.30 or not adj[i]:
                nxt.append((r, g, b, a))
                continue
            sr = r * 2.0
            sg = g * 2.0
            sa = a * 2.0
            w = 2.0
            for nb in adj[i]:
                nr, ng, nb_eye, na = cur[nb]
                if nb_eye > 0.30:
                    continue
                sr += nr
                sg += ng
                sa += na
                w += 1.0
            nxt.append((sr / w, sg / w, b, sa / w))
        cur = nxt
    return cur


def append_buffer_accessor(gltf, bin_chunk, data_bytes, comp_type, acc_type, count, target=None, bounds=None):
    pad = (4 - len(bin_chunk) % 4) % 4
    if pad:
        bin_chunk += b"\x00" * pad
    offset = len(bin_chunk)
    bin_chunk += data_bytes
    bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(data_bytes)}
    if target is not None:
        bv["target"] = target
    gltf["bufferViews"].append(bv)
    acc = {
        "bufferView": len(gltf["bufferViews"]) - 1,
        "componentType": comp_type,
        "count": count,
        "type": acc_type,
    }
    if bounds is not None:
        acc["min"] = list(bounds[0])
        acc["max"] = list(bounds[1])
    gltf["accessors"].append(acc)
    return len(gltf["accessors"]) - 1, bin_chunk


def prep_head(
    in_path,
    out_path,
    yaw_deg=-90.0,
    cranium_height=0.112,
    y_offset=0.0,
    is_bearded=False,
    gender="male",
    likeness=False,
    eye_y_unit=None,
    cranium_ratio=None,
):
    gltf, bin_chunk = read_glb(in_path)
    used_ext = gltf.get("extensionsRequired", []) + gltf.get("extensionsUsed", [])
    if "EXT_meshopt_compression" in used_ext:
        raise ValueError(
            "GLB uses EXT_meshopt_compression; export uncompressed GLB via tripo_export_model first."
        )

    world_mats = compute_node_world_matrices(gltf)
    mesh_to_mat = {}
    for idx, node in enumerate(gltf.get("nodes", [])):
        if "mesh" in node and node["mesh"] not in mesh_to_mat:
            mesh_to_mat[node["mesh"]] = world_mats[idx]

    all_pts = []
    prim_records = []
    for m_idx, mesh in enumerate(gltf.get("meshes", [])):
        wm = mesh_to_mat.get(m_idx, mat4_identity())
        for p_idx, prim in enumerate(mesh.get("primitives", [])):
            attrs = prim["attributes"]
            raw_pos = accessor_unpack(gltf, bin_chunk, attrs["POSITION"])
            w_pos = [transform_point(wm, p) for p in raw_pos]
            w_nrm = None
            if "NORMAL" in attrs:
                raw_nrm = accessor_unpack(gltf, bin_chunk, attrs["NORMAL"])
                w_nrm = [transform_dir(wm, n) for n in raw_nrm]
            uvs = accessor_unpack(gltf, bin_chunk, attrs["TEXCOORD_0"]) if "TEXCOORD_0" in attrs else None
            idx_list = accessor_unpack(gltf, bin_chunk, prim["indices"]) if "indices" in prim else list(range(len(w_pos)))
            tris = [(idx_list[i], idx_list[i + 1], idx_list[i + 2]) for i in range(0, len(idx_list) - 2, 3)]
            kept_tris = prune_triangles(w_pos, tris)
            used_verts = set()
            for a, b, c in kept_tris:
                used_verts.add(a); used_verts.add(b); used_verts.add(c)
            for vi in used_verts:
                all_pts.append(w_pos[vi])
            prim_records.append((m_idx, p_idx, prim, w_pos, w_nrm, uvs, kept_tris))

    if not all_pts:
        raise ValueError("no geometry found in GLB")

    xs = [p[0] for p in all_pts]
    ys = [p[1] for p in all_pts]
    zs = [p[2] for p in all_pts]
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    cz = 0.5 * (min(zs) + max(zs))
    h_span = max(1e-5, max(ys) - min(ys))

    rad = math.radians(yaw_deg)
    ca, sa = math.cos(rad), math.sin(rad)

    def to_unit(p):
        dx = (p[0] - cx) / h_span
        dy = (p[1] - cy) / h_span
        dz = (p[2] - cz) / h_span
        rx = dx * ca + dz * sa
        rz = -dx * sa + dz * ca
        return (rx, dy, rz)

    def norm_dir(n):
        nx, ny, nz = n
        rx = nx * ca + nz * sa
        rz = -nx * sa + nz * ca
        ln = math.sqrt(rx * rx + ny * ny + rz * rz) or 1.0
        return (rx / ln, ny / ln, rz / ln)

    # Measure cranium landmarks across all primitives in unit (+Z facing) space
    unit_pts_all = []
    rgbs_all = []
    for m_idx, p_idx, prim, w_pos, w_nrm, uvs, kept_tris in prim_records:
        img = load_base_color_image(gltf, bin_chunk, prim.get("material"))
        for i, p in enumerate(w_pos):
            unit_pts_all.append(to_unit(p))
            rgbs_all.append(sample_rgb(img, uvs[i][0], uvs[i][1]) if uvs is not None else (0.8, 0.7, 0.6))

    eye_y_u, cranium_h_u, face_cx_u = measure_cranium(
        unit_pts_all, rgbs_all, likeness=likeness, eye_y_override=eye_y_unit
    )
    if cranium_ratio is not None:
        # Force unit-space cranium height as a fraction of the unit bust span.
        cranium_h_u = max(0.40, min(0.85, float(cranium_ratio)))
    # Scale so canonical cranium height == cranium_height (e.g. 0.112 rig units)
    unit_to_rig = cranium_height / cranium_h_u
    # Shift vertical origin so eye-line always sits at y = +0.012 (+ y_offset)
    target_eye_y = 0.012 + y_offset

    def unit_to_final(up):
        return (
            (up[0] - face_cx_u) * unit_to_rig,
            (up[1] - eye_y_u) * unit_to_rig + target_eye_y,
            up[2] * unit_to_rig,
        )

    is_female = (gender.lower() == "female")
    stats = {"skin": 0, "hair": 0, "eye": 0, "neck_clean": 0, "total": 0}

    for m_idx, p_idx, prim, w_pos, w_nrm, uvs, kept_tris in prim_records:
        npos_raw = [unit_to_final(to_unit(p)) for p in w_pos]
        img = load_base_color_image(gltf, bin_chunk, prim.get("material"))

        raw_masks = []
        for i, p in enumerate(npos_raw):
            rgb = sample_rgb(img, uvs[i][0], uvs[i][1]) if uvs is not None else (0.8, 0.7, 0.6)
            raw_masks.append(classify_vertex_mask(p, rgb, is_bearded=is_bearded))
        smooth = smooth_masks(raw_masks, kept_tris, passes=2)

        # Taper flared lower bust/collar vertices cleanly into an anatomical neck column.
        # True-likeness photo busts skip radial taper — it flattens the chin shelf.
        if likeness:
            npos = []
            for (x, y, z) in npos_raw:
                if y < -0.096:
                    y = -0.096 + (y + 0.096) * 0.15
                npos.append((x, y, z))
        else:
            npos = taper_neck_geometry(npos_raw, smooth, is_female=is_female)

        # Drop any degenerate triangles strictly below y = -0.095
        final_tris = [
            t for t in kept_tris
            if max(npos[t[0]][1], npos[t[1]][1], npos[t[2]][1]) > -0.095
        ]
        if not final_tris:
            final_tris = kept_tris

        for r, g, b, a in smooth:
            stats["total"] += 1
            if b > 0.3:
                stats["eye"] += 1
            elif g >= r and g > 0.3:
                stats["hair"] += 1
            elif r > 0.3:
                stats["skin"] += 1
            if a < 0.5:
                stats["neck_clean"] += 1

        # Pack POSITION
        pos_bytes = b"".join(struct.pack("<3f", *p) for p in npos)
        bmin = (min(p[0] for p in npos), min(p[1] for p in npos), min(p[2] for p in npos))
        bmax = (max(p[0] for p in npos), max(p[1] for p in npos), max(p[2] for p in npos))
        pos_acc, bin_chunk = append_buffer_accessor(
            gltf, bin_chunk, pos_bytes, 5126, "VEC3", len(npos), target=34962, bounds=(bmin, bmax)
        )
        prim["attributes"]["POSITION"] = pos_acc

        # Pack NORMAL (smoothly refreshed on tapered lower neck)
        rot_nrm = [norm_dir(n) for n in w_nrm] if w_nrm is not None else None
        nnrm = recompute_vertex_normals(npos, final_tris, rot_nrm)
        nrm_bytes = b"".join(struct.pack("<3f", *n) for n in nnrm)
        nrm_acc, bin_chunk = append_buffer_accessor(
            gltf, bin_chunk, nrm_bytes, 5126, "VEC3", len(nnrm), target=34962
        )
        prim["attributes"]["NORMAL"] = nrm_acc

        # Pack COLOR_0 (VEC4 float RGBA: R=skin, G=hair, B=eye_zone, A=neck_clean_alpha)
        col_bytes = b"".join(struct.pack("<4f", r, g, b, a) for r, g, b, a in smooth)
        col_acc, bin_chunk = append_buffer_accessor(
            gltf, bin_chunk, col_bytes, 5126, "VEC4", len(smooth), target=34962
        )
        prim["attributes"]["COLOR_0"] = col_acc

        # Pack pruned indices
        flat_idx = []
        for a, b, c in final_tris:
            flat_idx.extend((a, b, c))
        use_u32 = len(npos) > 65535
        idx_fmt = "<I" if use_u32 else "<H"
        idx_type = 5125 if use_u32 else 5123
        idx_bytes = b"".join(struct.pack(idx_fmt, i) for i in flat_idx)
        idx_acc, bin_chunk = append_buffer_accessor(
            gltf, bin_chunk, idx_bytes, idx_type, "SCALAR", len(flat_idx), target=34963
        )
        prim["indices"] = idx_acc

    for node in gltf.get("nodes", []):
        for key in ("matrix", "translation", "rotation", "scale"):
            node.pop(key, None)

    if gltf.get("buffers"):
        gltf["buffers"][0]["byteLength"] = len(bin_chunk)

    write_glb(out_path, gltf, bin_chunk)
    tot = max(1, stats["total"])
    print(
        f"OK {out_path}: cranium_h={cranium_height:.3f} (unit_cran={cranium_h_u:.3f}, eye_u={eye_y_u:+.3f}, scale={unit_to_rig:.3f}) "
        f"skin={100*stats['skin']/tot:.1f}% hair={100*stats['hair']/tot:.1f}% eye={100*stats['eye']/tot:.1f}% neck_clean={100*stats['neck_clean']/tot:.1f}%"
    )


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("input_glb")
    ap.add_argument("output_glb")
    ap.add_argument("--yaw", type=float, default=-90.0, help="Extra Y rotation in degrees so +X-facing Tripo busts face +Z")
    ap.add_argument("--cranium", type=float, default=0.112, help="Target canonical cranium height in rig units")
    ap.add_argument("--y-offset", type=float, default=0.0, help="Vertical eye-line shift in rig units")
    ap.add_argument("--gender", choices=["male", "female"], default="male", help="Neck taper profile (male vs female)")
    ap.add_argument("--bearded", action="store_true", help="Enable lower-jaw beard mask cue (e.g. male_3)")
    ap.add_argument("--likeness", action="store_true", help="True-photo likeness mode (brown iris landmarks)")
    ap.add_argument("--eye-y", type=float, default=None, help="Optional unit-space eye-line override before cranium scale")
    ap.add_argument("--cranium-ratio", type=float, default=None, help="Optional unit-space cranium height fraction override")
    args = ap.parse_args()
    prep_head(
        args.input_glb,
        args.output_glb,
        args.yaw,
        args.cranium,
        args.y_offset,
        args.bearded,
        args.gender,
        args.likeness,
        args.eye_y,
        args.cranium_ratio,
    )


if __name__ == "__main__":
    main()
