class_name EthVfx
extends Node3D
## Spawns and animates the 12 Elemental Ethereum 3D effects:
## - Attack procs (4): fireball (fire), wave (water), twin converging earth
##   waves (earth), tornado (air).
## - Paraelemental combos (4): ice block (ice), ooze puddle (ooze), magma pool
##   (magma), ash cloud (ash).
## - Elemental buff auras (4): fire, water, earth, air.
## Loads Tripo GLB meshes from res://assets/vfx/eth/<name>.glb when present,
## falling back to procedural stylized meshes so headless and pre-asset builds
## never error. Purely visual, no I/O or network.

const ASSET_DIR := "res://assets/vfx/eth"

static var _scene_cache: Dictionary = {}

var _kind := ""
var _sub := ""
var _age := 0.0
var _duration := 0.85
var _start_pos := Vector3.ZERO
var _end_pos := Vector3.ZERO
var _target_pawn: Node3D = null
var _root_a: Node3D = null
var _root_b: Node3D = null
var _light: OmniLight3D = null
var _base_energy := 2.2
var _travel_dir := Vector3.FORWARD


static func glb_path(asset_name: String) -> String:
	return "%s/%s.glb" % [ASSET_DIR, asset_name]


static func spawn_from_event(tree: SceneTree, target_pawn: Node3D, fx: Dictionary) -> void:
	if tree == null or DisplayServer.get_name() == "headless":
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	var kind := str(fx.get("kind", ""))
	if kind.is_empty():
		return
	var node = new()
	node._kind = kind
	node._target_pawn = target_pawn
	var to_pos: Vector3 = fx.get("to_pos", target_pawn.global_position if target_pawn != null else Vector3.ZERO)
	var from_pos: Vector3 = fx.get("from_pos", to_pos + Vector3(0.0, 2.0, -2.5))
	node._start_pos = from_pos
	node._end_pos = to_pos
	if kind == "attack":
		node._sub = str(fx.get("element", "fire"))
		node._duration = 0.72 if node._sub == "fire" else (0.95 if node._sub == "air" else 0.85)
		node._build_attack(node._sub)
	elif kind == "combo":
		node._sub = str(fx.get("combo", "ice"))
		node._duration = maxf(0.5, float(fx.get("duration", EthRelicRules.COMBO_TIME)))
		node._build_combo(node._sub)
	elif kind == "buff":
		node._sub = str(fx.get("element", "fire"))
		node._duration = maxf(0.5, float(fx.get("duration", EthRelicRules.BUFF_TIME)))
		node._build_buff(node._sub)
	else:
		node.queue_free()
		return
	world.add_child(node)
	node._update_pose(0.0)


static func _load_glb_instance(asset_name: String, target_height: float, fallback_color: Color) -> Node3D:
	var path := glb_path(asset_name)
	var packed: PackedScene = null
	if _scene_cache.has(path):
		packed = _scene_cache[path] as PackedScene
	elif ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			packed = res as PackedScene
			_scene_cache[path] = packed
	if packed == null:
		return null
	var inst := packed.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return null
	var holder := Node3D.new()
	holder.add_child(inst)
	var bounds := _merged_aabb(inst as Node3D)
	if bounds.size.length() > 0.001:
		var max_dim := maxf(bounds.size.y, maxf(bounds.size.x, bounds.size.z))
		var sc := target_height / maxf(0.01, max_dim)
		(inst as Node3D).scale = Vector3.ONE * sc
		var center := bounds.get_center() * sc
		(inst as Node3D).position = Vector3(-center.x, -bounds.position.y * sc, -center.z)
	_apply_emissive_boost(inst, fallback_color)
	return holder


static func _merged_aabb(root: Node3D) -> AABB:
	var found := false
	var box := AABB()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var a := mi.mesh.get_aabb()
				if not found:
					box = a
					found = true
				else:
					box = box.merge(a)
		for c in cur.get_children():
			stack.append(c)
	return box


static func _apply_emissive_boost(root: Node, tint: Color) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					if dup.albedo_texture != null:
						dup.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						dup.emission_texture = dup.albedo_texture
						dup.emission = Color.WHITE.lerp(tint, 0.25)
						dup.emission_energy_multiplier = 0.35
					else:
						dup.emission = tint
						dup.emission_energy_multiplier = 0.30
					mi.set_surface_override_material(s, dup)
		for c in cur.get_children():
			stack.append(c)


func _make_emissive_mat(core: Color, mid: Color, alpha: float = 0.92, energy: float = 2.4) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(mid.r, mid.g, mid.b, alpha)
	mat.emission_enabled = true
	mat.emission = core.lerp(mid, 0.5)
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.2
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _add_light(color: Color, energy: float, rng_m: float, offset: Vector3 = Vector3(0.0, 1.2, 0.0)) -> void:
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = energy
	_light.omni_range = rng_m
	_light.position = offset
	_base_energy = energy
	add_child(_light)


