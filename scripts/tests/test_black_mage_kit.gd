extends RefCounted
## Black Mage kit locked to the 2026-12-12 numbers: Mana Shield, Shrink,
## Slumber Mist, Dark Bolt, Black Rain, Meteor.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("black_mage")
	if kit.size() != 6:
		failures.append("black_mage kit is not six skills")

	var shield: Dictionary = kit[0]
	if str(shield.get("key")) != "mana_shield" or int(shield.get("mp")) != 40 or not is_equal_approx(float(shield.get("cooldown")), 120.0) \
			or not is_equal_approx(float(shield.get("mana_shield")), 0.4) or not is_equal_approx(float(shield.get("mana_shield_cost")), 1.0) \
			or not is_equal_approx(float(shield.get("mana_shield_time")), 120.0):
		failures.append("Mana Shield does not match the brief")

	var shrink: Dictionary = kit[1]
	if str(shrink.get("key")) != "shrink" or int(shrink.get("mp")) != 22 or not is_equal_approx(float(shrink.get("cooldown")), 40.0) \
			or not is_equal_approx(float(shrink.get("shrink")), 6.0) or not is_equal_approx(float(shrink.get("slow")), 0.40) \
			or not is_equal_approx(float(shrink.get("range")), 16.0):
		failures.append("Shrink does not match the brief")

	var mist: Dictionary = kit[2]
	if str(mist.get("key")) != "slumber_mist" or int(mist.get("mp")) != 28 or not is_equal_approx(float(mist.get("cooldown")), 60.0) \
			or not is_equal_approx(float(mist.get("sleep")), 10.0) or not is_equal_approx(float(mist.get("radius")), 4.0):
		failures.append("Slumber Mist does not match the brief")

	var bolt: Dictionary = kit[3]
	if str(bolt.get("key")) != "dark_bolt" or int(bolt.get("mp")) != 28 or not is_equal_approx(float(bolt.get("cooldown")), 5.0) \
			or not is_equal_approx(float(bolt.get("range")), 16.0) or not (bolt.get("damage") == Vector2i(28, 28)) \
			or str(bolt.get("delivery")) != "projectile":
		failures.append("Dark Bolt does not match the brief")

	var rain: Dictionary = kit[4]
	if str(rain.get("key")) != "black_rain" or int(rain.get("mp")) != 32 or not is_equal_approx(float(rain.get("cooldown")), 20.0) \
			or not is_equal_approx(float(rain.get("pulse")), 6.0) or not is_equal_approx(float(rain.get("pulse_time")), 10.0) \
			or not is_equal_approx(float(rain.get("radius")), 4.0) or not is_equal_approx(float(rain.get("range")), 16.0) \
			or not bool(rain.get("ground", false)):
		failures.append("Black Rain does not match the brief")

	var meteor: Dictionary = kit[5]
	if str(meteor.get("key")) != "meteor" or int(meteor.get("mp")) != 60 or not is_equal_approx(float(meteor.get("cooldown")), 180.0) \
			or not (meteor.get("damage") == Vector2i(55, 55)) or not is_equal_approx(float(meteor.get("stun")), 2.0) \
			or not is_equal_approx(float(meteor.get("radius")), 4.0) or not is_equal_approx(float(meteor.get("range")), 16.0):
		failures.append("Meteor does not match the brief")
	if SkillData.get_class_slot("black_mage", 6)["key"] != "meteor":
		failures.append("Meteor is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 1, "mana_shield=defense").get("mana_shield")), 0.6) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 1, "mana_shield=cost").get("mana_shield_cost")), 0.5):
		failures.append("Mana Shield evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 2, "shrink=duration").get("shrink")), 9.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 2, "shrink=area").get("shrink_radius")), 4.0):
		failures.append("Shrink evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 3, "slumber_mist=duration").get("sleep")), 15.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 3, "slumber_mist=area").get("radius")), 6.0):
		failures.append("Slumber Mist evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 4, "dark_bolt=ice").get("slow")), 0.30) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 4, "dark_bolt=fire").get("dot")), 8.0):
		failures.append("Dark Bolt evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 5, "black_rain=ice").get("pulse_slow")), 0.30) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 5, "black_rain=fire").get("pulse")), 10.0):
		failures.append("Black Rain evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("black_mage", 6, "meteor=duration").get("stun")), 4.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("black_mage", 6, "meteor=area").get("radius")), 7.0):
		failures.append("Meteor evolutions did not apply")

	# Mana Shield converts 40% at 1 MP per 1 HP. The cheaper branch spends
	# half the MP for the same HP saved. The window on the skill is 120 s.
	var rng := RandomNumberGenerator.new()
	var target := {"id": 3, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "statuses": {}, "invuln_until": -1.0}
	(target["statuses"] as Dictionary)["mana_shield"] = {"until": 120.0, "at": 0.0, "rate": 0.4, "cost": 1.0}
	var converted: Dictionary = SkillEngine.damage(rng, {}, 9, target, 100, "physical", 1.0, true)
	if int(converted.get("dealt", 0)) != 60 or int(converted.get("mp_burn", 0)) != 40 or not is_equal_approx(float(target["mp"]), 110.0):
		failures.append("Mana Shield did not convert 40% at 1 MP per 1 HP")
	target = {"id": 3, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "statuses": {}, "invuln_until": -1.0}
	(target["statuses"] as Dictionary)["mana_shield"] = {"until": 120.0, "at": 0.0, "rate": 0.4, "cost": 0.5}
	var cheaper: Dictionary = SkillEngine.damage(rng, {}, 9, target, 100, "physical", 1.0, true)
	if int(cheaper.get("dealt", 0)) != 60 or int(cheaper.get("mp_burn", 0)) != 20:
		failures.append("the cheaper Mana Shield did not spend 1 MP per 2 HP")

	# Sleep blocks the Golpe and skills, and any damage wakes the pawn.
	var sleeper := {"id": 4, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "statuses": {}, "invuln_until": -1.0}
	StatusEffects.apply(sleeper["statuses"], "sleep", 0.0, 10.0)
	if StatusEffects.can_act(sleeper["statuses"], 1.0) or StatusEffects.can_move(sleeper["statuses"], 1.0):
		failures.append("sleep did not block act and move")
	var woke: Dictionary = SkillEngine.damage(rng, {}, 9, sleeper, 10, "physical", 1.0, false)
	if int(woke.get("dealt", 0)) != 10 or StatusEffects.has(sleeper["statuses"], "sleep", 1.0):
		failures.append("damage did not wake the sleeper")

	# Shrink zeroes that attacker's direct hits against the caster, and
	# damage taken by the shrunk pawn ends it.
	var caster_id := 7
	var shrunk := {"id": 8, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "statuses": {}, "invuln_until": -1.0}
	StatusEffects.apply(shrunk["statuses"], "shrink", 0.0, 6.0, {"by": float(caster_id)})
	var guarded := {"id": caster_id, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "statuses": {}, "invuln_until": -1.0}
	var zeroed: Dictionary = SkillEngine.damage(rng, shrunk["statuses"], 8, guarded, 30, "physical", 1.0, true)
	if int(zeroed.get("dealt", 0)) != 0 or int(guarded["hp"]) != 80:
		failures.append("a shrunk pawn damaged the caster")
	var ended: Dictionary = SkillEngine.damage(rng, {}, 1, shrunk, 10, "magic", 1.0, false)
	if int(ended.get("dealt", 0)) != 10 or StatusEffects.has(shrunk["statuses"], "shrink", 1.0):
		failures.append("damage did not end shrink")

	return {"pass": failures.is_empty(), "failures": failures}
