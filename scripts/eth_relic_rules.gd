class_name EthRelicRules
extends RefCounted
## Pure static rules for the Ethereum Knowledge quest, ETH Shard drops,
## equippable ETH Relic (+0 to +20), refining that destroys the item from +5
## unless SLETH protects it, the NFT mark at +5, and +7 Elemental Awakening
## (Fire, Water, Air, Earth) with paraelemental combos (Ice, Ooze, Magma, Ash).
## SLETH here is a counter inside the game: no chain, no contract, no real money
## (docs/design/economy.md, section 5). No scene tree and no disk I/O.


const MAX_REFINE := 20
## Refining to +1..+4 cannot fail; from +5 a failure destroys the item.
const SAFE_TARGET_MAX := 4
## The relic is an NFT from +5, the first level that can be lost.
const NFT_MIN_REFINE := 5
const ELEMENTAL_MIN_REFINE := 7

## One protected attempt costs 1 SLETH. An item keeps SLETH as hundredths.
const SLETH_PER_PROTECTION := 1
const SLETH_UNIT := 100
## Share of the protected SLETH that stays inside the item on a failure; the
## rest goes to the stakers. A success is the other way round.
const SLETH_FAIL_TO_ITEM := 80
const SLETH_SUCCESS_TO_ITEM := 20

const SHARDS_TO_FORGE := 10
const FORGE_GOLD := 20
const REROLL_GOLD := 15
const REROLL_SHARDS := 2
## Gold price of 1 SLETH in the simulated game. There is no real purchase.
const SAFEGUARD_GOLD := 60

const SHARDS_CAP := 999
const MAX_SPARES := 12
const SAFEGUARD_CAP := 99

## Equipped bonus per refine level: +1% HP, MP, ATK and DEF per level (+20% at +20).
const DMG_PER_REFINE := 0.01
const HP_PER_REFINE := 0.01
const MP_PER_REFINE := 0.01
const DEF_PER_REFINE := 0.01

## Counter-element floor weakness bonus (+25% damage vs monsters weak to this element).
const FLOOR_WEAKNESS_BONUS := 0.25

## Attack proc, heal/buff proc, and paraelemental combo timings and ratios.
const ATTACK_PROC_RATIO := 0.50
const MARK_WINDOW := 2.0
const COMBO_TIME := 3.0
const COMBO_IMMUNE := 8.0
const BUFF_TIME := 5.0
const COMBAT_WINDOW := 10.0
const AIR_BUFF_PER_REFINE := 0.015
const OOZE_SLOW := 0.50
const MAGMA_BURN_RATIO := 0.35
const MAGMA_MIN_DPS := 12.0

const ELEMENTS := ["fire", "water", "air", "earth"]
const COMBOS := ["ice", "ooze", "magma", "ash"]

## Legacy -> new element migration (ice -> water, lightning -> air, ether -> earth).
const LEGACY_ELEMENT_MAP := {
	"fire": "fire",
	"water": "water",
	"air": "air",
	"earth": "earth",
	"ice": "water",
	"lightning": "air",
	"ether": "earth",
}

## Counter cycle: Water beats Fire, Fire beats Air, Air beats Earth, Earth beats Water.
const COUNTER_OF := {
	"fire": "water",
	"air": "fire",
	"earth": "air",
	"water": "earth",
}

## Success chance indexed by target refine level (1..20).
const REFINE_ODDS := {
	1: 1.00, 2: 1.00, 3: 1.00, 4: 1.00,
	5: 0.80, 6: 0.50, 7: 0.20, 8: 0.10, 9: 0.05,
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
	"water": {
		"core": Color(0.88, 0.98, 1.0),
		"mid": Color(0.18, 0.68, 1.0),
		"rim": Color(0.08, 0.32, 0.85),
	},
	"air": {
		"core": Color(0.96, 0.99, 1.0),
		"mid": Color(0.66, 0.93, 0.96),
		"rim": Color(0.38, 0.72, 0.84),
	},
	"earth": {
		"core": Color(0.98, 0.92, 0.74),
		"mid": Color(0.76, 0.52, 0.24),
		"rim": Color(0.42, 0.30, 0.16),
	},
}

