class_name ZoneRules
extends RefCounted
## Pure static registry of all Y-isolated zones inside the unified MMORPG
## server: Castle Main Square hub, 3 tiered Open Hunting Zones (Lv 1..30+
## reusing the 8 animated Ether creature meshes), Infinity Tower floors, and
## War of Nations arena. No scene tree, no disk I/O, no network.

const ZONE_CASTLE := "castle"
const ZONE_HUNT_MEADOW := "hunt_meadow"
const ZONE_HUNT_RUINS := "hunt_ruins"
const ZONE_HUNT_ABYSS := "hunt_abyss"
const ZONE_TOWER := "tower"
const ZONE_WAR := "war"

const HUNT_ZONES := [ZONE_HUNT_MEADOW, ZONE_HUNT_RUINS, ZONE_HUNT_ABYSS]
const DUNGEON_ZONES := [
	DungeonRules.DUNGEON_LOWER_MINES,
	DungeonRules.DUNGEON_ELVEN_WARD,
	DungeonRules.DUNGEON_CONSTRUCT_FORGES,
	DungeonRules.DUNGEON_UNDERDARK_BREACH,
	DungeonRules.DUNGEON_SCROLL_VAULTS,
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM,
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE,
]
const ALL_ZONES := [
	ZONE_CASTLE,
	ZONE_HUNT_MEADOW,
	ZONE_HUNT_RUINS,
	ZONE_HUNT_ABYSS,
	ZONE_TOWER,
	ZONE_WAR,
	DungeonRules.DUNGEON_LOWER_MINES,
	DungeonRules.DUNGEON_ELVEN_WARD,
	DungeonRules.DUNGEON_CONSTRUCT_FORGES,
	DungeonRules.DUNGEON_UNDERDARK_BREACH,
	DungeonRules.DUNGEON_SCROLL_VAULTS,
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM,
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE,
]

const PORTAL_INTERACT_REACH := 4.5
const SAFE_CAMP_RADIUS := 10.0

## The three Open Hunting Zones are built but closed to players for now.
## They only come alive when a process starts with `--hunt-zones` (dev and the
## `mmorpg` scenario). The live servers never pass it. Everything that spawns,
## shows, or travels to a hunt zone goes through this flag.
static var hunt_enabled := false

