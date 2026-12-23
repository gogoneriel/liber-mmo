class_name DungeonRules
extends RefCounted
## Pure static registry for the seven 5-floor Dungeons & Wars dungeons hosted
## inside the unified MMORPG server (port 7777). Ordered from weakest (Lower
## Mines) to strongest (Obsidian Spire endgame). No scene tree, no disk I/O,
## no network.

const DUNGEON_LOWER_MINES := "dungeon_lower_mines"
const DUNGEON_ELVEN_WARD := "dungeon_elven_ward"
const DUNGEON_CONSTRUCT_FORGES := "dungeon_construct_forges"
const DUNGEON_UNDERDARK_BREACH := "dungeon_underdark_breach"
const DUNGEON_SCROLL_VAULTS := "dungeon_scroll_vaults"
const DUNGEON_MYTHALLAR_SANCTUM := "dungeon_mythallar_sanctum"
const DUNGEON_OBSIDIAN_SPIRE := "dungeon_obsidian_spire"

const ORDER: Array[String] = [
	DUNGEON_LOWER_MINES,
	DUNGEON_ELVEN_WARD,
	DUNGEON_CONSTRUCT_FORGES,
	DUNGEON_UNDERDARK_BREACH,
	DUNGEON_SCROLL_VAULTS,
	DUNGEON_MYTHALLAR_SANCTUM,
	DUNGEON_OBSIDIAN_SPIRE,
]

const FLOORS_PER_DUNGEON := 5
## Y-isolated realm bands above Castle (y=0) and legacy ZONE_TOWER (y=200).
## 7 dungeons x 2 modes (PvE/PvP) x 5 floors = 70 unique Y bands (600..7500),
## kept strictly below 2^13 (8192) so 32-bit float physics never hits precision cliffs.
const Y_BASE := 600.0
const Y_GAP := 100.0
## Mob and Alquimista ID bands isolated from War (2000000000), Hunt (2100000000),
## Castle NPCs (1900000001..1900000019), and legacy Tower Alquimista (1970000000+).
const DUNGEON_MOB_ID_BASE := 2200000000
const DUNGEON_ALQUIMISTA_ID_BASE := 1980000000

const WALK_PORTAL_RADIUS := 2.15
const RETURN_PORTAL_LOCAL := Vector3(16.5, 0.0, -5.5)
const RETURN_PORTAL_RADIUS := 2.35
const WARSTONE_POS := Vector3(0.0, 0.0, -17.5)
const WARSTONE_REACH := 3.4
const PORTAL_COOLDOWN_SEC := 2.5

