extends Node3D
## The battlefield: small grassy field ringed by stone walls with the glowing
## Relíquia Central at its heart. Server spawns/despawns pawns and
## projectiles via reliable Game RPCs to ready peers; clients run the same
## scene and mirror the authoritative state smoothly. The server never renders
## (headless) and builds no HUD. The relic crystal and ring track the synced
## control state.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const PROJECTILE_SCENE := preload("res://scenes/projectile.tscn")
const SPAWNS := {
	"aethor": Vector3(0.0, 1.5, 38.0),
	"drakhar": Vector3(0.0, 1.5, -38.0),
	"uni": Vector3(38.0, 1.5, 0.0),
}
const INTENT_INTERVAL := 1.0 / 20.0
const INTENT_CHANGE_CAP := 0.025
const TOWER_PIECES := "res://assets/tower/environment/"
const TOWER_SKY := "res://assets/tower/environment/tower_sky_panorama.jpg"
const TOWER_GROUND_ALBEDO := "res://assets/tower/environment/tower_ground_albedo.jpg"
const TOWER_GROUND_NORMAL := "res://assets/tower/environment/tower_ground_normal.png"
const TOWER_GROUND_ROUGHNESS := "res://assets/tower/environment/tower_ground_roughness.jpg"
## The floor slab's rim stands this share of its width above the surface.
const TOWER_SLAB_RIM := 0.022
## Degrees that turn each piece's modeled front onto +Z.
const TOWER_PIECE_TURN := {
	"tower_env_wall": -90.0,
	"tower_env_pillar": -90.0,
	"tower_env_stairs": -90.0,
	"tower_env_statue": -90.0,
}
## Braziers flank the fight line; each one carries a warm light.
const TOWER_BRAZIERS := [
	Vector3(-42.0, 0.0, -7.0), Vector3(-42.0, 0.0, 7.0),
	Vector3(-24.0, 0.0, -16.0), Vector3(-24.0, 0.0, 16.0),
	Vector3(-4.0, 0.0, -16.0), Vector3(-4.0, 0.0, 16.0),
	Vector3(10.0, 0.0, -6.0), Vector3(10.0, 0.0, 6.0),
]
## Warm sconce fills grazing the perimeter cloister walls and boss stairs.
const TOWER_WALL_LIGHTS := [
	Vector3(-44.0, 5.2, -24.0), Vector3(-44.0, 5.5, 0.0), Vector3(-44.0, 5.2, 24.0),
	Vector3(-20.0, 5.2, -44.0), Vector3(-20.0, 5.2, 44.0),
	Vector3(10.0, 5.2, -44.0), Vector3(10.0, 5.2, 44.0),
]

var players_root: Node3D
var projectiles_root: Node3D
var autotest_expected := 1
var _intent_accum := 0.0
var _last_intent_dir := Vector2.ZERO
var _last_intent_sprint := false
var _last_intent_face := 0
var _crystal: CSGCylinder3D
var _ring: CSGCylinder3D
var _crystal_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _gold := Color(1.0, 0.8, 0.25)
var _tower_clearing := false
## Seconds the camp stays up after the last enemy falls, before the stair card.
const FLOOR_BEAT := 2.0
var _floor_beat := -1.0
var _tower_card: TowerCard
var _floor_start_level := 1
var _card_mode := ""
var _spawn_after_card := false
var _server_card_mode := ""
var _server_card_left := 0.0
var _leaving := false


func _ready() -> void:
	add_to_group("world")
	if Game.autotest:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--expect-players="):
				autotest_expected = int(arg.substr(17))
	# The painting has to be the first frame. Building the camp inside this
	# function kept the menu frozen, then the card's timer was already spent.
	if Game.preview and Game.tower:
		_open_tower_visit()
		return
	_build_players_root()
	_build_projectiles_root()
	_build_environment()
	if Game.tower and Game.is_server and multiplayer.is_server():
		_spawn_shopkeeper()
		_spawn_connected_players()
		return
	if Game.tower and not Game.preview and not Game.is_server:
		_mount_remote_tower_card()
		var hud := preload("res://scenes/hud.tscn").instantiate()
		add_child(hud)
		Game.notify_world_ready()
		_maybe_start_scenario()
		return
	_spawn_mobs()
	if Game.preview:
		_spawn_preview()
		# An automated choreography can play the solo preview too; only
		# activates with an explicit --scenario= argument.
		_maybe_start_scenario()
	elif not Game.is_server:
		var hud := preload("res://scenes/hud.tscn").instantiate()
		add_child(hud)
		Game.notify_world_ready()
		_maybe_start_scenario()
	elif Game.is_server and multiplayer.is_server():
		_spawn_connected_players()


