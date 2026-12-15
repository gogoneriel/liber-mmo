class_name SkillData
extends RefCounted
## Static content for the skill bar. No scene tree, no state, no node access.
## The milestone-2 contract is the classless view: slot 0 is the Golpe and
## every other slot is inactive. Milestone 3 adds the per-class kits through
## get_class_slot() below; the classless accessors stay byte-identical so the
## milestone-2 unit contract holds forever.

const MAX_HP := 100
const ATTACK_DAMAGE := 25
const ATTACK_RANGE := 2.5
const ATTACK_ARC_DOT := 0.5
const ATTACK_COOLDOWN := 0.8
const SLOT_COUNT := 10
## The sixth class skill, on key 7, is the ultimate of every class. Each cast
## spends one ETH Shard from the character's bag (docs/design/economy.md).
const ULTIMATE_SLOT := 6
const ULTIMATE_SHARD_COST := 1

## Classless milestone-2 view. Index 0 is the Golpe; 1 to 9 are inactive.
static func get_slot(index: int) -> Dictionary:
	if index < 0 or index > 9:
		return {}
	if index == 0:
		return {
			"name": "Golpe",
			"active": true,
			"damage": 25,
			"range": 2.5,
			"arc_dot": 0.5,
			"cooldown": 0.8,
		}
	return {"name": "", "active": false}


static func first_active() -> int:
	return 0


## ------------------------------------------------------------------ M3 ----
## Milestone-3 per-class kits. Codes and display names come from
## docs/design/vision.md and docs/design/classes.md; numbers come from
## docs/design/milestone-3.md and are locked there. Slots are 0-indexed the
## same way: 0 is the universal Golpe, 1..6 hold the class skills (visible
## bar slots 2..7), 7..9 stay inactive. Every class fills six skills since
## the 2026-12-05 addenda.
##
## Target kinds: "self", "enemy", "ally", "dash".
## Delivery kinds: "instant" (resolve at cast) and "projectile" (a flying
## node; "arrow" at 30 m/s, "bolt" at 20 m/s).

const CLASSES := ["paladin", "warrior", "assassin", "archer", "white_mage", "black_mage"]

const CLASS_NAMES := {
	"paladin": "Paladin",
	"warrior": "Warrior",
	"assassin": "Assassin",
	"archer": "Archer",
	"white_mage": "White Mage",
	"black_mage": "Black Mage",
}