## Zone definitions with fixed Y offsets so physics and vision never bleed across realms.
const ZONES := {
	ZONE_CASTLE: {
		"name": "Castelo Central",
		"y": 0.0,
		"min_level": 1,
		"max_level": 50,
		"safe": true,
		"pvp": false,
		"spawn": Vector3(0.0, 1.5, 9.5),
		"safe_center": Vector3(0.0, 0.0, 0.0),
		"safe_radius": 90.0,
		"theme": "castle",
	},
	ZONE_HUNT_MEADOW: {
		"name": "Prado do Ether (Nv. 1-10)",
		"y": -200.0,
		"min_level": 1,
		"max_level": 10,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(0.0, -198.5, 36.0),
		"safe_center": Vector3(0.0, -200.0, 36.0),
		"safe_radius": SAFE_CAMP_RADIUS,
		"theme": "meadow",
	},
	ZONE_HUNT_RUINS: {
		"name": "Ruinas Cinereas (Nv. 11-20)",
		"y": -400.0,
		"min_level": 11,
		"max_level": 20,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(0.0, -398.5, 36.0),
		"safe_center": Vector3(0.0, -400.0, 36.0),
		"safe_radius": SAFE_CAMP_RADIUS,
		"theme": "ruins",
	},
	ZONE_HUNT_ABYSS: {
		"name": "Abismo do Olho (Nv. 21-30+)",
		"y": -600.0,
		"min_level": 21,
		"max_level": 35,
		"safe": false,
		"pvp": true,
		"spawn": Vector3(0.0, -598.5, 36.0),
		"safe_center": Vector3(0.0, -600.0, 36.0),
		"safe_radius": SAFE_CAMP_RADIUS,
		"theme": "abyss",
	},
	ZONE_TOWER: {
		"name": "Torre Infinita",
		"y": 200.0,
		"min_level": 1,
		"max_level": 50,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 201.5, 0.0),
		"safe_center": Vector3(11.0, 200.0, 0.0),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "tower",
	},
	ZONE_WAR: {
		"name": "Campo de Guerra",
		"y": -800.0,
		"min_level": 1,
		"max_level": 50,
		"safe": false,
		"pvp": true,
		"spawn": Vector3(0.0, -798.5, 38.0),
		"safe_center": Vector3(0.0, -800.0, 38.0),
		"safe_radius": 0.0,
		"theme": "war",
	},
	DungeonRules.DUNGEON_LOWER_MINES: {
		"name": "Lower Mines (Nv. 1-8)",
		"y": 600.0,
		"min_level": 1,
		"max_level": 8,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 601.5, 0.0),
		"safe_center": Vector3(13.5, 600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "lower_mines",
	},
	DungeonRules.DUNGEON_ELVEN_WARD: {
		"name": "Elven Containment Ward (Nv. 9-15)",
		"y": 1600.0,
		"min_level": 9,
		"max_level": 15,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 1601.5, 0.0),
		"safe_center": Vector3(13.5, 1600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "elven_ward",
	},
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: {
		"name": "Construct Forges (Nv. 16-22)",
		"y": 2600.0,
		"min_level": 16,
		"max_level": 22,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 2601.5, 0.0),
		"safe_center": Vector3(13.5, 2600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "construct_forges",
	},
	DungeonRules.DUNGEON_UNDERDARK_BREACH: {
		"name": "Underdark Breach (Nv. 23-28)",
		"y": 3600.0,
		"min_level": 23,
		"max_level": 28,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 3601.5, 0.0),
		"safe_center": Vector3(13.5, 3600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "underdark_breach",
	},
	DungeonRules.DUNGEON_SCROLL_VAULTS: {
		"name": "Scroll Vaults (Nv. 29-35)",
		"y": 4600.0,
		"min_level": 29,
		"max_level": 35,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 4601.5, 0.0),
		"safe_center": Vector3(13.5, 4600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "scroll_vaults",
	},
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: {
		"name": "Mythallar Sanctum (Nv. 36-42)",
		"y": 5600.0,
		"min_level": 36,
		"max_level": 42,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 5601.5, 0.0),
		"safe_center": Vector3(13.5, 5600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "mythallar_sanctum",
	},
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: {
		"name": "Obsidian Spire (Nv. 43+)",
		"y": 6600.0,
		"min_level": 43,
		"max_level": 50,
		"safe": false,
		"pvp": false,
		"spawn": Vector3(11.0, 6601.5, 0.0),
		"safe_center": Vector3(13.5, 6600.0, 2.5),
		"safe_radius": TowerData.SAFE_ZONE_RADIUS,
		"theme": "obsidian_spire",
	},
}

## Zone Portals placed in Castle Hub and at the entrance of each Hunting Zone.
const PORTALS := [
	# Castle Square South Gate portals leading to the 3 Hunting Zones
	{
		"id": "portal_castle_meadow",
		"from_zone": ZONE_CASTLE,
		"to_zone": ZONE_HUNT_MEADOW,
		"pos": Vector3(-8.5, 0.0, 35.0),
		"label": "Prado do Ether (Nv. 1-10)",
		"color": Color(0.28, 0.88, 0.52),
	},
	{
		"id": "portal_castle_ruins",
		"from_zone": ZONE_CASTLE,
		"to_zone": ZONE_HUNT_RUINS,
		"pos": Vector3(0.0, 0.0, 35.5),
		"label": "Ruinas Cinereas (Nv. 11-20)",
		"color": Color(0.86, 0.56, 0.24),
	},
	{
		"id": "portal_castle_abyss",
		"from_zone": ZONE_CASTLE,
		"to_zone": ZONE_HUNT_ABYSS,
		"pos": Vector3(8.5, 0.0, 35.0),
		"label": "Abismo do Olho (Nv. 21-30+)",
		"color": Color(0.74, 0.32, 0.96),
	},
	# Return portals inside each Hunting Zone safe entrance
	{
		"id": "portal_meadow_castle",
		"from_zone": ZONE_HUNT_MEADOW,
		"to_zone": ZONE_CASTLE,
		"pos": Vector3(14.0, -200.0, 36.0),
		"label": "Voltar ao Castelo",
		"color": Color(0.95, 0.80, 0.34),
	},
	{
		"id": "portal_ruins_castle",
		"from_zone": ZONE_HUNT_RUINS,
		"to_zone": ZONE_CASTLE,
		"pos": Vector3(14.0, -400.0, 36.0),
		"label": "Voltar ao Castelo",
		"color": Color(0.95, 0.80, 0.34),
	},
	{
		"id": "portal_abyss_castle",
		"from_zone": ZONE_HUNT_ABYSS,
		"to_zone": ZONE_CASTLE,
		"pos": Vector3(14.0, -600.0, 36.0),
		"label": "Voltar ao Castelo",
		"color": Color(0.95, 0.80, 0.34),
	},
	{
		"id": "portal_war_castle",
		"from_zone": ZONE_WAR,
		"to_zone": ZONE_CASTLE,
		"pos": Vector3(0.0, -800.0, 30.0),
		"label": "Voltar ao Castelo",
		"color": Color(0.95, 0.80, 0.34),
	},
]