func _physics_process(delta: float) -> void:
	if Game.preview and Game.tower and not Game.tower_hold:
		if _floor_beat >= 0.0:
			_floor_beat += delta
			if _floor_beat >= FLOOR_BEAT:
				_floor_beat = -1.0
				_open_tower_clear()
		else:
			_watch_tower_floor()
	elif Game.is_server and multiplayer.is_server() and Game.tower:
		_server_tower_step(delta)
	# The local client reads its own input and sends the intent to the server
	# at 20 Hz (plus immediately on input change, capped) via Game.
	if not Game.is_client_connected():
		return
	var me := players_root.get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return
	_intent_accum += delta
	var dir: Vector2 = me.steer_intent()
	var sprint: bool = me.sprint_held()
	var face_id: int = me.face_lock_id()
	var changed := dir.distance_squared_to(_last_intent_dir) > 0.0004 or sprint != _last_intent_sprint or face_id != _last_intent_face
	if _intent_accum >= INTENT_INTERVAL or (changed and _intent_accum >= INTENT_CHANGE_CAP):
		_intent_accum = 0.0
		_last_intent_dir = dir
		_last_intent_sprint = sprint
		_last_intent_face = face_id
		Game.send_move(dir, sprint, face_id)
	if Game.autotest:
		# The locked line is players_seen: dummies (faction mob), clones and shopkeeper never count.
		var seen := 0
		for child in players_root.get_children():
			if child.get("is_clone"):
				continue
			var fac := str(child.info.get("faction", ""))
			if fac != "mob" and fac != "npc":
				seen += 1
		if seen >= autotest_expected:
			Game.autotest = false
			print("selftest: ok player=%s name=%s faction=%s players_seen=%d"
				% [multiplayer.get_unique_id(), me.info.get("name", "?"), me.info.get("faction", "?"), seen])
			# Stay up until the test harness kills the process. Quitting here
			# despawns this pawn before the slower client can count it.
	_update_relig_visuals()


func _maybe_start_scenario() -> void:
	var scenario := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			scenario = arg.substr(11)
	if scenario.is_empty():
		return
	var driver := preload("res://scripts/scenario_client.gd").new()
	driver.scenario = scenario
	add_child(driver)


## Torre Infinita: paint the card, let that frame show, then load the camp
## under it. The hold starts only after the pawns exist.
func _open_tower_visit() -> void:
	_floor_start_level = Game.tower_level
	_open_first_card()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_build_environment()
	_build_players_root()
	_build_projectiles_root()
	var hud := preload("res://scenes/hud.tscn").instantiate()
	add_child(hud)
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = "preview"
	pawn.position = TowerData.PLAYER_SPAWN
	players_root.add_child(pawn)
	_spawn_shopkeeper()
	_spawn_tower_floor()
	if _tower_card != null:
		_tower_card.arm()
	_maybe_start_scenario()


## Solo view. Ver o campo keeps the Arbone spawn and the three training dummies.
func _spawn_preview() -> void:
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = "preview"
	pawn.position = SPAWNS["aethor"]
	players_root.add_child(pawn)
	_spawn_mob_instances()
	var hud := preload("res://scenes/hud.tscn").instantiate()
	add_child(hud)


## The Alquimista stands beside the entrance, facing the visitor, with no staff.
func _spawn_shopkeeper() -> void:
	if players_root.has_node("1900000001"):
		return
	var post := Vector3(13.5, 1.5, 2.5)
	var body := PLAYER_SCENE.instantiate()
	body.name = "1900000001"
	body.custom_info = {
		"name": "Alquimista",
		"faction": "npc",
		"class": "black_mage",
		"no_weapon": true,
	}
	body.position = post
	var toward := Vector2(TowerData.PLAYER_SPAWN.x - post.x, TowerData.PLAYER_SPAWN.z - post.z)
	if toward.length() > 0.001:
		body.rotation.y = atan2(toward.x, toward.y)
	if Game.is_server and multiplayer.is_server():
		Game.register_npc(1900000001, "Alquimista", "npc", "black_mage", {"no_weapon": true})
		players_root.add_child(body, true)
		Game.broadcast_spawn_pawn(body.build_spawn_spec())
	else:
		players_root.add_child(body)


## The current floor: three creatures on the war posts, and an elite boss behind them.
## Visitors stand at the entrance again, so the new bodies are not on them.
func _spawn_tower_floor() -> void:
	_return_tower_player()
	var floor_n := Game.tower_floor
	var party_n := 1 if Game.preview else maxi(1, Game.players.size())
	var classes: Array = TowerData.trio(floor_n)
	for index in classes.size():
		_add_tower_body(str(classes[index]), MobData.POSTS[index], false, floor_n, index, party_n)
	_add_tower_body(TowerData.boss_class(floor_n), TowerData.BOSS_POST, true, floor_n, 3, party_n)


func _add_tower_body(class_code: String, post: Vector3, boss: bool, floor_n: int, index: int, party_n: int = 1) -> void:
	var id := MobData.mob_id(index)
	var old := players_root.get_node_or_null(str(id))
	if old != null:
		_remove_pawn_now(old, id)
	var creature := TowerData.creature(class_code, boss)
	var body := PLAYER_SCENE.instantiate()
	body.name = str(id)
	var shown := Locale.line(Game.lang, "mob_" + creature)
	if shown.is_empty():
		shown = TowerData.BOSS_NAME if boss else TowerData.ENEMY_NAME
	var extra := {
		"creature": creature,
		"mesh": TowerData.creature_mesh(creature),
		"boss": boss,
		"floor": floor_n,
		"party_size": party_n,
	}
	body.custom_info = {
		"name": shown,
		"faction": MobData.FACTION,
		"class": class_code,
		"creature": creature,
		"mesh": TowerData.creature_mesh(creature),
		"boss": boss,
		"floor": floor_n,
		"party_size": party_n,
	}
	body.is_mob = true
	body.spawn_override = post
	body.has_spawn_override = true
	body.position = post
	if Game.is_server and multiplayer.is_server():
		Game.register_npc(id, shown, MobData.FACTION, class_code, extra)
		players_root.add_child(body, true)
		Game.broadcast_spawn_pawn(body.build_spawn_spec())
	else:
		players_root.add_child(body)


