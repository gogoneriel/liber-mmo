extends Node3D
## A flying arrow or bolt (milestone 3). The server owns the flight: it
## steps the projectile on the simulation clock, blocks it on the arena
## walls and the relic plinth, and resolves the first enemy capsule it
## touches. Clients render smooth straight-line flight corrected by server
## syncs and never decide hits or damage.

const PLINTH_RADIUS := 3.0
const WALL_LIMIT := 49.0
const SYNC_INTERVAL := 1.0 / 20.0
const RIBBON_POINTS := 12

var proj_id := 0
var caster_id := -1
var caster_name := ""
var caster_faction := ""
var dir := Vector3.FORWARD
var speed := 20.0
var remaining := 0.0
var skill := {}

var _remote_target := Vector3.ZERO
var _remote_has := false
var _sync_accum := 0.0
var _spin_node: Node3D
var _spin_rate := 0.0
var _ribbon_mesh: ImmediateMesh
var _ribbon_points: Array[Vector3] = []
var _ribbon_width := 0.16


func _ready() -> void:
	add_to_group("projectiles")
	var key := str(skill.get("key", ""))
	var evo := str(skill.get("evolution", ""))
	var kind := str(skill.get("projectile", "bolt"))
	var pal := FxLibrary.palette_for(key, evo)
	if FxLibrary.family_for(key) == "":
		if kind == "arrow":
			pal = FxPalettes.for_class("archer")
		else:
			pal = FxPalettes.for_class("black_mage")
	var core: Color = pal["core"]
	var mid: Color = pal["mid"]
	var rim: Color = pal["rim"]
	var accent: Color = pal["accent"]
	var yaw := atan2(dir.x, dir.z)
	var shape := int(posmod(int(skill.get("variant", 0)), 3))
	var quiet := DisplayServer.get_name() == "headless" or Game.autotest

	if key == "crescent_cut":
		# Giant tilted flying crimson crescent slash wave cleaving the air!
		var holder := Node3D.new()
		holder.rotation = Vector3(0.16, yaw, 0.35)
		add_child(holder)
		var wave := MeshInstance3D.new()
		wave.mesh = FxBuilders.crescent_mesh(0.75, 2.45, 2.45, 24)
		wave.material_override = FxShaders.slash_material(core, mid, rim, 5.4, 0.1, 0.98)
		wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(wave)
		var inner := MeshInstance3D.new()
		inner.mesh = FxBuilders.crescent_mesh(1.1, 2.25, 2.1, 18)
		inner.material_override = FxBuilders.hdr_mat(core, 0.92, 5.0)
		holder.add_child(inner)
		_ribbon_width = 0.55
		if not quiet:
			_add_trail_particles(accent, 42, 0.45, 0.3, 1.4, 0.12, 0.24, true, 4.8)
			FxLibrary.attach_light(self, mid, 4.2, 12.0, FxLibrary.PRIO_ULTIMATE)
	elif key == "pinning_shot":
		# Hyper-velocity emerald piercing energy lance arrow.
		var arr := MeshInstance3D.new()
		arr.mesh = FxBuilders.arrow_mesh(1.85, 0.24)
		arr.rotation.y = yaw
		arr.material_override = FxBuilders.hdr_mat(core, 0.98, 4.8)
		add_child(arr)
		var sheath := MeshInstance3D.new()
		sheath.mesh = FxBuilders.open_cylinder(0.03, 0.22, 2.1, 12)
		sheath.rotation = Vector3(PI * 0.5, yaw, 0.0)
		sheath.material_override = FxShaders.beam_material(core, mid, rim, 4.4, 0.88, 10.0, 3.0)
		add_child(sheath)
		_ribbon_width = 0.22
		if not quiet:
			_add_trail_particles(accent, 34, 0.55, 0.3, 1.5, 0.08, 0.16, true, 4.4)
			FxLibrary.attach_light(self, mid, 2.4, 8.5, FxLibrary.PRIO_SKILL)
	elif kind == "arrow" or key == "golpe_arrow":
		# Sculpted 3D fletched arrow with luminous broadhead tip.
		var arr := MeshInstance3D.new()
		arr.mesh = FxBuilders.arrow_mesh(1.3, 0.16)
		arr.rotation.y = yaw
		arr.material_override = FxBuilders.hdr_mat(core.lerp(mid, 0.45), 0.96, 3.4)
		add_child(arr)
		_ribbon_width = 0.12
		if not quiet:
			_add_trail_particles(mid, 20, 0.42, 0.2, 0.9, 0.05, 0.11, true, 3.6)
			FxLibrary.attach_light(self, mid, 1.4, 6.0, FxLibrary.PRIO_SPARK)
	elif key == "dark_bolt":
		# Crackling void plasma orb (+ magma fire / jagged frost crystal on evolution).
		var core_orb := MeshInstance3D.new()
		if evo == "ice":
			core_orb.mesh = FxBuilders.blade_shard_mesh(1.45, 0.34)
			core_orb.rotation = Vector3(PI * 0.5, yaw, 0.0)
		else:
			var sph := SphereMesh.new()
			sph.radius = 0.38
			sph.height = 0.76
			core_orb.mesh = sph
		core_orb.material_override = FxShaders.dissolve_material(core, mid, rim, 5.0, 0.96, true, 0.1, 4.2)
		add_child(core_orb)
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(1.15)
		ring.material_override = FxShaders.rune_ring_material(core, accent, rim, 4.2, 0.85, false, 6.0)
		add_child(ring)
		_spin_node = ring
		_spin_rate = 8.0
		_ribbon_width = 0.26
		if not quiet:
			_add_trail_particles(accent, 34, 0.52, 0.3, 1.4, 0.09, 0.2, evo != "fire", 4.6)
			FxLibrary.attach_light(self, mid, 2.8, 9.5, FxLibrary.PRIO_SKILL)
	else:
		# Mage Golpe school bolts: 0 = crystal dart, 1 = arcane orb, 2 = magic lance.
		if shape == 1:
			var orb := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.38
			sph.height = 0.76
			orb.mesh = sph
			orb.material_override = FxShaders.energy_dome_material(core, mid, rim, 4.6, 0.94, 7.0)
			add_child(orb)
			var inner := MeshInstance3D.new()
			var isph := SphereMesh.new()
			isph.radius = 0.2
			isph.height = 0.4
			inner.mesh = isph
			inner.material_override = FxBuilders.hdr_mat(core, 0.98, 5.0)
			add_child(inner)
			_ribbon_width = 0.24
		elif shape == 2:
			var lance := MeshInstance3D.new()
			lance.mesh = FxBuilders.blade_shard_mesh(1.85, 0.22)
			lance.rotation = Vector3(PI * 0.5, yaw, 0.0)
			lance.material_override = FxShaders.beam_material(core, mid, rim, 4.8, 0.96, 8.0, 2.0)
			add_child(lance)
			_ribbon_width = 0.15
		else:
			var dart := MeshInstance3D.new()
			dart.mesh = FxBuilders.blade_shard_mesh(1.05, 0.2)
			dart.rotation = Vector3(PI * 0.5, yaw, 0.0)
			dart.material_override = FxBuilders.hdr_mat(core.lerp(mid, 0.4), 0.96, 4.2)
			add_child(dart)
			_ribbon_width = 0.16
		if not quiet:
			_add_trail_particles(mid, 22 if shape == 1 else 28, 0.45, 0.25, 1.1, 0.06, 0.16, shape == 2, 4.0)
			FxLibrary.attach_light(self, mid, 2.0 if shape == 1 else 1.5, 7.5 if shape == 1 else 6.0, FxLibrary.PRIO_SPARK)

	if not quiet:
		_build_ribbon(core, mid)