const COMBO_COLORS := {
	"ice": {
		"core": Color(0.92, 0.99, 1.0),
		"mid": Color(0.46, 0.88, 1.0),
		"rim": Color(0.18, 0.52, 0.94),
	},
	"ooze": {
		"core": Color(0.76, 0.94, 0.58),
		"mid": Color(0.36, 0.56, 0.26),
		"rim": Color(0.24, 0.20, 0.14),
	},
	"magma": {
		"core": Color(1.0, 0.88, 0.46),
		"mid": Color(1.0, 0.34, 0.08),
		"rim": Color(0.32, 0.10, 0.08),
	},
	"ash": {
		"core": Color(0.84, 0.82, 0.84),
		"mid": Color(0.44, 0.40, 0.44),
		"rim": Color(0.16, 0.14, 0.18),
	},
}


static func empty_relic() -> Dictionary:
	return {}


static func migrate_element(element: String) -> String:
	var clean := element.strip_edges().to_lower()
	return str(LEGACY_ELEMENT_MAP.get(clean, ""))


## `sleth` is the SLETH stored inside the item, in hundredths. The key is
## left out while it is zero. `token_id` is set only for verified onchain NFTs.
static func new_relic(refine: int = 0, element: String = "", sleth: int = 0, token_id: String = "") -> Dictionary:
	var r := clampi(refine, 0, MAX_REFINE)
	var migrated := migrate_element(element)
	var el := migrated if (r >= ELEMENTAL_MIN_REFINE and is_valid_element(migrated)) else ""
	var out := {"refine": r, "element": el}
	if sleth > 0:
		out["sleth"] = sleth
	var tid := token_id.strip_edges()
	if not tid.is_empty():
		out["token_id"] = tid
	return out