## Back to the entrance, looking west at the camp, with the last fight's velocity gone.
func _return_tower_player() -> void:
	if players_root == null:
		return
	var slot := 0
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or child.is_mob or child.is_clone:
			continue
		if child.has_method("_is_bystander") and child._is_bystander():
			continue
		if Game.is_server and multiplayer.is_server() and child.has_method("revive_for_tower_floor"):
			child.revive_for_tower_floor(slot)
		elif child.has_method("stand_at_tower_entrance"):
			child.stand_at_tower_entrance(slot)
		else:
			child.position = TowerData.entrance_position(slot)
		slot += 1


## A level-up or Perfect Party shift rescales every player pawn.
func refresh_tower_player() -> void:
	if players_root == null:
		return
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or child.is_mob or child.is_clone:
			continue
		if child.has_method("apply_tower_growth"):
			child.apply_tower_growth()


func _mount_remote_tower_card() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	_tower_card = TowerCard.new()
	_tower_card.finished.connect(_on_tower_card_finished)
	layer.add_child(_tower_card)
	add_child(layer)


## Multiplayer Tower client: display the server-synced floor or wipe card.
func apply_remote_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float) -> void:
	if _tower_card == null:
		_mount_remote_tower_card()
	_card_mode = mode
	_spawn_after_card = false
	if mode == "clear":
		AudioDirector.play_ui("floor_reward")
		_tower_card.open_clear(floor_n, leveled, level_n, gold_gain, perfect, hold_seconds, false)
	elif mode == "death":
		_tower_card.open_death(floor_n, level_n, hold_seconds, false)
	else:
		_tower_card.open_enter(perfect, hold_seconds, false)
	_tower_card.arm()


func _server_tower_step(delta: float) -> void:
	if _server_card_left > 0.0:
		_server_card_left -= delta
		if _server_card_left <= 0.0:
			var finished_mode := _server_card_mode
			_server_card_mode = ""
			_server_card_left = 0.0
			if finished_mode == "death":
				_reset_multiplayer_tower(false)
			elif finished_mode == "clear":
				_floor_start_level = Game.tower_level
				_spawn_tower_floor()
				Game.tower_hold = false
				Game.push_tower_state()
			else:
				Game.tower_hold = false
				Game.push_tower_state()
		return
	if Game.players.is_empty():
		return
	if _floor_beat >= 0.0:
		_floor_beat += delta
		if _floor_beat >= FLOOR_BEAT:
			_floor_beat = -1.0
			_open_tower_clear()
	else:
		_watch_tower_floor()