const _KITS := {
	"paladin": [
		{
			"key": "hook", "name": "Hook", "mp": 18, "cooldown": 40.0,
			"target": "enemy", "range": 12.0, "delivery": "instant",
			"pull": 1.6, "root": 6.0,
			"evolutions": {
				"duration": {"label": "Root 9 s", "root": 9.0},
				"range": {"label": "Reach 16 m", "range": 16.0},
			},
		},
		{
			"key": "aegis", "name": "Aegis", "mp": 15, "cooldown": 20.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"aegis": 0.35, "aegis_charges": 3, "aegis_time": 10.0,
			"evolutions": {
				"defense": {"label": "Reduce 50%", "aegis": 0.50},
				"reflect": {"label": "Reflect first hit 40%", "aegis_reflect": 0.40},
			},
		},
		{
			"key": "blood_pact", "name": "Blood Pact", "mp": 25, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"leech": 0.50, "leech_time": 60.0,
			"evolutions": {
				"duration": {"label": "90 s", "leech_time": 90.0},
				"ratio": {"label": "70% leech", "leech": 0.70},
			},
		},
		{
			"key": "still_field", "name": "Still Field", "mp": 16, "cooldown": 15.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 4.0,
			"damage": Vector2i(22, 22), "damage_type": "physical", "silence": 4.0,
			"evolutions": {
				"area": {"label": "Radius 6 m", "radius": 6.0},
				"duration": {"label": "Silence 6 s", "silence": 6.0},
			},
		},
		{
			"key": "sanctum", "name": "Sanctum", "mp": 40, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"skill_ward": 6, "skill_ward_time": 300.0,
			"absorb": 50.0, "absorb_time": 300.0,
			"evolutions": {
				"charges": {"label": "9 skill hits", "skill_ward": 9},
				"absorb": {"label": "90 physical absorb", "absorb": 90.0},
			},
		},
		{
			"key": "blade_storm", "name": "Blade Storm", "mp": 35, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 4.0,
			"pulse": 5.0, "pulse_time": 30.0, "pulse_interval": 1.0, "damage_type": "physical",
			"evolutions": {
				"area": {"label": "Radius 6 m", "radius": 6.0},
				"duration": {"label": "40 s", "pulse_time": 40.0},
			},
		},
	],
	"warrior": [
		{
			"key": "charge", "name": "Charge", "mp": 16, "cooldown": 20.0,
			"target": "dash", "range": 12.0, "delivery": "instant",
			"damage": Vector2i(20, 20), "damage_type": "physical", "stun": 3.0, "dash_stop": 1.6,
			"evolutions": {
				"range": {"label": "Reach 16 m", "range": 16.0},
				"duration": {"label": "Stun 5 s", "stun": 5.0},
			},
		},
		{
			"key": "war_stomp", "name": "War Stomp", "mp": 22, "cooldown": 60.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 5.0,
			"damage": Vector2i(25, 25), "damage_type": "physical", "stun": 3.0,
			"evolutions": {
				"area": {"label": "Radius 7 m", "radius": 7.0},
				"duration": {"label": "Stun 5 s", "stun": 5.0},
			},
		},
		{
			"key": "crushing_leap", "name": "Crushing Leap", "mp": 24, "cooldown": 40.0,
			"target": "dash", "range": 12.0, "delivery": "instant", "radius": 5.0,
			"damage": Vector2i(35, 35), "damage_type": "physical", "dash_stop": 2.0, "leap": true,
			"evolutions": {
				"area": {"label": "Radius 7 m", "radius": 7.0},
				"damage": {"label": "55 damage", "damage": Vector2i(55, 55)},
			},
		},
		{
			"key": "second_wind", "name": "Second Wind", "mp": 20, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"regen": 0.02, "regen_interval": 1.0, "regen_time": 60.0,
			"evolutions": {
				"duration": {"label": "90 s", "regen_time": 90.0},
				"ratio": {"label": "3% HP/s", "regen": 0.03},
			},
		},
		{
			"key": "keen_edge", "name": "Keen Edge", "mp": 18, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"crit_chance": 0.20, "crit_mult": 1.5, "buff_time": 600.0,
			"evolutions": {
				"damage": {"label": "Crits deal 2x", "crit_mult": 2.0},
				"crit": {"label": "40% crit chance", "crit_chance": 0.40},
			},
		},
		{
			"key": "unbreakable", "name": "Unbreakable", "mp": 30, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"cleanse": 99, "immune_time": 10.0, "cast_under_cc": true,
			"evolutions": {
				"cooldown": {"label": "90 s cooldown", "cooldown": 90.0},
				"duration": {"label": "15 s", "immune_time": 15.0},
			},
		},
	],
	"assassin": [
		{
			"key": "shadow_blink", "name": "Shadow Blink", "mp": 18, "cooldown": 20.0,
			"target": "enemy", "range": 12.0, "delivery": "instant",
			"damage": Vector2i(15, 15), "damage_type": "physical", "stun": 3.0, "teleport_behind": 1.2,
			"evolutions": {
				"range": {"label": "Reach 16 m", "range": 16.0},
				"duration": {"label": "Stun 5 s", "stun": 5.0},
			},
		},
		{
			"key": "vanish", "name": "Vanish", "mp": 22, "cooldown": 40.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stealth": 20.0, "stealth_break_on_damage": true,
			"evolutions": {
				"speed": {"label": "+30% speed", "haste": 0.30, "buff_time": 20.0},
				"duration": {"label": "30 s", "stealth": 30.0},
			},
		},
		{
			"key": "blinding_powder", "name": "Blinding Powder", "mp": 20, "cooldown": 50.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 5.0,
			"blind": 5.0, "backstep": 6.0,
			"evolutions": {
				"area": {"label": "Radius 7 m", "radius": 7.0},
				"duration": {"label": "Blind 8 s", "blind": 8.0},
			},
		},
		{
			"key": "killer_instinct", "name": "Killer Instinct", "mp": 25, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"crit_chance": 0.40, "crit_mult": 1.5, "buff_time": 120.0,
			"evolutions": {
				"crit": {"label": "+60% crit chance", "crit_chance": 0.60},
				"duration": {"label": "180 s", "buff_time": 180.0},
			},
		},
		{
			"key": "adrenaline", "name": "Adrenaline", "mp": 18, "cooldown": 90.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"haste": 0.40, "buff_time": 30.0,
			"evolutions": {
				"speed": {"label": "+60% speed", "haste": 0.60},
				"duration": {"label": "45 s", "buff_time": 45.0},
			},
		},
		{
			"key": "shadow_clones", "name": "Shadow Clones", "mp": 40, "cooldown": 180.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"clones": 2, "clone_time": 30.0, "clone_ratio": 0.50,
			"evolutions": {
				"duration": {"label": "45 s", "clone_time": 45.0},
				"count": {"label": "3 echoes", "clones": 3},
			},
		},
	],
	"archer": [
		{
			"key": "pinning_shot", "name": "Pinning Shot", "mp": 18, "cooldown": 50.0,
			"target": "enemy", "range": 20.0, "delivery": "projectile", "projectile": "arrow",
			"damage": Vector2i(12, 12), "damage_type": "physical", "stun": 3.0,
			"evolutions": {
				"duration": {"label": "Stun 5 s", "stun": 5.0},
				"area": {"label": "Stun nearby 3 m", "splash": 3.0},
			},
		},
		{
			"key": "arrow_rain", "name": "Arrow Rain", "mp": 24, "cooldown": 50.0,
			"target": "enemy", "range": 16.0, "delivery": "instant", "radius": 4.0,
			"damage": Vector2i(28, 28), "damage_type": "physical",
			"evolutions": {
				"poison": {"label": "Poison 6/s for 4 s", "dot": 6.0, "dot_time": 4.0, "dot_type": "physical"},
				"slow": {"label": "Slow 35% for 3 s", "slow": 0.35, "slow_time": 3.0},
			},
		},
		{
			"key": "backstep_volley", "name": "Backstep Volley", "mp": 22, "cooldown": 50.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 5.0,
			"damage": Vector2i(24, 24), "damage_type": "physical", "backstep": 6.0,
			"evolutions": {
				"poison": {"label": "Poison 6/s for 4 s", "dot": 6.0, "dot_time": 4.0, "dot_type": "physical"},
				"slow": {"label": "Slow 35% for 3 s", "slow": 0.35, "slow_time": 3.0},
			},
		},
		{
			"key": "fade", "name": "Fade", "mp": 20, "cooldown": 40.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stealth": 20.0, "stealth_break_on_damage": true,
			"evolutions": {
				"crit": {"label": "Breaking hit crits", "stealth_exit": "crit"},
				"stun": {"label": "Breaking hit stuns 2 s", "stealth_exit": "stun", "stealth_exit_stun": 2.0},
			},
		},
		{
			"key": "explosive_trap", "name": "Explosive Trap", "mp": 28, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"trap_time": 120.0, "trap_damage": 55, "trap_radius": 5.0,
			"evolutions": {
				"poison": {"label": "Poison 8/s for 5 s", "trap_dot": 8.0, "trap_dot_time": 5.0},
				"slow": {"label": "Slow 50% for 4 s", "trap_slow": 0.50, "trap_slow_time": 4.0},
			},
		},
		{
			"key": "predator", "name": "Predator", "mp": 16, "cooldown": 60.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stealth": 8.0, "stealth_break_on_damage": false, "stealth_persist": true, "move_cap": 3.2,
			"evolutions": {
				"walk": {"label": "Walk at 4.8 m/s", "move_cap": 4.8},
				"duration": {"label": "16 s", "stealth": 16.0},
			},
		},
	],
	"white_mage": [
		{
			"key": "white_rain", "name": "White Rain", "mp": 18, "cooldown": 12.0,
			"target": "enemy", "range": 16.0, "delivery": "instant", "radius": 4.0,
			"damage": Vector2i(32, 32), "damage_type": "magic",
			"evolutions": {
				"area": {"label": "Radius 6 m", "radius": 6.0},
				"stun": {"label": "Stun 2 s", "stun": 2.0},
			},
		},
		{
			"key": "cure", "name": "Cure", "mp": 24, "cooldown": 10.0,
			"target": "ally", "range": 14.0, "delivery": "instant",
			"heal": Vector2i(40, 40),
			"evolutions": {
				"heal": {"label": "Heal 65", "heal": Vector2i(65, 65)},
				"area": {"label": "Allies within 5 m", "heal_radius": 5.0},
			},
		},
		{
			"key": "bastion", "name": "Bastion", "mp": 35, "cooldown": 120.0,
			"target": "ally", "range": 14.0, "delivery": "instant",
			"absorb": 50.0, "absorb_time": 60.0,
			"evolutions": {
				"absorb": {"label": "Absorb 90", "absorb": 90.0},
				"area": {"label": "Allies within 4 m", "absorb_radius": 4.0},
			},
		},
		{
			"key": "zeal", "name": "Zeal", "mp": 30, "cooldown": 60.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"haste": 0.20, "damage_bonus": 0.15, "buff_time": 300.0,
			"evolutions": {
				"speed": {"label": "+35% speed", "haste": 0.35},
				"damage": {"label": "+30% damage", "damage_bonus": 0.30},
			},
		},
		{
			"key": "cleanse", "name": "Cleanse", "mp": 16, "cooldown": 15.0,
			"target": "ally", "range": 14.0, "delivery": "instant",
			"cleanse": 1,
			"evolutions": {
				"heal": {"label": "Also heal 25", "cleanse_heal": 25},
				"all": {"label": "Remove every debuff", "cleanse": 99},
			},
		},
		{
			"key": "sanctuary", "name": "Sanctuary", "mp": 45, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 5.0,
			"sanctuary_hp": 8, "sanctuary_mp": 6, "sanctuary_time": 5.0, "sanctuary_interval": 1.0,
			"evolutions": {
				"area": {"label": "Radius 8 m", "radius": 8.0},
				"ratio": {"label": "14 HP and 10 MP", "sanctuary_hp": 14, "sanctuary_mp": 10},
			},
		},
	],
	"black_mage": [
		{
			"key": "mana_shield", "name": "Mana Shield", "mp": 40, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"mana_shield": 0.4, "mana_shield_cost": 1.0, "mana_shield_time": 120.0,
			"evolutions": {
				"defense": {"label": "Convert 60%", "mana_shield": 0.6},
				"cost": {"label": "1 MP per 2 HP", "mana_shield_cost": 0.5},
			},
		},
		{
			"key": "shrink", "name": "Shrink", "mp": 22, "cooldown": 40.0,
			"target": "enemy", "range": 16.0, "delivery": "instant",
			"shrink": 6.0, "slow": 0.40, "slow_time": 6.0,
			"evolutions": {
				"duration": {"label": "9 s", "shrink": 9.0, "slow_time": 9.0},
				"area": {"label": "Radius 4 m", "shrink_radius": 4.0},
			},
		},
		{
			"key": "slumber_mist", "name": "Slumber Mist", "mp": 28, "cooldown": 60.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 4.0,
			"sleep": 10.0,
			"evolutions": {
				"duration": {"label": "15 s", "sleep": 15.0},
				"area": {"label": "Radius 6 m", "radius": 6.0},
			},
		},
		{
			"key": "dark_bolt", "name": "Dark Bolt", "mp": 28, "cooldown": 5.0,
			"target": "enemy", "range": 16.0, "delivery": "projectile", "projectile": "bolt",
			"damage": Vector2i(28, 28), "damage_type": "magic",
			"evolutions": {
				"ice": {"label": "Slow 30% for 3 s", "slow": 0.30, "slow_time": 3.0},
				"fire": {"label": "Burn 8/s for 4 s", "dot": 8.0, "dot_time": 4.0, "dot_type": "magic"},
			},
		},
		{
			"key": "black_rain", "name": "Black Rain", "mp": 32, "cooldown": 20.0,
			"target": "enemy", "range": 16.0, "delivery": "instant", "radius": 4.0,
			"pulse": 6.0, "pulse_time": 10.0, "pulse_interval": 1.0, "damage_type": "magic", "ground": true,
			"evolutions": {
				"ice": {"label": "Ticks slow 30%", "pulse_slow": 0.30, "pulse_slow_time": 2.0},
				"fire": {"label": "10 per tick", "pulse": 10.0},
			},
		},
		{
			"key": "meteor", "name": "Meteor", "mp": 60, "cooldown": 180.0,
			"target": "enemy", "range": 16.0, "delivery": "instant", "radius": 4.0,
			"damage": Vector2i(55, 55), "damage_type": "magic", "stun": 2.0,
			"evolutions": {
				"duration": {"label": "Stun 4 s", "stun": 4.0},
				"area": {"label": "Radius 7 m", "radius": 7.0},
			},
		},
	],
}