const DUNGEONS := {
	DUNGEON_LOWER_MINES: {
		"id": DUNGEON_LOWER_MINES,
		"index": 0,
		"tier": 1,
		"name_key": "dungeon_lower_mines",
		"name": "Lower Mines",
		"min_rec_level": 1,
		"max_rec_level": 8,
		"eff_floor_base": 1,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "lower_mines",
		"color": Color(0.95, 0.56, 0.22),
		"trash": ["mine_goblin", "mine_raider", "mine_ogre"],
		"boss": "mine_warchief",
		"boss_class": "warrior",
		"element": "",
		"clear_eth_shards": 2,
	},
	DUNGEON_ELVEN_WARD: {
		"id": DUNGEON_ELVEN_WARD,
		"index": 1,
		"tier": 2,
		"name_key": "dungeon_elven_ward",
		"name": "Elven Containment Ward",
		"min_rec_level": 9,
		"max_rec_level": 15,
		"eff_floor_base": 6,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "elven_ward",
		"color": Color(0.28, 0.88, 0.72),
		"trash": ["ward_sentinel", "ward_archer", "ward_blade", "ward_hound"],
		"boss": "ward_treant",
		"boss_class": "paladin",
		"element": "air",
		"clear_eth_shards": 3,
	},
	DUNGEON_CONSTRUCT_FORGES: {
		"id": DUNGEON_CONSTRUCT_FORGES,
		"index": 2,
		"tier": 3,
		"name_key": "dungeon_construct_forges",
		"name": "Construct Forges",
		"min_rec_level": 16,
		"max_rec_level": 22,
		"eff_floor_base": 11,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "construct_forges",
		"color": Color(0.98, 0.74, 0.26),
		"trash": ["forge_stitched", "forge_artificer", "forge_clay_golem"],
		"boss": "forge_colossus",
		"boss_class": "warrior",
		"element": "fire",
		"clear_eth_shards": 4,
	},
	DUNGEON_UNDERDARK_BREACH: {
		"id": DUNGEON_UNDERDARK_BREACH,
		"index": 3,
		"tier": 4,
		"name_key": "dungeon_underdark_breach",
		"name": "Underdark Breach",
		"min_rec_level": 23,
		"max_rec_level": 28,
		"eff_floor_base": 16,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "underdark_breach",
		"color": Color(0.68, 0.36, 0.98),
		"trash": ["breach_flayer", "breach_hulk"],
		"boss": "breach_maw",
		"boss_class": "black_mage",
		"element": "earth",
		"clear_eth_shards": 5,
	},
	DUNGEON_SCROLL_VAULTS: {
		"id": DUNGEON_SCROLL_VAULTS,
		"index": 4,
		"tier": 5,
		"name_key": "dungeon_scroll_vaults",
		"name": "Scroll Vaults",
		"min_rec_level": 29,
		"max_rec_level": 35,
		"eff_floor_base": 21,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "scroll_vaults",
		"color": Color(0.86, 0.76, 0.44),
		"trash": ["vault_hammerer", "vault_automaton"],
		"boss": "vault_maw_colossus",
		"boss_class": "paladin",
		"element": "water",
		"clear_eth_shards": 7,
	},
	DUNGEON_MYTHALLAR_SANCTUM: {
		"id": DUNGEON_MYTHALLAR_SANCTUM,
		"index": 5,
		"tier": 6,
		"name_key": "dungeon_mythallar_sanctum",
		"name": "Mythallar Sanctum",
		"min_rec_level": 36,
		"max_rec_level": 42,
		"eff_floor_base": 26,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "mythallar_sanctum",
		"color": Color(1.0, 0.88, 0.38),
		"trash": ["sanctum_shade", "sanctum_fiend", "sanctum_arcanist"],
		"boss": "sanctum_horror",
		"boss_class": "black_mage",
		"element": "air",
		"clear_eth_shards": 9,
	},
	DUNGEON_OBSIDIAN_SPIRE: {
		"id": DUNGEON_OBSIDIAN_SPIRE,
		"index": 6,
		"tier": 7,
		"name_key": "dungeon_obsidian_spire",
		"name": "Obsidian Spire",
		"min_rec_level": 43,
		"max_rec_level": 50,
		"eff_floor_base": 31,
		"floors": FLOORS_PER_DUNGEON,
		"env_kit": "obsidian_spire",
		"color": Color(0.46, 0.72, 1.0),
		"trash": [
			"crypt_brute",
			"obsidian_stalker",
			"ether_fletcher",
			"ash_acolyte",
			"seal_warden",
			"lumen_monk",
		],
		"boss": "floor_warden",
		"boss_alt": "tower_eye",
		"boss_class": "warrior",
		"element": "fire",
		"clear_eth_shards": 12,
	},
}

## Seven walk-in portal archways arranged in a wide semicircle across the North
## Keep Courtyard in Castle Main Square, clear of the Fountain spawn ring,
## street lamps, plaza benches, market stalls, duel ring, and Arauto da Guerra.
const CASTLE_PORTALS := [
	{
		"id": "portal_dungeon_lower_mines",
		"dungeon_id": DUNGEON_LOWER_MINES,
		"pos": Vector3(-21.0, 0.0, -21.0),
		"yaw": 34.0,
	},
	{
		"id": "portal_dungeon_elven_ward",
		"dungeon_id": DUNGEON_ELVEN_WARD,
		"pos": Vector3(-14.5, 0.0, -24.5),
		"yaw": 22.0,
	},
	{
		"id": "portal_dungeon_construct_forges",
		"dungeon_id": DUNGEON_CONSTRUCT_FORGES,
		"pos": Vector3(-7.5, 0.0, -26.5),
		"yaw": 10.0,
	},
	{
		"id": "portal_dungeon_underdark_breach",
		"dungeon_id": DUNGEON_UNDERDARK_BREACH,
		"pos": Vector3(0.0, 0.0, -27.2),
		"yaw": 0.0,
	},
	{
		"id": "portal_dungeon_scroll_vaults",
		"dungeon_id": DUNGEON_SCROLL_VAULTS,
		"pos": Vector3(7.5, 0.0, -26.5),
		"yaw": -10.0,
	},
	{
		"id": "portal_dungeon_mythallar_sanctum",
		"dungeon_id": DUNGEON_MYTHALLAR_SANCTUM,
		"pos": Vector3(14.5, 0.0, -24.5),
		"yaw": -22.0,
	},
	{
		"id": "portal_dungeon_obsidian_spire",
		"dungeon_id": DUNGEON_OBSIDIAN_SPIRE,
		"pos": Vector3(21.0, 0.0, -21.0),
		"yaw": -34.0,
	},
]

