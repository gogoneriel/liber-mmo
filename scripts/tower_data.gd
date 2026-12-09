class_name TowerData
extends RefCounted
## Solo Torre Infinita. A floor is three creatures on the war camp posts plus
## one bigger elite boss, each fighting with the rules of its class. EXP and
## the rising level cost live here so the war mob constants in MobData stay
## the training contract.


const KILL_EXP := 8
const CLEAR_EXP := 16
const LEVEL_STEP := 50
const STAT_BONUS := 0.05
const BOSS_HP_MULT := 2
const BOSS_STRIKE_MULT := 2
const BOSS_VISUAL := 1.5
const ENEMY_NAME := "Enemy"
const BOSS_NAME := "Boss"
## East of the Relíquia Central, on the line that looks west at the camp.
## Far enough that sight plus wander cannot start a fight at the entrance.
const PLAYER_SPAWN := Vector3(11.0, 1.5, 0.0)
const BOSS_POST := Vector3(-42.0, 1.5, 0.0)

## Tower creatures (docs/design/tower-dungeon.md). A body keeps its class
## code for every rule, HP, strike and AI; only the mesh and the name change.
const CREATURES := {
	"warrior": "crypt_brute",
	"assassin": "obsidian_stalker",
	"archer": "ether_fletcher",
	"black_mage": "ash_acolyte",
	"paladin": "seal_warden",
	"white_mage": "lumen_monk",
}
## The boss wears the elite of its role: a ranged class casts from the Eye.
const MELEE_BOSS := "floor_warden"
const RANGED_BOSS := "tower_eye"
const RANGED_CLASSES := ["archer", "white_mage", "black_mage"]
## Visual size on top of the 2.2 m class body. Capsules never change.
const CREATURE_SCALE := {
	"crypt_brute": 1.15,
	"obsidian_stalker": 1.05,
	"ether_fletcher": 1.0,
	"ash_acolyte": 1.0,
	"seal_warden": 1.15,
	"lumen_monk": 1.0,
	"floor_warden": 1.0,
	"tower_eye": 1.0,
}

## Index (floor - 1) % 6. The boss is the first class of the trio.
const TRIOS: Array = [
	["warrior", "archer", "black_mage"],
	["paladin", "assassin", "white_mage"],
	["warrior", "paladin", "assassin"],
	["archer", "white_mage", "black_mage"],
	["assassin", "black_mage", "paladin"],
	["white_mage", "warrior", "archer"],
]


static func trio(floor: int) -> Array:
	var index := (maxi(floor, 1) - 1) % TRIOS.size()
	return TRIOS[index]


static func boss_class(floor: int) -> String:
	return str(trio(floor)[0])


static func creature(class_code: String, boss: bool) -> String:
	if boss:
		return RANGED_BOSS if RANGED_CLASSES.has(class_code) else MELEE_BOSS
	return str(CREATURES.get(class_code, "crypt_brute"))


static func creature_mesh(code: String) -> String:
	return "tripo_" + code


static func xp_to_next(level: int) -> int:
	return LEVEL_STEP * maxi(level, 1)


static func stat_multiplier(level: int) -> float:
	return 1.0 + STAT_BONUS * float(maxi(level, 1) - 1)


static func scaled_stat(base: int, level: int) -> int:
	return maxi(1, int(round(float(base) * stat_multiplier(level))))


static func scale_outgoing(amount: int, level: int) -> int:
	if amount <= 0:
		return amount
	return maxi(1, int(round(float(amount) * stat_multiplier(level))))


## Three kills and the clear are the whole floor. The boss pays nothing here.
static func kill_exp(boss: bool) -> int:
	return 0 if boss else KILL_EXP


static func enemy_hp(class_code: String, floor: int) -> int:
	return ClassData.max_hp(class_code) * maxi(floor, 1)


static func boss_hp(class_code: String, floor: int) -> int:
	return enemy_hp(class_code, floor) * BOSS_HP_MULT


static func enemy_strike(floor: int) -> int:
	return MobData.STRIKE_DAMAGE * maxi(floor, 1)


static func boss_strike(floor: int) -> int:
	return enemy_strike(floor) * BOSS_STRIKE_MULT


## Bank EXP and climb while the bank covers the current level's cost.
static func grant(level: int, exp: int, amount: int) -> Dictionary:
	var next_level := maxi(level, 1)
	var bank := maxi(exp, 0) + maxi(amount, 0)
	while bank >= xp_to_next(next_level):
		bank -= xp_to_next(next_level)
		next_level += 1
	return {"level": next_level, "exp": bank}