func on_tower_player_joined(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	var has_mobs := false
	for child in players_root.get_children():
		if not child.is_queued_for_deletion() and child.is_mob:
			has_mobs = true
			break
	if not has_mobs and _server_card_mode == "":
		_floor_start_level = Game.tower_level
		_spawn_tower_floor()
		Game.tower_hold = true
		_server_card_mode = "enter"
		_server_card_left = TowerCard.HOLD
		Game.push_tower_state()
		Game.broadcast_tower_card("enter", Game.tower_floor, false, Game.tower_level, 0, Game.tower_perfect_party, TowerCard.HOLD)
		return
	var party_n := maxi(1, Game.players.size())
	for child in players_root.get_children():
		if not child.is_queued_for_deletion() and child.is_mob and child.has_method("rescale_tower_mob"):
			child.rescale_tower_mob(party_n)
	if _server_card_left > 0.25 and _server_card_mode != "":
		Game.broadcast_tower_card(_server_card_mode, Game.tower_floor, false, Game.tower_level, 0, Game.tower_perfect_party, _server_card_left, peer_id)


func on_tower_player_left(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	if Game.players.is_empty():
		_reset_multiplayer_tower(false)
		return
	on_tower_player_died(peer_id)


func on_tower_player_died(exclude_id: int = 0) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	if Game.players.is_empty() or _server_card_mode == "death":
		return
	var living := 0
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or child.is_mob or child.is_clone:
			continue
		if exclude_id > 0 and int(child.owner_id) == exclude_id:
			continue
		if child.has_method("_is_bystander") and child._is_bystander():
			continue
		if child.alive:
			living += 1
	if living > 0:
		return
	Game.record_party_floor()
	_floor_beat = -1.0
	_tower_clearing = false
	Game.tower_hold = true
	_server_card_mode = "death"
	_server_card_left = TowerCard.HOLD
	Game.push_tower_state()
	Game.broadcast_tower_card("death", Game.tower_floor, false, Game.tower_level, 0, Game.tower_perfect_party, TowerCard.HOLD)


func _reset_multiplayer_tower(respawn_if_present: bool = true) -> void:
	_floor_beat = -1.0
	_tower_clearing = false
	_server_card_mode = ""
	_server_card_left = 0.0
	var old_mobs: Array = []
	for child in players_root.get_children():
		if child.is_mob or child.is_clone:
			old_mobs.append(child)
	for child in old_mobs:
		var mid := int(child.owner_id)
		Game.unregister_npc(mid)
		_remove_pawn_now(child, mid)
	Game.tower_floor = 1
	Game.tower_level = 1
	Game.tower_exp = 0
	Game.tower_hold = false
	_floor_start_level = 1
	if respawn_if_present and not Game.players.is_empty():
		_spawn_tower_floor()
		Game.record_party_floor()
		Game.push_tower_state()


func _open_first_card() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	_tower_card = TowerCard.new()
	_tower_card.finished.connect(_on_tower_card_finished)
	layer.add_child(_tower_card)
	add_child(layer)
	var forced := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tower-card="):
			forced = arg.substr(13)
	if forced == "clear":
		_card_mode = "clear"
		_tower_card.open_clear(2, false, Game.tower_level, 0, Game.tower_perfect_party)
	elif forced == "death":
		_card_mode = "death"
		_tower_card.open_death(Game.tower_floor, Game.tower_level)
	else:
		_card_mode = "enter"
		_tower_card.open_enter(Game.tower_perfect_party)


func _on_tower_card_finished() -> void:
	var mode := _card_mode
	_card_mode = ""
	if mode == "death":
		Game.end_tower()
		return
	if Game.preview:
		if _spawn_after_card:
			_spawn_after_card = false
			_spawn_tower_floor()
			_floor_start_level = Game.tower_level
		Game.tower_hold = false


## Death covers the camp, then the menu. The floor and level are the ones reached.
func show_tower_death() -> void:
	_floor_beat = -1.0
	_tower_clearing = false
	if _card_mode == "death":
		return
	Game.record_party_floor()
	if _tower_card == null:
		Game.end_tower()
		return
	_card_mode = "death"
	_spawn_after_card = false
	_tower_card.open_death(Game.tower_floor, Game.tower_level)
	_tower_card.arm()


## All four bodies down: let the last death read, then the card.
func _watch_tower_floor() -> void:
	if _tower_clearing or not Game.tower:
		return
	if Game.preview and _card_mode != "":
		return
	if not Game.preview and _server_card_mode != "":
		return
	var found := false
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or not child.is_mob:
			continue
		found = true
		if child.alive:
			return
	if not found:
		return
	_tower_clearing = true
	_floor_beat = 0.0


## Pay the clear, then the card, then the next floor.
func _open_tower_clear() -> void:
	var started := _floor_start_level
	var cleared := Game.tower_floor
	var bonus := GoldRules.clear_gold(cleared)
	Game.add_tower_exp(TowerData.CLEAR_EXP)
	Game.grant_tower_clear_gold(TowerData.PLAYER_SPAWN, bonus)
	Game.tower_floor += 1
	Game.record_party_floor()
	var leveled := Game.tower_level > started
	var doomed: Array = []
	for child in players_root.get_children():
		if child.is_mob or child.is_clone:
			doomed.append(child)
	if Game.is_server and multiplayer.is_server():
		for child in doomed:
			var mid := int(child.owner_id)
			Game.unregister_npc(mid)
			_remove_pawn_now(child, mid)
		_return_tower_player()
		Game.tower_hold = true
		_server_card_mode = "clear"
		_server_card_left = TowerCard.HOLD
		Game.push_tower_state()
		Game.broadcast_tower_card("clear", Game.tower_floor, leveled, Game.tower_level, bonus, Game.tower_perfect_party, TowerCard.HOLD)
		_tower_clearing = false
		return
	AudioDirector.play_ui("floor_reward")
	for child in doomed:
		child.remove_from_group("players")
		players_root.remove_child(child)
		child.free()
	_spawn_after_card = true
	_card_mode = "clear"
	if _tower_card != null:
		_tower_card.open_clear(Game.tower_floor, leveled, Game.tower_level, bonus, Game.tower_perfect_party)
		_tower_card.arm()
	else:
		_spawn_tower_floor()
		_floor_start_level = Game.tower_level
		_spawn_after_card = false
		_card_mode = ""
		Game.tower_hold = false
	_tower_clearing = false


## Build the three dummies as plain pawns with a fixed identity and post.
func _spawn_mob_instances() -> void:
	var server := Game.is_server and multiplayer.is_server()
	for index in MobData.POSTS.size():
		var id := MobData.mob_id(index)
		var dummy := PLAYER_SCENE.instantiate()
		dummy.name = str(id)
		dummy.custom_info = {"name": MobData.NAME, "faction": MobData.FACTION, "class": MobData.CLASS}
		dummy.is_mob = true
		dummy.spawn_override = MobData.POSTS[index]
		dummy.has_spawn_override = true
		dummy.position = MobData.POSTS[index]
		if server:
			Game.register_npc(id, MobData.NAME, MobData.FACTION, MobData.CLASS)
			players_root.add_child(dummy, true)
			Game.broadcast_spawn_pawn(dummy.build_spawn_spec())
		else:
			players_root.add_child(dummy)


## Server: the dummies join every real match, but never an autotest run
## unless --mobs is passed, so the legacy players_seen=2 check and the
## milestone-2 scenarios stay untouched.
func _spawn_mobs() -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	if Game.autotest and not "--mobs" in OS.get_cmdline_user_args():
		return
	_spawn_mob_instances()


## Server: create pawns for any already-ready players.
func _spawn_connected_players() -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	Game.flush_pending_ready_peers()
	for id in Game.live_peers():
		on_peer_world_ready(id)
		if Game.tower:
			on_tower_player_joined(id)


## Server: a peer registered and mounted World. Spawn their own pawn first so
## the client gets its camera immediately, then send existing pawns/projectiles.
func on_peer_world_ready(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	if not Game.is_peer_live(peer_id):
		return
	spawn_player(peer_id)
	for child in players_root.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			if int(child.owner_id) == peer_id:
				continue
			Game.broadcast_spawn_pawn(child.build_spawn_spec(), peer_id)
	for proj in projectiles_root.get_children():
		if is_instance_valid(proj) and not proj.is_queued_for_deletion():
			var pid := int(proj.get("proj_id"))
			if pid > 0:
				Game.sync_spawn_projectile.rpc_id(peer_id, pid, int(proj.caster_id), proj.position, proj.dir, float(proj.speed), proj.skill)


func spawn_player(id: int) -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	if not Game.is_peer_live(id):
		return
	if players_root.has_node(str(id)):
		return
	var info: Dictionary = Game.players.get(id, {"faction": "aethor", "class": "paladin"})
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = str(id)
	if Game.tower:
		var slot := maxi(0, Game.players.keys().find(id))
		pawn.position = TowerData.entrance_position(slot)
		pawn.rotation.y = -PI / 2.0
	else:
		pawn.position = SPAWNS.get(str(info.get("faction", "aethor")), SPAWNS["aethor"])
	players_root.add_child(pawn, true)
	Game.broadcast_spawn_pawn(pawn.build_spawn_spec())


## Client: materialize or update a pawn from the server's explicit spawn spec.
func spawn_remote_pawn(spec: Dictionary) -> void:
	if players_root == null:
		return
	var id := int(spec.get("id", 0))
	if id == 0:
		return
	var existing := players_root.get_node_or_null(str(id))
	if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		existing.apply_spawn_spec(spec)
		return
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = str(id)
	pawn.is_mob = bool(spec.get("is_mob", false))
	pawn.is_clone = bool(spec.get("is_clone", false))
	pawn.clone_owner_id = int(spec.get("clone_owner_id", 0))
	pawn.clone_ratio = float(spec.get("clone_ratio", CloneRules.DEFAULT_RATIO))
	pawn.clone_until = float(spec.get("clone_until", 0.0))
	var spec_info: Variant = spec.get("info", {})
	if spec_info is Dictionary and not (spec_info as Dictionary).is_empty():
		pawn.custom_info = (spec_info as Dictionary).duplicate(true)
	pawn.position = spec.get("pos", Vector3(0.0, 1.5, 0.0))
	pawn.rotation.y = float(spec.get("yaw", 0.0))
	players_root.add_child(pawn)
	pawn.apply_spawn_spec(spec)


## Server (or preview): materialize a targetable Assassin Shadow Clone pawn.
func spawn_shadow_clone(owner_pawn: CharacterBody3D, pos: Vector3, yaw: float, until: float, ratio: float, slot_index: int) -> CharacterBody3D:
	if players_root == null or owner_pawn == null:
		return null
	var cid := Game.next_clone_id()
	var clone := PLAYER_SCENE.instantiate() as CharacterBody3D
	clone.name = str(cid)
	clone.is_clone = true
	clone.clone_owner_id = owner_pawn.owner_id
	clone.clone_ratio = clampf(ratio, 0.05, 1.0)
	clone.clone_until = until
	clone.clone_slot_index = slot_index
	var cinfo: Dictionary = owner_pawn.info.duplicate(true)
	cinfo["is_clone"] = true
	cinfo["clone_owner"] = owner_pawn.owner_id
	cinfo["clone_ratio"] = clone.clone_ratio
	clone.custom_info = cinfo
	clone.position = pos
	clone.rotation.y = yaw
	players_root.add_child(clone, true)
	var owner_max_hp := int(owner_pawn.state.get("max_hp", ClassData.max_hp(owner_pawn.class_code)))
	var clone_hp := maxi(1, int(round(float(owner_max_hp) * clone.clone_ratio)))
	clone.state["max_hp"] = clone_hp
	clone.state["hp"] = clone_hp
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_spawn_pawn(clone.build_spawn_spec())
	return clone


## Server (or preview): remove an expired or slain Shadow Clone cleanly.
func despawn_shadow_clone(clone_pawn: CharacterBody3D) -> void:
	if clone_pawn == null or not is_instance_valid(clone_pawn) or clone_pawn.is_queued_for_deletion():
		return
	var cid := int(clone_pawn.owner_id)
	clone_pawn.remove_from_group("players")
	if clone_pawn.get_parent() != null:
		clone_pawn.get_parent().remove_child(clone_pawn)
	clone_pawn.queue_free()
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_despawn_pawn(cid)


## Client: remove a pawn cleanly once.
func despawn_remote_pawn(pawn_id: int) -> void:
	if players_root == null:
		return
	var pawn := players_root.get_node_or_null(str(pawn_id))
	if pawn == null:
		return
	pawn.remove_from_group("players")
	players_root.remove_child(pawn)
	pawn.queue_free()


## Server (or preview): launch a projectile (the pawn calls this through the group).
func spawn_projectile(spec: Dictionary) -> void:
	if not (Game.preview or (Game.is_server and multiplayer.is_server())):
		return
	var projectile := PROJECTILE_SCENE.instantiate()
	var pid := Game.next_projectile_id()
	projectile.proj_id = pid
	projectile.name = str(pid)
	projectile.caster_id = int(spec["caster_id"])
	projectile.caster_name = str(spec["caster_name"])
	projectile.caster_faction = str(spec["caster_faction"])
	projectile.position = spec["from"]
	projectile.dir = spec["dir"]
	projectile.speed = float(spec["speed"])
	projectile.remaining = float(spec["range"])
	projectile.skill = spec["skill"]
	projectiles_root.add_child(projectile, true)
	if not Game.preview:
		Game.broadcast_spawn_projectile(pid, projectile.caster_id, projectile.position, projectile.dir, projectile.speed, projectile.skill)


## Client: spawn a projectile with its exact initial flight vector and visuals.
func spawn_remote_projectile(proj_id: int, caster_id: int, pos: Vector3, dir: Vector3, speed: float, skill: Dictionary) -> void:
	if projectiles_root == null:
		return
	if projectiles_root.has_node(str(proj_id)):
		return
	var projectile := PROJECTILE_SCENE.instantiate()
	projectile.proj_id = proj_id
	projectile.name = str(proj_id)
	projectile.caster_id = caster_id
	projectile.position = pos
	projectile.dir = dir
	projectile.speed = speed
	projectile.skill = skill
	projectiles_root.add_child(projectile)


## Client: remove a projectile cleanly once.
func despawn_remote_projectile(proj_id: int) -> void:
	if projectiles_root == null:
		return
	var projectile := projectiles_root.get_node_or_null(str(proj_id))
	if projectile == null:
		return
	projectile.remove_from_group("projectiles")
	projectiles_root.remove_child(projectile)
	projectile.queue_free()


func _remove_pawn_now(pawn: Node, pawn_id: int) -> void:
	pawn.remove_from_group("players")
	if pawn.get_parent() == players_root:
		players_root.remove_child(pawn)
	pawn.queue_free()
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_despawn_pawn(pawn_id)


## Server: remove the pawn of a player that left, immediately and cleanly.
func despawn_player(id: int) -> void:
	if not multiplayer.is_server() or players_root == null:
		return
	var pawn := players_root.get_node_or_null(str(id))
	if pawn != null:
		_remove_pawn_now(pawn, id)
	else:
		Game.broadcast_despawn_pawn(id)


func connection_lost() -> void:
	if _leaving:
		return
	_leaving = true
	Game.close_peer()
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _build_environment() -> void:
	if Game.tower:
		_build_tower_hall()
		return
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
	# Multi-level HDR glow tuned so emissive skill shaders glow crisply
	# without washing out character silhouettes under blinding whiteout.
	environment.glow_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_intensity = 0.56
	environment.glow_strength = 0.86
	environment.glow_bloom = 0.09
	environment.glow_hdr_threshold = 1.25
	environment.glow_hdr_scale = 1.65
	environment.set_glow_level(1, 0.35)
	environment.set_glow_level(2, 0.65)
	environment.set_glow_level(3, 0.60)
	environment.set_glow_level(4, 0.25)
	environment.set_glow_level(5, 0.08)
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 30.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	# Ground (immediate StaticBody3D collider so pawns never clip on frame 1).
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, -0.5, 0.0), Vector3(100.0, 1.0, 100.0))
	var ground := CSGBox3D.new()
	ground.size = Vector3(100.0, 1.0, 100.0)
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.use_collision = false
	var grass := StandardMaterial3D.new()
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
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1])
		var wall := CSGBox3D.new()
		wall.position = spec[0]
		wall.size = spec[1]
		wall.use_collision = false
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
	var war_plinth_shape := CylinderShape3D.new()
	war_plinth_shape.radius = 3.0
	war_plinth_shape.height = 1.2
	_add_tower_collider(war_plinth_shape, Vector3(0.0, 0.6, 0.0), Vector3.ZERO)
	var plinth := CSGCylinder3D.new()
	plinth.position = Vector3(0.0, 0.6, 0.0)
	plinth.radius = 3.0
	plinth.height = 1.2
	plinth.sides = 8
	plinth.use_collision = false
	plinth.material = stone
	add_child(plinth)
	_crystal = CSGCylinder3D.new()
	_crystal.position = Vector3(0.0, 3.4, 0.0)
	_crystal.radius = 1.4
	_crystal.height = 3.6
	_crystal.sides = 6
	_crystal.rotation_degrees = Vector3(0.0, 20.0, 0.0)
	_crystal_material = StandardMaterial3D.new()
	_crystal_material.albedo_color = _gold
	_crystal_material.emission_enabled = true
	_crystal_material.emission = Color(1.0, 0.72, 0.2)
	_crystal_material.emission_energy_multiplier = 6.0
	_crystal.material = _crystal_material
	add_child(_crystal)

	# The capture ring: radius 8, flat on the ground, colored by the sync.
	_ring = CSGCylinder3D.new()
	_ring.position = Vector3(0.0, 0.1, 0.0)
	_ring.radius = 8.0
	_ring.height = 0.2
	_ring.sides = 32
	_ring_material = StandardMaterial3D.new()
	_ring_material.albedo_color = Color(_gold, 0.18)
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material = _ring_material
	add_child(_ring)

	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 3.5, 0.0)
	glow.light_color = Color(1.0, 0.78, 0.35)
	glow.omni_range = 24.0
	glow.light_energy = 2.5
	add_child(glow)


