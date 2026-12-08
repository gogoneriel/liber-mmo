class_name FxLibrary
extends RefCounted
## Shared combat FX. Six families, tinted per school, drawn as big simple
## glowing shapes. Every class skill key resolves to one family. Ultimates
## add a pillar, a shockwave, a light flash and a camera punch. Every node
## is admitted through a budget: the oldest effect is dropped first.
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
	"golpe_bolt_white": {"family": "bolt", "school": "white_mage"},
	"golpe_bolt_black": {"family": "bolt", "school": "black_mage"},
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

## The effect budget. Caps keep a busy fight smooth on weak GPUs.
const MAX_FX := 40
const MAX_LIGHTS := 4
## The six signature keys, also asserted by the unit test.
const ULTIMATES := ["blade_storm", "crescent_cut", "shadow_clones", "predator", "sanctuary", "meteor"]

static var _live_fx: Array[Node] = []
static var _live_lights: Array[Node] = []


## Pure budget rule, split from node work so the unit test can run it
## headless: evict the oldest entries until one more fits. Returns them.
static func budget_evict(list: Array, cap: int) -> Array:
	var evicted: Array = []
	while list.size() >= cap and not list.is_empty():
		evicted.append(list.pop_front())
	return evicted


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
			_burst(world, at + Vector3(0.0, 0.2, 0.0), tint, 2.6)
		"projectile", "bolt":
			_burst(world, at + Vector3(0.0, 1.2, 0.0), tint, 1.6)
		"glyph":
			_ring(world, at, tint, 4.4)
		"aura":
			_burst(world, at + Vector3(0.0, 1.0, 0.0), tint, 1.4)
	_flash_light(world, at + Vector3(0.0, 1.2, 0.0), tint, 2.5, 9.0, 0.4)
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
				# The strike itself falls on the target zone (spawn_zone).
				pass
			_:
				_burst(world, at + Vector3(0.0, 1.4, 0.0), tint, 4.4)
		# Cinematic-lite: beam, ground wave, light, shake.
		_pillar(world, at, tint)
		_shockwave(world, at, tint, 6.0)
		_flash_light(world, at + Vector3(0.0, 1.5, 0.0), tint, 6.0, 14.0, 0.55)
		punch(tree, 0.4)
	else:
		punch(tree, 0.04)


static func spawn_impact(tree: SceneTree, key: String, at: Vector3) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var tint := color_for_key(key) if family_for(key) != "" else Color(0.85, 0.6, 0.3)
	var family := family_for(key)
	_burst(world, at + Vector3(0.0, 0.8, 0.0), tint, 2.2 if not is_ultimate(key) else 3.2)
	_flash_light(world, at + Vector3(0.0, 1.0, 0.0), tint, 3.5, 10.0, 0.4)
	if family == "projectile" or family == "bolt" or is_ultimate(key):
		_shockwave(world, at, tint, 3.0 if not is_ultimate(key) else 5.0)
	if key == "meteor":
		_crater(world, at, tint)
		punch(tree, 0.4)


## One landed melee hit: a hot impact flash and a short light on the victim.
static func spawn_hit(tree: SceneTree, at: Vector3, crit: bool, killed: bool) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var tint := Color(1.0, 0.85, 0.55) if crit else Color(0.95, 0.75, 0.4)
	_burst(world, at + Vector3(0.0, 1.0, 0.0), tint, 1.5 if not crit else 2.2)
	_flash_light(world, at + Vector3(0.0, 1.2, 0.0), tint, 2.5 if not killed else 4.0, 8.0, 0.35)


## The Golpe's own arc: a wide glowing ring swung in the variant's plane.
static func slash_arc(tree: SceneTree, at: Vector3, yaw: float, tint: Color, variant: int) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.6
	mesh.outer_radius = 0.82
	mesh.rings = 8
	mesh.ring_segments = 18
	node.mesh = mesh
	node.position = at + Vector3(0.0, 1.05, 0.0)
	node.scale = Vector3(1.0, 1.0, 1.0) * 0.4
	match posmod(variant, 3):
		0:
			node.rotation = Vector3(PI * 0.5, yaw, PI * 0.25)
		1:
			node.rotation = Vector3(PI * 0.5, yaw, 0.0)
		_:
			node.rotation = Vector3(0.0, yaw, 0.0)
			node.position = at + Vector3(0.0, 1.05, 0.0)
	node.material_override = _material(tint, 0.9)
	world.add_child(node)
	_admit(world, node, 0.32)
	var tween := world.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", Vector3(1.6, 1.6, 1.6), 0.14)
	tween.parallel().tween_property(node, ^"material_override:albedo_color:a", 0.0, 0.3)


