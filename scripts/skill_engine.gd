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
	# Level gates apply only when the caller knows the level (player pawns
	# under the Lv 1..50 progression). Mobs, clones and old rows skip it.
	if caster.has("level") and not SkillProgressionRules.is_skill_unlocked(slot, int(caster["level"])):
		return "level"
	if caster.has("learned_skills") and not SkillProgressionRules.is_skill_learned(
		slot, caster["learned_skills"], int(caster.get("level", LevelRules.MAX_LEVEL))
	):
		return "unlearned"
	var statuses: Dictionary = caster.get("statuses", {})
	var ignore_cc := bool(skill.get("cast_under_cc", false))
	if not ignore_cc and not StatusEffects.can_act(statuses, now):
		return "cc"
	# Silence blocks skills only. The Golpe never asks can_cast.
	if not ignore_cc and StatusEffects.has(statuses, "silence", now):
		return "silence"
	# Ash paraelemental blind also blocks skill casting.
	if not ignore_cc and StatusEffects.has(statuses, "blind", now) and bool((statuses["blind"] as Dictionary).get("block_cast", false)):
		return "blind"
	if float(caster.get("mp", 0.0)) < float(skill.get("mp", 0.0)):
		return "mp"
	# ETH Shards are checked only when the caller knows the bag (the local
	# pawn and the tests). The server reads the wallet itself before it commits.
	if caster.has("shards") and int(skill.get("shards", 0)) > int(caster["shards"]):
		return "shards"
	var next_cast: Dictionary = caster.get("next_cast", {})
	if now < float(next_cast.get(slot, 0.0)):
		return "cooldown"
	return ""


## Pay the cost of an accepted cast: MP down, the slot cooldown set. Using
## a skill breaks stealth, except Predator, which persists through an action.
## The exit of a broken stealth rides on this cast.
static func commit(caster: Dictionary, skill: Dictionary, slot: int, now: float) -> void:
	caster["mp"] = float(caster.get("mp", 0.0)) - float(skill.get("mp", 0.0))
	var statuses: Dictionary = caster.get("statuses", {})
	var cd := float(skill.get("cooldown", 0.0))
	if StatusEffects.has(statuses, "eth_air", now):
		cd *= maxf(0.1, 1.0 - StatusEffects.value(statuses, "eth_air", "value"))
	var next_cast: Dictionary = caster.get("next_cast", {})
	next_cast[slot] = now + cd
	var released := StatusEffects.release_on_action(statuses)
	if bool(released.get("broke", false)):
		caster["stealth_exit"] = str(released.get("exit", ""))
		caster["stealth_exit_stun"] = float(released.get("exit_stun", 0.0))


