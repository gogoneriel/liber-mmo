extends RefCounted
## Unit tests for ItemRules: catalog, sanitizing, equip/unequip, prices.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if ItemRules.EQUIP_SLOTS.size() < 5:
		failures.append("expected weapon/armor/helm/boots/accessory equip slots")
	for gear_id in ItemRules.GEAR_CATALOG.keys():
		var spec: Dictionary = ItemRules.GEAR_CATALOG[gear_id]
		if not ItemRules.EQUIP_SLOTS.has(str(spec.get("slot", ""))):
			failures.append("gear %s has an unknown slot" % gear_id)
		if int(spec.get("buy_gold", 0)) < 0:
			failures.append("gear %s has a negative price" % gear_id)

	var sword := ItemRules.make_item("iron_blade", "rare")
	if sword.is_empty() or ItemRules.normalize_rarity(str(sword["rarity"])) != "rare":
		failures.append("make_item should keep a valid rarity")
	if not ItemRules.make_item("not_a_real_item").is_empty():
		failures.append("unknown item ids must not produce items")
	if ItemRules.normalize_rarity("legendary_hax") != "common":
		failures.append("unknown rarity must normalize to common")

	# Rarity scales stats up.
	var common_stats := ItemRules.item_stats(ItemRules.make_item("iron_blade", "common"))
	var epic_stats := ItemRules.item_stats(ItemRules.make_item("iron_blade", "epic"))
	if int(epic_stats.get("atk", 0)) <= int(common_stats.get("atk", 0)):
		failures.append("epic gear must out-stat common gear")

	# Sanitizing drops garbage and respects the bag cap.
	var junk: Array = []
	for i in ItemRules.MAX_BAG_ITEMS + 10:
		junk.append(ItemRules.make_item("iron_blade", "common", "u%d" % i))
	junk.append({"id": "nope"})
	junk.append(5)
	var bag := ItemRules.sanitize_inventory(junk)
	if bag.size() != ItemRules.MAX_BAG_ITEMS:
		failures.append("inventory must clamp to MAX_BAG_ITEMS (%d)" % bag.size())
	var mats := ItemRules.sanitize_materials({"crypt_stone": 99999, "fake_mat": 5, "obsidian_shard": -3})
	if mats.has("fake_mat") or mats.has("obsidian_shard"):
		failures.append("unknown or non-positive materials must be dropped")
	if mats.has("crypt_stone") and int(mats["crypt_stone"]) > ItemRules.MAX_MATERIAL_STACK:
		failures.append("material stacks must clamp to MAX_MATERIAL_STACK")

	# Equip rules: class and level gates, swapping back into the bag.
	var eq := ItemRules.empty_equipment()
	var inv: Array = [ItemRules.make_item("iron_blade", "common", "w1"), ItemRules.make_item("shadow_fang", "common", "w2")]
	var wrong := ItemRules.equip_from_bag(eq, inv, 1, "paladin", 10)
	if bool(wrong["ok"]) or str(wrong["reason"]) != "wrong_class":
		failures.append("assassin dagger must not equip on a paladin")
	var ok1 := ItemRules.equip_from_bag(eq, inv, 0, "paladin", 1)
	if not bool(ok1["ok"]) or (ok1["inventory"] as Array).size() != 1:
		failures.append("paladin should equip the iron blade and free the bag slot")
	var eq2: Dictionary = ok1["equipment"]
	var swap_inv: Array = [ItemRules.make_item("iron_blade", "epic", "w3")]
	var ok2 := ItemRules.equip_from_bag(eq2, swap_inv, 0, "paladin", 1)
	if not bool(ok2["ok"]) or (ok2["inventory"] as Array).size() != 1:
		failures.append("equipping over an occupied slot must swap the old item into the bag")
	var un := ItemRules.unequip_to_bag(ok2["equipment"], ok2["inventory"], "weapon")
	if not bool(un["ok"]) or (un["inventory"] as Array).size() != 2:
		failures.append("unequip must move the item into the bag")
	var full: Array = []
	for i in ItemRules.MAX_BAG_ITEMS:
		full.append(ItemRules.make_item("iron_blade", "common", "f%d" % i))
	var blocked := ItemRules.unequip_to_bag(ok2["equipment"], full, "weapon")
	if bool(blocked["ok"]) or str(blocked["reason"]) != "bag_full":
		failures.append("unequip into a full bag must fail with bag_full")
	var lvl_gate := ItemRules.can_equip(ItemRules.make_item("iron_blade", "common"), "paladin", 0)
	if lvl_gate.get("ok", true) == true and int(ItemRules.item_spec(ItemRules.make_item("iron_blade"))["req_level"]) > 0:
		failures.append("level 0 must fail the level gate")

	# Economy: selling never pays more than buying.
	var it := ItemRules.make_item("iron_blade", "rare", "e1")
	if ItemRules.sell_price(it) >= ItemRules.buy_price("iron_blade", "rare"):
		failures.append("sell price must stay below buy price")
	if ItemRules.sell_price(it) < 1:
		failures.append("sell price must be at least 1 gold")

	var total := ItemRules.total_equipment_stats({"weapon": it})
	if int(total.get("atk", 0)) <= 0:
		failures.append("total_equipment_stats must add weapon atk")

	return {"pass": failures.is_empty(), "failures": failures}
