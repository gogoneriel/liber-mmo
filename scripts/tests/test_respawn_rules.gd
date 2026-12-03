extends RefCounted
## Unit tests for RespawnRules. Runs headless through run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Spawn points, exact.
	if RespawnRules.spawn_point("aethor") != Vector3(0.0, 1.5, 38.0):
		failures.append("aethor spawn is not (0, 1.5, 38)")
	if RespawnRules.spawn_point("drakhar") != Vector3(0.0, 1.5, -38.0):
		failures.append("drakhar spawn is not (0, 1.5, -38)")
	if RespawnRules.spawn_point("uni") != Vector3(0.0, 1.5, 38.0):
		failures.append("invalid faction does not fall back to the aethor spawn")

	# Respawn due at exactly 5.0 s, not at 4.99 s.
	if not RespawnRules.respawn_due(10.0, 15.0):
		failures.append("respawn not due at exactly 5.0 s")
	if RespawnRules.respawn_due(10.0, 14.99):
		failures.append("respawn due before 5.0 s")

	# The invulnerability window ends exactly 2.0 s after the respawn.
	if not is_equal_approx(RespawnRules.invuln_until(10.0), 17.0):
		failures.append("invuln window is not exactly 2.0 s after respawn")
	if RespawnRules.RESPAWN_DELAY != 5.0:
		failures.append("RESPAWN_DELAY is not 5.0")
	if RespawnRules.INVULN_SECONDS != 2.0:
		failures.append("INVULN_SECONDS is not 2.0")

	# Damage taken: 0 while invulnerable, normal damage otherwise.
	if RespawnRules.damage_taken(true) != 0:
		failures.append("an invulnerable pawn takes damage")
	if RespawnRules.damage_taken(false) != 25:
		failures.append("damage_taken(false) is not the normal 25")

	return {"pass": failures.is_empty(), "failures": failures}
