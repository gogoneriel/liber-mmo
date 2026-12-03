extends Node3D
## The battlefield: small grassy field ringed by stone walls with the glowing
## Relíquia Central at its heart. Server spawns/despawns pawns; clients run
## the same scene and get pawns through the MultiplayerSpawner. The server
## never renders (headless) and builds no HUD.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const SPAWNS := {
	"aethor": Vector3(0.0, 1.5, 38.0),
	"drakhar": Vector3(0.0, 1.5, -38.0),
	"uni": Vector3(38.0, 1.5, 0.0),
}

var players_root: Node3D
var spawner: MultiplayerSpawner
var autotest_expected := 1


func _ready() -> void:
	add_to_group("world")
	if Game.autotest:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--expect-players="):
				autotest_expected = int(arg.substr(17))
	_build_environment()
	_build_players_root()
	if Game.preview:
		_spawn_preview()
	elif not Game.is_server:
		var hud := preload("res://scenes/hud.tscn").instantiate()
		add_child(hud)
		# The menu waits for the connection before opening this scene, so the
		# first register can land before "world" exists. Register again.
		var peer := multiplayer.multiplayer_peer
		if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			Game.register.rpc_id(1, Game.my_name, Game.my_faction)


func _physics_process(_delta: float) -> void:
	# The local client reads its own input and sends the intent to the server.
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return
	var me := players_root.get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	dir = dir.limit_length(1.0)
	me.server_move.rpc_id(1, dir)
	if Game.autotest:
		var seen := players_root.get_child_count()
		if seen >= autotest_expected:
			Game.autotest = false
			print("selftest: ok player=%s name=%s faction=%s players_seen=%d"
				% [multiplayer.get_unique_id(), me.info.get("name", "?"), me.info.get("faction", "?"), seen])
			get_tree().quit(0)


## Solo view: one local paladin at the Arbone spawn, no server.
func _spawn_preview() -> void:
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = "preview"
	pawn.position = SPAWNS["aethor"]
	players_root.add_child(pawn)
	var hud := preload("res://scenes/hud.tscn").instantiate()
	add_child(hud)


## Server: create the pawn of a registered player.
func spawn_player(id: int) -> void:
	if not multiplayer.is_server():
		return
	if players_root.has_node(str(id)):
		return
	var info: Dictionary = Game.players.get(id, {"faction": "aethor"})
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = str(id)
	pawn.position = SPAWNS.get(info.get("faction", "aethor"), SPAWNS["aethor"])
	players_root.add_child.call_deferred(pawn, true)


## Server: remove the pawn of a player that left.
func despawn_player(id: int) -> void:
	if not multiplayer.is_server():
		return
	var pawn := players_root.get_node_or_null(str(id))
	if pawn:
		pawn.queue_free()


func connection_lost() -> void:
	await get_tree().create_timer(1.0).timeout
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _build_environment() -> void:
	# Sky and sun.
	var environment := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.9)
	sky_mat.sky_horizon_color = Color(0.75, 0.85, 0.95)
	sky_mat.ground_bottom_color = Color(0.32, 0.28, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	environment.background_mode = Environment.BG_SKY
	environment.background_sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.12
	environment.glow_hdr_threshold = 1.0
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 30.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	# Ground.
	var ground := CSGBox3D.new()
	ground.size = Vector3(100.0, 1.0, 100.0)
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.use_collision = true
	var grass := StandardMaterial3D.new()
	# Dry grass and dirt, closer to the field in the target image.
	grass.albedo_color = Color(0.48, 0.40, 0.22)
	ground.material = grass
	add_child(ground)

	# Stone walls ringing the field.
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.42, 0.4)
	var wall_specs := [
		[Vector3(0.0, 2.0, -50.0), Vector3(100.0, 4.0, 2.0)],
		[Vector3(0.0, 2.0, 50.0), Vector3(100.0, 4.0, 2.0)],
		[Vector3(-50.0, 2.0, 0.0), Vector3(2.0, 4.0, 100.0)],
		[Vector3(50.0, 2.0, 0.0), Vector3(2.0, 4.0, 100.0)],
	]
	for spec in wall_specs:
		var wall := CSGBox3D.new()
		wall.position = spec[0]
		wall.size = spec[1]
		wall.use_collision = true
		wall.material = stone
		add_child(wall)
	# Corner towers, for the castle silhouette from the preview.
	for corner in [Vector3(-48.0, 4.0, -48.0), Vector3(48.0, 4.0, -48.0), Vector3(-48.0, 4.0, 48.0), Vector3(48.0, 4.0, 48.0)]:
		var tower := CSGCylinder3D.new()
		tower.position = corner
		tower.radius = 4.0
		tower.height = 10.0
		tower.sides = 8
		tower.use_collision = true
		tower.material = stone
		add_child(tower)
	_build_banners()

	# The Relíquia Central: a glowing gold crystal on a stone plinth.
	var plinth := CSGCylinder3D.new()
	plinth.position = Vector3(0.0, 0.6, 0.0)
	plinth.radius = 3.0
	plinth.height = 1.2
	plinth.sides = 8
	plinth.use_collision = true
	plinth.material = stone
	add_child(plinth)
	var crystal := CSGCylinder3D.new()
	crystal.position = Vector3(0.0, 3.4, 0.0)
	crystal.radius = 1.4
	crystal.height = 3.6
	crystal.sides = 6
	crystal.rotation_degrees = Vector3(0.0, 20.0, 0.0)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.8, 0.25)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.72, 0.2)
	gold.emission_energy_multiplier = 6.0
	crystal.material = gold
	add_child(crystal)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 3.5, 0.0)
	glow.light_color = Color(1.0, 0.78, 0.35)
	glow.omni_range = 24.0
	glow.light_energy = 2.5
	add_child(glow)


## One cloth per nation, hanging on the inside face of a wall.
func _build_banners() -> void:
	var cloths := [
		["drakhar", Vector3(-16.0, 2.5, -48.2), 0.0],
		["aethor", Vector3(16.0, 2.5, 48.2), 180.0],
		["uni", Vector3(48.2, 2.5, 0.0), 90.0],
	]
	for cloth in cloths:
		var mesh := QuadMesh.new()
		mesh.size = Vector2(2.4, 3.4)
		var banner := MeshInstance3D.new()
		banner.mesh = mesh
		banner.position = cloth[1]
		banner.rotation_degrees = Vector3(0.0, cloth[2], 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Game.nation_color(cloth[0])
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		banner.material_override = mat
		add_child(banner)


func _build_players_root() -> void:
	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	if Game.preview:
		return
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	spawner.spawn_path = players_root.get_path()
	spawner.add_spawnable_scene("res://scenes/player.tscn")
	add_child(spawner)