static func valid_class(code: String) -> bool:
	return CLASSES.has(code)


## Normalize any input to a real class code; missing or unknown -> paladin.
static func normalize_class(code: String) -> String:
	return code if CLASSES.has(code) else "paladin"


## Class display name from vision.md, e.g. "White Mage".
static func display_name(code: String) -> String:
	return str(CLASS_NAMES.get(normalize_class(code), "Paladin"))


## The full kit of a class, base branches, no evolution applied. Every
## class has six entries.
static func get_kit(class_code: String) -> Array:
	return _KITS.get(normalize_class(class_code), []).duplicate(true)


## One slot of one class. Index 0 is the universal Golpe (same for every
## class); 1..kit size are the skills; anything else is inactive or empty.
## `evolutions` is "key=branch,key=branch". An unknown branch stays base.
static func get_class_slot(class_code: String, index: int, evolutions: String = "") -> Dictionary:
	if index < 0 or index > 9:
		return {}
	if index == 0:
		return get_slot(0)
	var code := normalize_class(class_code)
	var kit: Array = _KITS.get(code, [])
	if index - 1 >= kit.size():
		return {"name": "", "active": false}
	var slot: Dictionary = apply_evolution(kit[index - 1], _branch_for(evolutions, str((kit[index - 1] as Dictionary).get("key", ""))))
	slot["active"] = true
	slot["slot"] = index
	if index == ULTIMATE_SLOT:
		slot["shards"] = ULTIMATE_SHARD_COST
	return slot