## Extra Quest Giver & Outpost NPCs (IDs 1900000010..1900000019).
const ZONE_NPCS := [
	{
		"id": 1900000010,
		"code": "comandante_guarda",
		"name": "Comandante da Guarda",
		"title": "Comandante da Guarda · Missões",
		"class": "paladin",
		"mesh_path": "res://assets/castle/npcs/castle_npc_comandante_guarda.glb",
		"zone_id": ZONE_CASTLE,
		"hunt_only": false,
		"pos": Vector3(9.5, 1.5, -14.5),
		"look_at": Vector3(0.0, 1.5, 0.0),
		"role": "quest_giver",
	},
	{
		"id": 1900000011,
		"code": "batedor_prado",
		"name": "Batedor do Prado",
		"class": "archer",
		"zone_id": ZONE_HUNT_MEADOW,
		"pos": Vector3(5.5, -198.5, 36.5),
		"look_at": Vector3(0.0, -198.5, 34.0),
		"role": "quest_giver",
	},
	{
		"id": 1900000012,
		"code": "erudito_ruinas",
		"name": "Erudito das Ruinas",
		"class": "white_mage",
		"zone_id": ZONE_HUNT_RUINS,
		"pos": Vector3(5.5, -398.5, 36.5),
		"look_at": Vector3(0.0, -398.5, 34.0),
		"role": "quest_giver",
	},
	{
		"id": 1900000013,
		"code": "vigia_abismo",
		"name": "Vigia do Abismo",
		"class": "assassin",
		"zone_id": ZONE_HUNT_ABYSS,
		"pos": Vector3(5.5, -598.5, 36.5),
		"look_at": Vector3(0.0, -598.5, 34.0),
		"role": "quest_giver",
	},
]

## Tiered open-world hunting zone mob camps + field mini-bosses.
## Mob IDs start at 2100000000 so they never collide with War MobData (2000000000)
## or Tower mobs (2000000000 + floor * 100).
const HUNT_MOB_ID_BASE := 2100000000

