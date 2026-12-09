#!/usr/bin/env python3
"""Graft clean retarget clips onto a rigged GLB, replacing its animations.

Why this exists: Tripo's `export` step bakes the retarget clips into the
model GLB with destroyed data (NaNs and denormal floats in the rotation
tracks, channels missing) while the standalone skeleton-only clips that
`retarget` attaches to the model are clean. So the pipeline exports the
model WITHOUT trusting its baked animations, then grafts the standalone
clips onto it here.

Usage:
    python tools/graft_animations.py [--keep-root] <model.glb> <clip1.glb> [clip2.glb ...]

Per clip:
- Every channel's target node is remapped by NAME onto the model's nodes
  (error if a bone is missing).
- The skeleton root joint's `translation` channel is kept only when it is
  a pose (X/Z drift under 0.1 m); clips with root motion drop it so the
  joint keeps its rest translation and the pawn's physics drives movement.
  `--keep-root` keeps every root translation as the vendor wrote it. Use it
  only for the working file that tools/polish_clips.gd reads: that step
  strips the travel and keeps the height, so feet reach the ground.

The model's existing animations are removed and reported. The binary chunk
is preserved; grafted accessor bytes are appended 4-byte aligned. Exits
non-zero on any inconsistency so a pipeline mistake cannot pass silently.
"""

import json
import struct
import sys

