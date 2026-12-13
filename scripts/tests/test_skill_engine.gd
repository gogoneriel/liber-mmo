extends RefCounted
## Unit tests for SkillEngine: rolls, acceptance, commit, the damage pipeline
## with every modifier, heals and MP, per docs/design/milestone-3.md.


static func fresh_target() -> Dictionary:
	return {
		"id": 1, "hp": 100, "mp": 100.0, "max_hp": 100, "max_mp": 100,
		"alive": true, "invuln_until": -1.0, "statuses": {}, "next_cast": {},
	}


static func run() -> Dictionary:
	var failures: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	# Rolls stay inside the range; a flat range never varies.
	var out_of_range := false
	for _i in range(200):
		var roll := SkillEngine.roll_int(rng, Vector2i(40, 60))
		if roll < 40 or roll > 60:
			out_of_range = true
	if out_of_range:
		failures.append("roll_int left the [40, 60] range")
	if SkillEngine.roll_int(rng, Vector2i(50, 50)) != 50:
		failures.append("flat roll is not flat")

	# Acceptance reasons: dead, phase, cc, mp, cooldown; "" when accepted.
	var caster := {"alive": true, "mp": 100.0, "statuses": {}, "next_cast": {}}
	var skill := {"mp": 25.0, "cooldown": 12.0}
	if SkillEngine.can_cast(caster, skill, 2, 10.0, false) != "phase":
		failures.append("missing phase reason")
	if SkillEngine.can_cast(caster, skill, 2, 10.0, true) != "":
		failures.append("healthy cast refused")
	var dead := caster.duplicate(true)
	dead["alive"] = false
	if SkillEngine.can_cast(dead, skill, 2, 10.0, true) != "dead":
		failures.append("missing dead reason")
	var stunned := caster.duplicate(true)
	stunned["statuses"] = {"stun": {"until": 20.0, "at": 0.0}}
	if SkillEngine.can_cast(stunned, skill, 2, 10.0, true) != "cc":
		failures.append("missing cc reason")
	var broke := caster.duplicate(true)
	broke["mp"] = 10.0
	if SkillEngine.can_cast(broke, skill, 2, 10.0, true) != "mp":
		failures.append("missing mp reason")
	var cooling := caster.duplicate(true)
	cooling["next_cast"] = {2: 22.0}
	if SkillEngine.can_cast(cooling, skill, 2, 10.0, true) != "cooldown":
		failures.append("missing cooldown reason")

	# Commit: MP down, slot cooldown armed, stealth broken by any skill use.
	var committed := {"alive": true, "mp": 60.0, "statuses": {"stealth": {"until": 30.0, "at": 0.0}}, "next_cast": {}}
	SkillEngine.commit(committed, {"mp": 25.0, "cooldown": 12.0}, 3, 10.0)
	if not is_equal_approx(float(committed["mp"]), 35.0):
		failures.append("commit did not spend 25 MP")
	if not is_equal_approx(float((committed["next_cast"] as Dictionary).get(3, 0.0)), 22.0):
		failures.append("commit did not arm the slot cooldown")
	if (committed["statuses"] as Dictionary).has("stealth"):
		failures.append("commit did not break stealth")

	# Pipeline: invulnerability ignores the whole hit.
	var target := fresh_target()
	target["invuln_until"] = 20.0
	var result: Dictionary = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 0 or not bool(result["invuln"]):
		failures.append("invulnerable target took damage")

	# Stance negates the next direct hit and is consumed.
	target = fresh_target()
	(target["statuses"] as Dictionary)["stance"] = {"until": 15.0, "at": 5.0}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 0 or not bool(result["parried"]) or (target["statuses"] as Dictionary).has("stance"):
		failures.append("stance did not negate and consume")
	# A DoT tick is not direct: stance stays, damage lands.
	target = fresh_target()
	(target["statuses"] as Dictionary)["stance"] = {"until": 15.0, "at": 5.0}
	result = SkillEngine.damage(rng, {}, 9, target, 25, "physical", 10.0, false)
	if int(result["dealt"]) != 25 or not (target["statuses"] as Dictionary).has("stance"):
		failures.append("dot tick was blocked by stance")

	# Evasion 1.0 dodges direct hits only.
	target = fresh_target()
	(target["statuses"] as Dictionary)["evasion"] = {"until": 15.0, "at": 5.0, "value": 1.0}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 0 or not bool(result["evaded"]):
		failures.append("evasion 1.0 did not dodge")

	# Base damage and the kill flag.
	target = fresh_target()
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 60 or int(target["hp"]) != 40:
		failures.append("plain damage math is wrong")
	result = SkillEngine.damage(rng, {}, 9, target, 50, "physical", 10.0, true)
	if not bool(result["killed"]) or int(target["hp"]) != 0:
		failures.append("the kill flag did not trip at 0 hp")

	# Crit: 25% chance on the roll, x1.5 on the damage.
	target = fresh_target()
	result = SkillEngine.damage(rng, {}, 9, target, 60, "magic", 10.0, true, 1.0, 1.5)
	if int(result["dealt"]) != 90:
		failures.append("guaranteed crit is not x1.5")

	# Bless on the attacker: +15%.
	target = fresh_target()
	result = SkillEngine.damage(rng, {"bless": {"until": 20.0, "at": 0.0}}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 69:
		failures.append("bless is not +15%")

	# Provoke: -30% unless the target is the provoking paladin.
	var provoked := {"provoke": {"until": 20.0, "at": 0.0, "by": 9}}
	target = fresh_target()
	result = SkillEngine.damage(rng, provoked, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 42:
		failures.append("provoke is not -30% against the paladin")
	target = fresh_target()
	target["id"] = 9
	result = SkillEngine.damage(rng, provoked, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 60:
		failures.append("provoke reduced damage against the paladin itself")

	# Vulnerability: +X% physical received only.
	target = fresh_target()
	(target["statuses"] as Dictionary)["vulnerability"] = {"until": 20.0, "at": 0.0, "value": 0.25}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 75:
		failures.append("vulnerability is not +25% physical")
	target = fresh_target()
	(target["statuses"] as Dictionary)["vulnerability"] = {"until": 20.0, "at": 0.0, "value": 0.25}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "magic", 10.0, true)
	if int(result["dealt"]) != 60:
		failures.append("vulnerability amplified magic")

	# Guardian: -30% of everything.
	target = fresh_target()
	(target["statuses"] as Dictionary)["guardian"] = {"until": 20.0, "at": 0.0}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "magic", 10.0, true)
	if int(result["dealt"]) != 42:
		failures.append("guardian is not -30%")

	# Magic Shield absorbs physical only, drains the pool, drops at zero.
	target = fresh_target()
	(target["statuses"] as Dictionary)["absorb"] = {"until": 20.0, "at": 0.0, "pool": 250.0}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 0 or int(target["hp"]) != 100:
		failures.append("absorb did not eat the physical hit")
	if not is_equal_approx(float((target["statuses"]["absorb"] as Dictionary)["pool"]), 190.0):
		failures.append("absorb pool did not drain by the damage")
	result = SkillEngine.damage(rng, {}, 9, target, 60, "magic", 10.0, true)
	if int(result["dealt"]) != 60:
		failures.append("absorb ate the magic hit")
	(target["statuses"] as Dictionary)["absorb"] = {"until": 20.0, "at": 0.0, "pool": 10.0}
	result = SkillEngine.damage(rng, {}, 9, target, 60, "physical", 10.0, true)
	if int(result["dealt"]) != 50 or (target["statuses"] as Dictionary).has("absorb"):
		failures.append("absorb did not spill or drop at an empty pool")

	# Mana Shield: 40% of the damage converts to MP at 1 MP per 1 HP.
	target = fresh_target()
	(target["statuses"] as Dictionary)["mana_shield"] = {"until": 20.0, "at": 0.0, "rate": 0.4}
	result = SkillEngine.damage(rng, {}, 9, target, 100, "physical", 10.0, true)
	if int(result["dealt"]) != 60 or int(target["hp"]) != 40 or int(result["mp_burn"]) != 40 or not is_equal_approx(float(target["mp"]), 60.0):
		failures.append("mana shield did not convert 40% to MP")

	# Damage breaks Vanish and polymorph; Fade holds.
	target = fresh_target()
	(target["statuses"] as Dictionary)["stealth"] = {"until": 20.0, "at": 0.0, "break_on_damage": true}
	(target["statuses"] as Dictionary)["polymorph"] = {"until": 20.0, "at": 0.0}
	result = SkillEngine.damage(rng, {}, 9, target, 10, "physical", 10.0, true)
	if not bool(result["broke_stealth"]) or not bool(result["broke_polymorph"]):
		failures.append("damage did not break vanish or polymorph")
	target = fresh_target()
	(target["statuses"] as Dictionary)["stealth"] = {"until": 20.0, "at": 0.0, "break_on_damage": false}
	result = SkillEngine.damage(rng, {}, 9, target, 10, "physical", 10.0, true)
	if bool(result["broke_stealth"]):
		failures.append("damage broke fade")

	# Heals clamp at max HP and never touch the dead.
	var wounded := fresh_target()
	wounded["hp"] = 30
	if SkillEngine.heal(wounded, 120) != 70 or int(wounded["hp"]) != 100:
		failures.append("heal did not clamp at max")
	var dead_target := fresh_target()
	dead_target["hp"] = 0
	dead_target["alive"] = false
	if SkillEngine.heal(dead_target, 100) != 0:
		failures.append("heal raised the dead")

	# MP restore clamps at max.
	var drained := fresh_target()
	drained["mp"] = 40.0
	if SkillEngine.restore_mp(drained, 100) != 60 or not is_equal_approx(float(drained["mp"]), 100.0):
		failures.append("restore_mp did not clamp at max")
	# Mana Draw rolls 50-100% of max MP.
	var drawn := fresh_target()
	drawn["mp"] = 0.0
	drawn["max_mp"] = 150
	var pct := SkillEngine.roll_int(rng, Vector2i(50, 100))
	var restored := SkillEngine.restore_mp(drawn, int(round(150.0 * pct / 100.0)))
	if restored < 75 or restored > 150:
		failures.append("mana draw restored out of the 50-100% band")

	# Ally-or-self: the locked ally in range, else the caster.
	var allies := [
		{"id": 5, "x": 3.0, "z": 4.0},
		{"id": 6, "x": 100.0, "z": 0.0},
	]
	var me := {"id": 2, "x": 0.0, "z": 0.0}
	if int(SkillEngine.resolve_ally(me, 5, allies, 12.0)["id"]) != 5:
		failures.append("ally in range was not resolved")
	if int(SkillEngine.resolve_ally(me, 6, allies, 12.0)["id"]) != 2:
		failures.append("ally out of range did not fall back to self")
	if int(SkillEngine.resolve_ally(me, 99, allies, 12.0)["id"]) != 2:
		failures.append("unknown ally did not fall back to self")

	# The ultimate is refused with no shard when the caller knows the bag.
	var ult := {"mp": 10, "cooldown": 1.0, "shards": 1}
	var rich := {"alive": true, "mp": 100.0, "statuses": {}, "next_cast": {}, "shards": 1}
	var poor := {"alive": true, "mp": 100.0, "statuses": {}, "next_cast": {}, "shards": 0}
	if SkillEngine.can_cast(rich, ult, 6, 10.0, true) != "":
		failures.append("an ultimate with 1 shard was refused")
	if SkillEngine.can_cast(poor, ult, 6, 10.0, true) != "shards":
		failures.append("an ultimate with 0 shards was accepted")
	if SkillEngine.can_cast(poor, {"mp": 10, "cooldown": 1.0}, 1, 10.0, true) != "":
		failures.append("a skill without a shard cost was refused for shards")
	var no_bag := {"alive": true, "mp": 100.0, "statuses": {}, "next_cast": {}}
	if SkillEngine.can_cast(no_bag, ult, 6, 10.0, true) != "":
		failures.append("the engine refused on shards without being told the bag")

	return {"pass": failures.is_empty(), "failures": failures}
