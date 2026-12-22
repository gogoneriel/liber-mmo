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
## Party members who hit the mob and stand within this many metres share
## kill XP, split gold, and roll for the rest of the loot.
const PARTY_SHARE_RADIUS := 40.0

## ETH Piece drop chance of a regular mob, in percent, from the weakest to the
## strongest mob of the zone. Bosses drop 1 to 3 pieces for certain.
const ZONE_SHARD_PERCENT := {
	"hunt_meadow": [2, 8],
	"hunt_ruins": [10, 25],
	"hunt_abyss": [30, 60],
}
const ZONE_LEVEL_RANGE := {
	"hunt_meadow": [1, 10],
	"hunt_ruins": [11, 20],
	"hunt_abyss": [21, 30],
}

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


## ETH Piece chance (percent) for a regular mob of `mob_level` in a hunting
## zone. -1 for a zone without a curve, so the caller keeps its own rule.
static func zone_shard_percent(zone_id: String, mob_level: int) -> int:
	if not ZONE_SHARD_PERCENT.has(zone_id):
		return -1
	var pct: Array = ZONE_SHARD_PERCENT[zone_id]
	var lv: Array = ZONE_LEVEL_RANGE[zone_id]
	var t := clampf(float(mob_level - int(lv[0])) / float(maxi(1, int(lv[1]) - int(lv[0]))), 0.0, 1.0)
	return int(round(lerpf(float(pct[0]), float(pct[1]), t)))


## Split `total` gold between `n` party members. The rounding leftover goes one
## by one to the first members, so the shares always add up to `total`.
static func split_gold(total: int, n: int) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var base := maxi(0, total) / n
	var left := maxi(0, total) - base * n
	for i in n:
		out.append(base + (1 if i < left else 0))
	return out


## Round robin: who owns the next drop. `members` is the ordered list of the
## party members near the mob; `cursor` counts the drops already handed out.
## Returns {"owner": peer id, "cursor": next cursor}.
static func next_owner(members: Array, cursor: int) -> Dictionary:
	if members.is_empty():
		return {"owner": 0, "cursor": 0}
	var idx := posmod(cursor, members.size())
	return {"owner": int(members[idx]), "cursor": idx + 1}


## One random eligible member owns the item drop. Empty list yields 0.
static func random_owner(members: Array, rng: RandomNumberGenerator) -> int:
	if members.is_empty():
		return 0
	if members.size() == 1 or rng == null:
		return int(members[0])
	return int(members[rng.randi_range(0, members.size() - 1)])


## Party members who dealt damage to the mob and stand within `radius`.
## `hitters` maps peer id to true. `party_ids` is the killer's party, or
## `[killer]` when the killer has no party. A solo climber still needs the
## hit and the range. Returns sorted peer ids.
static func eligible_share_members(
	hitters: Dictionary,
	party_ids: Array,
	positions: Dictionary,
	mob_pos: Vector3,
	radius: float = PARTY_SHARE_RADIUS
) -> Array:
	var out: Array = []
	var seen := {}
	for pid_v in party_ids:
		var pid := int(pid_v)
		if pid <= 0 or seen.has(pid):
			continue
		if not hitters.has(pid) and not hitters.has(str(pid)):
			continue
		if not positions.has(pid) and not positions.has(str(pid)):
			continue
		var pos: Vector3 = positions[pid] if positions.has(pid) else positions[str(pid)]
		if pos.distance_to(mob_pos) > radius:
			continue
		seen[pid] = true
		out.append(pid)
	out.sort()
	return out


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
	uid_prefix: String = "drop",
	zone_id: String = ""
) -> Dictionary:
	var lvl := maxi(1, mob_level)
	var gold := int(round((4.0 + float(lvl) * 1.8) * (3.5 if is_boss else 1.0)))
	gold += rng.randi_range(0, maxi(2, int(lvl / 2)))
	var eth_shards := 0
	var zone_pct := zone_shard_percent(zone_id, lvl)
	if is_boss:
		eth_shards = rng.randi_range(1, 3) if zone_pct >= 0 else rng.randi_range(2, 4)
	elif zone_pct >= 0:
		if rng.randf() * 100.0 < float(zone_pct):
			eth_shards = 1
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

	# Phase 1 MMORPG runs on the Ethereum Relic + Potions + Materials economy (no RPG gear drops yet).
	var items: Array = []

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
	if absf(peer_pos.y - dpos.y) > 50.0:
		return {"ok": false, "reason": "wrong_zone"}
	var dist := Vector2(peer_pos.x - dpos.x, peer_pos.z - dpos.z).length()
	if dist > PICKUP_REACH:
		return {"ok": false, "reason": "too_far"}
	return {"ok": true, "reason": ""}
