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

	# 3-trainer mapping and learned_skills training flow
	if SkillProgressionRules.trainer_for_class("paladin") != "mestre_guerra" \
			or SkillProgressionRules.trainer_for_class("warrior") != "mestre_guerra" \
			or SkillProgressionRules.trainer_for_class("assassin") != "mestre_sombras" \
			or SkillProgressionRules.trainer_for_class("archer") != "mestre_sombras" \
			or SkillProgressionRules.trainer_for_class("white_mage") != "mestre_arcano" \
			or SkillProgressionRules.trainer_for_class("black_mage") != "mestre_arcano":
		failures.append("trainer_for_class mapping is wrong")
	if not SkillProgressionRules.trainer_teaches_class("mestre_arcano", "black_mage") \
			or SkillProgressionRules.trainer_teaches_class("mestre_arcano", "warrior"):
		failures.append("trainer_teaches_class mismatch")

	var learned := SkillProgressionRules.default_learned_skills()
	if not SkillProgressionRules.is_skill_learned(0, learned, 1) or not SkillProgressionRules.is_skill_learned(1, learned, 1):
		failures.append("slots 0 and 1 must be learned by default")
	if SkillProgressionRules.is_skill_learned(2, learned, 5):
		failures.append("slot 2 must require training even at level 5")
	if SkillProgressionRules.learn_skill_error(2, learned, 5, 100, false) != "trainer_required":
		failures.append("learning must require being at the Class Master")
	if SkillProgressionRules.learn_skill_error(2, learned, 4, 100, true) != "skill_level":
		failures.append("learning below unlock level must fail")
	if SkillProgressionRules.learn_skill_error(2, learned, 5, SkillProgressionRules.skill_gold_cost(2) - 1, true) != "trainer_gold":
		failures.append("learning with insufficient gold must fail")
	if SkillProgressionRules.learn_skill_error(2, learned, 5, SkillProgressionRules.skill_gold_cost(2), true) != "":
		failures.append("learning slot 2 at level 5 with enough gold at trainer must succeed")
	learned = SkillProgressionRules.apply_learn_skill(learned, 2, 5)
	if not SkillProgressionRules.is_skill_learned(2, learned, 5):
		failures.append("apply_learn_skill must record slot 2")
	if SkillProgressionRules.learn_skill_error(2, learned, 5, 500, true) != "skill_already_learned":
		failures.append("re-learning an already learned skill must fail")

	# Evolution at trainer requires base skill learned + evolution gold
	if SkillProgressionRules.pick_evolution_error("warrior", "", [1], "war_stomp", "area", 16, 500, true) != "evo_need_skill":
		failures.append("evolution on an unlearned skill must fail with evo_need_skill")
	if SkillProgressionRules.pick_evolution_error("warrior", "", [1], "charge", "range", 8, 500, false) != "trainer_required":
		failures.append("evolution without trainer must fail with trainer_required")
	if SkillProgressionRules.pick_evolution_error("warrior", "", [1], "charge", "range", 8, SkillProgressionRules.evolution_gold_cost(1) - 1, true) != "trainer_gold":
		failures.append("evolution without enough gold must fail with trainer_gold")
	if SkillProgressionRules.pick_evolution_error("warrior", "", [1], "charge", "range", 8, SkillProgressionRules.evolution_gold_cost(1), true) != "":
		failures.append("valid evolution at trainer must pass")

	# Pending trainer actions counts learnable skills + evolutions on learned skills
	if SkillProgressionRules.pending_learnable_skills([1], 5) != 1:
		failures.append("expected 1 learnable skill at level 5 with [1]")
	if SkillProgressionRules.pending_trainer_actions("warrior", [1], "", 8) != 2:
		failures.append("expected 2 pending trainer actions at level 8 with [1] (slot 2 skill + slot 1 evo)")

	return {"pass": failures.is_empty(), "failures": failures}