## The archer's snap: a short bright string line at the bow.
static func bow_flash(tree: SceneTree, at: Vector3, yaw: float, tint: Color) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = 0.035
	mesh.height = 1.2
	node.mesh = mesh
	node.position = at + Vector3(0.0, 1.15, 0.0)
	node.material_override = _material(tint, 0.95)
	world.add_child(node)
	node.look_at(node.global_position + Vector3(sin(yaw), 0.0, cos(yaw)))
	_admit(world, node, 0.22)
	var tween := world.create_tween()
	tween.tween_property(node, ^"material_override:albedo_color:a", 0.0, 0.2)


## A charge flash at the staff tip when a mage's Golpe leaves the hand.
## The dart is a small burst, the orb a larger one, the lance a short bar.
static func staff_flash(tree: SceneTree, at: Vector3, yaw: float, tint: Color, variant: int = 0) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip := at + Vector3(0.0, 1.2, 0.0) + forward * 0.25
	var shape := posmod(variant, 3)
	if shape == 2:
		var bar := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.04
		mesh.bottom_radius = 0.04
		mesh.height = 1.4
		bar.mesh = mesh
		bar.position = tip + forward * 0.45
		bar.material_override = _material(tint, 0.95)
		world.add_child(bar)
		bar.look_at(bar.global_position + forward)
		_admit(world, bar, 0.22)
		var fade := world.create_tween()
		fade.tween_property(bar, ^"material_override:albedo_color:a", 0.0, 0.2)
	var burst_scale := 0.9
	var energy := 2.2
	var reach := 5.0
	if shape == 1:
		burst_scale = 1.6
		energy = 3.2
		reach = 7.0
	_burst(world, tip, tint, burst_scale)
	_flash_light(world, tip, tint, energy, reach, 0.18)
	punch(tree, 0.05)


## A long-lived glow light (a projectile), inside the light budget. It is
## skipped while the budget is full and freed with its holder.
static func attach_light(holder: Node3D, tint: Color, energy: float, range_m: float) -> void:
	if _quiet():
		return
	for evicted in budget_evict(_live_lights, MAX_LIGHTS):
		if is_instance_valid(evicted):
			evicted.queue_free()
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	holder.add_child(light)
	_live_lights.append(light)
	light.tree_exited.connect(func () -> void:
		_live_lights.erase(light))


static func spawn_zone(tree: SceneTree, key: String, at: Vector3, radius: float) -> void:
	if not _live(tree) or key == "":
		return
	var world := _world(tree)
	if world == null:
		return
	var tint := color_for_key(key)
	if key == "meteor":
		# The rock falls from the sky and the crater lands with it.
		_falling_rock(world, at, tint)
		var timer := tree.create_timer(0.5)
		timer.timeout.connect(func () -> void:
			_crater(world, at, tint)
			_shockwave(world, at, tint, 5.0)
			_flash_light(world, at + Vector3(0.0, 1.0, 0.0), tint, 5.0, 16.0, 0.5))
		return
	_ring(world, at, tint, radius)
	if key == "sanctuary":
		_dome(world, at, tint)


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


static func _material(tint: Color, alpha: float, energy := 3.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## Admit one effect node into the budget, then free it when its life ends.
static func _admit(parent: Node, node: Node, life: float) -> void:
	for evicted in budget_evict(_live_fx, MAX_FX):
		if is_instance_valid(evicted):
			evicted.queue_free()
	_live_fx.append(node)
	var timer := parent.get_tree().create_timer(life)
	timer.timeout.connect(func () -> void:
		_live_fx.erase(node)
		if is_instance_valid(node):
			node.queue_free())


## One short OmniLight flash, inside the light budget.
static func _flash_light(parent: Node, at: Vector3, tint: Color, energy: float, range_m: float, life: float) -> void:
	for evicted in budget_evict(_live_lights, MAX_LIGHTS):
		if is_instance_valid(evicted):
			evicted.queue_free()
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	parent.add_child(light)
	_live_lights.append(light)
	var tween := parent.create_tween()
	tween.tween_property(light, "light_energy", 0.0, life)
	tween.tween_callback(func () -> void:
		_live_lights.erase(light)
		if is_instance_valid(light):
			light.queue_free())


## A tall beam that rises out of the ground and thins away.
static func _pillar(parent: Node, at: Vector3, tint: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = 0.6
	mesh.height = 10.0
	node.mesh = mesh
	node.position = Vector3(at.x, 5.0, at.z)
	node.scale = Vector3(0.35, 0.05, 0.35)
	node.material_override = _material(tint, 0.55)
	parent.add_child(node)
	_admit(parent, node, 0.6)
	var tween := parent.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", Vector3(1.3, 1.0, 1.3), 0.3)
	tween.parallel().tween_property(node, ^"material_override:albedo_color:a", 0.0, 0.6)


## A flat ring that races outward and fades.
static func _shockwave(parent: Node, at: Vector3, tint: Color, radius: float) -> void:
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.45
	mesh.outer_radius = 0.62
	mesh.rings = 6
	mesh.ring_segments = 24
	node.mesh = mesh
	node.position = Vector3(at.x, 0.08, at.z)
	node.rotation.x = PI * 0.5
	node.scale = Vector3.ONE * 0.3
	node.material_override = _material(tint, 0.8)
	parent.add_child(node)
	_admit(parent, node, 0.5)
	var tween := parent.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", Vector3(radius, radius, radius), 0.45)
	tween.parallel().tween_property(node, ^"material_override:albedo_color:a", 0.0, 0.45)


## The meteor body that drops onto the strike zone.
static func _falling_rock(parent: Node, at: Vector3, tint: Color) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.9
	mesh.height = 1.8
	rock.mesh = mesh
	rock.position = Vector3(at.x, 14.0, at.z)
	rock.material_override = _material(tint.darkened(0.35), 1.0, 2.5)
	parent.add_child(rock)
	_admit(parent, rock, 0.55)
	var tween := parent.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(rock, "position:y", 0.6, 0.5)


static func _burst(parent: Node, at: Vector3, tint: Color, scale: float) -> void:
	var particles := GPUParticles3D.new()
	particles.position = at
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = int(36 * scale)
	particles.lifetime = 0.55
	particles.visibility_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 7, 10))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 70.0
	process.initial_velocity_min = 1.6 * scale
	process.initial_velocity_max = 4.6 * scale
	process.gravity = Vector3(0.0, -3.0, 0.0)
	process.scale_min = 0.09
	process.scale_max = 0.22 * scale
	particles.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.08
	drop.height = 0.16
	particles.draw_pass_1 = drop
	particles.material_override = _material(tint, 0.9)
	parent.add_child(particles)
	particles.emitting = true
	_admit(parent, particles, 0.9)


