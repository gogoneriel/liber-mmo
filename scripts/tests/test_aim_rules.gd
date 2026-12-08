extends RefCounted
## Unit tests for AimRules and the basic-arrow content, locked to the
## milestone-3 aim addendum and the 2026-12-03 basic-arrow addendum: the
## swept projectile hit test, the marked-target range window of every
## offensive skill, and the archer's arrow-vs-arc window. Runs headless
## through run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# The meeting distance is the capsule radius plus the shot sphere.
	if not is_equal_approx(AimRules.HIT_RADIUS, 0.9):
		failures.append("HIT_RADIUS is not the 0.4 capsule plus the 0.5 shot sphere")

	# The swept segment: a 3 m step passing through a body hits; 2 m to the
	# side never does; a body behind the start stays safe; the boundary at
	# exactly HIT_RADIUS hits.
	if not AimRules.segment_hits_pawn(Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(1.5, 0.5)):
		failures.append("a 3 m step through the capsule did not hit")
	if AimRules.segment_hits_pawn(Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(1.5, 2.0)):
		failures.append("a step 2 m to the side hit")
	if AimRules.segment_hits_pawn(Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(-1.0, 0.0)):
		failures.append("a body 1 m behind the start was hit")
	if not AimRules.segment_hits_pawn(Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(3.0, 0.9)):
		failures.append("the end boundary at exactly HIT_RADIUS did not hit")
	if AimRules.segment_hits_pawn(Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(3.0, 0.91)):
		failures.append("just past HIT_RADIUS hit")
	if not AimRules.segment_hits_pawn(Vector2(2.0, 2.0), Vector2(2.0, 2.0), Vector2(2.875, 2.0)):
		failures.append("a zero-length step at HIT_RADIUS did not hit")
	if AimRules.segment_hits_pawn(Vector2(2.0, 2.0), Vector2(2.0, 2.0), Vector2(2.9375, 2.0)):
		failures.append("a zero-length step past HIT_RADIUS hit")

	# The marked-target window: at or under the range, never on top of the
	# shooter. The 2.5 Golpe reach and the 20 m arrow both use the same rule.
	if not AimRules.in_skill_range(2.4, 2.5) or not AimRules.in_skill_range(2.5, 2.5):
		failures.append("a target at or under the range was refused")
	if AimRules.in_skill_range(2.6, 2.5) or AimRules.in_skill_range(20.1, 20.0):
		failures.append("a target past the range was accepted")
	if AimRules.in_skill_range(0.0, 20.0) or AimRules.in_skill_range(0.0005, 20.0):
		failures.append("a target on top of the shooter was accepted")

	# Every offensive skill of every class: a marked enemy at range - 0.1
	# is a valid target, at range + 0.1 is not.
	for class_code in SkillData.CLASSES:
		var kit := SkillData.get_kit(class_code)
		var offensive := 0
		for skill in kit:
			var kind := str(skill.get("target", "self"))
			if kind != "enemy" and kind != "dash":
				continue
			offensive += 1
			var reach := float(skill.get("range", 0.0))
			if not AimRules.in_skill_range(reach - 0.1, reach):
				failures.append("%s %s: a marked enemy at range - 0.1 was refused" % [class_code, skill.get("key")])
			if AimRules.in_skill_range(reach + 0.1, reach):
				failures.append("%s %s: a marked enemy at range + 0.1 was accepted" % [class_code, skill.get("key")])
		if offensive == 0:
			failures.append("%s has no offensive skill to range-check" % class_code)

	# The basic attack window: the archer trades the arc for an arrow
	# between the Golpe reach and the longest shot, and only the archer.
	if AimRules.basic_attack_mode("archer", 12.0) != "arrow":
		failures.append("an archer at 12 m did not get the arrow")
	if AimRules.basic_attack_mode("archer", 2.6) != "arrow":
		failures.append("an archer just past melee reach did not get the arrow")
	if AimRules.basic_attack_mode("archer", 20.0) != "arrow":
		failures.append("an archer at exactly 20 m did not get the arrow")
	if AimRules.basic_attack_mode("archer", 20.1) != "melee":
		failures.append("an archer past 20 m still got the arrow")
	if AimRules.basic_attack_mode("archer", 2.5) != "melee":
		failures.append("an archer inside melee reach did not keep the arc")
	if AimRules.basic_attack_mode("archer", 2.0) != "melee" or AimRules.basic_attack_mode("archer", 0.0) != "melee":
		failures.append("an archer in someone's face did not keep the arc")
	for class_code in ["paladin", "warrior", "assassin"]:
		if AimRules.basic_attack_mode(class_code, 12.0) != "melee":
			failures.append("%s got a basic attack arrow at 12 m" % class_code)
	if AimRules.basic_attack_mode("nonsense", 12.0) != "melee":
		failures.append("an unknown class got a basic attack arrow")
	for mage in ["white_mage", "black_mage"]:
		for dist in [20.0, 12.0, 2.5, 0.0]:
			if AimRules.basic_attack_mode(mage, dist) != "bolt":
				failures.append("%s at %.1f m did not get the bolt" % [mage, dist])
		if AimRules.basic_attack_mode(mage, 20.1) != "melee":
			failures.append("%s past 20 m still got the bolt" % mage)

	# Auto walks only until the shot can fly. Archer and both mages share
	# the 20 m outer edge and the 16 m stop. A paladin still closes to the
	# melee pocket. x is the outer edge, y is the stop.
	for ranged in ["archer", "white_mage", "black_mage"]:
		var ranged_window := AimRules.chase_window(ranged)
		if not is_equal_approx(ranged_window.x, 20.0) or not is_equal_approx(ranged_window.y, 16.0):
			failures.append("%s chase window is not outer 20 inner 16" % ranged)
	var melee_window := AimRules.chase_window("paladin")
	if not is_equal_approx(melee_window.x, 2.5) or not is_equal_approx(melee_window.y, 1.9):
		failures.append("paladin chase window is not outer 2.5 inner 1.9")

	# The basic arrow content: the Golpe's own numbers on an arrow.
	var arrow := SkillData.basic_arrow()
	if str(arrow.get("key")) != "golpe_arrow" or str(arrow.get("delivery")) != "projectile" \
			or str(arrow.get("projectile")) != "arrow" or str(arrow.get("target")) != "enemy":
		failures.append("the basic arrow is not an enemy arrow projectile")
	if not (arrow.get("damage") == Vector2i(SkillData.ATTACK_DAMAGE, SkillData.ATTACK_DAMAGE)):
		failures.append("the basic arrow damage is not the Golpe damage")
	if not is_equal_approx(float(arrow.get("range", 0.0)), SkillData.BASIC_ARROW_RANGE):
		failures.append("the basic arrow range is not BASIC_ARROW_RANGE")
	if int(arrow.get("mp", -1)) != 0 or not is_equal_approx(float(arrow.get("cooldown", 0.0)), SkillData.ATTACK_COOLDOWN):
		failures.append("the basic arrow drifted from the Golpe's no-MP 0.8 s cadence")
	var second := SkillData.basic_arrow()
	second["damage"] = Vector2i(0, 0)
	if not (arrow.get("damage") == Vector2i(SkillData.ATTACK_DAMAGE, SkillData.ATTACK_DAMAGE)):
		failures.append("basic_arrow() hands out copies, not fresh dictionaries")

	for pair in [["white_mage", "golpe_bolt_white"], ["black_mage", "golpe_bolt_black"]]:
		var bolt := SkillData.basic_bolt(str(pair[0]))
		if str(bolt.get("key")) != str(pair[1]) or str(bolt.get("damage_type")) != "magic" \
				or str(bolt.get("projectile")) != "bolt" or str(bolt.get("delivery")) != "projectile":
			failures.append("%s bolt payload is wrong" % str(pair[0]))
		if not (bolt.get("damage") == Vector2i(SkillData.ATTACK_DAMAGE, SkillData.ATTACK_DAMAGE)):
			failures.append("%s bolt damage is not the Golpe damage" % str(pair[0]))
		if not is_equal_approx(float(bolt.get("range", 0.0)), SkillData.BASIC_ARROW_RANGE):
			failures.append("%s bolt range is not BASIC_ARROW_RANGE" % str(pair[0]))
		if int(bolt.get("mp", -1)) != 0 or not is_equal_approx(float(bolt.get("cooldown", 0.0)), SkillData.ATTACK_COOLDOWN):
			failures.append("%s bolt drifted from the Golpe's no-MP 0.8 s cadence" % str(pair[0]))
		var other := SkillData.basic_bolt(str(pair[0]))
		other["damage"] = Vector2i(0, 0)
		if not (bolt.get("damage") == Vector2i(SkillData.ATTACK_DAMAGE, SkillData.ATTACK_DAMAGE)):
			failures.append("basic_bolt() hands out copies, not fresh dictionaries")

	return {"pass": failures.is_empty(), "failures": failures}
