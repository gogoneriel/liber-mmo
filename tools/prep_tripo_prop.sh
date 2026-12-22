#!/usr/bin/env bash
# Download a Tripo GLB URL, decode meshopt/quantization for Godot 4.6, cap size,
# and prune disconnected floating clusters.
set -euo pipefail

if [[ $# -lt 2 ]]; then
	echo "Usage: $0 <download_url> <output.glb>" >&2
	exit 2
fi

URL="$1"
OUT="$2"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -sSL "$URL" -o "$TMP_DIR/raw.glb"
npx --yes @gltf-transform/cli copy "$TMP_DIR/raw.glb" "$TMP_DIR/decoded.glb" >/dev/null
npx --yes @gltf-transform/cli dequantize "$TMP_DIR/decoded.glb" "$TMP_DIR/deq.glb" >/dev/null

SIZE_BYTES=$(stat -c%s "$TMP_DIR/deq.glb")
if (( SIZE_BYTES > 3500000 )); then
	npx --yes @gltf-transform/cli resize "$TMP_DIR/deq.glb" "$TMP_DIR/res.glb" --width 1024 --height 1024 >/dev/null
	npx --yes @gltf-transform/cli simplify "$TMP_DIR/res.glb" "$TMP_DIR/simp.glb" --ratio 0.12 --error 0.003 >/dev/null
	npx --yes @gltf-transform/cli dequantize "$TMP_DIR/simp.glb" "$TMP_DIR/final.glb" >/dev/null
else
	cp "$TMP_DIR/deq.glb" "$TMP_DIR/final.glb"
fi

mkdir -p "$(dirname "$OUT")"
cp "$TMP_DIR/final.glb" "$OUT"
python3 tools/prune_mesh_clusters.py "$OUT" >/dev/null 2>&1 || true
rm -f "${OUT}.import"
ls -lh "$OUT"