static func sanitize_relic(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	if d.is_empty() or not d.has("refine"):
		return {}
	var out := new_relic(
		int(d.get("refine", 0)),
		str(d.get("element", "")),
		maxi(0, int(d.get("sleth", 0))),
		str(d.get("token_id", ""))
	)
	var mid := str(d.get("mint_item_id", "")).strip_edges()
	if not mid.is_empty():
		out["mint_item_id"] = mid
	return out


static func is_onchain_nft(relic: Dictionary) -> bool:
	return has_relic(relic) and not str(relic.get("token_id", "")).strip_edges().is_empty()


static func has_relic(relic: Dictionary) -> bool:
	return not relic.is_empty() and relic.has("refine")


## SLETH stored inside the item, in hundredths.
static func stored_sleth(relic: Dictionary) -> int:
	if not has_relic(relic):
		return 0
	return maxi(0, int(relic.get("sleth", 0)))


## The NFT mark: the relic is at +5 or better.
static func is_nft(relic: Dictionary) -> bool:
	return has_relic(relic) and refine_level(relic) >= NFT_MIN_REFINE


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
	var el := migrate_element(str(relic.get("element", "")))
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
	var migrated := migrate_element(element)
	if ELEMENT_COLORS.has(migrated):
		return ELEMENT_COLORS[migrated]
	return ELEMENT_COLORS[""]


static func combo_palette(combo: String) -> Dictionary:
	var clean := combo.strip_edges().to_lower()
	if COMBO_COLORS.has(clean):
		return COMBO_COLORS[clean]
	return ELEMENT_COLORS[""]


## Counter element that deals +25% damage to monsters of `element`:
## Water beats Fire, Fire beats Air, Air beats Earth, Earth beats Water.
static func counter_of(element: String) -> String:
	var migrated := migrate_element(element)
	return str(COUNTER_OF.get(migrated, ""))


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
## Only refining (+1% per level) plus +25% against a floor weak to this element.
static func damage_multiplier(relic: Dictionary, floor_weakness: String = "") -> float:
	if not has_relic(relic):
		return 1.0
	var r := refine_level(relic)
	var mult := 1.0 + float(r) * DMG_PER_REFINE
	if is_elemental(relic) and not floor_weakness.is_empty():
		var w := migrate_element(floor_weakness)
		if not w.is_empty() and w == relic_element(relic):
			mult += FLOOR_WEAKNESS_BONUS
	return mult


static func hp_multiplier(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 1.0
	return 1.0 + float(refine_level(relic)) * HP_PER_REFINE


static func mp_multiplier(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 1.0
	return 1.0 + float(refine_level(relic)) * MP_PER_REFINE


static func def_multiplier(relic: Dictionary) -> float:
	if not has_relic(relic):
		return 1.0
	return 1.0 + float(refine_level(relic)) * DEF_PER_REFINE


static func scale_stat(base: int, relic: Dictionary, is_mp: bool = false) -> int:
	if base <= 0 or not has_relic(relic):
		return base
	var mult := mp_multiplier(relic) if is_mp else hp_multiplier(relic)
	return maxi(1, int(round(float(base) * mult)))


static func scale_def(base: int, relic: Dictionary) -> int:
	if base <= 0 or not has_relic(relic):
		return base
	return maxi(1, int(round(float(base) * def_multiplier(relic))))


static func scale_damage(amount: int, relic: Dictionary, floor_weakness: String = "") -> int:
	if amount <= 0 or not has_relic(relic):
		return amount
	return maxi(1, int(round(float(amount) * damage_multiplier(relic, floor_weakness))))


## Risk band for attempting to refine FROM `current_refine` TO `current_refine + 1`:
## "safe" (cannot fail), "break" (a failure destroys the item unless SLETH
## protects it) or "max".
static func refine_band(current_refine: int) -> String:
	var target := current_refine + 1
	if current_refine >= MAX_REFINE or target > MAX_REFINE:
		return "max"
	if target <= SAFE_TARGET_MAX:
		return "safe"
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
## `use_sleth` only counts in the break band; the caller has checked the balance.
## Returns:
## {
##   "outcome": "success" | "protected" | "broken" | "max",
##   "relic": Dictionary (empty if broken),
##   "safeguard_used": bool (1 SLETH was spent),
##   "awakened": bool (true when crossing into +7 for the first time),
##   "to_pool": int (hundredths of SLETH that go to the stakers),
## }
## A protected failure keeps 80% of the SLETH in the item and sends 20% to the
## stakers. A protected success is the other way round. A broken relic takes
## its stored SLETH to the stakers.
static func resolve_refine(relic: Dictionary, roll: float, use_sleth: bool = false) -> Dictionary:
	if not has_relic(relic):
		return {"outcome": "max", "relic": {}, "safeguard_used": false, "awakened": false, "to_pool": 0}
	var cur := refine_level(relic)
	var band := refine_band(cur)
	if band == "max":
		return {"outcome": "max", "relic": relic.duplicate(true), "safeguard_used": false, "awakened": false, "to_pool": 0}
	var el := str(relic.get("element", ""))
	var stored := stored_sleth(relic)
	var protect := band == "break" and use_sleth
	var spent := SLETH_PER_PROTECTION * SLETH_UNIT
	if roll < refine_success_chance(cur):
		var next_r := cur + 1
		var to_item := spent * SLETH_SUCCESS_TO_ITEM / 100 if protect else 0
		return {
			"outcome": "success",
			"relic": new_relic(next_r, el, stored + to_item),
			"safeguard_used": protect,
			"awakened": cur < ELEMENTAL_MIN_REFINE and next_r >= ELEMENTAL_MIN_REFINE,
			"to_pool": spent - to_item if protect else 0,
		}
	if band == "break" and protect:
		var kept := spent * SLETH_FAIL_TO_ITEM / 100
		return {
			"outcome": "protected",
			"relic": new_relic(cur, el, stored + kept),
			"safeguard_used": true,
			"awakened": false,
			"to_pool": spent - kept,
		}
	return {"outcome": "broken", "relic": {}, "safeguard_used": false, "awakened": false, "to_pool": stored}


## Melting destroys the relic. Whole SLETH goes back to the wallet; what is
## left under 1 SLETH goes to the stakers so nothing is lost or invented.
static func melt(relic: Dictionary) -> Dictionary:
	var stored := stored_sleth(relic)
	return {"sleth": stored / SLETH_UNIT, "to_pool": stored % SLETH_UNIT}


## Format sLETH stored in hundredths without trailing zeros (e.g. 80 -> "0.8", 100 -> "1", 125 -> "1.25").
static func format_sleth(hundredths: int) -> String:
	var h := maxi(0, hundredths)
	var whole := h / SLETH_UNIT
	var frac := h % SLETH_UNIT
	if frac == 0:
		return str(whole)
	if frac % 10 == 0:
		return "%d.%d" % [whole, frac / 10]
	return "%d.%02d" % [whole, frac]


## Format sLETH with an approximate USD value when `price_cents` (USD cents per 1 sLETH) > 0.
## Example: format_sleth_usd(80, 122) -> "0.8 sLETH (~$0.98)", format_sleth_usd(80, 0) -> "0.8 sLETH".
static func format_sleth_usd(hundredths: int, price_cents: int = 0) -> String:
	var h := maxi(0, hundredths)
	var base := "%s sLETH" % format_sleth(h)
	if h <= 0 or price_cents <= 0:
		return base
	var usd := (float(h) / float(SLETH_UNIT)) * (float(price_cents) / 100.0)
	if usd < 0.01:
		return "%s (~<$0.01)" % base
	return "%s (~$%.2f)" % [base, usd]


## Proc chance equals the refine level as a percent (+7 -> 0.07, +20 -> 0.20).
static func proc_chance(relic: Dictionary) -> float:
	if not is_elemental(relic):
		return 0.0
	return float(refine_level(relic)) / 100.0


## Elemental attack proc specification: +50% of triggering hit as magic damage,
## plus a 2 s elemental mark on the target for paraelemental combos.
static func attack_proc_spec(relic: Dictionary) -> Dictionary:
	if not is_elemental(relic):
		return {}
	var el := relic_element(relic)
	return {
		"element": el,
		"chance": proc_chance(relic),
		"damage_ratio": ATTACK_PROC_RATIO,
		"mark_window": MARK_WINDOW,
		"vfx": el,
	}


## Backward-compatible alias for attack_proc_spec.
static func element_proc_spec(relic: Dictionary) -> Dictionary:
	return attack_proc_spec(relic)


## Elemental heal/buff proc specification: 5 s buff on whoever was healed or
## buffed (and on the attacker when an attack proc triggers). Fire/Water/Earth
## scale at 1%/refine (+20 -> 20%); Air scales at 1.5%/refine (+20 -> 30%) for
## both skill cooldown reduction and movement speed.
static func buff_spec(relic: Dictionary) -> Dictionary:
	if not is_elemental(relic):
		return {}
	var el := relic_element(relic)
	var lvl := refine_level(relic)
	var pct := proc_chance(relic)
	var val := float(lvl) * AIR_BUFF_PER_REFINE if el == "air" else pct
	return {
		"element": el,
		"chance": pct,
		"value": val,
		"duration": BUFF_TIME,
		"status": "eth_" + el,
	}


## D&D paraelemental combo for two different elements landing within 2 s from
## two different players. Opposite pairs (Fire+Water, Air+Earth) and identical
## elements return {}.
static func combo_for(elem_a: String, elem_b: String) -> Dictionary:
	var a := migrate_element(elem_a)
	var b := migrate_element(elem_b)
	if a.is_empty() or b.is_empty() or a == b:
		return {}
	var pair := [a, b]
	pair.sort()
	var key := "%s+%s" % [str(pair[0]), str(pair[1])]
	match key:
		"air+water":
			return {
				"combo": "ice",
				"elements": ["air", "water"],
				"duration": COMBO_TIME,
				"immune": COMBO_IMMUNE,
			}
		"earth+water":
			return {
				"combo": "ooze",
				"elements": ["water", "earth"],
				"duration": COMBO_TIME,
				"immune": COMBO_IMMUNE,
				"slow": OOZE_SLOW,
			}
		"earth+fire":
			return {
				"combo": "magma",
				"elements": ["earth", "fire"],
				"duration": COMBO_TIME,
				"immune": COMBO_IMMUNE,
				"burn_ratio": MAGMA_BURN_RATIO,
				"min_dps": MAGMA_MIN_DPS,
			}
		"air+fire":
			return {
				"combo": "ash",
				"elements": ["fire", "air"],
				"duration": COMBO_TIME,
				"immune": COMBO_IMMUNE,
			}
	return {}


## Bosses suffer half the combo duration.
static func combo_duration(base_duration: float, is_boss: bool) -> float:
	return base_duration * 0.5 if is_boss else base_duration
