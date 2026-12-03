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
# no HTTP: the only network is the ENet multiplayer peer.
FORBIDDEN_RE='OS\.(execute|execute_with_pipe|shell_execute|shell_open|shell_show_in_file_manager|create_process|create_instance|move_file_to_trash)|\.(gdextension|GDEXTENSION)|ClassDB|FileAccess\.|DirAccess\.|HTTPRequest|HTTPClient|WebSocketPeer|StreamPeerTCP|StreamPeerTLS'

hits=$(grep -R -n -E "$FORBIDDEN_RE" scripts scenes \
  --include='*.gd' --include='*.tscn' --include='*.tres' 2>/dev/null || true)
if [ -n "$hits" ]; then
  echo "$hits"
  fail "forbidden call found (shell/native/filesystem/http are not allowed in game code)"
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