static func _arc(parent: Node, at: Vector3, yaw: float, tint: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.9
	mesh.outer_radius = 1.15
	mesh.rings = 8
	mesh.ring_segments = 16
	mesh_node.mesh = mesh
	mesh_node.position = at + Vector3(0.0, 1.1, 0.0)
	mesh_node.rotation = Vector3(PI * 0.5, yaw, 0.0)
	mesh_node.material_override = _material(tint, 0.85)
	parent.add_child(mesh_node)
	_admit(parent, mesh_node, 0.34)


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
	_admit(parent, mesh_node, 1.35)
	_burst(parent, Vector3(at.x, 0.4, at.z), tint, 1.5)


static func _crater(parent: Node, at: Vector3, tint: Color) -> void:
	_ring(parent, at, tint, 5.0)
	_burst(parent, at + Vector3(0.0, 0.3, 0.0), tint.darkened(0.2), 3.6)


static func _swirl(parent: Node, at: Vector3, tint: Color) -> void:
	for i in 3:
		var ring := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = 1.1 + float(i) * 0.7
		mesh.outer_radius = mesh.inner_radius + 0.18
		ring.mesh = mesh
		ring.position = at + Vector3(0.0, 0.4 + float(i) * 0.55, 0.0)
		ring.rotation.x = PI * 0.5
		ring.material_override = _material(tint, 0.55)
		parent.add_child(ring)
		_admit(parent, ring, 1.0)
	_burst(parent, at + Vector3(0.0, 1.2, 0.0), tint, 2.4)


static func _poof(parent: Node, at: Vector3, tint: Color) -> void:
	var offsets := [Vector3(0.0, 0.2, 0.0), Vector3(1.0, 0.2, 0.6), Vector3(-0.9, 0.2, -0.45)]
	for offset in offsets:
		_burst(parent, at + offset, tint.darkened(0.35), 1.5)


static func _glint(parent: Node, at: Vector3, tint: Color) -> void:
	var eye := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.2
	mesh.height = 0.4
	eye.mesh = mesh
	eye.position = at + Vector3(0.0, 1.55, 0.35)
	eye.material_override = _material(Color(0.7, 1.0, 0.45), 0.95, 4.0)
	parent.add_child(eye)
	_admit(parent, eye, 0.5)
	_burst(parent, at + Vector3(0.0, 1.5, 0.0), tint, 0.8)


static func _dome(parent: Node, at: Vector3, tint: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 3.6
	mesh.height = 7.2
	mesh_node.mesh = mesh
	mesh_node.position = Vector3(at.x, 1.2, at.z)
	mesh_node.material_override = _material(tint, 0.3)
	parent.add_child(mesh_node)
	_admit(parent, mesh_node, 1.6)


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
	process.emission_sphere_radius = 0.6
	process.scale_min = 0.04
	process.scale_max = 0.09
	particles.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.04
	drop.height = 0.08
	particles.draw_pass_1 = drop
	particles.material_override = _material(tint, 0.55, 1.6)
	particles.emitting = true
	return particles
