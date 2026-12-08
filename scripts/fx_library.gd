class_name FxLibrary
extends RefCounted
## Shared combat FX. Six families, tinted per school. Every class skill key
## resolves to one family. Ultimates add a second burst and a camera punch.
## Client-only: headless and the autotest spawn nothing.

const SCHOOL := {
	"paladin": Color(0.95, 0.82, 0.42),
	"warrior": Color(0.72, 0.1, 0.08),
	"assassin": Color(0.46, 0.14, 0.62),
	"archer": Color(0.4, 0.72, 0.28),
	"white_mage": Color(0.95, 0.92, 0.72),
	"black_mage": Color(0.4, 0.1, 0.68),
}

## family is one of slash, impact, projectile, glyph, aura, bolt.
## ultimate marks the six specials.
const SKILLS := {
	"hook": {"family": "slash", "school": "paladin"},
	"aegis": {"family": "aura", "school": "paladin"},
	"blood_pact": {"family": "aura", "school": "paladin"},
	"still_field": {"family": "glyph", "school": "paladin"},
	"sanctum": {"family": "aura", "school": "paladin"},
	"blade_storm": {"family": "slash", "school": "paladin", "ultimate": true},
	"charge": {"family": "impact", "school": "warrior"},
	"war_stomp": {"family": "impact", "school": "warrior"},
	"crushing_leap": {"family": "impact", "school": "warrior"},
	"second_wind": {"family": "aura", "school": "warrior"},
	"keen_edge": {"family": "aura", "school": "warrior"},
	"crescent_cut": {"family": "slash", "school": "warrior", "ultimate": true},
	"shadow_blink": {"family": "bolt", "school": "assassin"},
	"vanish": {"family": "aura", "school": "assassin"},
	"blinding_powder": {"family": "glyph", "school": "assassin"},
	"killer_instinct": {"family": "aura", "school": "assassin"},
	"adrenaline": {"family": "aura", "school": "assassin"},
	"shadow_clones": {"family": "impact", "school": "assassin", "ultimate": true},
	"pinning_shot": {"family": "projectile", "school": "archer"},
	"arrow_rain": {"family": "glyph", "school": "archer"},
	"backstep_volley": {"family": "projectile", "school": "archer"},
	"fade": {"family": "aura", "school": "archer"},
	"explosive_trap": {"family": "glyph", "school": "archer"},
	"predator": {"family": "aura", "school": "archer", "ultimate": true},
	"white_rain": {"family": "bolt", "school": "white_mage"},
	"cure": {"family": "aura", "school": "white_mage"},
	"bastion": {"family": "aura", "school": "white_mage"},
	"zeal": {"family": "aura", "school": "white_mage"},
	"cleanse": {"family": "aura", "school": "white_mage"},
	"sanctuary": {"family": "glyph", "school": "white_mage", "ultimate": true},
	"mana_shield": {"family": "aura", "school": "black_mage"},
	"shrink": {"family": "bolt", "school": "black_mage"},
	"slumber_mist": {"family": "glyph", "school": "black_mage"},
	"dark_bolt": {"family": "bolt", "school": "black_mage"},
	"black_rain": {"family": "glyph", "school": "black_mage"},
	"meteor": {"family": "impact", "school": "black_mage", "ultimate": true},
}

const AURA_STATUSES := {
	"aegis": "paladin",
	"leech": "paladin",
	"skill_ward": "paladin",
	"blade_storm": "paladin",
	"crit_buff": "warrior",
	"regen": "warrior",
	"absorb": "white_mage",
	"bless": "white_mage",
	"damage_buff": "white_mage",
	"haste": "white_mage",
	"sanctuary": "white_mage",
	"mana_shield": "black_mage",
}


static func family_for(key: String) -> String:
	var row: Dictionary = SKILLS.get(key, {})
	return str(row.get("family", ""))


static func is_ultimate(key: String) -> bool:
	return bool(SKILLS.get(key, {}).get("ultimate", false))


static func color_for_key(key: String) -> Color:
	var row: Dictionary = SKILLS.get(key, {})
	return SCHOOL.get(str(row.get("school", "")), Color(0.8, 0.8, 0.8))


