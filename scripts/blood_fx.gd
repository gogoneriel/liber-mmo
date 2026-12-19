class_name BloodFx
extends RefCounted
## Requiem-style blood for physical hits. Directional spurts, a capped set of
## pooled ground splats, a heavier spray on a crit, and a pooled death pool.
## Uses shared materials/meshes and a fixed GPUParticles3D ring buffer so
## combat hits never trigger runtime shader-compile hitches or GC churn.
## Client-only. Headless and the autotest never spawn a node.

const MAX_SPLATS := 20
const MAX_POOLS := 6
const MAX_BURSTS := 12
const SPLAT_LIFE := 6.0
const BLOOD := Color(0.42, 0.02, 0.03)
const BLOOD_DARK := Color(0.22, 0.01, 0.02)

static var _splats: Array[Node3D] = []
static var _pools: Array[Node3D] = []
static var _bursts: Array[GPUParticles3D] = []
static var _burst_cursor := 0
static var _splat_cursor := 0
static var _pool_cursor := 0
static var _pool_world_id := 0

static var _drop_mesh: SphereMesh
static var _drop_mat: StandardMaterial3D
static var _splat_mesh: CylinderMesh
static var _pool_mesh: CylinderMesh
static var _splat_mat: StandardMaterial3D
static var _pool_mat: StandardMaterial3D
static var _fade_script: Script


static func _ensure_shared_resources() -> void:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.06
		_drop_mesh.height = 0.12
		_drop_mesh.radial_segments = 8
		_drop_mesh.rings = 4
	if _drop_mat == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.albedo_color = BLOOD
		_drop_mat.emission_enabled = true
		_drop_mat.emission = BLOOD_DARK
		_drop_mat.emission_energy_multiplier = 0.6
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _splat_mesh == null:
		_splat_mesh = CylinderMesh.new()
		_splat_mesh.top_radius = 1.0
		_splat_mesh.bottom_radius = 1.15
		_splat_mesh.height = 0.01
		_splat_mesh.radial_segments = 12
	if _pool_mesh == null:
		_pool_mesh = CylinderMesh.new()
		_pool_mesh.top_radius = 0.15
		_pool_mesh.bottom_radius = 0.2
		_pool_mesh.height = 0.012
		_pool_mesh.radial_segments = 14
	if _splat_mat == null:
		_splat_mat = StandardMaterial3D.new()
		_splat_mat.albedo_color = Color(BLOOD_DARK.r, BLOOD_DARK.g, BLOOD_DARK.b, 0.85)
		_splat_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_splat_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_splat_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _pool_mat == null:
		_pool_mat = StandardMaterial3D.new()
		_pool_mat.albedo_color = Color(0.32, 0.01, 0.02, 0.9)
		_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _fade_script == null:
		_fade_script = load("res://scripts/blood_fade.gd")


static func _reset_if_world_changed(world: Node) -> void:
	var wid := world.get_instance_id()
	if _pool_world_id == wid:
		return
	_pool_world_id = wid
	_bursts.clear()
	_splats.clear()
	_pools.clear()
	_burst_cursor = 0
	_splat_cursor = 0
	_pool_cursor = 0


## Prewarm the blood GPUParticles3D & decal shaders during world load so the
## first melee hit never triggers a Vulkan pipeline compile hitch.
static func prewarm(world: Node) -> void:
	if world == null or DisplayServer.get_name() == "headless" or Game.autotest:
		return
	_ensure_shared_resources()
	_reset_if_world_changed(world)
	var p := _get_or_create_burst(world)
	p.position = Vector3(0.0, -9000.0, 0.0)
	p.emitting = true
	var d := _get_or_create_splat(world)
	d.position = Vector3(0.0, -9000.0, 0.0)
	d.scale = Vector3(0.01, 1.0, 0.01)
	d.visible = true
	var f := d.get_node_or_null("Fade")
	if f != null and f.has_method("arm"):
		f.arm(0.15, false)


