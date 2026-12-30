# Backlog — milestone 2 build queue

Operational queue for the build run. Cursor maintains this file; Pain
picks the node tasks and feeds them to the LiberEther nodes; the repo CI
is the final gate for every result. The full contract is in
[`build-loop.md`](build-loop.md).

Rules for readers:

- The live state (queued, claimed, merged, dropped, attempts, pull
  request links) lives in the wallet task feed, exposed as `tasks` in
  `GET https://wallet.liberether.com/api/game-build/roadmap`. Git holds
  only the approved briefs and the finished code.
- A task is workable only when `owner: node`, `status: ready`, none of
  its `target:` files exist on `main`, and every `depends:` task already
  has its targets on `main`. Anything else is not workable.
- Pain enqueues one job per workable task (oldest ID first) that has no
  open job or pull request, and merges the result on branch
  `node/<task-id>-a<attempt>` only when CI, `tools/check-task-scope.sh`,
  and Konan's review all pass. One merge at a time.
- A rejected result goes back to the queue, at most 3 attempts, then the
  task is marked dropped in the feed and Cursor rewrites the brief.
- `roadmap:` names the live roadmap item a task belongs to. Only items
  with `status: building` are worked.
- `context:` names the repo files Pain sends with the brief so a small
  model sees the conventions instead of guessing.
- The numbers below are the rule. They come from
  [`milestone-2.md`](milestone-2.md). Do not tune them in a task.
- Nation display names are copied from [`vision.md`](vision.md) only.
  Rocket, Arbone, and Uni. Codes in this queue stay `aethor`, `drakhar`,
  and `uni`.

## M2-01 — skill data table (node)

- owner: node
- status: ready
- target: `scripts/skill_data.gd` + `scripts/tests/test_skill_data.gd`
- roadmap: m2Combat
- context: `docs/design/build-loop.md`
- depends: none
- brief: Create `scripts/skill_data.gd`, a `class_name SkillData extends
  RefCounted` script with only static content, no scene tree, no state.
  It exposes the 10 skill-bar slots. Constants: `MAX_HP := 100`,
  `ATTACK_DAMAGE := 25`, `ATTACK_RANGE := 2.5`, `ATTACK_ARC_DOT := 0.5`,
  `ATTACK_COOLDOWN := 0.8`, `SLOT_COUNT := 10`.
  Static func `get_slot(index: int) -> Dictionary`: index 0 returns
  `{"name": "Golpe", "active": true, "damage": 25, "range": 2.5,
  "arc_dot": 0.5, "cooldown": 0.8}`; indexes 1 to 9 return
  `{"name": "", "active": false}`. Static func `first_active() -> int`
  returns 0. Invalid index (outside 0..9) returns an empty Dictionary.
  Also create `scripts/tests/test_skill_data.gd` with
  `static func run() -> Dictionary` returning
  `{"pass": bool, "failures": [String]}` covering: slot 0 active with the
  exact constants above; slots 1-9 inactive; index -1 and 10 empty.
- acceptance: gates clean; unit test passes; no scene tree access; typed
  GDScript; the file compiles standalone (`godot --headless --check-only`
  style, no preload of game scenes).

## M2-02 — combat rules (node)

