extends RefCounted
## Black Mage kit locked to docs/design/milestone-3.md: Mana Draw,
## Fireball, Polymorph, Shockwave, Mana Shield.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("black_mage")

	if kit.size() != 5:
		failures.append("black_mage kit is not five skills")

	var mana_draw: Dictionary = kit[0]
	if str(mana_draw.get("key")) != "mana_draw" or int(mana_draw.get("mp")) != 10 or not is_equal_approx(float(mana_draw.get("cooldown")), 120.0) \
			or not (mana_draw.get("mana_restore") == Vector2i(50, 100)) or str(mana_draw.get("target")) != "self":
		failures.append("Mana Draw does not match the brief")

	var fireball: Dictionary = kit[1]
	if str(fireball.get("key")) != "fireball" or int(fireball.get("mp")) != 28 or not is_equal_approx(float(fireball.get("cooldown")), 4.0) \
			or not (fireball.get("damage") == Vector2i(70, 95)) or str(fireball.get("damage_type")) != "magic" \
			or not is_equal_approx(float(fireball.get("dot")), 20.0) or not is_equal_approx(float(fireball.get("dot_time")), 6.0) \
			or str(fireball.get("dot_type")) != "magic" or not is_equal_approx(float(fireball.get("crit_chance")), 0.25) \
			or not is_equal_approx(float(fireball.get("crit_mult")), 1.5) or not is_equal_approx(float(fireball.get("range")), 16.0) \
			or str(fireball.get("projectile")) != "bolt":
		failures.append("Fireball does not match the brief")

	var polymorph: Dictionary = kit[2]
	if str(polymorph.get("key")) != "polymorph" or int(polymorph.get("mp")) != 50 or not is_equal_approx(float(polymorph.get("cooldown")), 40.0) \
			or not is_equal_approx(float(polymorph.get("polymorph")), 15.0) or not is_equal_approx(float(polymorph.get("range")), 14.0) \
			or str(polymorph.get("delivery")) != "projectile":
		failures.append("Polymorph does not match the brief")
	if polymorph.has("damage"):
		failures.append("Polymorph deals damage")

	var shockwave: Dictionary = kit[3]
	if str(shockwave.get("key")) != "shockwave" or int(shockwave.get("mp")) != 25 or not is_equal_approx(float(shockwave.get("cooldown")), 8.0) \
			or not (shockwave.get("damage") == Vector2i(55, 75)) or str(shockwave.get("damage_type")) != "magic" \
			or not is_equal_approx(float(shockwave.get("slow")), 0.35) or not is_equal_approx(float(shockwave.get("slow_time")), 6.0) \
			or not is_equal_approx(float(shockwave.get("range")), 15.0):
		failures.append("Shockwave does not match the brief")

	var mana_shield: Dictionary = kit[4]
	if str(mana_shield.get("key")) != "mana_shield" or int(mana_shield.get("mp")) != 40 or not is_equal_approx(float(mana_shield.get("cooldown")), 25.0) \
			or not is_equal_approx(float(mana_shield.get("mana_shield")), 0.4) or not is_equal_approx(float(mana_shield.get("mana_shield_time")), 12.0) \
			or str(mana_shield.get("target")) != "self":
		failures.append("Mana Shield does not match the brief")

	# Signature behavior: Mana Draw restores a 50-100% roll of max MP.
	var rng := RandomNumberGenerator.new()
	var drawn := {"id": 1, "hp": 80, "mp": 0.0, "max_hp": 80, "max_mp": 150, "alive": true}
	var pct := SkillEngine.roll_int(rng, mana_draw["mana_restore"])
	if pct < 50 or pct > 100:
		failures.append("Mana Draw rolled out of the 50-100% band")
	if SkillEngine.restore_mp(drawn, int(round(150.0 * pct / 100.0))) != int(round(150.0 * pct / 100.0)):
		failures.append("Mana Draw did not restore its roll")

	# Signature behavior: Mana Shield converts 40% of a hit into MP loss.
	var statuses := {}
	StatusEffects.apply(statuses, "mana_shield", 0.0, float(mana_shield["mana_shield_time"]), {"rate": float(mana_shield["mana_shield"])})
	var target := {"id": 2, "hp": 80, "mp": 150.0, "max_hp": 80, "max_mp": 150, "alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {}}
	var result: Dictionary = SkillEngine.damage(rng, {}, 9, target, 100, "magic", 1.0, true)
	if int(result["dealt"]) != 60 or int(result["mp_burn"]) != 40 or not is_equal_approx(float(target["mp"]), 110.0):
		failures.append("Mana Shield did not convert 40% to MP")

	# Signature behavior: a crit Fireball multiplies by 1.5 (chance pinned
	# to 1.0 here; the kit data carries the real 25%).
	var victim := {"id": 3, "hp": 200, "mp": 0.0, "max_hp": 200, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": {}, "next_cast": {}}
	result = SkillEngine.damage(rng, {}, 9, victim, 80, "magic", 1.0, true, 1.0, float(fireball["crit_mult"]))
	# 80 x1.5 = 120; without the crit it would be 80.
	if int(result["dealt"]) != 120:
		failures.append("guaranteed Fireball crit is not x1.5")

	# Signature behavior: polymorph blocks skills but not walking, and any
	# damage breaks it.
	var poly := {}
	StatusEffects.apply(poly, "polymorph", 0.0, float(polymorph["polymorph"]))
	if StatusEffects.can_act(poly, 1.0) or not StatusEffects.can_move(poly, 1.0):
		failures.append("polymorph act/move rules are wrong")
	if not is_equal_approx(StatusEffects.speed_factor(poly, 1.0), 0.8):
		failures.append("polymorph speed is not 0.8")
	var critter := {"id": 4, "hp": 100, "mp": 0.0, "max_hp": 100, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": poly, "next_cast": {}}
	result = SkillEngine.damage(rng, {}, 9, critter, 10, "physical", 1.0, true)
	if not bool(result["broke_polymorph"]):
		failures.append("damage did not break polymorph")

	return {"pass": failures.is_empty(), "failures": failures}
