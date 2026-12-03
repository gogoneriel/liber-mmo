extends RefCounted
## Warrior kit locked to docs/design/milestone-3.md: Parry, Revitalize,
## Slash, Charge, Armor Break.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("warrior")

	if kit.size() != 5:
		failures.append("warrior kit is not five skills")

	var parry: Dictionary = kit[0]
	if str(parry.get("key")) != "parry" or int(parry.get("mp")) != 10 or not is_equal_approx(float(parry.get("cooldown")), 12.0) \
			or not is_equal_approx(float(parry.get("stance")), 5.0) or str(parry.get("target")) != "self":
		failures.append("Parry does not match the brief")

	var revitalize: Dictionary = kit[1]
	if str(revitalize.get("key")) != "revitalize" or int(revitalize.get("mp")) != 15 or not is_equal_approx(float(revitalize.get("cooldown")), 120.0) \
			or not is_equal_approx(float(revitalize.get("regen")), 0.015) or not is_equal_approx(float(revitalize.get("regen_time")), 45.0):
		failures.append("Revitalize does not match the brief")

	var slash: Dictionary = kit[2]
	if str(slash.get("key")) != "slash" or int(slash.get("mp")) != 18 or not is_equal_approx(float(slash.get("cooldown")), 6.0) \
			or not (slash.get("damage") == Vector2i(55, 80)) or not is_equal_approx(float(slash.get("range")), 3.5) \
			or str(slash.get("damage_type")) != "physical":
		failures.append("Slash does not match the brief")

	var charge: Dictionary = kit[3]
	if str(charge.get("key")) != "charge" or int(charge.get("mp")) != 30 or not is_equal_approx(float(charge.get("cooldown")), 20.0) \
			or not (charge.get("damage") == Vector2i(40, 60)) or int(charge.get("stun")) != 3 \
			or not is_equal_approx(float(charge.get("dash_stop")), 2.0) or not is_equal_approx(float(charge.get("range")), 8.0) \
			or str(charge.get("target")) != "dash":
		failures.append("Charge does not match the brief")

	var armor_break: Dictionary = kit[4]
	if str(armor_break.get("key")) != "armor_break" or int(armor_break.get("mp")) != 30 or not is_equal_approx(float(armor_break.get("cooldown")), 12.0) \
			or not (armor_break.get("damage") == Vector2i(50, 70)) or not is_equal_approx(float(armor_break.get("vulnerability")), 0.25) \
			or not is_equal_approx(float(armor_break.get("vulnerability_time")), 12.0) or not is_equal_approx(float(armor_break.get("range")), 3.5):
		failures.append("Armor Break does not match the brief")

	# Signature behavior: Revitalize ticks round(1.5% of max HP), 2 for the
	# warrior's 130.
	if int(round(float(revitalize["regen"]) * 130.0)) != 2:
		failures.append("Revitalize tick is not 2 HP for the warrior")

	# Signature behavior: Armor Break's vulnerability amplifies the next
	# physical hit by 25% through the pipeline.
	var statuses := {}
	StatusEffects.apply(statuses, "vulnerability", 0.0, float(armor_break["vulnerability_time"]), {"value": float(armor_break["vulnerability"])})
	var rng := RandomNumberGenerator.new()
	var target := {"id": 1, "hp": 130, "mp": 0.0, "max_hp": 130, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {}}
	SkillEngine.damage(rng, {}, 9, target, 60, "physical", 1.0, true)
	if int(target["hp"]) != 55:
		failures.append("Armor Break vulnerability did not add 25% to the hit")

	return {"pass": failures.is_empty(), "failures": failures}
