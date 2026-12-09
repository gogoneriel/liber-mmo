extends RefCounted
## Potion percents, the shared drink gate, and shortcut assignment.
## Only the 5% HP vial remains in the shop, keeping its price of 4 Ouro.


static func _state(hp: int, max_hp: int, mp: int, max_mp: int, alive := true) -> Dictionary:
	return {"hp": hp, "max_hp": max_hp, "mp": mp, "max_mp": max_mp, "alive": alive}


static func run() -> Dictionary:
	var failures: Array[String] = []

	if PotionRules.COOLDOWN != 5.0 or PotionRules.SHORTCUTS != 4 or PotionRules.ORDER.size() != 1:
		failures.append("the shop is not one 5% HP potion on four shortcuts with a 5 s cooldown")
	if str(PotionRules.ORDER[0]) != "hp5":
		failures.append("the sole potion sku is not hp5")

	var row := PotionRules.sku("hp5")
	if str(row.get("kind", "")) != "hp" or int(row.get("pct", 0)) != 5 or int(row.get("price", 0)) != 4:
		failures.append("hp5 is not 5 percent HP at price 4")

	for removed in ["hp20", "hp30", "mp5", "mp20", "mp30", "gold"]:
		if PotionRules.known(removed):
			failures.append("removed or unknown sku %s is still treated as a potion" % removed)

	var hurt := _state(50, 100, 10, 80)
	if PotionRules.amount_for(hurt, "hp5") != 5:
		failures.append("hp5 does not restore 5 percent of max HP")
	if PotionRules.amount_for(hurt, "hp20") != 0 or PotionRules.amount_for(hurt, "mp5") != 0:
		failures.append("removed skus still restore points")

	var healed := _state(50, 100, 10, 80)
	if PotionRules.restore(healed, "hp5") != 5 or int(healed["hp"]) != 55:
		failures.append("a 5 percent HP potion does not add 5 of 100")
	var almost := _state(98, 100, 10, 80)
	if PotionRules.restore(almost, "hp5") != 2 or int(almost["hp"]) != 100:
		failures.append("a potion does not stop at full HP")
	var full := _state(100, 100, 80, 80)
	if PotionRules.restore(full, "hp5") != 0:
		failures.append("a full bar still drinks")
	var dead := _state(0, 100, 0, 80, false)
	if PotionRules.restore(dead, "hp5") != 0:
		failures.append("a dead pawn drinks")

	if PotionRules.can_drink(hurt, "hp5", 3.0, 0.0) != "":
		failures.append("a hurt pawn cannot drink when the cooldown is over")
	if PotionRules.can_drink(hurt, "hp5", 4.0, 6.0) != "cooldown":
		failures.append("the shared cooldown does not refuse a drink")
	if PotionRules.can_drink(full, "hp5", 10.0, 0.0) != "full":
		failures.append("a full bar is not refused before the potion is spent")
	if PotionRules.can_drink(dead, "hp5", 10.0, 0.0) != "empty":
		failures.append("a dead pawn is not refused as empty")
	if PotionRules.can_drink(hurt, "hp20", 10.0, 0.0) != "empty":
		failures.append("a removed sku is still drinkable")

	var slots := PotionRules.empty_slots()
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("the first buy does not take the first shortcut")
	slots[0] = "hp5"
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("buying a slotted potion looks for a new key")

	return {"pass": failures.is_empty(), "failures": failures}
