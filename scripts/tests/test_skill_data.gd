extends RefCounted
## Unit tests for SkillData (milestone-2 contract plus the milestone-3
## classless invariant). Runs headless through scripts/tests/run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Slot 0: the Golpe, with the exact milestone-2 constants.
	var slot0 := SkillData.get_slot(0)
	if not (slot0 is Dictionary) or slot0.is_empty():
		failures.append("slot 0 returned an empty dictionary")
	else:
		if str(slot0.get("name", "")) != "Golpe":
			failures.append("slot 0 name is not Golpe")
		if not bool(slot0.get("active", false)):
			failures.append("slot 0 is not active")
		if int(slot0.get("damage", 0)) != 25:
			failures.append("slot 0 damage is not 25")
		if float(slot0.get("range", 0.0)) != 2.5:
			failures.append("slot 0 range is not 2.5")
		if float(slot0.get("arc_dot", 0.0)) != 0.5:
			failures.append("slot 0 arc_dot is not 0.5")
		if float(slot0.get("cooldown", 0.0)) != 0.8:
			failures.append("slot 0 cooldown is not 0.8")

	# Slots 1 to 9: inactive in the classless milestone-2 view.
	for index in range(1, 10):
		var slot := SkillData.get_slot(index)
		if bool(slot.get("active", true)):
			failures.append("classless slot %d is active" % index)
		if str(slot.get("name", "?")) != "":
			failures.append("classless slot %d has a name" % index)

	# Invalid indexes: outside 0..9 return an empty dictionary.
	if not SkillData.get_slot(-1).is_empty():
		failures.append("index -1 is not empty")
	if not SkillData.get_slot(10).is_empty():
		failures.append("index 10 is not empty")

	# Constants.
	if SkillData.MAX_HP != 100:
		failures.append("MAX_HP is not 100")
	if SkillData.ATTACK_DAMAGE != 25:
		failures.append("ATTACK_DAMAGE is not 25")
	if SkillData.ATTACK_RANGE != 2.5:
		failures.append("ATTACK_RANGE is not 2.5")
	if SkillData.ATTACK_ARC_DOT != 0.5:
		failures.append("ATTACK_ARC_DOT is not 0.5")
	if SkillData.ATTACK_COOLDOWN != 0.8:
		failures.append("ATTACK_COOLDOWN is not 0.8")
	if SkillData.SLOT_COUNT != 10:
		failures.append("SLOT_COUNT is not 10")
	if SkillData.first_active() != 0:
		failures.append("first_active is not 0")

	# Milestone-3 layer: six kit skills in slots 1..6 for every class since
	# the 2026-12-05 addenda. Slot 0 is the universal Golpe. The classless
	# view stays intact.
	for code in SkillData.CLASSES:
		var kit := SkillData.get_kit(code)
		var kit_size := 6
		if kit.size() != kit_size:
			failures.append("kit %s does not have %d skills" % [code, kit_size])
		for index in range(1, kit_size + 1):
			var cslot := SkillData.get_class_slot(code, index)
			if not bool(cslot.get("active", false)) or str(cslot.get("name", "")).is_empty():
				failures.append("class %s slot %d is not an active named skill" % [code, index])
			if int(cslot.get("mp", -1)) < 0:
				failures.append("class %s slot %d has no mp cost" % [code, index])
			if float(cslot.get("cooldown", 0.0)) <= 0.0:
				failures.append("class %s slot %d has no cooldown" % [code, index])
		if str(SkillData.get_class_slot(code, 0).get("name", "")) != "Golpe":
			failures.append("class %s slot 0 is not the Golpe" % code)
		for index in range(kit_size + 1, 10):
			if bool(SkillData.get_class_slot(code, index).get("active", true)):
				failures.append("class %s slot %d is active" % [code, index])
		if not SkillData.get_class_slot(code, -1).is_empty() or not SkillData.get_class_slot(code, 10).is_empty():
			failures.append("class %s invalid index is not empty" % code)

	# Unknown class falls back to paladin, never to an empty kit.
	if SkillData.normalize_class("druid") != "paladin":
		failures.append("unknown class does not fall back to paladin")
	if not SkillData.valid_class("white_mage"):
		failures.append("white_mage is not a valid class")
	if SkillData.valid_class("druid"):
		failures.append("druid is a valid class")
	if str(SkillData.display_name("black_mage")) != "Black Mage":
		failures.append("black_mage display name is wrong")
	if SkillData.get_kit("druid").size() != 6:
		failures.append("druid fallback kit is not the paladin kit")

	# The ultimate (slot 6, key 7) of every class costs one ETH Shard; nothing else does.
	var ults := {"paladin": "blade_storm", "warrior": "unbreakable", "assassin": "shadow_clones",
		"archer": "predator", "white_mage": "sanctuary", "black_mage": "meteor"}
	for code in SkillData.CLASSES:
		for idx in range(0, 10):
			var row := SkillData.get_class_slot(code, idx)
			var cost := int(row.get("shards", 0))
			if idx == SkillData.ULTIMATE_SLOT:
				if cost != 1 or str(row.get("key", "")) != str(ults[code]):
					failures.append("%s slot 6 is not the ultimate %s at 1 shard" % [code, ults[code]])
			elif cost != 0:
				failures.append("%s slot %d costs shards" % [code, idx])

	return {"pass": failures.is_empty(), "failures": failures}
