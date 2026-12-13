class_name TowerRank
extends RefCounted
## Highest-floor leaderboard for Torre Infinita. Pure in-memory table (no disk
## writes, matching check-gates.sh); shared across solo visits and synced from
## multiplayer Tower servers over ENet.


static func sanitize_name(raw: String) -> String:
	return raw.strip_edges().substr(0, 16)


static func _key(player_name: String) -> String:
	return sanitize_name(player_name).to_lower()


## Record a player's reached floor. Keeps the highest floor per player name;
## ties prefer Perfect Party, then larger party size. Returns true on change.
static func record(
	board: Dictionary,
	player_name: String,
	floor_n: int,
	class_code: String,
	party_size: int = 1,
	perfect_party: bool = false,
	pvp: bool = false,
) -> bool:
	var clean := sanitize_name(player_name)
	if clean.is_empty() or floor_n < 1:
		return false
	var key := clean.to_lower()
	var norm_class := SkillData.normalize_class(class_code)
	var size := clampi(party_size, 1, TowerData.MAX_PLAYERS)
	var candidate := {
		"name": clean,
		"floor": floor_n,
		"class": norm_class,
		"party_size": size,
		"perfect_party": perfect_party,
		"pvp": pvp,
	}
	if not board.has(key):
		board[key] = candidate
		return true
	var prev: Dictionary = board[key]
	var prev_floor := int(prev.get("floor", 0))
	if floor_n > prev_floor:
		board[key] = candidate
		return true
	if floor_n < prev_floor:
		return false
	var prev_pvp := bool(prev.get("pvp", false))
	if pvp and not prev_pvp:
		board[key] = candidate
		return true
	if pvp != prev_pvp:
		return false
	var prev_perfect := bool(prev.get("perfect_party", false))
	if perfect_party and not prev_perfect:
		board[key] = candidate
		return true
	if perfect_party == prev_perfect and size > int(prev.get("party_size", 1)):
		board[key] = candidate
		return true
	return false


## Merge a list of rank entries (e.g. received over ENet) into `board`.
static func merge(board: Dictionary, incoming: Array) -> bool:
	var changed := false
	for item in incoming:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		if record(
			board,
			str(entry.get("name", "")),
			int(entry.get("floor", 0)),
			str(entry.get("class", "paladin")),
			int(entry.get("party_size", 1)),
			bool(entry.get("perfect_party", false)),
			bool(entry.get("pvp", false)),
		):
			changed = true
	return changed


## Entries sorted by highest floor, then PvP, then Perfect Party, then party size, then name.
static func sorted_entries(board: Dictionary) -> Array:
	var list: Array = []
	for key in board:
		var item: Variant = board[key]
		if item is Dictionary:
			list.append((item as Dictionary).duplicate())
	list.sort_custom(_compare)
	return list


static func _compare(a: Dictionary, b: Dictionary) -> bool:
	var fa := int(a.get("floor", 0))
	var fb := int(b.get("floor", 0))
	if fa != fb:
		return fa > fb
	var pvpa := bool(a.get("pvp", false))
	var pvpb := bool(b.get("pvp", false))
	if pvpa != pvpb:
		return pvpa
	var pa := bool(a.get("perfect_party", false))
	var pb := bool(b.get("perfect_party", false))
	if pa != pb:
		return pa
	var sa := int(a.get("party_size", 1))
	var sb := int(b.get("party_size", 1))
	if sa != sb:
		return sa > sb
	return str(a.get("name", "")).to_lower() < str(b.get("name", "")).to_lower()