## "hook=duration,aegis=reflect" -> { "hook": "duration", "aegis": "reflect" }.
static func parse_evolutions(raw: String) -> Dictionary:
	var picks := {}
	for piece in raw.split(",", false):
		var bits := piece.split("=", false)
		if bits.size() == 2 and not str(bits[0]).is_empty() and not str(bits[1]).is_empty():
			picks[str(bits[0])] = str(bits[1])
	return picks


## Keep only branches that exist on this class's kit, in kit order.
static func sanitize_evolutions(class_code: String, raw: String) -> String:
	var picks := parse_evolutions(raw)
	var parts: PackedStringArray = []
	for skill in get_kit(class_code):
		var key := str(skill.get("key", ""))
		var branch := str(picks.get(key, ""))
		var evos: Variant = skill.get("evolutions", {})
		if branch.is_empty() or not (evos is Dictionary) or not (evos as Dictionary).has(branch):
			continue
		parts.append("%s=%s" % [key, branch])
	return ",".join(parts)


## Rows the class menu can draw. Empty when the class has no branches.
static func evolution_rows(class_code: String) -> Array:
	var rows: Array = []
	for skill in get_kit(class_code):
		var evos: Variant = skill.get("evolutions", {})
		if not (evos is Dictionary) or (evos as Dictionary).is_empty():
			continue
		var branches: Array = []
		for branch_id in (evos as Dictionary):
			var patch: Dictionary = (evos as Dictionary)[branch_id]
			branches.append({"id": str(branch_id), "label": str(patch.get("label", branch_id))})
		rows.append({"key": str(skill.get("key", "")), "name": str(skill.get("name", "")), "branches": branches})
	return rows


