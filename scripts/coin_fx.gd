class_name CoinFx
extends RefCounted
## Coins burst out of a kill, then fly to the killer on that screen only.
## Everyone else sees the burst and the "+N ouro" text. Headless and the
## autotest spawn nothing. The wallet itself is updated by Game.


const GOLD := Color(1.0, 0.84, 0.28)
const MAX_COINS := 24

static var _live: Array[Node] = []


static func burst(tree: SceneTree, at: Vector3, amount: int, home: Node3D) -> void:
	if amount <= 0 or _quiet():
		return
	var world := _world(tree)
	if world == null:
		return
	CombatText.spawn_gold(tree, at, amount)
	var count := clampi(amount, 1, 8)
	for i in count:
		_coin(world, at, home, i, count)


static func _coin(world: Node, at: Vector3, home: Node3D, index: int, count: int) -> void:
	var coin := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.18
	mesh.bottom_radius = 0.18
	mesh.height = 0.045
	mesh.radial_segments = 12
	coin.mesh = mesh
	coin.material_override = _material()
	world.add_child(coin)
	coin.top_level = true
	coin.global_position = at + Vector3(0.0, 1.05, 0.0)
	coin.rotation = Vector3(PI * 0.5, randf() * TAU, 0.0)
	for evicted in FxLibrary.budget_evict(_live, MAX_COINS):
		if is_instance_valid(evicted):
			evicted.queue_free()
	_live.append(coin)
	var angle := TAU * float(index) / float(maxi(count, 1))
	var reach := randf_range(0.28, 0.85)
	var peak := coin.global_position + Vector3(cos(angle) * reach, randf_range(1.15, 1.85), sin(angle) * reach)
	var spin := coin.rotation.z + randf_range(2.0, 5.0)
	var tween := world.create_tween()
	tween.tween_property(coin, "global_position", peak, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(coin, "rotation:z", spin, 0.26)
	if home != null and is_instance_valid(home):
		tween.chain().tween_interval(0.04)
		tween.tween_method(func(weight: float) -> void:
			if not is_instance_valid(coin) or not is_instance_valid(home):
				return
			var dest := home.global_position + Vector3(0.0, 1.25, 0.0)
			coin.global_position = peak.lerp(dest, weight)
		, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func() -> void:
		_live.erase(coin)
		if is_instance_valid(coin):
			coin.queue_free())


static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GOLD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = GOLD
	mat.emission_energy_multiplier = 1.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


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
