extends RefCounted
## Unit tests for LootRules: deterministic mob loot rolls and ground-drop pickup rules.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345

	var loot_a := LootRules.roll_mob_loot("crypt_brute", 3, false, rng, "t")
	rng.seed = 12345
	var loot_b := LootRules.roll_mob_loot("crypt_brute", 3, false, rng, "t")
	if loot_a != loot_b:
		failures.append("same seed must give the same loot")
	if int(loot_a.get("gold", 0)) <= 0:
		failures.append("every mob must drop gold")

	# Bosses always pay more and always drop shards.
	rng.seed = 99
	var boss := LootRules.roll_mob_loot("floor_warden", 10, true, rng, "b")
	rng.seed = 99
	var grunt := LootRules.roll_mob_loot("floor_warden", 10, false, rng, "g")
	if int(boss["gold"]) <= int(grunt["gold"]):
		failures.append("boss gold must exceed regular gold")
	if int(boss.get("eth_shards", 0)) < 2:
		failures.append("bosses must drop at least 2 ETH shards")

	# Tiers follow mob level.
	if LootRules.tier_for_level(2) != 1 or LootRules.tier_for_level(8) != 2 or LootRules.tier_for_level(16) != 3 or LootRules.tier_for_level(30) != 4:
		failures.append("tier_for_level thresholds are wrong")

	# Every drop item/material is valid (no phantom ids).
	for i in 60:
		rng.seed = 5000 + i
		var l := LootRules.roll_mob_loot("tower_eye", 30, i % 3 == 0, rng, "x%d" % i)
		for item in (l.get("items", []) as Array):
			if ItemRules.sanitize_item(item).is_empty():
				failures.append("rolled item failed sanitize: %s" % str(item))
		for mid in (l.get("materials", {}) as Dictionary).keys():
			if not ItemRules.known_material(str(mid)):
				failures.append("rolled unknown material %s" % str(mid))

	# Pickup rules.
	var drop := LootRules.create_ground_drop(7, "hunt_meadow", Vector3(5.0, -200.0, 5.0), 11, {"gold": 10, "items": [], "materials": {}, "potions": {}, "eth_shards": 0}, 100.0)
	var near := Vector3(5.5, -199.0, 5.5)
	if not bool(LootRules.can_pickup(drop, 11, near, "hunt_meadow", 101.0)["ok"]):
		failures.append("owner next to a drop must be able to pick it up")
	if str(LootRules.can_pickup(drop, 12, near, "hunt_meadow", 101.0)["reason"]) != "owner_locked":
		failures.append("others are locked out during the owner window")
	if not bool(LootRules.can_pickup(drop, 12, near, "hunt_meadow", 100.0 + LootRules.OWNER_LOCK_SECONDS + 1.0)["ok"]):
		failures.append("others may loot once the owner lock ends")
	if str(LootRules.can_pickup(drop, 11, Vector3(40.0, -199.0, 40.0), "hunt_meadow", 101.0)["reason"]) != "too_far":
		failures.append("pickup must respect PICKUP_REACH")
	if str(LootRules.can_pickup(drop, 11, near, "castle", 101.0)["reason"]) != "wrong_zone":
		failures.append("pickup must stay inside the drop's zone")
	if str(LootRules.can_pickup(drop, 11, near, "hunt_meadow", 100.0 + LootRules.DESPAWN_SECONDS + 1.0)["reason"]) != "expired":
		failures.append("expired drops cannot be picked up")

	return {"pass": failures.is_empty(), "failures": failures}
