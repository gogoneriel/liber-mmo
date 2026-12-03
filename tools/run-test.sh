#!/usr/bin/env bash
# Milestone-1 self test: starts a headless authoritative server and TWO
# headless clients. Passes when each client sees its own pawn AND the other
# player's pawn in the room (players_seen=2 on both sides).
#
#   GODOT=/path/to/Godot_v4.3-stable_win64.exe tools/run-test.sh
#
# (On Windows Git Bash, the console exe works too.)

set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
mkdir -p build

"$GODOT" --headless -- --server > build/test-server.log 2>&1 &
SERVER_PID=$!
sleep 4

"$GODOT" --headless -- --client --autotest --expect-players=2 > build/test-client-a.log 2>&1 &
CLIENT_A_PID=$!
"$GODOT" --headless -- --client --autotest --expect-players=2 > build/test-client-b.log 2>&1 &
CLIENT_B_PID=$!

# Give both clients a generous window to connect, then stop everything.
for _ in $(seq 1 60); do
  if grep -q "selftest: ok" build/test-client-a.log 2>/dev/null \
     && grep -q "selftest: ok" build/test-client-b.log 2>/dev/null; then
    break
  fi
  sleep 1
done

kill "$CLIENT_A_PID" "$CLIENT_B_PID" "$SERVER_PID" 2>/dev/null
wait "$CLIENT_A_PID" "$CLIENT_B_PID" "$SERVER_PID" 2>/dev/null

PASS=true
for log in build/test-client-a.log build/test-client-b.log; do
  if ! grep -q "selftest: ok.*players_seen=2" "$log"; then
    PASS=false
  fi
done

if $PASS; then
  echo "PASS: both clients saw each other's pawn"
  grep "selftest: ok" build/test-client-a.log build/test-client-b.log
else
  echo "FAIL: a client never saw both players"
  echo "--- client A ---"
  cat build/test-client-a.log
  echo "--- client B ---"
  cat build/test-client-b.log
  echo "--- server ---"
  cat build/test-server.log
  exit 1
fi

# Unit tests for the milestone-2 rules modules. The runner skips test
# files that are not merged yet, so this stays green from day one.
if "$GODOT" --headless -s res://scripts/tests/run_tests.gd > build/test-units.log 2>&1; then
  grep "unittests:" build/test-units.log
  exit 0
fi
grep "unittest" build/test-units.log || cat build/test-units.log
exit 1
