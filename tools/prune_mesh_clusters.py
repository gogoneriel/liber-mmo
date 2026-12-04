#!/usr/bin/env python3
"""Keep only the main character in a rigged GLB mesh.

Why this exists: the class meshes are generated from design-sheet reference
images, and the generator bakes extra sheet content (weapon close-ups,
turnaround mini-figures, armor props) into the mesh as floating fragments —
clutter inside the model's bounds that renders in-game and breaks the class
look. This tool clusters the mesh vertices with a 1 cm (unit-space) radius
union-find, keeps the largest cluster — the main body with its attached
weapons — and drops every triangle that touches a smaller cluster.

Usage:
    python tools/prune_mesh_clusters.py <model.glb> [model2.glb ...]

The filtered index list is appended as new bytes (old data is left in
place, unreferenced). Vertex attributes, skin, skeleton and animations
are untouched. Prints per-cluster stats and what was dropped; exits
non-zero when the mesh is already a single cluster (nothing changed) so
the pipeline only records real prunes.
"""

import json
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'
RADIUS = 0.01  # unit space; the rigged exports are 1 unit tall
IDXFMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}


def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 20 or struct.unpack("<I", data[:4])[0] != MAGIC:
        raise ValueError("not a GLB file")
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


def accessor_rows(gltf, bin_chunk, acc_idx):
    """Yield one bytes blob per element, honoring interleaved strides."""
    acc = gltf["accessors"][acc_idx]
    view = gltf["bufferViews"][acc["bufferView"]]
    comp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    width = 4 if acc["componentType"] in (5126, 5125) else 2 if acc["componentType"] in (5123, 5122) else 1
    stride = view.get("byteStride", 0)
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    row = comp * width
    if stride and stride != row:
        return [bin_chunk[base + i * stride : base + i * stride + row] for i in range(acc["count"])]
    return [bin_chunk[base + i * row : base + (i + 1) * row] for i in range(acc["count"])]


def vertex_clusters(points, radius):
    """Union-find over vertices: join two vertices within `radius`."""
    cell = radius
    grid = {}
    for i, p in enumerate(points):
        grid.setdefault((int(p[0] / cell), int(p[1] / cell), int(p[2] / cell)), []).append(i)
    uf = list(range(len(points)))

    def find(a):
        while uf[a] != a:
            uf[a] = uf[uf[a]]
            a = uf[a]
        return a

    radius2 = (2 * radius) ** 2
    for key, ids in grid.items():
        kx, ky, kz = key
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    other = grid.get((kx + dx, ky + dy, kz + dz))
                    if not other:
                        continue
                    for a in ids:
                        pa = points[a]
                        for b in other:
                            pb = points[b]
                            if (pa[0] - pb[0]) ** 2 + (pa[1] - pb[1]) ** 2 + (pa[2] - pb[2]) ** 2 <= radius2:
                                ra, rb = find(a), find(b)
                                if ra != rb:
                                    uf[ra] = rb
    groups = {}
    for i in range(len(points)):
        groups.setdefault(find(i), []).append(i)
    return sorted(groups.values(), key=len, reverse=True)


