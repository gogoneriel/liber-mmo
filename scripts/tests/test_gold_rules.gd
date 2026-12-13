extends RefCounted
## Ouro amounts. A floor of three enemies, one boss, and the clear stays
## scarce enough that the first floor buys a few small potions, not a stack.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if GoldRules.ENEMY_GOLD != 1 or GoldRules.BOSS_GOLD != 3:
		failures.append("a kill does not pay 1 for an enemy and 3 for a boss")
	if GoldRules.kill_gold(false) != 1 or GoldRules.kill_gold(true) != 3:
		failures.append("kill_gold does not follow the boss flag")

	if GoldRules.clear_gold(1) != 3 or GoldRules.clear_gold(2) != 4 or GoldRules.clear_gold(5) != 6 or GoldRules.clear_gold(9) != 9:
		failures.append("the clear bonus is not 3 plus 25% of that per floor")
	if GoldRules.kill_gold(false, 5) != 2 or GoldRules.kill_gold(true, 5) != 6 or GoldRules.kill_gold(false, 3) != 2:
		failures.append("tower kill gold does not follow the floor factor")
	if GoldRules.clear_gold(0) != 3:
		failures.append("a floor below 1 does not pay the floor 1 clear")

	var floor1 := GoldRules.kill_gold(false) * 3 + GoldRules.kill_gold(true) + GoldRules.clear_gold(1)
	if floor1 != 9:
		failures.append("floor 1 does not net 9 gold")

	if GoldRules.winner(7) != 7 or GoldRules.winner(0) != 0 or GoldRules.winner(-1) != 0:
		failures.append("gold does not go only to a real last hitter")

	if GoldRules.bundle_price(4, 1) != 4 or GoldRules.bundle_price(22, 1) != 22:
		failures.append("a single potion is not the unit price")
	if GoldRules.bundle_price(4, 5) != 18 or GoldRules.bundle_price(12, 5) != 54 or GoldRules.bundle_price(22, 5) != 99:
		failures.append("a pack of 5 does not keep 90 percent, rounded up")
	if GoldRules.bundle_price(4, 10) != 32 or GoldRules.bundle_price(22, 10) != 176:
		failures.append("a pack of 10 does not keep 80 percent")
	if GoldRules.bundle_price(22, 3) != 66:
		failures.append("an unlisted pack size is not full price")
	if GoldRules.bundle_price(0, 5) != 0 or GoldRules.bundle_price(4, 0) != 0:
		failures.append("a free or empty bundle still costs gold")

	return {"pass": failures.is_empty(), "failures": failures}