func _build_attack(el: String) -> void:
	var pal := EthRelicRules.element_palette(el)
	var c_core: Color = pal["core"]
	var c_mid: Color = pal["mid"]
	var flat := Vector3(_end_pos.x - _start_pos.x, 0.0, _end_pos.z - _start_pos.z)
	_travel_dir = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD

	match el:
		"fire":
			# Huge fireball flying from ETH companion to target.
			_root_a = _load_glb_instance("attack_fire", 2.0, c_mid)
			if _root_a == null:
				_root_a = Node3D.new()
				var sph := SphereMesh.new()
				sph.radius = 0.62
				sph.height = 1.24
				var mi := MeshInstance3D.new()
				mi.mesh = sph
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.95, 3.4)
				_root_a.add_child(mi)
				var halo := SphereMesh.new()
				halo.radius = 0.85
				halo.height = 1.7
				var hmi := MeshInstance3D.new()
				hmi.mesh = halo
				hmi.material_override = _make_emissive_mat(c_mid, pal["rim"], 0.38, 2.2)
				_root_a.add_child(hmi)
			add_child(_root_a)
			_add_light(c_mid, 3.4, 7.5, Vector3.ZERO)
		"water":
			# Huge crashing water wave surging onto the target.
			_root_a = _load_glb_instance("attack_water", 2.4, c_mid)
			if _root_a == null:
				_root_a = Node3D.new()
				var box := CylinderMesh.new()
				box.top_radius = 0.35
				box.bottom_radius = 1.45
				box.height = 2.2
				var mi := MeshInstance3D.new()
				mi.mesh = box
				mi.position = Vector3(0.0, 1.1, 0.0)
				mi.rotation = Vector3(0.28, 0.0, 0.0)
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.82, 2.0)
				_root_a.add_child(mi)
			add_child(_root_a)
			_add_light(c_mid, 2.8, 7.0)
		"earth":
			# Two converging earth waves shocking into each other on the target.
			_root_a = _load_glb_instance("attack_earth", 1.9, c_mid)
			_root_b = _load_glb_instance("attack_earth", 1.9, c_mid)
			if _root_a == null:
				_root_a = _build_earth_wave_fallback(c_core, c_mid)
			if _root_b == null:
				_root_b = _build_earth_wave_fallback(c_core, c_mid)
			add_child(_root_a)
			add_child(_root_b)
			_add_light(c_mid, 2.6, 7.0)
		"air":
			# Huge spinning tornado engulfing the target.
			_root_a = _load_glb_instance("attack_air", 3.4, c_mid)
			if _root_a == null:
				_root_a = Node3D.new()
				var cone := CylinderMesh.new()
				cone.top_radius = 1.35
				cone.bottom_radius = 0.25
				cone.height = 3.4
				var mi := MeshInstance3D.new()
				mi.mesh = cone
				mi.position = Vector3(0.0, 1.7, 0.0)
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.62, 2.0)
				_root_a.add_child(mi)
			add_child(_root_a)
			_add_light(c_core, 2.6, 7.5, Vector3(0.0, 1.8, 0.0))


func _build_earth_wave_fallback(c_core: Color, c_mid: Color) -> Node3D:
	var holder := Node3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(1.6, 1.7, 0.85)
	var mi := MeshInstance3D.new()
	mi.mesh = prism
	mi.position = Vector3(0.0, 0.85, 0.0)
	mi.material_override = _make_emissive_mat(c_core, c_mid, 0.96, 1.4)
	holder.add_child(mi)
	return holder


func _build_combo(cname: String) -> void:
	var pal := EthRelicRules.combo_palette(cname)
	var c_core: Color = pal["core"]
	var c_mid: Color = pal["mid"]
	var target_dim := 2.5 if cname == "ice" else (2.4 if cname == "ash" else 3.1)
	_root_a = _load_glb_instance("combo_" + cname, target_dim, c_mid)
	if _root_a != null and cname == "ash":
		# Ash cloud ring is upright in YZ; lay flat as a blinding halo around head height.
		if _root_a.get_child_count() > 0:
			var inner := _root_a.get_child(0) as Node3D
			if inner != null:
				inner.rotation.z = PI * 0.5
				inner.position = Vector3(0.0, 1.45, 0.0)
	if _root_a == null:
		_root_a = Node3D.new()
		match cname:
			"ice":
				var block := CylinderMesh.new()
				block.top_radius = 0.72
				block.bottom_radius = 0.92
				block.height = 2.3
				block.radial_segments = 6
				var mi := MeshInstance3D.new()
				mi.mesh = block
				mi.position = Vector3(0.0, 1.15, 0.0)
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.56, 2.2)
				_root_a.add_child(mi)
			"ooze", "magma":
				var disc := CylinderMesh.new()
				disc.top_radius = 1.65
				disc.bottom_radius = 1.85
				disc.height = 0.24
				var mi := MeshInstance3D.new()
				mi.mesh = disc
				mi.position = Vector3(0.0, 0.12, 0.0)
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.85, 2.6 if cname == "magma" else 1.5)
				_root_a.add_child(mi)
			"ash":
				var cloud := SphereMesh.new()
				cloud.radius = 1.35
				cloud.height = 2.2
				var mi := MeshInstance3D.new()
				mi.mesh = cloud
				mi.position = Vector3(0.0, 1.4, 0.0)
				mi.material_override = _make_emissive_mat(c_core, c_mid, 0.54, 1.2)
				_root_a.add_child(mi)
	add_child(_root_a)
	_add_light(c_mid, 2.5, 6.5)


