extends RefCounted
## Unit tests for Assassin Shadow Clones: 50% damage, 50% skill & debuff
## potency/duration scaling, non-recursive mirroring, 50% clone blind chance,
## and real-player status priority over clone statuses.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Recursion guard.
	if CloneRules.should_mirror_skill("shadow_clones"):
		failures.append("shadow_clones must never mirror itself")
	for key in ["shadow_blink", "vanish", "blinding_powder", "killer_instinct", "adrenaline"]:
		if not CloneRules.should_mirror_skill(key):
			failures.append("%s should be mirrored by Shadow Clones" % key)

	# 2. 50% basic damage scaling.
	if CloneRules.scale_damage(25, 0.5) != 13:
		failures.append("50% of 25 damage should round to 13")
	if CloneRules.scale_damage(1, 0.5) != 1:
		failures.append("positive scaled damage must stay at least 1")

	# 3. 50% skill damage & debuff scaling (Shadow Blink, Blinding Powder, Vanish).
	var blink := CloneRules.scale_skill(SkillData.get_class_slot("assassin", 1), 0.5)
	if blink["damage"] != Vector2i(8, 8):
		failures.append("clone Shadow Blink damage did not scale to 8 (got %s)" % str(blink["damage"]))
	if not is_equal_approx(float(blink["stun"]), 1.5):
		failures.append("clone Shadow Blink stun did not scale to 1.5s (got %.2f)" % float(blink["stun"]))
	if not bool(blink.get("from_clone", false)):
		failures.append("scaled clone skill missing from_clone flag")

	var powder := CloneRules.scale_skill(SkillData.get_class_slot("assassin", 3), 0.5)
	if not is_equal_approx(float(powder["blind"]), 2.5) or not is_equal_approx(float(powder.get("blind_chance", 0.0)), 0.5):
		failures.append("clone Blinding Powder did not scale blind to 2.5s at 50% chance")

	var vanish := CloneRules.scale_skill(SkillData.get_class_slot("assassin", 2), 0.5)
	if not is_equal_approx(float(vanish["stealth"]), 20.0):
		failures.append("clone Vanish stealth window should match owner duration (20s)")

	# 4. Real player debuff overrides clone debuff; clone never downgrades real debuff.
	var statuses := {}
	StatusEffects.apply(statuses, "slow", 0.0, 2.0, {"value": 0.2, "from_clone": true})
	if not bool((statuses["slow"] as Dictionary).get("from_clone", false)):
		failures.append("clone slow did not keep from_clone tag")
	StatusEffects.apply(statuses, "slow", 0.5, 4.0, {"value": 0.4})
	if bool((statuses["slow"] as Dictionary).get("from_clone", false)) or not is_equal_approx(StatusEffects.value(statuses, "slow", "value"), 0.4):
		failures.append("real player slow did not override clone slow")
	# Now a clone tries to apply slow on top of the active real slow: must not overwrite.
	StatusEffects.apply(statuses, "slow", 1.0, 10.0, {"value": 0.9, "from_clone": true})
	if bool((statuses["slow"] as Dictionary).get("from_clone", false)) or not is_equal_approx(StatusEffects.value(statuses, "slow", "value"), 0.4):
		failures.append("clone slow must not overwrite active real-player slow")

	# 5. 50% clone blind chance vs 100% real blind.
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var clone_blind := {"blind": {"until": 10.0, "at": 0.0, "chance": 0.5, "from_clone": true}}
	var misses := 0
	var hits := 0
	for _i in 60:
		var target := {"id": 2, "hp": 100, "mp": 50.0, "max_hp": 100, "max_mp": 50, "alive": true, "statuses": {}, "invuln_until": -1.0}
		var res := SkillEngine.damage(rng, clone_blind, 1, target, 20, "physical", 1.0, true)
		if bool(res.get("evaded", false)):
			misses += 1
		else:
			hits += 1
	if misses < 15 or hits < 15:
		failures.append("50%% clone blind should split hits/misses roughly evenly (hits=%d misses=%d)" % [hits, misses])

	return {"pass": failures.is_empty(), "failures": failures}