- owner: node
- status: ready
- target: `scripts/combat_rules.gd` + `scripts/tests/test_combat_rules.gd`
- roadmap: m2Combat
- context: `docs/design/build-loop.md`
- depends: none
- brief: Create `scripts/combat_rules.gd`, `class_name CombatRules extends
  RefCounted`, pure static logic, no scene tree. Melee swing resolution for
  the server. Static funcs: `can_accept(now: float, next_allowed: float,
  alive: bool, phase_running: bool) -> bool` (true only when alive and
  `now >= next_allowed` and `phase_running`); `facing(yaw: float) ->
  Vector2` returning `Vector2(sin(yaw), cos(yaw))`;
  `in_arc_and_range(attacker_pos: Vector3, attacker_yaw: float,
  target_pos: Vector3) -> bool` — XZ plane only, center to center, true
  when distance <= 2.5, and distance < 0.001 counts as a hit without the
  arc test, otherwise `dot(facing, normalize(target - attacker).xz) >= 0.5`
  must also hold; `apply_damage(hp: int) -> int` returning
  `max(0, hp - 25)`; `resolve(attacker_id: int, attacker_pos: Vector3,
  attacker_yaw: float, attacker_faction: String, targets: Array) ->
  Array` — each target is `{"id": int, "pos": Vector3, "faction": String,
  "alive": bool, "invuln": bool}`; returns the ids hit, ascending by id;
  a target is hit when alive, not invuln, faction differs, and
  `in_arc_and_range` passes. Also create
  `scripts/tests/test_combat_rules.gd` with `static func run() ->
  Dictionary` covering: 100 -> 75 -> 50 -> 25 -> 0 over four
  `apply_damage` calls; range 2.5 passes and 2.6 fails on the XZ plane;
  120-degree arc (dot 0.5 boundary) passes in front, fails behind; distance
  under 0.001 hits without arc; invuln, dead, and same-faction targets are
  never hit; `resolve` returns ids ascending.
- acceptance: gates clean; unit test passes; Y is ignored everywhere;
  no float drift at the 2.5 boundary (use <=).

## M2-03 — relic rules (node)

- owner: node
- status: ready
- target: `scripts/relic_rules.gd` + `scripts/tests/test_relic_rules.gd`
- roadmap: m2Relic
- context: `docs/design/build-loop.md`
- depends: none
- brief: Create `scripts/relic_rules.gd`, `class_name RelicRules extends
  RefCounted`, pure static logic. One control float in [-100, 100]:
  positive Arbone, negative Rocket. Constants: `RELIC_RADIUS := 8.0`,
  capture speed per attacker count `SPEEDS := [10.0, 15.0, 18.0, 20.0]`
  (points per second for 1/2/3, and 4-or-more clamps to 20.0).
  Static funcs: `in_radius(pos: Vector3) -> bool` — XZ distance from origin
  <= 8.0; `integrate(control: float, aethor_count: int, drakhar_count: int,
  delta: float) -> float` — both counts > 0 freezes (returns control
  unchanged); both 0 also freezes; only one faction present moves control
  toward that faction's sign at `SPEEDS[min(count,4)-1] * delta`, clamped
  to [-100, 100]; `owns(control: float, faction: String) -> bool` — true
  only at the exact extreme (+100 aethor, -100 drakhar);
  `capture_award(control_before: float, control_after: float,
  last_owner: String) -> Dictionary` returning
  `{"award": int, "last_owner": String}`: crossing into +100 when
  `last_owner != "aethor"` awards 5 and sets last_owner "aethor" (same
  mirrored for drakhar at -100); re-entering the same extreme with the
  same last_owner awards 0; partial values award 0 and keep last_owner;
  `hold_tick(accumulator: float, delta: float, holding: bool,
  contested: bool) -> Dictionary` returning `{"points": int,
  "accumulator": float}`: not holding returns 0 points and accumulator 0
  (the caller also zeroes its copy when the faction loses the extreme);
  holding but contested returns 0 points and the accumulator unchanged
  (paused, not zeroed); holding and uncontested accumulates delta, every
  full 10.0 pays 1 point and keeps the remainder. Also create
  `scripts/tests/test_relic_rules.gd` with `static func run() ->
  Dictionary` covering: 1 attacker 0 -> +100 in exactly 10.0 s of
  accumulated delta; 2 attackers in 6.67 s; 4 and 7 attackers both clamp
  at 20/s; contested freezes at +40; empty radius freezes partial control;
  capture award +5 once, 0 on re-entry with same last_owner, +5 again after
  the enemy held it; hold tick pays 1 per full 10 s and keeps remainder;
  contest pauses the accumulator without zeroing it; losing the extreme
  zeroes it.
- acceptance: gates clean; unit test passes; clamping exact at ±100; no
  scene tree, no Node access, pure math on floats.

