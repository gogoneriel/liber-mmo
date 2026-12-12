extends RefCounted
## Warrior kit locked to the 2026-12-05 addendum: Charge, War Stomp,
## Crushing Leap, Second Wind, Keen Edge, Crescent Cut.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("warrior")
	if kit.size() != 6:
		failures.append("warrior kit is not six skills")

	var charge: Dictionary = kit[0]
	if str(charge.get("key")) != "charge" or int(charge.get("mp")) != 16 or not is_equal_approx(float(charge.get("cooldown")), 20.0) \
			or not is_equal_approx(float(charge.get("stun")), 3.0) or not is_equal_approx(float(charge.get("range")), 12.0) \
			or not (charge.get("damage") == Vector2i(20, 20)) or str(charge.get("target")) != "dash":
		failures.append("Charge does not match the brief")
	if SkillData.get_class_slot("warrior", 1)["key"] != "charge":
		failures.append("Charge is not slot 2")

	var stomp: Dictionary = kit[1]
	if str(stomp.get("key")) != "war_stomp" or int(stomp.get("mp")) != 22 or not is_equal_approx(float(stomp.get("cooldown")), 60.0) \
			or not is_equal_approx(float(stomp.get("radius")), 4.0) or not is_equal_approx(float(stomp.get("stun")), 3.0):
		failures.append("War Stomp does not match the brief")

	var leap: Dictionary = kit[2]
	if str(leap.get("key")) != "crushing_leap" or int(leap.get("mp")) != 24 or not is_equal_approx(float(leap.get("cooldown")), 40.0) \
			or not is_equal_approx(float(leap.get("range")), 12.0) or not is_equal_approx(float(leap.get("radius")), 3.5) \
			or not (leap.get("damage") == Vector2i(35, 35)):
		failures.append("Crushing Leap does not match the brief")

	var wind: Dictionary = kit[3]
	if str(wind.get("key")) != "second_wind" or int(wind.get("mp")) != 20 or not is_equal_approx(float(wind.get("cooldown")), 120.0) \
			or int(wind.get("hot")) != 4 or not is_equal_approx(float(wind.get("hot_time")), 60.0):
		failures.append("Second Wind does not match the brief")

	var edge: Dictionary = kit[4]
	if str(edge.get("key")) != "keen_edge" or int(edge.get("mp")) != 18 or not is_equal_approx(float(edge.get("cooldown")), 120.0) \
			or not is_equal_approx(float(edge.get("buff_time")), 600.0) or not is_equal_approx(float(edge.get("crit_chance")), 0.20) \
			or not is_equal_approx(float(edge.get("crit_mult")), 1.5):
		failures.append("Keen Edge does not match the brief")

	var cut: Dictionary = kit[5]
	if str(cut.get("key")) != "crescent_cut" or int(cut.get("mp")) != 30 or not is_equal_approx(float(cut.get("cooldown")), 120.0) \
			or not is_equal_approx(float(cut.get("range")), 14.0) or not is_equal_approx(float(cut.get("blast_radius")), 3.0) \
			or not (cut.get("damage") == Vector2i(45, 45)):
		failures.append("Crescent Cut does not match the brief")
	if SkillData.get_class_slot("warrior", 6)["key"] != "crescent_cut":
		failures.append("Crescent Cut is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 1, "charge=range").get("range")), 16.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 1, "charge=duration").get("stun")), 5.0):
		failures.append("Charge evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 2, "war_stomp=area").get("radius")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 2, "war_stomp=duration").get("stun")), 5.0):
		failures.append("War Stomp evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 3, "crushing_leap=area").get("radius")), 5.5) \
			or not (SkillData.get_class_slot("warrior", 3, "crushing_leap=damage").get("damage") == Vector2i(55, 55)):
		failures.append("Crushing Leap evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 4, "second_wind=duration").get("hot_time")), 90.0) \
			or int(SkillData.get_class_slot("warrior", 4, "second_wind=ratio").get("hot")) != 6:
		failures.append("Second Wind evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 5, "keen_edge=damage").get("crit_mult")), 2.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 5, "keen_edge=crit").get("crit_chance")), 0.40):
		failures.append("Keen Edge evolutions did not apply")
	if not (SkillData.get_class_slot("warrior", 6, "crescent_cut=damage").get("damage") == Vector2i(70, 70)) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 6, "crescent_cut=slow").get("slow")), 0.40):
		failures.append("Crescent Cut evolutions did not apply")

	# Charge's stun blocks movement and the Golpe for its full 3 seconds.
	var stunned := {}
	StatusEffects.apply(stunned, "stun", 0.0, float(charge["stun"]))
	if StatusEffects.can_act(stunned, 2.9) or StatusEffects.can_move(stunned, 2.9):
		failures.append("Charge stun did not block act and move")
	if not StatusEffects.can_act(stunned, 3.0):
		failures.append("Charge stun lasted past 3 s")

	return {"pass": failures.is_empty(), "failures": failures}
