class_name LootFx
extends RefCounted
## Dramatic 3D ETH Shard drop beam + floating diamond shard that rises from a
## slain Tower creature and flies to the looter. Headless and autotest skip it.


const BEAM_COLOR := Color(0.45, 0.96, 0.84)
const GOLD_COLOR := Color(1.0, 0.86, 0.34)
const MAX_BEAMS := 8

static var _live: Array[Node] = []


static func shard_beam(tree: SceneTree, at: Vector3, amount: int, home: Node3D) -> void:
	if amount <= 0 or _quiet():
		return
	var world := _world(tree)
	if world == null:
		return

	var root := Node3D.new()
	world.add_child(root)
	root.top_level = true
	root.global_position = Vector3(at.x, 0.05, at.z)
	for evicted in FxLibrary.budget_evict(_live, MAX_BEAMS):
		if is_instance_valid(evicted):
			evicted.queue_free()
	_live.append(root)

	# Tall translucent vertical loot beam.
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.12
	beam_mesh.bottom_radius = 0.42
	beam_mesh.height = 11.0
	beam_mesh.radial_segments = 16
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(BEAM_COLOR.r, BEAM_COLOR.g, BEAM_COLOR.b, 0.42)
	beam_mat.emission_enabled = true
	beam_mat.emission = BEAM_COLOR
	beam_mat.emission_energy_multiplier = 3.6
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, 5.5, 0.0)
	root.add_child(beam)

	# Ground halo ring.
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.72
	ring_mesh.outer_radius = 0.92
	ring_mesh.rings = 20
	ring_mesh.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(GOLD_COLOR.r, GOLD_COLOR.g, GOLD_COLOR.b, 0.85)
	ring_mat.emission_enabled = true
	ring_mat.emission = GOLD_COLOR
	ring_mat.emission_energy_multiplier = 3.0
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.08, 0.0)
	root.add_child(ring)

	# Floating 3D text tag.
	var tag := Label3D.new()
	tag.text = "+%d ETH Shard" % amount
	tag.font_size = 44
	tag.pixel_size = 0.009
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = GOLD_COLOR
	tag.outline_size = 10
	tag.outline_modulate = Color(0.04, 0.08, 0.12, 0.95)
	tag.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(tag)

	# Rising spinning ETH shard diamond that flies to the looter.
	var shard := Node3D.new()
	shard.position = Vector3(0.0, 1.0, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = BEAM_COLOR
	smat.emission_enabled = true
	smat.emission = BEAM_COLOR
	smat.emission_energy_multiplier = 3.2
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var top_m := CylinderMesh.new()
	top_m.top_radius = 0.005
	top_m.bottom_radius = 0.16
	top_m.height = 0.28
	top_m.radial_segments = 4
	var top_i := MeshInstance3D.new()
	top_i.mesh = top_m
	top_i.material_override = smat
	top_i.position = Vector3(0.0, 0.15, 0.0)
	shard.add_child(top_i)
	var bot_m := CylinderMesh.new()
	bot_m.top_radius = 0.16
	bot_m.bottom_radius = 0.005
	bot_m.height = 0.24
	bot_m.radial_segments = 4
	var bot_i := MeshInstance3D.new()
	bot_i.mesh = bot_m
	bot_i.material_override = smat
	bot_i.position = Vector3(0.0, -0.14, 0.0)
	shard.add_child(bot_i)
	root.add_child(shard)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.6, 0.0)
	light.light_color = BEAM_COLOR
	light.omni_range = 8.0
	light.light_energy = 3.5
	root.add_child(light)

	var start_pos := root.global_position + Vector3(0.0, 1.0, 0.0)
	var peak_pos := root.global_position + Vector3(0.0, 2.4, 0.0)
	var tw := world.create_tween()
	tw.tween_property(shard, "position:y", 2.4, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(shard, "rotation:y", TAU * 2.0, 1.2)
	tw.parallel().tween_property(tag, "position:y", 3.4, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(beam_mat, "albedo_color:a", 0.0, 2.2)
	tw.parallel().tween_property(ring, "scale", Vector3(2.2, 1.0, 2.2), 1.6)
	tw.parallel().tween_property(ring_mat, "albedo_color:a", 0.0, 1.6)
	tw.parallel().tween_property(light, "light_energy", 0.0, 2.0)
	if home != null and is_instance_valid(home):
		tw.chain().tween_method(func(w: float) -> void:
			if not is_instance_valid(shard) or not is_instance_valid(home):
				return
			shard.top_level = true
			var dest := home.global_position + Vector3(0.0, 1.45, 0.0)
			shard.global_position = peak_pos.lerp(dest, w)
			shard.rotation.y += 0.25
		, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		var _unused := start_pos
	tw.chain().tween_callback(func() -> void:
		_live.erase(root)
		if is_instance_valid(root):
			root.queue_free())


static func _quiet() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return true
	var game := loop.root.get_node_or_null("Game")
	return game != null and bool(game.get("autotest"))


static func _world(tree: SceneTree) -> Node:
	if tree == null:
		return null
	var world := tree.get_first_node_in_group("world")
	if world == null:
		world = tree.current_scene
	return world
