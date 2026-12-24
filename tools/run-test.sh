#!/usr/bin/env bash
# Headless tests for liber-mmo.
#
#   tools/run-test.sh              -> legacy players_seen=2 check + unit runner
#   tools/run-test.sh scenarios    -> the twelve headless scenarios (M2 + class)
#   tools/run-test.sh tower-pvp    -> only the Infinity Tower PvP scenario
#   tools/run-test.sh mmorpg       -> only the unified MMORPG server scenario
#   tools/run-test.sh netheriel-quests -> only the Netheriel quest-chain scenario
#   tools/run-test.sh all          -> everything
#
#   GODOT=/path/to/Godot tools/run-test.sh
#
# A fresh checkout has no .godot class cache. Import once so class_name
# modules exist before the server and the unit runner start.

set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
MODE="${1:-default}"
mkdir -p build
"$GODOT" --headless --import

run_legacy() {
  "$GODOT" --headless -- --server > build/test-server.log 2>&1 &
  SERVER_PID=$!
  sleep 4

  "$GODOT" --headless -- --client --autotest --expect-players=2 > build/test-client-a.log 2>&1 &
  CLIENT_A_PID=$!
  "$GODOT" --headless -- --client --autotest --expect-players=2 > build/test-client-b.log 2>&1 &
  CLIENT_B_PID=$!

  # The own-mesh classes preload multi-megabyte glbs. On a slow runner the
  # second client is still loading those meshes after the first has already
  # printed, so the wait has to cover the slower of the two.
  for _ in $(seq 1 240); do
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
}

run_units() {
  if "$GODOT" --headless -s res://scripts/tests/run_tests.gd > build/test-units.log 2>&1; then
    grep "unittests:" build/test-units.log
    return 0
  fi
  grep "unittest" build/test-units.log || cat build/test-units.log
  return 1
}

# run_scenario <name> <budget_seconds> <client_a_extra> <client_b_extra|-> \
#              <pass_line> <server_args...>
run_scenario() {
  local name="$1"; shift
  local budget="$1"; shift
  local client_a_extra="$1"; shift
  local client_b_extra="$1"; shift
  local pass_line="$1"; shift

  "$GODOT" --headless -- --server --autotest "$@" > "build/scn-$name-server.log" 2>&1 &
  local server_pid=$!
  local up=false
  for _ in $(seq 1 40); do
    if grep -q "listening" "build/scn-$name-server.log" 2>/dev/null; then
      up=true
      break
    fi
    sleep 0.25
  done
  if ! $up; then
    echo "FAIL: $name — server never started"
    cat "build/scn-$name-server.log"
    kill "$server_pid" 2>/dev/null
    return 1
  fi

  # shellcheck disable=SC2086
  "$GODOT" --headless -- --client --scenario="$name" --faction=aethor --name="Arb1" $client_a_extra \
    > "build/scn-$name-a.log" 2>&1 &
  local client_a_pid=$!
  local client_b_pid=""
  if [ "$client_b_extra" != "-" ]; then
    # shellcheck disable=SC2086
    "$GODOT" --headless -- --client --scenario="$name" --faction=drakhar --name="Roc1" $client_b_extra \
      > "build/scn-$name-b.log" 2>&1 &
    client_b_pid=$!
  fi

  # Poll the verifier client for its selftest line within the budget.
  local passed=false
  for _ in $(seq 1 $((budget * 4))); do
    if grep -q "selftest:" "build/scn-$name-a.log" 2>/dev/null; then
      break
    fi
    sleep 0.25
  done
  if grep -qF "$pass_line" "build/scn-$name-a.log" 2>/dev/null; then
    passed=true
  fi

  # Give a moment for the companion log to settle, then stop everything.
  sleep 1
  kill "$client_a_pid" "$client_b_pid" "$server_pid" 2>/dev/null
  wait "$client_a_pid" "$client_b_pid" "$server_pid" 2>/dev/null

  if $passed; then
    echo "PASS: $name"
    grep "selftest:" "build/scn-$name-a.log"
  else
    echo "FAIL: $name"
    echo "--- verifier client ---"
    cat "build/scn-$name-a.log"
    if [ "$client_b_extra" != "-" ]; then
      echo "--- companion client ---"
      cat "build/scn-$name-b.log"
    fi
    echo "--- server ---"
    cat "build/scn-$name-server.log"
    return 1
  fi
}

