#!/usr/bin/env bash
# Graft standalone Tripo retargeted skeleton clip GLBs onto a rigged mob GLB,
# pin root X/Z via creature_clips.py, import into Godot, and export sidecar *_clips.tres.
# Usage: tools/graft_mob_clips.sh <mob.glb> <out_clips.tres> idle=<url> walk=<url> ...
set -euo pipefail

if [[ $# -lt 3 ]]; then
	echo "Usage: $0 <mob.glb> <out_clips.tres> clip1=url1 [clip2=url2 ...]" >&2
	exit 2
fi

MOB_GLB="$1"
OUT_TRES="$2"
shift 2

GODOT_BIN="${GODOT:-$HOME/.local/bin/godot46/Godot_v4.6.3-stable_linux.x86_64}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

GRAFT_ARGS=()
for pair in "$@"; do
	NAME="${pair%%=*}"
	URL="${pair#*=}"
	RAW="$TMP_DIR/${NAME}_raw.glb"
	NAMED="$TMP_DIR/${NAME}.glb"
	curl -sSL "$URL" -o "$RAW"
	# Set animation[0].name directly to target clip name without touching binary data
	python3 - "$RAW" "$NAMED" "$NAME" <<'PY'
import json, struct, sys
src, dst, target_name = sys.argv[1], sys.argv[2], sys.argv[3]
with open(src, "rb") as f:
    data = f.read()
json_len = struct.unpack("<I", data[12:16])[0]
gltf = json.loads(data[20:20+json_len])
json_pad = (4 - json_len % 4) % 4
bin_off = 20 + json_len + json_pad
bin_chunk = b""
if bin_off + 8 <= len(data):
    bin_len = struct.unpack("<I", data[bin_off:bin_off+4])[0]
    bin_chunk = data[bin_off+8:bin_off+8+bin_len]
if gltf.get("animations"):
    gltf["animations"][0]["name"] = target_name
    gltf["animations"] = [gltf["animations"][0]]
jb = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
jb += b" " * ((4 - len(jb) % 4) % 4)
bp = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
total = 12 + 8 + len(jb) + (8 + len(bp) if bin_chunk else 0)
with open(dst, "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, total))
    f.write(struct.pack("<II", len(jb), 0x4E4F534A))
    f.write(jb)
    if bin_chunk:
        f.write(struct.pack("<II", len(bp), 0x004E4942))
        f.write(bp)
PY
	GRAFT_ARGS+=("$NAMED")
done

python3 tools/graft_animations.py --keep-root "$MOB_GLB" "${GRAFT_ARGS[@]}"
python3 tools/creature_clips.py "$MOB_GLB"
rm -f "${MOB_GLB}.import"
"$GODOT_BIN" --headless --path . --import --quit >/dev/null 2>&1 || true

RES_GLB="res://${MOB_GLB#./}"
RES_TRES="res://${OUT_TRES#./}"
"$GODOT_BIN" --headless --path . -s tools/export_clips.gd -- "$RES_GLB" "$RES_TRES"
ls -lh "$MOB_GLB" "$OUT_TRES"
