class_name SkillEngine
extends RefCounted
## Pure static casting and damage rules for milestone 3. The pawn keeps its
## live state in one Dictionary (see player.gd) and this engine mutates it
## by reference: hp, mp, statuses, next_cast. Everything here runs on the
## authoritative server; unit tests drive it with plain dictionaries.

const BLESS_MULT := 1.15
const PROVOKE_MULT := 0.7
const GUARDIAN_MULT := 0.7
const MANA_SHIELD_RATE := 0.4

## State fields the engine reads on a caster/target dictionary:
## id, hp, mp, max_hp, max_mp, alive, invuln_until, statuses, next_cast.


## Uniform integer roll inside [min, max] of a Vector2i range.
static func roll_int(rng: RandomNumberGenerator, bounds: Vector2i) -> int:
	if bounds.y <= bounds.x:
		return bounds.x
	return rng.randi_range(bounds.x, bounds.y)


## Acceptance for a class skill. Returns "" when the cast is accepted, or a
## reason string the server can log. A refused cast spends nothing.
static func can_cast(caster: Dictionary, skill: Dictionary, slot: int, now: float, phase_running: bool) -> String:
	if not phase_running:
		return "phase"
	if not bool(caster.get("alive", false)):
		return "dead"
	var statuses: Dictionary = caster.get("statuses", {})
	if not StatusEffects.can_act(statuses, now):
		return "cc"
	if float(caster.get("mp", 0.0)) < float(skill.get("mp", 0.0)):
		return "mp"
	var next_cast: Dictionary = caster.get("next_cast", {})
	if now < float(next_cast.get(slot, 0.0)):
		return "cooldown"
	return ""


## Pay the cost of an accepted cast: MP down, the slot cooldown set, stealth
## broken (any skill use breaks stealth, per the milestone-3 contract).
static func commit(caster: Dictionary, skill: Dictionary, slot: int, now: float) -> void:
	caster["mp"] = float(caster.get("mp", 0.0)) - float(skill.get("mp", 0.0))
	var next_cast: Dictionary = caster.get("next_cast", {})
	next_cast[slot] = now + float(skill.get("cooldown", 0.0))
	var statuses: Dictionary = caster.get("statuses", {})
	if statuses.has("stealth"):
		statuses.erase("stealth")


## The shared damage pipeline. Direct hits test the target's stance and
## evasion first; then crit, bless and provoke on the attacker side;
## vulnerability, guardian, absorb and mana shield on the target side.
## Mutates the target dictionary; invulnerable targets ignore the whole
## hit. Returns what happened so the caller can sync and chat.
static func damage(
		rng: RandomNumberGenerator,
		attacker_statuses: Dictionary,
		attacker_id: int,
		target: Dictionary,
		amount: int,
		damage_type: String,
		now: float,
		is_direct: bool,
		crit_chance: float = 0.0,
		crit_mult: float = 1.0,
) -> Dictionary:
	var result := {
		"dealt": 0, "evaded": false, "parried": false, "killed": false,
		"broke_polymorph": false, "broke_stealth": false, "mp_burn": 0,
		"invuln": false, "crit": false,
	}
	if now < float(target.get("invuln_until", -1.0)):
		result["invuln"] = true
		return result
	var statuses: Dictionary = target.get("statuses", {})
	if is_direct and StatusEffects.stance_active(statuses, now):
		result["parried"] = true
		statuses.erase("stance")
		return result
	if is_direct and StatusEffects.evades(rng, statuses, now):
		result["evaded"] = true
		return result
	var dmg := float(amount)
	if is_direct and crit_chance > 0.0 and rng.randf() < crit_chance:
		dmg *= crit_mult
		result["crit"] = true
	if StatusEffects.has(attacker_statuses, "bless", now):
		dmg *= BLESS_MULT
	if StatusEffects.has(attacker_statuses, "provoke", now):
		var redirect: int = int(StatusEffects.value(attacker_statuses, "provoke", "by"))
		if redirect != int(target.get("id", -1)):
			dmg *= PROVOKE_MULT
	if damage_type == "physical" and StatusEffects.has(statuses, "vulnerability", now):
		dmg *= 1.0 + StatusEffects.value(statuses, "vulnerability", "value")
	if StatusEffects.has(statuses, "guardian", now):
		dmg *= GUARDIAN_MULT
	if damage_type == "physical" and StatusEffects.has(statuses, "absorb", now):
		var pool := StatusEffects.value(statuses, "absorb", "pool")
		var absorbed := minf(pool, dmg)
		(statuses["absorb"] as Dictionary)["pool"] = pool - absorbed
		if pool - absorbed <= 0.0:
			statuses.erase("absorb")
		dmg -= absorbed
	if StatusEffects.has(statuses, "mana_shield", now):
		var rate := StatusEffects.value(statuses, "mana_shield", "rate")
		var convert := minf(float(target.get("mp", 0.0)), dmg * rate)
		target["mp"] = float(target.get("mp", 0.0)) - convert
		dmg -= convert
		result["mp_burn"] = int(round(convert))
	dmg = maxf(0.0, round(dmg))
	var dealt := int(dmg)
	if dealt >= 1:
		target["hp"] = maxi(0, int(target.get("hp", 0)) - dealt)
		result["dealt"] = dealt
		if StatusEffects.has(statuses, "polymorph", now):
			statuses.erase("polymorph")
			result["broke_polymorph"] = true
		if StatusEffects.has(statuses, "stealth", now) and bool((statuses["stealth"] as Dictionary).get("break_on_damage", false)):
			statuses.erase("stealth")
			result["broke_stealth"] = true
		result["killed"] = int(target["hp"]) == 0
	return result


## Heal a living target, clamped to its max HP. Returns the healed amount.
static func heal(target: Dictionary, amount: int) -> int:
	if not bool(target.get("alive", false)) or amount <= 0:
		return 0
	var room := maxi(0, int(target.get("max_hp", 100)) - int(target.get("hp", 0)))
	var healed := mini(amount, room)
	target["hp"] = int(target.get("hp", 0)) + healed
	return healed


## Restore MP, clamped to max. Returns the restored amount.
static func restore_mp(target: Dictionary, amount: int) -> int:
	if amount <= 0:
		return 0
	var room := maxi(0, int(target.get("max_mp", 0)) - int(target.get("mp", 0)))
	var restored := mini(amount, room)
	target["mp"] = int(target.get("mp", 0)) + restored
	return restored


## The ally-or-self rule for beneficial skills: the locked ally in range, or
## the caster when there is none. `candidates` holds ally state dictionaries
## with their peer id and XZ position.
static func resolve_ally(caster: Dictionary, target_id: int, candidates: Array, range_limit: float) -> Dictionary:
	for entry in candidates:
		if entry is Dictionary and int((entry as Dictionary).get("id", -1)) == target_id:
			var dx := float((entry as Dictionary).get("x", 1e9)) - float(caster.get("x", 0.0))
			var dz := float((entry as Dictionary).get("z", 1e9)) - float(caster.get("z", 0.0))
			if Vector2(dx, dz).length() <= range_limit:
				return entry
	return caster