MAGIC = 0x46546C67  # 'glTF'
JSON_TYPE = 0x4E4F534A  # 'JSON'
BIN_TYPE = 0x004E4942  # 'BIN\0'
FLOAT = 5126
ROOT_DRIFT_LIMIT = 0.1  # meters of X/Z drift before a translation is root motion
COMPONENTS = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}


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
            raise ValueError("second chunk is not BIN")
        bin_chunk = data[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path, gltf, bin_chunk):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    has_bin = len(bin_chunk) > 0
    total = 12 + 8 + len(json_bytes) + (8 + len(bin_padded) if has_bin else 0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", MAGIC, 2, total))
        f.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        f.write(json_bytes)
        if has_bin:
            f.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
            f.write(bin_padded)


def root_joint_names(gltf):
    """Names of every skeleton's root joint (no other joint above it)."""
    roots = set()
    nodes = gltf.get("nodes", [])
    for skin in gltf.get("skins", []):
        joints = set(skin.get("joints", []))
        parents = {}
        for idx, node in enumerate(nodes):
            for child in node.get("children", []):
                parents[child] = idx
        for j in joints:
            cur, is_root, seen = j, True, set()
            while cur in parents and cur not in seen:
                seen.add(cur)
                cur = parents[cur]
                if cur in joints:
                    is_root = False
                    break
            if is_root:
                roots.add(str(nodes[j].get("name", "")))
    return roots


class Model:
    """The destination GLB: JSON plus an append-only binary chunk."""

    def __init__(self, path, keep_root=False):
        self.path = path
        self.keep_root = keep_root
        self.gltf, self.bin = read_glb(path)
        self.gltf.setdefault("accessors", [])
        self.gltf.setdefault("bufferViews", [])
        self.gltf.setdefault("animations", [])
        names = [str(n.get("name", "")) for n in self.gltf.get("nodes", [])]
        if len(names) != len(set(names)):
            raise ValueError("model has duplicate node names; name remap is unsafe")
        self.name_to_index = {name: i for i, name in enumerate(names)}
        self.roots = root_joint_names(self.gltf)
        if not self.gltf.get("skins"):
            raise ValueError("model has no skeleton")

    def drop_animations(self):
        dropped = [str(a.get("name")) for a in self.gltf["animations"]]
        self.gltf["animations"] = []
        return dropped

    def append_bytes(self, blob):
        offset = len(self.bin)
        self.bin += b"\x00" * ((4 - len(self.bin) % 4) % 4)
        offset = len(self.bin)
        self.bin += blob
        return offset

    def copy_accessor(self, src_gltf, src_bin, accessor_index):
        """Copy one float accessor's data; return its new model index."""
        acc = src_gltf["accessors"][accessor_index]
        if acc.get("componentType") != FLOAT:
            raise ValueError("only float accessors are supported")
        comp = COMPONENTS[acc["type"]]
        view = src_gltf["bufferViews"][acc["bufferView"]]
        base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        stride = view.get("byteStride", 0) or comp * 4
        count = acc["count"]
        blob = bytearray()
        for i in range(count):
            at = base + i * stride
            blob += src_bin[at : at + comp * 4]
        offset = self.append_bytes(bytes(blob))
        new_view = {"buffer": 0, "byteOffset": offset, "byteLength": len(blob)}
        if stride != comp * 4:
            new_view["byteStride"] = comp * 4
        self.gltf["bufferViews"].append(new_view)
        new_acc = {
            "bufferView": len(self.gltf["bufferViews"]) - 1,
            "componentType": FLOAT,
            "count": count,
            "type": acc["type"],
        }
        self.gltf["accessors"].append(new_acc)
        return len(self.gltf["accessors"]) - 1

    def root_drift(self, clip_gltf, clip_bin, anim, channel):
        """Max |X|/|Z| of a root-joint translation track, for root-motion
        detection."""
        acc = clip_gltf["accessors"][anim["samplers"][channel["sampler"]]["output"]]
        view = clip_gltf["bufferViews"][acc["bufferView"]]
        base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        comp = COMPONENTS[acc["type"]]
        stride = view.get("byteStride", 0) or comp * 4
        drift = 0.0
        for i in range(acc["count"]):
            at = base + i * stride
            x, _y, z = struct.unpack_from("<fff", clip_bin, at)
            drift = max(drift, abs(x), abs(z))
        return drift

    def graft(self, clip_path, rename=None):
        clip_gltf, clip_bin = read_glb(clip_path)
        clip_names = [str(n.get("name", "")) for n in clip_gltf.get("nodes", [])]
        clip_animations = clip_gltf.get("animations", [])
        if not clip_animations:
            raise ValueError("clip has no animation")
        report = []
        for anim in clip_animations:
            channels = []
            samplers = []
            for ch in anim.get("channels", []):
                target = ch.get("target", {})
                node_idx = target.get("node")
                path_kind = str(target.get("path", ""))
                if node_idx is None or path_kind not in ("rotation", "translation"):
                    continue
                name = clip_names[node_idx]
                if name not in self.name_to_index:
                    raise ValueError(f"clip targets unknown bone {name!r}")
                if path_kind == "translation" and name in self.roots:
                    drift = self.root_drift(clip_gltf, clip_bin, anim, ch)
                    if self.keep_root:
                        report.append(f"{name} translation kept raw (drift {drift:.2f} m)")
                    elif drift >= ROOT_DRIFT_LIMIT:
                        report.append(f"{name} translation dropped (root motion, {drift:.2f} m)")
                        continue
                    else:
                        report.append(f"{name} translation kept (pose, drift {drift:.3f} m)")
                sampler = anim["samplers"][ch["sampler"]]
                in_acc = self.copy_accessor(clip_gltf, clip_bin, sampler["input"])
                out_acc = self.copy_accessor(clip_gltf, clip_bin, sampler["output"])
                samplers.append({
                    "input": in_acc,
                    "output": out_acc,
                    "interpolation": sampler.get("interpolation", "LINEAR"),
                })
                channels.append({
                    "sampler": len(samplers) - 1,
                    "target": {"node": self.name_to_index[name], "path": path_kind},
                })
            if not channels:
                raise ValueError(f"clip {clip_path} produced no channels")
            clip_name = rename if rename else str(anim.get("name", "clip"))
            self.gltf["animations"] = [a for a in self.gltf.get("animations", []) if str(a.get("name", "")) != clip_name]
            self.gltf["animations"].append({
                "name": clip_name,
                "channels": channels,
                "samplers": samplers,
            })
        return report


def main(argv):
    keep_root = "--keep-root" in argv
    append_mode = "--append" in argv
    rename = None
    filtered = []
    for arg in argv:
        if arg in ("--keep-root", "--append"):
            continue
        if arg.startswith("--rename="):
            rename = arg.split("=", 1)[1]
            continue
        filtered.append(arg)
    if len(filtered) < 3:
        print(__doc__)
        return 2
    model_path, clip_paths = filtered[1], filtered[2:]
    model = Model(model_path, keep_root)
    if not append_mode:
        dropped = model.drop_animations()
        if dropped:
            print(f"{model_path}: dropped baked animations {dropped} (corrupt vendor bake)")
    for clip_path in clip_paths:
        try:
            report = model.graft(clip_path, rename=rename)
        except ValueError as exc:
            print(f"{clip_path}: ERROR {exc}")
            return 1
        clip_name = rename if rename else read_glb(clip_path)[0]["animations"][0].get("name", "clip")
        print(f"{clip_path}: grafted clip {clip_name!r}")
        for line in report:
            print(f"  {line}")
    write_glb(model_path, model.gltf, model.bin)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
