#!/usr/bin/env bash
# Deterministic gates for the liber-mmo repo.
#
#   tools/check-gates.sh [base_sha]   (base_sha: also gate the PR diff paths)
#
# Gate 1 — no dangerous calls anywhere in game code (scripts/, scenes/).
# Gate 2 — every file in the content dirs has an allowed extension.
# Gate 3 — when a base sha is given: the change may only touch the allowlist.
#
# These are the same rules the node's game-code provider and the Pain agent
# enforce before a pull request; CI runs them a third time so nothing lands
# on main without passing all three.
set -u
cd "$(dirname "$0")/.."

fail() { echo "GATE FAIL: $*" >&2; exit 1; }

# --- Gate 1: forbidden calls in game code -----------------------------------
# The game needs no shell, no native extensions, no filesystem writes and
# no HTTP: gameplay traffic is the ENet multiplayer peer.
# Carve-out: scripts/voice_peer.gd may use WebRTC* for live party/friend voice
# (SDP/ICE still travel over ENet). HTTPClient / WebSocket stay forbidden.
# Carve-out: scripts/capture.gd may start ffmpeg for a local screenshot clip.
# Carve-out: scripts/wallet_link.gd may call OS.shell_open strictly for the
# pinned LiberWallet Forge URL (`https://wallet.liberether.com/dashboard/game-items`).
# FileAccess, DirAccess, and every other shell call stay forbidden there too.
FORBIDDEN_RE='OS\.(shell_execute|shell_show_in_file_manager|create_process|create_instance|move_file_to_trash)|\.(gdextension|GDEXTENSION)|ClassDB|FileAccess\.|DirAccess\.|HTTPRequest|HTTPClient|WebSocketPeer|StreamPeerTCP|StreamPeerTLS'

hits=$(grep -R -n -E "$FORBIDDEN_RE" scripts scenes \
  --include='*.gd' --include='*.tscn' --include='*.tres' 2>/dev/null || true)
if [ -n "$hits" ]; then
  echo "$hits"
  fail "forbidden call found (shell/native/filesystem/http are not allowed in game code)"
fi

# WebRTC outside the voice peer module is not allowed.
webrtc_hits=$(grep -R -n -E 'WebRTC(PeerConnection|DataChannel|MultiplayerPeer)' scripts scenes \
  --include='*.gd' --include='*.tscn' 2>/dev/null \
  | grep -v 'scripts/voice_peer\.gd:' || true)
if [ -n "$webrtc_hits" ]; then
  echo "$webrtc_hits"
  fail "WebRTC is only allowed in scripts/voice_peer.gd (live voice carve-out)"
fi

# ffmpeg for local PNG-adjacent recording. Nowhere else may start a process.
capture_hits=$(grep -R -n -E 'OS\.(execute|execute_with_pipe)\b' scripts scenes \
  --include='*.gd' --include='*.tscn' --include='*.tres' 2>/dev/null \
  | grep -v 'scripts/capture\.gd:' || true)
if [ -n "$capture_hits" ]; then
  echo "$capture_hits"
  fail "OS.execute is only allowed in scripts/capture.gd (local capture carve-out)"
fi

# Opening LiberWallet Forge in the player's default browser. Nowhere else may call OS.shell_open.
shell_open_hits=$(grep -R -n -E 'OS\.shell_open\b' scripts scenes \
  --include='*.gd' --include='*.tscn' --include='*.tres' 2>/dev/null \
  | grep -v 'scripts/wallet_link\.gd:' || true)
if [ -n "$shell_open_hits" ]; then
  echo "$shell_open_hits"
  fail "OS.shell_open is only allowed in scripts/wallet_link.gd (LiberWallet Forge carve-out)"
fi
if [ -f scripts/wallet_link.gd ] && ! grep -qF 'const FORGE_BASE_URL := "https://wallet.liberether.com/dashboard/game-items"' scripts/wallet_link.gd; then
  fail "scripts/wallet_link.gd must pin FORGE_BASE_URL to https://wallet.liberether.com/dashboard/game-items"
fi

# The recorder must run the same on Windows and Linux: no POSIX-only helpers.
posix_hits=$(grep -n -E '"(mkfifo|dd|rm|test|cmd|del)"|/usr/bin/|/bin/sh' scripts/capture.gd scripts/capture_rules.gd 2>/dev/null \
  | grep -v 'const POSIX_ONLY' || true)
if [ -n "$posix_hits" ]; then
  echo "$posix_hits"
  fail "capture must not depend on POSIX-only commands (mkfifo/dd/rm/test)"
fi

# --- Gate 2: allowed extensions per content dir ------------------------------
bad_ext()
{
  # $1 = dir, $2 = allowed extension regex
  local f
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    case "$f" in */.gitkeep) continue ;; esac
    if ! printf '%s' "$f" | grep -qE "$2"; then
      echo "$f"
    fi
  done < <(find "$1" -type f 2>/dev/null | grep -v -e '\.import$' -e '\.uid$' || true)
}

violations="$(bad_ext scripts   '\.gd$')"
violations="$violations$(bad_ext scenes '\.tscn$')"
violations="$violations$(bad_ext docs/design '\.(md|jpg|jpeg|png)$')"
# assets/: Godot imports, CC0 sources and the credits file.
violations="$violations$(bad_ext assets '\.(md|png|jpg|jpeg|webp|svg|ogg|wav|mp3|ttf|otf|tres|mesh|obj|glb|gltf|import)$')"
violations="$(printf '%s' "$violations" | grep -v '^$' || true)"
if [ -n "$violations" ]; then
  echo "$violations"
  fail "file with a disallowed extension inside a content dir"
fi

# --- Gate 2b: scene paths and the Tower respawn step -------------------------
# A scene change to a file that does not exist fails silently in play (ESC
# "Back to Main Menu" once did nothing). Every res://scenes/*.tscn named in a
# script must exist.
while IFS= read -r ref; do
  [ -z "$ref" ] && continue
  [ -f "${ref#res://}" ] || fail "script names a scene that does not exist: $ref"
done < <(grep -R -h -o -E 'res://scenes/[A-Za-z0-9_./-]+\.tscn' scripts 2>/dev/null | sort -u)

# Deaths are individual in the open Tower; its server frame must run the
# respawn step or a dead player stays down forever.
tower_frame="$(awk '/^func _server_frame\(/{f=1} f&&/^\tif tower:/{t=1} t{print} t&&/^\t\treturn$/{exit}' scripts/game.gd)"
printf '%s' "$tower_frame" | grep -q '_server_respawn_step' \
  || fail "the Tower branch of Game._server_frame never calls _server_respawn_step"

# --- Gate 3 (optional): PR diff path allowlist --------------------------------
if [ "${1:-}" != "" ]; then
  BASE="$1"
  ALLOWED_RE='^(scripts/|scenes/|docs/design/|assets/|\.github/|tools/|bots/|docs/|\.cursor/skills/)(.*)$|^(README\.md|LICENSE|\.gitignore|project\.godot|export_presets\.cfg|AGENTS\.md)$'
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    if ! printf '%s' "$f" | grep -qE "$ALLOWED_RE"; then
      fail "pull request touches a path outside the allowlist: $f"
    fi
  done < <(git diff --name-only "$BASE"...HEAD 2>/dev/null || git diff --name-only "$BASE" HEAD 2>/dev/null || echo '__missing_base__')
fi

echo "PASS: gates clean (no forbidden calls, extensions allowed$( [ "${1:-}" != "" ] && echo ', diff paths allowed' ))"
exit 0