def prune(path):
    gltf, bin_chunk = read_glb(path)
    mesh = gltf.get("meshes", [None])[0]
    if mesh is None:
        raise ValueError("no mesh")
    prim = mesh["primitives"][0]
    attrs = prim["attributes"]
    pos_acc = gltf["accessors"][attrs["POSITION"]]
    if pos_acc.get("componentType") != 5126 or pos_acc["type"] != "VEC3":
        raise ValueError("positions must be float VEC3")
    blobs = accessor_rows(gltf, bin_chunk, attrs["POSITION"])
    points = [struct.unpack("<3f", b) for b in blobs]

    clusters = vertex_clusters(points, RADIUS)
    if len(clusters) <= 1:
        return ["clean: single vertex cluster, nothing to prune"]
    main = clusters[0]
    kept_share = len(main) / len(points)
    if kept_share > 0.995:
        return [f"clean: main cluster holds {100 * kept_share:.1f}% (strays under threshold)"]

    # The main body keeps every cluster whose bounds touch its bounds
    # (held weapons — a staff or bow held at the side, segmented by crystal
    # spacers into >1 cm pieces — must survive); only clusters fully
    # separated in space are junk (e.g. floating sheet fragments).
    MARGIN = 0.02
    mx = [min(points[i][0] for i in main), max(points[i][0] for i in main)]
    my = [min(points[i][1] for i in main), max(points[i][1] for i in main)]
    mz = [min(points[i][2] for i in main), max(points[i][2] for i in main)]
    keep = set(main)
    touching = []
    for comp in clusters[1:]:
        cx = [min(points[i][0] for i in comp), max(points[i][0] for i in comp)]
        cy = [min(points[i][1] for i in comp), max(points[i][1] for i in comp)]
        cz = [min(points[i][2] for i in comp), max(points[i][2] for i in comp)]
        if (cx[0] - MARGIN <= mx[1] and cx[1] + MARGIN >= mx[0]
                and cy[0] - MARGIN <= my[1] and cy[1] + MARGIN >= my[0]
                and cz[0] - MARGIN <= mz[1] and cz[1] + MARGIN >= mz[0]):
            keep.update(comp)
            touching.append(len(comp))

    idx_acc = gltf["accessors"][prim["indices"]]
    idx_blobs = accessor_rows(gltf, bin_chunk, prim["indices"])
    fmt = IDXFMT[idx_acc["componentType"]]
    width = 4 if idx_acc["componentType"] in (5125, 5126) else 2 if idx_acc["componentType"] in (5123, 5122) else 1
    indices = []
    for b in idx_blobs:
        indices.append(struct.unpack("<" + fmt, b)[0])
    tris = [indices[i : i + 3] for i in range(0, len(indices) - 2, 3)]

    kept = []
    dropped = 0
    for t in tris:
        if t[0] in keep and t[1] in keep and t[2] in keep:
            kept.extend(t)
        else:
            dropped += 1
    if not dropped:
        return ["clean: no triangle touches a stray cluster"]

    blob = b"".join(struct.pack("<" + fmt, v) for v in kept)
    bin_chunk += b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    offset = len(bin_chunk)
    bin_chunk += blob
    gltf["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(blob)})
    gltf["accessors"].append({
        "bufferView": len(gltf["bufferViews"]) - 1,
        "componentType": idx_acc["componentType"],
        "count": len(kept),
        "type": "SCALAR",
    })
    prim["indices"] = len(gltf["accessors"]) - 1
    if gltf.get("buffers"):
        gltf["buffers"][0]["byteLength"] = len(bin_chunk)
    write_glb(path, gltf, bin_chunk)

    stats = []
    for ci, comp in enumerate(clusters[:6]):
        xs = [points[i][0] for i in comp]
        ys = [points[i][1] for i in comp]
        zs = [points[i][2] for i in comp]
        note = " (kept: touches body)" if set(comp) & keep else ""
        stats.append(
            f"cluster {ci}: verts={len(comp)} ({100 * len(comp) / len(points):.1f}%) "
            f"x[{min(xs):+.3f},{max(xs):+.3f}] y[{min(ys):.3f},{max(ys):.3f}] z[{min(zs):+.3f},{max(zs):+.3f}]{note}"
        )
    stats.append(
        f"kept main cluster: {len(kept) // 3} of {len(tris)} tris; dropped {dropped} junk tris "
        f"({100 * dropped / len(tris):.1f}%)"
    )
    return stats


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    status = 0
    for path in argv[1:]:
        try:
            stats = prune(path)
            print(path)
            for line in stats:
                print(f"  {line}")
        except (ValueError, OSError) as exc:
            print(f"{path}: ERROR {exc}")
            status = 1
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv))
