extends RefCounted
## Potion percents, the shared drink gate, and shortcut assignment.


static func _state(hp: int, max_hp: int, mp: int, max_mp: int, alive := true) -> Dictionary:
	return {"hp": hp, "max_hp": max_hp, "mp": mp, "max_mp": max_mp, "alive": alive}


static func run() -> Dictionary:
	var failures: Array[String] = []

	if PotionRules.COOLDOWN != 5.0 or PotionRules.SHORTCUTS != 4 or PotionRules.ORDER.size() != 6:
		failures.append("the shop is not six potions on four shortcuts with a 5 s cooldown")

	for id in ["hp5", "hp20", "hp30"]:
		var row := PotionRules.sku(id)
		if str(row.get("kind", "")) != "hp":
			failures.append("%s is not an HP potion" % id)
	for id in ["mp5", "mp20", "mp30"]:
		var row := PotionRules.sku(id)
		if str(row.get("kind", "")) != "mp":
			failures.append("%s is not an MP potion" % id)
	if int(PotionRules.sku("hp5")["pct"]) != 5 or int(PotionRules.sku("hp20")["pct"]) != 20 or int(PotionRules.sku("hp30")["pct"]) != 30:
		failures.append("HP potions are not 5, 20, and 30 percent")
	if int(PotionRules.sku("mp5")["price"]) != 4 or int(PotionRules.sku("mp20")["price"]) != 12 or int(PotionRules.sku("mp30")["price"]) != 22:
		failures.append("potion prices are not 4, 12, and 22")
	if PotionRules.known("hp5") and not PotionRules.known("gold"):
		pass
	else:
		failures.append("an unknown sku is treated as a potion")

	var hurt := _state(50, 100, 10, 80)
	if PotionRules.amount_for(hurt, "hp20") != 20 or PotionRules.amount_for(hurt, "mp5") != 4:
		failures.append("the restore is not a percent of the drinker's own max")
	if PotionRules.amount_for(hurt, "nope") != 0:
		failures.append("an unknown sku restores points")

	var healed := _state(50, 100, 10, 80)
	if PotionRules.restore(healed, "hp5") != 5 or int(healed["hp"]) != 55:
		failures.append("a 5 percent HP potion does not add 5 of 100")
	var almost := _state(97, 100, 10, 80)
	if PotionRules.restore(almost, "hp30") != 3 or int(almost["hp"]) != 100:
		failures.append("a potion does not stop at full HP")
	var full := _state(100, 100, 80, 80)
	if PotionRules.restore(full, "hp5") != 0 or PotionRules.restore(full, "mp5") != 0:
		failures.append("a full bar still drinks")
	var dead := _state(0, 100, 0, 80, false)
	if PotionRules.restore(dead, "hp30") != 0:
		failures.append("a dead pawn drinks")

	if PotionRules.can_drink(hurt, "hp5", 3.0, 0.0) != "":
		failures.append("a hurt pawn cannot drink when the cooldown is over")
	if PotionRules.can_drink(hurt, "hp5", 4.0, 6.0) != "cooldown":
		failures.append("the shared cooldown does not refuse a drink")
	if PotionRules.can_drink(full, "hp5", 10.0, 0.0) != "full" or PotionRules.can_drink(full, "mp30", 10.0, 0.0) != "full":
		failures.append("a full bar is not refused before the potion is spent")
	if PotionRules.can_drink(dead, "hp5", 10.0, 0.0) != "empty":
		failures.append("a dead pawn is not refused as empty")
	if PotionRules.can_drink(hurt, "nope", 10.0, 0.0) != "empty":
		failures.append("an unknown sku is drinkable")

	var slots := PotionRules.empty_slots()
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("the first buy does not take the first shortcut")
	slots[0] = "hp5"
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("buying a slotted potion looks for a new key")
	if PotionRules.auto_slot(slots, "mp20") != 1:
		failures.append("the next sku does not take the next free key")
	slots[1] = "mp20"
	slots[2] = "hp30"
	slots[3] = "mp5"
	if PotionRules.auto_slot(slots, "mp30") != -1:
		failures.append("a fifth sku still finds a shortcut")

	return {"pass": failures.is_empty(), "failures": failures}
