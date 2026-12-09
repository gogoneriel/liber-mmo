extends Node3D
## A flying arrow or bolt (milestone 3). The server owns the flight: it
## steps the projectile on the simulation clock, blocks it on the arena
## walls and the relic plinth, and resolves the first enemy capsule it
## touches. Clients render smooth straight-line flight corrected by server
## syncs and never decide hits or damage.

const PLINTH_RADIUS := 3.0
const WALL_LIMIT := 49.0
const SYNC_INTERVAL := 1.0 / 20.0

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


func _ready() -> void:
	add_to_group("projectiles")
	var tint := FxLibrary.color_for_key(str(skill.get("key", "")))
	if FxLibrary.family_for(str(skill.get("key", ""))) == "":
		tint = Color(0.85, 0.6, 0.3) if str(skill.get("projectile", "bolt")) == "arrow" else Color(0.45, 0.2, 0.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission = tint
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 2.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var is_meteor := str(skill.get("key", "")) == "meteor"
	# 0 dart, 1 orb, 2 lance. Unset stays the dart, so arrows and skill bolts
	# keep the needle they already had.
	var shape := 0
	if not is_meteor:
		shape = int(posmod(int(skill.get("variant", 0)), 3))
	if shape != 1:
		var dart := MeshInstance3D.new()
		var box := BoxMesh.new()
		if is_meteor:
			box.size = Vector3(0.55, 0.55, 0.55)
		elif shape == 2:
			box.size = Vector3(0.14, 0.14, 1.8)
		else:
			box.size = Vector3(0.09, 0.09, 0.7)
		dart.mesh = box
		dart.rotation.y = atan2(dir.x, dir.z)
		dart.material_override = mat
		add_child(dart)
	# A hot glowing core riding the nose, so the shot reads at distance.
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var core_radius := 0.16
	if is_meteor:
		core_radius = 0.3
	elif shape == 1:
		core_radius = 0.42
	elif shape == 2:
		core_radius = 0.12
	sphere.radius = core_radius
	sphere.height = sphere.radius * 2.0
	core.mesh = sphere
	core.position = Vector3(0.0, 0.0, -0.9 if shape == 2 else -0.35)
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.95)
	core_mat.emission = tint
	core_mat.emission_enabled = true
	core_mat.emission_energy_multiplier = 4.0
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = core_mat
	add_child(core)
	if DisplayServer.get_name() != "headless" and not Game.autotest:
		# A long soft tail plus a real light on the shot. The orb's tail is
		# short and fat; the lance's is longer and tighter.
		var trail := GPUParticles3D.new()
		trail.amount = 20 if shape == 1 else (36 if shape == 2 else 28)
		trail.lifetime = 0.4 if shape == 1 else (0.9 if shape == 2 else 0.7)
		var process := ParticleProcessMaterial.new()
		process.direction = Vector3(0.0, 0.0, -1.0)
		process.spread = 18.0 if shape == 1 else (6.0 if shape == 2 else 10.0)
		process.initial_velocity_min = 0.3
		process.initial_velocity_max = 1.2
		process.gravity = Vector3.ZERO
		process.scale_min = 0.16 if shape == 1 else (0.05 if shape == 2 else 0.07)
		process.scale_max = 0.32 if shape == 1 else (0.1 if shape == 2 else 0.16)
		trail.process_material = process
		var puff := SphereMesh.new()
		puff.radius = 0.14 if shape == 1 else 0.07
		puff.height = puff.radius * 2.0
		trail.draw_pass_1 = puff
		trail.material_override = core_mat
		trail.emitting = true
		add_child(trail)
		FxLibrary.attach_light(self, tint, 1.6 if shape == 1 else 1.2, 7.0 if shape == 1 else 6.0)


func _process(delta: float) -> void:
	if Game.preview or (Game.is_server and multiplayer.is_server()):
		return
	var dt := minf(delta, 0.1)
	position += dir * speed * dt
	if _remote_has:
		var blend := 1.0 - exp(-18.0 * dt)
		position = position.lerp(_remote_target, blend)
		_remote_target += dir * speed * dt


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
	var blocked := absf(next_pos.x) >= WALL_LIMIT or absf(next_pos.z) >= WALL_LIMIT or Vector2(next_pos.x, next_pos.z).length() <= PLINTH_RADIUS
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
		if Game.are_allies(str(pawn.info.get("faction", "")), caster_faction):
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