static func _branch_for(evolutions: String, key: String) -> String:
	return str(parse_evolutions(evolutions).get(key, ""))


## A fresh skill dictionary with one branch's fields laid over the base.
## The "label" of the branch is not a gameplay field. Unknown branches
## return the base skill and an empty "evolution".
static func apply_evolution(skill: Dictionary, branch: String) -> Dictionary:
	var copy: Dictionary = skill.duplicate(true)
	copy["evolution"] = ""
	var evos: Variant = copy.get("evolutions", {})
	if branch.is_empty() or not (evos is Dictionary) or not (evos as Dictionary).has(branch):
		return copy
	var patch: Dictionary = (evos as Dictionary)[branch]
	for field in patch:
		if str(field) == "label":
			continue
		copy[field] = patch[field]
	copy["evolution"] = branch
	return copy


## ------------------------------------------------------------------ M3+ ----
## The basic-arrow addendum (2026-12-03): an archer's Golpe against a
## marked enemy between the melee reach and this range leaves the ground
## as an arrow. The numbers stay the Golpe's own — 25 physical, the 0.8 s
## swing cooldown, no MP — so the basic attack stays one button at every
## distance. AimRules owns the window decision.
const BASIC_ARROW_RANGE := 20.0
const _BASIC_ARROW := {
	"key": "golpe_arrow", "name": "Golpe", "mp": 0, "cooldown": ATTACK_COOLDOWN,
	"target": "enemy", "range": BASIC_ARROW_RANGE, "delivery": "projectile",
	"projectile": "arrow",
	"damage": Vector2i(ATTACK_DAMAGE, ATTACK_DAMAGE), "damage_type": "physical",
}


