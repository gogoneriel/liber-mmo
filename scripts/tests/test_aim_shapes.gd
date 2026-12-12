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

	# Pinning Shot -> 18 m lane, no blast.
	var pinning := AimShapes.shape_for(SkillData.get_class_slot("archer", 1))
	if str(pinning.get("kind", "")) != "lane" \
			or not is_equal_approx(float(pinning.get("range", 0.0)), 18.0) \
			or not is_equal_approx(float(pinning.get("width", 0.0)), AimShapes.LANE_WIDTH) \
			or pinning.has("blast_radius"):
		failures.append("Pinning Shot did not map to an 18 m lane")

	# Crescent Cut -> 14 m lane with a 3 m burst.
	var crescent := AimShapes.shape_for(SkillData.get_class_slot("warrior", 6))
	if str(crescent.get("kind", "")) != "lane" \
			or not is_equal_approx(float(crescent.get("range", 0.0)), 14.0) \
			or not is_equal_approx(float(crescent.get("blast_radius", 0.0)), 3.0):
		failures.append("Crescent Cut did not map to a 14 m lane + 3 m blast")

	# Dark Bolt -> 16 m lane without blast_radius.
	var bolt := AimShapes.shape_for(SkillData.get_class_slot("black_mage", 4))
	if str(bolt.get("kind", "")) != "lane" \
			or not is_equal_approx(float(bolt.get("range", 0.0)), 16.0) \
			or bolt.has("blast_radius"):
		failures.append("Dark Bolt did not map to a 16 m lane without blast_radius")

	# Instant enemy & dash skills -> range ring (not ally).
	var hook := AimShapes.shape_for(SkillData.get_class_slot("paladin", 1))
	if str(hook.get("kind", "")) != "ring" or not is_equal_approx(float(hook.get("radius", 0.0)), 12.0) or bool(hook.get("ally", false)):
		failures.append("Hook did not map to 12 m enemy ring")
	var charge := AimShapes.shape_for(SkillData.get_class_slot("warrior", 1))
	if str(charge.get("kind", "")) != "ring" or not is_equal_approx(float(charge.get("radius", 0.0)), 12.0) or bool(charge.get("ally", false)):
		failures.append("Charge did not map to 12 m dash ring")

	# Ally skill -> ally ring. Cure stays the ally example; Paladin no longer has one.
	var cure := AimShapes.shape_for(SkillData.get_class_slot("white_mage", 2))
	if str(cure.get("kind", "")) != "ring" or not is_equal_approx(float(cure.get("radius", 0.0)), 14.0) or not bool(cure.get("ally", false)):
		failures.append("Cure did not map to 14 m ally ring")

	# Self area (Still Field) -> 4 m circle; self buff (Sanctum) -> SELF_RADIUS circle.
	var still_field := AimShapes.shape_for(SkillData.get_class_slot("paladin", 4))
	if str(still_field.get("kind", "")) != "circle" or not is_equal_approx(float(still_field.get("radius", 0.0)), 4.0):
		failures.append("Still Field did not map to 4 m circle")
	var sanctum := AimShapes.shape_for(SkillData.get_class_slot("paladin", 5))
	if str(sanctum.get("kind", "")) != "circle" or not is_equal_approx(float(sanctum.get("radius", 0.0)), AimShapes.SELF_RADIUS):
		failures.append("Sanctum did not map to SELF_RADIUS circle")

	return {"pass": failures.is_empty(), "failures": failures}
