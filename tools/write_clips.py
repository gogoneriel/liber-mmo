#!/usr/bin/env python3
"""Write polished clips into a rigged GLB, replacing its animations.

Why this exists: tools/polish_clips.gd builds a class body's final clips in
Godot, where the skeleton math lives, and saves them as JSON. The game
loads its clips from the body GLB (and from the `*_clips.tres` sidecar
that tools/export_clips.gd makes from that GLB), so the JSON has to go
back into the file.

Usage:
    python tools/write_clips.py <raw.glb> <clips.json> <out.glb>
    python tools/write_clips.py <body.glb> <clips.json> <out.glb> append

`append` keeps every animation the JSON does not name, and replaces the
ones it does. A Hook pass uses it so idle, walk, run, strike, hit, death
and jump stay byte-for-byte the clips already in the body.

Every clip gets one shared time accessor and one rotation track per bone,
plus a translation track on the hips. Bones are matched by name; Godot
writes `mixamorig_Hips` where the GLB says `mixamorig:Hips`. The model's
old animations are dropped and the binary chunk is rebuilt without their
bytes. Exits non-zero on a bone the model does not have.
"""

import json
import struct
import sys

MAGIC = 0x46546C67
JSON_TYPE = 0x4E4F534A
BIN_TYPE = 0x004E4942
FLOAT = 5126
CLIP_ORDER = ["idle", "walk", "run", "strike", "hit", "death", "jump", "hook"]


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
    return gltf, data[bin_off + 8:bin_off + 8 + bin_len]


def write_glb(path, gltf, bin_chunk):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    with open(path, "wb") as handle:
        handle.write(struct.pack("<III", MAGIC, 2, 12 + 8 + len(json_bytes) + 8 + len(bin_padded)))
        handle.write(struct.pack("<II", len(json_bytes), JSON_TYPE))
        handle.write(json_bytes)
        handle.write(struct.pack("<II", len(bin_padded), BIN_TYPE))
        handle.write(bin_padded)


def drop_animations(gltf, bin_chunk, keep_names=None):
    """Remove animations and every accessor and view only they used,
    then rebuild the binary chunk without those bytes.

    keep_names, when set, keeps those animations and drops the rest of
    the animation list. None drops every animation."""
    used_acc = set()

    def walk(node):
        if isinstance(node, dict):
            for key, value in node.items():
                if key in ("indices", "inverseBindMatrices", "input", "output") and isinstance(value, int):
                    used_acc.add(value)
                elif key in ("attributes",) and isinstance(value, dict):
                    used_acc.update(value.values())
                elif key == "targets" and isinstance(value, list):
                    for target in value:
                        used_acc.update(target.values())
                else:
                    walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    if keep_names is None:
        dropped = [str(a.get("name")) for a in gltf.get("animations", [])]
        gltf["animations"] = []
    else:
        dropped = [str(a.get("name")) for a in gltf.get("animations", []) if str(a.get("name")) not in keep_names]
        gltf["animations"] = [a for a in gltf.get("animations", []) if str(a.get("name")) in keep_names]
    walk({key: value for key, value in gltf.items() if key not in ("accessors", "bufferViews", "buffers")})
    accessors = gltf.get("accessors", [])
    acc_map = {}
    kept_acc = []
    for index, acc in enumerate(accessors):
        if index in used_acc:
            acc_map[index] = len(kept_acc)
            kept_acc.append(acc)
    used_views = {acc["bufferView"] for acc in kept_acc if "bufferView" in acc}
    for image in gltf.get("images", []):
        if "bufferView" in image:
            used_views.add(image["bufferView"])
    views = gltf.get("bufferViews", [])
    view_map = {}
    kept_views = []
    out = bytearray()
    for index, view in enumerate(views):
        if index not in used_views:
            continue
        while len(out) % 4:
            out.append(0)
        start = view.get("byteOffset", 0)
        fresh = dict(view)
        fresh["byteOffset"] = len(out)
        out.extend(bin_chunk[start:start + view["byteLength"]])
        view_map[index] = len(kept_views)
        kept_views.append(fresh)
    for acc in kept_acc:
        if "bufferView" in acc:
            acc["bufferView"] = view_map[acc["bufferView"]]
    for image in gltf.get("images", []):
        if "bufferView" in image:
            image["bufferView"] = view_map[image["bufferView"]]

    def remap(node):
        if isinstance(node, dict):
            for key, value in list(node.items()):
                if key in ("indices", "inverseBindMatrices", "input", "output") and isinstance(value, int):
                    node[key] = acc_map[value]
                elif key == "attributes" and isinstance(value, dict):
                    node[key] = {name: acc_map[i] for name, i in value.items()}
                elif key == "targets" and isinstance(value, list):
                    node[key] = [{name: acc_map[i] for name, i in target.items()} for target in value]
                else:
                    remap(value)
        elif isinstance(node, list):
            for value in node:
                remap(value)

    remap({key: value for key, value in gltf.items() if key not in ("accessors", "bufferViews", "buffers")})
    gltf["accessors"] = kept_acc
    gltf["bufferViews"] = kept_views
    return dropped, out


