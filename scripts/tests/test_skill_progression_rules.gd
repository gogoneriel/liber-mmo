extends RefCounted
## SkillProgressionRules: slot unlock levels, pick-once evolutions, respec.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if not SkillProgressionRules.is_skill_unlocked(0, 1) or not SkillProgressionRules.is_skill_unlocked(1, 1):
		failures.append("Golpe and the first class skill must open at level 1")
	if SkillProgressionRules.is_skill_unlocked(2, 4) or not SkillProgressionRules.is_skill_unlocked(2, 5):
		failures.append("slot 2 must open at level 5")
	if SkillProgressionRules.is_skill_unlocked(SkillData.ULTIMATE_SLOT, 49) \
			or not SkillProgressionRules.is_skill_unlocked(SkillData.ULTIMATE_SLOT, LevelRules.MAX_LEVEL):
		failures.append("the ultimate must open at the level cap")
	for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
		if SkillProgressionRules.evolution_unlock_level(slot) < SkillProgressionRules.skill_unlock_level(slot):
			failures.append("slot %d evolves before it opens" % slot)
		if SkillProgressionRules.evolution_unlock_level(slot) > LevelRules.MAX_LEVEL:
			failures.append("slot %d evolution is above the cap" % slot)
	if SkillProgressionRules.is_skill_unlocked(-1, 50) or SkillProgressionRules.is_skill_unlocked(9, 50):
		failures.append("out of range slots must stay locked")

	if SkillProgressionRules.slot_of("warrior", "charge") != 1 or SkillProgressionRules.slot_of("warrior", "unbreakable") != 6:
		failures.append("slot_of does not follow the kit order")
	if SkillProgressionRules.slot_of("warrior", "nope") != -1:
		failures.append("slot_of must return -1 for an unknown key")

	if SkillProgressionRules.pick_error("warrior", "", "charge", "range", 7) != "evo_level":
		failures.append("a pick below the evolution level must be refused")
	if SkillProgressionRules.pick_error("warrior", "", "charge", "range", 8) != "":
		failures.append("charge=range must be allowed at level 8")
	if SkillProgressionRules.pick_error("warrior", "charge=range", "charge", "duration", 50) != "evo_locked":
		failures.append("a second pick on the same skill must be refused")
	if SkillProgressionRules.pick_error("warrior", "", "charge", "bogus", 50) != "unknown_branch":
		failures.append("an unknown branch must be refused")
	if SkillProgressionRules.pick_error("warrior", "", "bogus", "range", 50) != "unknown_skill":
		failures.append("an unknown skill must be refused")

	var evos := SkillProgressionRules.apply_pick("warrior", "", "charge", "range", 8)
	if evos != "charge=range":
		failures.append("apply_pick did not record charge=range, got %s" % evos)
	if SkillProgressionRules.apply_pick("warrior", evos, "charge", "duration", 50) != evos:
		failures.append("apply_pick changed a locked pick")
	if SkillProgressionRules.apply_pick("warrior", evos, "unbreakable", "cooldown", 49) != evos:
		failures.append("apply_pick took an ultimate evolution below the cap")

	if SkillProgressionRules.filter_evolutions_for_level("warrior", "charge=range,unbreakable=cooldown", 20) != "charge=range":
		failures.append("filter_evolutions_for_level must drop picks above the level")

	if SkillProgressionRules.pending_evolution_count("warrior", "", 7) != 0:
		failures.append("no evolution should be pending at level 7")
	if SkillProgressionRules.pending_evolution_count("warrior", "", 16) != 2:
		failures.append("two evolutions should be pending at level 16")
	if SkillProgressionRules.pending_evolution_count("warrior", "charge=range", 16) != 1:
		failures.append("a picked evolution must not count as pending")

	var cost := SkillProgressionRules.RESPEC_GOLD_COST
	if SkillProgressionRules.respec_error("charge=range", cost, false) != "respec_peacetime":
		failures.append("respec must need the peacetime Castle")
	if SkillProgressionRules.respec_error("", cost, true) != "respec_nothing":
		failures.append("respec with no picks must be refused")
	if SkillProgressionRules.respec_error("charge=range", cost - 1, true) != "respec_gold":
		failures.append("respec must cost %d gold" % cost)
	if SkillProgressionRules.respec_error("charge=range", cost, true) != "":
		failures.append("respec with picks, gold, and peacetime must pass")

	return {"pass": failures.is_empty(), "failures": failures}
