class_name ProgressionRules
extends RefCounted
## Pure static rules for unified MMORPG character progression (Level 1..99):
## curved XP table, mob level-delta XP scaling, class-tailored automatic growth,
## allocatable stat points (VIT, STR, INT, AGI — 3 per level), derived combat
## stat formulas, and level-gated Skill Evolution unlocks.
## No scene tree, no disk I/O, no network.

const MAX_LEVEL := 99
const STAT_POINTS_PER_LEVEL := 3
const STAT_KEYS := ["vit", "str", "int", "agi"]
const EVOLUTION_UNLOCK_LEVELS := [5, 10, 15, 20, 25, 30]
const MAX_DEF_REDUCTION := 0.55
const DEF_K := 120.0

## Automatic per-level growth above Lv 1 per class.
const CLASS_GROWTH := {
	"paladin":    {"hp": 11, "mp": 5,  "atk": 1.6, "def": 1.4, "primary": "str"},
	"warrior":    {"hp": 14, "mp": 4,  "atk": 2.0, "def": 1.2, "primary": "str"},
	"assassin":   {"hp": 9,  "mp": 6,  "atk": 2.2, "def": 0.9, "primary": "agi"},
	"archer":     {"hp": 9,  "mp": 6,  "atk": 2.1, "def": 0.9, "primary": "agi"},
	"white_mage": {"hp": 8,  "mp": 12, "atk": 1.8, "def": 0.8, "primary": "int"},
	"black_mage": {"hp": 8,  "mp": 14, "atk": 2.3, "def": 0.7, "primary": "int"},
}


static func default_stats() -> Dictionary:
	return {"vit": 0, "str": 0, "int": 0, "agi": 0}


static func sanitize_stats(raw: Variant) -> Dictionary:
	var out := default_stats()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for k in STAT_KEYS:
		out[k] = clampi(int(d.get(k, 0)), 0, 999)
	return out


## XP needed to advance from `level` to `level + 1`.
## Smooth RPG curve: Lv 1 -> 60, Lv 5 -> 160, Lv 10 -> 390, Lv 20 -> 1180, Lv 30 -> 2400.
static func exp_for_next(level: int) -> int:
	var lv := clampi(level, 1, MAX_LEVEL)
	if lv >= MAX_LEVEL:
		return 0
	return int(round(50.0 + float(lv - 1) * 20.0 + float(lv - 1) * float(lv - 1) * 2.1))


## Total cumulative XP needed to reach `level` with `exp_in_level` banked.
static func cumulative_exp(level: int, exp_in_level: int) -> int:
	var lv := clampi(level, 1, MAX_LEVEL)
	var total := 0
	for n in range(1, lv):
		total += exp_for_next(n)
	return total + maxi(0, exp_in_level)


## Apply gained XP to (level, exp, stat_points), returning updated values and
## number of levels gained.
static func apply_exp(level: int, exp: int, stat_points: int, gained: int) -> Dictionary:
	var lv := clampi(level, 1, MAX_LEVEL)
	var xp := maxi(0, exp) + maxi(0, gained)
	var pts := maxi(0, stat_points)
	var gained_levels := 0
	while lv < MAX_LEVEL:
		var need := exp_for_next(lv)
		if need <= 0 or xp < need:
			break
		xp -= need
		lv += 1
		pts += STAT_POINTS_PER_LEVEL
		gained_levels += 1
	if lv >= MAX_LEVEL:
		xp = 0
	return {
		"level": lv,
		"exp": xp,
		"stat_points": pts,
		"leveled": gained_levels > 0,
		"levels_gained": gained_levels,
	}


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


## Allocate one or more unspent stat points into VIT / STR / INT / AGI.
static func allocate_stat(stats: Dictionary, stat_points: int, stat_key: String, amount: int = 1) -> Dictionary:
	var clean := sanitize_stats(stats)
	var pts := maxi(0, stat_points)
	var key := stat_key.strip_edges().to_lower()
	var qty := maxi(1, amount)
	if not STAT_KEYS.has(key):
		return {"ok": false, "reason": "invalid_stat", "stats": clean, "stat_points": pts}
	if pts < qty:
		return {"ok": false, "reason": "no_points", "stats": clean, "stat_points": pts}
	clean[key] = int(clean[key]) + qty
	pts -= qty
	return {"ok": true, "reason": "", "stats": clean, "stat_points": pts}


