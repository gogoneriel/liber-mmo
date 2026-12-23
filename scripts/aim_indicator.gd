class_name AimIndicator
extends Node3D
## Client-side ground geometry for aiming and impact feedback (battle-feel
## addendum). The local pawn holds a skill key to see where the skill goes:
## a flight lane for shots, a range ring for instant enemy and dash skills,
## a circle for self areas, a sector for the Golpe. Everyone also sees a
## short Golpe arc flash on each accepted swing, a red wind-up sector under
## a charging training dummy, and a pulsing circle while an Explosive Arrow
## blast is pending. Flat generated meshes only; no new assets.
##
## Orientation: a pawn's facing vector is (sin(yaw), 0, cos(yaw)), which is
## local +Z under Godot's rotation.y = yaw. Sectors and lanes extend along +Z.

const GROUND_Y := 0.04


## Marker height on the floor under `world_y`. War stays at GROUND_Y.
## Tower floors and unified MMORPG dungeon/hunt/war bands sit at distinct Y planes,
## and a pawn's origin sits about 0.9 m above that surface.
static func floor_ground_y(world_y: float = 0.0) -> float:
	if Game.tower:
		var n := maxi(1, int(floor((world_y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
		return TowerData.floor_y(n) + GROUND_Y
	if Game.is_mmorpg_active() or absf(world_y) >= 50.0:
		var dec := DungeonRules.decode_y(world_y)
		if bool(dec.get("ok", false)):
			return DungeonRules.band_y(str(dec["dungeon_id"]), bool(dec["pvp"]), int(dec["floor"])) + GROUND_Y
		var zid := ZoneRules.zone_for_y(world_y)
		if zid == ZoneRules.ZONE_TOWER:
			var tn := maxi(1, int(floor((world_y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
			return TowerData.floor_y(tn) + GROUND_Y
		return ZoneRules.zone_y(zid) + GROUND_Y
	return GROUND_Y
const SEGMENTS := 48
const GOLD := Color(1.0, 0.85, 0.3)
const INVALID := Color(0.55, 0.55, 0.6)
const ALLY_GREEN := Color(0.5, 0.9, 0.6)
const TELEGRAPH_RED := Color(1.0, 0.28, 0.22)
const BLAST_RED := Color(1.0, 0.45, 0.2)
const FILL_ALPHA := 0.16
const RIM_ALPHA := 0.72
const FLASH_TIME := 0.28

var pawn: CharacterBody3D
var _mesh_node: MeshInstance3D
var _ally_mark: MeshInstance3D
var _blast_mark: MeshInstance3D
var _shape: Dictionary = {}
var _last_valid := -1


func setup(aim_pawn: CharacterBody3D) -> void:
	pawn = aim_pawn
	top_level = true
	var material := _indicator_material()
	_mesh_node = MeshInstance3D.new()
	_mesh_node.material_override = material
	add_child(_mesh_node)
	_ally_mark = MeshInstance3D.new()
	_ally_mark.top_level = true
	_ally_mark.material_override = material
	_ally_mark.mesh = _circle_mesh(0.55, ALLY_GREEN)
	_ally_mark.visible = false
	add_child(_ally_mark)
	_blast_mark = MeshInstance3D.new()
	_blast_mark.top_level = true
	_blast_mark.material_override = material
	_blast_mark.visible = false
	add_child(_blast_mark)
	visible = false


## Hold a skill: build the shape its dictionary describes.
func show_skill(skill: Dictionary) -> void:
	_shape = AimShapes.shape_for(skill)
	if _shape.is_empty():
		hide_all()
		return
	_last_valid = -1
	var blast_r := float(_shape.get("blast_radius", 0.0))
	if _shape.has("place"):
		_blast_mark.mesh = _circle_mesh(float(_shape["place"]), GOLD)
	elif blast_r > 0.0:
		_blast_mark.mesh = _circle_mesh(blast_r, BLAST_RED)
	else:
		_blast_mark.visible = false
	visible = true
	update_frame()


func hide_all() -> void:
	visible = false
	_shape = {}
	_ally_mark.visible = false
	_blast_mark.visible = false


## Per-frame: follow the pawn's ground position, aim the lane along the
## camera (or the marked enemy inside range), and rebuild only when the
## validity verdict changes.
func update_frame() -> void:
	if pawn == null or not is_instance_valid(pawn) or _shape.is_empty():
		return
	var deck := floor_ground_y(pawn.position.y)
	global_position = Vector3(pawn.position.x, deck, pawn.position.z)
	var kind := str(_shape.get("kind", ""))
	if kind == "lane":
		var lane_yaw: float = pawn._camera_aim_yaw()
		var blast_dist := float(_shape.get("range", 0.0))
		var aimed: CharacterBody3D = pawn._focus_pawn(true)
		if aimed != null and aimed != pawn \
				and str(aimed.info.get("faction", "")) != str(pawn.info.get("faction", "")):
			var flat := Vector2(aimed.position.x - pawn.position.x, aimed.position.z - pawn.position.z)
			if AimRules.in_skill_range(flat.length(), float(_shape.get("range", 0.0))):
				lane_yaw = atan2(flat.x, flat.y)
				blast_dist = flat.length()
		rotation = Vector3(0.0, lane_yaw, 0.0)
		if float(_shape.get("blast_radius", 0.0)) > 0.0:
			_blast_mark.visible = true
			_blast_mark.global_position = Vector3(
				pawn.position.x + sin(lane_yaw) * blast_dist,
				deck + 0.01,
				pawn.position.z + cos(lane_yaw) * blast_dist)
		else:
			_blast_mark.visible = false
	elif kind == "sector":
		rotation = Vector3(0.0, pawn.rotation.y, 0.0)
		_blast_mark.visible = false
	else:
		rotation = Vector3.ZERO
		if not _shape.has("place"):
			_blast_mark.visible = false
	if _shape.has("place"):
		_follow_place_mark()
	var verdict := _valid_now()
	if verdict != _last_valid or _mesh_node.mesh == null:
		_build(verdict)
		_last_valid = verdict
		if _shape.has("place"):
			var tint := GOLD if verdict == 1 else INVALID
			_blast_mark.mesh = _circle_mesh(float(_shape["place"]), tint)
	_update_ally_mark()


## 1 = the aim is good (gold), 0 = nobody valid inside (dim gray),
## 2 = ally-or-self skill (green).
func _valid_now() -> int:
	if _shape.has("place"):
		if _point_in_place_range(pawn._ground_under_cursor()):
			return 1
		var placed: CharacterBody3D = pawn._focus_pawn(true)
		if placed != null and AimRules.in_skill_range(pawn._flat_to(placed), float(_shape.get("place_range", 0.0))):
			return 1
		return 0
	var kind := str(_shape.get("kind", ""))
	if kind == "ring" and not bool(_shape.get("ally", false)):
		var aimed: CharacterBody3D = pawn._focus_pawn(true)
		if aimed != null and aimed != pawn \
				and str(aimed.info.get("faction", "")) != str(pawn.info.get("faction", "")) \
				and AimRules.in_skill_range(_flat_dist(aimed), float(_shape.get("radius", 0.0))):
			return 1
		return 0
	if bool(_shape.get("ally", false)):
		return 2
	return 1


func _flat_dist(other: CharacterBody3D) -> float:
	return Vector2(other.position.x - pawn.position.x, other.position.z - pawn.position.z).length()


## The effect circle follows the ground under the cursor. A leap draws it
## where the caster will land, `place_stop` metres short of that point.
func _follow_place_mark() -> void:
	var foe: CharacterBody3D = pawn._focus_pawn(true)
	if foe != null and AimRules.in_skill_range(pawn._flat_to(foe), float(_shape.get("place_range", 0.0))):
		_blast_mark.visible = true
		var landed := _place_landing(foe.position)
		_blast_mark.global_position = Vector3(landed.x, floor_ground_y(pawn.position.y) + 0.01, landed.z)
		return
	var hit: Vector3 = pawn._ground_under_cursor()
	if not hit.is_finite():
		_blast_mark.visible = false
		return
	_blast_mark.visible = true
	var center := _place_landing(hit)
	_blast_mark.global_position = Vector3(center.x, floor_ground_y(pawn.position.y) + 0.01, center.z)


func _place_landing(hit: Vector3) -> Vector3:
	var stop := float(_shape.get("place_stop", 0.0))
	var flat := Vector2(hit.x - pawn.position.x, hit.z - pawn.position.z)
	var dist := flat.length()
	if stop <= 0.0 or dist <= 0.05:
		return hit
	var land := maxf(0.0, dist - stop)
	var dir := flat / dist
	return Vector3(pawn.position.x + dir.x * land, 0.0, pawn.position.z + dir.y * land)


func _point_in_place_range(hit: Vector3) -> bool:
	if not hit.is_finite():
		return false
	var flat := Vector2(hit.x - pawn.position.x, hit.z - pawn.position.z)
	return AimRules.in_skill_range(flat.length(), float(_shape.get("place_range", 0.0)))


## The small green circle lands on the locked ally, or on the caster
## when the skill falls back to self.
func _update_ally_mark() -> void:
	if not bool(_shape.get("ally", false)):
		_ally_mark.visible = false
		return
	var target: CharacterBody3D = pawn
	var aimed: CharacterBody3D = pawn._focus_pawn(false)
	if aimed != null and aimed != pawn \
			and str(aimed.info.get("faction", "")) == str(pawn.info.get("faction", "")) \
			and _flat_dist(aimed) <= float(_shape.get("radius", 0.0)):
		target = aimed
	_ally_mark.visible = true
	_ally_mark.global_position = Vector3(target.position.x, floor_ground_y(target.position.y) + 0.01, target.position.z)


func _build(verdict: int) -> void:
	var base := GOLD
	if verdict == 0:
		base = INVALID
	elif verdict == 2:
		base = ALLY_GREEN
	var kind := str(_shape.get("kind", ""))
	var built := ArrayMesh.new()
	match kind:
		"sector":
			_sector_surface(built, float(_shape.get("radius", 0.0)),
				AimShapes.sector_half_angle(float(_shape.get("arc_dot", 0.5))), base)
		"lane":
			_lane_surface(built, float(_shape.get("range", 0.0)), float(_shape.get("width", 1.0)), base)
		"ring":
			_ring_surface(built, float(_shape.get("radius", 0.0)), base)
		_:
			_circle_surface(built, float(_shape.get("radius", 1.0)), base, Vector3.ZERO)
	_mesh_node.mesh = built


## ------------------------------------------------------------------ shared --

## One accepted Golpe, drawn as a short gold arc at the attacker's feet.
## The arc is the real Golpe geometry: range and facing straight from
## SkillData/CombatRules.
static func spawn_swing_flash(tree: SceneTree, pos: Vector3, yaw: float) -> void:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	var flash := ArcFlash.new(pos, yaw, SkillData.ATTACK_RANGE,
		AimShapes.sector_half_angle(SkillData.ATTACK_ARC_DOT))
	world.add_child(flash)


## The pulsing red circle under a pending Explosive Arrow blast.
static func spawn_blast_pending(tree: SceneTree, pos: Vector3, radius: float, delay: float) -> void:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	var node := BlastPending.new(pos, radius, delay)
	world.add_child(node)


## The circle a placed area leaves on the ground. `tag` replaces an older
## mark of the same name, so a new trap removes the one it replaces.
static func spawn_area_mark(tree: SceneTree, pos: Vector3, radius: float, seconds: float, tag := "") -> void:
	var world := tree.get_first_node_in_group("world")
	if world == null or radius <= 0.0:
		return
	if not tag.is_empty():
		clear_area_mark(tree, tag)
	var node := AreaMark.new(pos, radius, seconds)
	if not tag.is_empty():
		node.name = tag
	world.add_child(node)


static func clear_area_mark(tree: SceneTree, tag: String) -> void:
	if tag.is_empty():
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	var old := world.get_node_or_null(NodePath(tag))
	if old != null:
		old.queue_free()
	var old_fx := world.get_node_or_null(NodePath("fx_%s" % tag))
	if old_fx != null:
		old_fx.queue_free()


static func _indicator_material() -> ShaderMaterial:
	return FxShaders.aim_reticle_material(Color.WHITE, 2.0, 5.2)


static func _append_surface(mesh: ArrayMesh, primitive: int, points: Array, color: Color, close_loop := false) -> void:
	if points.size() < 2:
		return
	var tool := SurfaceTool.new()
	tool.begin(primitive)
	tool.set_color(color)
	for point in points:
		tool.add_vertex(point)
	if close_loop:
		tool.add_vertex(points[0])
	tool.commit(mesh)


## Triangles of a fan from `center` through consecutive rim points.
static func _fan_triangles(center: Vector3, rim: Array, closed := false) -> Array:
	var points: Array = []
	var count := rim.size() if closed else rim.size() - 1
	for i in count:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % rim.size()]
		points.append(center)
		points.append(a)
		points.append(b)
	return points


static func _arc_points(radius: float, from_angle: float, to_angle: float, inclusive := true, at := Vector3.ZERO) -> Array:
	var rim: Array = []
	var steps := SEGMENTS + 1 if inclusive else SEGMENTS
	for i in steps:
		var angle := from_angle + (to_angle - from_angle) * float(i) / float(SEGMENTS)
		rim.append(at + Vector3(sin(angle) * radius, 0.0, cos(angle) * radius))
	return rim


## Frontal sector centered on local +Z (angle 0 -> (0, 0, +1)).
static func _sector_surface(mesh: ArrayMesh, radius: float, half_angle: float, base: Color) -> void:
	var center := Vector3.ZERO
	var rim := _arc_points(radius, -half_angle, half_angle, true)
	_append_surface(mesh, Mesh.PRIMITIVE_TRIANGLES, _fan_triangles(center, rim, false), Color(base, FILL_ALPHA))
	var outline: Array = [center]
	outline.append_array(rim)
	outline.append(center)
	_append_surface(mesh, Mesh.PRIMITIVE_LINE_STRIP, outline, Color(base, RIM_ALPHA))


static func _circle_surface(mesh: ArrayMesh, radius: float, base: Color, at := Vector3.ZERO) -> void:
	var rim := _arc_points(radius, 0.0, TAU, false, at)
	_append_surface(mesh, Mesh.PRIMITIVE_TRIANGLES, _fan_triangles(at, rim, true), Color(base, FILL_ALPHA))
	_append_surface(mesh, Mesh.PRIMITIVE_LINE_STRIP, rim, Color(base, RIM_ALPHA), true)


static func _ring_surface(mesh: ArrayMesh, radius: float, base: Color) -> void:
	var inner := maxf(0.05, radius * 0.86)
	var outer_rim := _arc_points(radius, 0.0, TAU, false)
	var inner_rim := _arc_points(inner, 0.0, TAU, false)
	var points: Array = []
	for i in outer_rim.size():
		var oa: Vector3 = outer_rim[i]
		var ob: Vector3 = outer_rim[(i + 1) % outer_rim.size()]
		var ia: Vector3 = inner_rim[i]
		var ib: Vector3 = inner_rim[(i + 1) % inner_rim.size()]
		points.append_array([oa, ia, ib, oa, ib, ob])
	_append_surface(mesh, Mesh.PRIMITIVE_TRIANGLES, points, Color(base, FILL_ALPHA))
	_append_surface(mesh, Mesh.PRIMITIVE_LINE_STRIP, outer_rim, Color(base, RIM_ALPHA), true)
	_append_surface(mesh, Mesh.PRIMITIVE_LINE_STRIP, inner_rim, Color(base, RIM_ALPHA), true)


## Flight lane extending along local +Z from 0 to `range`.
static func _lane_surface(mesh: ArrayMesh, range: float, width: float, base: Color) -> void:
	var half_w := width / 2.0
	var corners := [
		Vector3(half_w, 0.0, 0.0),
		Vector3(-half_w, 0.0, 0.0),
		Vector3(-half_w, 0.0, range),
		Vector3(half_w, 0.0, range),
	]
	var points: Array = [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]
	_append_surface(mesh, Mesh.PRIMITIVE_TRIANGLES, points, Color(base, FILL_ALPHA))
	_append_surface(mesh, Mesh.PRIMITIVE_LINE_STRIP, corners, Color(base, RIM_ALPHA), true)


static func _circle_mesh(radius: float, color: Color) -> ArrayMesh:
	var built := ArrayMesh.new()
	_circle_surface(built, radius, color, Vector3.ZERO)
	return built


## A flat ring on the ground under a locked or hovered pawn.
static func ring_mesh(radius: float, color: Color) -> ArrayMesh:
	var built := ArrayMesh.new()
	_ring_surface(built, radius, color)
	return built


## ------------------------------------------------------------------ flashes --

## One fading Golpe arc, spawned at the attacker's feet on every accepted
## swing (preview directly, clients through sync_swing).
class ArcFlash:
	extends MeshInstance3D
	var _material: ShaderMaterial
	var _life := 0.0

	func _init(pos: Vector3, yaw: float, radius: float, half_angle: float) -> void:
		position = Vector3(pos.x, AimIndicator.floor_ground_y(pos.y), pos.z)
		rotation.y = yaw
		_material = AimIndicator._indicator_material()
		material_override = _material
		var built := ArrayMesh.new()
		AimIndicator._sector_surface(built, radius, half_angle, AimIndicator.GOLD)
		self.mesh = built

	func _ready() -> void:
		set_process(true)

	func _process(delta: float) -> void:
		_life += delta
		var left := 1.0 - _life / AimIndicator.FLASH_TIME
		if left <= 0.0:
			queue_free()
			return
		_material.set_shader_parameter("alpha_scale", left)


## The red shape a mob shows while its wind-up runs, with an inner fill
## sweeping from 0% to 100% over the wind-up duration so players can read
## exact impact timing and dodge out of sectors, dash lanes, and AoE rings.
class Telegraph:
	extends MeshInstance3D

	var _fill_node: MeshInstance3D
	var _fill_mat: ShaderMaterial
	var _duration := MobData.WINDUP_TIME
	var _elapsed := 0.0
	var _kind := "sector"
	var _radius := 0.0
	var _length := 0.0
	var _arc_dot := 0.5

	func _init(radius: float, arc_dot: float) -> void:
		top_level = true
		material_override = AimIndicator._indicator_material()
		_fill_node = MeshInstance3D.new()
		_fill_mat = AimIndicator._indicator_material()
		_fill_mat.set_shader_parameter("alpha_scale", 0.95)
		_fill_node.material_override = _fill_mat
		_fill_node.position = Vector3(0.0, 0.008, 0.0)
		add_child(_fill_node)
		_rebuild("sector", radius, radius, arc_dot)
		visible = false

	func _ready() -> void:
		set_process(true)

	func configure(kind: String, radius: float, length: float, arc_dot: float, duration: float, world_pos: Vector3, yaw: float, restart: bool = true) -> void:
		var safe_r := maxf(0.4, radius)
		var safe_l := maxf(0.5, length if length > 0.0 else safe_r)
		if kind != _kind or not is_equal_approx(safe_r, _radius) or not is_equal_approx(safe_l, _length) or not is_equal_approx(arc_dot, _arc_dot):
			_rebuild(kind, safe_r, safe_l, arc_dot)
		_duration = maxf(0.15, duration)
		if restart:
			_elapsed = 0.0
		global_position = Vector3(world_pos.x, AimIndicator.floor_ground_y(world_pos.y), world_pos.z)
		rotation = Vector3(0.0, yaw, 0.0)
		_apply_progress()

	func _rebuild(kind: String, radius: float, length: float, arc_dot: float) -> void:
		_kind = kind
		_radius = radius
		_length = length
		_arc_dot = arc_dot
		var outer := ArrayMesh.new()
		var inner := ArrayMesh.new()
		var fill_tint := Color(1.0, 0.42, 0.16)
		match kind:
			"lane":
				AimIndicator._lane_surface(outer, length, radius, AimIndicator.TELEGRAPH_RED)
				AimIndicator._lane_surface(inner, length, radius, fill_tint)
			"ring":
				AimIndicator._circle_surface(outer, radius, AimIndicator.TELEGRAPH_RED, Vector3.ZERO)
				AimIndicator._circle_surface(inner, radius, fill_tint, Vector3.ZERO)
			_:
				var half := AimShapes.sector_half_angle(arc_dot)
				AimIndicator._sector_surface(outer, radius, half, AimIndicator.TELEGRAPH_RED)
				AimIndicator._sector_surface(inner, radius, half, fill_tint)
		self.mesh = outer
		_fill_node.mesh = inner

	func _process(delta: float) -> void:
		if not visible:
			return
		_elapsed = minf(_duration, _elapsed + delta)
		_apply_progress()

	func _apply_progress() -> void:
		var t := clampf(_elapsed / maxf(0.05, _duration), 0.08, 1.0)
		if _kind == "lane":
			_fill_node.scale = Vector3(1.0, 1.0, t)
		else:
			_fill_node.scale = Vector3(t, 1.0, t)
		if _fill_mat != null:
			var hot := 0.65 + 0.55 * t
			_fill_mat.set_shader_parameter("alpha_scale", hot)


## The pulsing red circle where an Explosive Arrow will detonate, from the
## moment the arrow sticks until the blast resolves.
class BlastPending:
	extends MeshInstance3D
	var _delay: float
	var _life := 0.0

	func _init(pos: Vector3, radius: float, delay: float) -> void:
		position = Vector3(pos.x, AimIndicator.floor_ground_y(pos.y), pos.z)
		_delay = maxf(0.05, delay)
		material_override = AimIndicator._indicator_material()
		var built := ArrayMesh.new()
		AimIndicator._circle_surface(built, radius, AimIndicator.BLAST_RED, Vector3.ZERO)
		self.mesh = built

	func _ready() -> void:
		set_process(true)

	func _process(delta: float) -> void:
		_life += delta
		if _life >= _delay:
			queue_free()
			return
		var pulse := 1.0 + 0.08 * sin(_life * 12.0)
		scale = Vector3(pulse, 1.0, pulse)
		var fade := 1.0 - 0.35 * (_life / _delay)
		(material_override as ShaderMaterial).set_shader_parameter("alpha_scale", fade)


## The gold circle an area skill leaves where it resolved. It stays for the
## effect (silence, stun, blind, sleep) or a short beat when the hit is instant.
class AreaMark:
	extends MeshInstance3D
	var _seconds: float
	var _life := 0.0

	func _init(pos: Vector3, radius: float, seconds: float) -> void:
		position = Vector3(pos.x, AimIndicator.floor_ground_y(pos.y), pos.z)
		_seconds = maxf(0.2, seconds)
		var mat := AimIndicator._indicator_material()
		mat.set_shader_parameter("alpha_scale", 0.55)
		material_override = mat
		var built := ArrayMesh.new()
		AimIndicator._circle_surface(built, radius, AimIndicator.GOLD, Vector3.ZERO)
		self.mesh = built

	func _ready() -> void:
		set_process(true)

	func _process(delta: float) -> void:
		_life += delta
		if _life >= _seconds:
			queue_free()
			return
		var pulse := 1.0 + 0.04 * sin(_life * 8.0)
		scale = Vector3(pulse, 1.0, pulse)