## M2-04 — match rules (node)

- owner: node
- status: ready
- target: `scripts/match_rules.gd` + `scripts/tests/test_match_rules.gd`
- roadmap: m2Match
- context: `docs/design/build-loop.md`
- depends: none
- brief: Create `scripts/match_rules.gd`, `class_name MatchRules extends
  RefCounted`, pure static logic. Phases are the strings "aguardando",
  "em_jogo", "encerrada". Constants: `MATCH_SECONDS := 480.0`,
  `SCORE_TO_WIN := 15`, `END_BANNER_SECONDS := 10.0`. Static funcs:
  `can_start(aethor_connected: int, drakhar_connected: int) -> bool` —
  phase em_jogo starts only when both factions have at least 1 connected
  player; `end_by_points(score_aethor: int, score_drakhar: int) -> bool` —
  true when either reached `SCORE_TO_WIN`; `end_by_time(seconds_left:
  float, score_aethor: int, score_drakhar: int, holder: String) ->
  Dictionary` with `{"winner": String, "reason": String}` evaluated in
  order when seconds_left <= 0: higher score wins with reason "time";
  equal score and holder is "aethor" or "drakhar" wins with reason
  "relic"; equal score and holder "" returns winner "draw" reason "draw".
  Winner strings are "aethor", "drakhar" or "draw"; `points_beat_time(
  ) -> bool` is not needed, the caller checks points first — encode that
  in `decide(score_aethor: int, score_drakhar: int, seconds_left: float,
  holder: String) -> Dictionary` returning `{"ended": bool, "winner":
  String, "reason": String}`: points first (reason "points"), then time
  rules, else `{"ended": false, "winner": "", "reason": ""}`. Also create
  `scripts/tests/test_match_rules.gd` with `static func run() ->
  Dictionary` covering: start blocked with one faction empty; end by
  points at 15-0 even at 479 s left; end by time with 3-1; tiebreak by
  holder at 5-5; draw at 5-5 with no holder; `decide` never ends a match
  at 14-14 with time left; reason strings exact.
- acceptance: gates clean; unit test passes; reason strings exactly
  "points", "time", "relic", "draw"; winner strings exactly "aethor",
  "drakhar", "draw".

## M2-05 — respawn rules (node)

- owner: node
- status: ready
- target: `scripts/respawn_rules.gd` + `scripts/tests/test_respawn_rules.gd`
- roadmap: m2Respawn
- context: `docs/design/build-loop.md`
- depends: none
- brief: Create `scripts/respawn_rules.gd`, `class_name RespawnRules
  extends RefCounted`, pure static logic. Constants:
  `RESPAWN_DELAY := 5.0`, `INVULN_SECONDS := 2.0`. Static funcs:
  `spawn_point(faction: String) -> Vector3` — "aethor" returns
  `Vector3(0, 1.5, 38)`, "drakhar" returns `Vector3(0, 1.5, -38)`, any
  other string returns the aethor spawn; `respawn_due(died_at: float,
  now: float) -> bool` — true when `now - died_at >= 5.0`;
  `invuln_until(died_at: float) -> float` — helper returning
  `respawn_time + 2.0` where respawn_time is `died_at + 5.0`;
  `damage_taken(invulnerable: bool) -> int` — 0 when invulnerable, the
  caller applies normal damage otherwise. Also create
  `scripts/tests/test_respawn_rules.gd` with `static func run() ->
  Dictionary` covering: spawn points exact; respawn due at exactly 5.0 s
  and not at 4.99 s; invuln window is exactly 2.0 s after respawn;
  invalid faction falls back to aethor spawn.
- acceptance: gates clean; unit test passes; exact 5.0 and 2.0 boundaries.

## M2-06 — unit test runner (cursor)

- owner: cursor
- status: ready
- target: `scripts/tests/run_tests.gd`, `tools/run-test.sh`,
  `.github/workflows/test.yml`
