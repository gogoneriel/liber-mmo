class_name TowerData
extends RefCounted
## Solo Torre Infinita. A floor is three class enemies on the war camp posts
## plus one bigger boss. EXP and the rising level cost live here so the war
## mob constants in MobData stay the training contract.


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