## The crystal keeps its gold while nobody holds; the ring shows who is
## alone inside the radius (faction color), white while contested.
func _update_relig_visuals() -> void:
	if _ring == null:
		return
	var control := Game.c_control if not (Game.is_server and multiplayer.is_server()) else Game.control
	var contested_flag := Game.c_contested if not (Game.is_server and multiplayer.is_server()) else Game.contested
	var holder_now := Game.c_holder if not (Game.is_server and multiplayer.is_server()) else Game.holder
	if contested_flag:
		_ring_material.albedo_color = Color(1.0, 1.0, 1.0, 0.28)
	elif holder_now != "":
		_ring_material.albedo_color = Color(Game.nation_color(holder_now), 0.18)
	elif not is_zero_approx(control):
		var leader := "aethor" if control > 0.0 else "drakhar"
		_ring_material.albedo_color = Color(Game.nation_color(leader), 0.18)
	else:
		_ring_material.albedo_color = Color(_gold, 0.18)
	_crystal_material.albedo_color = Game.nation_color(holder_now) if holder_now != "" else _gold


## Torre Infinita hall (docs/design/tower-dungeon.md): the field's ground,
## walls and plinth keep their colliders and sizes; the stone pieces only
## dress them and carry no collision. Infinite tower shaft sky, fog,
## moonlight, braziers and flagstone ground.
func _build_tower_hall() -> void:
	var environment := Environment.new()
	if ResourceLoader.exists(TOWER_SKY):
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = load(TOWER_SKY)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		environment.background_mode = Environment.BG_SKY
		environment.background_sky = sky
		environment.background_energy_multiplier = 0.85
	else:
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = Color(0.02, 0.025, 0.04)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.36, 0.4, 0.52)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_intensity = 0.58
	environment.glow_strength = 0.88
	environment.glow_bloom = 0.10
	environment.glow_hdr_threshold = 1.25
	environment.glow_hdr_scale = 1.65
	environment.set_glow_level(1, 0.35)
	environment.set_glow_level(2, 0.65)
	environment.set_glow_level(3, 0.62)
	environment.set_glow_level(4, 0.26)
	environment.set_glow_level(5, 0.08)
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.05, 0.07, 0.1)
	environment.fog_density = 0.014
	environment.fog_sky_affect = 0.12
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-62.0, 35.0, 0.0)
	moon.light_color = Color(0.62, 0.7, 0.95)
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	add_child(moon)

	var stone := StandardMaterial3D.new()
	if ResourceLoader.exists(TOWER_GROUND_ALBEDO):
		stone.albedo_texture = load(TOWER_GROUND_ALBEDO)
		stone.albedo_color = Color(1.05, 1.05, 1.08)
		stone.uv1_triplanar = true
		stone.uv1_world_triplanar = true
		stone.uv1_scale = Vector3(0.18, 0.18, 0.18)
		if ResourceLoader.exists(TOWER_GROUND_NORMAL):
			stone.normal_enabled = true
			stone.normal_texture = load(TOWER_GROUND_NORMAL)
			stone.normal_scale = 1.6
		if ResourceLoader.exists(TOWER_GROUND_ROUGHNESS):
			stone.roughness_texture = load(TOWER_GROUND_ROUGHNESS)
			stone.roughness = 1.0
		else:
			stone.roughness = 0.88
	else:
		stone.albedo_color = Color(0.17, 0.16, 0.15)
		stone.roughness = 0.95
	# Immediate StaticBody3D ground collider (never deferred CSG collision).
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, -0.5, 0.0), Vector3(100.0, 1.0, 100.0))
	var ground := CSGBox3D.new()
	ground.size = Vector3(100.0, 1.0, 100.0)
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.use_collision = false
	ground.material = stone
	add_child(ground)
	for spec in [
		[Vector3(0.0, 2.0, -50.0), Vector3(100.0, 4.0, 2.0)],
		[Vector3(0.0, 2.0, 50.0), Vector3(100.0, 4.0, 2.0)],
		[Vector3(-50.0, 2.0, 0.0), Vector3(2.0, 4.0, 100.0)],
		[Vector3(50.0, 2.0, 0.0), Vector3(2.0, 4.0, 100.0)],
	]:
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1])
	var plinth_shape := CylinderShape3D.new()
	plinth_shape.radius = 3.0
	plinth_shape.height = 1.2
	_add_tower_collider(plinth_shape, Vector3(0.0, 0.6, 0.0), Vector3.ZERO)
	var dais := CSGCylinder3D.new()
	dais.radius = 3.0
	dais.height = 1.2
	dais.sides = 8
	dais.position = Vector3(0.0, 0.6, 0.0)
	dais.material = stone
	add_child(dais)

	for piece in _tower_layout():
		_place_tower_piece(str(piece[0]), piece[1], float(piece[2]), float(piece[3]), str(piece[4]))
	for at in TOWER_BRAZIERS:
		var flame := OmniLight3D.new()
		flame.position = at + Vector3(0.0, 2.2, 0.0)
		flame.light_color = Color(1.0, 0.68, 0.3)
		flame.omni_range = 13.0
		flame.light_energy = 2.2
		add_child(flame)
	for at in TOWER_WALL_LIGHTS:
		var sconce := OmniLight3D.new()
		sconce.position = at
		sconce.light_color = Color(1.0, 0.74, 0.42)
		sconce.omni_range = 24.0
		sconce.light_energy = 1.65
		add_child(sconce)
	var altar_glow := OmniLight3D.new()
	altar_glow.position = Vector3(0.0, 3.0, 0.0)
	altar_glow.light_color = Color(0.4, 0.9, 0.85)
	altar_glow.omni_range = 10.0
	altar_glow.light_energy = 1.4
	add_child(altar_glow)


