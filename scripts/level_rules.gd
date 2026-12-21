class_name LevelRules
extends RefCounted
## One global character level (docs/design/economy.md, section 1). The XP
## curve, the per-class HP/MP/ATK growth and the crit growth live here. Pure
## static rules: no scene tree, no state, no disk. The saved fields are still
## named tower_level and tower_exp in the roster.


const MAX_LEVEL := 50
const BASE_XP := 50
const XP_GROWTH := 1.15
## Level 1 ATK is today's Golpe. Damage scales by atk(level) / BASE_ATK.
const BASE_ATK := 25
const ATK_PER_LEVEL := 5
const CRIT_CHANCE_PER_LEVEL := 0.005
const CRIT_DAMAGE_PER_LEVEL := 0.05

## HP and MP gained per level above 1, by class.
const GAIN := {
	"paladin": {"hp": 10, "mp": 6},
	"warrior": {"hp": 10, "mp": 6},
	"assassin": {"hp": 8, "mp": 8},
	"archer": {"hp": 8, "mp": 8},
	"white_mage": {"hp": 8, "mp": 10},
	"black_mage": {"hp": 8, "mp": 10},
}


static func clamp_level(level: int) -> int:
	return clampi(level, 1, MAX_LEVEL)


## XP needed to go from `level` to the next one.
static func xp_to_next(level: int) -> int:
	var lv := clamp_level(level)
	return int(round(float(BASE_XP) * pow(XP_GROWTH, float(lv - 1))))


static func gain_hp(class_code: String) -> int:
	return int(GAIN[ClassData.normalize(class_code)]["hp"])


static func gain_mp(class_code: String) -> int:
	return int(GAIN[ClassData.normalize(class_code)]["mp"])


static func max_hp(class_code: String, level: int) -> int:
	return ClassData.max_hp(class_code) + gain_hp(class_code) * (clamp_level(level) - 1)


static func max_mp(class_code: String, level: int) -> int:
	return ClassData.max_mp(class_code) + gain_mp(class_code) * (clamp_level(level) - 1)


static func atk(level: int) -> int:
	return BASE_ATK + ATK_PER_LEVEL * (clamp_level(level) - 1)


## Outgoing damage multiplier: atk(level) / 25. Exactly 1.0 at level 1.
static func atk_multiplier(level: int) -> float:
	return float(atk(level)) / float(BASE_ATK)


static func scale_damage(amount: int, level: int) -> int:
	if amount <= 0:
		return amount
	return maxi(1, int(round(float(amount) * atk_multiplier(level))))


## Crit chance from the level alone (0 at level 1).
static func crit_chance(level: int) -> float:
	return CRIT_CHANCE_PER_LEVEL * float(clamp_level(level) - 1)


## Extra crit damage multiplier from the level alone (0 at level 1).
static func crit_damage_bonus(level: int) -> float:
	return CRIT_DAMAGE_PER_LEVEL * float(clamp_level(level) - 1)


## Bank XP and climb while the bank covers the current level's cost. At the
## cap the bank is dropped so no XP piles up behind a level that never comes.
static func grant(level: int, exp: int, amount: int) -> Dictionary:
	var next_level := clamp_level(level)
	var bank := maxi(exp, 0) + maxi(amount, 0)
	while next_level < MAX_LEVEL and bank >= xp_to_next(next_level):
		bank -= xp_to_next(next_level)
		next_level += 1
	if next_level >= MAX_LEVEL:
		bank = 0
	return {"level": next_level, "exp": bank}


## XP reward for killing a mob at `mob_level` by a player at `player_level`.
static func mob_kill_exp(mob_level: int, player_level: int, is_boss: bool = false, party_size: int = 1) -> int:
	var ml := maxi(1, mob_level)
	var pl := maxi(1, player_level)
	var base := 22.0 + float(ml) * 9.0
	if is_boss:
		base *= 4.0
	var delta := ml - pl
	var delta_mult := 1.0
	if delta >= 3:
		delta_mult = 1.20
	elif delta <= -8:
		delta_mult = 0.25
	elif delta <= -4:
		delta_mult = 0.60
	var party_mult := 1.0 + minf(0.25, float(maxi(0, party_size - 1)) * 0.05)
	return maxi(4, int(round(base * delta_mult * party_mult)))
