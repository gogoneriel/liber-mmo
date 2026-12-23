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
## Scaling Gold training fee paid at the Class Master to learn each slot.
const SKILL_GOLD_COST := [0, 0, 25, 60, 110, 180, 250]
## Scaling Gold training fee paid at the Class Master to evolve each slot.
const EVOLUTION_GOLD_COST := [0, 40, 75, 120, 175, 220, 300]
const RESPEC_GOLD_COST := 100

## Three Class Master NPCs in Castle Main Square, each teaching two classes.
const TRAINER_CLASSES := {
	"mestre_guerra": ["paladin", "warrior"],
	"mestre_sombras": ["assassin", "archer"],
	"mestre_arcano": ["white_mage", "black_mage"],
}


static func trainer_for_class(class_code: String) -> String:
	var cls := SkillData.normalize_class(class_code)
	for tcode in TRAINER_CLASSES.keys():
		if (TRAINER_CLASSES[tcode] as Array).has(cls):
			return str(tcode)
	return "mestre_guerra"


static func classes_for_trainer(trainer_code: String) -> Array:
	if TRAINER_CLASSES.has(trainer_code):
		return (TRAINER_CLASSES[trainer_code] as Array).duplicate()
	return []


static func trainer_teaches_class(trainer_code: String, class_code: String) -> bool:
	return classes_for_trainer(trainer_code).has(SkillData.normalize_class(class_code))


static func skill_gold_cost(slot: int) -> int:
	if slot < 0 or slot >= SKILL_GOLD_COST.size():
		return 0
	return int(SKILL_GOLD_COST[slot])


static func evolution_gold_cost(slot: int) -> int:
	if slot < 1 or slot >= EVOLUTION_GOLD_COST.size():
		return 0
	return int(EVOLUTION_GOLD_COST[slot])


static func default_learned_skills() -> Array:
	return [1]


static func default_learned_skills_for_level(level: int) -> Array:
	var out: Array = [1]
	for slot in range(2, SkillData.ULTIMATE_SLOT + 1):
		if is_skill_unlocked(slot, level):
			out.append(slot)
	return out


static func sanitize_learned_skills(raw: Variant, level: int = LevelRules.MAX_LEVEL) -> Array:
	var seen := {1: true}
	if raw is Array:
		for item in (raw as Array):
			var s := int(item)
			if s >= 1 and s <= SkillData.ULTIMATE_SLOT and is_skill_unlocked(s, level):
				seen[s] = true
	var out: Array = seen.keys()
	out.sort()
	return out


static func is_skill_learned(slot: int, learned: Variant, level: int) -> bool:
	if slot == 0:
		return true
	if not is_skill_unlocked(slot, level):
		return false
	if learned is Array:
		return (learned as Array).has(slot)
	return true


## "" when learning `slot` at a Class Master is allowed, otherwise a reason code.
static func learn_skill_error(slot: int, learned: Array, level: int, gold: int, at_trainer: bool) -> String:
	if slot < 1 or slot > SkillData.ULTIMATE_SLOT:
		return "unknown_skill"
	if not at_trainer:
		return "trainer_required"
	if learned.has(slot):
		return "skill_already_learned"
	if not is_skill_unlocked(slot, level):
		return "skill_level"
	if gold < skill_gold_cost(slot):
		return "trainer_gold"
	return ""


static func apply_learn_skill(learned: Array, slot: int, level: int) -> Array:
	var out := sanitize_learned_skills(learned, level)
	if slot >= 1 and slot <= SkillData.ULTIMATE_SLOT and is_skill_unlocked(slot, level) and not out.has(slot):
		out.append(slot)
		out.sort()
	return out


## Number of base skills open at `level` that are not yet learned.
static func pending_learnable_skills(learned: Array, level: int) -> int:
	var clean := sanitize_learned_skills(learned, level)
	var count := 0
	for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
		if is_skill_unlocked(slot, level) and not clean.has(slot):
			count += 1
	return count


## Total pending actions (unlearned skills + unpicked evolutions for learned skills) at the Class Master.
static func pending_trainer_actions(class_code: String, learned: Array, current_evos: String, level: int) -> int:
	var clean := sanitize_learned_skills(learned, level)
	var count := pending_learnable_skills(clean, level)
	var picks := SkillData.parse_evolutions(current_evos)
	var kit := SkillData.get_kit(class_code)
	for i in kit.size():
		var slot := i + 1
		if not clean.has(slot):
			continue
		var evos: Variant = (kit[i] as Dictionary).get("evolutions", {})
		if not (evos is Dictionary) or (evos as Dictionary).is_empty():
			continue
		if is_evolution_unlocked(slot, level) and not picks.has(str((kit[i] as Dictionary).get("key", ""))):
			count += 1
	return count


## Trainer-enforced evolution check: base skill must be learned, at trainer, and gold paid.
static func pick_evolution_error(
	class_code: String,
	current_evos: String,
	learned: Array,
	skill_key: String,
	branch: String,
	level: int,
	gold: int,
	at_trainer: bool
) -> String:
	var base_err := pick_error(class_code, current_evos, skill_key, branch, level)
	if not base_err.is_empty():
		return base_err
	if not at_trainer:
		return "trainer_required"
	var slot := slot_of(class_code, skill_key)
	if not is_skill_learned(slot, learned, level):
		return "evo_need_skill"
	if gold < evolution_gold_cost(slot):
		return "trainer_gold"
	return ""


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