## [piece, position, yaw, size, fit]. A piece faces +Z at yaw 0. The hall
## dresses the fight line from the stairs whose foot meets the boss post
## (x -42) to the entrance (x 13); fog hides the rest of the 100 m field.
## The stairs pass through a doorway in the west wall; the altar rides the
## plinth dais.
func _tower_layout() -> Array:
	var layout: Array = [
		["tower_env_stairs", Vector3(-49.5, 0.0, 0.0), 90.0, 10.0, "width"],
		["tower_env_altar", Vector3(0.0, 1.2, 0.0), 90.0, 2.0, "height"],
		["tower_env_floor", Vector3(-35.0, 0.0, 0.0), 0.0, 26.0, "slab"],
		["tower_env_floor", Vector3(0.0, 0.004, 0.0), 22.5, 16.0, "slab"],
		["tower_env_floor", Vector3(13.0, 0.008, 0.0), 0.0, 9.0, "slab"],
		["tower_env_statue", Vector3(-44.0, 0.0, -27.0), 45.0, 4.0, "height"],
		["tower_env_statue", Vector3(-44.0, 0.0, 27.0), 135.0, 4.0, "height"],
		["tower_env_statue", Vector3(22.0, 0.0, -26.0), -45.0, 3.6, "height"],
		["tower_env_statue", Vector3(22.0, 0.0, 26.0), -135.0, 3.6, "height"],
	]
	for z in [-45.0, -35.0, -25.0, -15.0, -8.5, 8.5, 15.0, 25.0, 35.0, 45.0]:
		layout.append(["tower_env_wall", Vector3(-48.6, 0.0, z), 90.0, 10.4, "width"])
	for z in range(-45, 46, 10):
		layout.append(["tower_env_wall", Vector3(48.6, 0.0, float(z)), -90.0, 10.4, "width"])
	for x in range(-45, 46, 10):
		layout.append(["tower_env_wall", Vector3(float(x), 0.0, -48.6), 0.0, 10.4, "width"])
		layout.append(["tower_env_wall", Vector3(float(x), 0.0, 48.6), 180.0, 10.4, "width"])
	for x in [-44.0, -32.0, -20.0, -8.0, 4.0, 16.0]:
		layout.append(["tower_env_pillar", Vector3(x, 0.0, -20.0), 0.0, 7.5, "height"])
		layout.append(["tower_env_pillar", Vector3(x, 0.0, 20.0), 180.0, 7.5, "height"])
	for at in TOWER_BRAZIERS:
		layout.append(["tower_env_brazier", at, 0.0, 1.7, "height"])
	return layout