static func color_for_class(class_code: String) -> Color:
	return SCHOOL.get(class_code, Color(0.8, 0.8, 0.8))


static func spawn_cast(tree: SceneTree, key: String, at: Vector3, yaw: float) -> void:
	if not _live(tree) or family_for(key) == "":
		return
	var tint := color_for_key(key)
	var family := family_for(key)
	var world := _world(tree)
	if world == null:
		return
	match family:
		"slash":
			_arc(world, at, yaw, tint)
		"impact":
			_burst(world, at + Vector3(0.0, 0.2, 0.0), tint, 1.3)
		"projectile", "bolt":
			_burst(world, at + Vector3(0.0, 1.2, 0.0), tint, 0.8)
		"glyph":
			_ring(world, at, tint, 2.2)
		"aura":
			_burst(world, at + Vector3(0.0, 1.0, 0.0), tint, 0.7)
	if is_ultimate(key):
		match key:
			"blade_storm":
				_swirl(world, at, tint)
			"crescent_cut":
				_arc(world, at, yaw, tint)
			"shadow_clones":
				_poof(world, at, tint)
			"predator":
				_glint(world, at, tint)
			"sanctuary":
				_dome(world, at, tint)
			"meteor":
				_crater(world, at, tint)
			_:
				_burst(world, at + Vector3(0.0, 1.4, 0.0), tint, 2.2)
		punch(tree, 0.28)
	else:
		punch(tree, 0.04)


static func spawn_impact(tree: SceneTree, key: String, at: Vector3) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var tint := color_for_key(key) if family_for(key) != "" else Color(0.85, 0.6, 0.3)
	_burst(world, at + Vector3(0.0, 0.8, 0.0), tint, 1.1 if not is_ultimate(key) else 2.0)
	if key == "meteor":
		_crater(world, at, tint)
		punch(tree, 0.34)


static func spawn_zone(tree: SceneTree, key: String, at: Vector3, radius: float) -> void:
	if not _live(tree) or key == "":
		return
	var world := _world(tree)
	if world == null:
		return
	_ring(world, at, color_for_key(key), radius)
	if key == "meteor":
		_crater(world, at, color_for_key(key))
	elif key == "sanctuary":
		_dome(world, at, color_for_key(key))


static func sync_auras(pawn: Node3D, active: Dictionary) -> void:
	if pawn == null or _quiet():
		return
	var have: Dictionary = pawn.get("_aura_nodes")
	for key in AURA_STATUSES:
		var want := active.has(key)
		var node: Node = have.get(key)
		if want and node == null:
			var aura := _loop(SCHOOL[str(AURA_STATUSES[key])])
			pawn.add_child(aura)
			have[key] = aura
		elif not want and node != null:
			node.queue_free()
			have.erase(key)


static func punch(tree: SceneTree, amplitude: float) -> void:
	if not _live(tree) or amplitude <= 0.0:
		return
	for node in tree.get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and pawn.get("arm") != null and pawn.has_method("_trigger_shake"):
			pawn._trigger_shake(amplitude)
			return


static func _quiet() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	# The unit runner compiles this file before the Game autoload name is in
	# scope, so the autotest flag is read off the node.
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return true
	var game := loop.root.get_node_or_null("Game")
	return game != null and bool(game.get("autotest"))


static func _live(tree: SceneTree) -> bool:
	return tree != null and not _quiet()


static func _world(tree: SceneTree) -> Node:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		world = tree.current_scene
	return world


