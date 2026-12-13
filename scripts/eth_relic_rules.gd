class_name EthRelicRules
extends RefCounted
## Pure static rules for the Ethereum Knowledge quest, ETH Shard drops,
## equippable ETH Relic (+0 to +20), high-stakes refining with the SLETH
## Safeguard protection hook, and +7 Elemental Awakening (Fire, Ice,
## Lightning, Ether). No scene tree, no disk I/O, no smart contracts or
## token amounts (see docs/design/vision.md).


const MAX_REFINE := 20
const SAFE_TARGET_MAX := 3
const DOWNGRADE_TARGET_MAX := 9
const ELEMENTAL_MIN_REFINE := 7

const SHARDS_TO_FORGE := 10
const FORGE_GOLD := 20
const REROLL_GOLD := 15
const REROLL_SHARDS := 2
## In-session Ouro placeholder cost for acquiring a Safeguard seal until
## future SLETH integration plugs into the safeguard hook.
const SAFEGUARD_GOLD := 60

const SHARDS_CAP := 999
const MAX_SPARES := 12
const SAFEGUARD_CAP := 99

const DMG_PER_REFINE := 0.03
const HP_PER_REFINE := 0.03
const MP_PER_REFINE := 0.03
const CRIT_PER_REFINE := 0.005

const ELEMENTS := ["fire", "ice", "lightning", "ether"]

## Success chance indexed by target refine level (1..20).
## +1..+3 safe (100%), +4..+9 steep downgrade curve (70%->5%),
## +10..+20 hardcore break zone at flat 1%.
const REFINE_ODDS := {
	1: 1.00, 2: 1.00, 3: 1.00,
	4: 0.70, 5: 0.55, 6: 0.40, 7: 0.25, 8: 0.12, 9: 0.05,
	10: 0.01, 11: 0.01, 12: 0.01, 13: 0.01, 14: 0.01, 15: 0.01,
	16: 0.01, 17: 0.01, 18: 0.01, 19: 0.01, 20: 0.01,
}

const ELEMENT_COLORS := {
	"": {
		"core": Color(0.86, 0.94, 0.98),
		"mid": Color(0.62, 0.82, 0.90),
		"rim": Color(0.92, 0.78, 0.38),
	},
	"fire": {
		"core": Color(1.0, 0.94, 0.72),
		"mid": Color(1.0, 0.44, 0.14),
		"rim": Color(0.82, 0.12, 0.06),
	},
	"ice": {
		"core": Color(0.92, 0.99, 1.0),
		"mid": Color(0.32, 0.84, 1.0),
		"rim": Color(0.14, 0.42, 0.92),
	},
	"lightning": {
		"core": Color(0.96, 0.94, 1.0),
		"mid": Color(0.54, 0.46, 1.0),
		"rim": Color(0.24, 0.74, 1.0),
	},
	"ether": {
		"core": Color(0.96, 1.0, 0.90),
		"mid": Color(0.34, 0.96, 0.72),
		"rim": Color(1.0, 0.84, 0.34),
	},
}


static func empty_relic() -> Dictionary:
	return {}


static func new_relic(refine: int = 0, element: String = "") -> Dictionary:
	var r := clampi(refine, 0, MAX_REFINE)
	var el := element if (r >= ELEMENTAL_MIN_REFINE and is_valid_element(element)) else ""
	return {"refine": r, "element": el}