- depends: none
- brief: A headless unit runner: `scripts/tests/run_tests.gd` extends
  SceneTree, loads each existing `scripts/tests/test_*.gd` from a fixed
  list (skips files that do not exist yet), calls `run()`, counts
  pass/fail, prints `unittests: pass N/M` and quits 0 or 1. No FileAccess,
  no DirAccess. `tools/run-test.sh` runs the existing multiplayer test and
  then the unit runner; CI stays green while node test files are still
  missing.
- acceptance: gates clean; multiplayer test unchanged and passing; unit
  runner passes with zero test files present (prints pass 0/0).

## M2-07 — player combat wiring (itachi)

- owner: itachi
- status: blocked
- target: `scripts/player.gd`
- depends: M2-01, M2-02, M2-05
-   brief: Wire HP, the melee swing, death and respawn into the authoritative
  pawn per milestone-2.md: `server_attack` RPC (owner client only, key 1 /
  left click edge, no queue), server-side acceptance via
  `CombatRules.can_accept`, 0.8 s cooldown spent on whiff, cleave via
  `CombatRules.resolve`, vitals sync RPC (peer, hp, alive, invuln), swing
  result RPC (attacker, targets, resulting hp), death state (frozen 5.0 s,
  collision off, tag `† name`, capsule 25% albedo), respawn at
  `RespawnRules.spawn_point` with 2.0 s invuln, 0.12 s white hit flash,
  overhead HP bar (1.0 x 0.06 m at y 1.85). Also fix the inherited
  collision shape: the `CollisionShape3D` capsule is unset (default 0.5
  radius, 2.0 height) while the mesh is 0.4/1.8 — set the shape to
  radius 0.4, height 1.8 to match the mesh and the design premises.
- acceptance: gates clean; the legacy milestone-1 headless test
  (`players_seen=2`) still passes; unit tests pass. The scenario harness
  arrives in M2-10 and is not part of this acceptance.

## M2-08 — relic and match server state (itachi)

- owner: itachi
- status: blocked
- target: `scripts/game.gd`, `scripts/world.gd`
- depends: M2-03, M2-04
- brief: Server-side match state per milestone-2.md: one simulation clock
  advanced by `min(delta, 0.1)` per physics frame; phases aguardando /
  em_jogo / encerrada; relic integration via `RelicRules` (counts living,
  non-dead pawns inside 8 m); capture +5 and hold pulse +1/10 s; scores;
  the frame order (movement, attacks, respawns, relic, points check, time
  check); `match: start seconds=480 score_cap=15` and
  `match: end winner=... reason=... score=N-N` log lines; `--match-seconds=N`
  only with `--server --autotest` (5..480); 10 s banner then round reset;
  system chat lines for kills, captures and round end.
- acceptance: gates clean; the legacy milestone-1 headless test
  (`players_seen=2`) still passes; unit tests pass. The scenario harness
  arrives in M2-10 and is not part of this acceptance.

## M2-09 — HUD live data (itachi)

- owner: itachi
- status: blocked
- target: `scripts/hud.gd`
- depends: M2-07, M2-08
- brief: Per milestone-2.md: live HP bar `HP N / 100`; MP decorative `MP —`;
  scoreboard shows match points and the synced MM:SS clock (27:14 fake
  loop removed); relic bar = abs(control) with color and the exact label
  states (Aguardando nações / Neutra / `Arbone 40%` / `Contestada · ...` /
  `Arbone detém`); slot 1 = Golpe with cooldown overlay
  (restante / 0.8, black alpha 0.55 bottom-up, gold border ready);
  minimap 8 m circle and relic dot color; end banner (title + reason line
  per the table + `Nova rodada em N s`); EXP 0%; remove the two fake chat
  lines.
- acceptance: gates clean; the legacy milestone-1 headless test
  (`players_seen=2`) still passes; no layout change beyond the specified
  pieces. Scenario validation happens in M2-10.

## M2-10 — headless scenario harness (cursor)

