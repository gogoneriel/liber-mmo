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
		if not (l.get("items", []) as Array).is_empty():
			failures.append("Phase 1 has no RPG gear drops")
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

	# Hunting-zone ETH Piece curve: Meadow 2-8%, Ruins 10-25%, Abyss 30-60%.
	var bands := {"hunt_meadow": [2, 8, 1, 10], "hunt_ruins": [10, 25, 11, 20], "hunt_abyss": [30, 60, 21, 30]}
	for zid in bands.keys():
		var b: Array = bands[zid]
		if LootRules.zone_shard_percent(zid, int(b[2])) != int(b[0]) or LootRules.zone_shard_percent(zid, int(b[3])) != int(b[1]):
			failures.append("%s shard curve must run %d-%d%%" % [zid, int(b[0]), int(b[1])])
		if LootRules.zone_shard_percent(zid, 99) != int(b[1]) or LootRules.zone_shard_percent(zid, 0) != int(b[0]):
			failures.append("%s shard curve must clamp at both ends" % zid)
	if LootRules.zone_shard_percent("castle", 5) != -1:
		failures.append("zones without a curve keep the legacy rule")
	var hits := 0
	for i in 2000:
		rng.seed = 90000 + i
		hits += int(LootRules.roll_mob_loot("crypt_brute", 1, false, rng, "z", "hunt_meadow")["eth_shards"])
	if hits < 10 or hits > 70:
		failures.append("Meadow shard rate must sit near 2%% (got %d/2000)" % hits)
	for i in 40:
		rng.seed = 70000 + i
		var boss_shards := int(LootRules.roll_mob_loot("floor_warden", 10, true, rng, "b", "hunt_meadow")["eth_shards"])
		if boss_shards < 1 or boss_shards > 3:
			failures.append("hunting-zone boss drops 1-3 shards, got %d" % boss_shards)
	# Party loot: gold is split exactly, items go to one random eligible member.
	var shares := LootRules.split_gold(10, 3)
	if shares != [4, 3, 3] or LootRules.split_gold(0, 2) != [0, 0] or not LootRules.split_gold(5, 0).is_empty():
		failures.append("split_gold must add up and give the leftover to the first members: %s" % str(shares))
	var hitters := {11: true, 12: true, 13: true, 14: true}
	var party := [11, 12, 13]
	var positions := {
		11: Vector3(0, 0, 0),
		12: Vector3(10, 0, 0),
		13: Vector3(50, 0, 0),
		14: Vector3(5, 0, 0),
	}
	var eligible := LootRules.eligible_share_members(hitters, party, positions, Vector3.ZERO)
	if eligible != [11, 12]:
		failures.append("eligible share must keep party hitters within 40 m: %s" % str(eligible))
	var no_hit := LootRules.eligible_share_members({11: true}, [11, 12], positions, Vector3.ZERO)
	if no_hit != [11]:
		failures.append("a party member who did not hit must stay out: %s" % str(no_hit))
	var solo := LootRules.eligible_share_members({11: true}, [11], positions, Vector3.ZERO)
	if solo != [11]:
		failures.append("a solo hitter in range must stay eligible: %s" % str(solo))
	rng.seed = 42
	var seen := {}
	for i in 40:
		var owner := LootRules.random_owner(eligible, rng)
		if owner != 11 and owner != 12:
			failures.append("random owner must stay inside the eligible set: %d" % owner)
			break
		seen[owner] = true
	if seen.size() < 2:
		failures.append("random owner must be able to pick either eligible member")
	if LootRules.random_owner([], rng) != 0:
		failures.append("random owner of an empty list must be 0")
	return {"pass": failures.is_empty(), "failures": failures}