static func sanitize_relic(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	if d.is_empty() or not d.has("refine"):
		return {}
	return new_relic(int(d.get("refine", 0)), str(d.get("element", "")))


static func has_relic(relic: Dictionary) -> bool:
	return not relic.is_empty() and relic.has("refine")


static func refine_level(relic: Dictionary) -> int:
	if not has_relic(relic):
		return 0
	return clampi(int(relic.get("refine", 0)), 0, MAX_REFINE)


static func is_valid_element(element: String) -> bool:
	return ELEMENTS.has(element)


static func relic_element(relic: Dictionary) -> String:
	if not has_relic(relic):
		return ""
	if refine_level(relic) < ELEMENTAL_MIN_REFINE:
		return ""
	var el := str(relic.get("element", ""))
	return el if is_valid_element(el) else ""


static func is_elemental(relic: Dictionary) -> bool:
	return not relic_element(relic).is_empty()


static func can_awaken_element(relic: Dictionary) -> bool:
	return has_relic(relic) and refine_level(relic) >= ELEMENTAL_MIN_REFINE


## 0 = dormant (< +7), 1 = +7..+11, 2 = +12..+15, 3 = +16..+19, 4 = +20.
static func element_tier(refine: int) -> int:
	if refine < ELEMENTAL_MIN_REFINE:
		return 0
	if refine >= MAX_REFINE:
		return 4
	if refine >= 16:
		return 3
	if refine >= 12:
		return 2
	return 1


static func element_palette(element: String) -> Dictionary:
	if ELEMENT_COLORS.has(element):
		return ELEMENT_COLORS[element]
	return ELEMENT_COLORS[""]


## Trash drop chance: the per-floor step is 1, 1, 2, 2, 3, 3 ... percent, added
## up, so floors 1 to 4 read 1, 2, 4, 6 and floor 19 reaches 100%. Bosses roll
## double. Both stop at 100% (docs/design/economy.md, section 2).
static func shard_drop_percent(floor_n: int) -> int:
	var n := maxi(floor_n, 1)
	var half := n / 2
	return half * (half + 1) + (half + 1 if n % 2 == 1 else 0)


static func shard_drop_chance(floor_n: int, is_boss: bool) -> float:
	var pct := shard_drop_percent(floor_n) * (2 if is_boss else 1)
	return minf(1.0, float(pct) / 100.0)


static func roll_shard_drop(rng: RandomNumberGenerator, floor_n: int, is_boss: bool) -> int:
	if rng == null:
		return 0
	return 1 if rng.randf() < shard_drop_chance(floor_n, is_boss) else 0


## Stat multipliers (1.0 when unequipped or +0).
static func damage_multiplier(relic: Dictionary, floor_weakness: String = "") -> float:
	if not has_relic(relic):
		return 1.0
	var r := refine_level(relic)
	var mult := 1.0 + float(r) * DMG_PER_REFINE
	if is_elemental(relic):
		var tier := element_tier(r)
		var elem_bonus := 0.06 + 0.03 * float(tier - 1)
		if not floor_weakness.is_empty() and floor_weakness == relic_element(relic):
			elem_bonus += 0.25
		mult += elem_bonus
	return mult


static func hp_multiplier(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 1.0
	return 1.0 + float(refine_level(relic)) * HP_PER_REFINE


static func mp_multiplier(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 1.0
	return 1.0 + float(refine_level(relic)) * MP_PER_REFINE


static func crit_bonus(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 0.0
	return float(refine_level(relic)) * CRIT_PER_REFINE


static func scale_stat(base: int, relic: Dictionary, is_mp: bool = false) -> int:
	if base <= 0 or not has_relic(relic):
		return base
	var mult := mp_multiplier(relic) if is_mp else hp_multiplier(relic)
	return maxi(1, int(round(float(base) * mult)))


static func scale_damage(amount: int, relic: Dictionary, floor_weakness: String = "") -> int:
	if amount <= 0 or not has_relic(relic):
		return amount
	return maxi(1, int(round(float(amount) * damage_multiplier(relic, floor_weakness))))


## Risk band for attempting to refine FROM `current_refine` TO `current_refine + 1`.
static func refine_band(current_refine: int) -> String:
	var target := current_refine + 1
	if current_refine >= MAX_REFINE or target > MAX_REFINE:
		return "max"
	if target <= SAFE_TARGET_MAX:
		return "safe"
	if target <= DOWNGRADE_TARGET_MAX:
		return "downgrade"
	return "break"


static func refine_success_chance(current_refine: int) -> float:
	var target := current_refine + 1
	if target < 1 or target > MAX_REFINE:
		return 0.0
	return float(REFINE_ODDS.get(target, 0.01))


static func refine_gold_cost(current_refine: int) -> int:
	if current_refine < 0 or current_refine >= MAX_REFINE:
		return 0
	return 6 + current_refine * 4


static func refine_shard_cost(current_refine: int) -> int:
	var target := current_refine + 1
	if target < 1 or target > MAX_REFINE:
		return 0
	if target <= 7:
		return 1
	if target <= 12:
		return 2
	if target <= 16:
		return 3
	return 4


## Resolve one refine attempt deterministically given `roll` in [0.0, 1.0).
## Returns:
## {
##   "outcome": "success" | "downgrade" | "protected" | "broken" | "max",
##   "relic": Dictionary (empty if broken),
##   "safeguard_used": bool,
##   "awakened": bool (true when crossing into +7 for the first time),
## }
static func resolve_refine(relic: Dictionary, roll: float, use_safeguard: bool = false) -> Dictionary:
	if not has_relic(relic):
		return {"outcome": "max", "relic": {}, "safeguard_used": false, "awakened": false}
	var cur := refine_level(relic)
	var band := refine_band(cur)
	if band == "max":
		return {"outcome": "max", "relic": relic.duplicate(true), "safeguard_used": false, "awakened": false}
	var el := str(relic.get("element", ""))
	var chance := refine_success_chance(cur)
	var safeguard_consumed := band == "break" and use_safeguard
	if roll < chance:
		var next_r := cur + 1
		var awakened := cur < ELEMENTAL_MIN_REFINE and next_r >= ELEMENTAL_MIN_REFINE
		return {
			"outcome": "success",
			"relic": new_relic(next_r, el),
			"safeguard_used": safeguard_consumed,
			"awakened": awakened,
		}
	if band == "downgrade":
		var dropped := maxi(0, cur - 1)
		return {
			"outcome": "downgrade",
			"relic": new_relic(dropped, el),
			"safeguard_used": false,
			"awakened": false,
		}
	if band == "break":
		if use_safeguard:
			return {
				"outcome": "protected",
				"relic": new_relic(cur, el),
				"safeguard_used": true,
				"awakened": false,
			}
		return {
			"outcome": "broken",
			"relic": {},
			"safeguard_used": false,
			"awakened": false,
		}
	return {
		"outcome": "success",
		"relic": new_relic(cur + 1, el),
		"safeguard_used": false,
		"awakened": false,
	}


## Elemental on-hit combat proc specification when an awakened ETH Relic hits.
static func element_proc_spec(relic: Dictionary) -> Dictionary:
	if not is_elemental(relic):
		return {}
	var el := relic_element(relic)
	var tier := element_tier(refine_level(relic))
	match el:
		"fire":
			return {
				"element": "fire",
				"chance": 0.22 + 0.05 * float(tier - 1),
				"burn_dps": 4.0 + 2.0 * float(tier),
				"burn_duration": 4.0,
			}
		"ice":
			return {
				"element": "ice",
				"chance": 0.24 + 0.05 * float(tier - 1),
				"slow_factor": minf(0.50, 0.25 + 0.05 * float(tier)),
				"slow_duration": 3.0,
			}
		"lightning":
			return {
				"element": "lightning",
				"chance": 0.20 + 0.05 * float(tier - 1),
				"shock_ratio": 0.12 + 0.04 * float(tier),
				"crit_mult_bonus": 0.20 + 0.05 * float(tier - 1),
			}
		"ether":
			return {
				"element": "ether",
				"chance": 0.25 + 0.05 * float(tier - 1),
				"heal_ratio": 0.10 + 0.04 * float(tier),
				"mp_restore": 4 + 2 * tier,
			}
	return {}
