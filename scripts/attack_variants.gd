class_name AttackVariants
extends RefCounted
## Cosmetic Golpe cycle. Weapon classes step through three strike clips.
## Mages step through three staff casts: thrust, raised orb, overhead lance.
## Damage, range and cooldown do not change with the index.

const CYCLING := ["paladin", "warrior", "assassin", "archer", "white_mage", "black_mage"]
const MELEE_LUNGE := ["paladin", "warrior", "assassin"]
const COUNT := 3
const LUNGE_DIST := 0.35


static func cycles(class_code: String) -> bool:
	return class_code in CYCLING


static func lunges(class_code: String) -> bool:
	return class_code in MELEE_LUNGE


## `swings_before` is how many Golpes this pawn has already accepted.
## The next one is 0, then 1, then 2, then 0 again. A class that does not
## cycle stays on 0.
static func variant_for_swing(class_code: String, swings_before: int) -> int:
	if not cycles(class_code):
		return 0
	return posmod(maxi(0, swings_before), COUNT)


## Parallel flags for one swing's hit list, in the same order as the ids.
## A hit bleeds only when it actually dealt damage.
static func hit_flags(results: Array) -> Dictionary:
	var bleeds: Array[bool] = []
	var crits: Array[bool] = []
	var killeds: Array[bool] = []
	for entry in results:
		var result: Dictionary = entry if entry is Dictionary else {}
		var dealt := int(result.get("dealt", 0)) >= 1
		bleeds.append(dealt)
		crits.append(dealt and bool(result.get("crit", false)))
		killeds.append(bool(result.get("killed", false)))
	return {"bleeds": bleeds, "crits": crits, "killeds": killeds}