## Underlying combat class archetype for every Chronicle & Spire creature so
## HP, MP, sight/range, and fallback skills fit each monster's role.
const CREATURE_CLASS := {
	"mine_goblin": "assassin",
	"mine_raider": "warrior",
	"mine_ogre": "warrior",
	"mine_warchief": "warrior",
	"ward_sentinel": "assassin",
	"ward_archer": "archer",
	"ward_blade": "paladin",
	"ward_hound": "assassin",
	"ward_treant": "paladin",
	"forge_stitched": "warrior",
	"forge_artificer": "black_mage",
	"forge_clay_golem": "paladin",
	"forge_colossus": "warrior",
	"breach_flayer": "black_mage",
	"breach_hulk": "warrior",
	"breach_maw": "black_mage",
	"vault_hammerer": "warrior",
	"vault_automaton": "paladin",
	"vault_maw_colossus": "paladin",
	"sanctum_shade": "assassin",
	"sanctum_fiend": "warrior",
	"sanctum_arcanist": "black_mage",
	"sanctum_horror": "black_mage",
	"crypt_brute": "warrior",
	"obsidian_stalker": "assassin",
	"ether_fletcher": "archer",
	"ash_acolyte": "black_mage",
	"seal_warden": "paladin",
	"lumen_monk": "white_mage",
	"floor_warden": "warrior",
	"tower_eye": "black_mage",
}


static func is_dungeon_zone(zone_id: String) -> bool:
	return DUNGEONS.has(zone_id.strip_edges().to_lower())


static func normalize_dungeon(raw: String) -> String:
	var clean := raw.strip_edges().to_lower()
	return clean if DUNGEONS.has(clean) else DUNGEON_LOWER_MINES


static func dungeon_spec(dungeon_id: String) -> Dictionary:
	var raw: Dictionary = DUNGEONS.get(normalize_dungeon(dungeon_id), DUNGEONS[DUNGEON_LOWER_MINES])
	var out: Dictionary = raw.duplicate()
	var el := str(out.get("element", ""))
	out["element"] = el
	out["weakness"] = EthRelicRules.counter_of(el)
	return out


static func dungeon_index(dungeon_id: String) -> int:
	return int(dungeon_spec(dungeon_id).get("index", 0))


static func clamp_floor(local_floor: int) -> int:
	return clampi(local_floor, 1, FLOORS_PER_DUNGEON)


static func effective_floor(dungeon_id: String, local_floor: int) -> int:
	var spec := dungeon_spec(dungeon_id)
	return int(spec.get("eff_floor_base", 1)) + clamp_floor(local_floor) - 1


static func band_index(dungeon_id: String, pvp: bool, local_floor: int) -> int:
	var idx := dungeon_index(dungeon_id)
	var pvp_bit := 1 if pvp else 0
	return (idx * 2 + pvp_bit) * FLOORS_PER_DUNGEON + (clamp_floor(local_floor) - 1)


static func band_y(dungeon_id: String, pvp: bool, local_floor: int) -> float:
	return Y_BASE + float(band_index(dungeon_id, pvp, local_floor)) * Y_GAP


static func band_key(dungeon_id: String, pvp: bool, local_floor: int) -> String:
	return "%s|%d|%d" % [normalize_dungeon(dungeon_id), 1 if pvp else 0, clamp_floor(local_floor)]


static func decode_y(y: float) -> Dictionary:
	if y < Y_BASE - Y_GAP * 0.5:
		return {"ok": false}
	var bi := int(floor((y - Y_BASE + Y_GAP * 0.5) / Y_GAP))
	var max_bands := ORDER.size() * 2 * FLOORS_PER_DUNGEON
	if bi < 0 or bi >= max_bands:
		return {"ok": false}
	var pair_block := FLOORS_PER_DUNGEON * 2
	var d_idx := int(bi / pair_block)
	var rem := bi % pair_block
	var pvp := rem >= FLOORS_PER_DUNGEON
	var fl := (rem % FLOORS_PER_DUNGEON) + 1
	return {
		"ok": true,
		"dungeon_id": ORDER[d_idx],
		"pvp": pvp,
		"floor": fl,
		"band_index": bi,
	}


static func dungeon_id_for_y(y: float) -> String:
	var d := decode_y(y)
	return str(d.get("dungeon_id", "")) if bool(d.get("ok", false)) else ""


static func mob_id(dungeon_id: String, pvp: bool, local_floor: int, slot: int) -> int:
	return DUNGEON_MOB_ID_BASE + band_index(dungeon_id, pvp, local_floor) * 100 + maxi(0, slot)


