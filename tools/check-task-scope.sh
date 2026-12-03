#!/usr/bin/env bash
# Unattended-merge scope check (contract: docs/design/build-loop.md).
#
#   tools/check-task-scope.sh <head_ref> <base_sha>
#
#   node/<task-id>-a<attempt>  the diff may only touch that task's target files
#   queue/<date>               the diff may only touch backlog.md and the test
#                              runner's registration list
#   anything else              not this contract's business; a human merges it
set -u
cd "$(dirname "$0")/.."

REF="${1:-}"
BASE="${2:-}"

fail() { echo "SCOPE FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: task scope clean ($*)"; exit 0; }

[ -n "$REF" ] || fail "missing head ref"
[ -n "$BASE" ] || fail "missing base sha"

diff_files() {
  git diff --name-only "$BASE...HEAD" 2>/dev/null \
    || git diff --name-only "$BASE" HEAD 2>/dev/null \
    || fail "cannot diff against $BASE"
}

case "$REF" in
  node/*)
    TASK_ID="${REF#node/}"
    TASK_ID="${TASK_ID%%-a*}"
    TARGETS="$(awk -v id="$TASK_ID" '
        index($0, "## " id) == 1 { in_sec = 1; next }
        in_sec && /^## / { exit }
        in_sec && index($0, "- target:") == 1 { print }
      ' docs/design/backlog.md | grep -o '`[^`]*`' | tr -d '`')"
    [ -n "$TARGETS" ] || fail "task $TASK_ID has no target line in docs/design/backlog.md"
    BAD=0
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      ok=0
      while IFS= read -r t; do
        [ -z "$t" ] && continue
        if [ "$f" = "$t" ]; then ok=1; break; fi
      done <<< "$TARGETS"
      if [ "$ok" != 1 ]; then
        echo "outside target: $f"
        BAD=1
      fi
    done < <(diff_files)
    [ "$BAD" = 0 ] || fail "node branch $REF touched files beyond the target of $TASK_ID"
    pass "node branch $REF matches the target of $TASK_ID"
    ;;
  queue/*)
    BAD=0
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      case "$f" in
        docs/design/backlog.md|scripts/tests/run_tests.gd) ;;
        *) echo "outside refill scope: $f"; BAD=1 ;;
      esac
    done < <(diff_files)
    [ "$BAD" = 0 ] || fail "queue branch $REF may only add backlog tasks and register test paths"
    pass "queue branch $REF only touches the task queue"
    ;;
  *)
    pass "branch $REF is not a node/ or queue/ branch; the scope check does not apply"
    ;;
esac
