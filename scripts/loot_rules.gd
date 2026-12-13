class_name LootRules
extends RefCounted
## Pure deterministic rules for mob/boss loot generation and ground loot
## drop containers (ownership window, pickup reach, despawn TTL).
## No scene tree, no disk I/O, no network.

const PICKUP_REACH := 3.5
const AUTO_LOOT_REACH := 3.2
const OWNER_LOCK_SECONDS := 25.0
const DESPAWN_SECONDS := 90.0
const MAX_DROPS_PER_ZONE := 80

## Material drops associated with each Ether creature code.
const CREATURE_MATERIAL := {
	"crypt_brute": "crypt_stone",
	"obsidian_stalker": "obsidian_shard",
	"ether_fletcher": "ether_feather",
	"ash_acolyte": "ash_cinder",
	"seal_warden": "sunseal_fragment",
	"lumen_monk": "lumen_essence",
	"floor_warden": "warden_core",
	"tower_eye": "oracle_lens",
}


static func tier_for_level(mob_level: int) -> int:
	if mob_level >= 24:
		return 4
	if mob_level >= 15:
		return 3
	if mob_level >= 7:
		return 2
	return 1


static func roll_rarity(rng: RandomNumberGenerator, is_boss: bool, mob_level: int) -> String:
	var r := rng.randf()
	if is_boss:
		if mob_level >= 24 and r < 0.35:
			return "epic"
		if r < 0.65:
			return "rare"
		return "uncommon"
	if mob_level >= 20 and r < 0.08:
		return "epic"
	if mob_level >= 10 and r < 0.25:
		return "rare"
	if r < 0.55:
		return "uncommon"
	return "common"


## Roll deterministic loot payload for a defeated mob or field/tower boss.
## Returns {"gold": int, "eth_shards": int, "materials": {id: qty}, "items": [item_dict], "potions": {sku: qty}}.
static func roll_mob_loot(
	creature_code: String,
	mob_level: int,
	is_boss: bool,
	rng: RandomNumberGenerator,
	uid_prefix: String = "drop"
) -> Dictionary:
	var lvl := maxi(1, mob_level)
	var gold := int(round((4.0 + float(lvl) * 1.8) * (3.5 if is_boss else 1.0)))
	gold += rng.randi_range(0, maxi(2, int(lvl / 2)))
	var eth_shards := 0
	if is_boss:
		eth_shards = rng.randi_range(2, 4)
	elif rng.randf() < (0.28 + minf(0.22, float(lvl) * 0.008)):
		eth_shards = 1

	var mats := {}
	var mat_id := str(CREATURE_MATERIAL.get(creature_code, "crypt_stone"))
	if is_boss:
		mats[mat_id] = rng.randi_range(2, 3)
	elif rng.randf() < 0.72:
		mats[mat_id] = 1

	var potions := {}
	if is_boss or rng.randf() < 0.22:
		var pot_sku := "hp_small"
		if lvl >= 18:
			pot_sku = "hp_large" if rng.randf() < 0.6 else "mp_large"
		elif lvl >= 9:
			pot_sku = "hp_medium" if rng.randf() < 0.6 else "mp_medium"
		else:
			pot_sku = "hp_small" if rng.randf() < 0.6 else "mp_small"
		potions[pot_sku] = 2 if is_boss else 1

	var items: Array = []
	var gear_chance := 1.0 if is_boss else 0.34
	if rng.randf() < gear_chance:
		var tier := tier_for_level(lvl)
		var pool := ItemRules.gear_pool_for_tier(tier)
		if not pool.is_empty():
			var picked_id := str(pool[rng.randi_range(0, pool.size() - 1)])
			var rarity := roll_rarity(rng, is_boss, lvl)
			var uid := "%s_%d" % [uid_prefix, rng.randi_range(1000, 999999)]
			items.append(ItemRules.make_item(picked_id, rarity, uid))

	return {
		"gold": gold,
		"eth_shards": eth_shards,
		"materials": mats,
		"potions": potions,
		"items": items,
	}


static func highest_rarity(loot: Dictionary) -> String:
	var items: Array = loot.get("items", [])
	var rank := {"common": 0, "uncommon": 1, "rare": 2, "epic": 3}
	var best := "common"
	for it in items:
		if typeof(it) == TYPE_DICTIONARY:
			var r := ItemRules.normalize_rarity(str((it as Dictionary).get("rarity", "common")))
			if int(rank.get(r, 0)) > int(rank.get(best, 0)):
				best = r
	if items.is_empty() and int(loot.get("eth_shards", 0)) > 0:
		return "rare"
	return best


static func is_loot_empty(loot: Dictionary) -> bool:
	if int(loot.get("gold", 0)) > 0:
		return false
	if int(loot.get("eth_shards", 0)) > 0:
		return false
	if not (loot.get("materials", {}) as Dictionary).is_empty():
		return false
	if not (loot.get("potions", {}) as Dictionary).is_empty():
		return false
	return (loot.get("items", []) as Array).is_empty()


static func create_ground_drop(
	drop_id: int,
	zone_id: String,
	pos: Vector3,
	owner_peer_id: int,
	loot: Dictionary,
	now: float
) -> Dictionary:
	return {
		"id": drop_id,
		"zone_id": zone_id,
		"pos": pos,
		"owner_id": owner_peer_id,
		"owner_until": now + OWNER_LOCK_SECONDS,
		"expires_at": now + DESPAWN_SECONDS,
		"rarity": highest_rarity(loot),
		"loot": loot.duplicate(true),
	}


static func can_pickup(drop: Dictionary, peer_id: int, peer_pos: Vector3, peer_zone: String, now: float) -> Dictionary:
	if drop.is_empty():
		return {"ok": false, "reason": "not_found"}
	if str(drop.get("zone_id", "")) != peer_zone:
		return {"ok": false, "reason": "wrong_zone"}
	if now >= float(drop.get("expires_at", 0.0)):
		return {"ok": false, "reason": "expired"}
	var owner_id := int(drop.get("owner_id", 0))
	if owner_id > 0 and owner_id != peer_id and now < float(drop.get("owner_until", 0.0)):
		return {"ok": false, "reason": "owner_locked"}
	var dpos: Vector3 = drop.get("pos", Vector3.ZERO)
	var dist := Vector2(peer_pos.x - dpos.x, peer_pos.z - dpos.z).length()
	if dist > PICKUP_REACH:
		return {"ok": false, "reason": "too_far"}
	return {"ok": true, "reason": ""}