const HUNT_SPAWNS := {
	ZONE_HUNT_MEADOW: [
		# Camp 1 (Lv 2-3): Crypt Brutes (East)
		{"code": "crypt_brute", "class": "warrior", "level": 2, "hp": 110, "strike": 8, "boss": false, "respawn": 20.0, "pos": Vector3(-24.0, -198.5, 14.0)},
		{"code": "crypt_brute", "class": "warrior", "level": 3, "hp": 125, "strike": 9, "boss": false, "respawn": 20.0, "pos": Vector3(-16.0, -198.5, 8.0)},
		{"code": "crypt_brute", "class": "warrior", "level": 3, "hp": 125, "strike": 9, "boss": false, "respawn": 20.0, "pos": Vector3(-28.0, -198.5, 2.0)},
		# Camp 2 (Lv 5-6): Obsidian Stalkers (West)
		{"code": "obsidian_stalker", "class": "assassin", "level": 5, "hp": 150, "strike": 12, "boss": false, "respawn": 24.0, "pos": Vector3(22.0, -198.5, 12.0)},
		{"code": "obsidian_stalker", "class": "assassin", "level": 6, "hp": 165, "strike": 13, "boss": false, "respawn": 24.0, "pos": Vector3(28.0, -198.5, -2.0)},
		# Camp 3 (Lv 7-8): Ether Fletchers (North)
		{"code": "ether_fletcher", "class": "archer", "level": 7, "hp": 180, "strike": 14, "boss": false, "respawn": 26.0, "pos": Vector3(-12.0, -198.5, -22.0)},
		{"code": "ether_fletcher", "class": "archer", "level": 8, "hp": 195, "strike": 15, "boss": false, "respawn": 26.0, "pos": Vector3(12.0, -198.5, -22.0)},
		# Field Mini-Boss (Lv 10)
		{"code": "floor_warden", "class": "warrior", "level": 10, "hp": 520, "strike": 22, "boss": true, "respawn": 120.0, "pos": Vector3(0.0, -198.5, -34.0)},
	],
	ZONE_HUNT_RUINS: [
		# Camp 1 (Lv 12-13): Ash Acolytes
		{"code": "ash_acolyte", "class": "black_mage", "level": 12, "hp": 260, "strike": 20, "boss": false, "respawn": 28.0, "pos": Vector3(-24.0, -398.5, 12.0)},
		{"code": "ash_acolyte", "class": "black_mage", "level": 13, "hp": 285, "strike": 22, "boss": false, "respawn": 28.0, "pos": Vector3(-16.0, -398.5, 2.0)},
		# Camp 2 (Lv 15-16): Seal Wardens
		{"code": "seal_warden", "class": "paladin", "level": 15, "hp": 360, "strike": 23, "boss": false, "respawn": 30.0, "pos": Vector3(22.0, -398.5, 10.0)},
		{"code": "seal_warden", "class": "paladin", "level": 16, "hp": 390, "strike": 25, "boss": false, "respawn": 30.0, "pos": Vector3(26.0, -398.5, -6.0)},
		# Camp 3 (Lv 17-18): Lumen Monks
		{"code": "lumen_monk", "class": "white_mage", "level": 17, "hp": 340, "strike": 24, "boss": false, "respawn": 30.0, "pos": Vector3(-12.0, -398.5, -22.0)},
		{"code": "lumen_monk", "class": "white_mage", "level": 18, "hp": 370, "strike": 26, "boss": false, "respawn": 30.0, "pos": Vector3(12.0, -398.5, -22.0)},
		# Field Mini-Boss (Lv 20)
		{"code": "floor_warden", "class": "paladin", "level": 20, "hp": 960, "strike": 36, "boss": true, "respawn": 150.0, "pos": Vector3(0.0, -398.5, -34.0)},
	],
	ZONE_HUNT_ABYSS: [
		# Elite Camps (Lv 22-27)
		{"code": "obsidian_stalker", "class": "assassin", "level": 22, "hp": 480, "strike": 32, "boss": false, "respawn": 35.0, "pos": Vector3(-24.0, -598.5, 10.0)},
		{"code": "ash_acolyte", "class": "black_mage", "level": 24, "hp": 520, "strike": 35, "boss": false, "respawn": 35.0, "pos": Vector3(-14.0, -598.5, -6.0)},
		{"code": "seal_warden", "class": "paladin", "level": 25, "hp": 640, "strike": 36, "boss": false, "respawn": 38.0, "pos": Vector3(22.0, -598.5, 10.0)},
		{"code": "ether_fletcher", "class": "archer", "level": 26, "hp": 540, "strike": 38, "boss": false, "respawn": 38.0, "pos": Vector3(24.0, -598.5, -10.0)},
		{"code": "lumen_monk", "class": "white_mage", "level": 27, "hp": 580, "strike": 39, "boss": false, "respawn": 40.0, "pos": Vector3(0.0, -598.5, -18.0)},
		# World Field Boss (Lv 30)
		{"code": "tower_eye", "class": "black_mage", "level": 30, "hp": 1650, "strike": 52, "boss": true, "respawn": 180.0, "pos": Vector3(0.0, -598.5, -34.0)},
	],
}


static func normalize_zone(raw: String) -> String:
	var z := raw.strip_edges().to_lower()
	return z if ZONES.has(z) else ZONE_CASTLE


static func is_hunt_zone(zone_id: String) -> bool:
	return HUNT_ZONES.has(zone_id)


static func is_dungeon_zone(zone_id: String) -> bool:
	return DungeonRules.is_dungeon_zone(zone_id)


static func zone_spec(zone_id: String) -> Dictionary:
	return ZONES.get(normalize_zone(zone_id), ZONES[ZONE_CASTLE])


static func zone_y(zone_id: String, tower_floor: int = 1, dungeon_pvp: bool = false) -> float:
	var z := normalize_zone(zone_id)
	if is_dungeon_zone(z):
		return DungeonRules.band_y(z, dungeon_pvp, tower_floor)
	if z == ZONE_TOWER:
		return TowerData.FLOOR_Y_GAP * float(maxi(1, tower_floor))
	return float((ZONES[z] as Dictionary).get("y", 0.0))


