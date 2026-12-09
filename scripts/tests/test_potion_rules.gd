extends RefCounted
## Full 6-tier Alquimista potion catalog (HP/MP 5%, 20%, 30%), shared 5 s
## cooldown gate, capping at max HP/MP, and 4-key shortcut assignment.


static func _state(hp: int, max_hp: int, mp: int, max_mp: int, alive := true) -> Dictionary:
	return {"hp": hp, "max_hp": max_hp, "mp": mp, "max_mp": max_mp, "alive": alive}


static func run() -> Dictionary:
	var failures: Array[String] = []

	if PotionRules.COOLDOWN != 5.0 or PotionRules.SHORTCUTS != 4 or PotionRules.ORDER.size() != 6:
		failures.append("the shop is not 6 potion tiers on four shortcuts with a 5 s cooldown")

	var expected := {
		"hp5": ["hp", 5, 4, 1],
		"hp20": ["hp", 20, 12, 2],
		"hp30": ["hp", 30, 22, 3],
		"mp5": ["mp", 5, 4, 1],
		"mp20": ["mp", 20, 12, 2],
		"mp30": ["mp", 30, 22, 3],
	}
	for id in expected:
		if not PotionRules.known(id):
			failures.append("expected sku %s is missing" % id)
			continue
		var row := PotionRules.sku(id)
		var spec: Array = expected[id]
		if str(row.get("kind", "")) != str(spec[0]) or int(row.get("pct", 0)) != int(spec[1]) \
				or int(row.get("price", 0)) != int(spec[2]) or int(row.get("tier", 0)) != int(spec[3]):
			failures.append("sku %s does not match kind/pct/price/tier" % id)
		for lang in Locale.CODES:
			if Locale.line(lang, str(row.get("name_key", ""))).is_empty():
				failures.append("sku %s missing %s label" % [id, lang])

	for bad in ["gold", "hp50", "mp100", ""]:
		if PotionRules.known(bad):
			failures.append("unknown sku %s is treated as a potion" % bad)

	var hurt := _state(50, 100, 10, 80)
	if PotionRules.amount_for(hurt, "hp5") != 5 or PotionRules.amount_for(hurt, "hp20") != 20 or PotionRules.amount_for(hurt, "hp30") != 30:
		failures.append("HP potion percents do not match 5/20/30 of 100")
	if PotionRules.amount_for(hurt, "mp5") != 4 or PotionRules.amount_for(hurt, "mp20") != 16 or PotionRules.amount_for(hurt, "mp30") != 24:
		failures.append("MP potion percents do not match 5/20/30 of 80")

	var healed := _state(50, 100, 10, 80)
	if PotionRules.restore(healed, "hp20") != 20 or int(healed["hp"]) != 70:
		failures.append("hp20 does not add 20 of 100")
	if PotionRules.restore(healed, "mp30") != 24 or int(healed["mp"]) != 34:
		failures.append("mp30 does not add 24 of 80")

	var almost := _state(98, 100, 77, 80)
	if PotionRules.restore(almost, "hp30") != 2 or int(almost["hp"]) != 100:
		failures.append("HP potion does not cap at max HP")
	if PotionRules.restore(almost, "mp20") != 3 or int(almost["mp"]) != 80:
		failures.append("MP potion does not cap at max MP")

	var full := _state(100, 100, 80, 80)
	if PotionRules.restore(full, "hp5") != 0 or PotionRules.restore(full, "mp5") != 0:
		failures.append("a full bar still drinks")
	var dead := _state(0, 100, 0, 80, false)
	if PotionRules.restore(dead, "hp30") != 0 or PotionRules.restore(dead, "mp30") != 0:
		failures.append("a dead pawn drinks")

	if PotionRules.can_drink(hurt, "hp5", 3.0, 0.0) != "" or PotionRules.can_drink(hurt, "mp20", 3.0, 0.0) != "":
		failures.append("a hurt pawn cannot drink when cooldown is over")
	if PotionRules.can_drink(hurt, "mp5", 4.0, 6.0) != "cooldown":
		failures.append("the shared cooldown does not refuse an MP drink")
	if PotionRules.can_drink(full, "hp20", 10.0, 0.0) != "full" or PotionRules.can_drink(full, "mp30", 10.0, 0.0) != "full":
		failures.append("a full bar is not refused before the potion is spent")
	if PotionRules.can_drink(dead, "hp5", 10.0, 0.0) != "empty":
		failures.append("a dead pawn is not refused as empty")
	if PotionRules.can_drink(hurt, "unknown", 10.0, 0.0) != "empty":
		failures.append("an unknown sku is drinkable")

	var slots := PotionRules.empty_slots()
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("the first buy does not take slot 0")
	slots[0] = "hp5"
	if PotionRules.auto_slot(slots, "mp20") != 1:
		failures.append("the second potion kind does not take slot 1")
	if PotionRules.auto_slot(slots, "hp5") != 0:
		failures.append("buying a slotted potion looks for a new key")

	return {"pass": failures.is_empty(), "failures": failures}