func _add_tower_collider(shape: Shape3D, at: Vector3, size: Vector3) -> void:
	if shape is BoxShape3D:
		(shape as BoxShape3D).size = size
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## One stone piece, scaled from its own bounds. fit "height" or "width"
## sets that size in meters; "slab" fits the width and sinks the piece so its
## walking surface, under the raised rim, sits just above the ground.
func _place_tower_piece(code: String, at: Vector3, yaw_deg: float, size: float, fit: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path := TOWER_PIECES + code + ".glb"
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	var piece := scene.instantiate() as Node3D
	var box := _piece_bounds(piece, Transform3D.IDENTITY)
	if box.size.y <= 0.0:
		piece.free()
		return
	var span := box.size.y if fit == "height" else maxf(box.size.x, box.size.z)
	var grow := size / span
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees = Vector3(0.0, yaw_deg + float(TOWER_PIECE_TURN.get(code, 0.0)), 0.0)
	piece.scale = Vector3.ONE * grow
	var center := box.get_center() * grow
	var floor_y := box.position.y * grow
	if fit == "slab":
		floor_y = (box.end.y - TOWER_SLAB_RIM * span) * grow - 0.03
	piece.position = Vector3(-center.x, -floor_y, -center.z)
	holder.add_child(piece)
	add_child(holder)


func _piece_bounds(node: Node, parent: Transform3D) -> AABB:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	var box := AABB()
	var started := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = here * (node as MeshInstance3D).mesh.get_aabb()
		started = true
	for child in node.get_children():
		var inner := _piece_bounds(child, here)
		if inner.size == Vector3.ZERO:
			continue
		box = inner if not started else box.merge(inner)
		started = true
	return box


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


func _build_projectiles_root() -> void:
	projectiles_root = Node3D.new()
	projectiles_root.name = "Projectiles"
	add_child(projectiles_root)
