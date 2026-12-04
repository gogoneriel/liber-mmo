extends RefCounted
## Unit tests for AimShapes: maps every SkillData slot kind to its ground
## indicator shape using only the locked skill numbers.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Inactive or empty slot -> empty shape.
	if not AimShapes.shape_for({}).is_empty():
		failures.append("empty skill did not produce empty shape")
	if not AimShapes.shape_for(SkillData.get_class_slot("paladin", 8)).is_empty():
		failures.append("inactive slot did not produce empty shape")

	# Golpe -> 120 deg sector, 2.5 m radius.
	var golpe := AimShapes.shape_for(SkillData.get_class_slot("paladin", 0))
	if str(golpe.get("kind", "")) != "sector" \
			or not is_equal_approx(float(golpe.get("radius", 0.0)), SkillData.ATTACK_RANGE) \
			or not is_equal_approx(float(golpe.get("arc_dot", 0.0)), SkillData.ATTACK_ARC_DOT):
		failures.append("Golpe did not map to its 2.5 m / 0.5 sector")
	if not is_equal_approx(AimShapes.sector_half_angle(0.5), PI / 3.0):
		failures.append("sector_half_angle(0.5) is not 60 degrees")

	# Explosive Arrow -> projectile lane with 3 m blast_radius.
	var exp_arrow := AimShapes.shape_for(SkillData.get_class_slot("archer", 2))
	if str(exp_arrow.get("kind", "")) != "lane" \
			or not is_equal_approx(float(exp_arrow.get("range", 0.0)), 18.0) \
			or not is_equal_approx(float(exp_arrow.get("width", 0.0)), AimShapes.LANE_WIDTH) \
			or not is_equal_approx(float(exp_arrow.get("blast_radius", 0.0)), 3.0):
		failures.append("Explosive Arrow did not map to 18 m lane + 3 m blast_radius")

	# Fireball -> 16 m lane without blast_radius.
	var fireball := AimShapes.shape_for(SkillData.get_class_slot("black_mage", 2))
	if str(fireball.get("kind", "")) != "lane" \
			or not is_equal_approx(float(fireball.get("range", 0.0)), 16.0) \
			or fireball.has("blast_radius"):
		failures.append("Fireball did not map to 16 m lane without blast_radius")

	# Instant enemy & dash skills -> range ring (not ally).
	var bash := AimShapes.shape_for(SkillData.get_class_slot("paladin", 1))
	if str(bash.get("kind", "")) != "ring" or not is_equal_approx(float(bash.get("radius", 0.0)), 3.0) or bool(bash.get("ally", false)):
		failures.append("Shield Bash did not map to 3 m enemy ring")
	var charge := AimShapes.shape_for(SkillData.get_class_slot("warrior", 4))
	if str(charge.get("kind", "")) != "ring" or not is_equal_approx(float(charge.get("radius", 0.0)), 8.0) or bool(charge.get("ally", false)):
		failures.append("Charge did not map to 8 m dash ring")

	# Ally skill -> ally ring.
	var remedy := AimShapes.shape_for(SkillData.get_class_slot("paladin", 2))
	if str(remedy.get("kind", "")) != "ring" or not is_equal_approx(float(remedy.get("radius", 0.0)), 12.0) or not bool(remedy.get("ally", false)):
		failures.append("Remedy did not map to 12 m ally ring")

	# Self area (Provoke) -> 5 m circle; self buff (Guardian) -> SELF_RADIUS circle.
	var provoke := AimShapes.shape_for(SkillData.get_class_slot("paladin", 4))
	if str(provoke.get("kind", "")) != "circle" or not is_equal_approx(float(provoke.get("radius", 0.0)), 5.0):
		failures.append("Provoke did not map to 5 m circle")
	var guardian := AimShapes.shape_for(SkillData.get_class_slot("paladin", 5))
	if str(guardian.get("kind", "")) != "circle" or not is_equal_approx(float(guardian.get("radius", 0.0)), AimShapes.SELF_RADIUS):
		failures.append("Guardian did not map to SELF_RADIUS circle")

	return {"pass": failures.is_empty(), "failures": failures}
