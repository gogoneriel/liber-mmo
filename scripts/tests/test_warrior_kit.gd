extends RefCounted
## Warrior kit locked to the 2026-12-12 numbers: Charge, War Stomp,
## Crushing Leap, Second Wind, Keen Edge, Unbreakable.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("warrior")
	if kit.size() != 6:
		failures.append("warrior kit is not six skills")

	var charge: Dictionary = kit[0]
	if str(charge.get("key")) != "charge" or int(charge.get("mp")) != 16 or not is_equal_approx(float(charge.get("cooldown")), 20.0) \
			or not is_equal_approx(float(charge.get("stun")), 3.0) or not is_equal_approx(float(charge.get("range")), 12.0) \
			or not is_equal_approx(float(charge.get("dash_stop")), 1.6) \
			or not (charge.get("damage") == Vector2i(20, 20)) or str(charge.get("target")) != "dash":
		failures.append("Charge does not match the brief")
	if SkillData.get_class_slot("warrior", 1)["key"] != "charge":
		failures.append("Charge is not slot 2")

	var stomp: Dictionary = kit[1]
	if str(stomp.get("key")) != "war_stomp" or int(stomp.get("mp")) != 22 or not is_equal_approx(float(stomp.get("cooldown")), 60.0) \
			or not is_equal_approx(float(stomp.get("radius")), 5.0) or not is_equal_approx(float(stomp.get("stun")), 3.0) \
			or not (stomp.get("damage") == Vector2i(25, 25)):
		failures.append("War Stomp does not match the brief")

	var leap: Dictionary = kit[2]
	if str(leap.get("key")) != "crushing_leap" or int(leap.get("mp")) != 24 or not is_equal_approx(float(leap.get("cooldown")), 40.0) \
			or not is_equal_approx(float(leap.get("range")), 12.0) or not is_equal_approx(float(leap.get("radius")), 5.0) \
			or not (leap.get("damage") == Vector2i(35, 35)):
		failures.append("Crushing Leap does not match the brief")

	var wind: Dictionary = kit[3]
	if str(wind.get("key")) != "second_wind" or int(wind.get("mp")) != 20 or not is_equal_approx(float(wind.get("cooldown")), 120.0) \
			or not is_equal_approx(float(wind.get("regen")), 0.02) or not is_equal_approx(float(wind.get("regen_time")), 60.0):
		failures.append("Second Wind does not match 2% HP/s for 60s on 120s cooldown")
	var wind_tick := maxi(1, int(round(float(wind.get("regen")) * 1000.0)))
	if wind_tick != 20:
		failures.append("Second Wind 2% of 1000 max HP must tick 20 HP/s, got %d" % wind_tick)

	var edge: Dictionary = kit[4]
	if str(edge.get("key")) != "keen_edge" or int(edge.get("mp")) != 18 or not is_equal_approx(float(edge.get("cooldown")), 120.0) \
			or not is_equal_approx(float(edge.get("buff_time")), 600.0) or not is_equal_approx(float(edge.get("crit_chance")), 0.20) \
			or not is_equal_approx(float(edge.get("crit_mult")), 1.5):
		failures.append("Keen Edge does not match the brief")

	var ward: Dictionary = kit[5]
	if str(ward.get("key")) != "unbreakable" or int(ward.get("mp")) != 30 or not is_equal_approx(float(ward.get("cooldown")), 120.0) \
			or ward.has("radius") or not is_equal_approx(float(ward.get("immune_time")), 10.0) \
			or not bool(ward.get("cast_under_cc", false)) \
			or str(ward.get("target")) != "self" or ward.has("damage"):
		failures.append("Unbreakable does not match self-only CC-break brief")
	if SkillData.get_class_slot("warrior", 6)["key"] != "unbreakable":
		failures.append("Unbreakable is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 1, "charge=range").get("range")), 16.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 1, "charge=duration").get("stun")), 5.0):
		failures.append("Charge evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 2, "war_stomp=area").get("radius")), 7.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 2, "war_stomp=duration").get("stun")), 5.0):
		failures.append("War Stomp evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 3, "crushing_leap=area").get("radius")), 7.0) \
			or not (SkillData.get_class_slot("warrior", 3, "crushing_leap=damage").get("damage") == Vector2i(55, 55)):
		failures.append("Crushing Leap evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 4, "second_wind=duration").get("regen_time")), 90.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 4, "second_wind=ratio").get("regen")), 0.03):
		failures.append("Second Wind evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 5, "keen_edge=damage").get("crit_mult")), 2.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 5, "keen_edge=crit").get("crit_chance")), 0.40):
		failures.append("Keen Edge evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("warrior", 6, "unbreakable=cooldown").get("cooldown")), 90.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("warrior", 6, "unbreakable=duration").get("immune_time")), 15.0):
		failures.append("Unbreakable evolutions did not apply")

	# Charge's stun blocks movement and the Golpe for its full 3 seconds.
	var stunned := {}
	StatusEffects.apply(stunned, "stun", 0.0, float(charge["stun"]))
	if StatusEffects.can_act(stunned, 2.9) or StatusEffects.can_move(stunned, 2.9):
		failures.append("Charge stun did not block act and move")
	if not StatusEffects.can_act(stunned, 3.0):
		failures.append("Charge stun lasted past 3 s")

	# Unbreakable can be cast while stunned, asleep, polymorphed, or silenced
	# (while normal skills like Charge are still blocked by those effects).
	var ult_skill := SkillData.get_class_slot("warrior", 6)
	var charge_skill := SkillData.get_class_slot("warrior", 1)
	for cc_key in ["stun", "sleep", "polymorph", "silence"]:
		var cc_statuses := {}
		StatusEffects.apply(cc_statuses, cc_key, 0.0, 5.0)
		var cc_caster := {
			"alive": true, "mp": 50.0, "statuses": cc_statuses, "next_cast": {}, "shards": 1,
		}
		if SkillEngine.can_cast(cc_caster, ult_skill, 6, 1.0, true) != "":
			failures.append("Unbreakable could not be cast under %s" % cc_key)
		if SkillEngine.can_cast(cc_caster, charge_skill, 1, 1.0, true) == "":
			failures.append("Charge was unexpectedly allowed under %s" % cc_key)

	# Unbreakable clears all debuffs, refuses new ones, cannot be dispelled,
	# and still takes direct hits.
	var immune := {}
	StatusEffects.apply(immune, "stun", 0.0, 3.0)
	StatusEffects.apply(immune, "silence", 0.0, 4.0)
	StatusEffects.cleanse(immune, 0.0, true)
	if StatusEffects.has(immune, "stun", 0.0) or StatusEffects.has(immune, "silence", 0.0):
		failures.append("Unbreakable cleanse left stun or silence")
	StatusEffects.apply(immune, "unbreakable", 0.0, 10.0)
	StatusEffects.apply(immune, "stun", 1.0, 3.0)
	StatusEffects.apply(immune, "silence", 1.0, 4.0)
	if StatusEffects.has(immune, "stun", 1.0) or StatusEffects.has(immune, "silence", 1.0):
		failures.append("Unbreakable let a debuff land")
	if not StatusEffects.dispel(immune, 1.0).is_empty() or not StatusEffects.has(immune, "unbreakable", 1.0):
		failures.append("Unbreakable was stripped by Dispel")
	var roll := RandomNumberGenerator.new()
	var body := {
		"id": 1, "hp": 130, "mp": 50.0, "max_hp": 130, "max_mp": 50,
		"alive": true, "invuln_until": -1.0, "statuses": immune, "next_cast": {},
	}
	var hit: Dictionary = SkillEngine.damage(roll, {}, 9, body, 25, "physical", 1.0, true)
	if int(hit.get("dealt", 0)) != 25 or int(body["hp"]) != 105:
		failures.append("Unbreakable blocked a direct 25 hit")

	return {"pass": failures.is_empty(), "failures": failures}