func _build_buff(el: String) -> void:
	var pal := EthRelicRules.element_palette(el)
	var c_core: Color = pal["core"]
	var c_mid: Color = pal["mid"]
	_root_a = _load_glb_instance("buff_" + el, 2.25, c_mid)
	if _root_a != null:
		if el == "air" or el == "water":
			_root_a.position.y = 0.72
		else:
			_root_a.position.y = 0.14
	if _root_a == null:
		_root_a = Node3D.new()
		for i in 2:
			var torus := TorusMesh.new()
			torus.inner_radius = 0.88 + float(i) * 0.22
			torus.outer_radius = 0.98 + float(i) * 0.22
			var mi := MeshInstance3D.new()
			mi.mesh = torus
			mi.position = Vector3(0.0, 0.35 + float(i) * 0.65, 0.0)
			mi.material_override = _make_emissive_mat(c_core, c_mid, 0.72, 2.4)
			_root_a.add_child(mi)
	add_child(_root_a)
	_add_light(c_mid, 1.9, 5.5, Vector3(0.0, 1.0, 0.0))


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	var u := clampf(_age / _duration, 0.0, 1.0)
	_update_pose(u)


func _anchor_pos() -> Vector3:
	if _target_pawn != null and is_instance_valid(_target_pawn):
		return _target_pawn.global_position
	return _end_pos


func _update_pose(u: float) -> void:
	var anchor := _anchor_pos()
	var fade := 1.0 if u < 0.78 else clampf((1.0 - u) / 0.22, 0.0, 1.0)
	if _light != null:
		_light.light_energy = _base_energy * fade

	if _kind == "attack":
		match _sub:
			"fire":
				var target_mid := anchor + Vector3(0.0, 1.1, 0.0)
				var flight_u := clampf(u / 0.72, 0.0, 1.0)
				var pos := _start_pos.lerp(target_mid, flight_u)
				pos.y += sin(flight_u * PI) * 0.65
				global_position = pos
				if _root_a != null:
					var burst := 1.0 + (clampf((u - 0.72) / 0.28, 0.0, 1.0) * 0.9 if u >= 0.72 else 0.0)
					_root_a.scale = Vector3.ONE * (burst * maxf(0.25, fade))
					_root_a.rotation.y += 0.16
			"water":
				var start_w := anchor - _travel_dir * 4.2
				var surge_u := clampf(u / 0.75, 0.0, 1.0)
				global_position = start_w.lerp(anchor + _travel_dir * 0.8, surge_u)
				var yaw := atan2(_travel_dir.x, _travel_dir.z)
				rotation.y = yaw
				if _root_a != null:
					var swell := sin(clampf(u, 0.0, 1.0) * PI)
					_root_a.scale = Vector3(1.0 + swell * 0.35, maxf(0.25, swell * 1.15), 1.0 + swell * 0.25)
			"earth":
				global_position = anchor
				var perp := Vector3(-_travel_dir.z, 0.0, _travel_dir.x)
				var clash_u := clampf(u / 0.58, 0.0, 1.0)
				var sep := lerpf(3.2, 0.18, clash_u * clash_u)
				var yaw_a := atan2(-perp.x, -perp.z)
				var yaw_b := atan2(perp.x, perp.z)
				var sc := maxf(0.2, fade) * (1.0 + (0.28 if u >= 0.58 and u < 0.76 else 0.0))
				if _root_a != null:
					_root_a.position = perp * sep
					_root_a.rotation.y = yaw_a
					_root_a.scale = Vector3.ONE * sc
				if _root_b != null:
					_root_b.position = -perp * sep
					_root_b.rotation.y = yaw_b
					_root_b.scale = Vector3.ONE * sc
			"air":
				global_position = anchor
				if _root_a != null:
					var grow := clampf(u / 0.2, 0.0, 1.0) * maxf(0.2, fade)
					_root_a.scale = Vector3(grow, maxf(0.3, grow), grow)
					_root_a.rotation.y = _age * 9.5
	elif _kind == "combo":
		global_position = anchor
		if _root_a != null:
			var pop := clampf(_age / 0.16, 0.0, 1.0) * maxf(0.2, fade)
			_root_a.scale = Vector3.ONE * pop
			if _sub == "ash":
				_root_a.rotation.y = _age * 1.8
				_root_a.position.y = sin(_age * 3.0) * 0.12
			elif _sub == "magma" or _sub == "ooze":
				_root_a.rotation.y = _age * 0.6
	elif _kind == "buff":
		global_position = anchor
		if _root_a != null:
			var pulse := 1.0 + sin(_age * 5.0) * 0.06
			_root_a.scale = Vector3.ONE * (pulse * maxf(0.25, fade))
			_root_a.rotation.y = _age * 2.2