static func alquimista_id(dungeon_id: String, pvp: bool, local_floor: int) -> int:
	return DUNGEON_ALQUIMISTA_ID_BASE + band_index(dungeon_id, pvp, local_floor)


static func is_dungeon_alquimista_id(pawn_id: int) -> bool:
	var max_bands := ORDER.size() * 2 * FLOORS_PER_DUNGEON
	return pawn_id >= DUNGEON_ALQUIMISTA_ID_BASE and pawn_id < DUNGEON_ALQUIMISTA_ID_BASE + max_bands


static func spawn_point(dungeon_id: String, pvp: bool, local_floor: int, slot: int = 0) -> Vector3:
	var base := TowerData.entrance_position(slot)
	return Vector3(base.x, band_y(dungeon_id, pvp, local_floor) + base.y, base.z)


static func entrance_return_portal_pos(dungeon_id: String, pvp: bool, local_floor: int) -> Vector3:
	return Vector3(RETURN_PORTAL_LOCAL.x, band_y(dungeon_id, pvp, local_floor), RETURN_PORTAL_LOCAL.z)


static func stairs_portal_pos(dungeon_id: String, pvp: bool, local_floor: int) -> Vector3:
	return Vector3(TowerFloors.STAIRS_POS.x, band_y(dungeon_id, pvp, local_floor), TowerFloors.STAIRS_POS.z)


static func castle_portals() -> Array:
	var out: Array = []
	for p in CASTLE_PORTALS:
		var entry: Dictionary = (p as Dictionary).duplicate()
		var spec := dungeon_spec(str(entry["dungeon_id"]))
		entry["tier"] = int(spec["tier"])
		entry["name_key"] = str(spec["name_key"])
		entry["name"] = str(spec["name"])
		entry["min_rec_level"] = int(spec["min_rec_level"])
		entry["max_rec_level"] = int(spec["max_rec_level"])
		entry["color"] = spec["color"]
		out.append(entry)
	return out


static func nearest_castle_portal(pos: Vector3, reach: float = WALK_PORTAL_RADIUS) -> Dictionary:
	var best := {}
	var best_d := reach
	for p in CASTLE_PORTALS:
		var dpos: Vector3 = (p as Dictionary)["pos"]
		var d := Vector2(pos.x - dpos.x, pos.z - dpos.z).length()
		if d <= best_d:
			best_d = d
			best = (p as Dictionary).duplicate()
	if not best.is_empty():
		var spec := dungeon_spec(str(best["dungeon_id"]))
		best["tier"] = int(spec["tier"])
		best["name_key"] = str(spec["name_key"])
		best["name"] = str(spec["name"])
		best["min_rec_level"] = int(spec["min_rec_level"])
		best["max_rec_level"] = int(spec["max_rec_level"])
		best["color"] = spec["color"]
	return best


static func near_warstone(pos: Vector3, reach: float = WARSTONE_REACH) -> bool:
	return Vector2(pos.x - WARSTONE_POS.x, pos.z - WARSTONE_POS.z).length() <= reach


static func under_level_warning(player_level: int, dungeon_id: String) -> bool:
	var spec := dungeon_spec(dungeon_id)
	return maxi(1, player_level) < int(spec.get("min_rec_level", 1))


static func rec_level_label(dungeon_id: String) -> String:
	var spec := dungeon_spec(dungeon_id)
	var lo := int(spec.get("min_rec_level", 1))
	var hi := int(spec.get("max_rec_level", 50))
	return "Lv %d+" % lo if hi >= 50 else "Lv %d-%d" % [lo, hi]


static func creature_class(creature_code: String) -> String:
	return str(CREATURE_CLASS.get(creature_code, "warrior"))


## Bonus reward bundle granted on defeating Floor 5 Final Boss of a dungeon.
static func clear_bonus_rewards(dungeon_id: String, pvp: bool, perfect_party: bool = false) -> Dictionary:
	var spec := dungeon_spec(dungeon_id)
	var eff := effective_floor(dungeon_id, FLOORS_PER_DUNGEON)
	var exp := TowerData.clear_exp(eff, pvp) * 2
	if perfect_party:
		exp = int(round(float(exp) * TowerData.PERFECT_PARTY_MULT))
	var gold := GoldRules.clear_gold(eff) * 2
	var shards := int(spec.get("clear_eth_shards", 2)) * (2 if pvp else 1)
	return {
		"exp": exp,
		"gold": gold,
		"eth_shards": shards,
		"effective_floor": eff,
		"tier": int(spec.get("tier", 1)),
	}
