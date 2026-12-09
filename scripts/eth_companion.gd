class_name EthCompanion
extends Node3D
## Pran-style floating Ethereum crystal companion that hovers beside the
## character's shoulder and channels ETH Relic power (+0..+20). Dormant silver
## prism below +7; awakens into vivid Fire, Ice, Lightning, or Ether elemental
## forms at +7, growing extra rings, shards, and crystalline wings at +12,
## +16, and +20. Procedural 3D meshes so no external asset is needed.


const BASE_LOCAL_OFFSET := Vector3(0.68, 1.88, -0.22)
const FOLLOW_SPEED := 7.5

var follow_world := true
var local_offset := BASE_LOCAL_OFFSET
var _refine := 0
var _element := ""
var _time := 0.0
var _pulse := 0.0
var _anchor_parent: Node3D
var _visual_root: Node3D
var _crystal_root: Node3D
var _rings: Array[Node3D] = []
var _motes: Array[Dictionary] = []
var _wings: Array[Node3D] = []
var _light: OmniLight3D
var _core_mat: StandardMaterial3D


func setup(relic: Dictionary, p_follow_world: bool = true) -> void:
	follow_world = p_follow_world
	top_level = follow_world
	_rebuild_visuals(relic)


func update_relic(relic: Dictionary) -> void:
	var next_r := EthRelicRules.refine_level(relic)
	var next_el := EthRelicRules.relic_element(relic)
	if _visual_root != null and next_r == _refine and next_el == _element:
		return
	_rebuild_visuals(relic)


func pulse_attack(strong: bool = false) -> void:
	_pulse = maxf(_pulse, 1.0 if strong else 0.55)


func _ready() -> void:
	_anchor_parent = get_parent() as Node3D
	top_level = follow_world
	if follow_world and _anchor_parent != null:
		global_position = _desired_world_pos()


func _process(delta: float) -> void:
	_time += delta
	_pulse = maxf(0.0, _pulse - delta * 2.4)
	if follow_world:
		if _anchor_parent == null or not is_instance_valid(_anchor_parent):
			_anchor_parent = get_parent() as Node3D
		if _anchor_parent != null and is_instance_valid(_anchor_parent):
			var target := _desired_world_pos()
			var weight := clampf(1.0 - exp(-FOLLOW_SPEED * delta), 0.0, 1.0)
			global_position = global_position.lerp(target, weight)
	else:
		position = local_offset + Vector3(0.0, sin(_time * 2.5) * 0.08, 0.0)

	if _crystal_root != null:
		var bob := sin(_time * 2.7) * 0.09
		_crystal_root.position.y = bob
		_crystal_root.rotation.y = _time * (1.2 + _pulse * 2.4)
		var sc := 1.0 + _pulse * 0.24
		_crystal_root.scale = Vector3.ONE * sc
	for i in _rings.size():
		var ring := _rings[i]
		if is_instance_valid(ring):
			var dir := 1.0 if i % 2 == 0 else -1.0
			ring.rotation.y += delta * (1.4 + float(i) * 0.55 + _pulse * 2.0) * dir
			ring.rotation.z = sin(_time * (1.1 + float(i) * 0.4)) * 0.28
	for entry in _motes:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		var ang := float(entry["phase"]) + _time * float(entry["speed"])
		var rad := float(entry["radius"]) * (1.0 + _pulse * 0.2)
		var h := float(entry["height"]) + sin(_time * 3.1 + float(entry["phase"])) * 0.06
		node.position = Vector3(cos(ang) * rad, h, sin(ang) * rad)
		node.rotation.y = -ang
	for i in _wings.size():
		var wing := _wings[i]
		if is_instance_valid(wing):
			var side := -1.0 if i == 0 else 1.0
			wing.rotation.z = side * (0.34 + sin(_time * 3.6) * 0.12 + _pulse * 0.16)
	if _light != null:
		var base_e := 0.8 + float(EthRelicRules.element_tier(_refine)) * 0.55
		_light.light_energy = base_e + _pulse * 1.8


func _desired_world_pos() -> Vector3:
	if _anchor_parent == null:
		return Vector3.ZERO
	var yaw := _anchor_parent.rotation.y
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	return _anchor_parent.global_position + right * BASE_LOCAL_OFFSET.x + Vector3.UP * BASE_LOCAL_OFFSET.y + forward * BASE_LOCAL_OFFSET.z


