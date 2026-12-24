class_name CastleLayout
extends RefCounted
## Pure spatial constants and spawn helpers for the 90m x 90m Castle Main
## Square (peacetime hub when match_phase == "aguardando").
## Layout coordinates match docs/design/castle-square.md.

const HALF_EXTENT := 45.0
const WALL_HEIGHT := 7.0
const WALL_THICKNESS := 2.4

const FOUNTAIN_POS := Vector3(0.0, 0.0, 0.0)
const FOUNTAIN_RADIUS := 3.8
const SPAWN_RING_RADIUS := 9.5

const KEEP_GATE_POS := Vector3(0.0, 0.0, -42.0)
const SOUTH_GATE_POS := Vector3(0.0, 0.0, 42.0)

const MARKET_STALL_ALQUIMISTA := Vector3(-35.0, 0.0, -8.5)
const MARKET_STALL_LEILOEIRO := Vector3(-35.0, 0.0, 8.5)

const DUEL_RING_CENTER := Vector3(28.0, 0.0, 0.0)
const DUEL_RING_RADIUS := 14.0
const DUEL_PILLAR_COUNT := 8

const NPC_INTERACT_REACH := 3.6
const PEACETIME_DEFAULT_SECONDS := 300.0

## Core Castle NPCs (IDs 1900000001..1900000008), all faction = "npc".
## Includes the 5 hub specialists + 3 D&D Class Masters in the South Plaza Training Courtyard.
const NPCS := [
	{
		"id": 1900000001,
		"code": "alquimista",
		"name": "Alquimista",
		"class": "black_mage",
		"mesh_path": "res://assets/castle/npcs/castle_npc_alquimista.glb",
		"pos": Vector3(-30.5, 1.5, -8.5),
		"look_at": Vector3(0.0, 1.5, -8.5),
		"role": "shop",
	},
	{
		"id": 1900000002,
		"code": "leiloeiro",
		"name": "Leiloeiro",
		"class": "paladin",
		"mesh_path": "res://assets/castle/npcs/castle_npc_leiloeiro.glb",
		"pos": Vector3(-30.5, 1.5, 8.5),
		"look_at": Vector3(0.0, 1.5, 8.5),
		"role": "auction",
	},
	{
		"id": 1900000003,
		"code": "mestre_arena",
		"name": "Mestre da Arena",
		"class": "warrior",
		"mesh_path": "res://assets/castle/npcs/castle_npc_mestre_arena.glb",
		"pos": Vector3(11.5, 1.5, -8.5),
		"look_at": Vector3(28.0, 1.5, 0.0),
		"role": "arena",
	},
	{
		"id": 1900000004,
		"code": "arauto_guerra",
		"name": "Arauto da Guerra",
		"class": "paladin",
		"mesh_path": "res://assets/castle/npcs/castle_npc_arauto_guerra.glb",
		"pos": Vector3(-6.5, 1.5, -32.0),
		"look_at": Vector3(0.0, 1.5, 0.0),
		"role": "war",
	},
	{
		"id": 1900000005,
		"code": "guardiao_torre",
		"name": "Guardião da Torre",
		"class": "white_mage",
		"mesh_path": "res://assets/castle/npcs/castle_npc_guardiao_torre.glb",
		"pos": Vector3(6.5, 1.5, -32.0),
		"look_at": Vector3(0.0, 1.5, 0.0),
		"role": "tower",
	},
	{
		"id": 1900000006,
		"code": "mestre_guerra",
		"name": "Mestre Vanguarda",
		"title": "Mestre de Paladino & Guerreiro",
		"class": "paladin",
		"mesh_path": "res://assets/castle/npcs/castle_npc_mestre_vanguarda.glb",
		"pos": Vector3(-9.0, 1.5, 18.0),
		"look_at": Vector3(0.0, 1.5, 6.0),
		"role": "skill_trainer",
		"classes": ["paladin", "warrior"],
	},
	{
		"id": 1900000007,
		"code": "mestre_sombras",
		"name": "Mestre das Sombras",
		"title": "Mestre de Assassino & Arqueiro",
		"class": "assassin",
		"mesh_path": "res://assets/castle/npcs/castle_npc_mestre_sombras.glb",
		"pos": Vector3(0.0, 1.5, 20.0),
		"look_at": Vector3(0.0, 1.5, 6.0),
		"role": "skill_trainer",
		"classes": ["assassin", "archer"],
	},
	{
		"id": 1900000008,
		"code": "mestre_arcano",
		"name": "Mestre Arcano",
		"title": "Mestre de Mago Branco & Mago Negro",
		"class": "white_mage",
		"mesh_path": "res://assets/castle/npcs/castle_npc_mestre_arcano.glb",
		"pos": Vector3(9.0, 1.5, 18.0),
		"look_at": Vector3(0.0, 1.5, 6.0),
		"role": "skill_trainer",
		"classes": ["white_mage", "black_mage"],
	},
]

