class_name WarCastleLayout
extends RefCounted
## Pure spatial constants and collider/spawn helpers for the 2-ring Castle
## Battle map shared by Solo Preview, Demo War Room, and real ZONE_WAR:
##   - Inner Main Square (±45m / 90m x 90m): clean war plaza with central
##     Relic Altar, stone cross-avenues, monumental North Keep (-Z), and
##     3 passable inner gates (West -X, South +Z, East +X).
##   - Outer Castle Bailey Ring (±95m / 190m x 190m): full walkable outer
##     perimeter with 3 equidistant nation bases and delivery altars:
##       * Rocket (drakhar, orange) — West (-X)
##       * Arbone (aethor, blue)    — South (+Z)
##       * Uni    (uni, pink)       — East (+X)
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const INNER_HALF_EXTENT := 45.0
const OUTER_HALF_EXTENT := 95.0
const WALL_HEIGHT := 7.0
const WALL_THICKNESS := 2.4

const GATE_OPENING_HALF_WIDTH := 5.2
const GATE_PILLAR_THICKNESS := 3.6
const GATE_PILLAR_WIDTH := 4.0

const RELIC_PEDESTAL_POS := Vector3(0.0, 0.0, 0.0)
const RELIC_PEDESTAL_RADIUS := 3.0
const BASE_ALTAR_RADIUS := 4.5
const LOBBY_SPAWN_RING_RADIUS := 12.0

const GATES := [
	{
		"id": "west",
		"faction": "drakhar",
		"pos": Vector3(-46.0, 0.0, 0.0),
		"yaw": 0.0,
		"axis": "x",
	},
	{
		"id": "south",
		"faction": "aethor",
		"pos": Vector3(0.0, 0.0, 46.0),
		"yaw": 90.0,
		"axis": "z",
	},
	{
		"id": "east",
		"faction": "uni",
		"pos": Vector3(46.0, 0.0, 0.0),
		"yaw": 180.0,
		"axis": "x",
	},
]

const NATION_BASES := {
	"drakhar": {
		"gate_id": "west",
		"altar_pos": Vector3(-74.0, 0.0, 0.0),
		"spawn_center": Vector3(-82.0, 1.5, 0.0),
		"spread_axis": Vector3(0.0, 0.0, 1.0),
		"face_yaw": PI * 0.5,
		"banner_piece": "castle_flag_rocket",
	},
	"aethor": {
		"gate_id": "south",
		"altar_pos": Vector3(0.0, 0.0, 74.0),
		"spawn_center": Vector3(0.0, 1.5, 82.0),
		"spread_axis": Vector3(1.0, 0.0, 0.0),
		"face_yaw": PI,
		"banner_piece": "castle_flag_arbone",
	},
	"uni": {
		"gate_id": "east",
		"altar_pos": Vector3(74.0, 0.0, 0.0),
		"spawn_center": Vector3(82.0, 1.5, 0.0),
		"spread_axis": Vector3(0.0, 0.0, 1.0),
		"face_yaw": -PI * 0.5,
		"banner_piece": "castle_flag_uni",
	},
}

## Inner plaza lamp braziers framing the 3 gate avenues and central Relic Altar.
const INNER_LAMPS := [
	Vector3(-5.8, 0.0, -19.0),
	Vector3(5.8, 0.0, -19.0),
	Vector3(-5.8, 0.0, 19.0),
	Vector3(5.8, 0.0, 19.0),
	Vector3(-19.0, 0.0, -5.8),
	Vector3(-19.0, 0.0, 5.8),
	Vector3(19.0, 0.0, -5.8),
	Vector3(19.0, 0.0, 5.8),
	Vector3(-6.8, 0.0, 34.0),
	Vector3(6.8, 0.0, 34.0),
	Vector3(-34.0, 0.0, -6.8),
	Vector3(-34.0, 0.0, 6.8),
	Vector3(34.0, 0.0, -6.8),
	Vector3(34.0, 0.0, 6.8),
]


static func normalize_faction(faction: String) -> String:
	return faction if NATION_BASES.has(faction) else "aethor"


static func base_spec(faction: String) -> Dictionary:
	return NATION_BASES[normalize_faction(faction)]


static func spawn_point(peer_id: int, faction: String = "aethor", base_y: float = 0.0) -> Vector3:
	var spec := base_spec(faction)
	var center: Vector3 = spec["spawn_center"]
	var axis: Vector3 = spec["spread_axis"]
	var slots: Array[int] = [0, 1, -1, 2, -2, 3, -3]
	var idx := absi(peer_id - 1) % slots.size()
	var slot := slots[idx]
	var row := int(absi(peer_id - 1) / slots.size()) % 2
	var inward := Vector3(-signf(center.x), 0.0, -signf(center.z))
	return Vector3(center.x, base_y + center.y, center.z) + axis * (float(slot) * 1.6) + inward * (float(row) * 2.4)


static func spawn_yaw(faction: String = "aethor") -> float:
	return float(base_spec(faction).get("face_yaw", PI))