## Reset allocated stat points back into the unspent pool (for respec at Castle Hub).
static func reset_stats(level: int) -> Dictionary:
	var lv := clampi(level, 1, MAX_LEVEL)
	return {
		"stats": default_stats(),
		"stat_points": maxi(0, (lv - 1) * STAT_POINTS_PER_LEVEL),
	}


## Number of skill evolutions allowed to be active at `level`.
## Level 1..4: 0 (or legacy free preview in non-mmorpg); Lv 5: 1 ... Lv 30+: 6.
static func unlocked_evolution_slots(level: int) -> int:
	var lv := clampi(level, 1, MAX_LEVEL)
	var count := 0
	for req in EVOLUTION_UNLOCK_LEVELS:
		if lv >= int(req):
			count += 1
	return count


## Next level that unlocks an additional evolution slot, or 0 if all 6 are unlocked.
static func next_evolution_unlock_level(level: int) -> int:
	var lv := clampi(level, 1, MAX_LEVEL)
	for req in EVOLUTION_UNLOCK_LEVELS:
		if lv < int(req):
			return int(req)
	return 0


## Enforce evolution slot count cap based on character level.
static func clamp_evolutions_for_level(class_code: String, evo_str: String, level: int) -> String:
	var clean := SkillData.sanitize_evolutions(class_code, evo_str)
	var cap := unlocked_evolution_slots(level)
	if cap >= 6 or clean.is_empty():
		return clean
	if cap <= 0:
		return ""
	var parts := clean.split(",", false)
	if parts.size() <= cap:
		return clean
	var kept: PackedStringArray = PackedStringArray()
	for i in cap:
		kept.append(parts[i])
	return ",".join(kept)


## Compute full derived RPG character stats combining:
##   Class base + Level auto-growth + Allocated VIT/STR/INT/AGI + Equipment.
## Note: ETH Relic multipliers still stack cleanly on top via EthRelicRules.
static func compute_derived_stats(
	class_code: String,
	level: int,
	stats: Dictionary,
	equipment: Dictionary
) -> Dictionary:
	var cls := SkillData.normalize_class(class_code)
	var lv := clampi(level, 1, MAX_LEVEL)
	var lv_bonus := maxi(0, lv - 1)
	var g: Dictionary = CLASS_GROWTH.get(cls, CLASS_GROWTH["paladin"])
	var st := sanitize_stats(stats)
	var eq := ItemRules.total_equipment_stats(equipment)

	var vit := int(st["vit"])
	var str_v := int(st["str"])
	var int_v := int(st["int"])
	var agi := int(st["agi"])

	var max_hp := ClassData.max_hp(cls) + lv_bonus * int(g["hp"]) + vit * 12 + int(eq["hp"])
	var max_mp := ClassData.max_mp(cls) + lv_bonus * int(g["mp"]) + int_v * 8 + int(eq["mp"])

	var primary := str(g.get("primary", "str"))
	var stat_atk := 0.0
	match primary:
		"str":
			stat_atk = float(str_v) * 1.5 + float(agi) * 0.4
		"agi":
			stat_atk = float(agi) * 1.5 + float(str_v) * 0.4
		"int":
			stat_atk = float(int_v) * 1.6
	var atk_bonus := int(round(float(lv_bonus) * float(g["atk"]) + stat_atk)) + int(eq["atk"])
	var def_total := int(round(float(lv_bonus) * float(g["def"]) + float(vit) * 0.8 + float(agi) * 0.6)) + int(eq["def"])
	var crit_bonus := minf(0.45, float(agi) * 0.005 + float(eq["crit"]))

	return {
		"level": lv,
		"max_hp": maxi(1, max_hp),
		"max_mp": maxi(1, max_mp),
		"atk_bonus": maxi(0, atk_bonus),
		"def": maxi(0, def_total),
		"crit_bonus": crit_bonus,
		"damage_mult": 1.0 + float(atk_bonus) * 0.015,
	}


## Apply RPG defense mitigation to incoming damage (always leaves >= 1 damage).
static func apply_defense(raw_damage: int, def_value: int) -> int:
	if raw_damage <= 0:
		return 0
	var d := maxf(0.0, float(def_value))
	var reduction := minf(MAX_DEF_REDUCTION, d / (d + DEF_K))
	return maxi(1, int(round(float(raw_damage) * (1.0 - reduction))))