run_scenarios() {
  local failed=0

  run_scenario combat 30 "" "" \
    "selftest: combat victim_hp=0 attacker_hp=100 swings=4" || failed=1
  run_scenario respawn 45 "" "" \
    "selftest: respawn hp=75 invuln=held" || failed=1
  run_scenario capture 40 "" "" \
    "selftest: capture control=100 score=6-0" || failed=1
  run_scenario match-time 40 "" "" \
    "selftest: match-time ok" --match-seconds=20 || failed=1
  if grep -q "match: end winner=draw reason=draw score=0-0" build/scn-match-time-server.log \
     && [ "$(grep -c 'match: start seconds=20' build/scn-match-time-server.log)" -ge 2 ]; then
    echo "PASS: match-time server lines"
  else
    echo "FAIL: match-time server lines"
    grep "match:" build/scn-match-time-server.log
    failed=1
  fi
  run_scenario match-tiebreak 60 "" "" \
    "selftest: match-tiebreak ok" --match-seconds=40 || failed=1
  if grep -q "match: end winner=drakhar reason=relic score=5-5" build/scn-match-tiebreak-server.log; then
    echo "PASS: match-tiebreak server line"
  else
    echo "FAIL: match-tiebreak server line"
    grep "match:" build/scn-match-tiebreak-server.log
    failed=1
  fi
  run_scenario match-points 200 "" "" \
    "selftest: match-points ok" || failed=1
  if grep -q "match: end winner=aethor reason=points score=15-0" build/scn-match-points-server.log; then
    echo "PASS: match-points server line"
  else
    echo "FAIL: match-points server line"
    grep "match:" build/scn-match-points-server.log
    failed=1
  fi

  for class in paladin warrior assassin archer white_mage black_mage; do
    run_scenario "class-$class" 20 "--class=$class" "-" \
      "selftest: class ok class=$class" || failed=1
  done
  run_scenario jump 20 "" "-" \
    "selftest: jump double_ok=1 landed_ok=1" || failed=1
  run_scenario sprint 20 "" "-" \
    "selftest: sprint ok" || failed=1
  run_scenario mob 45 "--class=black_mage --shards=3" "-" \
    "selftest: mob kill=1 hitback=1 respawn=1" --mobs || failed=1

  # The basic-arrow addendum: the marked enemy takes the archer's basic
  # attack at range, and every class proves its own reach up close.
  for class in archer white_mage black_mage; do
    run_scenario aim 60 "--class=$class" "-" \
      "selftest: aim class=$class far=1 near=1" --mobs || failed=1
  done
  for class in paladin warrior assassin; do
    run_scenario aim 60 "--class=$class" "-" \
      "selftest: aim class=$class far=0 near=1" --mobs || failed=1
  done

  # Castle Main Square peacetime hub scenarios (1v1 wager duel, 2-step trade, Auction House).
  run_scenario castle-duel 45 "" "" \
    "selftest: castle-duel ok wager=100 gold=600 nonlethal=1" --castle || failed=1
  run_scenario castle-trade 35 "" "" \
    "selftest: castle-trade ok gold=400 shards=7" --castle || failed=1
  run_scenario castle-auction 35 "" "" \
    "selftest: castle-auction ok fee=10 gold=690 mail_claimed=1" --castle || failed=1

  # Voice notes + live voice wiring and the codec pipeline (no real mic needed).
  run_scenario chat-voice-ui 20 "" "-" \
    "selftest: chat-voice-ui ok voice_notes=1 voice_ui=1 codec=1" || failed=1

  # Infinity Tower PvP (UDP 7779): Rocket-style and Arbone-style pawns spawn
  # inside the Alquimista Safe Zone, cannot harm each other there, and can
  # once both are outside it. Needs its own server flags and --tower clients.
  run_scenario tower-pvp 60 "--tower --tower-pvp" "--tower --tower-pvp" \
    "selftest: tower-pvp ok mode=pvp safe=1 hostile=1" --tower --tower-pvp || failed=1

  # Unified MMORPG server (--mmorpg): castle -> NPC quest -> hunting-zone
  # portal -> mob kill (XP + quest kill + loot drop) -> pickup -> back home.
  run_mmorpg || failed=1
  # The -1500 Netheriel campaign chain: trainer talk -> turn-in -> chain
  # unlock -> locked-quest gating on a fresh character.
  run_netheriel_quests || failed=1

  # Weekly Sunday Castle War (--mmorpg): 500g guild enlistment -> roster lock ->
  # ZONE_WAR entry -> 3-nation relic capture + superchat -> payout + +20% buff.
  run_castle_war || failed=1

  if [ "$failed" -ne 0 ]; then
    exit 1
  fi
}

run_mmorpg() {
  run_scenario mmorpg 120 "--class=warrior --hunt-zones" "-" \
    "selftest: mmorpg ok" --mmorpg --hunt-zones
}

run_netheriel_quests() {
  run_scenario netheriel-quests 90 "--class=warrior" "-" \
    "selftest: netheriel-quests ok" --mmorpg
}

run_castle_war() {
  run_scenario castle-war 60 "" "-" \
    "selftest: castle-war ok" --mmorpg
}

case "$MODE" in
  default)
    run_legacy
    run_units
    ;;
  scenarios)
    run_scenarios
    ;;
  mmorpg)
    run_mmorpg
    ;;
  netheriel-quests)
    run_netheriel_quests
    ;;
  castle-war)
    run_castle_war
    ;;
  tower-pvp)
    run_scenario tower-pvp 60 "--tower --tower-pvp" "--tower --tower-pvp" \
      "selftest: tower-pvp ok mode=pvp safe=1 hostile=1" --tower --tower-pvp
    ;;
  all)
    run_legacy
    run_units
    run_scenarios
    ;;
  *)
    echo "usage: tools/run-test.sh [default|scenarios|tower-pvp|mmorpg|netheriel-quests|all]"
    exit 2
    ;;
esac
