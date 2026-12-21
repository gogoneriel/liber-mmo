class_name SkillProgressionRules
extends RefCounted
## Level 1..50 skill progression. Each bar slot opens at a fixed level, and
## each class skill's evolution opens later at its own fixed level. The
## ultimate (slot 6, key 7) and its evolution open at the cap. A branch is
## picked once and stays until a paid respec in the peacetime Castle.
## Pure static rules: no scene tree, no state, no disk.

## Level that opens each bar slot. Slot 0 is the Golpe.
const SKILL_UNLOCK := [1, 1, 5, 12, 22, 34, 50]
## Level that opens each class skill's evolution choice. Index 0 is unused.
const EVOLUTION_UNLOCK := [0, 8, 16, 26, 36, 44, 50]
const RESPEC_GOLD_COST := 100


static func skill_unlock_level(slot: int) -> int:
	if slot < 0 or slot >= SKILL_UNLOCK.size():
		return LevelRules.MAX_LEVEL + 1
	return int(SKILL_UNLOCK[slot])


static func evolution_unlock_level(slot: int) -> int:
	if slot < 1 or slot >= EVOLUTION_UNLOCK.size():
		return LevelRules.MAX_LEVEL + 1
	return int(EVOLUTION_UNLOCK[slot])


static func is_skill_unlocked(slot: int, level: int) -> bool:
	return level >= skill_unlock_level(slot)


static func is_evolution_unlocked(slot: int, level: int) -> bool:
	return level >= evolution_unlock_level(slot)


## Bar slot (1..6) of a class skill key, or -1.
static func slot_of(class_code: String, skill_key: String) -> int:
	var kit := SkillData.get_kit(class_code)
	for i in kit.size():
		if str((kit[i] as Dictionary).get("key", "")) == skill_key:
			return i + 1
	return -1


## Drop picks the level does not reach yet. Kit order, valid branches only.
static func filter_evolutions_for_level(class_code: String, evo_str: String, level: int) -> String:
	var picks := SkillData.parse_evolutions(SkillData.sanitize_evolutions(class_code, evo_str))
	var parts: PackedStringArray = []
	var kit := SkillData.get_kit(class_code)
	for i in kit.size():
		var key := str((kit[i] as Dictionary).get("key", ""))
		if picks.has(key) and is_evolution_unlocked(i + 1, level):
			parts.append("%s=%s" % [key, str(picks[key])])
	return ",".join(parts)


## "" when the pick is allowed, otherwise a reason code.
static func pick_error(class_code: String, current_evos: String, skill_key: String, branch: String, level: int) -> String:
	var slot := slot_of(class_code, skill_key)
	if slot < 0:
		return "unknown_skill"
	var skill: Dictionary = SkillData.get_kit(class_code)[slot - 1]
	var evos: Variant = skill.get("evolutions", {})
	if not (evos is Dictionary) or not (evos as Dictionary).has(branch):
		return "unknown_branch"
	if not is_evolution_unlocked(slot, level):
		return "evo_level"
	if SkillData.parse_evolutions(current_evos).has(skill_key):
		return "evo_locked"
	return ""


static func can_pick_evolution(class_code: String, current_evos: String, skill_key: String, branch: String, level: int) -> bool:
	return pick_error(class_code, current_evos, skill_key, branch, level).is_empty()


## The evolution string after one accepted pick. Unchanged when refused.
static func apply_pick(class_code: String, current_evos: String, skill_key: String, branch: String, level: int) -> String:
	var clean := filter_evolutions_for_level(class_code, current_evos, level)
	if not can_pick_evolution(class_code, clean, skill_key, branch, level):
		return clean
	var joined := clean + ("," if not clean.is_empty() else "") + "%s=%s" % [skill_key, branch]
	return SkillData.sanitize_evolutions(class_code, joined)


## Evolutions the level opens that the character has not picked yet.
static func pending_evolution_count(class_code: String, current_evos: String, level: int) -> int:
	var picks := SkillData.parse_evolutions(current_evos)
	var kit := SkillData.get_kit(class_code)
	var count := 0
	for i in kit.size():
		var evos: Variant = (kit[i] as Dictionary).get("evolutions", {})
		if not (evos is Dictionary) or (evos as Dictionary).is_empty():
			continue
		if is_evolution_unlocked(i + 1, level) and not picks.has(str((kit[i] as Dictionary).get("key", ""))):
			count += 1
	return count


## "" when a respec is allowed, otherwise a reason code.
static func respec_error(current_evos: String, gold: int, peacetime: bool) -> String:
	if not peacetime:
		return "respec_peacetime"
	if SkillData.parse_evolutions(current_evos).is_empty():
		return "respec_nothing"
	if gold < RESPEC_GOLD_COST:
		return "respec_gold"
	return ""
