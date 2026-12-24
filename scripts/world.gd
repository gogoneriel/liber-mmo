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
const INTENT_INTERVAL := 1.0 / 30.0
const INTENT_CHANGE_CAP := 0.016
const TOWER_PIECES := "res://assets/tower/environment/"
const CASTLE_PIECES := "res://assets/castle/environment/"
const CASTLE_TEXTURES := "res://assets/castle/textures/"
const TOWER_SKY := "res://assets/tower/environment/tower_sky_panorama.jpg"
const TOWER_GROUND_ALBEDO := "res://assets/tower/environment/tower_ground_albedo.jpg"
const TOWER_GROUND_NORMAL := "res://assets/tower/environment/tower_ground_normal.png"
const TOWER_GROUND_ROUGHNESS := "res://assets/tower/environment/tower_ground_roughness.jpg"
const MINE_GROUND_ALBEDO := "res://assets/tower/environment/lower_mines/mine_ground_albedo.jpg"
const MINE_GROUND_NORMAL := "res://assets/tower/environment/lower_mines/mine_ground_normal.png"
const MINE_GROUND_ROUGHNESS := "res://assets/tower/environment/lower_mines/mine_ground_roughness.jpg"
## The floor slab's rim stands this share of its width above the surface.
const TOWER_SLAB_RIM := 0.022
const BIOME_ENV_KITS := {
	"lower_mines": {
		"wall": "lower_mines/mine_wall",
		"wall_w": 10.6,
		"albedo": "res://assets/tower/environment/lower_mines/mine_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/lower_mines/mine_ground_normal.png",
		"roughness": "res://assets/tower/environment/lower_mines/mine_ground_roughness.jpg",
		"uv_scale": 0.20,
	},
	"elven_ward": {
		"wall": "elven_ward/ward_wall",
		"wall_w": 11.4,
		"albedo": "res://assets/tower/environment/elven_ward/ward_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/elven_ward/ward_ground_normal.png",
		"roughness": "res://assets/tower/environment/elven_ward/ward_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
	"construct_forges": {
		"wall": "construct_forges/forge_wall",
		"wall_w": 11.2,
		"albedo": "res://assets/tower/environment/construct_forges/forge_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/construct_forges/forge_ground_normal.png",
		"roughness": "res://assets/tower/environment/construct_forges/forge_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
	"underdark_breach": {
		"wall": "underdark_breach/breach_wall",
		"wall_w": 11.2,
		"albedo": "res://assets/tower/environment/underdark_breach/breach_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/underdark_breach/breach_ground_normal.png",
		"roughness": "res://assets/tower/environment/underdark_breach/breach_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
	"scroll_vaults": {
		"wall": "scroll_vaults/vault_wall",
		"wall_w": 11.2,
		"albedo": "res://assets/tower/environment/scroll_vaults/vault_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/scroll_vaults/vault_ground_normal.png",
		"roughness": "res://assets/tower/environment/scroll_vaults/vault_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
	"mythallar_sanctum": {
		"wall": "mythallar_sanctum/sanctum_arch_wall",
		"wall_w": 11.2,
		"albedo": "res://assets/tower/environment/mythallar_sanctum/sanctum_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/mythallar_sanctum/sanctum_ground_normal.png",
		"roughness": "res://assets/tower/environment/mythallar_sanctum/sanctum_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
	"obsidian_spire": {
		"wall": "tower_env_wall",
		"wall_w": 10.4,
		"albedo": "res://assets/tower/environment/tower_ground_albedo.jpg",
		"normal": "res://assets/tower/environment/tower_ground_normal.png",
		"roughness": "res://assets/tower/environment/tower_ground_roughness.jpg",
		"uv_scale": 0.18,
	},
}
## Degrees that turn each piece's modeled front onto +Z.
const TOWER_PIECE_TURN := {
	"tower_env_wall": -90.0,
	"tower_env_pillar": -90.0,
	"tower_env_stairs": -90.0,
	"tower_env_statue": -90.0,
	"lower_mines/mine_wall": -90.0,
	"lower_mines/mine_stairs": -90.0,
	"elven_ward/ward_wall": -90.0,
	"construct_forges/forge_wall": -90.0,
	"underdark_breach/breach_wall": -90.0,
	"scroll_vaults/vault_wall": 0.0,
	"mythallar_sanctum/sanctum_arch_wall": -90.0,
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
## Perimeter boxes in hall-local space. The west wall is split so the stair
## arch around z = 0 stays open; the wall meshes already leave that gap.
const TOWER_PERIMETER := [
	[Vector3(0.0, 2.0, -50.0), Vector3(100.0, 4.0, 2.0)],
	[Vector3(0.0, 2.0, 50.0), Vector3(100.0, 4.0, 2.0)],
	[Vector3(50.0, 2.0, 0.0), Vector3(2.0, 4.0, 100.0)],
	[Vector3(-50.0, 2.0, -28.0), Vector3(2.0, 4.0, 44.0)],
	[Vector3(-50.0, 2.0, 28.0), Vector3(2.0, 4.0, 44.0)],
]

var players_root: Node3D
var projectiles_root: Node3D
var autotest_expected := 1
var _intent_accum := 0.0
var _last_intent_dir := Vector2.ZERO
var _last_intent_sprint := false
var _last_intent_face := 0
var _input_seq := 0
var _crystal: MeshInstance3D
var _ring: MeshInstance3D
var _zone_mat_cache := {}
var _crystal_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _war_relic_beam_mat: StandardMaterial3D
var _champion_banner_mats: Array = []
var _gold := Color(1.0, 0.8, 0.25)
var _tower_clearing := false
var _tower_card: TowerCard
## Temporary view while waiting for the server spawn RPC (avoids a gray screen).
var _lobby_cam: Camera3D
var _floor_start_level := 1
var _card_mode := ""
var _spawn_after_card := false
var _server_card_mode := ""
var _server_card_left := 0.0
var _leaving := false
var _tower_env: Environment
var _tower_sky: Sky
var _tower_moon: DirectionalLight3D
var _tower_shell: Node3D
var _tower_stone_shell: Node3D
var _tower_mine_shell: Node3D
var _tower_floor_root: Node3D
var _tower_rendered_floor := 0
var _tower_obstacles: Array = []
## Static cover, ground, and perimeter for each occupied floor. These stay
## put when the visual shell moves to the floor the local camera is on.
var _floor_physics := {}
var _stairs_portal_root: Node3D
var _stairs_beam: MeshInstance3D
var _stairs_ring: MeshInstance3D
var _stairs_light: OmniLight3D
var _stairs_spin := 0.0
var _pending_clear_gold := 0
var _pending_clear_leveled := false
## Shared open Tower: per-floor portal deadlines and which floors have mobs.
var _floor_portal_until := {}
var _spawned_floors := {}
var _floor_start_levels := {}
var _war_arena_root: Node3D
var _castle_root: Node3D
var _war_castle_root: Node3D
var _wc_relic_root: Node3D
var _wc_relic_crystal: MeshInstance3D
var _wc_relic_crystal_mat: StandardMaterial3D
var _wc_relic_ring: MeshInstance3D
var _wc_relic_ring_mat: StandardMaterial3D
var _wc_relic_fill: MeshInstance3D
var _wc_relic_fill_mat: StandardMaterial3D
var _wc_relic_beam: MeshInstance3D
var _wc_relic_beam_mat: StandardMaterial3D
var _wc_relic_light: OmniLight3D
var _wc_spin := 0.0
var _solo_bot_ids: Array[int] = []
var _castle_piece_bounds := {}
var _tower_piece_scenes := {}
var _tower_piece_bounds := {}
var _active_realm := ""
var _hud: Control
var _local_pawn_spawned := false
var _pending_spawn_specs: Array = []
var _reconnecting := false
var _reconnect_attempt := 0
var _ascend_cooldown := 0.0
var _dungeon_portal_cooldown := 0.0
var _start_zone_dispatched := false
var _castle_dungeon_portals: Array = []
var _warstone_ring_mat: StandardMaterial3D
var _warstone_outer_ring_mat: StandardMaterial3D
var _warstone_crown: MeshInstance3D
var _warstone_crown_mat: StandardMaterial3D
var _warstone_spin := 0.0
var _warstone_light: OmniLight3D
var _warstone_label: Label3D
var _mmorpg_dungeon_physics := {}
var _mmorpg_dungeon_spawned := {}
var _mmorpg_dungeon_portals := {}
var _mmorpg_dungeon_visual_root: Node3D
var _mmorpg_dungeon_visual_key := ""
var _mmorpg_dungeon_stairs_root: Node3D


func _should_slice_build() -> bool:
	return not Game.is_server and not Game.autotest and DisplayServer.get_name() != "headless"


func _ready() -> void:
	add_to_group("world")
	if Game.autotest:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--expect-players="):
				autotest_expected = int(arg.substr(17))
	if Game.tower and not Game.tower_state_changed.is_connected(_on_tower_state_changed):
		Game.tower_state_changed.connect(_on_tower_state_changed)
	if not Game.tower and not Game.castle_state_changed.is_connected(_on_match_state_changed):
		Game.castle_state_changed.connect(_on_match_state_changed)
	if not Game.tower and not Game.progression_changed.is_connected(_on_match_state_changed):
		Game.progression_changed.connect(_on_match_state_changed)
	if not Game.dungeon_mode_changed.is_connected(_refresh_castle_portal_mode_visuals):
		Game.dungeon_mode_changed.connect(_refresh_castle_portal_mode_visuals)
	# The painting has to be the first frame. Building the camp inside this
	# function kept the menu frozen, then the card's timer was already spent.
	if Game.preview and Game.tower:
		Game.hide_loading()
		_open_tower_visit()
		return
	_build_players_root()
	_build_projectiles_root()
	if _should_slice_build():
		var vp := get_viewport()
		if vp != null:
			vp.mesh_lod_threshold = 2.5
		_finish_ready_sliced()
		return
	_build_environment()
	_after_environment_ready()


func _finish_ready_sliced() -> void:
	await _build_environment_sliced()
	if not is_inside_tree():
		return
	_after_environment_ready()


func _after_environment_ready() -> void:
	if not Game.is_server and not Game.autotest and DisplayServer.get_name() != "headless":
		FxShaders.prewarm_all(self)
		BloodFx.prewarm(self)
	if Game.tower and Game.is_server and multiplayer.is_server():
		_spawn_shopkeeper()
		_spawn_connected_players()
		return
	if Game.tower and not Game.preview and not Game.is_server:
		_mount_remote_tower_card()
		_hud = preload("res://scenes/hud.tscn").instantiate()
		_hud.visible = false
		add_child(_hud)
		_mount_lobby_camera()
		Game.notify_world_ready()
		_maybe_start_scenario()
		_check_client_entry_ready()
		return
	if Game.preview:
		Game.hide_loading()
		_spawn_preview()
		# An automated choreography can play the solo preview too; only
		# activates with an explicit --scenario= argument.
		_maybe_start_scenario()
	elif not Game.is_server:
		_hud = preload("res://scenes/hud.tscn").instantiate()
		_hud.visible = Game.autotest
		add_child(_hud)
		# War / Castle Square join: hold a temporary camera until spawn RPC.
		_mount_lobby_camera()
		Game.notify_world_ready()
		_maybe_start_scenario()
		_check_client_entry_ready()
	elif Game.is_server and multiplayer.is_server():
		_spawn_connected_players()


func _process(_delta: float) -> void:
	_spin_ground_drops(_delta)
	_update_war_castle_relic_visuals(_delta)
	_step_dungeon_walk_portals(_delta)
	if not _pending_spawn_specs.is_empty():
		var built := 0
		var budget := 3 if Game.tower else 1
		while built < budget and not _pending_spawn_specs.is_empty():
			var idx := _next_pending_spawn_index()
			var spec: Dictionary = _pending_spawn_specs[idx]
			_pending_spawn_specs.remove_at(idx)
			_materialize_remote_pawn(spec)
			built += 1
			if not Game.tower:
				break


func _next_pending_spawn_index() -> int:
	if Game.tower:
		for i in range(_pending_spawn_specs.size()):
			var s: Dictionary = _pending_spawn_specs[i]
			var inf: Variant = s.get("info", {})
			var sf := 0
			if inf is Dictionary:
				sf = int((inf as Dictionary).get("tower_floor", (inf as Dictionary).get("floor", 0)))
			if sf <= 0 and s.get("pos") is Vector3:
				sf = TowerData.floor_from_y((s.get("pos") as Vector3).y)
			if sf == Game.tower_floor:
				return i
	elif Game.is_mmorpg_active():
		var my_zone := Game.my_zone_id
		for i in range(_pending_spawn_specs.size()):
			var s: Dictionary = _pending_spawn_specs[i]
			var inf: Variant = s.get("info", {})
			if inf is Dictionary and str((inf as Dictionary).get("zone_id", "")) == my_zone:
				return i
	return 0


func _check_client_entry_ready() -> void:
	if Game.preview or Game.is_server:
		return
	var realm_ready := Game.tower or Game.war_demo or Game.c_castle_known
	if not (realm_ready and _local_pawn_spawned):
		return
	_reconnecting = false
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var srv_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		if srv_peer != null:
			srv_peer.set_timeout(32, 10000, 30000)
	Game.hide_loading()
	_maybe_fast_travel_from_menu()


## Menu Map fast travel: once the join has landed and the pawn spawned, hop
## to the paid zone. The server validates and charges TravelRules cost.
func _maybe_fast_travel_from_menu() -> void:
	if not _start_zone_dispatched and not OS.has_feature("template") and not (Game.is_server and multiplayer.is_server()):
		var uargs := OS.get_cmdline_user_args()
		var start_pvp := "--start-pvp" in uargs
		var start_panel := ""
		for a in uargs:
			if a.begins_with("--start-panel="):
				start_panel = a.substr(14)
		if not start_panel.is_empty():
			get_tree().create_timer(2.4).timeout.connect(func() -> void:
				if _hud == null or not is_instance_valid(_hud):
					return
				if start_panel == "map":
					_hud.call("toggle_floor_map")
				elif _hud.has_method("open_hud_panel"):
					_hud.call("open_hud_panel", start_panel)
			)
		for dbg_arg in uargs:
			if dbg_arg.begins_with("--start-zone="):
				_start_zone_dispatched = true
				var dbg_zone := dbg_arg.substr(13)
				if DungeonRules.is_dungeon_zone(dbg_zone):
					get_tree().create_timer(0.25).timeout.connect(func() -> void: Game.request_dungeon_travel(dbg_zone, 1, start_pvp))
					return
				get_tree().create_timer(0.25).timeout.connect(func() -> void: Game.request_zone_travel(dbg_zone))
				return
	var target := str(Game.pending_fast_travel_zone)
	if target.is_empty() or Game.tower or Game.preview:
		return
	Game.pending_fast_travel_zone = ""
	get_tree().create_timer(2.0).timeout.connect(func() -> void: Game.request_zone_travel(target, 1, true))


func _exit_tree() -> void:
	if Game.tower_state_changed.is_connected(_on_tower_state_changed):
		Game.tower_state_changed.disconnect(_on_tower_state_changed)
	if Game.castle_state_changed.is_connected(_on_match_state_changed):
		Game.castle_state_changed.disconnect(_on_match_state_changed)
	if Game.progression_changed.is_connected(_on_match_state_changed):
		Game.progression_changed.disconnect(_on_match_state_changed)
	if Game.ground_drops_changed.is_connected(_sync_ground_drop_visuals):
		Game.ground_drops_changed.disconnect(_sync_ground_drop_visuals)
	if Game.dungeon_mode_changed.is_connected(_refresh_castle_portal_mode_visuals):
		Game.dungeon_mode_changed.disconnect(_refresh_castle_portal_mode_visuals)


func _on_match_state_changed() -> void:
	if Game.tower:
		return
	_apply_realm_for_phase()
	_check_client_entry_ready()


func _apply_realm_for_phase() -> void:
	if Game.tower or Game.uses_war_castle_at_origin():
		return
	if _war_arena_root == null or _castle_root == null:
		return
	# Never flash the War arena before the server tells us whether we are in the Castle Square.
	if not Game.preview and not Game.is_server and not Game.c_castle_known:
		_active_realm = ""
		_set_realm_active(_castle_root, false)
		_set_realm_active(_war_arena_root, false)
		return
	if Game.is_mmorpg_active():
		_apply_mmorpg_realm()
		return
	var want := "castle" if Game.is_peacetime_castle() else "war"
	if _active_realm == want:
		return
	_active_realm = want
	var is_castle := want == "castle"
	_set_realm_active(_castle_root, is_castle)
	_set_realm_active(_war_arena_root, not is_castle)
	if Game.is_server and multiplayer.is_server():
		if is_castle:
			_clear_war_mobs()
			_sync_castle_npcs(true)
		else:
			_sync_castle_npcs(false)
			_spawn_mobs()


func _set_realm_active(root: Node, active: bool) -> void:
	if root is Node3D:
		(root as Node3D).visible = active
	if root is CollisionShape3D:
		(root as CollisionShape3D).disabled = not active
	for child in root.get_children():
		_set_realm_active(child, active)


func _on_tower_state_changed() -> void:
	if not Game.tower:
		return
	if _tower_floor_root != null and _tower_rendered_floor != Game.tower_floor:
		_rebuild_tower_floor_arena(Game.tower_floor)
	else:
		_ensure_floor_ground(Game.tower_floor)
	if not Game.preview and not Game.is_server:
		_prune_client_off_floor_entities(Game.tower_floor)
	_sync_stairs_portal_visual()
	_refresh_tower_pawn_visibility()


func _prune_client_off_floor_entities(active_floor: int) -> void:
	var target := maxi(1, active_floor)
	for i in range(_pending_spawn_specs.size() - 1, -1, -1):
		var s: Dictionary = _pending_spawn_specs[i]
		if not Game._is_tower_floor_scoped_spec(s):
			continue
		if Game._tower_spec_floor(s) != target:
			_pending_spawn_specs.remove_at(i)
	if players_root == null:
		return
	var doomed: Array = []
	for child in players_root.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not Game._is_tower_floor_scoped_pawn(child):
			continue
		if _pawn_floor(child) != target:
			doomed.append(child)
	for child in doomed:
		child.remove_from_group("players")
		if child.get_parent() == players_root:
			players_root.remove_child(child)
		child.queue_free()


func _refresh_tower_pawn_visibility() -> void:
	if players_root == null:
		return
	for child in players_root.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion() and child.has_method("_apply_visual_state"):
			child._apply_visual_state()


func get_tower_obstacles() -> Array:
	return _tower_obstacles


func is_near_stairs() -> bool:
	if not Game.tower or not Game.tower_stairs_open or Game.tower_hold:
		return false
	if Game.tower_portal_until > 0.0 and Game.clock() >= Game.tower_portal_until:
		return false
	var me := _local_tower_pawn()
	if me == null or not me.alive:
		return false
	var floor_n := _pawn_floor(me)
	var stairs := TowerFloors.STAIRS_POS + TowerData.floor_offset(floor_n)
	var d := Vector2(me.position.x - stairs.x, me.position.z - stairs.z).length()
	return d <= TowerFloors.STAIRS_REACH + 1.5


func _pawn_floor(pawn: Node) -> int:
	if pawn == null:
		return maxi(1, Game.tower_floor)
	if pawn.get("info") != null and typeof(pawn.info) == TYPE_DICTIONARY:
		return maxi(1, int(pawn.info.get("tower_floor", Game.tower_floor)))
	return maxi(1, Game.tower_floor)


func floor_portal_open(floor_n: int, now: float = -1.0) -> bool:
	var clock := now if now >= 0.0 else Game.sim_clock
	return clock < floor_portal_deadline(floor_n)


func floor_portal_deadline(floor_n: int) -> float:
	return float(_floor_portal_until.get(maxi(1, floor_n), 0.0))


func _local_tower_pawn() -> Node:
	for node in get_tree().get_nodes_in_group("players"):
		if node.get("arm") != null:
			return node
	return null


func _unhandled_input(event: InputEvent) -> void:
	if not Game.tower or not Game.tower_stairs_open or Game.tower_hold or Game.ui_modal_open:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_E and is_near_stairs():
		get_viewport().set_input_as_handled()
		request_ascend_stairs()


func request_ascend_stairs() -> void:
	if not Game.tower or not Game.tower_stairs_open or Game.tower_hold:
		return
	if Game.tower_portal_until > 0.0 and Game.clock() >= Game.tower_portal_until:
		return
	if Game.preview:
		_begin_tower_ascent()
	elif Game.is_client_connected():
		if _ascend_cooldown > 0.0:
			return
		_ascend_cooldown = 0.45
		Game.request_tower_ascend()


func _physics_process(delta: float) -> void:
	if _ascend_cooldown > 0.0:
		_ascend_cooldown = maxf(0.0, _ascend_cooldown - delta)
	if Game.tower and _stairs_portal_root != null:
		_step_stairs_portal_fx(delta)
	if Game.preview and Game.tower and not Game.tower_hold:
		_watch_tower_floor()
		_sync_local_portal_flag()
		if Game.tower_stairs_open:
			var me := _local_tower_pawn()
			if me != null and me.alive and is_near_stairs():
				var stairs := TowerFloors.STAIRS_POS + TowerData.floor_offset(_pawn_floor(me))
				var d := Vector2(me.position.x - stairs.x, me.position.z - stairs.z).length()
				if d <= TowerFloors.STAIRS_REACH * 0.72:
					_begin_tower_ascent()
	elif Game.is_server and multiplayer.is_server() and Game.tower:
		_server_tower_step(delta)
	elif Game.tower and not Game.is_server and Game.tower_stairs_open and not Game.tower_hold:
		var me_c := _local_tower_pawn()
		if me_c != null and me_c.alive and _ascend_cooldown <= 0.0 and is_near_stairs():
			var stairs_c := TowerFloors.STAIRS_POS + TowerData.floor_offset(_pawn_floor(me_c))
			var d_c := Vector2(me_c.position.x - stairs_c.x, me_c.position.z - stairs_c.z).length()
			if d_c <= TowerFloors.STAIRS_REACH * 0.85:
				request_ascend_stairs()
	_update_relig_visuals()
	# The local client reads its own input and sends the intent to the server
	# at 30 Hz (plus immediately on input/stop edge) via Game, tagged with a
	# monotonic sequence number for client-side prediction reconciliation.
	if not Game.is_client_connected():
		return
	var me := players_root.get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return
	_intent_accum += delta
	var dir: Vector2 = me.steer_intent()
	var sprint: bool = me.sprint_held()
	var face_id: int = me.face_lock_id()
	var stop_edge := dir.length_squared() <= 0.0001 and _last_intent_dir.length_squared() > 0.0001
	var changed := dir.distance_squared_to(_last_intent_dir) > 0.0004 or sprint != _last_intent_sprint or face_id != _last_intent_face
	if _intent_accum >= INTENT_INTERVAL or stop_edge or (changed and _intent_accum >= INTENT_CHANGE_CAP):
		_intent_accum = 0.0
		_last_intent_dir = dir
		_last_intent_sprint = sprint
		_last_intent_face = face_id
		_input_seq += 1
		if me.has_method("record_predicted_input"):
			me.record_predicted_input(_input_seq)
		Game.send_move(dir, sprint, face_id, _input_seq)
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
	var floor_n := maxi(1, Game.tower_floor)
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = "preview"
	pawn.position = TowerData.entrance_on_floor(0, floor_n)
	players_root.add_child(pawn)
	if typeof(pawn.info) == TYPE_DICTIONARY:
		pawn.info["tower_floor"] = floor_n
	_spawn_shopkeeper()
	_spawn_tower_floor(floor_n, false)
	if _tower_card != null:
		_tower_card.arm()
	_maybe_start_scenario()


## Solo view. Ver o campo keeps the Arbone spawn and the three training dummies;
## Castle Battle preview opens the 2-ring War Castle (zero NPCs, 3 gates, outer
## nation bases, full 10s/5s Relic Carry & Steal loop, optional 2 enemy bots).
func _spawn_preview() -> void:
	var pawn := PLAYER_SCENE.instantiate()
	pawn.name = "preview"
	if Game.castle_preview:
		pawn.position = WarCastleLayout.spawn_point(1, Game.my_faction, 0.0)
		pawn.rotation.y = WarCastleLayout.spawn_yaw(Game.my_faction)
		players_root.add_child(pawn)
		Game.init_solo_war_castle()
	elif Game.mmorpg:
		pawn.position = ZoneRules.spawn_point(ZoneRules.ZONE_CASTLE, 1, Game.my_faction)
		var near_npc := {}
		if not OS.has_feature("template"):
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--near-npc="):
					near_npc = CastleLayout.npc_by_code(a.substr(11))
					if near_npc.is_empty():
						near_npc = ZoneRules.zone_npc_by_code(a.substr(11))
		if not near_npc.is_empty():
			var npos: Vector3 = near_npc["pos"]
			pawn.position = npos + Vector3(0.0, 0.0, -3.2 if npos.z > 0.0 else 3.2)
		players_root.add_child(pawn)
		if not near_npc.is_empty():
			pawn.set("_cam_yaw", PI if (near_npc["pos"] as Vector3).z > 0.0 else 0.0)
		_sync_castle_npcs(true)
		_boot_mmorpg_preview()
		if not OS.has_feature("template"):
			_apply_preview_dev_args()
	else:
		pawn.position = SPAWNS["aethor"]
		players_root.add_child(pawn)
		_spawn_mob_instances()
	var hud := preload("res://scenes/hud.tscn").instantiate()
	add_child(hud)


func has_solo_war_bots() -> bool:
	var alive_nodes := 0
	if players_root != null:
		for bid in _solo_bot_ids:
			if players_root.has_node(str(bid)):
				alive_nodes += 1
	return alive_nodes > 0


func toggle_solo_war_bots() -> bool:
	if not (Game.preview and Game.castle_preview) or players_root == null:
		return false
	if has_solo_war_bots():
		for bid in _solo_bot_ids:
			var node := players_root.get_node_or_null(str(bid))
			if node != null:
				node.remove_from_group("players")
				players_root.remove_child(node)
				node.queue_free()
		_solo_bot_ids.clear()
		return false
	var enemy_nations: Array[String] = []
	for nat in ["drakhar", "aethor", "uni"]:
		if nat != Game.my_faction:
			enemy_nations.append(nat)
	var bot_classes := ["warrior", "archer"]
	var bot_names := ["Bot Vanguard", "Bot Ranger"]
	_solo_bot_ids.clear()
	for i in mini(2, enemy_nations.size()):
		var bid := 1950000001 + i
		var nat := enemy_nations[i]
		var bot := PLAYER_SCENE.instantiate()
		bot.name = str(bid)
		bot.custom_info = {
			"name": bot_names[i],
			"faction": nat,
			"class": bot_classes[i],
			"mob": true,
			"war_bot": true,
			"max_hp": 110,
			"strike_damage": 12,
			"respawn": RelicCarryRules.WAR_RESPAWN_SEC,
		}
		var bpos := WarCastleLayout.base_altar_pos(nat, 0.0)
		var toward_center := Vector3(-signf(bpos.x) * 28.0, 1.5, -signf(bpos.z) * 28.0)
		bot.position = toward_center
		bot.rotation.y = atan2(-toward_center.x, -toward_center.z)
		players_root.add_child(bot)
		_solo_bot_ids.append(bid)
	return true


func reset_solo_war_round() -> void:
	if not (Game.preview and Game.castle_preview):
		return
	Game.init_solo_war_castle()
	var local := players_root.get_node_or_null("preview") if players_root != null else null
	if local != null and is_instance_valid(local):
		local.position = WarCastleLayout.spawn_point(1, Game.my_faction, 0.0)
		local.rotation.y = WarCastleLayout.spawn_yaw(Game.my_faction)
		if local.has_method("_server_revive"):
			local._server_revive(Game.sim_clock + RelicCarryRules.SPAWN_SHIELD_SEC)


## Spawn or despawn the 5 Castle Main Square NPCs (peacetime has zero mobs).
func _sync_castle_npcs(should_exist: bool) -> void:
	if players_root == null:
		return
	var server := Game.is_server and multiplayer.is_server()
	if not should_exist:
		var ids: Array[int] = []
		for npc in CastleLayout.NPCS:
			ids.append(int(npc["id"]))
		for nid in ids:
			var node := players_root.get_node_or_null(str(nid))
			if node != null:
				if server:
					Game.unregister_npc(nid)
					_remove_pawn_now(node, nid)
				else:
					node.remove_from_group("players")
					players_root.remove_child(node)
					node.queue_free()
		return
	for npc in CastleLayout.NPCS:
		var nid := int(npc["id"])
		if players_root.has_node(str(nid)):
			continue
		var body := PLAYER_SCENE.instantiate()
		body.name = str(nid)
		var extra := {
			"no_weapon": true,
			"npc_role": str(npc["role"]),
			"npc_key": str(npc["code"]),
			"npc_title": str(npc.get("title", "")),
			"mesh_path": str(npc.get("mesh_path", "")),
		}
		body.custom_info = {
			"name": str(npc["name"]),
			"faction": "npc",
			"class": str(npc["class"]),
			"no_weapon": true,
			"npc_role": str(npc["role"]),
			"npc_key": str(npc["code"]),
			"npc_title": str(npc.get("title", "")),
			"mesh_path": str(npc.get("mesh_path", "")),
		}
		var npos: Vector3 = npc["pos"]
		var nlook: Vector3 = npc.get("look_at", Vector3.ZERO)
		body.position = npos
		body.rotation.y = atan2(nlook.x - npos.x, nlook.z - npos.z) - PI * 0.5
		if server:
			Game.register_npc(nid, str(npc["name"]), "npc", str(npc["class"]), extra)
			players_root.add_child(body, true)
			Game.broadcast_spawn_pawn(body.build_spawn_spec())
		else:
			players_root.add_child(body)


func _clear_war_mobs() -> void:
	if players_root == null:
		return
	var server := Game.is_server and multiplayer.is_server()
	for index in MobData.POSTS.size():
		var mid := MobData.mob_id(index)
		var node := players_root.get_node_or_null(str(mid))
		if node != null:
			if server:
				Game.unregister_npc(mid)
				_remove_pawn_now(node, mid)
			else:
				node.remove_from_group("players")
				players_root.remove_child(node)
				node.queue_free()


## The Alquimista of the first floor.
func _spawn_shopkeeper() -> void:
	_ensure_floor_alquimista(1)


## Every floor has its own Alquimista beside the entrance, facing the visitor,
## with no staff. Its Safe Zone ring is drawn by the floor arena.
func _ensure_floor_alquimista(floor_n: int) -> void:
	var n := maxi(1, floor_n)
	var npc_id := TowerData.alquimista_id(n)
	if players_root.has_node(str(npc_id)):
		return
	var post := TowerFloors.ALQUIMISTA_POS + TowerData.floor_offset(n)
	var body := PLAYER_SCENE.instantiate()
	body.name = str(npc_id)
	body.custom_info = {
		"name": "Alquimista",
		"faction": "npc",
		"class": "black_mage",
		"no_weapon": true,
		"tower_floor": n,
	}
	body.position = post
	var toward := Vector2(TowerData.PLAYER_SPAWN.x - post.x, TowerData.PLAYER_SPAWN.z - post.z)
	if toward.length() > 0.001:
		body.rotation.y = atan2(toward.x, toward.y)
	if Game.is_server and multiplayer.is_server():
		Game.register_npc(npc_id, "Alquimista", "npc", "black_mage", {"no_weapon": true, "tower_floor": n})
		players_root.add_child(body, true)
		Game.broadcast_spawn_pawn(body.build_spawn_spec())
	else:
		players_root.add_child(body)


## Spawn (or ensure) one floor's creatures without wiping other floors.
func _spawn_tower_floor(floor_n: int = -1, return_players: bool = true) -> void:
	var n := floor_n if floor_n > 0 else Game.tower_floor
	n = maxi(1, n)
	_ensure_floor_ground(n)
	if Game.preview or (Game.is_server and multiplayer.is_server()):
		_ensure_floor_alquimista(n)
	if return_players:
		_return_tower_players_on_floor(n)
	if _tower_floor_root != null and _tower_rendered_floor != Game.tower_floor:
		_rebuild_tower_floor_arena(Game.tower_floor)
	if bool(_spawned_floors.get(n, false)) and _floor_has_mobs(n):
		return
	_clear_tower_mobs_on_floor(n)
	var party_n := 1 if Game.preview else _party_size_for_floor(n)
	var floor_spec := TowerFloors.spec(n)
	var enemies: Array = floor_spec["enemies"]
	var offset := TowerData.floor_offset(n)
	for index in enemies.size():
		var e: Dictionary = enemies[index]
		var post: Vector3 = e["pos"] + offset
		_add_tower_body(str(e["class"]), post, bool(e["boss"]), n, index, party_n, str(e.get("creature", "")))
	_spawned_floors[n] = true
	_floor_start_levels[n] = Game.tower_level
	_floor_start_level = Game.tower_level


func _ensure_floor_ground(floor_n: int) -> void:
	_ensure_floor_physics(floor_n)


## Ground, perimeter (with the west stair gap), and cover for one floor.
## Built once and left at that floor's Y. Rebuilding the visual shell must
## not move or delete these, or a climber on another floor loses the hall.
func _ensure_floor_physics(floor_n: int) -> void:
	var n := maxi(1, floor_n)
	if _floor_physics.has(n):
		return
	var root := Node3D.new()
	root.name = "TowerFloorPhysics_%d" % n
	root.position = TowerData.floor_offset(n)
	add_child(root)
	_floor_physics[n] = root
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0), root)
	for spec in TOWER_PERIMETER:
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)
	for obs in TowerFloors.spec(n)["obstacles"]:
		var d: Dictionary = obs
		if str(d.get("shape", "cylinder")) == "box":
			_add_tower_collider(BoxShape3D.new(), d["pos"], d["size"], root)
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = float(d.get("radius", 1.25))
			cyl.height = float(d.get("height", 3.0))
			_add_tower_collider(cyl, d["pos"], Vector3.ZERO, root)


func _floor_has_mobs(floor_n: int) -> bool:
	if players_root == null:
		return false
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or not child.is_mob:
			continue
		if int(child.info.get("floor", 0)) == floor_n:
			return true
	return false


func _party_size_for_floor(floor_n: int) -> int:
	var best := 1
	if Game.preview:
		return 1
	for id in Game.players:
		var peer := int(id)
		if Game.player_tower_floor(peer) != floor_n:
			continue
		best = maxi(best, Game.peer_party_size(peer))
	return clampi(best, 1, TowerData.MAX_PLAYERS)


func _clear_tower_mobs() -> void:
	_spawned_floors.clear()
	_floor_portal_until.clear()
	_floor_start_levels.clear()
	_clear_tower_mobs_on_floor(-1)


func _occupied_tower_floors() -> Dictionary:
	var occupied := {}
	if Game.preview:
		occupied[maxi(1, Game.tower_floor)] = true
		return occupied
	for id in Game.players:
		occupied[Game.player_tower_floor(int(id))] = true
	return occupied


func _clear_floor_physics(floor_n: int) -> void:
	var n := maxi(1, floor_n)
	if not _floor_physics.has(n):
		return
	var node: Node = _floor_physics[n]
	_floor_physics.erase(n)
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()


func _clear_all_floor_physics() -> void:
	for fn in _floor_physics.keys():
		_clear_floor_physics(int(fn))


func _clear_tower_floor_entities(floor_n: int) -> void:
	if players_root == null:
		return
	var n := maxi(1, floor_n)
	var alq_id := TowerData.alquimista_id(n)
	var doomed: Array = []
	for child in players_root.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		var mid := int(child.owner_id)
		var is_floor_alq: bool = mid == alq_id
		var is_floor_mob: bool = (bool(child.get("is_mob")) or bool(child.get("is_clone"))) and _pawn_floor(child) == n
		if is_floor_alq or is_floor_mob:
			doomed.append(child)
	for child in doomed:
		var mid := int(child.owner_id)
		if Game.is_server and multiplayer.is_server():
			Game.unregister_npc(mid)
			_remove_pawn_now(child, mid, n)
		else:
			child.remove_from_group("players")
			if child.get_parent() == players_root:
				players_root.remove_child(child)
			child.free()


func _prune_empty_tower_floors() -> void:
	if not Game.tower:
		return
	if not Game.preview and not (Game.is_server and multiplayer.is_server()):
		return
	var occupied := _occupied_tower_floors()
	var known := {}
	for fn in _spawned_floors.keys():
		known[int(fn)] = true
	for fn in _floor_physics.keys():
		known[int(fn)] = true
	for fn in _floor_portal_until.keys():
		known[int(fn)] = true
	if players_root != null:
		for child in players_root.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if child.is_mob or child.is_clone or TowerData.is_alquimista_id(int(child.owner_id)):
				known[_pawn_floor(child)] = true
	for fn_key in known.keys():
		var fn := int(fn_key)
		if occupied.has(fn):
			continue
		_clear_tower_floor_entities(fn)
		_clear_floor_physics(fn)
		_spawned_floors.erase(fn)
		_floor_portal_until.erase(fn)
		_floor_start_levels.erase(fn)


func _clear_tower_mobs_on_floor(floor_n: int) -> void:
	if players_root == null:
		return
	var doomed: Array = []
	for child in players_root.get_children():
		if not (child.is_mob or child.is_clone):
			continue
		if floor_n > 0 and int(child.info.get("floor", 0)) != floor_n:
			continue
		doomed.append(child)
	for child in doomed:
		var mid := int(child.owner_id)
		var fn := int(child.info.get("floor", _pawn_floor(child)))
		if Game.is_server and multiplayer.is_server():
			Game.unregister_npc(mid)
			_remove_pawn_now(child, mid, fn)
		else:
			child.remove_from_group("players")
			if child.get_parent() == players_root:
				players_root.remove_child(child)
			child.free()


func _add_tower_body(
	class_code: String,
	post: Vector3,
	boss: bool,
	floor_n: int,
	index: int,
	party_n: int = 1,
	creature_override: String = "",
) -> void:
	var id := TowerData.tower_mob_id(floor_n, index)
	var old := players_root.get_node_or_null(str(id))
	if old != null:
		_remove_pawn_now(old, id)
	var creature := creature_override if not creature_override.is_empty() else TowerData.creature(class_code, boss)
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
		"tower_floor": floor_n,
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
		"tower_floor": floor_n,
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


## Line players on a floor back at that floor's entrance.
func _return_tower_player() -> void:
	_return_tower_players_on_floor(Game.tower_floor)


func _return_tower_players_on_floor(floor_n: int) -> void:
	if players_root == null:
		return
	var slot := 0
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or child.is_mob or child.is_clone:
			continue
		if child.has_method("_is_bystander") and child._is_bystander():
			continue
		if _pawn_floor(child) != floor_n and not Game.preview:
			continue
		if Game.is_server and multiplayer.is_server() and child.has_method("revive_for_tower_floor"):
			child.revive_for_tower_floor(slot, floor_n)
		elif child.has_method("stand_at_tower_entrance"):
			child.stand_at_tower_entrance(slot, floor_n)
		else:
			child.position = TowerData.entrance_on_floor(slot, floor_n)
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


func _mount_lobby_camera() -> void:
	if _lobby_cam != null and is_instance_valid(_lobby_cam):
		return
	# The sliced environment build can finish after the server already
	# spawned our pawn; its own camera must stay current then.
	if _local_pawn_spawned:
		return
	_lobby_cam = Camera3D.new()
	_lobby_cam.name = "LobbyCamera"
	add_child(_lobby_cam)
	var look := TowerData.entrance_position(0) if Game.tower else Vector3.ZERO
	if Game.tower:
		_lobby_cam.position = look + Vector3(-8.0, 6.0, 0.0)
	else:
		# Castle Main Square fountain plaza (or war arena center while waiting).
		_lobby_cam.position = look + Vector3(-10.0, 8.0, 12.0)
	_lobby_cam.look_at(look + Vector3(0.0, 1.2, 0.0))
	_lobby_cam.current = true


func _clear_lobby_camera() -> void:
	if _lobby_cam == null:
		return
	if is_instance_valid(_lobby_cam):
		_lobby_cam.queue_free()
	_lobby_cam = null


## Multiplayer Tower client: display the server-synced floor or wipe card.
func apply_remote_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float) -> void:
	if _tower_card == null:
		_mount_remote_tower_card()
	_card_mode = mode
	_spawn_after_card = false
	if mode == "clear":
		AudioDirector.play_ui("floor_reward")
		_tower_card.open_clear(floor_n, leveled, level_n, gold_gain, perfect, hold_seconds, false, false)
	elif mode == "death":
		_tower_card.open_death(floor_n, level_n, hold_seconds, false)
	else:
		_tower_card.open_enter(perfect, hold_seconds, false, Game.tower_hold)
	_tower_card.arm()


func _server_tower_step(delta: float) -> void:
	if _server_card_left > 0.0:
		_server_card_left -= delta
		if _server_card_left <= 0.0:
			var finished_mode := _server_card_mode
			_server_card_mode = ""
			_server_card_left = 0.0
			if finished_mode == "clear":
				Game.tower_hold = false
				Game.push_tower_state()
			else:
				Game.tower_hold = false
				Game.push_tower_state()
		# Fall through so portals and floors keep ticking.
	if Game.players.is_empty():
		return
	_tick_floor_portals()
	_watch_tower_floor()
	_sync_local_portal_flag()


func _tick_floor_portals() -> void:
	var now := Game.sim_clock
	var changed := false
	for floor_n in _floor_portal_until.keys():
		var until := float(_floor_portal_until[floor_n])
		if until > 0.0 and now >= until:
			_floor_portal_until[floor_n] = 0.0
			changed = true
	if changed:
		_sync_local_portal_flag()
		Game.push_tower_state()


func _sync_local_portal_flag() -> void:
	var open := floor_portal_open(Game.tower_floor)
	if Game.tower_stairs_open != open:
		Game.tower_stairs_open = open
		Game.tower_portal_until = float(_floor_portal_until.get(Game.tower_floor, 0.0))
		_sync_stairs_portal_visual()
		Game.tower_state_changed.emit()


func server_try_ascend_tower(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	if Game.tower_hold:
		return
	var pawn := players_root.get_node_or_null(str(peer_id))
	if pawn == null or not pawn.alive:
		return
	var floor_n := Game.player_tower_floor(peer_id)
	var y_floor := TowerData.floor_from_y(pawn.position.y)
	if y_floor != floor_n and y_floor >= 1:
		floor_n = y_floor
		Game.set_player_tower_floor(peer_id, floor_n)
		if "info" in pawn and typeof(pawn.info) == TYPE_DICTIONARY:
			pawn.info["tower_floor"] = floor_n
	if not floor_portal_open(floor_n):
		# Re-sync the client if it still displays a stale open portal.
		Game.push_tower_state(peer_id)
		return
	var stairs := TowerFloors.STAIRS_POS + TowerData.floor_offset(floor_n)
	var d := Vector2(pawn.position.x - stairs.x, pawn.position.z - stairs.z).length()
	if d > TowerFloors.STAIRS_REACH + 3.0:
		return
	_ascend_player(peer_id, floor_n)


func on_tower_player_joined(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	Game.set_player_tower_floor(peer_id, 1)
	_spawn_tower_floor(1, false)
	var pawn := players_root.get_node_or_null(str(peer_id))
	if pawn != null and pawn.has_method("stand_at_tower_entrance"):
		var slot := maxi(0, Game.players.keys().find(peer_id))
		pawn.stand_at_tower_entrance(slot, 1)
		if "info" in pawn and typeof(pawn.info) == TYPE_DICTIONARY:
			pawn.info["tower_floor"] = 1
		if pawn.has_method("_note_position"):
			pawn._note_position()
	Game.broadcast_peer_tower_floor(peer_id, 1)
	var party_n := _party_size_for_floor(1)
	for child in players_root.get_children():
		if not child.is_queued_for_deletion() and child.is_mob and int(child.info.get("floor", 0)) == 1 and child.has_method("rescale_tower_mob"):
			child.rescale_tower_mob(party_n)
	if _server_card_mode == "" and Game.players.size() <= 1:
		Game.tower_hold = true
		_server_card_mode = "enter"
		_server_card_left = TowerCard.HOLD
		Game.push_tower_state()
		Game.broadcast_tower_card("enter", 1, false, Game.pawn_level(peer_id), 0, Game.tower_perfect_party, TowerCard.HOLD, peer_id)
	else:
		# Other climbers are already running the Tower: never freeze their floors.
		Game.push_tower_state(peer_id)
		var card_hold := _server_card_left if _server_card_left > 0.25 else TowerCard.HOLD * 0.5
		Game.broadcast_tower_card("enter", 1, false, Game.pawn_level(peer_id), 0, Game.tower_perfect_party, card_hold, peer_id)


func on_tower_player_left(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server() and Game.tower):
		return
	Game.clear_player_tower_floor(peer_id)
	if Game.players.is_empty():
		_reset_multiplayer_tower(false)
	else:
		_prune_empty_tower_floors()


## Open shared Tower: individual death does not wipe the floor for everyone.
func on_tower_player_died(_exclude_id: int = 0) -> void:
	return


func _reset_multiplayer_tower(respawn_if_present: bool = true) -> void:
	_tower_clearing = false
	_server_card_mode = ""
	_server_card_left = 0.0
	_clear_tower_mobs()
	_prune_empty_tower_floors()
	_clear_all_floor_physics()
	_floor_portal_until.clear()
	_spawned_floors.clear()
	_floor_start_levels.clear()
	Game.tower_floor = 1
	Game.tower_hold = false
	Game.tower_stairs_open = false
	Game.tower_portal_until = 0.0
	_floor_start_level = 1
	if _tower_floor_root != null:
		_rebuild_tower_floor_arena(1)
	if respawn_if_present and not Game.players.is_empty():
		_spawn_tower_floor(1, true)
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
			_rebuild_tower_floor_arena(Game.tower_floor)
			_spawn_tower_floor()
			_floor_start_level = Game.tower_level
	Game.tower_hold = false


## Death covers the camp, then the menu. The floor and level are the ones reached.
func show_tower_death() -> void:
	_tower_clearing = false
	Game.tower_stairs_open = false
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


## Bosses down on a floor → open that floor's portal for PORTAL_SECONDS.
func _watch_tower_floor() -> void:
	if _tower_clearing or not Game.tower:
		return
	if Game.preview and _card_mode != "":
		return
	if players_root == null:
		return
	var floors := {}
	for child in players_root.get_children():
		if child.is_queued_for_deletion() or not child.is_mob:
			continue
		var fn := int(child.info.get("floor", 0))
		if fn <= 0:
			continue
		if not floors.has(fn):
			floors[fn] = {"bosses": 0, "alive_bosses": 0}
		if bool(child.info.get("boss", false)):
			floors[fn]["bosses"] = int(floors[fn]["bosses"]) + 1
			if child.alive:
				floors[fn]["alive_bosses"] = int(floors[fn]["alive_bosses"]) + 1
	for fn in floors.keys():
		var row: Dictionary = floors[fn]
		if int(row.get("bosses", 0)) <= 0:
			continue
		if int(row.get("alive_bosses", 0)) > 0:
			continue
		if floor_portal_open(int(fn)):
			continue
		_unlock_tower_stairs(int(fn))


func _unlock_tower_stairs(floor_n: int = -1) -> void:
	var cleared := floor_n if floor_n > 0 else Game.tower_floor
	if floor_portal_open(cleared):
		return
	_tower_clearing = true
	var started := int(_floor_start_levels.get(cleared, _floor_start_level))
	var bonus := GoldRules.clear_gold(cleared)
	_floor_portal_until[cleared] = Game.sim_clock + TowerData.PORTAL_SECONDS
	if cleared == Game.tower_floor or Game.preview:
		Game.tower_portal_until = float(_floor_portal_until[cleared])
	if not Game.preview:
		Game.grant_tower_clear_to_floor(cleared, TowerData.clear_exp(cleared, Game.tower_pvp), bonus)
	_pending_clear_gold = bonus
	_pending_clear_leveled = Game.tower_level > started
	_sync_local_portal_flag()
	var msg := Locale.line(Game.lang, "stairs_clear_chat") % cleared
	if Game.preview:
		AudioDirector.play_ui("floor_reward")
		Game.chat_received.emit("", "", msg, false)
		Game.add_tower_exp(TowerData.clear_exp(cleared, Game.tower_pvp))
		Game.grant_tower_clear_gold(TowerData.PLAYER_SPAWN + TowerData.floor_offset(cleared), bonus)
	elif Game.is_server and multiplayer.is_server():
		Game.system_chat(msg)
		Game.push_tower_state()
	Game.tower_state_changed.emit()
	_tower_clearing = false


## Preview / local path: walk the portal on the current floor.
func _begin_tower_ascent() -> void:
	if not floor_portal_open(Game.tower_floor) and not Game.tower_stairs_open:
		return
	if Game.is_server and multiplayer.is_server():
		return
	_ascend_local_preview()


func _ascend_local_preview() -> void:
	var from_floor := Game.tower_floor
	Game.tower_floor += 1
	Game.record_party_floor()
	var bonus := _pending_clear_gold
	var leveled := _pending_clear_leveled
	_pending_clear_gold = 0
	_pending_clear_leveled = false
	AudioDirector.play_ui("floor_reward")
	_clear_tower_floor_entities(from_floor)
	_clear_floor_physics(from_floor)
	_spawned_floors.erase(from_floor)
	_floor_portal_until.erase(from_floor)
	_floor_start_levels.erase(from_floor)
	_rebuild_tower_floor_arena(Game.tower_floor)
	_spawn_tower_floor(Game.tower_floor, true)
	_floor_start_level = Game.tower_level
	_floor_start_levels[Game.tower_floor] = Game.tower_level
	Game.tower_hold = false
	_sync_local_portal_flag()
	if _tower_card != null:
		_card_mode = "clear"
		_tower_card.open_clear(Game.tower_floor, leveled, Game.tower_level, bonus, Game.tower_perfect_party)
		_tower_card.arm()


## Server: one climber walks up; other floors keep their mobs while occupied,
## and empty floors are pruned immediately so entity counts stay bounded.
func _ascend_player(peer_id: int, from_floor: int) -> void:
	if Game.player_tower_floor(peer_id) != from_floor:
		return
	var next_floor := from_floor + 1
	if Game.is_peer_live(peer_id) and players_root != null:
		for child in players_root.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if Game._is_tower_floor_scoped_pawn(child) and _pawn_floor(child) == from_floor:
				Game.sync_despawn_pawn.rpc_id(peer_id, int(child.owner_id))
	var was_spawned := bool(_spawned_floors.get(next_floor, false)) and _floor_has_mobs(next_floor)
	Game.set_player_tower_floor(peer_id, next_floor)
	Game.record_peer_tower_floor(peer_id, next_floor)
	var pawn := players_root.get_node_or_null(str(peer_id))
	if pawn != null and "info" in pawn and typeof(pawn.info) == TYPE_DICTIONARY:
		pawn.info["tower_floor"] = next_floor
	_spawn_tower_floor(next_floor, false)
	if was_spawned and Game.is_peer_live(peer_id) and players_root != null:
		for child in players_root.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if Game._is_tower_floor_scoped_pawn(child) and _pawn_floor(child) == next_floor:
				Game.broadcast_spawn_pawn(child.build_spawn_spec(), peer_id)
	if pawn != null:
		var slot := maxi(0, Game.players.keys().find(peer_id))
		if pawn.has_method("stand_at_tower_entrance"):
			pawn.stand_at_tower_entrance(slot, next_floor)
		else:
			pawn.position = TowerData.entrance_on_floor(slot, next_floor)
		if pawn.has_method("apply_tower_growth"):
			pawn.apply_tower_growth()
		if pawn.has_method("_note_position"):
			pawn._note_position()
		Game.send_pawn_tower_entrance(peer_id)
	Game.broadcast_peer_tower_floor(peer_id, next_floor)
	Game.sync_peer_tower_floor.rpc_id(peer_id, next_floor, float(_floor_portal_until.get(next_floor, 0.0)), Game.sim_clock)
	var bonus := GoldRules.clear_gold(from_floor)
	Game.broadcast_tower_card("clear", next_floor, false, Game.pawn_level(peer_id), bonus, Game.tower_perfect_party, TowerCard.HOLD * 0.55, peer_id)
	Game.push_tower_state(peer_id)
	_prune_empty_tower_floors()


## Build the three dummies as plain pawns with a fixed identity and post.
func _spawn_mob_instances() -> void:
	var server := Game.is_server and multiplayer.is_server()
	for index in MobData.POSTS.size():
		var id := MobData.mob_id(index)
		if players_root.has_node(str(id)):
			continue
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
	if Game.is_peacetime_castle():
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
	var peer_floor := Game.player_tower_floor(peer_id) if Game.tower else 0
	for child in players_root.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			if int(child.owner_id) == peer_id:
				continue
			if Game.tower and Game._is_tower_floor_scoped_pawn(child) and _pawn_floor(child) != peer_floor:
				continue
			Game.broadcast_spawn_pawn(child.build_spawn_spec(), peer_id)
	for proj in projectiles_root.get_children():
		if is_instance_valid(proj) and not proj.is_queued_for_deletion():
			if Game.tower and TowerData.floor_from_y(proj.position.y) != peer_floor:
				continue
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
		Game.set_player_tower_floor(id, 1)
		pawn.position = TowerData.entrance_on_floor(slot, 1)
		pawn.rotation.y = -PI / 2.0
	elif Game.war_demo:
		var nat := str(info.get("faction", "drakhar"))
		if Game.is_war_demo_running():
			pawn.position = WarCastleLayout.spawn_point(id, nat, 0.0)
			pawn.rotation.y = WarCastleLayout.spawn_yaw(nat)
		else:
			pawn.position = WarCastleLayout.lobby_spawn_point(id, 0.0)
			pawn.rotation.y = atan2(-pawn.position.x, -pawn.position.z)
	elif Game.mmorpg:
		_ensure_mmorpg_scenery()
		var zid := Game.player_zone(id)
		var mpos := ZoneRules.spawn_point(zid, id, str(info.get("faction", "aethor")), 1)
		pawn.position = mpos
		pawn.rotation.y = atan2(-mpos.x, -mpos.z)
	elif Game.is_peacetime_castle():
		var slot := maxi(0, Game.players.keys().find(id))
		var pos := CastleLayout.spawn_point(slot)
		pawn.position = pos
		pawn.rotation.y = atan2(-pos.x, -pos.z)
	else:
		pawn.position = SPAWNS.get(str(info.get("faction", "aethor")), SPAWNS["aethor"])
	players_root.add_child(pawn, true)
	if Game.tower and typeof(pawn.info) == TYPE_DICTIONARY:
		pawn.info["tower_floor"] = Game.player_tower_floor(id)
	if Game.mmorpg and typeof(pawn.info) == TYPE_DICTIONARY:
		pawn.info["zone_id"] = Game.player_zone(id)
		pawn.info["tower_floor"] = 1
	Game.broadcast_spawn_pawn(pawn.build_spawn_spec())


## Client: materialize or update a pawn from the server's explicit spawn spec.
func spawn_remote_pawn(spec: Dictionary) -> void:
	if players_root == null:
		return
	var id := int(spec.get("id", 0))
	if id == 0:
		return
	var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else -1
	var existing := players_root.get_node_or_null(str(id))
	if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		existing.apply_spawn_spec(spec)
		if id == my_id:
			_local_pawn_spawned = true
			_clear_lobby_camera()
			_check_client_entry_ready()
		return
	# Spawn the local player immediately; stagger other pawns/NPCs 1 per frame
	# on graphical clients so a burst of heavy GLBs never stalls ENet polling.
	if id != my_id and _should_slice_build():
		for i in range(_pending_spawn_specs.size()):
			if int((_pending_spawn_specs[i] as Dictionary).get("id", 0)) == id:
				_pending_spawn_specs[i] = spec
				return
		_pending_spawn_specs.append(spec)
		return
	_materialize_remote_pawn(spec)


func _materialize_remote_pawn(spec: Dictionary) -> void:
	if players_root == null:
		return
	var id := int(spec.get("id", 0))
	if id == 0:
		return
	var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else -1
	var existing := players_root.get_node_or_null(str(id))
	if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		existing.apply_spawn_spec(spec)
		if id == my_id:
			_local_pawn_spawned = true
			_clear_lobby_camera()
			_check_client_entry_ready()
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
		var sd := (spec_info as Dictionary).duplicate(true)
		# Keep custom_info only for NPCs, mobs, and clones so remote human
		# players keep receiving live Game.players updates (tower_floor,
		# zone_id, guild_tag, appearance) via _refresh_info().
		if pawn.is_mob or pawn.is_clone or str(sd.get("faction", "")) == "npc":
			pawn.custom_info = sd
		else:
			pawn.info = sd
	pawn.position = spec.get("pos", Vector3(0.0, 1.5, 0.0))
	pawn.rotation.y = float(spec.get("yaw", 0.0))
	players_root.add_child(pawn)
	pawn.apply_spawn_spec(spec)
	if id == my_id:
		_local_pawn_spawned = true
		_clear_lobby_camera()
		_check_client_entry_ready()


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
	var fn := _pawn_floor(clone_pawn) if Game.tower else 0
	clone_pawn.remove_from_group("players")
	if clone_pawn.get_parent() != null:
		clone_pawn.get_parent().remove_child(clone_pawn)
	clone_pawn.queue_free()
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_despawn_pawn(cid, fn)


## Client: remove a pawn cleanly once.
func despawn_remote_pawn(pawn_id: int) -> void:
	for i in range(_pending_spawn_specs.size() - 1, -1, -1):
		if int((_pending_spawn_specs[i] as Dictionary).get("id", 0)) == pawn_id:
			_pending_spawn_specs.remove_at(i)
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


func _remove_pawn_now(pawn: Node, pawn_id: int, tower_floor_hint: int = 0) -> void:
	var floor_scoped: bool = Game.tower and (bool(pawn.get("is_mob")) or bool(pawn.get("is_clone")) or TowerData.is_alquimista_id(pawn_id))
	var fn := tower_floor_hint if tower_floor_hint > 0 else _pawn_floor(pawn)
	pawn.remove_from_group("players")
	if pawn.get_parent() == players_root:
		players_root.remove_child(pawn)
	pawn.queue_free()
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_despawn_pawn(pawn_id, fn if floor_scoped else 0)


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
	if _leaving or Game._social_switching:
		return
	if not Game._join_was_rejected and not Game.autotest and not Game.preview and not Game.is_server and not Game._join_reconnect_used and not Game._join_last_host.is_empty():
		_attempt_single_reconnect()
		return
	_leaving = true
	_reconnecting = false
	_pending_spawn_specs.clear()
	Game.close_peer()
	if not Game._join_was_rejected:
		Game.last_disconnect_error = Locale.line(Game.lang, "status_connection_lost")
	Game.hide_loading()
	# Block menu --client/--tower auto-rejoin so a dropped link does not create
	# a second ENet peer that lingers under the WAN timeout window.
	Game._tower_closing = true
	await get_tree().create_timer(0.6).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _attempt_single_reconnect() -> void:
	if _reconnecting or _leaving:
		return
	_reconnecting = true
	_reconnect_attempt += 1
	var attempt := _reconnect_attempt
	Game._join_reconnect_used = true
	_local_pawn_spawned = false
	_pending_spawn_specs.clear()
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = false
	Game.show_loading(Locale.line(Game.lang, "loading_reconnecting"))
	Game.close_peer()
	if players_root != null:
		for child in players_root.get_children():
			child.queue_free()
	if projectiles_root != null:
		for child in projectiles_root.get_children():
			child.queue_free()
	_mount_lobby_camera()
	await get_tree().create_timer(0.4).timeout
	if not is_inside_tree() or _leaving or attempt != _reconnect_attempt:
		return
	var err := Game.start_client(Game._join_last_host, Game._join_last_tower, Game._join_last_port, true)
	if err != OK:
		_reconnecting = false
		connection_lost()
		return
	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if _reconnecting and attempt == _reconnect_attempt and is_inside_tree():
			_reconnecting = false
			connection_lost()
	)


func _build_environment_sliced() -> void:
	await _build_environment(true)


func _build_environment(sliced: bool = false) -> void:
	if Game.tower:
		await _build_tower_hall(sliced)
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
	_world_env_res = environment
	_world_sky_mat = sky_mat

	var sun := DirectionalLight3D.new()
	sun.name = "WorldSun"
	sun.rotation_degrees = Vector3(-48.0, 30.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)
	_apply_sun_shadow_quality(sun)
	if not Game.settings_changed.is_connected(_on_world_settings_changed):
		Game.settings_changed.connect(_on_world_settings_changed)

	# Permanent flat ground collider shared by War, Castle, and ±95m War Castle realms.
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, -0.5, 0.0), Vector3(210.0, 1.0, 210.0))

	if Game.uses_war_castle_at_origin():
		_war_castle_root = Node3D.new()
		_war_castle_root.name = "WarCastleBattlefield"
		add_child(_war_castle_root)
		if sliced:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		await _build_war_castle(_war_castle_root, sliced)
		if not is_inside_tree():
			return
		_active_realm = "war_castle"
		return

	_war_arena_root = Node3D.new()
	_war_arena_root.name = "WarArena"
	add_child(_war_arena_root)
	_build_war_arena(_war_arena_root)

	_castle_root = Node3D.new()
	_castle_root.name = "CastleMainSquare"
	add_child(_castle_root)
	if not Game.preview and not Game.is_server and not Game.c_castle_known:
		_set_realm_active(_war_arena_root, false)
		_set_realm_active(_castle_root, false)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	await _build_castle_courtyard(_castle_root, sliced)
	if not is_inside_tree():
		return

	_active_realm = ""
	_apply_realm_for_phase()


func _static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = mat
	node.cast_shadow = cast_shadow
	parent.add_child(node)
	return node


func _static_cyl(parent: Node3D, radius: float, height: float, sides: int, pos: Vector3, mat: Material, cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = mat
	node.cast_shadow = cast_shadow
	parent.add_child(node)
	return node


func _build_war_arena(root: Node3D) -> void:
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.48, 0.40, 0.22)
	_static_box(root, Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0), grass, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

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
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)
		_static_box(root, spec[1], spec[0], stone)
	# Corner towers, for the castle silhouette from the preview.
	for corner in [Vector3(-48.0, 4.0, -48.0), Vector3(48.0, 4.0, -48.0), Vector3(-48.0, 4.0, 48.0), Vector3(48.0, 4.0, 48.0)]:
		var cyl_col := CylinderShape3D.new()
		cyl_col.radius = 4.0
		cyl_col.height = 10.0
		_add_tower_collider(cyl_col, corner, Vector3.ZERO, root)
		_static_cyl(root, 4.0, 10.0, 8, corner, stone)
	_build_banners(root)

	# The Relíquia Central: a glowing gold crystal on a stone plinth.
	var war_plinth_shape := CylinderShape3D.new()
	war_plinth_shape.radius = 3.0
	war_plinth_shape.height = 1.2
	_add_tower_collider(war_plinth_shape, Vector3(0.0, 0.6, 0.0), Vector3.ZERO, root)
	_static_cyl(root, 3.0, 1.2, 8, Vector3(0.0, 0.6, 0.0), stone)
	_crystal_material = StandardMaterial3D.new()
	_crystal_material.albedo_color = _gold
	_crystal_material.emission_enabled = true
	_crystal_material.emission = Color(1.0, 0.72, 0.2)
	_crystal_material.emission_energy_multiplier = 6.0
	_crystal = _static_cyl(root, 1.4, 3.6, 6, Vector3(0.0, 3.4, 0.0), _crystal_material)
	_crystal.rotation_degrees = Vector3(0.0, 20.0, 0.0)

	# The capture ring: radius 8, flat on the ground, colored by the sync.
	_ring_material = StandardMaterial3D.new()
	_ring_material.albedo_color = Color(_gold, 0.18)
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring = _static_cyl(root, 8.0, 0.2, 32, Vector3(0.0, 0.1, 0.0), _ring_material, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 3.5, 0.0)
	glow.light_color = Color(1.0, 0.78, 0.35)
	glow.omni_range = 24.0
	glow.light_energy = 2.5
	root.add_child(glow)

	# Vertical Central Relic sky-beacon for clear 3-nation ownership readability.
	_war_relic_beam_mat = StandardMaterial3D.new()
	_war_relic_beam_mat.albedo_color = Color(_gold.r, _gold.g, _gold.b, 0.22)
	_war_relic_beam_mat.emission_enabled = true
	_war_relic_beam_mat.emission = _gold
	_war_relic_beam_mat.emission_energy_multiplier = 2.5
	_war_relic_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_war_relic_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_static_cyl(root, 0.45, 18.0, 12, Vector3(0.0, 12.5, 0.0), _war_relic_beam_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Symmetric 3-nation spawn beacons (Rocket North, Arbone SW, Uni SE).
	var camp_specs := [
		{"faction": "drakhar", "pos": Vector3(0.0, 0.0, -40.0), "yaw": 0.0},
		{"faction": "aethor", "pos": Vector3(-34.6, 0.0, 20.0), "yaw": 120.0},
		{"faction": "uni", "pos": Vector3(34.6, 0.0, 20.0), "yaw": -120.0},
	]
	for camp in camp_specs:
		var cpos: Vector3 = camp["pos"]
		var ccol := Game.nation_color(str(camp["faction"]))
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = ccol
		cmat.emission_enabled = true
		cmat.emission = ccol
		cmat.emission_energy_multiplier = 1.8
		_static_cyl(root, 1.1, 0.4, 8, Vector3(cpos.x, 0.2, cpos.z), stone)
		_static_cyl(root, 0.16, 6.0, 8, Vector3(cpos.x, 3.0, cpos.z), stone)
		var cloth := QuadMesh.new()
		cloth.size = Vector2(2.2, 3.4)
		var flag := MeshInstance3D.new()
		flag.mesh = cloth
		flag.position = Vector3(cpos.x, 4.4, cpos.z)
		flag.rotation_degrees = Vector3(0.0, float(camp["yaw"]), 0.0)
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		flag.material_override = cmat
		root.add_child(flag)


## 90m x 90m Castle Main Square (docs/design/castle-square.md):
## shared peacetime sanctuary with Central Fountain, North Keep Terrace,
## West Market Row, East Courtyard Duel Ring, and South Gate banners.
func _build_castle_courtyard(root: Node3D, sliced: bool = false) -> void:
	# Authoritative perimeter & landmark colliders (active on both server & client).
	var half := CastleLayout.HALF_EXTENT
	for spec in [
		[Vector3(0.0, 3.2, -half - 1.0), Vector3(94.0, 6.4, 2.0)],
		[Vector3(0.0, 3.2, half + 1.0), Vector3(94.0, 6.4, 2.0)],
		[Vector3(-half - 1.0, 3.2, 0.0), Vector3(2.0, 6.4, 94.0)],
		[Vector3(half + 1.0, 3.2, 0.0), Vector3(2.0, 6.4, 94.0)],
	]:
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)

	# Fountain center collider.
	var fountain_col := CylinderShape3D.new()
	fountain_col.radius = CastleLayout.FOUNTAIN_RADIUS
	fountain_col.height = 3.6
	_add_tower_collider(fountain_col, Vector3(0.0, 1.8, 0.0), Vector3.ZERO, root)

	# North Keep Gate backing collider.
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, 4.0, -41.5), Vector3(20.0, 8.0, 5.0), root)

	# West Market Stall backing colliders.
	_add_tower_collider(BoxShape3D.new(), Vector3(-35.5, 2.0, -8.5), Vector3(4.2, 4.0, 7.2), root)
	_add_tower_collider(BoxShape3D.new(), Vector3(-35.5, 2.0, 8.5), Vector3(4.2, 4.0, 7.2), root)

	# East Duel Ring pillar colliders.
	for p in CastleLayout.duel_pillar_positions():
		var pcol := CylinderShape3D.new()
		pcol.radius = 0.65
		pcol.height = 3.8
		_add_tower_collider(pcol, (p as Vector3) + Vector3(0.0, 1.9, 0.0), Vector3.ZERO, root)

	# Courtyard prop & banner pedestal colliders (server + client authoritative).
	for b in CastleLayout.SOUTH_BANNERS:
		var bp: Vector3 = b["pos"]
		var bcol := CylinderShape3D.new()
		bcol.radius = 0.72
		bcol.height = 3.2
		_add_tower_collider(bcol, bp + Vector3(0.0, 1.6, 0.0), Vector3.ZERO, root)
	for b in CastleLayout.KEEP_BANNERS:
		var bp: Vector3 = b["pos"]
		var bcol := CylinderShape3D.new()
		bcol.radius = 0.68
		bcol.height = 3.2
		_add_tower_collider(bcol, bp + Vector3(0.0, 1.6, 0.0), Vector3.ZERO, root)
	for lp in CastleLayout.LAMP_POSITIONS:
		var lcol := CylinderShape3D.new()
		lcol.radius = 0.52
		lcol.height = 3.4
		_add_tower_collider(lcol, (lp as Vector3) + Vector3(0.0, 1.7, 0.0), Vector3.ZERO, root)
	for bp_spec in CastleLayout.PLAZA_BENCHES:
		var bpos: Vector3 = bp_spec["pos"]
		var bcol := CylinderShape3D.new()
		bcol.radius = 1.05
		bcol.height = 2.4
		_add_tower_collider(bcol, bpos + Vector3(0.0, 1.2, 0.0), Vector3.ZERO, root)
	for mc_spec in CastleLayout.MARKET_CRATES:
		var mpos: Vector3 = mc_spec["pos"]
		_add_tower_collider(BoxShape3D.new(), mpos + Vector3(0.0, 0.9, 0.0), Vector3(2.4, 1.8, 2.4), root)

	if DisplayServer.get_name() == "headless":
		return

	# Dedicated seamless PBR materials for every courtyard surface.
	var plaza_mat := _castle_pbr_material(
		"castle_plaza_cobble", 0.24, Color(0.78, 0.75, 0.70), 1.25, 0.92, Color(0.56, 0.52, 0.45)
	)
	_static_box(root, Vector3(92.0, 1.0, 92.0), Vector3(0.0, -0.5, 0.0), plaza_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Darker trimmed stone cross-avenues & central dais.
	var road_mat := _castle_pbr_material(
		"castle_avenue_flagstone", 0.22, Color(0.95, 0.96, 1.0), 1.1, 0.88, Color(0.39, 0.36, 0.32)
	)
	_static_box(root, Vector3(9.0, 0.06, 82.0), Vector3(0.0, 0.03, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(72.0, 0.06, 8.0), Vector3(-4.0, 0.03, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_cyl(root, 9.5, 0.12, 8, Vector3(0.0, 0.06, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Curtain walls, battlements & 4 tall corner watchtowers (Tripo 3D architecture kit,
	# falling back to PBR masonry boxes if an asset is missing).
	var castle_stone := _castle_pbr_material(
		"castle_wall_masonry", 0.20, Color(1.02, 1.0, 0.96), 1.35, 0.90, Color(0.54, 0.50, 0.46)
	)
	var trim_stone := _castle_pbr_material(
		"castle_avenue_flagstone", 0.24, Color(0.84, 0.82, 0.80), 1.1, 0.88, Color(0.38, 0.35, 0.32)
	)
	var wall_seg_path := CASTLE_PIECES + "castle_wall_segment.glb"
	if ResourceLoader.exists(wall_seg_path):
		var seg_offsets: Array[float] = [-36.4, -26.0, -15.6, -5.2, 5.2, 15.6, 26.0, 36.4]
		for off in seg_offsets:
			# North wall (runs East-West along X; wall long axis Z rotated 90 deg).
			_place_castle_piece("castle_wall_segment", Vector3(off, 0.0, -half - 1.0), 90.0, 11.2, "width", root, false, 0.30)
			# West wall (runs North-South along Z; inward face toward +X).
			_place_castle_piece("castle_wall_segment", Vector3(-half - 1.0, 0.0, off), 0.0, 11.2, "width", root, false, 0.30)
			# East wall (runs North-South along Z; inward face toward -X).
			_place_castle_piece("castle_wall_segment", Vector3(half + 1.0, 0.0, off), 180.0, 11.2, "width", root, false, 0.30)
			# South wall leaves center gap for the monumental South Gatehouse.
			if absf(off) > 10.0:
				_place_castle_piece("castle_wall_segment", Vector3(off, 0.0, half + 1.0), -90.0, 11.2, "width", root, false, 0.30)
			if sliced:
				await get_tree().process_frame
				if not is_inside_tree():
					return
	else:
		for spec in [
			[Vector3(0.0, 3.2, -half - 1.0), Vector3(92.0, 6.4, 2.2)],
			[Vector3(0.0, 3.2, half + 1.0), Vector3(92.0, 6.4, 2.2)],
			[Vector3(-half - 1.0, 3.2, 0.0), Vector3(2.2, 6.4, 92.0)],
			[Vector3(half + 1.0, 3.2, 0.0), Vector3(2.2, 6.4, 92.0)],
		]:
			_static_box(root, spec[1], spec[0], castle_stone)

	var tower_path := CASTLE_PIECES + "castle_watchtower.glb"
	var corner_specs := [
		{"pos": Vector3(-45.2, 0.0, -45.2), "yaw": 45.0},
		{"pos": Vector3(45.2, 0.0, -45.2), "yaw": -45.0},
		{"pos": Vector3(-45.2, 0.0, 45.2), "yaw": 135.0},
		{"pos": Vector3(45.2, 0.0, 45.2), "yaw": -135.0},
	]
	if ResourceLoader.exists(tower_path):
		for cs in corner_specs:
			_place_castle_piece("castle_watchtower", cs["pos"], float(cs["yaw"]), 16.5, "height", root, false, 0.30)
	else:
		for cs in corner_specs:
			var corner: Vector3 = (cs["pos"] as Vector3) + Vector3(0.0, 6.5, 0.0)
			_static_cyl(root, 4.4, 13.0, 10, corner, castle_stone)
			_static_cyl(root, 4.9, 1.4, 10, corner + Vector3(0.0, 7.2, 0.0), trim_stone)

	# Center Fountain (Tripo bespoke GLB) + shimmering water disc + warm plaza light.
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_place_castle_piece("castle_fountain", Vector3(0.0, 0.12, 0.0), 0.0, 5.4, "height", root)
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.26, 0.72, 0.88, 0.78)
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.18, 0.62, 0.82)
	water_mat.emission_energy_multiplier = 0.7
	water_mat.roughness = 0.12
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_static_cyl(root, 2.05, 0.14, 8, Vector3(0.0, 0.86, 0.0), water_mat)
	var fountain_light := OmniLight3D.new()
	fountain_light.position = Vector3(0.0, 5.5, 0.0)
	fountain_light.light_color = Color(1.0, 0.88, 0.64)
	fountain_light.omni_range = 28.0
	fountain_light.light_energy = 1.8
	root.add_child(fountain_light)

	# North Keep Terrace + Keep Gatehouse facade (Tripo bespoke GLB).
	_static_box(root, Vector3(24.0, 0.24, 9.0), Vector3(0.0, 0.12, -35.5), trim_stone, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_place_castle_piece("castle_keep_gate", Vector3(0.0, 0.0, -40.5), 0.0, 18.0, "width", root, true, 0.45)

	# West Market Row: Alquimista & Leiloeiro canopies (Tripo bespoke GLB).
	_place_castle_piece("castle_market_stall", Vector3(-35.2, 0.0, -8.5), 90.0, 7.6, "width", root, true, 0.45)
	_place_castle_piece("castle_market_stall", Vector3(-35.2, 0.0, 8.5), 90.0, 7.6, "width", root, true, 0.45)

	# East Courtyard Duel Ring: textured arena sand circle, golden boundary torus, 8 Tripo pillars.
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var sand_mat := _castle_pbr_material(
		"castle_arena_sand", 0.26, Color(1.04, 1.0, 0.94), 0.95, 0.95, Color(0.68, 0.58, 0.40)
	)
	_static_cyl(root, CastleLayout.DUEL_RING_RADIUS, 0.08, 40, CastleLayout.DUEL_RING_CENTER + Vector3(0.0, 0.04, 0.0), sand_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var border_mesh := TorusMesh.new()
	border_mesh.inner_radius = CastleLayout.DUEL_RING_RADIUS - 0.25
	border_mesh.outer_radius = CastleLayout.DUEL_RING_RADIUS + 0.25
	border_mesh.rings = 48
	border_mesh.ring_segments = 10
	var border_mat := StandardMaterial3D.new()
	border_mat.albedo_color = Color(0.95, 0.78, 0.30, 0.9)
	border_mat.emission_enabled = true
	border_mat.emission = Color(1.0, 0.72, 0.22)
	border_mat.emission_energy_multiplier = 1.6
	var border_inst := MeshInstance3D.new()
	border_inst.mesh = border_mesh
	border_inst.material_override = border_mat
	border_inst.position = CastleLayout.DUEL_RING_CENTER + Vector3(0.0, 0.14, 0.0)
	root.add_child(border_inst)
	var duel_light := OmniLight3D.new()
	duel_light.position = CastleLayout.DUEL_RING_CENTER + Vector3(0.0, 7.0, 0.0)
	duel_light.light_color = Color(1.0, 0.82, 0.52)
	duel_light.omni_range = 24.0
	duel_light.light_energy = 1.5
	root.add_child(duel_light)
	for p in CastleLayout.duel_pillar_positions():
		var pv: Vector3 = p
		var to_center := Vector2(CastleLayout.DUEL_RING_CENTER.x - pv.x, CastleLayout.DUEL_RING_CENTER.z - pv.z)
		var yaw_deg := rad_to_deg(atan2(to_center.x, to_center.y))
		_place_castle_piece("castle_duel_pillar", pv, yaw_deg, 3.5, "height", root, false, 0.35)

	# South Castle Gatehouse (Tripo 3D GLB) with Rocket, Arbone, and Uni 3D nation banners.
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if ResourceLoader.exists(CASTLE_PIECES + "castle_south_gate.glb"):
		_place_castle_piece("castle_south_gate", Vector3(0.0, 0.0, 44.5), 90.0, 21.0, "width", root, true, 0.45)
	else:
		for gx in [-7.5, 7.5]:
			_static_box(root, Vector3(3.0, 9.5, 3.4), Vector3(gx, 4.75, 43.2), castle_stone)
		_static_box(root, Vector3(18.0, 2.4, 3.6), Vector3(0.0, 8.8, 43.2), trim_stone)

	# 3D heraldic nation banners at the South Gate and North Keep Terrace.
	for b in CastleLayout.SOUTH_BANNERS:
		_place_castle_banner(b, 5.8, trim_stone, root)
	for b in CastleLayout.KEEP_BANNERS:
		_place_castle_banner(b, 5.4, trim_stone, root)

	# Dynamic Castle Champion Victory Banners flanking the Central Fountain / Herald path.
	_champion_banner_mats.clear()
	for cx in [-6.8, 6.8]:
		var pole_pos := Vector3(cx, 0.0, -9.8)
		_static_cyl(root, 0.16, 6.4, 8, Vector3(pole_pos.x, 3.2, pole_pos.z), trim_stone)
		_static_cyl(root, 0.34, 0.38, 8, Vector3(pole_pos.x, 6.45, pole_pos.z), _gold_material())
		_static_box(root, Vector3(2.5, 0.14, 0.14), Vector3(pole_pos.x, 6.22, pole_pos.z + 0.16), _gold_material())
		var cloth := QuadMesh.new()
		cloth.size = Vector2(2.2, 3.8)
		var cbanner := MeshInstance3D.new()
		cbanner.mesh = cloth
		cbanner.position = Vector3(pole_pos.x, 4.3, pole_pos.z + 0.18)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.58, 0.44, 0.18)
		cmat.roughness = 0.68
		cmat.emission_enabled = true
		cmat.emission = Color(0.58, 0.44, 0.18) * 0.08
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cbanner.material_override = cmat
		root.add_child(cbanner)
		_champion_banner_mats.append(cmat)
	update_champion_banners(Game.c_champion_nation)

	# Balanced courtyard dressing: avenue lamp braziers, fountain plaza planters/benches,
	# and West Market Row supply clusters.
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for lp in CastleLayout.LAMP_POSITIONS:
		var lpos: Vector3 = lp
		_place_castle_piece("castle_lamp_brazier", lpos, 0.0, 3.2, "height", root, false, 0.30)
	for bp_spec in CastleLayout.PLAZA_BENCHES:
		_place_castle_piece("castle_bench_planter", bp_spec["pos"], float(bp_spec["yaw"]), 2.3, "height", root, false, 0.35)
	for mc_spec in CastleLayout.MARKET_CRATES:
		_place_castle_piece("castle_market_crates", mc_spec["pos"], float(mc_spec["yaw"]), 2.6, "width", root, false, 0.35)
	_build_castle_dungeon_portals(root)


## 2-Ring Castle Battle Map (Solo Preview, Demo War Room UDP 7780, and ZONE_WAR):
##   - Center: clean 90m x 90m Main Square (zero NPCs, no stalls/duel ring),
##     Central Relic Altar, North Keep facade, and 3 passable inner gates
##     (West -X, South +Z, East +X).
##   - Outer: full walkable ±95m (190m x 190m) outer bailey ring enclosed by
##     outer fortress walls, holding the 3 equidistant Nation Bases & Altars
##     (Rocket West / orange, Arbone South / blue, Uni East / pink).
func _build_war_castle(root: Node3D, sliced: bool = false) -> void:
	var ih := WarCastleLayout.INNER_HALF_EXTENT
	var oh := WarCastleLayout.OUTER_HALF_EXTENT

	# 1. Authoritative colliders (server + client): split inner walls (3 open gates),
	# gatehouse side pillars, North Keep backing, central Relic plinth, lamps, and ±95m outer walls.
	for spec in WarCastleLayout.inner_wall_collider_boxes():
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)
	for spec in WarCastleLayout.gate_pillar_collider_boxes():
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)
	for spec in WarCastleLayout.outer_wall_collider_boxes():
		_add_tower_collider(BoxShape3D.new(), spec[0], spec[1], root)
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, 4.0, -41.5), Vector3(20.0, 8.0, 5.0), root)

	var pedestal_col := CylinderShape3D.new()
	pedestal_col.radius = WarCastleLayout.RELIC_PEDESTAL_RADIUS
	pedestal_col.height = 3.6
	_add_tower_collider(pedestal_col, Vector3(0.0, 1.8, 0.0), Vector3.ZERO, root)

	for lp in WarCastleLayout.INNER_LAMPS:
		var lcol := CylinderShape3D.new()
		lcol.radius = 0.52
		lcol.height = 3.4
		_add_tower_collider(lcol, (lp as Vector3) + Vector3(0.0, 1.7, 0.0), Vector3.ZERO, root)

	if DisplayServer.get_name() == "headless":
		return

	# 2. PBR Ground & Stone Avenues (outer bailey ring + bright inner Main Square).
	var outer_ground_mat := _castle_pbr_material(
		"castle_arena_sand", 0.16, Color(0.66, 0.64, 0.58), 1.15, 0.94, Color(0.42, 0.40, 0.35)
	)
	_static_box(root, Vector3(oh * 2.0 + 6.0, 1.0, oh * 2.0 + 6.0), Vector3(0.0, -0.52, 0.0), outer_ground_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	var plaza_mat := _castle_pbr_material(
		"castle_plaza_cobble", 0.24, Color(0.80, 0.77, 0.72), 1.25, 0.92, Color(0.56, 0.52, 0.45)
	)
	_static_box(root, Vector3(ih * 2.0 + 2.0, 1.0, ih * 2.0 + 2.0), Vector3(0.0, -0.49, 0.0), plaza_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	var road_mat := _castle_pbr_material(
		"castle_avenue_flagstone", 0.22, Color(0.95, 0.96, 1.0), 1.1, 0.88, Color(0.39, 0.36, 0.32)
	)
	var castle_stone := _castle_pbr_material(
		"castle_wall_masonry", 0.20, Color(1.02, 1.0, 0.96), 1.35, 0.90, Color(0.54, 0.50, 0.46)
	)
	var trim_stone := _castle_pbr_material(
		"castle_avenue_flagstone", 0.24, Color(0.84, 0.82, 0.80), 1.1, 0.88, Color(0.38, 0.35, 0.32)
	)

	# Inner cross-avenues & central dais.
	_static_box(root, Vector3(9.2, 0.06, 166.0), Vector3(0.0, 0.03, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(166.0, 0.06, 9.2), Vector3(0.0, 0.03, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_cyl(root, 9.5, 0.12, 8, Vector3(0.0, 0.06, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Outer flanking patrol loop connecting all 3 bases around the inner walls (±70m).
	_static_box(root, Vector3(148.0, 0.05, 7.0), Vector3(0.0, 0.025, -70.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(148.0, 0.05, 7.0), Vector3(0.0, 0.025, 70.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(7.0, 0.05, 148.0), Vector3(-70.0, 0.025, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(7.0, 0.05, 148.0), Vector3(70.0, 0.025, 0.0), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# 3. Inner Curtain Walls (solid North; West, South, East open for the 3 passable gates).
	var wall_seg_path := CASTLE_PIECES + "castle_wall_segment.glb"
	if ResourceLoader.exists(wall_seg_path):
		var inner_offs: Array[float] = [-36.4, -26.0, -15.6, -5.2, 5.2, 15.6, 26.0, 36.4]
		for off in inner_offs:
			# Solid North curtain wall (-Z)
			_place_castle_piece("castle_wall_segment", Vector3(off, 0.0, -ih - 1.0), 90.0, 11.2, "width", root, false, 0.30)
			# South (+Z), West (-X), East (+X) walls leave center gatehouse opening
			if absf(off) > 10.0:
				_place_castle_piece("castle_wall_segment", Vector3(off, 0.0, ih + 1.0), -90.0, 11.2, "width", root, false, 0.30)
				_place_castle_piece("castle_wall_segment", Vector3(-ih - 1.0, 0.0, off), 0.0, 11.2, "width", root, false, 0.30)
				_place_castle_piece("castle_wall_segment", Vector3(ih + 1.0, 0.0, off), 180.0, 11.2, "width", root, false, 0.30)
			if sliced:
				await get_tree().process_frame
				if not is_inside_tree():
					return
	else:
		for spec in WarCastleLayout.inner_wall_collider_boxes():
			_static_box(root, spec[1], spec[0], castle_stone)

	# 4. Outer Fortress Perimeter Walls (±96m) & 8 Watchtowers (4 inner corners + 4 outer corners).
	if ResourceLoader.exists(wall_seg_path):
		var outer_step := 11.0
		var pos_v := -oh + 5.5
		while pos_v <= oh - 5.0:
			_place_castle_piece("castle_wall_segment", Vector3(pos_v, 0.0, -oh - 1.2), 90.0, 11.6, "width", root, false, 0.25)
			_place_castle_piece("castle_wall_segment", Vector3(pos_v, 0.0, oh + 1.2), -90.0, 11.6, "width", root, false, 0.25)
			_place_castle_piece("castle_wall_segment", Vector3(-oh - 1.2, 0.0, pos_v), 0.0, 11.6, "width", root, false, 0.25)
			_place_castle_piece("castle_wall_segment", Vector3(oh + 1.2, 0.0, pos_v), 180.0, 11.6, "width", root, false, 0.25)
			pos_v += outer_step
		if sliced:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	else:
		for spec in WarCastleLayout.outer_wall_collider_boxes():
			_static_box(root, spec[1], spec[0], castle_stone)

	var tower_path := CASTLE_PIECES + "castle_watchtower.glb"
	var tower_specs := [
		{"pos": Vector3(-45.2, 0.0, -45.2), "yaw": 45.0, "h": 16.5},
		{"pos": Vector3(45.2, 0.0, -45.2), "yaw": -45.0, "h": 16.5},
		{"pos": Vector3(-45.2, 0.0, 45.2), "yaw": 135.0, "h": 16.5},
		{"pos": Vector3(45.2, 0.0, 45.2), "yaw": -135.0, "h": 16.5},
		{"pos": Vector3(-94.8, 0.0, -94.8), "yaw": 45.0, "h": 19.0},
		{"pos": Vector3(94.8, 0.0, -94.8), "yaw": -45.0, "h": 19.0},
		{"pos": Vector3(-94.8, 0.0, 94.8), "yaw": 135.0, "h": 19.0},
		{"pos": Vector3(94.8, 0.0, 94.8), "yaw": -135.0, "h": 19.0},
	]
	for ts in tower_specs:
		if ResourceLoader.exists(tower_path):
			_place_castle_piece("castle_watchtower", ts["pos"], float(ts["yaw"]), float(ts["h"]), "height", root, false, 0.25)
		else:
			var cp: Vector3 = (ts["pos"] as Vector3) + Vector3(0.0, float(ts["h"]) * 0.45, 0.0)
			_static_cyl(root, 4.4, float(ts["h"]) * 0.9, 10, cp, castle_stone)

	# 5. Monumental North Keep Terrace (no NPCs) + 3 Passable Gatehouses (West, South, East).
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_static_box(root, Vector3(24.0, 0.24, 9.0), Vector3(0.0, 0.12, -35.5), trim_stone, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_place_castle_piece("castle_keep_gate", Vector3(0.0, 0.0, -40.5), 0.0, 18.0, "width", root, true, 0.45)

	var has_gate_glb := ResourceLoader.exists(CASTLE_PIECES + "castle_south_gate.glb")
	for g in WarCastleLayout.GATES:
		var gd: Dictionary = g
		var gpos: Vector3 = gd["pos"]
		var gyaw := float(gd["yaw"])
		var gnat := str(gd["faction"])
		var bpiece := str(WarCastleLayout.base_spec(gnat).get("banner_piece", ""))
		if has_gate_glb:
			_place_castle_piece("castle_south_gate", gpos, gyaw, 21.0, "width", root, true, 0.45)
		else:
			var is_x := str(gd["axis"]) == "x"
			for side in [-7.0, 7.0]:
				var poff := Vector3(0.0, 4.75, side) if is_x else Vector3(side, 4.75, 0.0)
				_static_box(root, Vector3(3.4, 9.5, 3.0), gpos + poff, castle_stone)
			_static_box(root, Vector3(3.6, 2.4, 18.0) if is_x else Vector3(18.0, 2.4, 3.6), gpos + Vector3(0.0, 8.8, 0.0), trim_stone)
		# Nation heraldic banners framing each passable gate (inside & outside).
		var is_x_gate := str(gd["axis"]) == "x"
		var inward_dir := Vector3(-signf(gpos.x), 0.0, -signf(gpos.z))
		var side_dir := Vector3(0.0, 0.0, 1.0) if is_x_gate else Vector3(1.0, 0.0, 0.0)
		for sgn_v in [-1.0, 1.0]:
			var sgn := float(sgn_v)
			var inner_bpos: Vector3 = gpos + inward_dir * 7.5 + side_dir * (sgn * 8.2)
			_place_castle_banner({"faction": gnat, "piece": bpiece, "pos": inner_bpos, "yaw": gyaw}, 5.6, trim_stone, root)
			var outer_bpos: Vector3 = gpos - inward_dir * 7.5 + side_dir * (sgn * 8.2)
			_place_castle_banner({"faction": gnat, "piece": bpiece, "pos": outer_bpos, "yaw": gyaw + 180.0}, 5.6, trim_stone, root)

	# 6. Central Relic Pedestal (Fountain plinth) + Dynamic War Relic & Channel Ring.
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_place_castle_piece("castle_fountain", Vector3(0.0, 0.12, 0.0), 0.0, 5.4, "height", root)
	var ped_light := OmniLight3D.new()
	ped_light.position = Vector3(0.0, 5.5, 0.0)
	ped_light.light_color = Color(1.0, 0.88, 0.60)
	ped_light.omni_range = 28.0
	ped_light.light_energy = 1.6
	root.add_child(ped_light)

	_build_war_castle_relic_visual(root)

	# 7. Three Outer Nation Bases (Rocket West, Arbone South, Uni East) with glowing Delivery Altars.
	for nat in ["drakhar", "aethor", "uni"]:
		var spec := WarCastleLayout.base_spec(nat)
		var altar: Vector3 = spec["altar_pos"]
		var sp_center: Vector3 = spec["spawn_center"]
		var ncol := Game.nation_color(nat)
		var bpiece := str(spec.get("banner_piece", ""))

		# Raised octagonal stone delivery altar dais + spawn pad apron.
		_static_cyl(root, WarCastleLayout.BASE_ALTAR_RADIUS + 0.8, 0.22, 8, altar + Vector3(0.0, 0.11, 0.0), trim_stone, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_static_box(root, Vector3(14.0, 0.12, 14.0), Vector3(sp_center.x, 0.06, sp_center.z), road_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		# Glowing nation-colored delivery torus & floor disc.
		var torus_m := TorusMesh.new()
		torus_m.inner_radius = WarCastleLayout.BASE_ALTAR_RADIUS - 0.22
		torus_m.outer_radius = WarCastleLayout.BASE_ALTAR_RADIUS + 0.22
		torus_m.rings = 40
		torus_m.ring_segments = 10
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = ncol
		tmat.emission_enabled = true
		tmat.emission = ncol
		tmat.emission_energy_multiplier = 2.6
		var tinst := MeshInstance3D.new()
		tinst.mesh = torus_m
		tinst.material_override = tmat
		tinst.position = altar + Vector3(0.0, 0.26, 0.0)
		root.add_child(tinst)

		var disc_mat := StandardMaterial3D.new()
		disc_mat.albedo_color = Color(ncol.r, ncol.g, ncol.b, 0.22)
		disc_mat.emission_enabled = true
		disc_mat.emission = ncol
		disc_mat.emission_energy_multiplier = 1.4
		disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_static_cyl(root, WarCastleLayout.BASE_ALTAR_RADIUS - 0.2, 0.06, 28, altar + Vector3(0.0, 0.24, 0.0), disc_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		var b_light := OmniLight3D.new()
		b_light.position = altar + Vector3(0.0, 5.5, 0.0)
		b_light.light_color = ncol.lerp(Color.WHITE, 0.25)
		b_light.omni_range = 24.0
		b_light.light_energy = 2.2
		root.add_child(b_light)

		# 4 decorative corner pylons + 2 flanking nation banners + lamp braziers around the base altar.
		var base_yaw := rad_to_deg(float(spec["face_yaw"]))
		var side_v: Vector3 = spec["spread_axis"]
		var outward_v := Vector3(signf(altar.x), 0.0, signf(altar.z))
		for sgn_v in [-1.0, 1.0]:
			var sgn := float(sgn_v)
			var bpos: Vector3 = altar + outward_v * 5.2 + side_v * (sgn * 6.5)
			_place_castle_banner({"faction": nat, "piece": bpiece, "pos": bpos, "yaw": base_yaw}, 6.2, trim_stone, root)
			var lpos: Vector3 = altar - outward_v * 5.8 + side_v * (sgn * 5.8)
			_place_castle_piece("castle_lamp_brazier", lpos, 0.0, 3.2, "height", root, false, 0.30)

	# 8. Inner Avenue Lamp Braziers (clean sightlines, no benches/market crates/NPCs).
	for lp in WarCastleLayout.INNER_LAMPS:
		_place_castle_piece("castle_lamp_brazier", lp as Vector3, 0.0, 3.2, "height", root, false, 0.30)


func _build_war_castle_relic_visual(root: Node3D) -> void:
	_wc_relic_root = Node3D.new()
	_wc_relic_root.name = "WarCastleRelic"
	root.add_child(_wc_relic_root)

	_wc_relic_crystal_mat = StandardMaterial3D.new()
	_wc_relic_crystal_mat.albedo_color = Color(1.0, 0.88, 0.32)
	_wc_relic_crystal_mat.emission_enabled = true
	_wc_relic_crystal_mat.emission = Color(1.0, 0.78, 0.22)
	_wc_relic_crystal_mat.emission_energy_multiplier = 5.5
	_wc_relic_crystal_mat.roughness = 0.15
	_wc_relic_crystal_mat.metallic = 0.35

	var cry_mesh := CylinderMesh.new()
	cry_mesh.top_radius = 0.05
	cry_mesh.bottom_radius = 0.85
	cry_mesh.height = 2.4
	cry_mesh.radial_segments = 6
	_wc_relic_crystal = MeshInstance3D.new()
	_wc_relic_crystal.mesh = cry_mesh
	_wc_relic_crystal.material_override = _wc_relic_crystal_mat
	_wc_relic_crystal.position = Vector3(0.0, 4.6, 0.0)
	_wc_relic_root.add_child(_wc_relic_crystal)

	_wc_relic_ring_mat = StandardMaterial3D.new()
	_wc_relic_ring_mat.albedo_color = Color(1.0, 0.85, 0.28, 0.85)
	_wc_relic_ring_mat.emission_enabled = true
	_wc_relic_ring_mat.emission = Color(1.0, 0.78, 0.22)
	_wc_relic_ring_mat.emission_energy_multiplier = 2.6
	_wc_relic_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wc_relic_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.94
	ring_m.outer_radius = 1.0
	ring_m.rings = 48
	ring_m.ring_segments = 8
	_wc_relic_ring = MeshInstance3D.new()
	_wc_relic_ring.mesh = ring_m
	_wc_relic_ring.material_override = _wc_relic_ring_mat
	_wc_relic_ring.position = Vector3(0.0, 0.18, 0.0)
	_wc_relic_ring.scale = Vector3(RelicCarryRules.CENTER_PICKUP_RADIUS, 1.0, RelicCarryRules.CENTER_PICKUP_RADIUS)
	_wc_relic_root.add_child(_wc_relic_ring)

	_wc_relic_fill_mat = StandardMaterial3D.new()
	_wc_relic_fill_mat.albedo_color = Color(1.0, 0.85, 0.28, 0.22)
	_wc_relic_fill_mat.emission_enabled = true
	_wc_relic_fill_mat.emission = Color(1.0, 0.80, 0.25)
	_wc_relic_fill_mat.emission_energy_multiplier = 1.8
	_wc_relic_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wc_relic_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var fill_m := CylinderMesh.new()
	fill_m.top_radius = 1.0
	fill_m.bottom_radius = 1.0
	fill_m.height = 0.05
	fill_m.radial_segments = 36
	_wc_relic_fill = MeshInstance3D.new()
	_wc_relic_fill.mesh = fill_m
	_wc_relic_fill.material_override = _wc_relic_fill_mat
	_wc_relic_fill.position = Vector3(0.0, 0.14, 0.0)
	_wc_relic_fill.visible = false
	_wc_relic_root.add_child(_wc_relic_fill)

	_wc_relic_beam_mat = StandardMaterial3D.new()
	_wc_relic_beam_mat.albedo_color = Color(1.0, 0.85, 0.28, 0.22)
	_wc_relic_beam_mat.emission_enabled = true
	_wc_relic_beam_mat.emission = Color(1.0, 0.82, 0.28)
	_wc_relic_beam_mat.emission_energy_multiplier = 2.8
	_wc_relic_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wc_relic_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var beam_m := CylinderMesh.new()
	beam_m.top_radius = 0.35
	beam_m.bottom_radius = 0.55
	beam_m.height = 24.0
	beam_m.radial_segments = 12
	_wc_relic_beam = MeshInstance3D.new()
	_wc_relic_beam.mesh = beam_m
	_wc_relic_beam.material_override = _wc_relic_beam_mat
	_wc_relic_beam.position = Vector3(0.0, 14.0, 0.0)
	_wc_relic_root.add_child(_wc_relic_beam)

	_wc_relic_light = OmniLight3D.new()
	_wc_relic_light.position = Vector3(0.0, 4.8, 0.0)
	_wc_relic_light.light_color = Color(1.0, 0.84, 0.32)
	_wc_relic_light.omni_range = 18.0
	_wc_relic_light.light_energy = 2.8
	_wc_relic_root.add_child(_wc_relic_light)


func _update_war_castle_relic_visuals(delta: float) -> void:
	if _wc_relic_root == null or not is_instance_valid(_wc_relic_root):
		return
	var st: Dictionary = Game.current_relic_carry_state()
	var mode := str(st.get("state", RelicCarryRules.STATE_CENTER))
	var show_world_relic := mode == RelicCarryRules.STATE_CENTER or mode == RelicCarryRules.STATE_DROPPED
	_wc_relic_root.visible = show_world_relic
	if not show_world_relic:
		return
	_wc_spin += delta
	var rpos: Vector3 = st.get("pos", Vector3.ZERO)
	_wc_relic_root.position = Vector3(rpos.x, 0.0, rpos.z)
	var is_dropped := mode == RelicCarryRules.STATE_DROPPED
	var radius := RelicCarryRules.FLOOR_PICKUP_RADIUS if is_dropped else RelicCarryRules.CENTER_PICKUP_RADIUS
	var cry_y := (1.8 if is_dropped else 4.8) + sin(_wc_spin * 2.8) * 0.25
	if _wc_relic_crystal != null:
		_wc_relic_crystal.position.y = cry_y
		_wc_relic_crystal.rotation.y = _wc_spin * 1.4
	if _wc_relic_ring != null:
		_wc_relic_ring.scale = Vector3(radius, 1.0, radius)
	var contested := bool(st.get("contested", false))
	var ch_nat := str(st.get("channel_nation", ""))
	var ratio := RelicCarryRules.channel_ratio(st)
	var col := Color(1.0, 0.85, 0.28)
	if contested:
		col = Color(1.0, 1.0, 1.0)
	elif not ch_nat.is_empty():
		col = Game.nation_color(ch_nat)
	if _wc_relic_ring_mat != null:
		_wc_relic_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.90)
		_wc_relic_ring_mat.emission = col
	if _wc_relic_crystal_mat != null:
		_wc_relic_crystal_mat.albedo_color = _gold.lerp(col, ratio * 0.6)
		_wc_relic_crystal_mat.emission = _gold.lerp(col, ratio * 0.6)
	if _wc_relic_beam_mat != null:
		_wc_relic_beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.30 if is_dropped else 0.20)
		_wc_relic_beam_mat.emission = col
	if _wc_relic_fill != null:
		_wc_relic_fill.visible = ratio > 0.01 or contested
		if _wc_relic_fill.visible:
			var r_fill := radius * maxf(0.18, ratio if not contested else (0.5 + 0.2 * absf(sin(_wc_spin * 6.0))))
			_wc_relic_fill.scale = Vector3(r_fill, 1.0, r_fill)
			_wc_relic_fill_mat.albedo_color = Color(col.r, col.g, col.b, 0.26)
			_wc_relic_fill_mat.emission = col


func _place_castle_banner(spec: Dictionary, height: float, fallback_mat: Material, root: Node3D) -> void:
	var bpos: Vector3 = spec["pos"]
	var byaw := float(spec.get("yaw", 180.0))
	var piece := str(spec.get("piece", ""))
	if not piece.is_empty() and ResourceLoader.exists(CASTLE_PIECES + piece + ".glb"):
		_place_castle_piece(piece, bpos, byaw, height, "height", root, false, 0.35)
		return
	_static_cyl(root, 0.14, 6.8, 8, Vector3(bpos.x, bpos.y + 3.4, bpos.z + 0.35), fallback_mat)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(2.6, 4.2)
	var banner := MeshInstance3D.new()
	banner.mesh = cloth
	banner.position = Vector3(bpos.x, bpos.y + 4.8, bpos.z)
	banner.rotation_degrees = Vector3(0.0, byaw, 0.0)
	var bmat := StandardMaterial3D.new()
	var nation_code := str(spec.get("faction", "aethor"))
	bmat.albedo_color = Game.nation_color(nation_code)
	bmat.emission_enabled = true
	bmat.emission = Game.nation_color(nation_code) * 0.25
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	banner.material_override = bmat
	root.add_child(banner)


func _castle_pbr_material(
	code: String,
	uv_scale: float,
	tint: Color,
	normal_strength: float,
	rough: float,
	fallback_color: Color
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var albedo_path := CASTLE_TEXTURES + code + "_albedo.jpg"
	var normal_path := CASTLE_TEXTURES + code + "_normal.png"
	var rough_path := CASTLE_TEXTURES + code + "_roughness.jpg"
	if ResourceLoader.exists(albedo_path):
		mat.albedo_texture = load(albedo_path)
		mat.albedo_color = tint
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
		if ResourceLoader.exists(normal_path):
			mat.normal_enabled = true
			mat.normal_texture = load(normal_path)
			mat.normal_scale = normal_strength
		if ResourceLoader.exists(rough_path):
			mat.roughness_texture = load(rough_path)
		mat.roughness = rough
	else:
		mat.albedo_color = fallback_color
		mat.roughness = rough
	return mat


func _place_castle_piece(code: String, at: Vector3, yaw_deg: float, size: float, fit: String, parent: Node = null, cast_shadow: bool = true, lod_bias: float = 0.45) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path := CASTLE_PIECES + code + ".glb"
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var piece := scene.instantiate() as Node3D
	var box: AABB
	if _castle_piece_bounds.has(code):
		box = _castle_piece_bounds[code]
	else:
		box = _piece_bounds(piece, Transform3D.IDENTITY)
		_castle_piece_bounds[code] = box
	if box.size.y <= 0.0:
		piece.free()
		return
	var span := box.size.y if fit == "height" else maxf(box.size.x, box.size.z)
	var grow := size / span
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	piece.scale = Vector3.ONE * grow
	var center := box.get_center() * grow
	var floor_y := box.position.y * grow
	piece.position = Vector3(-center.x, -floor_y, -center.z)
	_tune_castle_piece_meshes(piece, cast_shadow, lod_bias)
	holder.add_child(piece)
	var host := parent if parent != null else self
	host.add_child(holder)


func _tune_castle_piece_meshes(node: Node, cast_shadow: bool, lod_bias: float) -> void:
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if not cast_shadow:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.lod_bias = lod_bias
	for child in node.get_children():
		_tune_castle_piece_meshes(child, cast_shadow, lod_bias)


func _gold_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = _gold
	m.metallic = 0.75
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = _gold * 0.4
	return m


func update_champion_banners(nation: String) -> void:
	var has_champ := CastleWarRules.valid_nation(nation)
	var col := Game.nation_color(nation) if has_champ else Color(0.58, 0.44, 0.18)
	for mat_v in _champion_banner_mats:
		var mat := mat_v as StandardMaterial3D
		if mat == null:
			continue
		mat.albedo_color = col
		mat.emission = col * (0.40 if has_champ else 0.08)


## The crystal keeps its gold while nobody holds; the ring shows who is
## alone inside the radius (faction color), white while contested.
func _update_relig_visuals() -> void:
	if _ring == null:
		return
	if Game.is_mmorpg_active():
		var aw: Dictionary = Game.c_castle_war.get("active_war", {}) if not (Game.is_server and multiplayer.is_server()) else Game._castle_war.get("active_war", {})
		var rel: Dictionary = aw.get("relic", {})
		var owner_n := str(rel.get("owner", ""))
		var cap_n := str(rel.get("capturing", ""))
		var cont := bool(rel.get("contested", false))
		var prog := float(rel.get("progress", 0.0))
		var ring_col := Color(_gold, 0.18)
		var cry_col := _gold
		if cont:
			var pulse := 0.24 + 0.14 * absf(sin(float(Time.get_ticks_msec()) * 0.008))
			ring_col = Color(1.0, 1.0, 1.0, pulse)
		elif not owner_n.is_empty():
			cry_col = Game.nation_color(owner_n)
			ring_col = Color(cry_col, 0.26)
		elif not cap_n.is_empty() and prog > 0.0:
			var ccol := Game.nation_color(cap_n)
			ring_col = Color(ccol, 0.14 + 0.14 * (prog / 100.0))
			cry_col = _gold.lerp(ccol, (prog / 100.0) * 0.7)
		_ring_material.albedo_color = ring_col
		_crystal_material.albedo_color = cry_col
		_crystal_material.emission = cry_col
		if _war_relic_beam_mat != null:
			_war_relic_beam_mat.albedo_color = Color(cry_col.r, cry_col.g, cry_col.b, 0.26 if not owner_n.is_empty() else 0.16)
			_war_relic_beam_mat.emission = cry_col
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


## Torre Infinita hall (docs/design/tower-dungeon.md + 20-floor blueprints):
## outer perimeter walls, ground, sky, and sconce lights stay permanent while
## `_tower_floor_root` dynamically rebuilds interior props, real cover
## colliders, tier lighting/fog, and the interactive Stairs Portal on each floor.
func _build_tower_hall(sliced: bool = false) -> void:
	var environment := Environment.new()
	if ResourceLoader.exists(TOWER_SKY):
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = load(TOWER_SKY)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		_tower_sky = sky
		environment.background_mode = Environment.BG_SKY
		environment.background_sky = sky
		environment.background_energy_multiplier = 0.85
	else:
		_tower_sky = null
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
	_tower_env = environment
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-62.0, 35.0, 0.0)
	moon.light_color = Color(0.62, 0.7, 0.95)
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	_tower_moon = moon
	add_child(moon)

	_tower_shell = Node3D.new()
	_tower_shell.name = "TowerHallShell"
	add_child(_tower_shell)

	_tower_stone_shell = Node3D.new()
	_tower_stone_shell.name = "TowerStoneShell"
	_tower_shell.add_child(_tower_stone_shell)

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
	# The ground meshes ride the visual sub-shells. Collision is per floor in _ensure_floor_physics.
	_static_box(_tower_stone_shell, Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0), stone, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Permanent perimeter cloister walls for Floors 6+ (west wall leaves doorway for exit stairs).
	for z in [-45.0, -35.0, -25.0, -15.0, -8.5, 8.5, 15.0, 25.0, 35.0, 45.0]:
		_place_tower_piece("tower_env_wall", Vector3(-48.6, 0.0, z), 90.0, 10.4, "width", _tower_stone_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for z in range(-45, 46, 10):
		_place_tower_piece("tower_env_wall", Vector3(48.6, 0.0, float(z)), -90.0, 10.4, "width", _tower_stone_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for x in range(-45, 46, 10):
		_place_tower_piece("tower_env_wall", Vector3(float(x), 0.0, -48.6), 0.0, 10.4, "width", _tower_stone_shell)
		_place_tower_piece("tower_env_wall", Vector3(float(x), 0.0, 48.6), 180.0, 10.4, "width", _tower_stone_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for at in TOWER_WALL_LIGHTS:
		var sconce := OmniLight3D.new()
		sconce.position = at
		sconce.light_color = Color(1.0, 0.74, 0.42)
		sconce.omni_range = 24.0
		sconce.light_energy = 1.45
		_tower_stone_shell.add_child(sconce)

	# Lower Mines visual sub-shell (Floors 1-5 only): damp mine ground, timber-braced cavern walls, warm torch sconces.
	_tower_mine_shell = Node3D.new()
	_tower_mine_shell.name = "TowerMineShell"
	_tower_shell.add_child(_tower_mine_shell)

	var mine_ground := StandardMaterial3D.new()
	if ResourceLoader.exists(MINE_GROUND_ALBEDO):
		mine_ground.albedo_texture = load(MINE_GROUND_ALBEDO)
		mine_ground.albedo_color = Color(1.04, 1.0, 0.96)
		mine_ground.uv1_triplanar = true
		mine_ground.uv1_world_triplanar = true
		mine_ground.uv1_scale = Vector3(0.20, 0.20, 0.20)
		if ResourceLoader.exists(MINE_GROUND_NORMAL):
			mine_ground.normal_enabled = true
			mine_ground.normal_texture = load(MINE_GROUND_NORMAL)
			mine_ground.normal_scale = 1.5
		if ResourceLoader.exists(MINE_GROUND_ROUGHNESS):
			mine_ground.roughness_texture = load(MINE_GROUND_ROUGHNESS)
			mine_ground.roughness = 1.0
		else:
			mine_ground.roughness = 0.85
	else:
		mine_ground.albedo_color = Color(0.18, 0.14, 0.11)
		mine_ground.roughness = 0.92
	_static_box(_tower_mine_shell, Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0), mine_ground, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	for z in [-45.0, -35.0, -25.0, -15.0, -8.5, 8.5, 15.0, 25.0, 35.0, 45.0]:
		_place_tower_piece("lower_mines/mine_wall", Vector3(-48.6, 0.0, z), 90.0, 10.6, "width", _tower_mine_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for z in range(-45, 46, 10):
		_place_tower_piece("lower_mines/mine_wall", Vector3(48.6, 0.0, float(z)), -90.0, 10.6, "width", _tower_mine_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for x in range(-45, 46, 10):
		_place_tower_piece("lower_mines/mine_wall", Vector3(float(x), 0.0, -48.6), 0.0, 10.6, "width", _tower_mine_shell)
		_place_tower_piece("lower_mines/mine_wall", Vector3(float(x), 0.0, 48.6), 180.0, 10.6, "width", _tower_mine_shell)
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for at in TOWER_WALL_LIGHTS:
		var mine_sconce := OmniLight3D.new()
		mine_sconce.position = at
		mine_sconce.light_color = Color(1.0, 0.62, 0.26)
		mine_sconce.omni_range = 25.0
		mine_sconce.light_energy = 1.65
		_tower_mine_shell.add_child(mine_sconce)

	_tower_floor_root = Node3D.new()
	_tower_floor_root.name = "TowerFloorArena"
	_tower_shell.add_child(_tower_floor_root)
	_build_stairs_portal()
	_rebuild_tower_floor_arena(Game.tower_floor)


func _rebuild_tower_floor_arena(floor_n: int) -> void:
	if _tower_shell == null or _tower_floor_root == null:
		return
	var n := maxi(1, floor_n)
	_ensure_floor_physics(n)
	var is_headless := DisplayServer.get_name() == "headless"
	if _tower_rendered_floor == n and (is_headless or _tower_floor_root.get_child_count() > 0):
		_sync_stairs_portal_visual()
		return
	# The whole cloister, not just the interior props, rides this floor.
	_tower_shell.position = TowerData.floor_offset(n)
	_tower_floor_root.position = Vector3.ZERO
	if _stairs_portal_root != null:
		_stairs_portal_root.position = TowerFloors.STAIRS_POS
	for child in _tower_floor_root.get_children():
		_tower_floor_root.remove_child(child)
		child.queue_free()
	var floor_spec := TowerFloors.spec(n)
	_tower_rendered_floor = int(floor_spec["floor"])
	_tower_obstacles = (floor_spec["obstacles"] as Array).duplicate(true)

	# Apply per-tier/per-floor lighting, dual visual shell, and fog atmosphere.
	var is_lower_mines := n <= TowerData.LOWER_MINES_MAX_FLOOR
	if _tower_mine_shell != null:
		_tower_mine_shell.visible = is_lower_mines
	if _tower_stone_shell != null:
		_tower_stone_shell.visible = not is_lower_mines
	var theme: Dictionary = floor_spec["theme"]
	if _tower_env != null:
		_tower_env.ambient_light_color = theme["ambient"]
		_tower_env.ambient_light_energy = float(theme["ambient_energy"])
		_tower_env.fog_light_color = theme["fog"]
		_tower_env.fog_density = float(theme["fog_density"])
		_tower_env.background_energy_multiplier = float(theme["sky_energy"])
		if is_lower_mines:
			_tower_env.background_mode = Environment.BG_COLOR
			_tower_env.background_color = Color(0.04, 0.03, 0.025)
		elif _tower_sky != null:
			_tower_env.background_mode = Environment.BG_SKY
			_tower_env.background_sky = _tower_sky
		else:
			_tower_env.background_mode = Environment.BG_COLOR
			_tower_env.background_color = Color(0.02, 0.025, 0.04)
	if _tower_moon != null:
		_tower_moon.light_color = theme["moon_color"]
		_tower_moon.light_energy = float(theme["moon_energy"])

	# Visual pieces and tier-colored lights (skipped on headless server).
	if DisplayServer.get_name() != "headless":
		for p in floor_spec["pieces"]:
			var pd: Dictionary = p
			_place_tower_piece(str(pd["code"]), pd["pos"], float(pd["yaw"]), float(pd["size"]), str(pd["fit"]), _tower_floor_root)
		var b_color: Color = theme["brazier_color"]
		for at in floor_spec["braziers"]:
			var flame := OmniLight3D.new()
			flame.position = (at as Vector3) + Vector3(0.0, 2.2, 0.0)
			flame.light_color = b_color
			flame.omni_range = 14.0
			flame.light_energy = 2.1
			_tower_floor_root.add_child(flame)
		var a_color: Color = theme["altar_color"]
		for at in floor_spec["altar_lights"]:
			var glow := OmniLight3D.new()
			glow.position = at as Vector3
			glow.light_color = a_color
			glow.omni_range = 11.0
			glow.light_energy = 1.65
			_tower_floor_root.add_child(glow)
		if Game.tower and Game.tower_pvp:
			_tower_floor_root.add_child(_make_safe_zone_ring())
	_sync_stairs_portal_visual()


## Flat teal sanctuary ring around the Alquimista. It marks the radius inside
## which PvP damage and mob aggro are off (TowerData.SAFE_ZONE_RADIUS).
func _make_safe_zone_ring() -> Node3D:
	var root := Node3D.new()
	root.name = "SafeZoneRing"
	root.position = Vector3(TowerFloors.ALQUIMISTA_POS.x, 0.06, TowerFloors.ALQUIMISTA_POS.z)
	var r := TowerData.SAFE_ZONE_RADIUS
	var edge := TorusMesh.new()
	edge.inner_radius = r - 0.12
	edge.outer_radius = r
	edge.rings = 64
	edge.ring_segments = 6
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color(0.45, 0.95, 0.80, 0.9)
	edge_mat.emission_enabled = true
	edge_mat.emission = Color(0.40, 0.95, 0.78)
	edge_mat.emission_energy_multiplier = 2.4
	edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var edge_node := MeshInstance3D.new()
	edge_node.mesh = edge
	edge_node.material_override = edge_mat
	edge_node.scale = Vector3(1.0, 0.06, 1.0)
	root.add_child(edge_node)
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = 0.02
	disc.radial_segments = 64
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.40, 0.95, 0.78, 0.06)
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var disc_node := MeshInstance3D.new()
	disc_node.mesh = disc
	disc_node.material_override = disc_mat
	root.add_child(disc_node)
	return root


func _build_stairs_portal() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_stairs_portal_root = Node3D.new()
	_stairs_portal_root.name = "StairsPortal"
	_stairs_portal_root.position = TowerFloors.STAIRS_POS
	var host: Node = _tower_shell if _tower_shell != null else self
	host.add_child(_stairs_portal_root)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 2.55
	ring_mesh.outer_radius = 2.95
	ring_mesh.rings = 28
	ring_mesh.ring_segments = 12
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.95, 0.84, 0.36, 0.85)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.82, 0.32)
	ring_mat.emission_energy_multiplier = 3.2
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stairs_ring = MeshInstance3D.new()
	_stairs_ring.mesh = ring_mesh
	_stairs_ring.material_override = ring_mat
	_stairs_ring.position = Vector3(0.0, 0.16, 0.0)
	_stairs_portal_root.add_child(_stairs_ring)

	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 1.9
	beam_mesh.bottom_radius = 2.5
	beam_mesh.height = 14.0
	beam_mesh.radial_segments = 24
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.45, 0.96, 0.86, 0.22)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(0.65, 0.95, 0.82)
	beam_mat.emission_energy_multiplier = 2.8
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stairs_beam = MeshInstance3D.new()
	_stairs_beam.mesh = beam_mesh
	_stairs_beam.material_override = beam_mat
	_stairs_beam.position = Vector3(0.0, 7.0, 0.0)
	_stairs_portal_root.add_child(_stairs_beam)

	_stairs_light = OmniLight3D.new()
	_stairs_light.position = Vector3(0.0, 3.2, 0.0)
	_stairs_light.light_color = Color(0.75, 0.96, 0.85)
	_stairs_light.omni_range = 18.0
	_stairs_light.light_energy = 3.2
	_stairs_portal_root.add_child(_stairs_light)
	_sync_stairs_portal_visual()


func _sync_stairs_portal_visual() -> void:
	if _stairs_portal_root == null:
		return
	var open := Game.tower_stairs_open and (Game.tower_portal_until <= 0.0 or Game.clock() < Game.tower_portal_until)
	if _stairs_beam != null:
		_stairs_beam.visible = open
	if _stairs_ring != null:
		_stairs_ring.visible = open
	if _stairs_light != null:
		_stairs_light.light_energy = 3.4 if open else 0.35


func _step_stairs_portal_fx(delta: float) -> void:
	if not Game.tower_stairs_open or _stairs_ring == null:
		return
	_stairs_spin += delta
	_stairs_ring.rotation.y = _stairs_spin * 1.15
	var pulse := 1.0 + sin(_stairs_spin * 3.2) * 0.06
	_stairs_ring.scale = Vector3(pulse, 1.0, pulse)
	if _stairs_beam != null:
		_stairs_beam.rotation.y = -_stairs_spin * 0.45


func _add_tower_collider(shape: Shape3D, at: Vector3, size: Vector3, parent: Node = null) -> void:
	if shape is BoxShape3D:
		(shape as BoxShape3D).size = size
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var host := parent if parent != null else self
	host.add_child(body)


## One stone piece, scaled from its own bounds. fit "height" or "width"
## sets that size in meters; "slab" fits the width and sinks the piece so its
## walking surface, under the raised rim, sits just above the ground.
func _place_tower_piece(code: String, at: Vector3, yaw_deg: float, size: float, fit: String, parent: Node = null) -> void:
	_try_place_tower_piece(code, at, yaw_deg, size, fit, parent, true, 1.0)


func _try_place_tower_piece(
	code: String,
	at: Vector3,
	yaw_deg: float,
	size: float,
	fit: String,
	parent: Node = null,
	cast_shadow: bool = true,
	y_scale_mult: float = 1.0
) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var scene: PackedScene = _tower_piece_scenes.get(code)
	if scene == null:
		var path := TOWER_PIECES + code + ".glb"
		if not ResourceLoader.exists(path):
			return false
		scene = load(path)
		if scene == null:
			return false
		_tower_piece_scenes[code] = scene
	var piece := scene.instantiate() as Node3D
	var box: AABB
	if _tower_piece_bounds.has(code):
		box = _tower_piece_bounds[code]
	else:
		box = _piece_bounds(piece, Transform3D.IDENTITY)
		_tower_piece_bounds[code] = box
	if box.size.y <= 0.0:
		piece.free()
		return false
	var span := box.size.y if fit == "height" else maxf(box.size.x, box.size.z)
	var grow := size / span
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees = Vector3(0.0, yaw_deg + float(TOWER_PIECE_TURN.get(code, 0.0)), 0.0)
	var sy := grow * maxf(0.15, y_scale_mult)
	piece.scale = Vector3(grow, sy, grow)
	var center := box.get_center()
	var floor_y := box.position.y * sy
	if fit == "slab":
		floor_y = (box.end.y - TOWER_SLAB_RIM * span) * sy - 0.03
	piece.position = Vector3(-center.x * grow, -floor_y, -center.z * grow)
	if not cast_shadow:
		_tune_castle_piece_meshes(piece, false, 0.25)
	holder.add_child(piece)
	var host := parent if parent != null else self
	host.add_child(holder)
	return true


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
func _build_banners(parent: Node = null) -> void:
	var host := parent if parent != null else self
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
		host.add_child(banner)


func _build_players_root() -> void:
	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)


func _build_projectiles_root() -> void:
	projectiles_root = Node3D.new()
	projectiles_root.name = "Projectiles"
	add_child(projectiles_root)


func _on_world_settings_changed(data: Dictionary = {}) -> void:
	# Game.settings_changed carries no payload; fall back to the live settings.
	if data.is_empty():
		data = Game.settings
	var sun := get_node_or_null("WorldSun") as DirectionalLight3D
	if sun != null:
		_apply_sun_shadow_quality(sun, data)


func _apply_sun_shadow_quality(sun: DirectionalLight3D, data: Dictionary = {}) -> void:
	if sun == null:
		return
	var cfg := data if not data.is_empty() else Game.settings
	var q := str(cfg.get("shadow_quality", "medium")).to_lower()
	match q:
		"low":
			sun.shadow_enabled = false
		"high":
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 85.0
			sun.directional_shadow_fade_start = 0.85
		_:
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 55.0
			sun.directional_shadow_fade_start = 0.85


## --- Unified MMORPG realm -----------------------------------------------------
## One process hosts the Castle Main Square, three tiered Hunting Zones and the
## War field. Every zone sits on its own Y band (ZoneRules.ZONES), so physics,
## mob aggro and rendering never bleed across zones.

var _mmorpg_built := false
var _mmorpg_root: Node3D
var _mmorpg_server_booted := false
var _world_env_res: Environment
var _world_sky_mat: ProceduralSkyMaterial
var _drop_nodes := {}

const ZONE_PALETTES := {
	"meadow": {
		"ground": Color(0.24, 0.44, 0.20), "wall": Color(0.46, 0.43, 0.38), "accent": Color(0.38, 0.92, 0.52),
		"sky_top": Color(0.35, 0.58, 0.92), "sky_horizon": Color(0.78, 0.88, 0.95), "ambient": 1.0,
	},
	"ruins": {
		"ground": Color(0.34, 0.29, 0.25), "wall": Color(0.30, 0.26, 0.24), "accent": Color(0.95, 0.62, 0.26),
		"sky_top": Color(0.42, 0.32, 0.30), "sky_horizon": Color(0.82, 0.56, 0.38), "ambient": 0.85,
	},
	"abyss": {
		"ground": Color(0.12, 0.09, 0.18), "wall": Color(0.10, 0.08, 0.14), "accent": Color(0.76, 0.34, 0.98),
		"sky_top": Color(0.06, 0.03, 0.14), "sky_horizon": Color(0.26, 0.10, 0.38), "ambient": 0.55,
	},
}


func _ensure_mmorpg_scenery() -> void:
	if _mmorpg_built:
		return
	_mmorpg_built = true
	_mmorpg_root = Node3D.new()
	_mmorpg_root.name = "MmorpgZones"
	add_child(_mmorpg_root)
	if _war_arena_root != null:
		_set_realm_active(_war_arena_root, false)
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, ZoneRules.zone_y(ZoneRules.ZONE_WAR) - 0.5, 0.0), Vector3(210.0, 1.0, 210.0), _mmorpg_root)
	if _war_castle_root == null:
		_war_castle_root = Node3D.new()
		_war_castle_root.name = "WarCastleBattlefield"
		_war_castle_root.position.y = ZoneRules.zone_y(ZoneRules.ZONE_WAR)
		_mmorpg_root.add_child(_war_castle_root)
		_build_war_castle(_war_castle_root, false)
	if ZoneRules.hunt_enabled:
		for zone_id in ZoneRules.HUNT_ZONES:
			_build_hunt_zone(str(zone_id))
	for portal in ZoneRules.PORTALS:
		var spec: Dictionary = portal
		if not ZoneRules.portal_active(spec):
			continue
		var from_zone := str(spec["from_zone"])
		if from_zone == ZoneRules.ZONE_CASTLE or from_zone == ZoneRules.ZONE_WAR:
			_build_portal_visual(_mmorpg_root, spec)
	var dedicated := Game.is_server and multiplayer.is_server() and DisplayServer.get_name() == "headless"
	if not dedicated and not Game.ground_drops_changed.is_connected(_sync_ground_drop_visuals):
		Game.ground_drops_changed.connect(_sync_ground_drop_visuals)
		_sync_ground_drop_visuals()


func _apply_mmorpg_realm() -> void:
	if _active_realm == "mmorpg":
		return
	_active_realm = "mmorpg"
	_ensure_mmorpg_scenery()
	_set_realm_active(_castle_root, true)
	if _war_arena_root != null:
		_set_realm_active(_war_arena_root, false)
	if _war_castle_root != null:
		_set_realm_active(_war_castle_root, true)
	_apply_zone_atmosphere(Game.my_zone_id)
	if Game.is_server and multiplayer.is_server():
		_clear_war_mobs()
		_sync_castle_npcs(true)
		_boot_mmorpg_server()


## Server: spawn every zone's quest givers and hunting-zone mobs once.
func _boot_mmorpg_server() -> void:
	if _mmorpg_server_booted or not (Game.is_server and multiplayer.is_server()):
		return
	_mmorpg_server_booted = true
	_spawn_zone_npcs(ZoneRules.ZONE_CASTLE)
	if ZoneRules.hunt_enabled:
		for zone_id in ZoneRules.HUNT_ZONES:
			_spawn_zone_npcs(str(zone_id))
			_spawn_hunt_mobs(str(zone_id))


func ensure_mmorpg_zone_server(_zone_id: String, _floor_n: int = 1) -> void:
	_ensure_mmorpg_scenery()
	_boot_mmorpg_server()


func enter_mmorpg_zone_client(zone_id: String, _floor_n: int = 1) -> void:
	_ensure_mmorpg_scenery()
	_dungeon_portal_cooldown = DungeonRules.PORTAL_COOLDOWN_SEC
	if not DungeonRules.is_dungeon_zone(zone_id):
		if _mmorpg_dungeon_visual_root != null and is_instance_valid(_mmorpg_dungeon_visual_root):
			_mmorpg_dungeon_visual_root.visible = false
	_apply_zone_atmosphere(zone_id)
	_refresh_tower_pawn_visibility()
	if Game.preview:
		_boot_mmorpg_preview()


## Solo preview with --mmorpg: the local pawn owns the zones, no network.
## Dev-only solo hub shortcuts: --level=N and --npc-quest=qid (force-accept).
func _apply_preview_dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			Game.my_level = clampi(int(a.substr(8)), 1, LevelRules.MAX_LEVEL)
			Game.tower_level = Game.my_level
			Game.my_learned_skills = SkillProgressionRules.sanitize_learned_skills(Game.my_learned_skills, Game.my_level)
			Game.progression_changed.emit()
		elif a.begins_with("--npc-quest="):
			var qid := a.substr(12)
			if QuestRules.NPC_CATALOG.has(qid):
				var st: Dictionary = QuestRules.sanitize_npc_state(Game.my_npc_quests)
				st[qid] = {"status": "active", "progress": 0, "completions": 0}
				Game.my_npc_quests = st
				Game.quests_changed.emit()
		elif a.begins_with("--start-zone=") and DungeonRules.is_dungeon_zone(a.substr(13)):
			var dz := a.substr(13)
			get_tree().create_timer(1.5).timeout.connect(func() -> void: Game.request_dungeon_travel(dz, 1, false))


func _boot_mmorpg_preview() -> void:
	if _mmorpg_server_booted:
		return
	_mmorpg_server_booted = true
	_spawn_zone_npcs(ZoneRules.ZONE_CASTLE)
	if ZoneRules.hunt_enabled:
		for zone_id in ZoneRules.HUNT_ZONES:
			_spawn_zone_npcs(str(zone_id))
			_spawn_hunt_mobs(str(zone_id))


func _apply_zone_atmosphere(zone_id: String) -> void:
	if _world_env_res == null or _world_sky_mat == null:
		return
	if DungeonRules.is_dungeon_zone(zone_id):
		return
	var theme := str(ZoneRules.zone_spec(zone_id).get("theme", "castle"))
	var pal: Dictionary = ZONE_PALETTES.get(theme, ZONE_PALETTES["meadow"])
	_world_sky_mat.sky_top_color = pal["sky_top"]
	_world_sky_mat.sky_horizon_color = pal["sky_horizon"]
	_world_sky_mat.ground_bottom_color = Color(0.32, 0.28, 0.18)
	_world_sky_mat.ground_horizon_color = (pal["sky_horizon"] as Color).darkened(0.35)
	_world_env_res.ambient_light_color = Color.WHITE
	_world_env_res.ambient_light_energy = float(pal["ambient"])
	_world_env_res.fog_enabled = false
	var sun := get_node_or_null("WorldSun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-48.0, 30.0, 0.0)
		sun.light_color = Color.WHITE
		sun.light_energy = 1.2


func _cached_zone_material(color: Color, glow: float, roughness: float) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(true), glow, roughness]
	if _zone_mat_cache.has(key):
		return _zone_mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	_zone_mat_cache[key] = mat
	return mat


func _zone_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, glow: float = 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = _cached_zone_material(color, glow, 0.9)
	parent.add_child(node)
	return node


func _zone_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, glow: float = 0.0, top_radius: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 10
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = _cached_zone_material(color, glow, 0.85)
	parent.add_child(node)
	return node


func _build_hunt_zone(zone_id: String) -> void:
	var spec := ZoneRules.zone_spec(zone_id)
	var y := float(spec["y"])
	var theme := str(spec["theme"])
	var pal: Dictionary = ZONE_PALETTES.get(theme, ZONE_PALETTES["meadow"])
	var ground_col: Color = pal["ground"]
	var wall_col: Color = pal["wall"]
	var accent: Color = pal["accent"]
	var root := Node3D.new()
	root.name = "Zone_" + zone_id
	_mmorpg_root.add_child(root)

	_zone_box(root, Vector3(0.0, y - 0.5, 0.0), Vector3(100.0, 1.0, 100.0), ground_col)
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, y - 0.5, 0.0), Vector3(100.0, 1.0, 100.0), root)
	for wall in [
		[Vector3(0.0, y + 3.0, -50.0), Vector3(100.0, 6.0, 2.0)],
		[Vector3(0.0, y + 3.0, 50.0), Vector3(100.0, 6.0, 2.0)],
		[Vector3(-50.0, y + 3.0, 0.0), Vector3(2.0, 6.0, 100.0)],
		[Vector3(50.0, y + 3.0, 0.0), Vector3(2.0, 6.0, 100.0)],
	]:
		_add_tower_collider(BoxShape3D.new(), wall[0], wall[1], root)
		_zone_box(root, wall[0], wall[1], wall_col)

	# Deterministic scenery ring so every client sees the same field.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(zone_id)
	for i in 34:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(34.0, 47.0)
		var px := clampf(cos(angle) * radius, -46.0, 46.0)
		var pz := clampf(sin(angle) * radius, -46.0, 40.0)
		if Vector2(px, pz - 36.0).length() < 14.0:
			continue
		var p := Vector3(px, y, pz)
		match theme:
			"meadow":
				var h := rng.randf_range(2.4, 4.2)
				_zone_cylinder(root, p + Vector3(0.0, h * 0.5, 0.0), 0.28, h, Color(0.38, 0.26, 0.16))
				var crown := rng.randf_range(1.5, 2.4)
				_zone_cylinder(root, p + Vector3(0.0, h + crown, 0.0), crown, crown * 2.0, Color(0.16, 0.42, 0.18), 0.0, 0.05)
			"ruins":
				var ch := rng.randf_range(1.2, 4.6)
				_zone_cylinder(root, p + Vector3(0.0, ch * 0.5, 0.0), 0.55, ch, Color(0.50, 0.46, 0.42))
				if rng.randf() < 0.5:
					_zone_box(root, p + Vector3(rng.randf_range(-1.2, 1.2), 0.25, rng.randf_range(-1.2, 1.2)), Vector3(0.9, 0.5, 0.7), Color(0.40, 0.36, 0.33))
			_:
				var sh := rng.randf_range(2.0, 6.0)
				_zone_cylinder(root, p + Vector3(0.0, sh * 0.5, 0.0), 0.8, sh, Color(0.08, 0.06, 0.12), 0.0, 0.0)
				var crystal := _zone_cylinder(root, p + Vector3(1.0, 0.7, 0.6), 0.35, 1.4, accent, 3.0, 0.0)
				crystal.rotation_degrees = Vector3(0.0, rng.randf() * 90.0, 12.0)

	# Safe camp: glowing ring, four braziers, and the way home.
	var camp := Vector3(0.0, y, 36.0)
	root.add_child(_make_zone_ring(camp, ZoneRules.SAFE_CAMP_RADIUS, accent))
	for corner in [Vector2(-7.0, 30.0), Vector2(7.0, 30.0), Vector2(-7.0, 42.0), Vector2(7.0, 42.0)]:
		_zone_cylinder(root, Vector3(corner.x, y + 0.6, corner.y), 0.35, 1.2, Color(0.22, 0.20, 0.20))
		_zone_cylinder(root, Vector3(corner.x, y + 1.35, corner.y), 0.22, 0.3, accent, 3.5)
		var flame := OmniLight3D.new()
		flame.position = Vector3(corner.x, y + 2.0, corner.y)
		flame.light_color = accent
		flame.light_energy = 1.6
		flame.omni_range = 11.0
		root.add_child(flame)
	for portal in ZoneRules.portals_in_zone(zone_id):
		_build_portal_visual(root, portal)
	var zone_label := Label3D.new()
	zone_label.text = str(spec["name"])
	zone_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zone_label.font_size = 64
	zone_label.pixel_size = 0.012
	zone_label.modulate = accent
	zone_label.outline_size = 14
	zone_label.position = Vector3(0.0, y + 9.0, 44.0)
	root.add_child(zone_label)


func _make_zone_ring(center: Vector3, radius: float, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SafeCampRing"
	root.position = Vector3(center.x, center.y + 0.06, center.z)
	var edge := TorusMesh.new()
	edge.inner_radius = radius - 0.12
	edge.outer_radius = radius
	edge.rings = 48
	edge.ring_segments = 6
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color(color, 0.9)
	edge_mat.emission_enabled = true
	edge_mat.emission = color
	edge_mat.emission_energy_multiplier = 2.2
	edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var edge_node := MeshInstance3D.new()
	edge_node.mesh = edge
	edge_node.material_override = edge_mat
	edge_node.scale = Vector3(1.0, 0.06, 1.0)
	root.add_child(edge_node)
	return root


func _build_portal_visual(parent: Node3D, spec: Dictionary) -> void:
	var pos: Vector3 = spec["pos"]
	var col: Color = spec["color"]
	var root := Node3D.new()
	root.name = str(spec["id"])
	root.position = pos
	parent.add_child(root)
	var stone := Color(0.30, 0.30, 0.34)
	_zone_box(root, Vector3(-1.7, 2.1, 0.0), Vector3(0.6, 4.2, 0.6), stone)
	_zone_box(root, Vector3(1.7, 2.1, 0.0), Vector3(0.6, 4.2, 0.6), stone)
	_zone_box(root, Vector3(0.0, 4.5, 0.0), Vector3(4.4, 0.6, 0.8), stone)
	var disc := QuadMesh.new()
	disc.size = Vector2(2.8, 4.0)
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(col, 0.42)
	disc_mat.emission_enabled = true
	disc_mat.emission = col
	disc_mat.emission_energy_multiplier = 2.0
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var disc_node := MeshInstance3D.new()
	disc_node.mesh = disc
	disc_node.material_override = disc_mat
	disc_node.position = Vector3(0.0, 2.1, 0.0)
	root.add_child(disc_node)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 2.2, 1.0)
	glow.light_color = col
	glow.light_energy = 2.0
	glow.omni_range = 9.0
	root.add_child(glow)
	var label := Label3D.new()
	label.text = str(spec["label"])
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.009
	label.modulate = col
	label.outline_size = 12
	label.position = Vector3(0.0, 5.6, 0.0)
	root.add_child(label)


## Server/preview: quest-giver and outpost NPC pawns for one zone.
func _spawn_zone_npcs(zone_id: String) -> void:
	if players_root == null:
		return
	var server := Game.is_server and multiplayer.is_server()
	for npc in ZoneRules.npcs_in_zone(zone_id):
		var spec: Dictionary = npc
		var nid := int(spec["id"])
		if players_root.has_node(str(nid)):
			continue
		var body := PLAYER_SCENE.instantiate()
		body.name = str(nid)
		var info := {
			"name": str(spec["name"]),
			"faction": "npc",
			"class": str(spec["class"]),
			"no_weapon": true,
			"npc_role": str(spec["role"]),
			"npc_key": str(spec["code"]),
			"npc_title": str(spec.get("title", "")),
			"mesh_path": str(spec.get("mesh_path", "")),
			"zone_id": zone_id,
		}
		body.custom_info = info
		var npos: Vector3 = spec["pos"]
		var nlook: Vector3 = spec.get("look_at", Vector3.ZERO)
		body.position = npos
		body.rotation.y = atan2(nlook.x - npos.x, nlook.z - npos.z) - PI * 0.5
		if server:
			Game.register_npc(nid, str(spec["name"]), "npc", str(spec["class"]), info)
			players_root.add_child(body, true)
			Game.broadcast_spawn_pawn(body.build_spawn_spec())
		else:
			players_root.add_child(body)


## Server/preview: the mob camps and the field boss of one hunting zone.
func _spawn_hunt_mobs(zone_id: String) -> void:
	if players_root == null:
		return
	var server := Game.is_server and multiplayer.is_server()
	var zone_index := ZoneRules.zone_index_for_hunt(zone_id)
	if zone_index < 0:
		return
	var spawns: Array = ZoneRules.HUNT_SPAWNS.get(zone_id, [])
	for i in spawns.size():
		var sp: Dictionary = spawns[i]
		var mid := ZoneRules.hunt_mob_id(zone_index, i)
		if players_root.has_node(str(mid)):
			continue
		var code := str(sp["code"])
		var class_code := str(sp["class"])
		var shown := Locale.line(Game.lang, "mob_" + code)
		if shown.is_empty():
			shown = code.capitalize().replace("_", " ")
		var post: Vector3 = sp["pos"]
		var info := {
			"name": shown,
			"faction": MobData.FACTION,
			"class": class_code,
			"creature": code,
			"mesh": TowerData.creature_mesh(code),
			"boss": bool(sp["boss"]),
			"hunt_mob": true,
			"level": int(sp["level"]),
			"hp": int(sp["hp"]),
			"strike": int(sp["strike"]),
			"respawn": float(sp["respawn"]),
			"zone_id": zone_id,
		}
		var body := PLAYER_SCENE.instantiate()
		body.name = str(mid)
		body.custom_info = info
		body.is_mob = true
		body.spawn_override = post
		body.has_spawn_override = true
		body.position = post
		if server:
			Game.register_npc(mid, shown, MobData.FACTION, class_code, info)
			players_root.add_child(body, true)
			Game.broadcast_spawn_pawn(body.build_spawn_spec())
		else:
			players_root.add_child(body)


## Client: mirror Game.c_ground_drops as glowing loot pickups on the floor.
func _sync_ground_drop_visuals() -> void:
	var live := Game.c_ground_drops
	for did in _drop_nodes.keys():
		if not live.has(did):
			var gone: Node = _drop_nodes[did]
			if is_instance_valid(gone):
				gone.queue_free()
			_drop_nodes.erase(did)
	for did in live.keys():
		if _drop_nodes.has(did):
			continue
		var drop: Dictionary = live[did]
		var rarity := str(drop.get("rarity", "common"))
		var is_quest := rarity == "quest"
		var col := ItemRules.rarity_color(rarity)
		var node := Node3D.new()
		node.name = "Drop_%d" % int(did)
		node.position = (drop["pos"] as Vector3) + Vector3(0.0, 0.45, 0.0)
		var gem_sz := 0.46 if is_quest else 0.38
		var gem := _zone_box(node, Vector3.ZERO, Vector3(gem_sz, gem_sz, gem_sz), col, 4.2 if is_quest else 3.0)
		gem.name = "Gem"
		gem.rotation_degrees = Vector3(35.0, 0.0, 35.0)
		var beam_h := 3.8 if is_quest else 2.6
		var beam := _zone_cylinder(node, Vector3(0.0, beam_h * 0.5, 0.0), 0.08 if is_quest else 0.05, beam_h, Color(col, 0.65), 2.8 if is_quest else 2.0)
		(beam.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		(beam.material_override as StandardMaterial3D).albedo_color = Color(col, 0.55 if is_quest else 0.45)
		var glow := OmniLight3D.new()
		glow.light_color = col
		glow.light_energy = 2.0 if is_quest else 1.2
		glow.omni_range = 6.5 if is_quest else 5.0
		node.add_child(glow)
		if is_quest:
			var qtag := Label3D.new()
			var qmats: Dictionary = (drop.get("loot", {}) as Dictionary).get("materials", {})
			var qlabel := "Item de Missão"
			for mid in qmats.keys():
				qlabel = "★ " + ItemRules.material_name(str(mid))
				break
			qtag.text = qlabel
			qtag.font_size = 38
			qtag.pixel_size = 0.0085
			qtag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			qtag.modulate = Color(1.0, 0.92, 0.38)
			qtag.outline_size = 10
			qtag.outline_modulate = Color(0.04, 0.05, 0.09, 0.95)
			qtag.position = Vector3(0.0, 1.35, 0.0)
			node.add_child(qtag)
		add_child(node)
		_drop_nodes[did] = node


func _spin_ground_drops(delta: float) -> void:
	if _drop_nodes.is_empty():
		return
	for did in _drop_nodes.keys():
		var node: Node = _drop_nodes[did]
		if is_instance_valid(node):
			var gem := node.get_node_or_null("Gem") as Node3D
			if gem != null:
				gem.rotate_y(delta * 2.4)


## --- Castle Main Square 7 Walk-In Dungeon Portals & PvP Warstone ------------

func _build_castle_dungeon_portals(root: Node3D) -> void:
	if root == null or DisplayServer.get_name() == "headless":
		# Still add the Warstone obelisk collider on headless server for parity.
		if root != null:
			var ws_col_h := CylinderShape3D.new()
			ws_col_h.radius = 0.95
			ws_col_h.height = 3.6
			_add_tower_collider(ws_col_h, DungeonRules.WARSTONE_POS + Vector3(0.0, 1.8, 0.0), Vector3.ZERO, root)
		return
	_castle_dungeon_portals.clear()
	var portals_root := Node3D.new()
	portals_root.name = "CastleDungeonPortals"
	root.add_child(portals_root)

	var has_gate_glb := ResourceLoader.exists(CASTLE_PIECES + "castle_dungeon_portal.glb")
	for entry in DungeonRules.castle_portals():
		var did := str(entry["dungeon_id"])
		var ppos: Vector3 = entry["pos"]
		var pyaw := float(entry["yaw"])
		var spec := DungeonRules.dungeon_spec(did)
		var accent: Color = spec.get("color", Color(0.55, 0.72, 1.0))

		var gate := Node3D.new()
		gate.name = "Portal_" + did
		gate.position = ppos
		gate.rotation_degrees.y = pyaw
		portals_root.add_child(gate)

		if has_gate_glb:
			_place_castle_piece("castle_dungeon_portal", Vector3.ZERO, 90.0, 5.2, "height", gate, false, 0.35)
		else:
			var stone := Color(0.24, 0.25, 0.30)
			_zone_box(gate, Vector3(-1.55, 2.2, 0.0), Vector3(0.65, 4.4, 0.75), stone)
			_zone_box(gate, Vector3(1.55, 2.2, 0.0), Vector3(0.65, 4.4, 0.75), stone)
			_zone_box(gate, Vector3(0.0, 4.55, 0.0), Vector3(4.0, 0.7, 0.9), stone)

		var vortex := QuadMesh.new()
		vortex.size = Vector2(1.78, 3.25)
		var vmat := StandardMaterial3D.new()
		vmat.albedo_color = Color(accent.r, accent.g, accent.b, 0.44)
		vmat.emission_enabled = true
		vmat.emission = accent
		vmat.emission_energy_multiplier = 2.1
		vmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var vmesh := MeshInstance3D.new()
		vmesh.mesh = vortex
		vmesh.material_override = vmat
		vmesh.position = Vector3(0.0, 2.0, 0.0)
		gate.add_child(vmesh)

		var ring := TorusMesh.new()
		ring.inner_radius = DungeonRules.WALK_PORTAL_RADIUS - 0.14
		ring.outer_radius = DungeonRules.WALK_PORTAL_RADIUS
		ring.rings = 32
		ring.ring_segments = 6
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(accent.r, accent.g, accent.b, 0.85)
		rmat.emission_enabled = true
		rmat.emission = accent
		rmat.emission_energy_multiplier = 1.9
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var rmesh := MeshInstance3D.new()
		rmesh.mesh = ring
		rmesh.material_override = rmat
		rmesh.position = Vector3(0.0, 0.06, 0.0)
		rmesh.scale = Vector3(1.0, 0.08, 1.0)
		gate.add_child(rmesh)

		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 2.4, 0.9)
		light.light_color = accent
		light.light_energy = 1.75
		light.omni_range = 8.5
		gate.add_child(light)

		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 44
		lbl.pixel_size = 0.0085
		lbl.outline_size = 12
		lbl.position = Vector3(0.0, 5.75, 0.0)
		gate.add_child(lbl)

		# Biome-framed portal alcove props flanking the gate (clear of the 2.15m walkway).
		_dress_castle_portal_alcove(gate, str(spec.get("env_kit", "obsidian_spire")))

		_castle_dungeon_portals.append({
			"dungeon_id": did,
			"accent": accent,
			"vortex_mat": vmat,
			"ring_mat": rmat,
			"light": light,
			"label": lbl,
		})

	# Central PvP Warstone Obelisk (toggles PvE 1x XP / PvP 2x XP portal mode).
	var ws_root := Node3D.new()
	ws_root.name = "CastlePvpWarstone"
	ws_root.position = DungeonRules.WARSTONE_POS
	portals_root.add_child(ws_root)

	var ws_col := CylinderShape3D.new()
	ws_col.radius = 0.95
	ws_col.height = 3.6
	_add_tower_collider(ws_col, DungeonRules.WARSTONE_POS + Vector3(0.0, 1.8, 0.0), Vector3.ZERO, root)

	if ResourceLoader.exists(CASTLE_PIECES + "castle_pvp_warstone.glb"):
		_place_castle_piece("castle_pvp_warstone", Vector3.ZERO, 0.0, 3.8, "height", ws_root, false, 0.35)
	else:
		_zone_cylinder(ws_root, Vector3(0.0, 1.6, 0.0), 0.55, 3.2, Color(0.24, 0.22, 0.28), 0.0, 0.25)

	var ws_ring := TorusMesh.new()
	ws_ring.inner_radius = DungeonRules.WARSTONE_REACH - 0.14
	ws_ring.outer_radius = DungeonRules.WARSTONE_REACH
	ws_ring.rings = 36
	ws_ring.ring_segments = 6
	_warstone_ring_mat = StandardMaterial3D.new()
	_warstone_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warstone_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warstone_ring_mat.emission_enabled = true
	_warstone_ring_mat.emission_energy_multiplier = 2.0
	var ws_ring_mesh := MeshInstance3D.new()
	ws_ring_mesh.mesh = ws_ring
	ws_ring_mesh.material_override = _warstone_ring_mat
	ws_ring_mesh.position = Vector3(0.0, 0.06, 0.0)
	ws_ring_mesh.scale = Vector3(1.0, 0.08, 1.0)
	ws_root.add_child(ws_ring_mesh)

	var ws_outer := TorusMesh.new()
	ws_outer.inner_radius = DungeonRules.WARSTONE_REACH + 0.36
	ws_outer.outer_radius = DungeonRules.WARSTONE_REACH + 0.44
	ws_outer.rings = 40
	ws_outer.ring_segments = 6
	_warstone_outer_ring_mat = StandardMaterial3D.new()
	_warstone_outer_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warstone_outer_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warstone_outer_ring_mat.emission_enabled = true
	_warstone_outer_ring_mat.emission_energy_multiplier = 1.6
	var ws_outer_mesh := MeshInstance3D.new()
	ws_outer_mesh.mesh = ws_outer
	ws_outer_mesh.material_override = _warstone_outer_ring_mat
	ws_outer_mesh.position = Vector3(0.0, 0.08, 0.0)
	ws_outer_mesh.scale = Vector3(1.0, 0.06, 1.0)
	ws_root.add_child(ws_outer_mesh)

	var crown_mesh := PrismMesh.new()
	crown_mesh.size = Vector3(0.75, 1.15, 0.75)
	_warstone_crown_mat = StandardMaterial3D.new()
	_warstone_crown_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warstone_crown_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warstone_crown_mat.emission_enabled = true
	_warstone_crown_mat.emission_energy_multiplier = 2.4
	_warstone_crown = MeshInstance3D.new()
	_warstone_crown.mesh = crown_mesh
	_warstone_crown.material_override = _warstone_crown_mat
	_warstone_crown.position = Vector3(0.0, 4.15, 0.0)
	ws_root.add_child(_warstone_crown)

	_warstone_light = OmniLight3D.new()
	_warstone_light.position = Vector3(0.0, 3.2, 0.0)
	_warstone_light.light_energy = 2.4
	_warstone_light.omni_range = 11.5
	ws_root.add_child(_warstone_light)

	_warstone_label = Label3D.new()
	_warstone_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warstone_label.font_size = 46
	_warstone_label.pixel_size = 0.0085
	_warstone_label.outline_size = 12
	_warstone_label.position = Vector3(0.0, 5.15, 0.0)
	ws_root.add_child(_warstone_label)

	_refresh_castle_portal_mode_visuals(Game.my_dungeon_pvp)


func _dress_castle_portal_alcove(gate: Node3D, kit_id: String) -> void:
	match kit_id:
		"lower_mines":
			_try_place_tower_piece("lower_mines/mine_lantern_post", Vector3(-2.35, 0.0, 0.55), 18.0, 2.35, "height", gate, false)
			_try_place_tower_piece("lower_mines/mine_lantern_post", Vector3(2.35, 0.0, 0.55), -18.0, 2.35, "height", gate, false)
			_try_place_tower_piece("lower_mines/mine_rubble", Vector3(-2.65, 0.0, -0.55), 25.0, 1.85, "width", gate, false)
			_try_place_tower_piece("lower_mines/mine_rubble", Vector3(2.65, 0.0, -0.55), -35.0, 1.85, "width", gate, false)
		"elven_ward":
			_try_place_tower_piece("elven_ward/ward_lantern", Vector3(-2.35, 0.0, 0.55), 0.0, 2.45, "height", gate, false)
			_try_place_tower_piece("elven_ward/ward_lantern", Vector3(2.35, 0.0, 0.55), 0.0, 2.45, "height", gate, false)
			_try_place_tower_piece("elven_ward/ward_pillar", Vector3(-2.70, 0.0, -0.55), 12.0, 4.2, "height", gate, false)
			_try_place_tower_piece("elven_ward/ward_pillar", Vector3(2.70, 0.0, -0.55), -12.0, 4.2, "height", gate, false)
		"construct_forges":
			_try_place_tower_piece("construct_forges/forge_brazier", Vector3(-2.35, 0.0, 0.55), 0.0, 1.85, "height", gate, false)
			_try_place_tower_piece("construct_forges/forge_brazier", Vector3(2.35, 0.0, 0.55), 0.0, 1.85, "height", gate, false)
			_try_place_tower_piece("construct_forges/forge_pillar", Vector3(-2.70, 0.0, -0.55), 0.0, 4.3, "height", gate, false)
			_try_place_tower_piece("construct_forges/forge_pillar", Vector3(2.70, 0.0, -0.55), 0.0, 4.3, "height", gate, false)
		"underdark_breach":
			_try_place_tower_piece("underdark_breach/breach_lantern_spore", Vector3(-2.35, 0.0, 0.55), 0.0, 2.25, "height", gate, false)
			_try_place_tower_piece("underdark_breach/breach_lantern_spore", Vector3(2.35, 0.0, 0.55), 180.0, 2.25, "height", gate, false)
			_try_place_tower_piece("underdark_breach/breach_crystal_pillar", Vector3(-2.70, 0.0, -0.55), 20.0, 4.2, "height", gate, false)
			_try_place_tower_piece("underdark_breach/breach_crystal_pillar", Vector3(2.70, 0.0, -0.55), -20.0, 4.2, "height", gate, false)
		"scroll_vaults":
			_try_place_tower_piece("scroll_vaults/vault_brazier", Vector3(-2.35, 0.0, 0.55), 0.0, 1.9, "height", gate, false)
			_try_place_tower_piece("scroll_vaults/vault_brazier", Vector3(2.35, 0.0, 0.55), 0.0, 1.9, "height", gate, false)
			_try_place_tower_piece("scroll_vaults/vault_bookshelf", Vector3(-2.70, 0.0, -0.55), 24.0, 3.6, "height", gate, false)
			_try_place_tower_piece("scroll_vaults/vault_bookshelf", Vector3(2.70, 0.0, -0.55), -24.0, 3.6, "height", gate, false)
		"mythallar_sanctum":
			_try_place_tower_piece("mythallar_sanctum/sanctum_brazier", Vector3(-2.35, 0.0, 0.55), 0.0, 2.1, "height", gate, false)
			_try_place_tower_piece("mythallar_sanctum/sanctum_brazier", Vector3(2.35, 0.0, 0.55), 0.0, 2.1, "height", gate, false)
			_try_place_tower_piece("mythallar_sanctum/sanctum_crystal_pillar", Vector3(-2.70, 0.0, -0.55), 0.0, 4.4, "height", gate, false)
			_try_place_tower_piece("mythallar_sanctum/sanctum_crystal_pillar", Vector3(2.70, 0.0, -0.55), 0.0, 4.4, "height", gate, false)
		_:
			_try_place_tower_piece("tower_env_brazier", Vector3(-2.35, 0.0, 0.55), 0.0, 1.85, "height", gate, false)
			_try_place_tower_piece("tower_env_brazier", Vector3(2.35, 0.0, 0.55), 0.0, 1.85, "height", gate, false)
			_try_place_tower_piece("tower_env_pillar", Vector3(-2.70, 0.0, -0.55), 0.0, 4.5, "height", gate, false)
			_try_place_tower_piece("tower_env_pillar", Vector3(2.70, 0.0, -0.55), 0.0, 4.5, "height", gate, false)


func _refresh_castle_portal_mode_visuals(pvp: bool = false) -> void:
	var mode_pvp := pvp or Game.my_dungeon_pvp
	var crimson := Color(1.0, 0.24, 0.20)
	var pve_teal := Color(0.38, 0.88, 1.0)
	var mode_lbl := Locale.line(Game.lang, "dungeon_pvp_mode" if mode_pvp else "dungeon_pve_mode")
	for item in _castle_dungeon_portals:
		var d: Dictionary = item
		var did := str(d["dungeon_id"])
		var base_col: Color = d["accent"]
		var col := base_col.lerp(crimson, 0.58) if mode_pvp else base_col
		var vmat := d["vortex_mat"] as StandardMaterial3D
		if vmat != null:
			vmat.albedo_color = Color(col.r, col.g, col.b, 0.52 if mode_pvp else 0.42)
			vmat.emission = col
		var rmat := d["ring_mat"] as StandardMaterial3D
		if rmat != null:
			rmat.albedo_color = Color(col.r, col.g, col.b, 0.90)
			rmat.emission = col
		var light := d["light"] as OmniLight3D
		if light != null and is_instance_valid(light):
			light.light_color = col
			light.light_energy = 2.15 if mode_pvp else 1.75
		var lbl := d["label"] as Label3D
		if lbl != null and is_instance_valid(lbl):
			var spec := DungeonRules.dungeon_spec(did)
			var dname := Locale.line(Game.lang, str(spec.get("name_key", "")))
			if dname.is_empty():
				dname = str(spec.get("name", did))
			lbl.text = "%s\n%s · %s" % [dname, DungeonRules.rec_level_label(did), mode_lbl]
			lbl.modulate = crimson.lightened(0.25) if mode_pvp else base_col.lightened(0.35)
	if _warstone_ring_mat != null:
		var wcol := crimson if mode_pvp else pve_teal
		_warstone_ring_mat.albedo_color = Color(wcol.r, wcol.g, wcol.b, 0.90)
		_warstone_ring_mat.emission = wcol
	if _warstone_outer_ring_mat != null:
		var ocol := Color(1.0, 0.45, 0.25) if mode_pvp else Color(0.45, 0.95, 1.0)
		_warstone_outer_ring_mat.albedo_color = Color(ocol.r, ocol.g, ocol.b, 0.52)
		_warstone_outer_ring_mat.emission = ocol
	if _warstone_crown_mat != null:
		var ccol := crimson.lightened(0.18) if mode_pvp else pve_teal.lightened(0.18)
		_warstone_crown_mat.albedo_color = Color(ccol.r, ccol.g, ccol.b, 0.88)
		_warstone_crown_mat.emission = ccol
	if _warstone_light != null and is_instance_valid(_warstone_light):
		_warstone_light.light_color = crimson if mode_pvp else pve_teal
		_warstone_light.light_energy = 2.8 if mode_pvp else 2.2
	if _warstone_label != null and is_instance_valid(_warstone_label):
		_warstone_label.text = "%s\n[E] %s" % [mode_lbl, Locale.line(Game.lang, "dungeon_warstone_prompt")]
		_warstone_label.modulate = crimson.lightened(0.25) if mode_pvp else pve_teal.lightened(0.2)


func _step_dungeon_walk_portals(delta: float) -> void:
	if _warstone_crown != null and is_instance_valid(_warstone_crown):
		_warstone_spin += delta
		_warstone_crown.rotation.y = _warstone_spin * 1.15
		_warstone_crown.position.y = 4.15 + sin(_warstone_spin * 2.4) * 0.16
	if _dungeon_portal_cooldown > 0.0:
		_dungeon_portal_cooldown = maxf(0.0, _dungeon_portal_cooldown - delta)
		return
	if Game.tower or (Game.is_server and not Game.preview):
		return
	if not (Game.is_mmorpg_active() or (Game.preview and Game.castle_preview)):
		return
	if Game.ui_modal_open:
		return
	var me := _local_tower_pawn()
	if me == null or not me.alive:
		return
	if Game.my_zone_id == ZoneRules.ZONE_CASTLE:
		var hit_portal := DungeonRules.nearest_castle_portal(me.position)
		if not hit_portal.is_empty():
			_dungeon_portal_cooldown = DungeonRules.PORTAL_COOLDOWN_SEC
			AudioDirector.play_ui("ui_confirm")
			Game.request_dungeon_travel(str(hit_portal["dungeon_id"]), 1, Game.my_dungeon_pvp)
		return
	if DungeonRules.is_dungeon_zone(Game.my_zone_id):
		refresh_mmorpg_dungeon_portal_visual()
		# Entrance Return Portal back to Castle Square (always open).
		var ret := DungeonRules.RETURN_PORTAL_LOCAL
		if Vector2(me.position.x - ret.x, me.position.z - ret.z).length() <= DungeonRules.RETURN_PORTAL_RADIUS:
			_dungeon_portal_cooldown = DungeonRules.PORTAL_COOLDOWN_SEC
			AudioDirector.play_ui("ui_confirm")
			Game.request_zone_travel(ZoneRules.ZONE_CASTLE)
			return
		# West Stairs / Floor 5 Golden Return Portal (opens after floor boss dies).
		if Game.my_dungeon_portal_until > 0.0 and Game.clock() < Game.my_dungeon_portal_until:
			var st := TowerFloors.STAIRS_POS
			if Vector2(me.position.x - st.x, me.position.z - st.z).length() <= TowerFloors.STAIRS_REACH:
				_dungeon_portal_cooldown = DungeonRules.PORTAL_COOLDOWN_SEC
				AudioDirector.play_ui("ui_confirm")
				if Game.my_dungeon_floor < DungeonRules.FLOORS_PER_DUNGEON:
					Game.request_dungeon_travel(Game.my_zone_id, Game.my_dungeon_floor + 1, Game.my_dungeon_pvp)
				else:
					Game.request_zone_travel(ZoneRules.ZONE_CASTLE)


## --- Unified MMORPG 7-Dungeon Server & Client Arena Lifecycle ---------------

func _ensure_mmorpg_dungeon_physics(dungeon_id: String, pvp: bool, local_floor: int) -> void:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	var bkey := DungeonRules.band_key(did, pvp, fl)
	if _mmorpg_dungeon_physics.has(bkey):
		return
	var root := Node3D.new()
	root.name = "DungeonPhysics_" + bkey
	root.position = Vector3(0.0, DungeonRules.band_y(did, pvp, fl), 0.0)
	add_child(root)
	_mmorpg_dungeon_physics[bkey] = root
	_add_tower_collider(BoxShape3D.new(), Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0), root)
	for pspec in TOWER_PERIMETER:
		_add_tower_collider(BoxShape3D.new(), pspec[0], pspec[1], root)
	var fspec := TowerFloors.spec_for_dungeon(did, fl)
	for obs in fspec["obstacles"]:
		var d: Dictionary = obs
		if str(d.get("shape", "cylinder")) == "box":
			_add_tower_collider(BoxShape3D.new(), d["pos"], d["size"], root)
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = float(d.get("radius", 1.25))
			cyl.height = float(d.get("height", 3.0))
			_add_tower_collider(cyl, d["pos"], Vector3.ZERO, root)


func ensure_mmorpg_dungeon_floor(dungeon_id: String, local_floor: int, pvp: bool) -> void:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	_ensure_mmorpg_dungeon_physics(did, pvp, fl)
	if players_root == null:
		return
	var bkey := DungeonRules.band_key(did, pvp, fl)
	var y_off := Vector3(0.0, DungeonRules.band_y(did, pvp, fl), 0.0)
	var server := Game.is_server and multiplayer.is_server()
	# Per-floor Safe Zone Alquimista NPC.
	var alq_id := DungeonRules.alquimista_id(did, pvp, fl)
	if players_root.get_node_or_null(str(alq_id)) == null:
		var alq := PLAYER_SCENE.instantiate()
		alq.name = str(alq_id)
		var alq_name := Locale.line(Game.lang, "npc_alquimista")
		if alq_name.is_empty():
			alq_name = "Alquimista"
		var alq_info := {
			"name": alq_name,
			"faction": "npc",
			"class": "white_mage",
			"no_weapon": true,
			"npc_role": "shop",
			"npc_key": "alquimista",
			"zone_id": did,
			"tower_floor": fl,
			"dungeon_pvp": pvp,
			"dungeon_band": bkey,
		}
		alq.custom_info = alq_info
		alq.position = TowerFloors.ALQUIMISTA_POS + y_off
		alq.rotation.y = atan2(-TowerFloors.ALQUIMISTA_POS.x, -TowerFloors.ALQUIMISTA_POS.z)
		if server:
			Game.register_npc(alq_id, alq_name, "npc", "white_mage", alq_info)
			players_root.add_child(alq, true)
			Game.broadcast_spawn_pawn(alq.build_spawn_spec())
		else:
			players_root.add_child(alq)

	if bool(_mmorpg_dungeon_spawned.get(bkey, false)):
		return
	_mmorpg_dungeon_spawned[bkey] = true
	var fspec := TowerFloors.spec_for_dungeon(did, fl)
	var eff := DungeonRules.effective_floor(did, fl)
	var enemies: Array = fspec["enemies"]
	for idx in enemies.size():
		var e: Dictionary = enemies[idx]
		var mid := DungeonRules.mob_id(did, pvp, fl, idx)
		if players_root.get_node_or_null(str(mid)) != null:
			continue
		var code := str(e.get("creature", "mine_goblin"))
		var class_code := str(e.get("class", DungeonRules.creature_class(code)))
		var shown := Locale.line(Game.lang, "mob_" + code)
		if shown.is_empty():
			shown = code.capitalize().replace("_", " ")
		var post: Vector3 = (e["pos"] as Vector3) + y_off
		var is_boss := bool(e.get("boss", false))
		var minfo := {
			"name": shown,
			"faction": MobData.FACTION,
			"class": class_code,
			"creature": code,
			"mesh": TowerData.creature_mesh(code),
			"boss": is_boss,
			"dungeon_mob": true,
			"zone_id": did,
			"floor": fl,
			"tower_floor": fl,
			"eff_floor": eff,
			"level": eff,
			"party_size": 1,
			"dungeon_pvp": pvp,
			"dungeon_band": bkey,
		}
		var body := PLAYER_SCENE.instantiate()
		body.name = str(mid)
		body.custom_info = minfo
		body.is_mob = true
		body.spawn_override = post
		body.has_spawn_override = true
		body.position = post
		if server:
			Game.register_npc(mid, shown, MobData.FACTION, class_code, minfo)
			players_root.add_child(body, true)
			Game.broadcast_spawn_pawn(body.build_spawn_spec())
		else:
			players_root.add_child(body)


func enter_mmorpg_dungeon_client(dungeon_id: String, local_floor: int, pvp: bool) -> void:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	_ensure_mmorpg_scenery()
	_ensure_mmorpg_dungeon_physics(did, pvp, fl)
	_dungeon_portal_cooldown = DungeonRules.PORTAL_COOLDOWN_SEC
	var bkey := DungeonRules.band_key(did, pvp, fl)
	var fspec := TowerFloors.spec_for_dungeon(did, fl)
	_tower_obstacles = (fspec["obstacles"] as Array).duplicate(true)
	if DisplayServer.get_name() != "headless":
		_rebuild_mmorpg_dungeon_visual(did, fl, pvp, bkey, fspec)
		_apply_mmorpg_dungeon_atmosphere(fspec)
	_refresh_tower_pawn_visibility()


func _rebuild_mmorpg_dungeon_visual(did: String, fl: int, pvp: bool, bkey: String, fspec: Dictionary) -> void:
	if _mmorpg_dungeon_visual_root != null and is_instance_valid(_mmorpg_dungeon_visual_root) and _mmorpg_dungeon_visual_key == bkey:
		_mmorpg_dungeon_visual_root.visible = true
		refresh_mmorpg_dungeon_portal_visual()
		return
	if _mmorpg_dungeon_visual_root != null and is_instance_valid(_mmorpg_dungeon_visual_root):
		_mmorpg_dungeon_visual_root.queue_free()
		_mmorpg_dungeon_visual_root = null
		_mmorpg_dungeon_stairs_root = null
	_mmorpg_dungeon_visual_key = bkey
	var root := Node3D.new()
	root.name = "MmorpgDungeonVisual_" + bkey
	root.position = Vector3(0.0, DungeonRules.band_y(did, pvp, fl), 0.0)
	add_child(root)
	_mmorpg_dungeon_visual_root = root

	var kit_id := str(fspec.get("env_kit", "obsidian_spire"))
	var kit: Dictionary = BIOME_ENV_KITS.get(kit_id, BIOME_ENV_KITS["obsidian_spire"])
	var theme: Dictionary = fspec["theme"]
	var prof: Dictionary = fspec.get("biome_profile", TowerFloors.biome_profile(did))
	var is_outdoor := bool(fspec.get("is_outdoor", TowerFloors.is_outdoor_horizon(did, fl)))

	var ground_mat := StandardMaterial3D.new()
	var g_albedo := str(kit.get("albedo", TOWER_GROUND_ALBEDO))
	var g_normal := str(kit.get("normal", TOWER_GROUND_NORMAL))
	var g_rough := str(kit.get("roughness", TOWER_GROUND_ROUGHNESS))
	var uv_s := float(kit.get("uv_scale", 0.18))
	if not ResourceLoader.exists(g_albedo):
		g_albedo = TOWER_GROUND_ALBEDO
		g_normal = TOWER_GROUND_NORMAL
		g_rough = TOWER_GROUND_ROUGHNESS
	if ResourceLoader.exists(g_albedo):
		ground_mat.albedo_texture = load(g_albedo)
		var amb_tint: Color = theme.get("ambient", Color(0.5, 0.5, 0.55))
		ground_mat.albedo_color = Color(0.98, 0.98, 0.96) if kit_id != "obsidian_spire" else Color(0.88, 0.88, 0.90).lerp(amb_tint.lightened(0.35), 0.30)
		ground_mat.uv1_triplanar = true
		ground_mat.uv1_world_triplanar = true
		ground_mat.uv1_scale = Vector3(uv_s, uv_s, uv_s)
		if ResourceLoader.exists(g_normal):
			ground_mat.normal_enabled = true
			ground_mat.normal_texture = load(g_normal)
			ground_mat.normal_scale = 1.5
		if ResourceLoader.exists(g_rough):
			ground_mat.roughness_texture = load(g_rough)
			ground_mat.roughness = 1.0
	else:
		ground_mat.albedo_color = Color(0.17, 0.16, 0.15)
		ground_mat.roughness = 0.92
	_static_box(root, Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0), ground_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Visual-only outer stone/cliff collar beyond the ±50m walkable floor so no
	# void seam or hard square card cutoff ever shows at the perimeter.
	var collar_col: Color = (theme.get("ambient", Color(0.3, 0.3, 0.35)) as Color).darkened(0.58)
	var collar_mat := _cached_zone_material(collar_col, 0.0, 0.94)
	_static_box(root, Vector3(118.0, 2.2, 118.0), Vector3(0.0, -1.55, 0.0), collar_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if is_outdoor:
		_static_box(root, Vector3(132.0, 5.5, 132.0), Vector3(0.0, -5.2, 0.0), _cached_zone_material(collar_col.darkened(0.28), 0.0, 0.96), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	var wall_piece := str(kit.get("wall", "tower_env_wall"))
	if not ResourceLoader.exists(TOWER_PIECES + wall_piece + ".glb"):
		wall_piece = "tower_env_wall"
	var wall_w := float(kit.get("wall_w", 10.4))

	if is_outdoor:
		_build_outdoor_perimeter(root, kit_id, wall_piece, wall_w)
		_build_outdoor_horizon(root, did, fl, kit_id, prof, theme)
	else:
		for z in [-45.0, -35.0, -25.0, -15.0, -8.5, 8.5, 15.0, 25.0, 35.0, 45.0]:
			_place_tower_piece(wall_piece, Vector3(-48.6, 0.0, z), 90.0, wall_w, "width", root)
		for z in range(-45, 46, 10):
			_place_tower_piece(wall_piece, Vector3(48.6, 0.0, float(z)), -90.0, wall_w, "width", root)
		for x in range(-45, 46, 10):
			_place_tower_piece(wall_piece, Vector3(float(x), 0.0, -48.6), 0.0, wall_w, "width", root)
			_place_tower_piece(wall_piece, Vector3(float(x), 0.0, 48.6), 180.0, wall_w, "width", root)
		_build_enclosed_corner_dressing(root, kit_id, theme)
		_build_enclosed_ceiling(root, kit_id, prof, theme)

	var b_color: Color = theme.get("brazier_color", Color(1.0, 0.65, 0.30))
	for at in TOWER_WALL_LIGHTS:
		var sconce := OmniLight3D.new()
		sconce.position = at
		sconce.light_color = b_color
		sconce.omni_range = 24.0
		sconce.light_energy = 1.5
		root.add_child(sconce)

	for p in fspec["pieces"]:
		var pd: Dictionary = p
		var pcode := str(pd["code"])
		if not ResourceLoader.exists(TOWER_PIECES + pcode + ".glb") and pd.has("fallback"):
			pcode = str(pd["fallback"])
		_place_tower_piece(pcode, pd["pos"], float(pd["yaw"]), float(pd["size"]), str(pd["fit"]), root)
	for at in fspec["braziers"]:
		var flame := OmniLight3D.new()
		flame.position = (at as Vector3) + Vector3(0.0, 2.2, 0.0)
		flame.light_color = b_color
		flame.omni_range = 14.0
		flame.light_energy = 2.1
		root.add_child(flame)
	var a_color: Color = theme.get("altar_color", Color(0.55, 0.78, 1.0))
	for at in fspec["altar_lights"]:
		var glow := OmniLight3D.new()
		glow.position = at as Vector3
		glow.light_color = a_color
		glow.omni_range = 11.0
		glow.light_energy = 1.65
		root.add_child(glow)

	if pvp:
		root.add_child(_make_safe_zone_ring())

	# Entrance Return Portal back to Castle Main Square (always open near Alquimista).
	var ret_root := Node3D.new()
	ret_root.name = "DungeonReturnPortal"
	ret_root.position = DungeonRules.RETURN_PORTAL_LOCAL
	ret_root.rotation_degrees.y = -45.0
	root.add_child(ret_root)
	if ResourceLoader.exists(CASTLE_PIECES + "castle_dungeon_portal.glb"):
		_place_castle_piece("castle_dungeon_portal", Vector3.ZERO, 90.0, 4.6, "height", ret_root, false, 0.35)
	var ret_col := Color(0.38, 0.90, 1.0)
	var ret_quad := QuadMesh.new()
	ret_quad.size = Vector2(1.58, 2.9)
	var ret_mat := StandardMaterial3D.new()
	ret_mat.albedo_color = Color(ret_col.r, ret_col.g, ret_col.b, 0.42)
	ret_mat.emission_enabled = true
	ret_mat.emission = ret_col
	ret_mat.emission_energy_multiplier = 2.0
	ret_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ret_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ret_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ret_mesh := MeshInstance3D.new()
	ret_mesh.mesh = ret_quad
	ret_mesh.material_override = ret_mat
	ret_mesh.position = Vector3(0.0, 1.8, 0.0)
	ret_root.add_child(ret_mesh)
	var ret_lbl := Label3D.new()
	ret_lbl.text = "← " + Locale.line(Game.lang, "dungeon_return_castle")
	ret_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ret_lbl.font_size = 42
	ret_lbl.pixel_size = 0.0085
	ret_lbl.modulate = ret_col.lightened(0.2)
	ret_lbl.outline_size = 12
	ret_lbl.position = Vector3(0.0, 5.1, 0.0)
	ret_root.add_child(ret_lbl)

	# West Stairs / Floor 5 Golden Return Portal (shown once the floor boss dies).
	_mmorpg_dungeon_stairs_root = Node3D.new()
	_mmorpg_dungeon_stairs_root.name = "DungeonStairsPortal"
	_mmorpg_dungeon_stairs_root.position = TowerFloors.STAIRS_POS
	_mmorpg_dungeon_stairs_root.rotation_degrees.y = 90.0
	root.add_child(_mmorpg_dungeon_stairs_root)
	var is_final := fl >= DungeonRules.FLOORS_PER_DUNGEON
	var st_col := Color(1.0, 0.84, 0.28) if is_final else Color(0.42, 0.92, 1.0)
	if ResourceLoader.exists(CASTLE_PIECES + "castle_dungeon_portal.glb"):
		_place_castle_piece("castle_dungeon_portal", Vector3.ZERO, 90.0, 5.4, "height", _mmorpg_dungeon_stairs_root, false, 0.35)
	var st_quad := QuadMesh.new()
	st_quad.size = Vector2(1.86, 3.35)
	var st_mat := StandardMaterial3D.new()
	st_mat.albedo_color = Color(st_col.r, st_col.g, st_col.b, 0.56)
	st_mat.emission_enabled = true
	st_mat.emission = st_col
	st_mat.emission_energy_multiplier = 2.6
	st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	st_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st_mesh := MeshInstance3D.new()
	st_mesh.mesh = st_quad
	st_mesh.material_override = st_mat
	st_mesh.position = Vector3(0.0, 2.1, 0.0)
	_mmorpg_dungeon_stairs_root.add_child(st_mesh)
	var st_light := OmniLight3D.new()
	st_light.position = Vector3(0.0, 2.6, 1.0)
	st_light.light_color = st_col
	st_light.light_energy = 2.6
	st_light.omni_range = 12.0
	_mmorpg_dungeon_stairs_root.add_child(st_light)
	var st_lbl := Label3D.new()
	st_lbl.text = Locale.line(Game.lang, "dungeon_return_castle") if is_final else ("%s %d/%d →" % [Locale.line(Game.lang, "floor"), fl + 1, DungeonRules.FLOORS_PER_DUNGEON])
	st_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	st_lbl.font_size = 48
	st_lbl.pixel_size = 0.009
	st_lbl.modulate = st_col.lightened(0.2)
	st_lbl.outline_size = 12
	st_lbl.position = Vector3(0.0, 6.0, 0.0)
	_mmorpg_dungeon_stairs_root.add_child(st_lbl)
	refresh_mmorpg_dungeon_portal_visual()


func _apply_mmorpg_dungeon_atmosphere(fspec: Dictionary) -> void:
	if _world_env_res == null or _world_sky_mat == null:
		return
	var theme: Dictionary = fspec.get("theme", {})
	var did := str(fspec.get("dungeon_id", DungeonRules.DUNGEON_LOWER_MINES))
	var prof: Dictionary = fspec.get("biome_profile", TowerFloors.biome_profile(did))
	var is_outdoor := bool(fspec.get("is_outdoor", TowerFloors.is_outdoor_horizon(did)))
	var fog_col: Color = theme.get("fog", Color(0.06, 0.05, 0.08))
	var amb_col: Color = theme.get("ambient", Color(0.45, 0.45, 0.55))

	_world_sky_mat.sky_top_color = prof.get("sky_top", fog_col.darkened(0.5))
	_world_sky_mat.sky_horizon_color = prof.get("sky_horizon", fog_col.lightened(0.18))
	_world_sky_mat.ground_bottom_color = prof.get("sky_ground", fog_col.darkened(0.45))
	_world_sky_mat.ground_horizon_color = (prof.get("sky_horizon", fog_col) as Color).darkened(0.25)

	_world_env_res.ambient_light_color = amb_col
	_world_env_res.ambient_light_energy = float(theme.get("ambient_energy", 0.58))
	_world_env_res.fog_enabled = true
	_world_env_res.fog_light_color = (prof.get("sky_horizon", fog_col) as Color).lerp(fog_col, 0.42 if is_outdoor else 0.78)
	_world_env_res.fog_light_energy = 1.05 if is_outdoor else 0.72
	_world_env_res.fog_density = float(prof.get("fog_density", theme.get("fog_density", 0.01)))
	_world_env_res.fog_sky_affect = 0.65 if is_outdoor else 1.0

	var sun := get_node_or_null("WorldSun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(float(prof.get("sun_pitch", -42.0)), float(prof.get("sun_yaw", 32.0)), 0.0)
		sun.light_color = prof.get("sun_color", theme.get("moon_color", Color.WHITE))
		sun.light_energy = float(prof.get("sun_energy", 0.65))


## Visual-only sealed corners, niche teases, and overhead roofs for enclosed
## biomes (Lower Mines, Construct Forges, Underdark Breach, Scroll Vaults).
func _build_enclosed_corner_dressing(root: Node3D, kit_id: String, theme: Dictionary) -> void:
	var corners := [
		[Vector3(-44.0, 0.0, -44.0), 45.0],
		[Vector3(-44.0, 0.0, 44.0), 135.0],
		[Vector3(44.0, 0.0, -44.0), -45.0],
		[Vector3(44.0, 0.0, 44.0), -135.0],
	]
	var accent: Color = theme.get("brazier_color", Color(1.0, 0.65, 0.25))
	var alt_col: Color = theme.get("altar_color", Color(0.5, 0.85, 1.0))
	for entry in corners:
		var cpos: Vector3 = entry[0]
		var yaw := float(entry[1])
		match kit_id:
			"lower_mines":
				_try_place_tower_piece("lower_mines/mine_rubble", cpos, yaw, 6.8, "width", root, false)
				_try_place_tower_piece("lower_mines/mine_timber_support", cpos.lerp(Vector3.ZERO, 0.09), yaw, 8.2, "height", root, false)
				_try_place_tower_piece("lower_mines/mine_ore_cart", cpos.lerp(Vector3.ZERO, 0.14), yaw + 18.0, 2.4, "height", root, false)
				_try_place_tower_piece("lower_mines/mine_lantern_post", cpos.lerp(Vector3.ZERO, 0.17), yaw, 3.0, "height", root, false)
			"construct_forges":
				_try_place_tower_piece("construct_forges/forge_crucible_vat", cpos.lerp(Vector3.ZERO, 0.08), yaw, 3.6, "height", root, false)
				_try_place_tower_piece("construct_forges/forge_pillar", cpos.lerp(Vector3.ZERO, 0.14), yaw, 8.8, "height", root, false)
				_try_place_tower_piece("construct_forges/forge_brazier", cpos.lerp(Vector3.ZERO, 0.18), yaw, 2.3, "height", root, false)
			"underdark_breach":
				_try_place_tower_piece("underdark_breach/breach_crystal_pillar", cpos, yaw, 9.2, "height", root, false)
				_try_place_tower_piece("underdark_breach/breach_mushroom_cluster", cpos.lerp(Vector3.ZERO, 0.11), yaw + 22.0, 4.4, "height", root, false)
				_try_place_tower_piece("underdark_breach/breach_lantern_spore", cpos.lerp(Vector3.ZERO, 0.17), yaw, 2.9, "height", root, false)
			"scroll_vaults":
				_try_place_tower_piece("scroll_vaults/vault_bookshelf", cpos, yaw, 8.2, "height", root, false)
				_try_place_tower_piece("scroll_vaults/vault_scroll_pedestal", cpos.lerp(Vector3.ZERO, 0.13), yaw, 2.8, "height", root, false)
				_try_place_tower_piece("scroll_vaults/vault_brazier", cpos.lerp(Vector3.ZERO, 0.18), yaw, 2.2, "height", root, false)
		var clight := OmniLight3D.new()
		clight.position = cpos.lerp(Vector3.ZERO, 0.16) + Vector3(0.0, 3.8, 0.0)
		clight.light_color = alt_col if kit_id == "underdark_breach" else accent
		clight.light_energy = 1.35
		clight.omni_range = 18.0
		root.add_child(clight)

	# Visual-only sealed side-chamber alcoves along north & south mid-walls.
	for z_side in [-47.8, 47.8]:
		var yaw_n := 0.0 if z_side < 0.0 else 180.0
		var dir_in := 1.0 if z_side < 0.0 else -1.0
		var frame_col := Color(0.16, 0.14, 0.12)
		_zone_box(root, Vector3(-16.0, 3.2, z_side + dir_in * 0.4), Vector3(6.8, 6.4, 0.9), frame_col, 0.0)
		_zone_box(root, Vector3(-16.0, 2.8, z_side + dir_in * 0.75), Vector3(4.6, 5.2, 0.25), Color(0.04, 0.035, 0.05), 0.0)
		for bar_i in range(-2, 3):
			_zone_box(root, Vector3(-16.0 + float(bar_i) * 0.92, 2.8, z_side + dir_in * 0.92), Vector3(0.18, 5.2, 0.18), frame_col.lightened(0.15), 0.0)
		_zone_box(root, Vector3(-16.0, 4.9, z_side + dir_in * 0.85), Vector3(3.4, 0.35, 0.22), accent, 1.35)
		if kit_id == "lower_mines":
			_try_place_tower_piece("lower_mines/mine_timber_support", Vector3(-19.2, 0.0, z_side + dir_in * 1.4), yaw_n, 7.2, "height", root, false)
			_try_place_tower_piece("lower_mines/mine_timber_support", Vector3(-12.8, 0.0, z_side + dir_in * 1.4), yaw_n, 7.2, "height", root, false)
		elif kit_id == "scroll_vaults":
			_try_place_tower_piece("scroll_vaults/vault_bookshelf", Vector3(-20.2, 0.0, z_side + dir_in * 1.4), yaw_n, 6.8, "height", root, false)
			_try_place_tower_piece("scroll_vaults/vault_bookshelf", Vector3(-11.8, 0.0, z_side + dir_in * 1.4), yaw_n, 6.8, "height", root, false)


func _build_enclosed_ceiling(root: Node3D, kit_id: String, prof: Dictionary, theme: Dictionary) -> void:
	var roof_y := float(prof.get("ceiling_height", 12.2))
	var roof_col: Color = prof.get("ceiling_color", Color(0.09, 0.08, 0.08))
	var beam_col: Color = prof.get("ceiling_beam_color", Color(0.18, 0.15, 0.12))
	var glow_col: Color = prof.get("ceiling_accent", theme.get("brazier_color", Color(1.0, 0.65, 0.25)))

	var roof_mat := _cached_zone_material(roof_col, 0.0, 0.96)
	var beam_mat := _cached_zone_material(beam_col, 0.0, 0.88)
	# Sealed roof canopy + tall outer cornice skirts so zero sky leaks past walls.
	_static_box(root, Vector3(106.0, 1.4, 106.0), Vector3(0.0, roof_y + 0.7, 0.0), roof_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var skirt_h := maxf(3.0, roof_y - 5.2)
	var skirt_y := roof_y - skirt_h * 0.5
	_static_box(root, Vector3(104.0, skirt_h, 1.4), Vector3(0.0, skirt_y, -50.2), roof_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(104.0, skirt_h, 1.4), Vector3(0.0, skirt_y, 50.2), roof_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(1.4, skirt_h, 104.0), Vector3(50.2, skirt_y, 0.0), roof_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_static_box(root, Vector3(1.4, skirt_h, 104.0), Vector3(-50.2, skirt_y, 0.0), roof_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Structural crossbeams & biome ceiling accents (cavern ribs / iron trusses /
	# glowing crystal stalactites / coffered library vaults).
	for x in [-34.0, -16.0, 2.0, 20.0, 36.0]:
		_static_box(root, Vector3(1.3, 1.4, 100.0), Vector3(x, roof_y - 0.55, 0.0), beam_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for z in [-32.0, -10.0, 10.0, 32.0]:
		_static_box(root, Vector3(100.0, 1.05, 1.1), Vector3(0.0, roof_y - 0.35, z), beam_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	match kit_id:
		"lower_mines":
			for i in range(10):
				var ang := float(i) * 0.628
				var rx := cos(ang) * 28.0 - 6.0
				var rz := sin(ang) * 32.0
				_zone_box(root, Vector3(rx, roof_y - 1.15, rz), Vector3(8.5, 1.8, 6.5), roof_col.lightened(0.06), 0.0)
		"construct_forges":
			for gx in [-26.0, -6.0, 14.0]:
				_zone_box(root, Vector3(gx, roof_y - 0.15, 0.0), Vector3(5.5, 0.25, 16.0), glow_col, 1.65)
		"underdark_breach":
			for i in range(14):
				var sx := -38.0 + float(i % 5) * 18.0 + float(i % 3) * 2.5
				var sz := -34.0 + float(i / 5) * 32.0
				var h := 2.4 + float(i % 3) * 1.1
				_zone_cylinder(root, Vector3(sx, roof_y - h * 0.5, sz), 0.15, h, beam_col.lightened(0.15), 0.0, 0.85)
				if i % 3 == 0:
					_zone_cylinder(root, Vector3(sx + 1.2, roof_y - 1.0, sz), 0.08, 1.8, glow_col, 1.85, 0.42)
		"scroll_vaults":
			for x in [-25.0, -7.0, 11.0]:
				for z in [-21.0, 0.0, 21.0]:
					_zone_box(root, Vector3(x, roof_y - 0.28, z), Vector3(3.2, 0.22, 3.2), glow_col, 1.25)


## Outdoor-horizon perimeter at ±48.6m: low parapets, ruined gaps, tall framing
## pillars, and corner bastions so the player sees straight into Netheriel
## while keeping TOWER_PERIMETER collision bounds untouched.
func _build_outdoor_perimeter(root: Node3D, kit_id: String, wall_piece: String, wall_w: float) -> void:
	var pillar_piece := "tower_env_pillar"
	var brazier_piece := "tower_env_brazier"
	var corner_piece := "tower_env_statue"
	match kit_id:
		"elven_ward":
			pillar_piece = "elven_ward/ward_pillar"
			brazier_piece = "elven_ward/ward_lantern"
			corner_piece = "elven_ward/ward_crystal_altar"
		"mythallar_sanctum":
			pillar_piece = "mythallar_sanctum/sanctum_crystal_pillar"
			brazier_piece = "mythallar_sanctum/sanctum_brazier"
			corner_piece = "mythallar_sanctum/sanctum_mythallar_dais"

	var parapet_y := 0.34
	# North & South low parapet balustrades with deliberate vista gaps every 3rd bay.
	for x_raw in [-40.0, -30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0, 40.0]:
		var x: float = float(x_raw)
		var is_gap: bool = (int(absf(x)) % 20 == 0 and x != 0.0)
		for side_raw in [-48.6, 48.6]:
			var side: float = float(side_raw)
			var yaw := 0.0 if side < 0.0 else 180.0
			if not is_gap:
				_try_place_tower_piece(wall_piece, Vector3(x, 0.0, side), yaw, wall_w, "width", root, false, parapet_y)
			else:
				_try_place_tower_piece(pillar_piece, Vector3(x - 4.4, 0.0, side), yaw, 7.6, "height", root, false)
				_try_place_tower_piece(pillar_piece, Vector3(x + 4.4, 0.0, side), yaw, 7.6, "height", root, false)
				_try_place_tower_piece(brazier_piece, Vector3(x, 0.0, side + (1.1 if side < 0.0 else -1.1)), yaw, 2.3, "height", root, false)

	# East overlook parapet with wide central vista framed by twin pylons.
	for z in [-40.0, -30.0, -20.0, 20.0, 30.0, 40.0]:
		_try_place_tower_piece(wall_piece, Vector3(48.6, 0.0, z), -90.0, wall_w, "width", root, false, parapet_y)
	_try_place_tower_piece(pillar_piece, Vector3(48.6, 0.0, -12.0), -90.0, 8.8, "height", root, false)
	_try_place_tower_piece(pillar_piece, Vector3(48.6, 0.0, 12.0), -90.0, 8.8, "height", root, false)
	_try_place_tower_piece(brazier_piece, Vector3(47.4, 0.0, -12.0), -90.0, 2.4, "height", root, false)
	_try_place_tower_piece(brazier_piece, Vector3(47.4, 0.0, 12.0), -90.0, 2.4, "height", root, false)

	# West rim keeps the boss/stairs frame strong while opening the outer flanks.
	for z in [-40.0, -30.0, -18.0, 18.0, 30.0, 40.0]:
		_try_place_tower_piece(wall_piece, Vector3(-48.6, 0.0, z), 90.0, wall_w, "width", root, false, parapet_y)
	_try_place_tower_piece(pillar_piece, Vector3(-48.6, 0.0, -8.5), 90.0, 9.2, "height", root, false)
	_try_place_tower_piece(pillar_piece, Vector3(-48.6, 0.0, 8.5), 90.0, 9.2, "height", root, false)

	# Four grand biome corner bastions so no bare square corner ever appears.
	var corner_specs := [
		[Vector3(-47.0, 0.0, -47.0), 45.0],
		[Vector3(-47.0, 0.0, 47.0), 135.0],
		[Vector3(47.0, 0.0, -47.0), -45.0],
		[Vector3(47.0, 0.0, 47.0), -135.0],
	]
	for cs in corner_specs:
		var cpos: Vector3 = cs[0]
		var cyaw := float(cs[1])
		_try_place_tower_piece(pillar_piece, cpos, cyaw, 10.5, "height", root, false)
		_try_place_tower_piece(corner_piece, cpos.lerp(Vector3.ZERO, 0.08), cyaw, 4.2, "height", root, false)
		_try_place_tower_piece(brazier_piece, cpos.lerp(Vector3.ZERO, 0.13), cyaw, 2.4, "height", root, false)


## Multi-ring visual-only distant horizon + blocked "could be more" teases
## for Elven Containment Ward, Mythallar Sanctum, and Obsidian Spire.
func _build_outdoor_horizon(root: Node3D, did: String, fl: int, kit_id: String, prof: Dictionary, theme: Dictionary) -> void:
	var horizon := Node3D.new()
	horizon.name = "OutdoorHorizon_" + did
	root.add_child(horizon)

	var sky_hor: Color = prof.get("sky_horizon", Color(0.25, 0.35, 0.45))
	var accent: Color = prof.get("ceiling_accent", theme.get("altar_color", Color(0.5, 0.85, 1.0)))
	var warm: Color = theme.get("brazier_color", Color(1.0, 0.78, 0.38))
	var rock_dark: Color = (prof.get("sky_ground", Color(0.10, 0.10, 0.14)) as Color).lerp(Color(0.16, 0.18, 0.22), 0.38)
	var rock_mid: Color = rock_dark.lightened(0.14)

	# Deep atmospheric cloud/valley sea far below the rim so looking down shows depth.
	var sea_mesh := CylinderMesh.new()
	sea_mesh.top_radius = 340.0
	sea_mesh.bottom_radius = 340.0
	sea_mesh.height = 1.0
	sea_mesh.radial_segments = 24
	var sea_node := MeshInstance3D.new()
	sea_node.mesh = sea_mesh
	sea_node.position = Vector3(0.0, -30.0, 0.0)
	sea_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_node.material_override = _cached_zone_material(sky_hor.darkened(0.45), 0.12, 0.98)
	horizon.add_child(sea_node)

	# --- Ring 1 (60m..95m): Biome-specific visual-only "could be more" teases ---
	match did:
		DungeonRules.DUNGEON_ELVEN_WARD:
			# North sealed rune-warded gate beyond the playable edge.
			if ResourceLoader.exists(CASTLE_PIECES + "castle_keep_gate.glb"):
				_place_castle_piece("castle_keep_gate", Vector3(-6.0, -0.8, -68.0), 0.0, 14.0, "height", horizon, false, 0.2)
			_zone_box(horizon, Vector3(-6.0, 4.2, -67.6), Vector3(6.4, 7.6, 0.4), accent, 2.2)
			_try_place_tower_piece("elven_ward/ward_pillar", Vector3(-13.5, -0.6, -65.0), 0.0, 11.5, "height", horizon, false)
			_try_place_tower_piece("elven_ward/ward_pillar", Vector3(1.5, -0.6, -65.0), 0.0, 11.5, "height", horizon, false)
			# South collapsed stone causeway vanishing into teal valley mist.
			if not _try_place_tower_piece("horizon/horizon_ruined_bridge_gate", Vector3(-12.0, -4.5, 76.0), 180.0, 34.0, "width", horizon, false):
				for seg in range(4):
					var sz := 58.0 + float(seg) * 11.5
					var drop := -float(seg) * 0.95
					_zone_box(horizon, Vector3(-12.0, drop - 0.8, sz), Vector3(9.5 - float(seg) * 0.6, 1.4, 7.2), rock_mid, 0.0)
					_zone_cylinder(horizon, Vector3(-16.0, drop - 10.0, sz), 1.3, 18.0, rock_dark, 0.0, 1.0)
					_zone_cylinder(horizon, Vector3(-8.0, drop - 10.0, sz), 1.3, 18.0, rock_dark, 0.0, 1.0)
			# Distant overgrown watchtowers with faint cyan ward lights.
			for wt in [[Vector3(74.0, -4.0, -46.0), -60.0], [Vector3(78.0, -6.0, 38.0), -120.0], [Vector3(-82.0, -5.0, -36.0), 55.0]]:
				var wpos: Vector3 = wt[0]
				if ResourceLoader.exists(CASTLE_PIECES + "castle_watchtower.glb"):
					_place_castle_piece("castle_watchtower", wpos, float(wt[1]), 22.0, "height", horizon, false, 0.15)
				else:
					_zone_cylinder(horizon, wpos + Vector3(0.0, 11.0, 0.0), 4.2, 22.0, rock_mid, 0.0, 3.4)
				_zone_box(horizon, wpos + Vector3(0.0, 17.5, 0.0), Vector3(1.6, 2.2, 1.6), accent, 2.4)

		DungeonRules.DUNGEON_MYTHALLAR_SANCTUM:
			# North grand floating stairs ascending into golden haze.
			for step_i in range(7):
				var sy := 0.8 + float(step_i) * 2.35
				var sz := -58.0 - float(step_i) * 6.4
				_zone_box(horizon, Vector3(-8.0, sy, sz), Vector3(11.0 - float(step_i) * 0.45, 1.1, 4.6), Color(0.72, 0.62, 0.42), 0.18)
				if step_i % 2 == 0:
					_zone_box(horizon, Vector3(-13.5, sy + 1.8, sz), Vector3(0.8, 3.2, 0.8), warm, 2.1)
					_zone_box(horizon, Vector3(-2.5, sy + 1.8, sz), Vector3(0.8, 3.2, 0.8), warm, 2.1)
			# South broken ether-bridge arches reaching toward a distant blazing Mythallar orb.
			for seg in range(3):
				_zone_box(horizon, Vector3(-4.0, -0.8 + float(seg) * 0.6, 60.0 + float(seg) * 10.5), Vector3(8.4, 1.2, 6.2), Color(0.68, 0.58, 0.38), 0.12)
			var myth_pos := Vector3(-4.0, 18.0 + float(fl) * 1.5, 108.0)
			var orb_mesh := SphereMesh.new()
			orb_mesh.radius = 7.2
			orb_mesh.height = 14.4
			var orb_node := MeshInstance3D.new()
			orb_node.mesh = orb_mesh
			orb_node.position = myth_pos
			orb_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb_node.material_override = _cached_zone_material(Color(1.0, 0.92, 0.58), 3.2, 0.2)
			horizon.add_child(orb_node)
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 11.2
			ring_mesh.outer_radius = 12.6
			ring_mesh.rings = 32
			ring_mesh.ring_segments = 10
			var ring_node := MeshInstance3D.new()
			ring_node.mesh = ring_mesh
			ring_node.position = myth_pos
			ring_node.rotation_degrees = Vector3(24.0, 18.0 * float(fl), 14.0)
			ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring_node.material_override = _cached_zone_material(Color(1.0, 0.84, 0.36), 2.0, 0.3)
			horizon.add_child(ring_node)

		_:
			# Obsidian Spire: North shattered sky-bridge toward distant lit obsidian citadel.
			if not _try_place_tower_piece("horizon/horizon_ruined_bridge_gate", Vector3(-6.0, -3.5, -78.0), 0.0, 38.0, "width", horizon, false):
				for seg in range(4):
					var sz := -58.0 - float(seg) * 11.0
					_zone_box(horizon, Vector3(-6.0, -0.5 + float(seg) * 0.4, sz), Vector3(9.2, 1.5, 6.8), Color(0.11, 0.10, 0.16), 0.0)
			# South chained/sealed titanic gate.
			if ResourceLoader.exists(CASTLE_PIECES + "castle_south_gate.glb"):
				_place_castle_piece("castle_south_gate", Vector3(4.0, -1.0, 72.0), 180.0, 16.0, "height", horizon, false, 0.18)
			_zone_box(horizon, Vector3(4.0, 5.4, 71.2), Vector3(6.8, 8.8, 0.4), Color(0.76, 0.42, 1.0), 2.4)
			# East ruined basalt stairs vanishing into abyssal fog.
			for step_i in range(6):
				_zone_box(horizon, Vector3(58.0 + float(step_i) * 6.5, 0.6 + float(step_i) * 1.9, 0.0), Vector3(4.6, 1.1, 9.6 - float(step_i) * 0.5), Color(0.13, 0.11, 0.20), 0.12)

	# --- Ring 2 & Ring 3 (105m..215m): Vast Netheriel inverted peaks, monoliths & far lights ---
	var ring_rot := float(fl - 1) * 0.48
	var peak_count := 10
	for i in range(peak_count):
		var ang := ring_rot + TAU * float(i) / float(peak_count)
		var dist := 125.0 + float(i % 3) * 32.0
		var px := cos(ang) * dist
		var pz := sin(ang) * dist
		var py := -14.0 + float((i + fl) % 4) * 5.5
		var yaw_to_center := rad_to_deg(atan2(-px, -pz))
		var placed := false
		if did == DungeonRules.DUNGEON_OBSIDIAN_SPIRE:
			if i % 2 == 0:
				placed = _try_place_tower_piece("horizon/horizon_obsidian_monolith", Vector3(px, py - 10.0, pz), yaw_to_center, 58.0 + float(i % 3) * 14.0, "height", horizon, false)
			else:
				placed = _try_place_tower_piece("horizon/horizon_netheriel_peak", Vector3(px, py - 6.0, pz), yaw_to_center, 52.0 + float(i % 3) * 12.0, "height", horizon, false)
		else:
			if i % 3 == 1:
				placed = _try_place_tower_piece("horizon/horizon_obsidian_monolith", Vector3(px, py - 8.0, pz), yaw_to_center, 50.0 + float(i % 2) * 14.0, "height", horizon, false)
			else:
				placed = _try_place_tower_piece("horizon/horizon_netheriel_peak", Vector3(px, py - 4.0, pz), yaw_to_center, 58.0 + float(i % 3) * 14.0, "height", horizon, false)
		if not placed:
			# Procedural inverted Netheriel crag / mountain spire silhouette fallback.
			var h := 44.0 + float((i * 7 + fl * 5) % 28)
			var r_top := 12.0 + float(i % 3) * 4.5
			if did == DungeonRules.DUNGEON_MYTHALLAR_SANCTUM:
				# Inverted floating mountain cone (wide plateau on top, tapering down).
				_zone_cylinder(horizon, Vector3(px, py + h * 0.15, pz), 2.2, h, rock_dark, 0.0, r_top)
				_zone_cylinder(horizon, Vector3(px, py + h * 0.72, pz), r_top * 0.55, 16.0, rock_mid, 0.0, r_top * 0.18)
			else:
				# Towering cliff peak / obsidian spire.
				_zone_cylinder(horizon, Vector3(px, py + h * 0.35, pz), r_top * 1.15, h, rock_dark, 0.0, 2.4)
				_zone_cylinder(horizon, Vector3(px + 9.0, py + h * 0.22, pz - 7.0), r_top * 0.75, h * 0.72, rock_mid, 0.0, 1.8)
		# Far warm window slits / arcane beacon pinpoints so the world feels inhabited.
		if i % 2 == 0:
			var light_col := warm if did == DungeonRules.DUNGEON_MYTHALLAR_SANCTUM else accent
			_zone_box(horizon, Vector3(px * 0.92, py + 20.0 + float(i % 3) * 6.0, pz * 0.92), Vector3(2.2, 4.2, 2.2), light_col, 2.6)
	_tune_castle_piece_meshes(horizon, false, 0.2)


func open_mmorpg_dungeon_portal(dungeon_id: String, pvp: bool, local_floor: int, deadline: float) -> void:
	var bkey := DungeonRules.band_key(dungeon_id, pvp, local_floor)
	_mmorpg_dungeon_portals[bkey] = deadline
	refresh_mmorpg_dungeon_portal_visual()


func mmorpg_dungeon_portal_deadline(dungeon_id: String, pvp: bool, local_floor: int) -> float:
	var bkey := DungeonRules.band_key(dungeon_id, pvp, local_floor)
	return float(_mmorpg_dungeon_portals.get(bkey, 0.0))


func mmorpg_dungeon_portal_open(dungeon_id: String, pvp: bool, local_floor: int) -> bool:
	return Game.sim_clock < mmorpg_dungeon_portal_deadline(dungeon_id, pvp, local_floor)


func refresh_mmorpg_dungeon_portal_visual() -> void:
	if _mmorpg_dungeon_stairs_root == null or not is_instance_valid(_mmorpg_dungeon_stairs_root):
		return
	_mmorpg_dungeon_stairs_root.visible = Game.my_dungeon_portal_until > 0.0 and Game.clock() < Game.my_dungeon_portal_until


func prune_empty_mmorpg_dungeons() -> void:
	if not (Game.is_server and multiplayer.is_server()) or players_root == null:
		return
	var occupied := {}
	for pid_v in Game.players.keys():
		var pid := int(pid_v)
		var pz := Game.player_zone(pid)
		if DungeonRules.is_dungeon_zone(pz):
			var bkey := DungeonRules.band_key(pz, Game.player_dungeon_pvp(pid), Game.player_dungeon_floor(pid))
			occupied[bkey] = true
	var to_prune: Array[String] = []
	for bkey_v in _mmorpg_dungeon_spawned.keys():
		var bkey := str(bkey_v)
		if not occupied.has(bkey):
			to_prune.append(bkey)
	for bkey in to_prune:
		_mmorpg_dungeon_spawned.erase(bkey)
		_mmorpg_dungeon_portals.erase(bkey)
		for child in players_root.get_children():
			if child.is_queued_for_deletion():
				continue
			if child.get("info") is Dictionary and str((child.info as Dictionary).get("dungeon_band", "")) == bkey:
				var cid := int(child.owner_id)
				_remove_pawn_now(child, cid)