- owner: cursor
- status: blocked
- target: `scripts/world.gd`, `scripts/main_menu.gd`, `tools/run-test.sh`
- depends: M2-07, M2-08, M2-09
- brief: Implement the six autotest scenarios from milestone-2.md driven by
  real keys with waypoint navigation (hold a key until the position
  predicate is met; the plinth blocks the center line): combat, respawn,
  capture, match-time, match-tiebreak, match-points, with the exact pass
  lines and wall budgets. Wire the client arguments in `main_menu.gd`:
  `--faction=aethor|drakhar` and `--name=` (16-char cut) must reach the
  registration RPC, and the menu subtitle becomes `Guerra de Nações —
  marco 2`. run-test.sh keeps the legacy no-scenario check as the default
  and runs scenarios as a separate command.
- acceptance: gates clean; all six scenarios pass in CI budget; the
  legacy `players_seen=2` check still passes.

## M2-11 — readability pass (lelouch)

- owner: lelouch
- status: blocked
- target: `scripts/player.gd`, `scripts/hud.gd`, `scripts/world.gd`
  (visual constants only)
- depends: M2-09
- brief: Short pass on readability only: hit flash timing, capture ring
  alpha, banner contrast, slot ready border. No number may change.
- acceptance: gates clean; scenarios pass; no rule constants touched.

## Milestone 3 — owner override

Owner decision, 2026-12-03: the `class*` and `skill*` roadmap items enter
scope by operator override while the wallet feed still lists them as
`needed` and `next`. The contract is
[`milestone-3.md`](milestone-3.md). The work below is built by Cursor in
one pull request on a `cursor/` branch, merged by a human. The node queue
items M2-01…M2-05 are delivered by that same pull request (their
`target:` files land on it); the operator dedupes the wallet feed after
merge.

### M3 — deliverables (cursor, one PR)

- `docs/design/milestone-3.md` — this contract (done with the override note).
- M2 rule modules first, per the briefs above, verbatim: M2-01…M2-05
  targets and their unit tests.
- M2 wiring: M2-07…M2-10 targets as written.
- `scripts/class_data.gd` — per-class HP/MP, weapon variant, display name.
- `scripts/skill_data.gd` extended — 30 skills, slots 2–6 per class code.
- `scripts/status_effects.gd`, `scripts/skill_engine.gd`,
  `scripts/projectile.gd` — static rules plus the server-side flight node.
- `scripts/tests/test_class_rules.gd`, `test_status_effects.gd`,
  `test_skill_engine.gd`, and six `test_<class>_kit.gd` modules, one test
  per skill.
- Six `class-*` scenarios with the pass lines from
  [`classes.md`](classes.md), wired to `--class=`, added to
  `tools/run-test.sh` next to the six M2 scenarios.
- acceptance: gates clean; `players_seen=2` legacy check unchanged; all
  twelve scenarios pass in budget; unit runner green.

### M3 — jump addendum (owner, 2026-12-03)

- The milestone-2 brief listed the jump as out of scope; the owner asked for
  Space-jump after playing the build. The contract is the "Salto" addendum in
  [`milestone-3.md`](milestone-3.md): `scripts/jump_rules.gd` +
  `scripts/tests/test_jump_rules.gd`, the `server_jump` RPC, gravity 9.8 with
  the knight offset settle retune, and the `jump` scenario.
- acceptance: gates clean; unit runner 15/15; the `jump` scenario in budget;
  the previous twelve scenarios stay green.

### M3 — mobs addendum (owner, 2026-12-03)

- The milestone-3 scope excluded PvE; the owner asked for training dummies
  to test the skills in combat. The contract is the "Mobs" addendum in
  [`milestone-3.md`](milestone-3.md): `scripts/mob_data.gd` +
  `scripts/tests/test_mob_data.gd`, pawns with faction `mob` reusing the
  warrior whole, the fight-back AI, spawn under `--mobs` for autotest,
  preview parity (the solo bench resolves the whole kit), clickable skill
  slots, and the `mob` scenario.