func _build_ribbon(core: Color, mid: Color) -> void:
	_ribbon_mesh = ImmediateMesh.new()
	var rib := MeshInstance3D.new()
	rib.mesh = _ribbon_mesh
	rib.top_level = true
	rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rib.material_override = FxShaders.ribbon_material(core, mid, 4.0, 0.9)
	add_child(rib)


func _add_trail_particles(tint: Color, count: int, life: float, smin: float, smax: float, scale_min: float, scale_max: float, spark: bool, energy: float) -> void:
	var trail := GPUParticles3D.new()
	trail.amount = count
	trail.lifetime = life
	var process := ParticleProcessMaterial.new()
	process.direction = -dir
	process.spread = 16.0
	process.initial_velocity_min = smin
	process.initial_velocity_max = smax
	process.gravity = Vector3.ZERO
	process.scale_min = scale_min
	process.scale_max = scale_max
	if spark:
		process.particle_flag_align_y = true
	trail.process_material = process
	if spark:
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.26, 0.05)
		trail.draw_pass_1 = box
	else:
		var puff := SphereMesh.new()
		puff.radius = 0.1
		puff.height = 0.2
		trail.draw_pass_1 = puff
	trail.material_override = FxBuilders.hdr_mat(tint, 0.92, energy)
	trail.emitting = true
	add_child(trail)