static func _material(tint: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 1.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _burst(parent: Node, at: Vector3, tint: Color, scale: float) -> void:
	var particles := GPUParticles3D.new()
	particles.position = at
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = int(36 * scale)
	particles.lifetime = 0.38
	particles.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 70.0
	process.initial_velocity_min = 1.2 * scale
	process.initial_velocity_max = 3.4 * scale
	process.gravity = Vector3(0.0, -3.0, 0.0)
	process.scale_min = 0.05
	process.scale_max = 0.12 * scale
	particles.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.04
	drop.height = 0.08
	particles.draw_pass_1 = drop
	particles.material_override = _material(tint, 0.9)
	parent.add_child(particles)
	particles.emitting = true
	parent.get_tree().create_timer(0.6).timeout.connect(particles.queue_free)


static func _arc(parent: Node, at: Vector3, yaw: float, tint: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 0.72
	mesh.rings = 8
	mesh.ring_segments = 12
	mesh_node.mesh = mesh
	mesh_node.position = at + Vector3(0.0, 1.1, 0.0)
	mesh_node.rotation = Vector3(PI * 0.5, yaw, 0.0)
	mesh_node.material_override = _material(tint, 0.75)
	parent.add_child(mesh_node)
	parent.get_tree().create_timer(0.22).timeout.connect(mesh_node.queue_free)


static func _ring(parent: Node, at: Vector3, tint: Color, radius: float) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.2, radius * 0.86)
	mesh.outer_radius = maxf(0.35, radius)
	mesh.rings = 6
	mesh.ring_segments = 16
	mesh_node.mesh = mesh
	mesh_node.position = Vector3(at.x, 0.06, at.z)
	mesh_node.material_override = _material(tint, 0.65)
	parent.add_child(mesh_node)
	parent.get_tree().create_timer(0.9).timeout.connect(mesh_node.queue_free)
	_burst(parent, Vector3(at.x, 0.4, at.z), tint, 1.0)


static func _crater(parent: Node, at: Vector3, tint: Color) -> void:
	_ring(parent, at, tint, 3.2)
	_burst(parent, at + Vector3(0.0, 0.3, 0.0), tint.darkened(0.2), 2.4)


static func _swirl(parent: Node, at: Vector3, tint: Color) -> void:
	for i in 3:
		var ring := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.7 + float(i) * 0.45
		mesh.outer_radius = mesh.inner_radius + 0.12
		ring.mesh = mesh
		ring.position = at + Vector3(0.0, 0.4 + float(i) * 0.55, 0.0)
		ring.rotation.x = PI * 0.5
		ring.material_override = _material(tint, 0.55)
		parent.add_child(ring)
		parent.get_tree().create_timer(0.7).timeout.connect(ring.queue_free)
	_burst(parent, at + Vector3(0.0, 1.2, 0.0), tint, 1.6)


static func _poof(parent: Node, at: Vector3, tint: Color) -> void:
	var offsets := [Vector3(0.0, 0.2, 0.0), Vector3(0.7, 0.2, 0.4), Vector3(-0.6, 0.2, -0.3)]
	for offset in offsets:
		_burst(parent, at + offset, tint.darkened(0.35), 0.9)


static func _glint(parent: Node, at: Vector3, tint: Color) -> void:
	var eye := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	eye.mesh = mesh
	eye.position = at + Vector3(0.0, 1.55, 0.35)
	eye.material_override = _material(Color(0.7, 1.0, 0.45), 0.95)
	parent.add_child(eye)
	parent.get_tree().create_timer(0.35).timeout.connect(eye.queue_free)
	_burst(parent, at + Vector3(0.0, 1.5, 0.0), tint, 0.5)


static func _dome(parent: Node, at: Vector3, tint: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 2.4
	mesh.height = 4.8
	mesh_node.mesh = mesh
	mesh_node.position = Vector3(at.x, 1.2, at.z)
	mesh_node.material_override = _material(tint, 0.28)
	parent.add_child(mesh_node)
	parent.get_tree().create_timer(1.1).timeout.connect(mesh_node.queue_free)


static func _loop(tint: Color) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.position = Vector3(0.0, 1.0, 0.0)
	particles.amount = 16
	particles.lifetime = 1.1
	particles.visibility_aabb = AABB(Vector3(-1.5, -1, -1.5), Vector3(3, 3, 3))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 40.0
	process.initial_velocity_min = 0.2
	process.initial_velocity_max = 0.6
	process.gravity = Vector3(0.0, 0.15, 0.0)
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.45
	process.scale_min = 0.03
	process.scale_max = 0.07
	particles.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.03
	drop.height = 0.06
	particles.draw_pass_1 = drop
	particles.material_override = _material(tint, 0.55)
	particles.emitting = true
	return particles
