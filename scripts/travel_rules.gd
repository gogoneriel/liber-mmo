class_name TravelRules
extends RefCounted
## Paid fast travel from the Magnolia map. Entering the world always lands on
## the free Praça do Castelo, and walking between zones stays free. Only the
## map's instant travel charges ETH shards. The Infinity Tower is never a map
## destination: it opens through the Guardião da Torre NPC on the plaza.
## Pure static rules: no scene tree, no state, no disk.

const FAST_TRAVEL_COST := 5


## "" when the paid trip is allowed, otherwise a reason code.
static func travel_error(shards: int, current_zone: String, target_zone: String) -> String:
	var from := ZoneRules.normalize_zone(current_zone)
	var to := ZoneRules.normalize_zone(target_zone)
	if to == from:
		return "travel_same_zone"
	if to == ZoneRules.ZONE_TOWER:
		return "travel_npc_only"
	if DungeonRules.is_dungeon_zone(to):
		return "travel_portal_only"
	if shards < FAST_TRAVEL_COST:
		return "travel_shards"
	return ""


## The wallet after one accepted fast-travel charge. Never goes negative.
static func charged_shards(shards: int) -> int:
	return maxi(0, shards - FAST_TRAVEL_COST)