func _rebuild_visuals(relic: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_refine = EthRelicRules.refine_level(relic)
	_element = EthRelicRules.relic_element(relic)
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_rings.clear()
	_motes.clear()
	_wings.clear()
	_light = null
	_core_mat = null
	if not EthRelicRules.has_relic(relic):
		_visual_root = null
		_crystal_root = null
		return

	var tier := EthRelicRules.element_tier(_refine)
	var pal := EthRelicRules.element_palette(_element)
	var c_core: Color = pal["core"]
	var c_mid: Color = pal["mid"]
	var c_rim: Color = pal["rim"]

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_crystal_root = Node3D.new()
	_visual_root.add_child(_crystal_root)

	# Upper & lower faceted Ethereum crystal pyramids with luminous split gap.
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = c_mid.lerp(c_core, 0.35)
	crystal_mat.metallic = 0.45
	crystal_mat.roughness = 0.16
	crystal_mat.emission_enabled = true
	crystal_mat.emission = c_mid
	crystal_mat.emission_energy_multiplier = 1.2 + float(_refine) * 0.09 + float(tier) * 0.45
	_core_mat = crystal_mat

	var scale_boost := 1.0 + float(tier) * 0.08
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0.004
	top_mesh.bottom_radius = 0.15 * scale_boost
	top_mesh.height = 0.27 * scale_boost
	top_mesh.radial_segments = 4
	top_mesh.rings = 1
	var top_part := MeshInstance3D.new()
	top_part.mesh = top_mesh
	top_part.material_override = crystal_mat
	top_part.position = Vector3(0.0, 0.165 * scale_boost, 0.0)
	_crystal_root.add_child(top_part)

	var bot_mesh := CylinderMesh.new()
	bot_mesh.top_radius = 0.145 * scale_boost
	bot_mesh.bottom_radius = 0.004
	bot_mesh.height = 0.23 * scale_boost
	bot_mesh.radial_segments = 4
	bot_mesh.rings = 1
	var bot_part := MeshInstance3D.new()
	bot_part.mesh = bot_mesh
	bot_part.material_override = crystal_mat
	bot_part.position = Vector3(0.0, -0.145 * scale_boost, 0.0)
	_crystal_root.add_child(bot_part)

	# Luminous energy core inside the Ethereum split seam.
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = c_core
	core_mat.emission_enabled = true
	core_mat.emission = c_core
	core_mat.emission_energy_multiplier = 3.2 + float(tier) * 0.85
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.068 * scale_boost
	core_mesh.height = 0.136 * scale_boost
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.material_override = core_mat
	_crystal_root.add_child(core)

	# Metallic filigree ring around the waist (always present; extra rings on +7/+12/+20).
	var ring_count := 1 if tier == 0 else (1 + mini(tier, 3))
	for r_idx in ring_count:
		var holder := Node3D.new()
		var torus := TorusMesh.new()
		var radius := (0.23 + float(r_idx) * 0.095) * scale_boost
		torus.inner_radius = radius - 0.014
		torus.outer_radius = radius + 0.014
		torus.rings = 24
		torus.ring_segments = 8
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = c_rim if r_idx == 0 else c_core
		rmat.emission_enabled = true
		rmat.emission = c_rim if r_idx % 2 == 0 else c_mid
		rmat.emission_energy_multiplier = 1.6 + float(tier) * 0.65
		rmat.metallic = 0.7
		rmat.roughness = 0.2
		var rmesh := MeshInstance3D.new()
		rmesh.mesh = torus
		rmesh.material_override = rmat
		holder.rotation = Vector3(0.32 * float(r_idx + 1), 0.0, -0.25 * float(r_idx))
		holder.add_child(rmesh)
		_visual_root.add_child(holder)
		_rings.append(holder)

	# Orbiting elemental shard motes.
	var mote_count := 2 if tier == 0 else (2 + tier * 2)
	var mote_mesh := CylinderMesh.new()
	mote_mesh.top_radius = 0.002
	mote_mesh.bottom_radius = 0.028
	mote_mesh.height = 0.09
	mote_mesh.radial_segments = 4
	var mote_mat := StandardMaterial3D.new()
	mote_mat.albedo_color = c_core
	mote_mat.emission_enabled = true
	mote_mat.emission = c_mid
	mote_mat.emission_energy_multiplier = 2.6 + float(tier) * 0.5
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for m_idx in mote_count:
		var mote := MeshInstance3D.new()
		mote.mesh = mote_mesh
		mote.material_override = mote_mat
		_visual_root.add_child(mote)
		_motes.append({
			"node": mote,
			"phase": TAU * float(m_idx) / float(mote_count),
			"speed": 1.6 + float(m_idx % 3) * 0.45,
			"radius": (0.28 + float(m_idx % 2) * 0.11) * scale_boost,
			"height": (float(m_idx % 3) - 1.0) * 0.11,
		})

	# Ascendant (+16) and Mythic (+20) crystalline Pran wings flanking the crystal.
	if tier >= 3:
		var wing_mat := StandardMaterial3D.new()
		wing_mat.albedo_color = Color(c_core.r, c_core.g, c_core.b, 0.78)
		wing_mat.emission_enabled = true
		wing_mat.emission = c_mid
		wing_mat.emission_energy_multiplier = 3.2 if tier >= 4 else 2.2
		wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var wing_mesh := PrismMesh.new()
		wing_mesh.size = Vector3(0.16, 0.46 if tier >= 4 else 0.34, 0.03)
		for side in [-1.0, 1.0]:
			var w_pivot := Node3D.new()
			w_pivot.position = Vector3(side * 0.18 * scale_boost, 0.06, -0.04)
			var w_mesh := MeshInstance3D.new()
			w_mesh.mesh = wing_mesh
			w_mesh.material_override = wing_mat
			w_mesh.position = Vector3(side * 0.14, 0.08, 0.0)
			w_mesh.rotation = Vector3(0.0, side * 0.25, -side * 0.65)
			w_pivot.add_child(w_mesh)
			_crystal_root.add_child(w_pivot)
			_wings.append(w_pivot)

	# Companion ambient point light.
	_light = OmniLight3D.new()
	_light.light_color = c_mid
	_light.omni_range = 4.2 + float(tier) * 1.1
	_light.light_energy = 0.8 + float(tier) * 0.55
	_visual_root.add_child(_light)
