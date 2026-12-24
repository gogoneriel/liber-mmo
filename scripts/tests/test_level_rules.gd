extends RefCounted
## LevelRules: the 15% XP curve, per-class growth, ATK and crit steps.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if LevelRules.xp_to_next(1) != 50:
		failures.append("level 1 does not cost 50")
	if LevelRules.xp_to_next(2) != 57:
		failures.append("level 2 does not cost 57, got %d" % LevelRules.xp_to_next(2))
	if LevelRules.xp_to_next(10) != 176:
		failures.append("level 10 does not cost 176, got %d" % LevelRules.xp_to_next(10))
	if LevelRules.xp_to_next(20) != 712:
		failures.append("level 20 does not cost 712, got %d" % LevelRules.xp_to_next(20))
	if LevelRules.MAX_LEVEL != 50:
		failures.append("the level cap is not 50")
	for lv in range(1, LevelRules.MAX_LEVEL - 1):
		if LevelRules.xp_to_next(lv + 1) <= LevelRules.xp_to_next(lv):
			failures.append("level %d is not harder than %d" % [lv + 1, lv])
			break
	if LevelRules.xp_to_next(0) != 50:
		failures.append("level 0 is not clamped to level 1")

	for code in ["warrior", "paladin"]:
		if LevelRules.gain_hp(code) != 10 or LevelRules.gain_mp(code) != 6:
			failures.append("%s does not gain +10 HP +6 MP" % code)
	for code in ["assassin", "archer"]:
		if LevelRules.gain_hp(code) != 8 or LevelRules.gain_mp(code) != 8:
			failures.append("%s does not gain +8 HP +8 MP" % code)
	for code in ["white_mage", "black_mage"]:
		if LevelRules.gain_hp(code) != 8 or LevelRules.gain_mp(code) != 10:
			failures.append("%s does not gain +8 HP +10 MP" % code)

	for code in ClassData.STATS:
		if LevelRules.max_hp(code, 1) != ClassData.max_hp(code) or LevelRules.max_mp(code, 1) != ClassData.max_mp(code):
			failures.append("%s level 1 differs from the class base" % code)
	if LevelRules.max_hp("warrior", 11) != 230 or LevelRules.max_mp("warrior", 11) != 110:
		failures.append("warrior level 11 is not 230 HP / 110 MP")
	if LevelRules.max_hp("black_mage", 21) != 240 or LevelRules.max_mp("black_mage", 21) != 350:
		failures.append("black mage level 21 is not 240 HP / 350 MP")
	if LevelRules.max_hp("archer", 3) != 106 or LevelRules.max_mp("archer", 3) != 86:
		failures.append("archer level 3 is not 106 HP / 86 MP")

	if LevelRules.atk(1) != 25 or LevelRules.atk(2) != 30 or LevelRules.atk(20) != 120:
		failures.append("ATK is not 25 plus 5 per level")
	if not is_equal_approx(LevelRules.atk_multiplier(1), 1.0):
		failures.append("level 1 changes damage")
	if LevelRules.scale_damage(25, 1) != 25 or LevelRules.scale_damage(25, 2) != 30:
		failures.append("Golpe does not follow ATK")
	if LevelRules.scale_damage(0, 5) != 0:
		failures.append("a zero hit grew")

	if not is_equal_approx(LevelRules.crit_chance(1), 0.0):
		failures.append("level 1 has crit chance")
	if not is_equal_approx(LevelRules.crit_chance(21), 0.10):
		failures.append("crit chance is not +0.5 points per level")
	if not is_equal_approx(LevelRules.crit_damage_bonus(1), 0.0):
		failures.append("level 1 has crit damage")
	if not is_equal_approx(LevelRules.crit_damage_bonus(21), 1.0):
		failures.append("crit damage is not +5 points per level")

	var ding := LevelRules.grant(1, 40, 20)
	if int(ding["level"]) != 2 or int(ding["exp"]) != 10:
		failures.append("40 + 20 XP at level 1 does not leave level 2 with 10")
	var jump := LevelRules.grant(1, 0, 200)
	if int(jump["level"]) != 4 or int(jump["exp"]) != 27:
		failures.append("200 XP at level 1 does not stop at level 4 with 27, got %s" % str(jump))
	var capped := LevelRules.grant(49, 0, 99999999)
	if int(capped["level"]) != LevelRules.MAX_LEVEL or int(capped["exp"]) != 0:
		failures.append("the level cap leaks XP")
	var at_cap := LevelRules.grant(50, 0, 500)
	if int(at_cap["level"]) != 50 or int(at_cap["exp"]) != 0:
		failures.append("level 50 gained XP")
	if LevelRules.clamp_level(99) != 50:
		failures.append("level 99 is not clamped to 50")

	var normal := LevelRules.mob_kill_exp(10, 10)
	if LevelRules.mob_kill_exp(10, 10, true) <= normal:
		failures.append("bosses must give more XP")
	if LevelRules.mob_kill_exp(10, 30) >= normal:
		failures.append("over-levelled players must get less XP")
	if LevelRules.mob_kill_exp(1, 99) < 4:
		failures.append("mob XP has a floor of 4")
	for qid in QuestRules.NPC_CATALOG.keys():
		var def: Dictionary = QuestRules.NPC_CATALOG[qid]
		var r_item := str(def.get("reward_item", ""))
		if bool(def.get("repeatable", false)) and not r_item.is_empty():
			failures.append("Repeatable NPC quest %s must not reward gear" % str(qid))
		if not r_item.is_empty() and not ItemRules.known_gear(r_item):
			failures.append("NPC quest %s rewards unknown gear %s" % [str(qid), r_item])

	return {"pass": failures.is_empty(), "failures": failures}
