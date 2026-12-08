class_name BloodFx
extends RefCounted
## Requiem-style blood for physical hits. Directional spurts, a capped set of
## ground splats, a heavier spray on a crit, and a pool when the hit kills.
## Client-only. Headless and the autotest never spawn a node.

const MAX_SPLATS := 20
const SPLAT_LIFE := 6.0
const BLOOD := Color(0.42, 0.02, 0.03)
const BLOOD_DARK := Color(0.22, 0.01, 0.02)

static var _splats: Array[Node3D] = []


static func spurt(tree: SceneTree, at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	if tree == null or DisplayServer.get_name() == "headless" or Game.autotest:
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		world = tree.current_scene
	if world == null:
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(0.0, 0.0, 1.0)
	flat = flat.normalized()
	_burst(world, at + Vector3(0.0, 1.05, 0.0), flat, 1.3)
	if crit:
		_burst(world, at + Vector3(0.0, 1.15, 0.0), flat, 2.1)
	if crit or killed:
		# The heavy beat: one more big gush from the wound.
		_burst(world, at + Vector3(0.0, 0.95, 0.0), flat, 2.6)
	_splat(world, Vector3(at.x, 0.04, at.z), 0.55 if crit else 0.35)
	# Satellite splats dragged along the swing direction.
	for i in (3 if crit else 2):
		var drag := flat * (0.7 + 0.55 * float(i)) + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
		_splat(world, Vector3(at.x, 0.035, at.z) + drag, (0.2 - 0.05 * float(i)) * (1.4 if crit else 1.0))
	if killed:
		_pool(world, Vector3(at.x, 0.03, at.z))


static func _burst(parent: Node, at: Vector3, flat: Vector3, scale: float) -> void:
	var particles := GPUParticles3D.new()
	particles.position = at
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = int(64 * scale)
	particles.lifetime = 0.55
	particles.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 3, 6))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(flat.x, 0.55, flat.z)
	process.spread = 26.0
	process.initial_velocity_min = 3.2 * scale
	process.initial_velocity_max = 7.5 * scale
	process.gravity = Vector3(0.0, -12.0, 0.0)
	process.scale_min = 0.07
	process.scale_max = 0.14 * scale
	process.damping_min = 0.4
	process.damping_max = 1.2
	particles.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	particles.draw_pass_1 = drop
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BLOOD
	mat.emission_enabled = true
	mat.emission = BLOOD_DARK
	mat.emission_energy_multiplier = 0.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particles.material_override = mat
	parent.add_child(particles)
	particles.emitting = true
	var timer := parent.get_tree().create_timer(0.9)
	timer.timeout.connect(particles.queue_free)


static func _splat(parent: Node, at: Vector3, radius: float) -> void:
	while _splats.size() >= MAX_SPLATS:
		var oldest: Node3D = _splats.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.15
	mesh.height = 0.01
	disc.mesh = mesh
	disc.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(BLOOD_DARK.r, BLOOD_DARK.g, BLOOD_DARK.b, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material_override = mat
	parent.add_child(disc)
	_splats.append(disc)
	var life := SPLAT_LIFE
	var born := Time.get_ticks_msec()
	disc.set_meta("born", born)
	disc.set_meta("life", life)
	# Fade is driven by a tiny helper so the splat does not need its own script file.
	var fader := Node.new()
	fader.set_script(load("res://scripts/blood_fade.gd"))
	disc.add_child(fader)


static func _pool(parent: Node, at: Vector3) -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.15
	mesh.bottom_radius = 0.2
	mesh.height = 0.012
	disc.mesh = mesh
	disc.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.01, 0.02, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material_override = mat
	parent.add_child(disc)
	var fader := Node.new()
	fader.set_script(load("res://scripts/blood_fade.gd"))
	fader.set("grow", true)
	disc.add_child(fader)
