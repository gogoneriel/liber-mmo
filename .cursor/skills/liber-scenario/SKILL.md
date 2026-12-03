---
name: liber-scenario
description: >-
  Write or run a LiberEther headless scenario. Use when adding a selftest,
  a waypoint client, --scenario, or a class check in liber-mmo.
disable-model-invocation: true
---

# Liber scenario

A scenario is a headless client. It holds W, A, S, D, or `1` until a position check, prints one `selftest:` line, and exits 0. Failure prints `selftest: fail {name}` and exits 1.

## Field

The relic plinth has radius 3 and collides. A path that crosses z stays at `|x| >= 4`. Fights stay in the open near the Rocket wall, around z = -40.

## Harness

- Do not add a scenario to `tools/run-test.sh` until the code it checks exists.
- The no-scenario autotest stays `players_seen=2`.
- Class specs live in [docs/design/classes.md](docs/design/classes.md). They are not in the harness until `--class=` exists.
- Milestone 2 rows stay `combat`, `respawn`, `capture`, `match-time`, `match-tiebreak`, and `match-points`. Do not replace them.
