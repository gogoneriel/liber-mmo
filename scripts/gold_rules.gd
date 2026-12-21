class_name GoldRules
extends RefCounted
## In-game Ouro. Not SLETH, not LETH, no token amount. War-field mobs pay
## the last hitter. Tower and hunt kills split gold among eligible party
## members. A cleared tower floor pays a bonus, and the shop sells bundles
## cheaper the larger they are. No scene tree, no state.


const ENEMY_GOLD := 1
const BOSS_GOLD := 3
const CLEAR_BASE := 2
const CLEAR_PER_FLOOR := 1
## Bundle sizes the shop offers, and the fraction kept of the unit price.
const BUNDLE_COUNTS := [1, 5, 10]
const BUNDLE_KEEP := {1: 1.0, 5: 0.9, 10: 0.8}


## Modest Ascension gold bonus per completed 20-floor cycle (1.0 on floors 1..20).
static func _cycle_gold_mult(floor: int) -> float:
	var loop := int((maxi(floor, 1) - 1) / TowerData.ASCENSION_START_FLOOR)
	return 1.0 + 0.20 * float(loop)


## Tower floors pay `floor_factor` times the floor 1 gold; the war field is floor 1.
static func kill_gold(boss: bool, floor: int = 1) -> int:
	var base := BOSS_GOLD if boss else ENEMY_GOLD
	return maxi(1, int(round(float(base) * TowerData.floor_factor(floor) * _cycle_gold_mult(floor))))


## Floor 1 pays 3, and each later floor adds 25% of that (plus cycle bonus past floor 20).
static func clear_gold(floor: int) -> int:
	return int(round(float(CLEAR_BASE + CLEAR_PER_FLOOR) * TowerData.floor_factor(floor) * _cycle_gold_mult(floor)))


## The last person who hit the mob. Zero means nobody, so the drop is lost.
static func winner(last_hitter_id: int) -> int:
	return last_hitter_id if last_hitter_id > 0 else 0


## x1 is the unit price, x5 keeps 90%, x10 keeps 80%. Rounded up so a
## discount never rounds a potion down to free.
static func bundle_price(unit: int, count: int) -> int:
	if unit <= 0 or count <= 0:
		return 0
	var keep := float(BUNDLE_KEEP.get(count, 1.0))
	return int(ceil(float(unit) * float(count) * keep))
