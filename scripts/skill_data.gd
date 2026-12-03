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
## same way: 0 is the universal Golpe, 1..5 hold the class skills (visible
## bar slots 2..6), 6..9 stay inactive.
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
			"key": "shield_bash", "name": "Shield Bash", "mp": 25, "cooldown": 12.0,
			"target": "enemy", "range": 3.0, "delivery": "instant",
			"damage": Vector2i(40, 60), "damage_type": "physical", "stun": 3.0,
		},
		{
			"key": "remedy", "name": "Remedy", "mp": 35, "cooldown": 8.0,
			"target": "ally", "range": 12.0, "delivery": "instant",
			"heal": Vector2i(120, 180),
		},
		{
			"key": "nemesis", "name": "Nemesis", "mp": 28, "cooldown": 6.0,
			"target": "enemy", "range": 3.0, "delivery": "instant",
			"damage": Vector2i(50, 70), "damage_type": "physical", "slow": 0.4, "slow_time": 6.0,
		},
		{
			"key": "provoke", "name": "Provoke", "mp": 20, "cooldown": 12.0,
			"target": "self", "range": 0.0, "delivery": "instant", "radius": 5.0,
			"provoke": 4.0,
		},
		{
			"key": "guardian", "name": "Guardian", "mp": 40, "cooldown": 30.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"guardian": 10.0,
		},
	],
	"warrior": [
		{
			"key": "parry", "name": "Parry", "mp": 10, "cooldown": 12.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stance": 5.0,
		},
		{
			"key": "revitalize", "name": "Revitalize", "mp": 15, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"regen": 0.015, "regen_time": 45.0,
		},
		{
			"key": "slash", "name": "Slash", "mp": 18, "cooldown": 6.0,
			"target": "enemy", "range": 3.5, "delivery": "instant",
			"damage": Vector2i(55, 80), "damage_type": "physical",
		},
		{
			"key": "charge", "name": "Charge", "mp": 30, "cooldown": 20.0,
			"target": "dash", "range": 8.0, "delivery": "instant",
			"damage": Vector2i(40, 60), "damage_type": "physical", "stun": 3.0, "dash_stop": 2.0,
		},
		{
			"key": "armor_break", "name": "Armor Break", "mp": 30, "cooldown": 12.0,
			"target": "enemy", "range": 3.5, "delivery": "instant",
			"damage": Vector2i(50, 70), "damage_type": "physical", "vulnerability": 0.25, "vulnerability_time": 12.0,
		},
	],
	"assassin": [
		{
			"key": "sidestep", "name": "Sidestep", "mp": 12, "cooldown": 15.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stance": 5.0,
		},
		{
			"key": "shadow_step", "name": "Shadow Step", "mp": 25, "cooldown": 12.0,
			"target": "enemy", "range": 6.0, "delivery": "instant",
			"damage": Vector2i(50, 70), "damage_type": "physical", "teleport_behind": 1.2,
		},
		{
			"key": "venom_strike", "name": "Venom Strike", "mp": 28, "cooldown": 10.0,
			"target": "enemy", "range": 2.5, "delivery": "instant",
			"damage": Vector2i(40, 60), "damage_type": "physical",
			"dot": 25.0, "dot_time": 6.0, "dot_type": "physical", "root": 2.5,
		},
		{
			"key": "quickstep", "name": "Quickstep", "mp": 20, "cooldown": 25.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"haste": 0.25, "evasion": 0.15, "buff_time": 10.0,
		},
		{
			"key": "hide", "name": "Hide", "mp": 30, "cooldown": 30.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stealth": 15.0, "stealth_break_on_damage": true,
		},
	],
	"archer": [
		{
			"key": "dispel_shot", "name": "Dispel Shot", "mp": 15, "cooldown": 12.0,
			"target": "enemy", "range": 20.0, "delivery": "projectile", "projectile": "arrow",
			"dispel": 1,
		},
		{
			"key": "explosive_arrow", "name": "Explosive Arrow", "mp": 30, "cooldown": 6.0,
			"target": "enemy", "range": 18.0, "delivery": "projectile", "projectile": "arrow",
			"damage": Vector2i(35, 50), "damage_type": "physical",
			"blast_damage": Vector2i(70, 100), "blast_radius": 3.0, "blast_delay": 3.0,
		},
		{
			"key": "weakening_shot", "name": "Weakening Shot", "mp": 25, "cooldown": 8.0,
			"target": "enemy", "range": 20.0, "delivery": "projectile", "projectile": "arrow",
			"damage": Vector2i(45, 65), "damage_type": "physical",
			"vulnerability": 0.2, "vulnerability_time": 15.0,
		},
		{
			"key": "leg_shot", "name": "Leg Shot", "mp": 22, "cooldown": 10.0,
			"target": "enemy", "range": 18.0, "delivery": "projectile", "projectile": "arrow",
			"damage": Vector2i(40, 60), "damage_type": "physical", "slow": 0.4, "slow_time": 6.0,
		},
		{
			"key": "camouflage", "name": "Camouflage", "mp": 35, "cooldown": 40.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"stealth": 20.0, "stealth_break_on_damage": false,
		},
	],
	"white_mage": [
		{
			"key": "holy_bolt", "name": "Holy Bolt", "mp": 22, "cooldown": 2.0,
			"target": "enemy", "range": 15.0, "delivery": "projectile", "projectile": "bolt",
			"damage": Vector2i(60, 85), "damage_type": "magic",
		},
		{
			"key": "cure", "name": "Cure", "mp": 40, "cooldown": 4.0,
			"target": "ally", "range": 14.0, "delivery": "instant",
			"heal": Vector2i(150, 220),
		},
		{
			"key": "magic_shield", "name": "Magic Shield", "mp": 45, "cooldown": 20.0,
			"target": "ally", "range": 12.0, "delivery": "instant",
			"absorb": 250.0, "absorb_time": 10.0,
		},
		{
			"key": "bless", "name": "Bless", "mp": 35, "cooldown": 10.0,
			"target": "ally", "range": 12.0, "delivery": "instant",
			"bless": 300.0,
		},
		{
			"key": "regeneration", "name": "Regeneration", "mp": 30, "cooldown": 15.0,
			"target": "ally", "range": 12.0, "delivery": "instant",
			"hot": 30.0, "hot_interval": 2.0, "hot_time": 10.0,
		},
	],
	"black_mage": [
		{
			"key": "mana_draw", "name": "Mana Draw", "mp": 10, "cooldown": 120.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"mana_restore": Vector2i(50, 100),
		},
		{
			"key": "fireball", "name": "Fireball", "mp": 28, "cooldown": 4.0,
			"target": "enemy", "range": 16.0, "delivery": "projectile", "projectile": "bolt",
			"damage": Vector2i(70, 95), "damage_type": "magic",
			"dot": 20.0, "dot_time": 6.0, "dot_type": "magic", "crit_chance": 0.25, "crit_mult": 1.5,
		},
		{
			"key": "polymorph", "name": "Polymorph", "mp": 50, "cooldown": 40.0,
			"target": "enemy", "range": 14.0, "delivery": "projectile", "projectile": "bolt",
			"polymorph": 15.0,
		},
		{
			"key": "shockwave", "name": "Shockwave", "mp": 25, "cooldown": 8.0,
			"target": "enemy", "range": 15.0, "delivery": "projectile", "projectile": "bolt",
			"damage": Vector2i(55, 75), "damage_type": "magic", "slow": 0.35, "slow_time": 6.0,
		},
		{
			"key": "mana_shield", "name": "Mana Shield", "mp": 40, "cooldown": 25.0,
			"target": "self", "range": 0.0, "delivery": "instant",
			"mana_shield": 0.4, "mana_shield_time": 12.0,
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


## The full kit of a class: five Dictionaries, slots 1..5 (bar slots 2..6).
static func get_kit(class_code: String) -> Array:
	return _KITS.get(normalize_class(class_code), []).duplicate(true)


## One slot of one class. Index 0 is the universal Golpe (same for every
## class); 1..5 are the kit; anything else is inactive or empty.
static func get_class_slot(class_code: String, index: int) -> Dictionary:
	if index < 0 or index > 9:
		return {}
	if index == 0:
		return get_slot(0)
	var kit: Array = _KITS.get(normalize_class(class_code), [])
	if index - 1 >= kit.size():
		return {"name": "", "active": false}
	var slot: Dictionary = (kit[index - 1] as Dictionary).duplicate(true)
	slot["active"] = true
	slot["slot"] = index
	return slot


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