## South Gate 3D nation banners for the three fixed nations (docs/design/vision.md).
const SOUTH_BANNERS := [
	{"faction": "drakhar", "piece": "castle_flag_rocket", "pos": Vector3(-11.5, 0.0, 36.8), "yaw": 90.0},
	{"faction": "aethor", "piece": "castle_flag_arbone", "pos": Vector3(0.0, 0.0, 38.6), "yaw": 90.0},
	{"faction": "uni", "piece": "castle_flag_uni", "pos": Vector3(11.5, 0.0, 36.8), "yaw": 90.0},
]

## Flanking nation banners along the North Keep Terrace.
const KEEP_BANNERS := [
	{"faction": "drakhar", "piece": "castle_flag_rocket", "pos": Vector3(-11.5, 0.24, -33.5), "yaw": -90.0},
	{"faction": "aethor", "piece": "castle_flag_arbone", "pos": Vector3(0.0, 0.24, -33.5), "yaw": -90.0},
	{"faction": "uni", "piece": "castle_flag_uni", "pos": Vector3(11.5, 0.24, -33.5), "yaw": -90.0},
]

## Lit stone street braziers / lamp posts framing cross-avenues and gates.
const LAMP_POSITIONS := [
	Vector3(-5.8, 0.0, -19.0),
	Vector3(5.8, 0.0, -19.0),
	Vector3(-5.8, 0.0, 19.0),
	Vector3(5.8, 0.0, 19.0),
	Vector3(-21.0, 0.0, -5.2),
	Vector3(-21.0, 0.0, 5.2),
	Vector3(-12.5, 0.24, -36.5),
	Vector3(12.5, 0.24, -36.5),
	Vector3(-6.8, 0.0, 32.0),
	Vector3(6.8, 0.0, 32.0),
]

## Decorative planters & courtyard benches framing the Central Fountain plaza
## outside the 9.5m player spawn ring and clear of all avenues.
const PLAZA_BENCHES := [
	{"pos": Vector3(-12.0, 0.0, -12.0), "yaw": 45.0},
	{"pos": Vector3(12.0, 0.0, -12.0), "yaw": -45.0},
	{"pos": Vector3(-12.0, 0.0, 12.0), "yaw": 135.0},
	{"pos": Vector3(12.0, 0.0, 12.0), "yaw": -135.0},
]

## Merchant supply crates/barrels tucked beside the West Market Row stalls.
const MARKET_CRATES := [
	{"pos": Vector3(-34.8, 0.0, -14.2), "yaw": 20.0},
	{"pos": Vector3(-34.8, 0.0, 0.0), "yaw": 95.0},
	{"pos": Vector3(-34.8, 0.0, 14.2), "yaw": -35.0},
]


## Deterministic spawn position on the Central Fountain plaza ring so peers
## arriving in peacetime never overlap on top of the fountain or each other.
static func spawn_point(peer_id: int, faction: String = "aethor") -> Vector3:
	var base_angle := 0.0
	match faction:
		"aethor":
			base_angle = 0.0
		"drakhar":
			base_angle = TAU / 3.0
		"uni":
			base_angle = 2.0 * TAU / 3.0
	var spread := float(absi(peer_id) % 12) * 0.24
	var angle := base_angle + spread
	return Vector3(sin(angle) * SPAWN_RING_RADIUS, 1.5, cos(angle) * SPAWN_RING_RADIUS)


## Look up NPC spec by numeric pawn ID, or empty dict if not a Castle NPC.
static func npc_by_id(pawn_id: int) -> Dictionary:
	for row in NPCS:
		if int(row["id"]) == pawn_id:
			return row
	return {}


## Look up NPC spec by role ("shop", "auction", "arena", "war", "tower", "skill_trainer").
static func npc_by_role(role: String) -> Dictionary:
	for row in NPCS:
		if str(row["role"]) == role:
			return row
	return {}


## Look up NPC spec by code ("alquimista", "mestre_guerra", etc.), or empty dict.
static func npc_by_code(code: String) -> Dictionary:
	for row in NPCS:
		if str(row.get("code", "")) == code:
			return row
	return {}


static func is_castle_npc_id(pawn_id: int) -> bool:
	return not npc_by_id(pawn_id).is_empty()


## Points for the 8 boundary pillars surrounding the East Courtyard Duel Ring.
static func duel_pillar_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in DUEL_PILLAR_COUNT:
		# Leave a wide entrance gap facing west (-X) toward the plaza.
		var angle := (float(i) + 0.5) * (TAU / float(DUEL_PILLAR_COUNT))
		var p := Vector3(
			DUEL_RING_CENTER.x + cos(angle) * (DUEL_RING_RADIUS + 0.8),
			0.0,
			DUEL_RING_CENTER.z + sin(angle) * (DUEL_RING_RADIUS + 0.8)
		)
		pts.append(p)
	return pts
