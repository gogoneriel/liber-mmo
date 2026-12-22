#!/usr/bin/env bash
# Graft all clip GLBs in <clip_dir> (named idle.glb, walk.glb, strike.glb, hit.glb, death.glb)
# onto <mob.glb>, pin root X/Z via creature_clips.py, import into Godot, and export <out_clips.tres>.
set -euo pipefail

MOB_GLB="$1"
OUT_TRES="$2"
CLIP_DIR="$3"
GODOT_BIN="${GODOT:-$HOME/.local/bin/godot46/Godot_v4.6.3-stable_linux.x86_64}"

python3 - "$CLIP_DIR" <<'PY'
import json, struct, sys, os
d = sys.argv[1]
for fn in sorted(os.listdir(d)):
    if not fn.endswith(".glb"): continue
    name = fn[:-4]
    p = os.path.join(d, fn)
    data = open(p, "rb").read()
    jl = struct.unpack("<I", data[12:16])[0]
    g = json.loads(data[20:20+jl])
    jp = (4 - jl % 4) % 4
    bo = 20 + jl + jp
    bc = b""
    if bo + 8 <= len(data):
        bl = struct.unpack("<I", data[bo:bo+4])[0]
        bc = data[bo+8:bo+8+bl]
    if g.get("animations"):
        g["animations"][0]["name"] = name
        g["animations"] = [g["animations"][0]]
    jb = json.dumps(g, separators=(",", ":")).encode()
    jb += b" " * ((4 - len(jb) % 4) % 4)
    bp = bc + b"\x00" * ((4 - len(bc) % 4) % 4)
    tot = 12 + 8 + len(jb) + (8 + len(bp) if bc else 0)
    with open(p, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, tot))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        if bc:
            f.write(struct.pack("<II", len(bp), 0x004E4942))
            f.write(bp)
PY

CLIPS=()
for name in idle walk run strike hit death; do
	if [[ -f "$CLIP_DIR/${name}.glb" ]]; then
		CLIPS+=("$CLIP_DIR/${name}.glb")
	fi
done

python3 tools/graft_animations.py --keep-root "$MOB_GLB" "${CLIPS[@]}"
python3 tools/creature_clips.py "$MOB_GLB"
rm -f "${MOB_GLB}.import"
"$GODOT_BIN" --headless --path . --import --quit >/dev/null 2>&1 || true

RES_GLB="res://${MOB_GLB#./}"
RES_TRES="res://${OUT_TRES#./}"
"$GODOT_BIN" --headless --path . -s tools/export_clips.gd -- "$RES_GLB" "$RES_TRES"
