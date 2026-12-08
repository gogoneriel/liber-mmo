class_name GoldRules
extends RefCounted
## In-game Ouro. Not SLETH, not LETH, no token amount. Mobs pay the last
## hitter, a cleared tower floor pays a bonus, and the shop sells bundles
## cheaper the larger they are. No scene tree, no state.


const ENEMY_GOLD := 3
const BOSS_GOLD := 9
const CLEAR_BASE := 6
const CLEAR_PER_FLOOR := 2
## Bundle sizes the shop offers, and the fraction kept of the unit price.
const BUNDLE_COUNTS := [1, 5, 10]
const BUNDLE_KEEP := {1: 1.0, 5: 0.9, 10: 0.8}


static func kill_gold(boss: bool) -> int:
	return BOSS_GOLD if boss else ENEMY_GOLD


## Floor 1 pays 8, and each later floor adds 2.
static func clear_gold(floor: int) -> int:
	return CLEAR_BASE + CLEAR_PER_FLOOR * maxi(floor, 1)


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