func _process(delta: float) -> void:
	if _spin_node != null and is_instance_valid(_spin_node):
		_spin_node.rotate_x(_spin_rate * delta)
		_spin_node.rotate_z(_spin_rate * 0.7 * delta)
	if _ribbon_mesh != null:
		_update_ribbon()
	if Game.preview or (Game.is_server and multiplayer.is_server()):
		return
	var dt := minf(delta, 0.1)
	position += dir * speed * dt
	if _remote_has:
		var blend := 1.0 - exp(-18.0 * dt)
		position = position.lerp(_remote_target, blend)
		_remote_target += dir * speed * dt


func _update_ribbon() -> void:
	var head := global_position
	if _ribbon_points.is_empty() or _ribbon_points[0].distance_to(head) > 0.08:
		_ribbon_points.push_front(head)
		if _ribbon_points.size() > RIBBON_POINTS:
			_ribbon_points.pop_back()
	_ribbon_mesh.clear_surfaces()
	if _ribbon_points.size() < 2:
		return
	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := float(_ribbon_points.size() - 1)
	for i in _ribbon_points.size():
		var t := float(i) / maxf(1.0, n)
		var fade := 1.0 - t
		var side := Vector3.RIGHT
		if i + 1 < _ribbon_points.size():
			var along := _ribbon_points[i] - _ribbon_points[i + 1]
			if along.length_squared() > 0.0001:
				side = along.normalized().cross(Vector3.UP)
				side = Vector3.RIGHT if side.length_squared() < 0.01 else side.normalized()
		var half := side * _ribbon_width * fade
		_ribbon_mesh.surface_set_color(Color(1.0, 1.0, 1.0, fade))
		_ribbon_mesh.surface_set_uv(Vector2(t, 0.0))
		_ribbon_mesh.surface_add_vertex(_ribbon_points[i] + half)
		_ribbon_mesh.surface_set_uv(Vector2(t, 1.0))
		_ribbon_mesh.surface_add_vertex(_ribbon_points[i] - half)
	_ribbon_mesh.surface_end()


func _physics_process(delta: float) -> void:
	if Game.preview:
		# Preview parity: nothing drives the server frame, so the projectile
		# flies itself with the same step function.
		_server_flight(minf(delta, 0.1), Game.clock())


## One flight step. Walls, the plinth and the max range despawn the shot;
## the whole step sweeps, and the first living enemy capsule it touches
## resolves the payload. Servers fly the shot and sync; preview flies it
## locally with nothing to tell.
func _server_flight(capped: float, now: float) -> void:
	if not Game.preview and not (Game.is_server and multiplayer.is_server()):
		return
	var step := dir * speed * capped
	var next_pos := position + step
	remaining -= step.length()
	var blocked := absf(next_pos.x) >= WALL_LIMIT or absf(next_pos.z) >= WALL_LIMIT \
		or (not Game.tower and Vector2(next_pos.x, next_pos.z).length() <= PLINTH_RADIUS)
	if remaining <= 0.0 or blocked:
		# A click-placed burst ends on the ground point even when no body
		# stood there. A wall stops it short of that point.
		if bool(skill.get("placed", false)) and skill.has("blast_radius"):
			var at := position if blocked else next_pos
			_explode_placed(at, now)
		_despawn_self()
		return
	# The segment from the last position to the next one tests, so a fast
	# arrow cannot skip a body between two frames: the capsule (0.4) plus
	# the shot sphere (0.5) is the meeting distance.
	var from_xz := Vector2(position.x, position.z)
	var next_xz := Vector2(next_pos.x, next_pos.z)
	for node in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var pawn := node as CharacterBody3D
		if pawn.owner_id == caster_id or not pawn.alive or pawn._is_bystander():
			continue
		if not Game.can_pawns_harm(caster_id, caster_faction, pawn.owner_id, str(pawn.info.get("faction", ""))):
			continue
		if AimRules.segment_hits_pawn(from_xz, next_xz, Vector2(pawn.position.x, pawn.position.z)):
			pawn.projectile_hit(skill, caster_id, caster_name, caster_faction, next_pos, now)
			_despawn_self()
			return
	position = next_pos
	if Game.preview:
		return
	_sync_accum += capped
	if _sync_accum >= SYNC_INTERVAL:
		_sync_accum = 0.0
		Game.broadcast_projectile_pos(proj_id, position)


func _despawn_self() -> void:
	if not Game.preview and Game.is_server and multiplayer.is_server() and proj_id > 0:
		Game.broadcast_despawn_projectile(proj_id)
	queue_free()


func _explode_placed(at: Vector3, now: float) -> void:
	for node in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var pawn := node as CharacterBody3D
		if pawn.owner_id == caster_id:
			pawn.projectile_ground_blast(skill, at, now)
			return


func apply_sync_pos(pos: Vector3) -> void:
	_remote_target = pos
	_remote_has = true
