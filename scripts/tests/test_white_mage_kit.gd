extends RefCounted
## White Mage kit locked to docs/design/milestone-3.md: Holy Bolt, Cure,
## Magic Shield, Bless, Regeneration.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("white_mage")

	if kit.size() != 5:
		failures.append("white_mage kit is not five skills")

	var holy_bolt: Dictionary = kit[0]
	if str(holy_bolt.get("key")) != "holy_bolt" or int(holy_bolt.get("mp")) != 22 or not is_equal_approx(float(holy_bolt.get("cooldown")), 2.0) \
			or not (holy_bolt.get("damage") == Vector2i(60, 85)) or str(holy_bolt.get("damage_type")) != "magic" \
			or str(holy_bolt.get("delivery")) != "projectile" or str(holy_bolt.get("projectile")) != "bolt" \
			or not is_equal_approx(float(holy_bolt.get("range")), 15.0):
		failures.append("Holy Bolt does not match the brief")
	if holy_bolt.has("undead"):
		failures.append("Holy Bolt still carries the dropped undead bonus")

	var cure: Dictionary = kit[1]
	if str(cure.get("key")) != "cure" or int(cure.get("mp")) != 40 or not is_equal_approx(float(cure.get("cooldown")), 4.0) \
			or not (cure.get("heal") == Vector2i(150, 220)) or str(cure.get("target")) != "ally" \
			or not is_equal_approx(float(cure.get("range")), 14.0):
		failures.append("Cure does not match the brief")

	var magic_shield: Dictionary = kit[2]
	if str(magic_shield.get("key")) != "magic_shield" or int(magic_shield.get("mp")) != 45 or not is_equal_approx(float(magic_shield.get("cooldown")), 20.0) \
			or not is_equal_approx(float(magic_shield.get("absorb")), 250.0) or not is_equal_approx(float(magic_shield.get("absorb_time")), 10.0) \
			or str(magic_shield.get("target")) != "ally" or not is_equal_approx(float(magic_shield.get("range")), 12.0):
		failures.append("Magic Shield does not match the brief")

	var bless: Dictionary = kit[3]
	if str(bless.get("key")) != "bless" or int(bless.get("mp")) != 35 or not is_equal_approx(float(bless.get("cooldown")), 10.0) \
			or not is_equal_approx(float(bless.get("bless")), 300.0) or not is_equal_approx(float(bless.get("range")), 12.0):
		failures.append("Bless does not match the brief")

	var regeneration: Dictionary = kit[4]
	if str(regeneration.get("key")) != "regeneration" or int(regeneration.get("mp")) != 30 or not is_equal_approx(float(regeneration.get("cooldown")), 15.0) \
			or int(regeneration.get("hot")) != 30 or not is_equal_approx(float(regeneration.get("hot_interval")), 2.0) \
			or not is_equal_approx(float(regeneration.get("hot_time")), 10.0) or not is_equal_approx(float(regeneration.get("range")), 12.0):
		failures.append("Regeneration does not match the brief")

	# Signature behavior: Magic Shield absorbs physical but not magic.
	var statuses := {}
	StatusEffects.apply(statuses, "absorb", 0.0, float(magic_shield["absorb_time"]), {"pool": float(magic_shield["absorb"])})
	var rng := RandomNumberGenerator.new()
	var target := {"id": 1, "hp": 80, "mp": 0.0, "max_hp": 80, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {}}
	var result: Dictionary = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 1.0, true)
	if int(result["dealt"]) != 0 or int(target["hp"]) != 80:
		failures.append("Magic Shield did not absorb the physical hit")
	result = SkillEngine.damage(rng, {}, 9, target, 60, "magic", 1.0, true)
	if int(result["dealt"]) != 60 or int(target["hp"]) != 20:
		failures.append("Magic Shield absorbed the magic hit")

	# Signature behavior: Bless adds 15% to the blessed attacker.
	var blessed := {"bless": {"until": 300.0, "at": 0.0}}
	var victim := {"id": 2, "hp": 100, "mp": 0.0, "max_hp": 100, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": {}, "next_cast": {}}
	result = SkillEngine.damage(rng, blessed, 9, victim, 60, "magic", 1.0, true)
	if int(result["dealt"]) != 69:
		failures.append("Bless is not +15% damage")

	# Signature behavior: Regeneration ticks 30 every 2 s, five times.
	var hot := {}
	StatusEffects.apply(hot, "hot", 0.0, float(regeneration["hot_time"]),
		{"amount": int(regeneration["hot"]), "interval": float(regeneration["hot_interval"])})
	var heals := 0
	var now := 0.1
	while now <= 10.2:
		var events := StatusEffects.tick(hot, now)
		heals += (events["heal"] as Array).size()
		now += 0.1
	if heals != 5:
		failures.append("Regeneration did not tick 5 times (got %d)" % heals)

	return {"pass": failures.is_empty(), "failures": failures}
