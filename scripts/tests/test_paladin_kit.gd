extends RefCounted
## Paladin kit locked to the 2026-12-05 addendum in docs/design/milestone-3.md:
## Hook, Aegis, Blood Pact, Still Field, Sanctum, Blade Storm.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("paladin")

	if kit.size() != 6:
		failures.append("paladin kit is not six skills")

	var hook: Dictionary = kit[0]
	if str(hook.get("key")) != "hook" or int(hook.get("mp")) != 18 or not is_equal_approx(float(hook.get("cooldown")), 40.0) \
			or not is_equal_approx(float(hook.get("root")), 6.0) or not is_equal_approx(float(hook.get("range")), 12.0) \
			or not is_equal_approx(float(hook.get("pull")), 1.6) or str(hook.get("target")) != "enemy" or hook.has("damage"):
		failures.append("Hook does not match the brief")
	if SkillData.get_class_slot("paladin", 1)["key"] != "hook":
		failures.append("Hook is not slot 2")

	var aegis: Dictionary = kit[1]
	if str(aegis.get("key")) != "aegis" or int(aegis.get("mp")) != 15 or not is_equal_approx(float(aegis.get("cooldown")), 20.0) \
			or not is_equal_approx(float(aegis.get("aegis")), 0.35) or int(aegis.get("aegis_charges")) != 3 \
			or not is_equal_approx(float(aegis.get("aegis_time")), 10.0) or str(aegis.get("target")) != "self":
		failures.append("Aegis does not match the brief")

	var pact: Dictionary = kit[2]
	if str(pact.get("key")) != "blood_pact" or int(pact.get("mp")) != 25 or not is_equal_approx(float(pact.get("cooldown")), 120.0) \
			or not is_equal_approx(float(pact.get("leech")), 0.50) or not is_equal_approx(float(pact.get("leech_time")), 60.0):
		failures.append("Blood Pact does not match the brief")

	var field: Dictionary = kit[3]
	if str(field.get("key")) != "still_field" or int(field.get("mp")) != 16 or not is_equal_approx(float(field.get("cooldown")), 15.0) \
			or not (field.get("damage") == Vector2i(22, 22)) or not is_equal_approx(float(field.get("silence")), 4.0) \
			or not is_equal_approx(float(field.get("radius")), 4.0):
		failures.append("Still Field does not match the brief")

	var sanctum: Dictionary = kit[4]
	if str(sanctum.get("key")) != "sanctum" or int(sanctum.get("mp")) != 40 or not is_equal_approx(float(sanctum.get("cooldown")), 120.0) \
			or int(sanctum.get("skill_ward")) != 6 or not is_equal_approx(float(sanctum.get("skill_ward_time")), 300.0) \
			or not is_equal_approx(float(sanctum.get("absorb")), 50.0) or not is_equal_approx(float(sanctum.get("absorb_time")), 300.0):
		failures.append("Sanctum does not match the brief")

	var storm: Dictionary = kit[5]
	if str(storm.get("key")) != "blade_storm" or int(storm.get("mp")) != 35 or not is_equal_approx(float(storm.get("cooldown")), 120.0) \
			or not is_equal_approx(float(storm.get("pulse")), 5.0) or not is_equal_approx(float(storm.get("pulse_time")), 30.0) \
			or not is_equal_approx(float(storm.get("radius")), 4.0) or not is_equal_approx(float(storm.get("pulse_interval")), 1.0):
		failures.append("Blade Storm does not match the brief")
	if SkillData.get_class_slot("paladin", 6)["key"] != "blade_storm":
		failures.append("Blade Storm is not slot 7")
	if bool(SkillData.get_class_slot("paladin", 7).get("active", true)):
		failures.append("paladin slot 8 is active")

	# Both branches of every skill. An unknown branch stays on the base line.
	if not is_equal_approx(float(SkillData.get_class_slot("paladin", 1, "hook=duration").get("root")), 9.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 1, "hook=range").get("range")), 16.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 1, "hook=nope").get("root")), 6.0):
		failures.append("Hook evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("paladin", 2, "aegis=defense").get("aegis")), 0.50) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 2, "aegis=reflect").get("aegis_reflect")), 0.40) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 2, "aegis=reflect").get("aegis")), 0.35):
		failures.append("Aegis evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("paladin", 3, "blood_pact=duration").get("leech_time")), 90.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 3, "blood_pact=ratio").get("leech")), 0.70):
		failures.append("Blood Pact evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("paladin", 4, "still_field=area").get("radius")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 4, "still_field=duration").get("silence")), 6.0):
		failures.append("Still Field evolutions did not apply")
	if int(SkillData.get_class_slot("paladin", 5, "sanctum=charges").get("skill_ward")) != 9 \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 5, "sanctum=absorb").get("absorb")), 90.0):
		failures.append("Sanctum evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("paladin", 6, "blade_storm=area").get("radius")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("paladin", 6, "blade_storm=duration").get("pulse_time")), 40.0):
		failures.append("Blade Storm evolutions did not apply")
	if SkillData.sanitize_evolutions("paladin", "hook=nope,aegis=reflect,blade_storm=area") != "aegis=reflect,blade_storm=area":
		failures.append("sanitize did not drop the unknown Hook branch")
	if not SkillData.sanitize_evolutions("warrior", "hook=duration").is_empty():
		failures.append("warrior accepted a paladin evolution")

	# Root stops walking and leaves the Golpe available. Silence blocks skills only.
	var rooted := {}
	StatusEffects.apply(rooted, "root", 0.0, float(hook["root"]))
	if StatusEffects.can_move(rooted, 1.0) or not StatusEffects.can_act(rooted, 1.0):
		failures.append("Hook root did not immobilize while leaving actions free")
	var silenced := {"alive": true, "mp": 60.0, "statuses": {}, "next_cast": {}}
	StatusEffects.apply(silenced["statuses"], "silence", 0.0, float(field["silence"]))
	if SkillEngine.can_cast(silenced, field, 4, 1.0, true) != "silence":
		failures.append("Still Field silence did not refuse a skill")
	if not StatusEffects.can_act(silenced["statuses"], 1.0):
		failures.append("silence blocked the Golpe")

	var rng := RandomNumberGenerator.new()
	rng.seed = 1

	# One skill cast is erased. The physical pool then soaks a Golpe and
	# leaves the rest of a larger hit.
	var ward_statuses := {}
	StatusEffects.apply(ward_statuses, "skill_ward", 0.0, 300.0, {"charges": 6.0})
	StatusEffects.apply(ward_statuses, "absorb", 0.0, 300.0, {"pool": 50.0})
	var warded := _pawn(ward_statuses)
	var erased: Dictionary = SkillEngine.damage(rng, {}, 9, warded, 40, "physical", 1.0, true, 0.0, 1.0, true)
	if not bool(erased.get("warded", false)) or int(erased.get("dealt", 0)) != 0 or int(warded["hp"]) != 100:
		failures.append("Sanctum did not erase the skill hit")
	if int(StatusEffects.value(ward_statuses, "skill_ward", "charges")) != 5:
		failures.append("Sanctum did not spend one skill charge")
	var golpe: Dictionary = SkillEngine.damage(rng, {}, 9, warded, 25, "physical", 1.0, true)
	if int(golpe.get("dealt", 1)) != 0 or not is_equal_approx(StatusEffects.value(ward_statuses, "absorb", "pool"), 25.0):
		failures.append("the physical pool did not soak the Golpe")
	var leftover: Dictionary = SkillEngine.damage(rng, {}, 9, warded, 30, "physical", 1.0, true)
	if int(leftover.get("dealt", 0)) != 5 or ward_statuses.has("absorb"):
		failures.append("the physical pool did not leave 5 of a 30 hit")

	# Aegis cuts a direct hit by 35% and can reflect 40% of the pre-cut amount once.
	var aegis_statuses := {}
	StatusEffects.apply(aegis_statuses, "aegis", 0.0, 10.0, {"charges": 3.0, "ratio": 0.35, "reflect": 0.40, "reflect_ready": true})
	var shielded := _pawn(aegis_statuses)
	var first: Dictionary = SkillEngine.damage(rng, {}, 9, shielded, 100, "physical", 1.0, true)
	if int(first.get("dealt", 0)) != 65 or int(first.get("reflect", 0)) != 40:
		failures.append("Aegis did not cut 100 to 65 and reflect 40")
	var second: Dictionary = SkillEngine.damage(rng, {}, 9, shielded, 100, "physical", 1.0, true)
	if int(second.get("dealt", 0)) != 65 or int(second.get("reflect", 0)) != 0:
		failures.append("Aegis reflected a second hit")
	if int(StatusEffects.value(aegis_statuses, "aegis", "charges")) != 1:
		failures.append("Aegis did not spend two charges")

	# Blood Pact: 50% of a landed Golpe is 13.
	var leech_statuses := {}
	StatusEffects.apply(leech_statuses, "leech", 0.0, 60.0, {"ratio": 0.50})
	var victim := _pawn({})
	var leeched: Dictionary = SkillEngine.damage(rng, leech_statuses, 4, victim, 25, "physical", 1.0, true)
	if int(leeched.get("leech", 0)) != 13 or int(leeched.get("dealt", 0)) != 25:
		failures.append("Blood Pact did not return 13 from a Golpe")

	# Blade Storm ticks once at 1.0 s for 5 damage inside 4 m.
	var storm_statuses := {}
	StatusEffects.apply(storm_statuses, "blade_storm", 0.0, 30.0, {
		"radius": 4.0, "amount": 5.0, "dtype": "physical", "interval": 1.0,
	})
	var early := StatusEffects.tick(storm_statuses, 0.5)
	if not (early["pulse"] as Array).is_empty():
		failures.append("Blade Storm ticked before 1 s")
	var pulsed := StatusEffects.tick(storm_statuses, 1.0)
	if (pulsed["pulse"] as Array).size() != 1:
		failures.append("Blade Storm did not tick once at 1 s")
	else:
		var pulse: Dictionary = pulsed["pulse"][0]
		if not is_equal_approx(float(pulse.get("amount", 0.0)), 5.0) or not is_equal_approx(float(pulse.get("radius", 0.0)), 4.0):
			failures.append("Blade Storm tick was not 5 damage in 4 m")

	# A Blade Storm tick is not a cast, so Sanctum keeps its charge.
	var fresh := {}
	StatusEffects.apply(fresh, "skill_ward", 0.0, 300.0, {"charges": 6.0})
	var stood := _pawn(fresh)
	var tick_hit: Dictionary = SkillEngine.damage(rng, {}, 4, stood, 5, "physical", 1.0, false)
	if bool(tick_hit.get("warded", false)) or int(tick_hit.get("dealt", 0)) != 5 or int(StatusEffects.value(fresh, "skill_ward", "charges")) != 6:
		failures.append("a Blade Storm tick spent a Sanctum charge or dealt the wrong damage")

	return {"pass": failures.is_empty(), "failures": failures}


static func _pawn(statuses: Dictionary) -> Dictionary:
	return {
		"id": 1, "hp": 100, "mp": 60.0, "max_hp": 100, "max_mp": 60,
		"alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {},
	}