def main(argv):
    if len(argv) not in (4, 5) or (len(argv) == 5 and argv[4] != "append"):
        print(__doc__)
        return 2
    append = len(argv) == 5
    gltf, bin_chunk = read_glb(argv[1])
    with open(argv[2], encoding="utf-8") as handle:
        clips = json.load(handle)["clips"]
    if append:
        keep = {str(a.get("name")) for a in gltf.get("animations", [])} - set(clips)
        dropped, out = drop_animations(gltf, bin_chunk, keep)
    else:
        dropped, out = drop_animations(gltf, bin_chunk)
    node_of = {}
    for index, node in enumerate(gltf["nodes"]):
        node_of[str(node.get("name", "")).replace(":", "_")] = index

    def accessor(values, kind):
        comp = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[kind]
        while len(out) % 4:
            out.append(0)
        gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(out), "byteLength": len(values) * comp * 4})
        for value in values:
            out.extend(struct.pack("<%df" % comp, *([value] if comp == 1 else value)))
        entry = {"bufferView": len(gltf["bufferViews"]) - 1, "componentType": FLOAT,
                 "count": len(values), "type": kind}
        if kind == "SCALAR":
            entry["min"] = [min(values)]
            entry["max"] = [max(values)]
        gltf["accessors"].append(entry)
        return len(gltf["accessors"]) - 1

    names = [name for name in CLIP_ORDER if name in clips] + sorted(set(clips) - set(CLIP_ORDER))
    for name in names:
        clip = clips[name]
        count = len(clip["hips"])
        if count < 2:
            raise ValueError("clip %s has fewer than two frames" % name)
        times = [clip["length"] * i / (count - 1) for i in range(count)]
        time_acc = accessor(times, "SCALAR")
        channels = []
        samplers = []
        for bone, keys in clip["rotations"].items():
            if bone not in node_of:
                raise ValueError("clip %s moves a bone the model lacks: %s" % (name, bone))
            if len(keys) != count:
                raise ValueError("clip %s: %s has %d keys, expected %d" % (name, bone, len(keys), count))
            # Keep neighbours on the same side of the sphere so the
            # importer's linear blend never takes the long way round.
            fixed = [keys[0]]
            for key in keys[1:]:
                last = fixed[-1]
                if sum(a * b for a, b in zip(last, key)) < 0.0:
                    key = [-v for v in key]
                fixed.append(key)
            samplers.append({"input": time_acc, "output": accessor(fixed, "VEC4"), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": node_of[bone], "path": "rotation"}})
        hips = clip["hips_bone"]
        if hips not in node_of:
            raise ValueError("clip %s: no hips bone %s" % (name, hips))
        samplers.append({"input": time_acc, "output": accessor(clip["hips"], "VEC3"), "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": node_of[hips], "path": "translation"}})
        gltf["animations"].append({"name": name, "channels": channels, "samplers": samplers})
        print("%s: %s %.3f s, %d keys, %d tracks" % (argv[3], name, clip["length"], count, len(channels)))
    gltf["buffers"][0]["byteLength"] = len(out)
    write_glb(argv[3], gltf, bytes(out))
    if dropped:
        print("%s: replaced raw clips %s" % (argv[3], dropped))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except (ValueError, OSError, KeyError) as exc:
        print("write_clips: ERROR %s" % exc)
        sys.exit(1)