static func lobby_spawn_point(peer_id: int, base_y: float = 0.0) -> Vector3:
	var angle := float(absi(peer_id) % 16) * (TAU / 16.0)
	return Vector3(sin(angle) * LOBBY_SPAWN_RING_RADIUS, base_y + 1.5, cos(angle) * LOBBY_SPAWN_RING_RADIUS)


static func base_altar_pos(faction: String, base_y: float = 0.0) -> Vector3:
	var p: Vector3 = base_spec(faction)["altar_pos"]
	return Vector3(p.x, base_y, p.z)


static func in_nation_altar(pos: Vector3, faction: String, base_y: float = 0.0) -> bool:
	var altar := base_altar_pos(faction, base_y)
	return Vector2(pos.x - altar.x, pos.z - altar.z).length() <= BASE_ALTAR_RADIUS


static func is_inside_outer_bounds(pos: Vector3) -> bool:
	return absf(pos.x) <= OUTER_HALF_EXTENT and absf(pos.z) <= OUTER_HALF_EXTENT


static func is_inside_inner_square(pos: Vector3) -> bool:
	return absf(pos.x) <= INNER_HALF_EXTENT and absf(pos.z) <= INNER_HALF_EXTENT


## Authoritative inner-curtain wall box colliders: [center: Vector3, size: Vector3].
## North wall (-Z) is solid; South (+Z), West (-X), and East (+X) walls split
## cleanly around GATE_OPENING_HALF_WIDTH so pawns walk freely through all 3 gates.
static func inner_wall_collider_boxes() -> Array:
	var h := INNER_HALF_EXTENT
	var g := GATE_OPENING_HALF_WIDTH
	var span := h - g
	var mid := g + span * 0.5
	var y := 3.2
	var wy := 6.4
	var t := 2.2
	return [
		# Solid North wall (-Z)
		[Vector3(0.0, y, -h - 1.0), Vector3(h * 2.0 + 4.0, wy, t)],
		# Split South wall (+Z) around South Gate (x in [-g, g])
		[Vector3(-mid, y, h + 1.0), Vector3(span + 2.0, wy, t)],
		[Vector3(mid, y, h + 1.0), Vector3(span + 2.0, wy, t)],
		# Split West wall (-X) around West Gate (z in [-g, g])
		[Vector3(-h - 1.0, y, -mid), Vector3(t, wy, span + 2.0)],
		[Vector3(-h - 1.0, y, mid), Vector3(t, wy, span + 2.0)],
		# Split East wall (+X) around East Gate (z in [-g, g])
		[Vector3(h + 1.0, y, -mid), Vector3(t, wy, span + 2.0)],
		[Vector3(h + 1.0, y, mid), Vector3(t, wy, span + 2.0)],
	]


## Gatehouse side-pillar colliders flanking each open 9.2m arch without blocking the center lane.
static func gate_pillar_collider_boxes() -> Array:
	var g := GATE_OPENING_HALF_WIDTH
	var pw := GATE_PILLAR_WIDTH
	var pt := GATE_PILLAR_THICKNESS
	var off := g + pw * 0.5
	var h := INNER_HALF_EXTENT + 1.0
	return [
		# South Gate flanking pillars
		[Vector3(-off, 4.0, h), Vector3(pw, 8.0, pt)],
		[Vector3(off, 4.0, h), Vector3(pw, 8.0, pt)],
		# West Gate flanking pillars
		[Vector3(-h, 4.0, -off), Vector3(pt, 8.0, pw)],
		[Vector3(-h, 4.0, off), Vector3(pt, 8.0, pw)],
		# East Gate flanking pillars
		[Vector3(h, 4.0, -off), Vector3(pt, 8.0, pw)],
		[Vector3(h, 4.0, off), Vector3(pt, 8.0, pw)],
	]


## Outer fortress perimeter wall box colliders enclosing the ±95m outer bailey ring.
static func outer_wall_collider_boxes() -> Array:
	var oh := OUTER_HALF_EXTENT
	var full := oh * 2.0 + 4.0
	return [
		[Vector3(0.0, 3.6, -oh - 1.2), Vector3(full, 7.2, 2.4)],
		[Vector3(0.0, 3.6, oh + 1.2), Vector3(full, 7.2, 2.4)],
		[Vector3(-oh - 1.2, 3.6, 0.0), Vector3(2.4, 7.2, full)],
		[Vector3(oh + 1.2, 3.6, 0.0), Vector3(2.4, 7.2, full)],
	]


## True if `pos` (with pawn capsule `radius`) does not intersect any inner wall or gate pillar box.
static func point_clear_of_inner_walls(pos: Vector3, radius: float = 0.4) -> bool:
	var boxes := inner_wall_collider_boxes()
	boxes.append_array(gate_pillar_collider_boxes())
	for b in boxes:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		var hx := s.x * 0.5 + radius
		var hz := s.z * 0.5 + radius
		if absf(pos.x - c.x) < hx and absf(pos.z - c.z) < hz:
			return false
	return true