## The basic arrow the archer's Golpe becomes beyond melee reach. A fresh
## copy per shot, like every kit slot.
static func basic_arrow() -> Dictionary:
	return _BASIC_ARROW.duplicate(true)


## A mage's Golpe is a school bolt at every distance up to the arrow range.
## Same 25 and the same 0.8 s cadence, typed magic, no MP. AimRules owns
## the window; the key picks the school tint.
const _BASIC_BOLT_WHITE := {
	"key": "golpe_bolt_white", "name": "Golpe", "mp": 0, "cooldown": ATTACK_COOLDOWN,
	"target": "enemy", "range": BASIC_ARROW_RANGE, "delivery": "projectile",
	"projectile": "bolt",
	"damage": Vector2i(ATTACK_DAMAGE, ATTACK_DAMAGE), "damage_type": "magic",
}
const _BASIC_BOLT_BLACK := {
	"key": "golpe_bolt_black", "name": "Golpe", "mp": 0, "cooldown": ATTACK_COOLDOWN,
	"target": "enemy", "range": BASIC_ARROW_RANGE, "delivery": "projectile",
	"projectile": "bolt",
	"damage": Vector2i(ATTACK_DAMAGE, ATTACK_DAMAGE), "damage_type": "magic",
}


## The school bolt a mage's Golpe becomes. A fresh copy per shot.
static func basic_bolt(class_code: String) -> Dictionary:
	if normalize_class(class_code) == "black_mage":
		return _BASIC_BOLT_BLACK.duplicate(true)
	return _BASIC_BOLT_WHITE.duplicate(true)
