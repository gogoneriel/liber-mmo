class_name CloneRules
extends RefCounted
## Pure static rules for Assassin Shadow Clones: 50% damage, 50% skill & debuff
## potency/duration scaling, non-recursive skill mirroring, and flanking layout.
## No scene tree, no state.

const DEFAULT_RATIO := 0.50
const CLONE_ID_BASE := 1950000001
const ENGAGE_RANGE := 14.0

const DURATION_FIELDS := [
	"stun", "slow_time", "blind", "root", "silence", "dot_time",
	"vulnerability_time", "polymorph", "sleep", "shrink", "stealth_exit_stun",
	"buff_time", "absorb_time", "hot_time", "regen_time", "leech_time",
	"aegis_time", "skill_ward_time", "mana_shield_time", "pulse_time",
	"sanctuary_time", "provoke", "guardian",
]

const MAGNITUDE_FIELDS := [
	"slow", "dot", "vulnerability", "haste", "crit_chance", "damage_bonus",
	"absorb", "hot", "regen", "leech", "aegis", "pulse", "sanctuary_hp",
	"sanctuary_mp", "evasion",
]


## Shadow Clones mirror combat, mobility, stealth, and self-buff skills,
## never another Shadow Clones summon (prevents infinite recursion).
static func should_mirror_skill(skill_key: String) -> bool:
	if skill_key.is_empty():
		return false
	return skill_key != "shadow_clones"


static func scale_damage(amount: int, ratio: float = DEFAULT_RATIO) -> int:
	if amount <= 0:
		return 0
	return maxi(1, int(round(float(amount) * clampf(ratio, 0.05, 1.0))))


## Produce a clone-scaled copy of a skill dictionary. Damage, debuff durations,
## and debuff/buff magnitudes scale by `ratio` (0.50). Vanish stealth window
## stays matched to the owner so clones vanish cleanly alongside the user.
static func scale_skill(skill: Dictionary, ratio: float = DEFAULT_RATIO) -> Dictionary:
	var r := clampf(ratio, 0.05, 1.0)
	var out: Dictionary = skill.duplicate(true)
	out["from_clone"] = true
	out["clone_ratio"] = r
	for vec_field in ["damage", "blast_damage", "heal"]:
		if out.has(vec_field) and out[vec_field] is Vector2i:
			var bounds: Vector2i = out[vec_field]
			out[vec_field] = Vector2i(scale_damage(bounds.x, r), scale_damage(bounds.y, r))
	for dur_field in DURATION_FIELDS:
		if out.has(dur_field):
			out[dur_field] = maxf(0.1, float(out[dur_field]) * r)
	for mag_field in MAGNITUDE_FIELDS:
		if out.has(mag_field):
			var raw: Variant = out[mag_field]
			if typeof(raw) == TYPE_INT:
				out[mag_field] = maxi(1, int(round(float(raw) * r)))
			else:
				out[mag_field] = float(raw) * r
	if out.has("blind"):
		out["blind_chance"] = r
	if out.has("crit_mult"):
		# Keep crit multiplier meaningful above 1.0 while trimming excess bonus.
		var cm := float(out["crit_mult"])
		out["crit_mult"] = 1.0 + maxf(0.0, cm - 1.0) * r
	return out


## Flanking offsets around the Assassin (local X = right, local Z = forward).
static func formation_offsets(count: int) -> Array[Vector2]:
	var base: Array[Vector2] = [
		Vector2(1.45, 0.45),
		Vector2(-1.45, 0.45),
		Vector2(0.0, -1.55),
	]
	var out: Array[Vector2] = []
	for i in mini(count, base.size()):
		out.append(base[i])
	return out


## Slight angular spread when multiple clones Shadow Blink behind one target.
static func blink_angle_offset(index: int, total: int) -> float:
	if total <= 1:
		return 0.55
	var step := 1.05
	var center := float(total - 1) * 0.5
	var delta := (float(index) - center) * step
	if absf(delta) < 0.25:
		delta = 0.65 if index % 2 == 0 else -0.65
	return delta