## The shared damage pipeline. A skill cast with Sanctum charges left is
## erased before anything else. Direct hits then test stance and evasion;
## crit, bless and provoke on the attacker side; vulnerability, guardian
## and Aegis on the target; the physical pool soaks what Aegis left;
## mana shield last. Invulnerable targets ignore the whole hit. Leech and
## reflect are reported for the caller to pay. `is_skill` marks one cast,
## not a Blade Storm tick and not the Golpe.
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
		is_skill: bool = false,
) -> Dictionary:
	var result := {
		"dealt": 0, "evaded": false, "parried": false, "killed": false,
		"broke_polymorph": false, "broke_stealth": false, "mp_burn": 0,
		"invuln": false, "crit": false, "warded": false, "leech": 0, "reflect": 0,
	}
	if now < float(target.get("invuln_until", -1.0)):
		result["invuln"] = true
		return result
	var statuses: Dictionary = target.get("statuses", {})
	if is_skill and _spend_skill_ward(statuses, now):
		result["warded"] = true
		return result
	if is_direct and StatusEffects.stance_active(statuses, now):
		result["parried"] = true
		statuses.erase("stance")
		return result
	if is_direct and StatusEffects.evades(rng, statuses, now):
		result["evaded"] = true
		return result
	# A blinded attacker’s direct hits miss (100% from real casters, 50% from
	# Shadow Clones). Shrink makes this attacker’s direct hits against the
	# caster who shrank them deal nothing.
	if is_direct and StatusEffects.has(attacker_statuses, "blind", now):
		var blind_entry: Dictionary = attacker_statuses["blind"]
		var blind_chance := float(blind_entry.get("chance", 1.0))
		if blind_chance >= 0.999 or rng.randf() < blind_chance:
			result["evaded"] = true
			return result
	if is_direct and StatusEffects.has(attacker_statuses, "shrink", now):
		var guarded := int(StatusEffects.value(attacker_statuses, "shrink", "by"))
		if guarded == int(target.get("id", -1)):
			result["evaded"] = true
			return result
	var dmg := float(amount)
	var chance := crit_chance
	var mult := crit_mult
	if StatusEffects.has(attacker_statuses, "crit_buff", now):
		chance += StatusEffects.value(attacker_statuses, "crit_buff", "chance")
		mult = maxf(mult, StatusEffects.value(attacker_statuses, "crit_buff", "mult"))
	if is_direct and chance > 0.0 and rng.randf() < chance:
		dmg *= mult if mult > 0.0 else 1.0
		result["crit"] = true
	if StatusEffects.has(attacker_statuses, "bless", now):
		dmg *= BLESS_MULT
	if StatusEffects.has(attacker_statuses, "damage_buff", now):
		dmg *= 1.0 + StatusEffects.value(attacker_statuses, "damage_buff", "value")
	if StatusEffects.has(attacker_statuses, "eth_fire", now):
		dmg *= 1.0 + StatusEffects.value(attacker_statuses, "eth_fire", "value")
	if StatusEffects.has(attacker_statuses, "provoke", now):
		var redirect: int = int(StatusEffects.value(attacker_statuses, "provoke", "by"))
		if redirect != int(target.get("id", -1)):
			dmg *= PROVOKE_MULT
	if damage_type == "physical" and StatusEffects.has(statuses, "vulnerability", now):
		dmg *= 1.0 + StatusEffects.value(statuses, "vulnerability", "value")
	if StatusEffects.has(statuses, "guardian", now):
		dmg *= GUARDIAN_MULT
	var rpg_def := int(target.get("rpg_def", 0))
	if rpg_def > 0:
		dmg *= 100.0 / (100.0 + float(rpg_def))
	var def_pct := float(target.get("eth_def_bonus", 0.0))
	if StatusEffects.has(statuses, "eth_earth", now):
		def_pct += StatusEffects.value(statuses, "eth_earth", "value")
	if def_pct > 0.0:
		dmg /= (1.0 + def_pct)
	if is_direct:
		dmg = _apply_aegis(statuses, now, dmg, result)
	if damage_type == "physical" and StatusEffects.has(statuses, "absorb", now):
		var pool := StatusEffects.value(statuses, "absorb", "pool")
		var absorbed := minf(pool, dmg)
		(statuses["absorb"] as Dictionary)["pool"] = pool - absorbed
		if pool - absorbed <= 0.0:
			statuses.erase("absorb")
		dmg -= absorbed
	if StatusEffects.has(statuses, "mana_shield", now):
		var rate := StatusEffects.value(statuses, "mana_shield", "rate")
		var cost := StatusEffects.value(statuses, "mana_shield", "cost")
		if cost <= 0.0:
			cost = 1.0
		var hp_save := dmg * rate
		var affordable := float(target.get("mp", 0.0)) / cost
		hp_save = minf(hp_save, affordable)
		var spent := hp_save * cost
		target["mp"] = float(target.get("mp", 0.0)) - spent
		dmg -= hp_save
		result["mp_burn"] = int(round(spent))
	dmg = maxf(0.0, round(dmg))
	var dealt := int(dmg)
	if dealt >= 1:
		target["hp"] = maxi(0, int(target.get("hp", 0)) - dealt)
		result["dealt"] = dealt
		if StatusEffects.has(statuses, "polymorph", now):
			statuses.erase("polymorph")
			result["broke_polymorph"] = true
		if StatusEffects.has(statuses, "sleep", now):
			statuses.erase("sleep")
		if StatusEffects.has(statuses, "shrink", now):
			statuses.erase("shrink")
		if StatusEffects.has(statuses, "stealth", now) and bool((statuses["stealth"] as Dictionary).get("break_on_damage", false)):
			statuses.erase("stealth")
			result["broke_stealth"] = true
		result["killed"] = int(target["hp"]) == 0
		if StatusEffects.has(attacker_statuses, "leech", now):
			result["leech"] = int(round(float(dealt) * StatusEffects.value(attacker_statuses, "leech", "ratio")))
	return result


## Sanctum: one enemy cast spends one charge and lands nothing. Returns
## true when the hit was erased. A charge count of 0 drops the status.
static func _spend_skill_ward(statuses: Dictionary, now: float) -> bool:
	if not StatusEffects.has(statuses, "skill_ward", now):
		return false
	var entry: Dictionary = statuses["skill_ward"]
	var charges := int(entry.get("charges", 0))
	if charges <= 0:
		statuses.erase("skill_ward")
		return false
	charges -= 1
	if charges <= 0:
		statuses.erase("skill_ward")
	else:
		entry["charges"] = float(charges)
	return true


## Aegis: the next direct hits deal less. The first hit can also reflect
## a share of the pre-reduction amount. The pool absorbs whatever is left.
static func _apply_aegis(statuses: Dictionary, now: float, dmg: float, result: Dictionary) -> float:
	if not StatusEffects.has(statuses, "aegis", now):
		return dmg
	var entry: Dictionary = statuses["aegis"]
	var charges := int(entry.get("charges", 0))
	if charges <= 0:
		statuses.erase("aegis")
		return dmg
	var ratio := float(entry.get("ratio", 0.0))
	var pre := dmg
	var reflect_ready := bool(entry.get("reflect_ready", false))
	var reflect_ratio := float(entry.get("reflect", 0.0))
	dmg *= 1.0 - ratio
	charges -= 1
	if reflect_ready:
		result["reflect"] = int(round(pre * reflect_ratio))
	if charges <= 0:
		statuses.erase("aegis")
	else:
		entry["charges"] = float(charges)
		entry["reflect_ready"] = false
	return dmg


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
