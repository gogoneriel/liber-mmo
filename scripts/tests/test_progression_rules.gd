extends RefCounted
## Unit tests for ProgressionRules: Lv 1-99 XP curve, stat points, evolutions.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var prev := 0
	for lv in range(1, ProgressionRules.MAX_LEVEL):
		var need := ProgressionRules.exp_for_next(lv)
		if need <= prev:
			failures.append("exp_for_next must grow every level (lv %d)" % lv)
			break
		prev = need
	if ProgressionRules.exp_for_next(ProgressionRules.MAX_LEVEL) != 0:
		failures.append("max level needs no further exp")

	# Level-ups grant 3 stat points each and carry the remainder.
	var need1 := ProgressionRules.exp_for_next(1)
	var r := ProgressionRules.apply_exp(1, 0, 0, need1 + 5)
	if int(r["level"]) != 2 or int(r["exp"]) != 5 or int(r["stat_points"]) != ProgressionRules.STAT_POINTS_PER_LEVEL:
		failures.append("one level-up should leave 5 exp and 3 points, got %s" % str(r))
	var big := ProgressionRules.apply_exp(1, 0, 0, 1_000_000)
	if int(big["level"]) < 30 or int(big["stat_points"]) != (int(big["level"]) - 1) * ProgressionRules.STAT_POINTS_PER_LEVEL:
		failures.append("multi level-up must grant points for every level gained")
	var capped := ProgressionRules.apply_exp(ProgressionRules.MAX_LEVEL, 0, 0, 5000)
	if int(capped["level"]) != ProgressionRules.MAX_LEVEL or int(capped["exp"]) != 0:
		failures.append("max level must clamp exp to 0")

	# Mob XP: boss > normal, far-below mobs pay less, party bonus is capped.
	var normal := ProgressionRules.mob_kill_exp(10, 10)
	if ProgressionRules.mob_kill_exp(10, 10, true) <= normal:
		failures.append("boss xp must exceed normal xp")
	if ProgressionRules.mob_kill_exp(10, 30) >= normal:
		failures.append("grey mobs must pay less xp")
	if ProgressionRules.mob_kill_exp(10, 10, false, 6) > int(ceil(float(normal) * 1.26)):
		failures.append("party bonus must cap at +25%")
	if ProgressionRules.mob_kill_exp(1, 99) < 4:
		failures.append("xp floor is 4")

	# Allocation.
	var a := ProgressionRules.allocate_stat(ProgressionRules.default_stats(), 3, "vit", 2)
	if not bool(a["ok"]) or int((a["stats"] as Dictionary)["vit"]) != 2 or int(a["stat_points"]) != 1:
		failures.append("allocating 2 vit should leave 1 point")
	if bool(ProgressionRules.allocate_stat(a["stats"], 1, "luck")["ok"]):
		failures.append("unknown stat must be rejected")
	if bool(ProgressionRules.allocate_stat(a["stats"], 0, "str")["ok"]):
		failures.append("allocating without points must fail")
	var reset := ProgressionRules.reset_stats(10)
	if int(reset["stat_points"]) != 9 * ProgressionRules.STAT_POINTS_PER_LEVEL:
		failures.append("reset must refund every earned point")
	var clean := ProgressionRules.sanitize_stats({"vit": -5, "str": 3, "hax": 9})
	if int(clean["vit"]) != 0 or int(clean["str"]) != 3 or clean.has("hax"):
		failures.append("sanitize_stats must clamp and drop unknown keys")

	# Derived stats grow with level, stats and gear.
	var base := ProgressionRules.compute_derived_stats("paladin", 1, ProgressionRules.default_stats(), ItemRules.empty_equipment())
	var lvl20 := ProgressionRules.compute_derived_stats("paladin", 20, ProgressionRules.default_stats(), ItemRules.empty_equipment())
	if int(lvl20["max_hp"]) <= int(base["max_hp"]) or int(lvl20["atk_bonus"]) <= int(base["atk_bonus"]):
		failures.append("level must grow hp and attack")
	var vit_heavy := ProgressionRules.compute_derived_stats("paladin", 1, {"vit": 10, "str": 0, "int": 0, "agi": 0}, ItemRules.empty_equipment())
	if int(vit_heavy["max_hp"]) <= int(base["max_hp"]):
		failures.append("vit must add hp")
	var geared := ProgressionRules.compute_derived_stats("paladin", 1, ProgressionRules.default_stats(), {"weapon": ItemRules.make_item("iron_blade", "epic", "t1")})
	if int(geared["atk_bonus"]) <= int(base["atk_bonus"]):
		failures.append("gear must add attack")
	if ProgressionRules.apply_defense(10, 1000) < 1 or ProgressionRules.apply_defense(10, 1000) >= 10:
		failures.append("defense must reduce damage but leave at least 1")
	if ProgressionRules.apply_defense(1, 1000) != 1 or ProgressionRules.apply_defense(0, 50) != 0:
		failures.append("defense edge cases: 1 stays 1, 0 stays 0")

	# Evolutions are level gated.
	if ProgressionRules.unlocked_evolution_slots(1) != 0 or ProgressionRules.unlocked_evolution_slots(30) < 6:
		failures.append("evolution slots: 0 at lv1, 6 at lv30")
	var picks: PackedStringArray = []
	for row in SkillData.evolution_rows("paladin"):
		var branches: Array = (row as Dictionary)["branches"]
		if not branches.is_empty():
			picks.append("%s=%s" % [str((row as Dictionary)["key"]), str((branches[0] as Dictionary)["id"])])
	var evo_str := ",".join(picks)
	if not evo_str.is_empty():
		if ProgressionRules.clamp_evolutions_for_level("paladin", evo_str, 1) != "":
			failures.append("lv1 must not keep any evolution")
		if ProgressionRules.clamp_evolutions_for_level("paladin", evo_str, 99) != SkillData.sanitize_evolutions("paladin", evo_str):
			failures.append("lv99 keeps every valid evolution")

	return {"pass": failures.is_empty(), "failures": failures}
