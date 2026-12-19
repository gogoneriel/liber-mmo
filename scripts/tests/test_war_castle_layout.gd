extends RefCounted
## Unit tests for WarCastleLayout: 3 passable inner gates (West/South/East),
## solid North Keep wall, 3 equidistant outer nation bases inside the ±95m
## outer bailey ring, and deterministic spawn & delivery altar checks.


static func run() -> Dictionary:
	var failures: Array[String] = []
	_test_three_gates_clear(failures)
	_test_equidistant_bases_and_altars(failures)
	_test_outer_bounds_and_spawns(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _test_three_gates_clear(failures: Array[String]) -> void:
	if WarCastleLayout.GATES.size() != 3:
		failures.append("expected 3 inner gates, got %d" % WarCastleLayout.GATES.size())
	# Centerline of West (-X), South (+Z), and East (+X) gates must be clear for a 0.4m capsule.
	for pt in [
		Vector3(-46.0, 1.5, 0.0),
		Vector3(0.0, 1.5, 46.0),
		Vector3(46.0, 1.5, 0.0),
		Vector3(-46.0, 1.5, 2.5),
		Vector3(2.5, 1.5, 46.0),
		Vector3(46.0, 1.5, -2.5),
	]:
		if not WarCastleLayout.point_clear_of_inner_walls(pt, 0.4):
			failures.append("gate passage unexpectedly blocked at %s" % str(pt))
	# North wall (-Z) stays solid across the Keep entrance.
	if WarCastleLayout.point_clear_of_inner_walls(Vector3(0.0, 1.5, -46.0), 0.4):
		failures.append("North Keep wall should remain solid")
	# Gate flanking pillars and side walls must collide.
	if WarCastleLayout.point_clear_of_inner_walls(Vector3(-25.0, 1.5, 46.0), 0.4):
		failures.append("South inner wall segment should collide at x=-25")
	if WarCastleLayout.point_clear_of_inner_walls(Vector3(-46.0, 1.5, 20.0), 0.4):
		failures.append("West inner wall segment should collide at z=20")


static func _test_equidistant_bases_and_altars(failures: Array[String]) -> void:
	var dists: Array[float] = []
	for nat in ["drakhar", "aethor", "uni"]:
		var altar := WarCastleLayout.base_altar_pos(nat, 0.0)
		var d := Vector2(altar.x, altar.z).length()
		dists.append(d)
		if WarCastleLayout.is_inside_inner_square(altar):
			failures.append("base altar for %s must sit outside the inner 90m square" % nat)
		if not WarCastleLayout.is_inside_outer_bounds(altar):
			failures.append("base altar for %s must sit inside the ±95m outer bailey" % nat)
		if not WarCastleLayout.in_nation_altar(altar + Vector3(2.0, 0.0, 0.0), nat, 0.0):
			failures.append("point 2m from %s altar must count as inside delivery ring" % nat)
		if WarCastleLayout.in_nation_altar(Vector3.ZERO, nat, 0.0):
			failures.append("center origin must not count as inside %s delivery ring" % nat)
	if not is_equal_approx(dists[0], dists[1]) or not is_equal_approx(dists[1], dists[2]):
		failures.append("all 3 nation base altars must be equidistant from center: %s" % str(dists))


static func _test_outer_bounds_and_spawns(failures: Array[String]) -> void:
	for nat in ["drakhar", "aethor", "uni"]:
		for pid in range(1, 10):
			var sp := WarCastleLayout.spawn_point(pid, nat, -800.0)
			if not is_equal_approx(sp.y, -798.5):
				failures.append("spawn_point y mismatch for %s: %.2f" % [nat, sp.y])
			if not WarCastleLayout.is_inside_outer_bounds(sp):
				failures.append("spawn_point for %s pid=%d outside ±95m bounds: %s" % [nat, pid, str(sp)])
			if WarCastleLayout.is_inside_inner_square(sp):
				failures.append("spawn_point for %s pid=%d must be in outer castle area" % [nat, pid])
	var lsp := WarCastleLayout.lobby_spawn_point(3, 0.0)
	if not WarCastleLayout.is_inside_inner_square(lsp):
		failures.append("lobby spawn point should sit inside the Main Square")
