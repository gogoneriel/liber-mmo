extends RefCounted
## Unit tests for CombatRules. Runs headless through run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 100 -> 75 -> 50 -> 25 -> 0 over four apply_damage calls.
	var hp := 100
	var expected := [75, 50, 25, 0]
	for step in expected:
		hp = CombatRules.apply_damage(hp)
		if hp != step:
			failures.append("apply_damage chain broke at %d (got %d)" % [step, hp])
	if CombatRules.apply_damage(0) != 0:
		failures.append("apply_damage at 0 hp goes negative")

	# Acceptance: alive, phase running, clock past the cooldown.
	if not CombatRules.can_accept(1.0, 1.0, true, true):
		failures.append("can_accept false at the exact cooldown instant")
	if CombatRules.can_accept(0.99, 1.0, true, true):
		failures.append("can_accept true before the cooldown")
	if CombatRules.can_accept(2.0, 1.0, false, true):
		failures.append("can_accept true while dead")
	if CombatRules.can_accept(2.0, 1.0, true, false):
		failures.append("can_accept true outside the running phase")

	# Range on the XZ plane: 2.5 hits, 2.6 misses, Y is ignored.
	var origin := Vector3(0.0, 1.5, 0.0)
	var yaw := 0.0  # facing(0) = (0, 1) = +Z.
	if not CombatRules.in_arc_and_range(origin, yaw, Vector3(0.0, 9.9, 2.5)):
		failures.append("range 2.5 in front does not hit")
	if CombatRules.in_arc_and_range(origin, yaw, Vector3(0.0, 1.5, 2.6)):
		failures.append("range 2.6 hits")
	if not CombatRules.in_arc_and_range(origin, yaw, Vector3(0.0, 40.0, 0.0)):
		failures.append("zero XZ distance does not hit (Y must be ignored)")

	# 120-degree arc: the dot 0.5 boundary passes in front, behind misses.
	if not CombatRules.in_arc_and_range(origin, yaw, Vector3(0.866, 1.5, 0.5)):
		failures.append("the dot=0.5 boundary in front misses")
	if CombatRules.in_arc_and_range(origin, yaw, Vector3(0.0, 1.5, -2.0)):
		failures.append("a target behind hits")
	if not CombatRules.in_arc_and_range(origin, yaw, Vector3(0.0, 1.5, -0.0005)):
		failures.append("distance under 0.001 does not hit without the arc test")

	# facing: the vector movement records.
	var face := CombatRules.facing(0.0)
	if not face.is_equal_approx(Vector2(0.0, 1.0)):
		failures.append("facing(0) is not (0, 1)")
	if not CombatRules.facing(PI).is_equal_approx(Vector2(0.0, -1.0)):
		failures.append("facing(PI) is not (0, -1)")

	# resolve: cleave order, and who is never hit.
	var targets := [
		{"id": 3, "pos": Vector3(1.0, 1.5, 1.0), "faction": "drakhar", "alive": true, "invuln": false},
		{"id": 1, "pos": Vector3(-1.0, 1.5, 1.0), "faction": "drakhar", "alive": true, "invuln": false},
		{"id": 2, "pos": Vector3(0.0, 1.5, 1.0), "faction": "drakhar", "alive": false, "invuln": false},
		{"id": 4, "pos": Vector3(0.0, 1.5, 1.0), "faction": "drakhar", "alive": true, "invuln": true},
		{"id": 5, "pos": Vector3(0.0, 1.5, 1.0), "faction": "aethor", "alive": true, "invuln": false},
		{"id": 6, "pos": Vector3(0.0, 1.5, -1.5), "faction": "drakhar", "alive": true, "invuln": false},
	]
	var hits := CombatRules.resolve(9, origin, yaw, "aethor", targets)
	if hits != [1, 3]:
		failures.append("resolve did not return the living enemy ids ascending: %s" % str(hits))

	return {"pass": failures.is_empty(), "failures": failures}