- acceptance: gates clean; unit runner 16/16; the `mob` scenario in budget;
  the previous thirteen scenarios and the legacy `players_seen=2` stay green.

### M3 — battle UX & mob AI addendum (owner, 2026-12-03)

- Owner override after playtesting: make combat readable and alive while
  keeping M2 constants and scenario contracts untouched. Contract lives in
  the updated "Mobs" and "Combate e UX" addenda in
  [`milestone-3.md`](milestone-3.md): bright 64 px skill slots that darken
  only on cooldown, free 1.5x Shift sprint (`sprint` scenario), hold-to-aim
  ground indicators (`scripts/aim_shapes.gd`, `scripts/aim_indicator.gd`)
  plus Explosive Arrow blast fix, targeted floating HP/MP combat text
  (`scripts/combat_text.gd`), target frame, full status sync with badges
  and timers, visual-only recoil + camera shake + 70 ms hit-pause, and the
  west-camp wandering/chasing/telegraphing `MobAI` (`scripts/mob_ai.gd`).
- acceptance: gates clean; unit runner 19/19 (adding `test_aim_shapes.gd`
  and `test_mob_ai.gd`); `players_seen=2` legacy check unchanged; all
  scenarios including `sprint`, `mob` and the six `aim` classes green.

## Torre Infinita dungeon — owner override (cursor)

Owner decision, 2026-12-08: the tower-dungeon pack enters scope by operator
override while the wallet feed lists no `building` item for it. The contract
is [`tower-dungeon.md`](tower-dungeon.md). Cursor builds it as pull requests
merged after CI: eight biped creature meshes (six regular, two elite bosses)
through the `classes.md` pipeline, the set-piece stone arena, and the swap
of the tower trios from class clones to creatures. `MobAI` behavior,
`TowerData` math, the `run-test.sh` rows, the war field and the six class
meshes stay untouched.

## Changelog

- 2026-12-30 — owner override: GM tester race (contract `gm-race.md`):
  7-day wait, 100-day progress board, top-3 random GM draw.
- 2026-12-12 — owner override: economy and progression pack (contract
  `economy.md`): global level, tower +25% per floor, daily quest, new refine
  odds, simulated SLETH ledger, gold sink and castle box. Six pull requests.
- 2026-12-08 — owner override: Torre Infinita dungeon pack (contract
  `tower-dungeon.md`); creatures replace class clones in the tower, an
  arena of set pieces, no rule or harness changes.
- 2026-12-08 — owner close-cast: the attack slot with an enemy locked turns Auto on, and a ready skill walks to its own range, hits that lock once, and stops.
- 2026-12-08 — owner chase: a double left click or the Auto toggle walks to the locked enemy and attacks, and the body keeps turning toward that enemy. Movement keys still win while held.
- 2026-12-08 — owner hard lock: left click or Tab sticks a target, right click and slide use the skill bar, Auto repeats Golpe in range. The crosshair aim addendum no longer drives the keyboard player.
- 2026-12-03 — owner battle UX overhaul (hold-to-aim ground shapes,
  floating HP/MP text, target frame, status UI, hit feel, free Shift sprint,
  and wandering/telegraphing west-camp mobs).

- 2026-12-03 — owner swapped the mouse: left drag orbits, right click
  is the basic strike.
- 2026-12-03 — M3 owner override recorded; cursor builds M2-01…M2-05
  targets plus the class milestone in one PR.
- 2026-12-02 — backlog created from milestone-2.md (Jiraya) by Cursor.
- 2026-12-02 — Konan review: 8 divergences, all accepted and fixed
  (plinth-aware scenario staging with waypoint navigation; match-time
  reason=draw; hold-tick pause-vs-zero contract; acceptance criteria no
  longer reference M2-10 scenarios; --faction/--name wired in
  main_menu.gd under M2-10; menu subtitle moved to M2-10; collision
  shape 0.4/1.8 fix added to M2-07). Score cap set to 15 (Jiraya
  tiebreak: the rewritten spec is final).