static func spawn_point(zone_id: String, peer_id: int = 1, faction: String = "aethor", tower_floor: int = 1, dungeon_pvp: bool = false) -> Vector3:
	var z := normalize_zone(zone_id)
	if z == ZONE_CASTLE:
		return CastleLayout.spawn_point(peer_id, faction)
	if is_dungeon_zone(z):
		return DungeonRules.spawn_point(z, dungeon_pvp, tower_floor, absi(peer_id))
	if z == ZONE_TOWER:
		var slot := absi(peer_id) % TowerData.ENTRANCE_OFFSETS.size()
		return TowerData.entrance_on_floor(slot, maxi(1, tower_floor))
	var base: Vector3 = (ZONES[z] as Dictionary).get("spawn", Vector3(0.0, 1.5, 0.0))
	if z == ZONE_WAR:
		return WarCastleLayout.spawn_point(peer_id, faction, base.y - 1.5)
	var offset_x := float((absi(peer_id) % 5) - 2) * 1.4
	return base + Vector3(offset_x, 0.0, 0.0)


static func in_safe_zone(zone_id: String, pos: Vector3) -> bool:
	var z := normalize_zone(zone_id)
	if is_dungeon_zone(z):
		return TowerData.is_in_safe_zone(pos)
	var spec := zone_spec(z)
	if bool(spec.get("safe", false)):
		return true
	var radius := float(spec.get("safe_radius", 0.0))
	if radius <= 0.0:
		return false
	var center: Vector3 = spec.get("safe_center", Vector3.ZERO)
	return Vector2(pos.x - center.x, pos.z - center.z).length() <= radius


## False for a portal that touches a hunting zone while those are closed.
static func portal_active(spec: Dictionary) -> bool:
	if hunt_enabled:
		return true
	return not (is_hunt_zone(str(spec.get("from_zone", ""))) or is_hunt_zone(str(spec.get("to_zone", ""))))


## The zone a player may actually start in: hunt zones fall back to the castle while closed.
static func playable_zone(zone_id: String) -> String:
	var z := normalize_zone(zone_id)
	if is_hunt_zone(z) and not hunt_enabled:
		return ZONE_CASTLE
	return z


static func portals_in_zone(zone_id: String) -> Array:
	var z := normalize_zone(zone_id)
	var out: Array = []
	for p in PORTALS:
		if str((p as Dictionary)["from_zone"]) == z and portal_active(p):
			out.append(p)
	return out


static func nearest_portal(zone_id: String, pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := PORTAL_INTERACT_REACH
	for p in portals_in_zone(zone_id):
		var dpos: Vector3 = (p as Dictionary)["pos"]
		var d := Vector2(pos.x - dpos.x, pos.z - dpos.z).length()
		if d <= best_d:
			best_d = d
			best = p
	return best


static func npcs_in_zone(zone_id: String) -> Array:
	var z := normalize_zone(zone_id)
	var out: Array = []
	for n in ZONE_NPCS:
		if str((n as Dictionary)["zone_id"]) == z and (hunt_enabled or not bool((n as Dictionary).get("hunt_only", true))):
			out.append(n)
	return out


static func zone_npc_by_id(pawn_id: int) -> Dictionary:
	for n in ZONE_NPCS:
		if int((n as Dictionary)["id"]) == pawn_id:
			return n
	return {}


static func zone_npc_by_code(code: String) -> Dictionary:
	for n in ZONE_NPCS:
		if str((n as Dictionary).get("code", "")) == code:
			return n
	return {}


static func hunt_mob_id(zone_index: int, spawn_index: int) -> int:
	return HUNT_MOB_ID_BASE + zone_index * 100 + spawn_index


static func zone_index_for_hunt(zone_id: String) -> int:
	return HUNT_ZONES.find(zone_id)


static func zone_for_y(y: float) -> String:
	if y >= DungeonRules.Y_BASE - DungeonRules.Y_GAP * 0.5:
		var d := DungeonRules.dungeon_id_for_y(y)
		if not d.is_empty():
			return d
	if y >= 100.0:
		return ZONE_TOWER
	if y <= -700.0:
		return ZONE_WAR
	if y <= -500.0:
		return ZONE_HUNT_ABYSS
	if y <= -300.0:
		return ZONE_HUNT_RUINS
	if y <= -100.0:
		return ZONE_HUNT_MEADOW
	return ZONE_CASTLE


static func zone_name(zone_id: String) -> String:
	return str(zone_spec(zone_id).get("name", zone_id))


static func allows_pvp(zone_id: String, dungeon_pvp: bool = false) -> bool:
	if is_dungeon_zone(zone_id):
		return dungeon_pvp
	return bool(zone_spec(zone_id).get("pvp", false))


## Outpost / quest-giver NPC spec for a pawn id, or {} when it is not one.
static func npc_by_id(pawn_id: int) -> Dictionary:
	return zone_npc_by_id(pawn_id)


static func is_zone_npc_id(pawn_id: int) -> bool:
	return not zone_npc_by_id(pawn_id).is_empty()