static func spurt(tree: SceneTree, at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	if tree == null or DisplayServer.get_name() == "headless" or Game.autotest:
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		world = tree.current_scene
	if world == null:
		return
	_ensure_shared_resources()
	_reset_if_world_changed(world)
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(0.0, 0.0, 1.0)
	flat = flat.normalized()
	var ground_y := AimIndicator.floor_ground_y(at.y)
	_burst(world, at + Vector3(0.0, 1.05, 0.0), flat, 1.3)
	if crit:
		_burst(world, at + Vector3(0.0, 1.15, 0.0), flat, 2.1)
	if crit or killed:
		# The heavy beat: one more big gush from the wound.
		_burst(world, at + Vector3(0.0, 0.95, 0.0), flat, 2.6)
	_splat(world, Vector3(at.x, ground_y + 0.04, at.z), 0.55 if crit else 0.35)
	# Satellite splats dragged along the swing direction.
	for i in (3 if crit else 2):
		var drag := flat * (0.7 + 0.55 * float(i)) + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
		_splat(world, Vector3(at.x, ground_y + 0.035, at.z) + drag, (0.2 - 0.05 * float(i)) * (1.4 if crit else 1.0))
	if killed:
		_pool(world, Vector3(at.x, ground_y + 0.03, at.z))


static func _get_or_create_burst(parent: Node) -> GPUParticles3D:
	if _bursts.size() < MAX_BURSTS:
		var particles := GPUParticles3D.new()
		particles.one_shot = true
		particles.explosiveness = 0.95
		particles.amount = 96
		particles.lifetime = 0.55
		particles.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 4, 8))
		var process := ParticleProcessMaterial.new()
		process.spread = 26.0
		process.gravity = Vector3(0.0, -12.0, 0.0)
		process.scale_min = 0.07
		process.damping_min = 0.4
		process.damping_max = 1.2
		particles.process_material = process
		particles.draw_pass_1 = _drop_mesh
		particles.material_override = _drop_mat
		particles.emitting = false
		parent.add_child(particles)
		_bursts.append(particles)
		return particles
	var idx := _burst_cursor % _bursts.size()
	_burst_cursor = (idx + 1) % _bursts.size()
	var existing := _bursts[idx]
	if not is_instance_valid(existing):
		_bursts.remove_at(idx)
		return _get_or_create_burst(parent)
	return existing


static func _burst(parent: Node, at: Vector3, flat: Vector3, scale: float) -> void:
	var particles := _get_or_create_burst(parent)
	particles.position = at
	var process := particles.process_material as ParticleProcessMaterial
	if process != null:
		process.direction = Vector3(flat.x, 0.55, flat.z)
		process.initial_velocity_min = 3.2 * scale
		process.initial_velocity_max = 7.5 * scale
		process.scale_max = 0.14 * scale
	particles.amount_ratio = clampf(scale / 2.2, 0.45, 1.0)
	particles.restart()
	particles.emitting = true


static func _get_or_create_splat(parent: Node) -> MeshInstance3D:
	if _splats.size() < MAX_SPLATS:
		var disc := MeshInstance3D.new()
		disc.mesh = _splat_mesh
		disc.material_override = _splat_mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fader := Node.new()
		fader.name = "Fade"
		fader.set_script(_fade_script)
		disc.add_child(fader)
		parent.add_child(disc)
		_splats.append(disc)
		return disc
	var idx := _splat_cursor % _splats.size()
	_splat_cursor = (idx + 1) % _splats.size()
	var existing := _splats[idx] as MeshInstance3D
	if not is_instance_valid(existing):
		_splats.remove_at(idx)
		return _get_or_create_splat(parent)
	return existing


static func _splat(parent: Node, at: Vector3, radius: float) -> void:
	var disc := _get_or_create_splat(parent)
	disc.position = at
	disc.scale = Vector3(radius, 1.0, radius)
	disc.transparency = 0.0
	disc.visible = true
	var fader := disc.get_node_or_null("Fade")
	if fader != null and fader.has_method("arm"):
		fader.arm(SPLAT_LIFE, false)


static func _get_or_create_pool(parent: Node) -> MeshInstance3D:
	if _pools.size() < MAX_POOLS:
		var disc := MeshInstance3D.new()
		disc.mesh = _pool_mesh
		disc.material_override = _pool_mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fader := Node.new()
		fader.name = "Fade"
		fader.set_script(_fade_script)
		disc.add_child(fader)
		parent.add_child(disc)
		_pools.append(disc)
		return disc
	var idx := _pool_cursor % _pools.size()
	_pool_cursor = (idx + 1) % _pools.size()
	var existing := _pools[idx] as MeshInstance3D
	if not is_instance_valid(existing):
		_pools.remove_at(idx)
		return _get_or_create_pool(parent)
	return existing


static func _pool(parent: Node, at: Vector3) -> void:
	var disc := _get_or_create_pool(parent)
	disc.position = at
	disc.scale = Vector3(0.5, 1.0, 0.5)
	disc.transparency = 0.0
	disc.visible = true
	var fader := disc.get_node_or_null("Fade")
	if fader != null and fader.has_method("arm"):
		fader.arm(2.4, true)
