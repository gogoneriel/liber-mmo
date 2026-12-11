extends Node
## Autoload "Game": owns the multiplayer peer, the room roster, chat and the
## authoritative match state — the simulation clock, the phases, the scores,
## the Relíquia Central and the round flow (milestone 2), plus the shared
## frame that drives pawn combat and statuses (milestone 3). Clients mirror
## the synced state and never simulate damage, capture or time.
##
## All pawn and projectile lifecycle/state RPCs route through this autoload so
## a disconnecting, rejected, or still-loading peer can never trigger
## "Node not found: World/Players/..." or receive an RPC after disconnect.

const PORT := 7777
const DEFAULT_SERVER_HOST := "play.liberether.com"
const TOWER_PORT_START := 7778
const TOWER_PORT_COUNT := 12
const MAX_PLAYERS := 32
## Bump this, export again, and publish the same value in version.json.
const BUILD_ID := "2"
## Batched server pawn-state sync cadence (30 Hz).
const PAWN_SYNC_INTERVAL := 1.0 / 30.0
## Display names and colors live in docs/design/vision.md. These codes stay.
const NATIONS := {
	"aethor": {"name": "Arbone", "color": Color(0.25, 0.5, 1.0)},
	"drakhar": {"name": "Rocket", "color": Color(0.95, 0.48, 0.12)},
	"uni": {"name": "Uni", "color": Color(0.96, 0.45, 0.7)},
	## Training dummies: a color and a tag name, not a nation — never in
	## FACTIONS, never selectable, never a relic pole or a banner winner.
	"mob": {"name": "Boneco", "color": Color(0.55, 0.15, 0.15)},
	## The tower shopkeeper. A tag color only, never a nation and never a target.
	"npc": {"name": "Alquimista", "color": Color(0.62, 0.48, 0.82)},
}
const FACTIONS := ["aethor", "drakhar", "uni"]
const REASON_TEXT := {
	"points": "limite de pontos",
	"time": "tempo esgotado",
	"relic": "relíquia na mão",
	"draw": "placar igual, relíquia neutra",
}

signal players_changed
signal appearance_changed(peer_id: int)
signal chat_received(sender_name: String, faction: String, text: String, to_nation: bool)
signal tower_state_changed
signal tower_rank_changed
signal join_accepted
signal join_rejected(reason: String)
signal eth_refine_feedback(outcome: String, from_refine: int, to_refine: int)
signal eth_shard_looted(amount: int)

var is_server := false
var autotest := false
## Solo battlefield view from the menu. No peer, so the window always has a camera.
var preview := false
## Torre Infinita: solo (preview=true) or dedicated co-op server/client (up to 6).
var tower := false
var tower_floor := 1
var tower_level := 1
var tower_exp := 0
var tower_perfect_party := false
var tower_stairs_open := false
## Highest-floor leaderboard kept in memory across visits and synced over ENet.
var tower_records := {}
var tower_join_error := ""
var _tower_sync_accum := 0.0
var _tower_sync_dirty := false
## Session Ouro & ETH Relic bag. Kept across menu, tower death, and war joins.
## The server copy for a match lives in _wallets; this is the local mirror.
signal wallet_changed
const GOLD_CAP := 99999
const POTION_CAP := 999
var gold := 0
var potions := {}
var potion_slots: Array = ["", "", "", ""]
var potion_ready_at := 0.0
var eth_shards := 0
var eth_equipped: Dictionary = {}
var eth_spares: Array = []
var safeguards := 0
var _wallets := {}
var _eth_rng := RandomNumberGenerator.new()
## True while a tower card covers the fight. Pawns do not move or swing.
var tower_hold := false
## Language of this visit. Not written to disk. Default is Brazilian Portuguese.
var lang := "pt-BR"
var _tower_closing := false
var my_name := "Ralph"
var my_faction := "aethor"
var my_class := "paladin"
## Paladin evolution picks, "key=branch,key=branch". Empty is every base effect.
var my_evolutions := ""
## Customized character appearance (gender, face, hair, palettes, height, weight, hide_helmet).
var my_appearance: Dictionary = CharacterAppearance.defaults()
var server_address := DEFAULT_SERVER_HOST
var server_port := PORT
## LiberWallet + LiberPass HMAC ticket injected by the Launcher via env var.
var auth_ticket := ""
var auth_wallet := ""
var auth_display_name := ""
var auth_pass_exp := 0
var auth_ticket_exp := 0
## Server-side auth enforcement (--require-auth or LIBER_MMO_AUTH_SECRET set).
var require_auth := false
var _auth_secret := ""
var _peer_wallets := {}
var _wallet_peers := {}
var _account_wallets := {}
## peer id -> { "name": String, "faction": String, "class": String }
var players := {}
## Server-known NPC identities (training dummies), same shape as a roster
## entry. The server registers them and every client mirrors them here.
var npcs := {}
## Server only: peers that passed register AND have World mounted.
var ready_peers := {}
## Server only: peers that reported world_ready before server's World mounted.
var _pending_ready_peers := {}
## Server only: rejected peers scheduled for forced ENet disconnect after flush.
var _pending_kicks := {}
var _pawn_sync_accum := 0.0
var _next_proj_id := 1
var _next_clone_id := CloneRules.CLONE_ID_BASE
## True while a centered modal (Alquimista shop, Tower card) is open so 3D
## world nameplates do not bleed behind the panel.
var ui_modal_open := false
## Client only: single-shot registration/world-ready guards and net clock offset.
var _registered_self := false
var _world_ready_sent := false
var _net_clock_offset := 0.0
var _net_clock_has := false

## --- Server match state (milestone 2 + 3) -----------------------------------
var match_seconds := MatchRules.MATCH_SECONDS
var sim_clock := 0.0
var match_phase := "aguardando"
var score := {"aethor": 0, "drakhar": 0}
var seconds_left := MatchRules.MATCH_SECONDS
var end_winner := ""
var end_reason := ""
var banner_left := 0.0
## Relic: control in [-100, +100], positive is Arbone pressure.
var control := 0.0
var contested := false
var holder := ""
var last_owner := ""
var hold_accum := 0.0
var pending_blasts: Array = []

## --- Sync bookkeeping (server) ----------------------------------------------
var _match_sync_accum := 0.0
var _relic_sync_accum := 0.0
var _relic_dirty := true
var _match_dirty := true

## --- Client mirror -----------------------------------------------------------
var c_score := {"aethor": 0, "drakhar": 0}
var c_seconds_left := MatchRules.MATCH_SECONDS
var c_phase := "aguardando"
var c_end_winner := ""
var c_end_reason := ""
var c_sim_clock := 0.0
var c_control := 0.0
var c_contested := false
var c_holder := ""
var c_banner_left := 0.0


func _ready() -> void:
	_release_tab_from_menus()
	_eth_rng.randomize()
	_load_client_auth_from_env()


## Tab and Shift+Tab are battle target keys. The engine's focus walk uses
## the same keys, which is what lights up menu and HUD buttons.
func _release_tab_from_menus() -> void:
	for action in ["ui_focus_next", "ui_focus_prev"]:
		if not InputMap.has_action(action):
			continue
		var drop: Array[InputEvent] = []
		for event in InputMap.action_get_events(action):
			if not (event is InputEventKey):
				continue
			var key := event as InputEventKey
			if key.keycode == KEY_TAB or key.physical_keycode == KEY_TAB:
				drop.append(event)
		for event in drop:
			InputMap.action_erase_event(action, event)


func _load_client_auth_from_env() -> void:
	var host_override := OS.get_environment("LIBER_MMO_SERVER_HOST").strip_edges()
	if not host_override.is_empty():
		server_address = host_override
	var raw_ticket := OS.get_environment("LIBER_AUTH_TICKET").strip_edges()
	if raw_ticket.is_empty():
		return
	auth_ticket = raw_ticket
	# Clear from process environment once loaded into memory so child processes
	# or diagnostics cannot read the ticket out of env.
	OS.set_environment("LIBER_AUTH_TICKET", "")
	var meta := AuthTicket.peek_payload(auth_ticket)
	var w := str(meta.get("w", "")).strip_edges().to_lower()
	if AuthTicket.is_valid_wallet(w):
		auth_wallet = w
		auth_display_name = AuthTicket.sanitize_name(str(meta.get("n", "")), w)
		auth_pass_exp = int(meta.get("pe", 0))
		auth_ticket_exp = int(meta.get("te", 0))
		my_name = auth_display_name


func has_client_auth() -> bool:
	if auth_ticket.is_empty() or not AuthTicket.is_valid_wallet(auth_wallet):
		return false
	var now := int(Time.get_unix_time_from_system())
	return auth_pass_exp > now and auth_ticket_exp > now


func is_strict_online_build() -> bool:
	return OS.has_feature("template") and not autotest


func get_ping_ms() -> int:
	if preview or is_server or not is_client_connected():
		return -1
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		var enet_peer := (peer as ENetMultiplayerPeer).get_peer(1)
		if enet_peer != null:
			return int(round(enet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	return -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		close_peer()


func _exit_tree() -> void:
	close_peer()


func _local_time() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func net_server_clock() -> float:
	if _net_clock_has:
		return _local_time() - _net_clock_offset
	return c_sim_clock


func close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	multiplayer.multiplayer_peer = null
	ready_peers.clear()
	_pending_ready_peers.clear()
	_pending_kicks.clear()
	_registered_self = false
	_world_ready_sent = false
	_net_clock_has = false


func is_peer_connected(peer_id: int) -> bool:
	if not (is_server and multiplayer.is_server()) or multiplayer.multiplayer_peer == null:
		return false
	if peer_id <= 1:
		return false
	return peer_id in multiplayer.get_peers()


func is_peer_live(peer_id: int) -> bool:
	return is_peer_connected(peer_id) and players.has(peer_id) and ready_peers.has(peer_id)


func live_peers() -> Array[int]:
	var out: Array[int] = []
	if not (is_server and multiplayer.is_server()) or multiplayer.multiplayer_peer == null:
		return out
	var connected := multiplayer.get_peers()
	for id in ready_peers.keys():
		var pid := int(id)
		if pid > 1 and players.has(pid) and pid in connected:
			out.append(pid)
	return out


func is_client_connected() -> bool:
	if preview or is_server:
		return false
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _world_node() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("world")


func _pawn_node(pawn_id: int) -> CharacterBody3D:
	var world := _world_node()
	if world == null:
		return null
	var root: Node = world.get("players_root")
	if root == null:
		return null
	var node := root.get_node_or_null(str(pawn_id))
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return null
	return node as CharacterBody3D


func start_server(tower_mode: bool = false, port: int = PORT, force_auth: bool = false) -> Error:
	close_peer()
	preview = false
	tower = tower_mode
	is_server = true
	_tower_closing = false
	server_port = port
	_auth_secret = OS.get_environment("LIBER_MMO_AUTH_SECRET").strip_edges()
	require_auth = force_auth or not _auth_secret.is_empty()
	if require_auth and _auth_secret.is_empty():
		print("[game] auth required but LIBER_MMO_AUTH_SECRET is not set")
		is_server = false
		return ERR_UNAUTHORIZED
	players.clear()
	npcs.clear()
	_wallets.clear()
	_peer_wallets.clear()
	_wallet_peers.clear()
	_account_wallets.clear()
	_next_proj_id = 1
	_pawn_sync_accum = 0.0
	if tower_mode:
		tower_floor = 1
		tower_level = 1
		tower_exp = 0
		tower_hold = false
		tower_stairs_open = false
		tower_perfect_party = false
		_tower_sync_dirty = true
		match_phase = "em_jogo"
	var peer := ENetMultiplayerPeer.new()
	# Leave a couple of handshake slots above MAX_PLAYERS in Tower mode so a
	# 7th player receives an explicit "tower_full" message instead of a timeout.
	var cap := (TowerData.MAX_PLAYERS + 2) if tower_mode else MAX_PLAYERS
	var err := peer.create_server(port, cap)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[game] server listening on port %d%s%s" % [port, " (tower)" if tower_mode else "", " (auth)" if require_auth else ""])
	return OK


func start_tower_server(port: int = PORT, force_auth: bool = false) -> Error:
	return start_server(true, port, force_auth)


func start_client(address: String, tower_mode: bool = false, port: int = PORT) -> Error:
	close_peer()
	preview = false
	tower = tower_mode
	is_server = false
	_tower_closing = false
	tower_join_error = ""
	tower_hold = false
	tower_stairs_open = false
	tower_perfect_party = false
	players.clear()
	npcs.clear()
	server_address = address
	server_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	print("[game] connecting to %s:%d%s" % [address, port, " (tower)" if tower_mode else ""])
	return OK


func start_tower_client(address: String, port: int = PORT) -> Error:
	return start_client(address, true, port)


func _release_peer_auth(peer_id: int) -> void:
	if not _peer_wallets.has(peer_id):
		return
	var w := str(_peer_wallets[peer_id])
	_peer_wallets.erase(peer_id)
	if _wallets.has(peer_id) and not w.is_empty():
		_account_wallets[w] = (_wallets[peer_id] as Dictionary).duplicate(true)
	if int(_wallet_peers.get(w, 0)) == peer_id:
		_wallet_peers.erase(w)


func _on_peer_connected(id: int) -> void:
	# Log the remote address. Leave ENet's default timeout until world_ready so
	# a client can finish loading meshes; _apply_peer_wan_timeout tightens after.
	if is_server and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var enet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
		if enet_peer != null:
			var remote := str(enet_peer.get_remote_address())
			var remote_port := int(enet_peer.get_remote_port())
			print("[game] peer %d from %s:%d" % [id, remote, remote_port])


func _apply_peer_wan_timeout(peer_id: int) -> void:
	# WAN-friendly timeout once the peer is fully in-world. Campinas RTT can
	# sit near 1s; keep tighter than ENet's 30s idle default.
	if not (is_server and multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		return
	var enet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer_id)
	if enet_peer != null:
		enet_peer.set_timeout(32, 8000, 30000)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_pending_kicks.erase(id)
	_pending_ready_peers.erase(id)
	ready_peers.erase(id)
	_release_peer_auth(id)
	var had := players.has(id)
	if had:
		players.erase(id)
	_wallets.erase(id)
	if had:
		_sync_players()
		_match_dirty = true
	var world := _world_node()
	if world != null and world.has_method("despawn_player"):
		world.despawn_player(id)
	if tower and had:
		recompute_perfect_party()
		_tower_sync_dirty = true
		if world != null and world.has_method("on_tower_player_left"):
			world.on_tower_player_left(id)


func _on_connected_to_server() -> void:
	if _registered_self:
		return
	_registered_self = true
	var world_in_tree := _world_node() != null
	if world_in_tree:
		_world_ready_sent = true
	register.rpc_id(1, my_name, my_faction, my_class, my_evolutions, wallet_payload(), tower, BUILD_ID, world_in_tree, auth_ticket, CharacterAppearance.sanitize(my_appearance))


## Called from World._ready() on a connected client once the scene is mounted.
func notify_world_ready() -> void:
	if preview or is_server or _world_ready_sent:
		return
	if not is_client_connected():
		return
	if not _registered_self:
		_registered_self = true
		_world_ready_sent = true
		register.rpc_id(1, my_name, my_faction, my_class, my_evolutions, wallet_payload(), tower, BUILD_ID, true, auth_ticket, CharacterAppearance.sanitize(my_appearance))
		return
	_world_ready_sent = true
	client_world_ready.rpc_id(1)


func _on_connection_failed() -> void:
	print("[game] connection failed")
	close_peer()
	get_tree().call_group("world", "connection_lost")


func _on_server_disconnected() -> void:
	print("[game] server disconnected")
	close_peer()
	players.clear()
	npcs.clear()
	tower_perfect_party = false
	players_changed.emit()
	get_tree().call_group("world", "connection_lost")


func _reject_peer(sender: int, reason: String) -> void:
	ready_peers.erase(sender)
	_release_peer_auth(sender)
	var had := players.has(sender)
	players.erase(sender)
	_wallets.erase(sender)
	if had:
		_sync_players()
		var world := _world_node()
		if world != null and world.has_method("despawn_player"):
			world.despawn_player(sender)
	if is_peer_connected(sender):
		reject_join.rpc_id(sender, reason)
		_pending_kicks[sender] = sim_clock + 0.35


@rpc("authority", "call_remote", "reliable")
func join_accepted_rpc() -> void:
	join_accepted.emit()


@rpc("authority", "call_remote", "reliable")
func reject_join(reason: String) -> void:
	print("[game] join rejected: %s" % reason)
	tower_join_error = reason
	tower = false
	tower_hold = false
	tower_perfect_party = false
	close_peer()
	players.clear()
	npcs.clear()
	join_rejected.emit(reason)
	get_tree().call_group("world", "connection_lost")


@rpc("any_peer", "call_remote", "reliable")
func register(p_name: String, p_faction: String, p_class: String, p_evolutions: String, p_wallet: Dictionary = {}, expect_tower: bool = false, p_build: String = "", world_ready: bool = false, p_auth_ticket: String = "", p_appearance: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender):
		return
	if p_build != BUILD_ID:
		_reject_peer(sender, "update_required")
		return
	if expect_tower != tower:
		_reject_peer(sender, "tower_wrong_mode" if expect_tower else "war_wrong_mode")
		return
	var auth_wallet_addr := ""
	var enforced_name := p_name
	if require_auth:
		var auth_res := AuthTicket.verify(p_auth_ticket, _auth_secret, BUILD_ID)
		if not bool(auth_res.get("ok", false)):
			_reject_peer(sender, str(auth_res.get("error", "auth_invalid")))
			return
		auth_wallet_addr = str(auth_res.get("wallet", ""))
		enforced_name = str(auth_res.get("name", ""))
		var existing_peer := int(_wallet_peers.get(auth_wallet_addr, 0))
		if existing_peer > 0 and existing_peer != sender and is_peer_connected(existing_peer):
			_reject_peer(sender, "already_online")
			return
	if tower and players.size() >= TowerData.MAX_PLAYERS and not players.has(sender):
		_reject_peer(sender, "tower_full")
		return
	var clean_name := enforced_name.strip_edges().substr(0, 16)
	if clean_name.is_empty():
		clean_name = "Player%d" % sender
	var faction := p_faction if FACTIONS.has(p_faction) else "aethor"
	var class_code := SkillData.normalize_class(p_class)
	if require_auth and not auth_wallet_addr.is_empty():
		_peer_wallets[sender] = auth_wallet_addr
		_wallet_peers[auth_wallet_addr] = sender
	players[sender] = {
		"name": clean_name,
		"faction": faction,
		"class": class_code,
		"evolutions": SkillData.sanitize_evolutions(class_code, p_evolutions),
		"appearance": CharacterAppearance.sanitize(p_appearance),
	}
	if require_auth:
		var saved: Dictionary = _account_wallets.get(auth_wallet_addr, {})
		_wallets[sender] = _sanitize_wallet(saved)
		if is_peer_live(sender):
			_push_wallet(sender)
	else:
		_adopt_wallet(sender, p_wallet)
	if is_peer_connected(sender):
		join_accepted_rpc.rpc_id(sender)
	if world_ready:
		_finish_peer_ready(sender)


@rpc("any_peer", "call_remote", "reliable")
func client_world_ready() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_finish_peer_ready(sender)


func flush_pending_ready_peers() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var queued := _pending_ready_peers.keys()
	_pending_ready_peers.clear()
	for id in queued:
		_finish_peer_ready(int(id))


func _finish_peer_ready(sender: int) -> void:
	if not is_peer_connected(sender) or not players.has(sender):
		return
	var world := _world_node()
	if world == null:
		_pending_ready_peers[sender] = true
		return
	_pending_ready_peers.erase(sender)
	if ready_peers.has(sender):
		return
	ready_peers[sender] = true
	_sync_players()
	for npc_id in npcs:
		var npc: Dictionary = npcs[npc_id]
		sync_npc.rpc_id(sender, int(npc_id), str(npc["name"]), str(npc["faction"]), str(npc["class"]), npc.get("extra", {}))
	_push_wallet(sender)
	print("[game] peer %d world_ready players=%d" % [sender, players.size()])
	_apply_peer_wan_timeout(sender)
	if world.has_method("on_peer_world_ready"):
		world.on_peer_world_ready(sender)
	if tower:
		recompute_perfect_party()
		var entry: Dictionary = players.get(sender, {})
		record_tower_floor(str(entry.get("name", "")), tower_floor, str(entry.get("class", "paladin")), players.size(), tower_perfect_party)
		push_tower_state()
		if is_peer_live(sender):
			sync_tower_rank.rpc_id(sender, TowerRank.sorted_entries(tower_records))
		if world.has_method("on_tower_player_joined"):
			world.on_tower_player_joined(sender)
	else:
		if is_peer_live(sender):
			sync_match.rpc_id(sender, score["aethor"], score["drakhar"], seconds_left, match_phase,
				end_winner, end_reason, sim_clock)
			sync_relic.rpc_id(sender, control, contested, holder)


## Server only: push the roster to every ready client.
func _sync_players() -> void:
	if not multiplayer.is_server():
		return
	for peer_id in live_peers():
		sync_players.rpc_id(peer_id, players)


@rpc("authority", "call_remote", "reliable")
func sync_players(roster: Dictionary) -> void:
	players = roster
	players_changed.emit()


## 1-click local helmet / face toggle from the in-game HUD or hotkey H.
## Works offline in Campo Solo / solo Tower and syncs live over ENet online.
func toggle_local_helmet() -> bool:
	my_appearance = CharacterAppearance.sanitize(my_appearance)
	var next_hidden := not bool(my_appearance["hide_helmet"])
	my_appearance["hide_helmet"] = next_hidden
	var my_id := 1 if preview else (multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1)
	if players.has(my_id):
		var entry: Dictionary = players[my_id]
		var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", my_appearance))
		app["hide_helmet"] = next_hidden
		entry["appearance"] = app
		players[my_id] = entry
	_apply_helmet_to_pawns(my_id, next_hidden)
	if not preview and is_client_connected():
		request_toggle_helmet.rpc_id(1, next_hidden)
	appearance_changed.emit(my_id)
	return next_hidden


@rpc("any_peer", "call_remote", "reliable")
func request_toggle_helmet(hide_helmet: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender) or not players.has(sender):
		return
	var clean_hide := bool(hide_helmet)
	var entry: Dictionary = players[sender]
	var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", {}))
	app["hide_helmet"] = clean_hide
	entry["appearance"] = app
	players[sender] = entry
	_apply_helmet_to_pawns(sender, clean_hide)
	for peer_id in live_peers():
		sync_player_helmet.rpc_id(peer_id, sender, clean_hide)


@rpc("authority", "call_remote", "reliable")
func sync_player_helmet(peer_id: int, hide_helmet: bool) -> void:
	var clean_hide := bool(hide_helmet)
	if players.has(peer_id):
		var entry: Dictionary = players[peer_id]
		var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", {}))
		app["hide_helmet"] = clean_hide
		entry["appearance"] = app
		players[peer_id] = entry
	if not is_server and multiplayer.multiplayer_peer != null and peer_id == multiplayer.get_unique_id():
		my_appearance = CharacterAppearance.sanitize(my_appearance)
		my_appearance["hide_helmet"] = clean_hide
	_apply_helmet_to_pawns(peer_id, clean_hide)
	appearance_changed.emit(peer_id)


func _apply_helmet_to_pawns(peer_id: int, hide_helmet: bool) -> void:
	for node in get_tree().get_nodes_in_group("players"):
		if node == null or not is_instance_valid(node):
			continue
		var is_owner := (preview and not bool(node.get("is_mob")) and not bool(node.get("is_clone"))) \
			or (int(node.get("owner_id")) == peer_id) \
			or (bool(node.get("is_clone")) and int(node.get("clone_owner_id")) == peer_id)
		if is_owner and node.has_method("set_helmet_hidden"):
			node.set_helmet_hidden(hide_helmet)


## --- Safe pawn & projectile lifecycle + state RPCs --------------------------

func broadcast_spawn_pawn(spec: Dictionary, target_peer: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	if target_peer > 0:
		if is_peer_live(target_peer):
			sync_spawn_pawn.rpc_id(target_peer, spec)
		return
	for peer_id in live_peers():
		sync_spawn_pawn.rpc_id(peer_id, spec)


@rpc("authority", "call_remote", "reliable")
func sync_spawn_pawn(spec: Dictionary) -> void:
	var world := _world_node()
	if world != null and world.has_method("spawn_remote_pawn"):
		world.spawn_remote_pawn(spec)


func broadcast_despawn_pawn(pawn_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_despawn_pawn.rpc_id(peer_id, pawn_id)


@rpc("authority", "call_remote", "reliable")
func sync_despawn_pawn(pawn_id: int) -> void:
	var world := _world_node()
	if world != null and world.has_method("despawn_remote_pawn"):
		world.despawn_remote_pawn(pawn_id)


func broadcast_pawn_snap(pawn_id: int, pos: Vector3, yaw: float, travel_kind: String = "") -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_snap.rpc_id(peer_id, pawn_id, sim_clock, pos, yaw, travel_kind)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_snap(pawn_id: int, server_t: float, pos: Vector3, yaw: float, travel_kind: String = "") -> void:
	_net_clock_offset = NetInterp.update_clock_offset(_net_clock_offset, _net_clock_has, _local_time(), server_t)
	_net_clock_has = true
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_net_state(server_t, pos, yaw, Vector3.ZERO, false, true, travel_kind)


func _broadcast_pawn_states() -> void:
	var peers := live_peers()
	if peers.is_empty():
		return
	var batch: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var pawn := node as CharacterBody3D
		if pawn == null:
			continue
		batch.append([int(pawn.owner_id), pawn.position, float(pawn.rotation.y), pawn.velocity, bool(pawn.sprint_intent)])
	if batch.is_empty():
		return
	for peer_id in peers:
		sync_pawn_states.rpc_id(peer_id, sim_clock, batch)


@rpc("authority", "call_remote", "unreliable_ordered")
func sync_pawn_states(server_t: float, batch: Array) -> void:
	_net_clock_offset = NetInterp.update_clock_offset(_net_clock_offset, _net_clock_has, _local_time(), server_t)
	_net_clock_has = true
	var world := _world_node()
	if world == null:
		return
	var root: Node = world.get("players_root")
	if root == null:
		return
	for row in batch:
		if not (row is Array) or (row as Array).size() < 5:
			continue
		var entry: Array = row
		var pawn := root.get_node_or_null(str(int(entry[0]))) as CharacterBody3D
		if pawn != null and is_instance_valid(pawn) and not pawn.is_queued_for_deletion():
			pawn.apply_net_state(server_t, entry[1], float(entry[2]), entry[3], bool(entry[4]), false)


func broadcast_pawn_vitals(pawn_id: int, hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_vitals.rpc_id(peer_id, pawn_id, hp, mp, is_alive, invuln_until, max_hp, max_mp)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_vitals(pawn_id: int, hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_vitals(hp, mp, is_alive, invuln_until, max_hp, max_mp)


func broadcast_pawn_status(pawn_id: int, flags: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_status.rpc_id(peer_id, pawn_id, flags)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_status(pawn_id: int, flags: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_status(flags)


func broadcast_pawn_statuses(pawn_id: int, active: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_statuses.rpc_id(peer_id, pawn_id, active)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_statuses(pawn_id: int, active: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_statuses(active)


func broadcast_pawn_swing(attacker_id: int, hit_ids: Array, hps: Dictionary, swing_pos: Vector3, swing_yaw: float, variant: int, bleeds: Array, crits: Array, killeds: Array) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_swing.rpc_id(peer_id, attacker_id, hit_ids, hps, swing_pos, swing_yaw, variant, bleeds, crits, killeds)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_swing(attacker_id: int, hit_ids: Array, hps: Dictionary, swing_pos: Vector3, swing_yaw: float, variant: int, bleeds: Array, crits: Array, killeds: Array) -> void:
	var atk := _pawn_node(attacker_id)
	if atk != null:
		atk.apply_sync_swing(hit_ids, hps, swing_pos, swing_yaw, variant, bleeds, crits, killeds)


func broadcast_pawn_cast_anim(caster_id: int, slot: int, fx_ctx: Dictionary = {}) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_cast_anim.rpc_id(peer_id, caster_id, slot, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_cast_anim(caster_id: int, slot: int, fx_ctx: Dictionary = {}) -> void:
	var caster := _pawn_node(caster_id)
	if caster != null:
		caster._play_cast_anim(slot, fx_ctx)


func broadcast_pawn_jump(pawn_id: int, grounded: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_jump.rpc_id(peer_id, pawn_id, grounded)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_jump(pawn_id: int, grounded: bool) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._play_jump_anim(grounded)


func broadcast_pawn_land(pawn_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_land.rpc_id(peer_id, pawn_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_land(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._cut_jump_anim()


func broadcast_pawn_blood(at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_blood.rpc_id(peer_id, at, direction, crit, killed)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_blood(at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	BloodFx.spurt(get_tree(), at, direction, crit, killed)


func send_pawn_hit_event(peer_id: int, pawn_id: int, ev: Dictionary) -> void:
	if is_peer_live(peer_id):
		sync_pawn_hit_event.rpc_id(peer_id, pawn_id, ev)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_hit_event(pawn_id: int, ev: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._on_hit_event(ev)


func broadcast_pawn_telegraph(pawn_id: int, active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_telegraph.rpc_id(peer_id, pawn_id, active, yaw, kind, radius, length, duration, at)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_telegraph(pawn_id: int, active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._set_telegraph(active, yaw, kind, radius, length, duration, at)


func send_pawn_cast(peer_id: int, pawn_id: int, slot: int, ready_at: float) -> void:
	if is_peer_live(peer_id):
		sync_pawn_cast.rpc_id(peer_id, pawn_id, slot, ready_at)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_cast(pawn_id: int, slot: int, ready_at: float) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_cast(slot, ready_at)


func send_pawn_tower_entrance(peer_id: int) -> void:
	if is_peer_live(peer_id):
		sync_pawn_tower_entrance.rpc_id(peer_id, peer_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_tower_entrance(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_tower_entrance()


func send_pawn_potion_refused(peer_id: int, reason: String, sku: String) -> void:
	if is_peer_live(peer_id):
		sync_pawn_potion_refused.rpc_id(peer_id, peer_id, reason, sku)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_potion_refused(pawn_id: int, reason: String, sku: String) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._potion_hint(reason, sku)


func send_pawn_potion_drank(peer_id: int) -> void:
	if is_peer_live(peer_id):
		sync_pawn_potion_drank.rpc_id(peer_id, peer_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_potion_drank(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		AudioDirector.play_pawn("potion_drink", pawn)


## --- Projectile lifecycle + position RPCs -----------------------------------

func next_projectile_id() -> int:
	var id := _next_proj_id
	_next_proj_id += 1
	return id


func next_clone_id() -> int:
	var id := _next_clone_id
	_next_clone_id += 1
	return id


func broadcast_spawn_projectile(proj_id: int, caster_id: int, pos: Vector3, dir: Vector3, speed: float, skill: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_spawn_projectile.rpc_id(peer_id, proj_id, caster_id, pos, dir, speed, skill)


@rpc("authority", "call_remote", "reliable")
func sync_spawn_projectile(proj_id: int, caster_id: int, pos: Vector3, dir: Vector3, speed: float, skill: Dictionary) -> void:
	var world := _world_node()
	if world != null and world.has_method("spawn_remote_projectile"):
		world.spawn_remote_projectile(proj_id, caster_id, pos, dir, speed, skill)


func broadcast_projectile_pos(proj_id: int, pos: Vector3) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_projectile_pos.rpc_id(peer_id, proj_id, pos)


@rpc("authority", "call_remote", "unreliable_ordered")
func sync_projectile_pos(proj_id: int, pos: Vector3) -> void:
	var world := _world_node()
	if world == null:
		return
	var root: Node = world.get("projectiles_root")
	if root == null:
		return
	var proj := root.get_node_or_null(str(proj_id))
	if proj != null and is_instance_valid(proj) and proj.has_method("apply_sync_pos"):
		proj.apply_sync_pos(pos)


func broadcast_despawn_projectile(proj_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_despawn_projectile.rpc_id(peer_id, proj_id)


@rpc("authority", "call_remote", "reliable")
func sync_despawn_projectile(proj_id: int) -> void:
	var world := _world_node()
	if world != null and world.has_method("despawn_remote_projectile"):
		world.despawn_remote_projectile(proj_id)


## --- Client -> Server input RPCs (routed through Game) ----------------------

func send_move(dir: Vector2, sprint: bool, face_id: int) -> void:
	if is_client_connected():
		client_move.rpc_id(1, dir, sprint, face_id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func client_move(dir: Vector2, sprint: bool = false, face_id: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_move(dir, sprint, face_id)


func send_attack(aim_target: int, from_auto: bool) -> void:
	if is_client_connected():
		client_attack.rpc_id(1, aim_target, from_auto)


@rpc("any_peer", "call_remote", "reliable")
func client_attack(aim_target: int = 0, from_auto: bool = false) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_attack(aim_target, from_auto)


func send_cast(slot: int, aim_target: int, aim_yaw: float, aim_x: float, aim_z: float, has_point: bool) -> void:
	if is_client_connected():
		client_cast.rpc_id(1, slot, aim_target, aim_yaw, aim_x, aim_z, has_point)


@rpc("any_peer", "call_remote", "reliable")
func client_cast(slot: int, aim_target: int, aim_yaw: float, aim_x: float = 0.0, aim_z: float = 0.0, has_point: bool = false) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_cast(slot, aim_target, aim_yaw, aim_x, aim_z, has_point)


func send_jump() -> void:
	if is_client_connected():
		client_jump.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func client_jump() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_jump()


func send_potion(index: int) -> void:
	if is_client_connected():
		client_potion.rpc_id(1, index)


@rpc("any_peer", "call_remote", "reliable")
func client_potion(index: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_potion(index)


## Client side: send a chat line through the server.
func send_chat(text: String, to_nation: bool) -> void:
	if not is_client_connected():
		return
	submit_chat.rpc_id(1, text.substr(0, 200), to_nation)


@rpc("any_peer", "call_remote", "reliable")
func submit_chat(text: String, to_nation: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or text.strip_edges().is_empty():
		return
	var info: Dictionary = players[sender]
	for id in live_peers():
		if to_nation and players[id]["faction"] != info["faction"]:
			continue
		receive_chat.rpc_id(id, str(info["name"]), str(info["faction"]), text.strip_edges(), to_nation)


@rpc("authority", "call_remote", "reliable")
func receive_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	chat_received.emit(sender_name, faction, text, to_nation)


## Server only: one system line in the Geral chat. An empty sender marks it.
func system_chat(text: String) -> void:
	if not multiplayer.is_server():
		return
	for id in live_peers():
		receive_chat.rpc_id(id, "", "", text, false)


## Server only: register an NPC identity and tell every ready client.
func register_npc(id: int, p_name: String, p_faction: String, p_class: String, extra: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var entry := {"name": p_name, "faction": p_faction, "class": p_class, "extra": extra.duplicate(true)}
	for key in extra:
		entry[key] = extra[key]
	npcs[id] = entry
	for peer in live_peers():
		sync_npc.rpc_id(peer, id, p_name, p_faction, p_class, extra)


func unregister_npc(id: int) -> void:
	if not multiplayer.is_server():
		return
	if npcs.has(id):
		npcs.erase(id)
	for peer in live_peers():
		sync_remove_npc.rpc_id(peer, id)


@rpc("authority", "call_remote", "reliable")
func sync_npc(id: int, p_name: String, p_faction: String, p_class: String, extra: Dictionary = {}) -> void:
	var entry := {"name": p_name, "faction": p_faction, "class": p_class, "extra": extra.duplicate(true)}
	for key in extra:
		entry[key] = extra[key]
	npcs[id] = entry
	get_tree().call_group("players", "_refresh_info")


@rpc("authority", "call_remote", "reliable")
func sync_remove_npc(id: int) -> void:
	npcs.erase(id)


## Combat side for a faction. Inside Torre Infinita, all player nations share
## one co-op side so heals/buffs work across nations with no friendly fire.
func combat_faction(faction: String) -> String:
	if tower and FACTIONS.has(faction):
		return "tower_party"
	return faction


func are_allies(faction_a: String, faction_b: String) -> bool:
	return combat_faction(faction_a) == combat_faction(faction_b)


func nation_name(code: String) -> String:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return str(row["name"])


func nation_color(code: String) -> Color:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return row["color"]


## --- Per-frame authority ------------------------------------------------------

func _physics_process(delta: float) -> void:
	if preview:
		# Solo preview is its own authority: the clock runs so cooldowns,
		# buffs, pending blasts and the harness read the same simulation time.
		sim_clock += minf(delta, 0.1)
		_resolve_blasts()
		return
	if is_server and multiplayer.is_server():
		_server_frame(minf(delta, 0.1))
	else:
		_client_frame(minf(delta, 0.1))


func _process_pending_kicks() -> void:
	if _pending_kicks.is_empty():
		return
	var due: Array = []
	for pid in _pending_kicks:
		if float(_pending_kicks[pid]) <= sim_clock:
			due.append(int(pid))
	for pid in due:
		_pending_kicks.erase(pid)
		if is_peer_connected(pid):
			multiplayer.multiplayer_peer.disconnect_peer(pid, false)


func _live_pawns() -> Array:
	var out: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			out.append(node)
	return out


## The milestone-2 frame order: movement, swings, casts (M3), respawns,
## statuses (M3), relic, points, time, banner.
func _server_frame(capped: float) -> void:
	sim_clock += capped
	_process_pending_kicks()
	if tower:
		var tower_pawns := _live_pawns()
		var active := not tower_hold
		if active:
			for pawn in tower_pawns:
				pawn._server_move_step(capped, sim_clock, "em_jogo")
		for pawn in tower_pawns:
			pawn._server_swing_step(sim_clock, active)
		for pawn in tower_pawns:
			pawn._server_cast_step(sim_clock, active)
		for pawn in tower_pawns:
			pawn._mob_ai_step(sim_clock, active)
			pawn._clone_ai_step(sim_clock, active)
		if active:
			for pawn in tower_pawns:
				pawn._server_status_step(capped, sim_clock)
		_resolve_projectiles(capped)
		_resolve_blasts()
		_pawn_sync_accum += capped
		if _pawn_sync_accum >= PAWN_SYNC_INTERVAL:
			_pawn_sync_accum = 0.0
			_broadcast_pawn_states()
		_tower_sync_accum += capped
		if _tower_sync_dirty or _tower_sync_accum >= 1.0:
			_tower_sync_accum = 0.0
			_tower_sync_dirty = false
			push_tower_state()
		return
	if match_phase == "aguardando" and _both_poles_present():
		match_phase = "em_jogo"
		print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
		_match_dirty = true
	var pawns := _live_pawns()
	var phase_running := match_phase != "encerrada"

	# 1. Movement of the living, never in the encerrada phase.
	if phase_running:
		for pawn in pawns:
			pawn._server_move_step(capped, sim_clock, match_phase)

	# 2. At most one queued swing per pawn, then at most one queued cast.
	for pawn in pawns:
		pawn._server_swing_step(sim_clock, phase_running)
	for pawn in pawns:
		pawn._server_cast_step(sim_clock, phase_running)

	# 3. Respawns whose deadline arrived (the encerrada phase keeps the dead dead).
	if phase_running:
		for pawn in pawns:
			pawn._server_respawn_step(sim_clock)

	# 3.6 Milestone-3 mobs and Assassin Shadow Clones.
	for pawn in pawns:
		pawn._mob_ai_step(sim_clock, phase_running)
		pawn._clone_ai_step(sim_clock, phase_running)

	# 3.5 Milestone-3 statuses: MP regen, DoT/HoT ticks, expiries.
	for pawn in pawns:
		pawn._server_status_step(capped, sim_clock)

	# 4. In em_jogo: integrate the relic, pay capture and pulse.
	if match_phase == "em_jogo":
		_relic_frame(pawns, capped)

	# 5 + 6. Points beat the clock; otherwise discount the time and re-check.
	if match_phase == "em_jogo":
		var decision := MatchRules.decide(score["aethor"], score["drakhar"], seconds_left, holder)
		if bool(decision["ended"]):
			_end_round(str(decision["winner"]), str(decision["reason"]))
		else:
			seconds_left = maxf(0.0, seconds_left - capped)
			decision = MatchRules.decide(score["aethor"], score["drakhar"], seconds_left, holder)
			if bool(decision["ended"]):
				_end_round(str(decision["winner"]), str(decision["reason"]))

	# 7. The encerrada banner counts down to the next round.
	if match_phase == "encerrada":
		banner_left = maxf(0.0, banner_left - capped)
		if banner_left <= 0.0:
			_reset_round()

	_resolve_projectiles(capped)
	_resolve_blasts()
	_pawn_sync_accum += capped
	if _pawn_sync_accum >= PAWN_SYNC_INTERVAL:
		_pawn_sync_accum = 0.0
		_broadcast_pawn_states()
	_sync_frame(capped)


func _both_poles_present() -> bool:
	var aethor := 0
	var drakhar := 0
	for id in players:
		var faction := str(players[id]["faction"])
		if faction == "aethor":
			aethor += 1
		elif faction == "drakhar":
			drakhar += 1
	return MatchRules.can_start(aethor, drakhar)


func _relic_frame(pawns: Array, capped: float) -> void:
	var aethor_count := 0
	var drakhar_count := 0
	for pawn in pawns:
		if not pawn.alive or pawn.is_clone:
			continue
		if not RelicRules.in_radius(pawn.position):
			continue
		var faction: String = pawn.info.get("faction", "aethor")
		if faction == "aethor":
			aethor_count += 1
		elif faction == "drakhar":
			drakhar_count += 1
	var before := control
	var was_contested := contested
	var was_holder := holder
	control = RelicRules.integrate(control, aethor_count, drakhar_count, capped)
	contested = aethor_count > 0 and drakhar_count > 0
	holder = ""
	if control >= 100.0:
		holder = "aethor"
	elif control <= -100.0:
		holder = "drakhar"
	var award := RelicRules.capture_award(before, control, last_owner)
	last_owner = str(award["last_owner"])
	if int(award["award"]) > 0:
		score[holder] += int(award["award"])
		hold_accum = 0.0
		_match_dirty = true
		system_chat("Relíquia Central capturada pelo %s." % nation_name(holder))
		_relic_dirty = true
	else:
		var tick := RelicRules.hold_tick(hold_accum, capped, holder != "", contested)
		if int(tick["points"]) > 0:
			score[holder] += int(tick["points"])
			_match_dirty = true
		hold_accum = float(tick["accumulator"])
	if not is_equal_approx(before, control) or was_contested != contested or was_holder != holder:
		_relic_dirty = true


func _end_round(winner: String, reason: String) -> void:
	match_phase = "encerrada"
	end_winner = winner
	end_reason = reason
	banner_left = MatchRules.END_BANNER_SECONDS
	print("match: end winner=%s reason=%s score=%d-%d"
		% [winner, reason, score["aethor"], score["drakhar"]])
	if winner == "draw" or reason == "draw":
		system_chat("Fim de rodada: empate.")
	else:
		system_chat("Fim de rodada: vitória do %s (%s)."
			% [nation_name(winner), REASON_TEXT.get(reason, reason)])
	_match_dirty = true


func _reset_round() -> void:
	score = {"aethor": 0, "drakhar": 0}
	control = 0.0
	contested = false
	holder = ""
	last_owner = ""
	hold_accum = 0.0
	seconds_left = match_seconds
	end_winner = ""
	end_reason = ""
	pending_blasts.clear()
	for node in get_tree().get_nodes_in_group("projectiles"):
		var pid := int(node.get("proj_id"))
		if pid > 0:
			broadcast_despawn_projectile(pid)
		node.queue_free()
	for pawn in _live_pawns():
		pawn._server_round_reset(sim_clock)
	system_chat("Nova rodada.")
	if _both_poles_present():
		match_phase = "em_jogo"
		print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
	else:
		match_phase = "aguardando"
	_match_dirty = true
	_relic_dirty = true


## What this process carries into a war or tower. Cooldown crosses the process
## boundary as seconds left, because the two clocks are not the same.
func wallet_payload() -> Dictionary:
	return {
		"gold": gold,
		"potions": potions.duplicate(true),
		"slots": potion_slots.duplicate(),
		"cooldown": maxf(0.0, potion_ready_at - clock()),
		"eth_shards": eth_shards,
		"eth_equipped": eth_equipped.duplicate(true),
		"eth_spares": eth_spares.duplicate(true),
		"safeguards": safeguards,
	}


func _sanitize_wallet(raw: Dictionary) -> Dictionary:
	var pots := {}
	var incoming: Variant = raw.get("potions", {})
	if incoming is Dictionary:
		for id in PotionRules.ORDER:
			var count := clampi(int((incoming as Dictionary).get(id, 0)), 0, POTION_CAP)
			if count > 0:
				pots[id] = count
	var slots := PotionRules.empty_slots()
	var raw_slots: Variant = raw.get("slots", [])
	if raw_slots is Array:
		for i in mini(PotionRules.SHORTCUTS, (raw_slots as Array).size()):
			var id := str((raw_slots as Array)[i])
			if PotionRules.known(id):
				slots[i] = id
	var spares: Array = []
	var raw_spares: Variant = raw.get("eth_spares", [])
	if raw_spares is Array:
		for item in (raw_spares as Array):
			var clean := EthRelicRules.sanitize_relic(item)
			if EthRelicRules.has_relic(clean) and spares.size() < EthRelicRules.MAX_SPARES:
				spares.append(clean)
	return {
		"gold": clampi(int(raw.get("gold", 0)), 0, GOLD_CAP),
		"potions": pots,
		"slots": slots,
		"ready_at": sim_clock + clampf(float(raw.get("cooldown", 0.0)), 0.0, PotionRules.COOLDOWN),
		"eth_shards": clampi(int(raw.get("eth_shards", 0)), 0, EthRelicRules.SHARDS_CAP),
		"eth_equipped": EthRelicRules.sanitize_relic(raw.get("eth_equipped", {})),
		"eth_spares": spares,
		"safeguards": clampi(int(raw.get("safeguards", 0)), 0, EthRelicRules.SAFEGUARD_CAP),
	}


func _adopt_wallet(peer_id: int, raw: Dictionary) -> void:
	_wallets[peer_id] = _sanitize_wallet(raw)
	if is_peer_live(peer_id):
		_push_wallet(peer_id)


func _server_wallet(peer_id: int) -> Dictionary:
	if not _wallets.has(peer_id):
		_wallets[peer_id] = _sanitize_wallet({})
	return _wallets[peer_id]


func _push_wallet(peer_id: int) -> void:
	if not is_peer_live(peer_id) or not _wallets.has(peer_id):
		return
	var w: Dictionary = _wallets[peer_id]
	var left := maxf(0.0, float(w["ready_at"]) - sim_clock)
	var eth_bag := {
		"shards": int(w.get("eth_shards", 0)),
		"equipped": (w.get("eth_equipped", {}) as Dictionary).duplicate(true),
		"spares": (w.get("eth_spares", []) as Array).duplicate(true),
		"safeguards": int(w.get("safeguards", 0)),
	}
	sync_wallet.rpc_id(peer_id, int(w["gold"]), (w["potions"] as Dictionary).duplicate(true), (w["slots"] as Array).duplicate(), left, eth_bag)


@rpc("authority", "call_remote", "reliable")
func sync_wallet(p_gold: int, p_potions: Dictionary, p_slots: Array, cooldown_left: float, eth_bag: Dictionary = {}) -> void:
	gold = clampi(p_gold, 0, GOLD_CAP)
	potions = p_potions.duplicate(true)
	potion_slots = PotionRules.empty_slots()
	for i in mini(PotionRules.SHORTCUTS, p_slots.size()):
		var id := str(p_slots[i])
		potion_slots[i] = id if PotionRules.known(id) else ""
	potion_ready_at = clock() + maxf(0.0, cooldown_left)
	if not eth_bag.is_empty():
		eth_shards = clampi(int(eth_bag.get("shards", eth_shards)), 0, EthRelicRules.SHARDS_CAP)
		eth_equipped = EthRelicRules.sanitize_relic(eth_bag.get("equipped", {}))
		var clean_spares: Array = []
		var raw_spares: Variant = eth_bag.get("spares", [])
		if raw_spares is Array:
			for item in (raw_spares as Array):
				var clean := EthRelicRules.sanitize_relic(item)
				if EthRelicRules.has_relic(clean) and clean_spares.size() < EthRelicRules.MAX_SPARES:
					clean_spares.append(clean)
		eth_spares = clean_spares
		safeguards = clampi(int(eth_bag.get("safeguards", safeguards)), 0, EthRelicRules.SAFEGUARD_CAP)
	wallet_changed.emit()


## Current equipped ETH Relic for a player pawn (active across Tower, Field, and War).
func pawn_eth_relic(pawn_id: int) -> Dictionary:
	if preview:
		return eth_equipped.duplicate(true) if pawn_id == 1 else {}
	if is_server and multiplayer.is_server():
		if _wallets.has(pawn_id):
			return (_wallets[pawn_id].get("eth_equipped", {}) as Dictionary).duplicate(true)
		return {}
	if multiplayer.multiplayer_peer != null and pawn_id == multiplayer.get_unique_id():
		return eth_equipped.duplicate(true)
	return {}


func broadcast_pawn_eth(pawn_id: int, relic: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_eth.rpc_id(peer_id, pawn_id, relic.duplicate(true))


@rpc("authority", "call_remote", "reliable")
func sync_pawn_eth(pawn_id: int, relic: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(EthRelicRules.sanitize_relic(relic), false)


func _refresh_local_pawn_eth() -> void:
	var pawn := _pawn_with_camera()
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(eth_equipped, true)


func _refresh_server_pawn_eth(peer_id: int, relic: Dictionary) -> void:
	var pawn := _pawn_node(peer_id)
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(relic, true)
	broadcast_pawn_eth(peer_id, relic)


## Ethereum Knowledge Quest: forge a +0 ETH Relic from 10 ETH Shards + 20 Gold.
func forge_eth_relic() -> String:
	if eth_shards < EthRelicRules.SHARDS_TO_FORGE:
		return "shards"
	if gold < EthRelicRules.FORGE_GOLD:
		return "gold"
	if EthRelicRules.has_relic(eth_equipped) and eth_spares.size() >= EthRelicRules.MAX_SPARES:
		return "bag_full"
	if preview:
		eth_shards -= EthRelicRules.SHARDS_TO_FORGE
		gold -= EthRelicRules.FORGE_GOLD
		var forged := EthRelicRules.new_relic(0, "")
		if not EthRelicRules.has_relic(eth_equipped):
			eth_equipped = forged
			_refresh_local_pawn_eth()
		else:
			eth_spares.append(forged)
		wallet_changed.emit()
		return ""
	if tower and is_client_connected():
		server_forge_eth.rpc_id(1)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_forge_eth() -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	if int(w["eth_shards"]) < EthRelicRules.SHARDS_TO_FORGE or int(w["gold"]) < EthRelicRules.FORGE_GOLD:
		_push_wallet(sender)
		return
	if EthRelicRules.has_relic(eq) and sp.size() >= EthRelicRules.MAX_SPARES:
		_push_wallet(sender)
		return
	w["eth_shards"] = int(w["eth_shards"]) - EthRelicRules.SHARDS_TO_FORGE
	w["gold"] = int(w["gold"]) - EthRelicRules.FORGE_GOLD
	var forged := EthRelicRules.new_relic(0, "")
	if not EthRelicRules.has_relic(eq):
		w["eth_equipped"] = forged
		_refresh_server_pawn_eth(sender, forged)
	else:
		sp.append(forged)
	_push_wallet(sender)


## Equip a spare ETH Relic by index, or pass -1 to unequip into spares.
func equip_eth_relic(spare_index: int) -> String:
	if preview:
		if spare_index < 0:
			if not EthRelicRules.has_relic(eth_equipped):
				return "none"
			if eth_spares.size() >= EthRelicRules.MAX_SPARES:
				return "bag_full"
			eth_spares.append(eth_equipped.duplicate(true))
			eth_equipped = {}
		else:
			if spare_index >= eth_spares.size():
				return "index"
			var chosen: Dictionary = eth_spares[spare_index]
			eth_spares.remove_at(spare_index)
			if EthRelicRules.has_relic(eth_equipped):
				eth_spares.append(eth_equipped.duplicate(true))
			eth_equipped = chosen.duplicate(true)
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		return ""
	if tower and is_client_connected():
		server_equip_eth.rpc_id(1, spare_index)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_equip_eth(spare_index: int) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	if spare_index < 0:
		if not EthRelicRules.has_relic(eq) or sp.size() >= EthRelicRules.MAX_SPARES:
			_push_wallet(sender)
			return
		sp.append(eq.duplicate(true))
		w["eth_equipped"] = {}
	else:
		if spare_index >= sp.size():
			_push_wallet(sender)
			return
		var chosen: Dictionary = sp[spare_index]
		sp.remove_at(spare_index)
		if EthRelicRules.has_relic(eq):
			sp.append(eq.duplicate(true))
		w["eth_equipped"] = chosen.duplicate(true)
	_refresh_server_pawn_eth(sender, w["eth_equipped"])
	_push_wallet(sender)


## Acquire one SLETH Safeguard Seal (in-session Ouro stand-in for future SLETH hook).
func buy_safeguard() -> String:
	if gold < EthRelicRules.SAFEGUARD_GOLD:
		return "gold"
	if safeguards >= EthRelicRules.SAFEGUARD_CAP:
		return "cap"
	if preview:
		gold -= EthRelicRules.SAFEGUARD_GOLD
		safeguards = mini(EthRelicRules.SAFEGUARD_CAP, safeguards + 1)
		wallet_changed.emit()
		return ""
	if tower and is_client_connected():
		server_buy_safeguard.rpc_id(1)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_buy_safeguard() -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	if int(w["gold"]) < EthRelicRules.SAFEGUARD_GOLD or int(w["safeguards"]) >= EthRelicRules.SAFEGUARD_CAP:
		_push_wallet(sender)
		return
	w["gold"] = int(w["gold"]) - EthRelicRules.SAFEGUARD_GOLD
	w["safeguards"] = mini(EthRelicRules.SAFEGUARD_CAP, int(w["safeguards"]) + 1)
	_push_wallet(sender)


## Attempt to refine the currently equipped ETH Relic by +1 (up to +20).
func refine_eth_relic(use_safeguard: bool = false) -> String:
	if not EthRelicRules.has_relic(eth_equipped):
		return "none"
	var cur := EthRelicRules.refine_level(eth_equipped)
	if cur >= EthRelicRules.MAX_REFINE:
		return "max"
	var g_cost := EthRelicRules.refine_gold_cost(cur)
	var s_cost := EthRelicRules.refine_shard_cost(cur)
	if gold < g_cost:
		return "gold"
	if eth_shards < s_cost:
		return "shards"
	var protect := use_safeguard and EthRelicRules.refine_band(cur) == "break" and safeguards > 0
	if preview:
		gold -= g_cost
		eth_shards -= s_cost
		var res := EthRelicRules.resolve_refine(eth_equipped, _eth_rng.randf(), protect)
		if bool(res["safeguard_used"]):
			safeguards = maxi(0, safeguards - 1)
		eth_equipped = res["relic"]
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		var outcome := str(res["outcome"])
		if bool(res["awakened"]):
			outcome = "awakened"
		eth_refine_feedback.emit(outcome, cur, EthRelicRules.refine_level(eth_equipped))
		return ""
	if tower and is_client_connected():
		server_refine_eth.rpc_id(1, use_safeguard)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_refine_eth(use_safeguard: bool = false) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	if not EthRelicRules.has_relic(eq):
		_push_wallet(sender)
		return
	var cur := EthRelicRules.refine_level(eq)
	if cur >= EthRelicRules.MAX_REFINE:
		_push_wallet(sender)
		return
	var g_cost := EthRelicRules.refine_gold_cost(cur)
	var s_cost := EthRelicRules.refine_shard_cost(cur)
	if int(w["gold"]) < g_cost or int(w["eth_shards"]) < s_cost:
		_push_wallet(sender)
		return
	var protect := use_safeguard and EthRelicRules.refine_band(cur) == "break" and int(w["safeguards"]) > 0
	w["gold"] = int(w["gold"]) - g_cost
	w["eth_shards"] = int(w["eth_shards"]) - s_cost
	var res := EthRelicRules.resolve_refine(eq, _eth_rng.randf(), protect)
	if bool(res["safeguard_used"]):
		w["safeguards"] = maxi(0, int(w["safeguards"]) - 1)
	w["eth_equipped"] = res["relic"]
	_refresh_server_pawn_eth(sender, w["eth_equipped"])
	_push_wallet(sender)
	var outcome := str(res["outcome"])
	if bool(res["awakened"]):
		outcome = "awakened"
	if is_peer_live(sender):
		sync_eth_refine_result.rpc_id(sender, outcome, cur, EthRelicRules.refine_level(w["eth_equipped"]))


@rpc("authority", "call_remote", "reliable")
func sync_eth_refine_result(outcome: String, from_refine: int, to_refine: int) -> void:
	eth_refine_feedback.emit(outcome, from_refine, to_refine)


## Choose or reroll the Element on an awakened (+7+) ETH Relic.
func set_eth_element(element: String) -> String:
	if not EthRelicRules.is_valid_element(element):
		return "element"
	if not EthRelicRules.can_awaken_element(eth_equipped):
		return "locked"
	var current_el := EthRelicRules.relic_element(eth_equipped)
	if current_el == element:
		return "same"
	var is_reroll := not current_el.is_empty()
	if is_reroll:
		if gold < EthRelicRules.REROLL_GOLD:
			return "gold"
		if eth_shards < EthRelicRules.REROLL_SHARDS:
			return "shards"
	if preview:
		if is_reroll:
			gold -= EthRelicRules.REROLL_GOLD
			eth_shards -= EthRelicRules.REROLL_SHARDS
		eth_equipped["element"] = element
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		return ""
	if tower and is_client_connected():
		server_set_eth_element.rpc_id(1, element)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_set_eth_element(element: String) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not EthRelicRules.is_valid_element(element):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	if not EthRelicRules.can_awaken_element(eq):
		_push_wallet(sender)
		return
	var current_el := EthRelicRules.relic_element(eq)
	if current_el == element:
		_push_wallet(sender)
		return
	var is_reroll := not current_el.is_empty()
	if is_reroll:
		if int(w["gold"]) < EthRelicRules.REROLL_GOLD or int(w["eth_shards"]) < EthRelicRules.REROLL_SHARDS:
			_push_wallet(sender)
			return
		w["gold"] = int(w["gold"]) - EthRelicRules.REROLL_GOLD
		w["eth_shards"] = int(w["eth_shards"]) - EthRelicRules.REROLL_SHARDS
	eq["element"] = element
	w["eth_equipped"] = eq
	_refresh_server_pawn_eth(sender, eq)
	_push_wallet(sender)


## Rare ETH Shard drop from a slain Infinity Tower mob.
func grant_eth_shard(at: Vector3, amount: int, winner_id: int, killer_name: String = "") -> void:
	var winner := GoldRules.winner(winner_id)
	if amount <= 0 or winner == 0:
		return
	if preview:
		if winner == 1:
			eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + amount)
			wallet_changed.emit()
			eth_shard_looted.emit(amount)
			var who := killer_name if not killer_name.is_empty() else my_name
			chat_received.emit("", "", Locale.line(lang, "eth_drop_chat") % who, false)
		_present_eth_shard_drop(at, amount, winner)
		return
	if is_server and multiplayer.is_server():
		if players.has(winner):
			var w := _server_wallet(winner)
			w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w["eth_shards"]) + amount)
			_push_wallet(winner)
			var who := str((players[winner] as Dictionary).get("name", killer_name))
			system_chat(Locale.line(lang, "eth_drop_chat") % who)
		for peer_id in live_peers():
			sync_eth_shard_drop.rpc_id(peer_id, at, amount, winner)


@rpc("authority", "call_remote", "reliable")
func sync_eth_shard_drop(at: Vector3, amount: int, winner_id: int) -> void:
	if _drop_is_mine(winner_id):
		eth_shard_looted.emit(amount)
	_present_eth_shard_drop(at, amount, winner_id)


func _present_eth_shard_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var home: Node3D = null
	if _drop_is_mine(winner_id):
		home = _pawn_with_camera()
	LootFx.shard_beam(get_tree(), at, amount, home)
	AudioDirector.play_at("floor_reward", at)


func request_tower_ascend() -> void:
	if tower and is_client_connected():
		client_ascend_tower.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func client_ascend_tower() -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var world := _world_node()
	if world != null and world.has_method("server_try_ascend_tower"):
		world.server_try_ascend_tower(sender)


## Preview spends locally; multiplayer Tower routes through the server.
func buy_potion(sku: String, count: int) -> String:
	if not PotionRules.known(sku) or not (count in GoldRules.BUNDLE_COUNTS):
		return "sku"
	var price := GoldRules.bundle_price(int(PotionRules.sku(sku)["price"]), count)
	if preview:
		if gold < price:
			return "gold"
		gold -= price
		potions[sku] = mini(POTION_CAP, int(potions.get(sku, 0)) + count)
		var slot := PotionRules.auto_slot(potion_slots, sku)
		if slot >= 0 and str(potion_slots[slot]).is_empty():
			potion_slots[slot] = sku
		wallet_changed.emit()
		return ""
	if tower and is_client_connected():
		if gold < price:
			return "gold"
		server_buy_potion.rpc_id(1, sku, count)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_buy_potion(sku: String, count: int) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if not PotionRules.known(sku) or not (count in GoldRules.BUNDLE_COUNTS):
		return
	var wallet := _server_wallet(sender)
	var price := GoldRules.bundle_price(int(PotionRules.sku(sku)["price"]), count)
	if int(wallet["gold"]) < price:
		_push_wallet(sender)
		return
	wallet["gold"] = int(wallet["gold"]) - price
	var pots: Dictionary = wallet["potions"]
	pots[sku] = mini(POTION_CAP, int(pots.get(sku, 0)) + count)
	var slots: Array = wallet["slots"]
	var slot := PotionRules.auto_slot(slots, sku)
	if slot >= 0 and str(slots[slot]).is_empty():
		slots[slot] = sku
	_push_wallet(sender)


## Put a sku on a shortcut, or clear it. The same sku leaves its old key.
func assign_potion(index: int, sku: String) -> void:
	if index < 0 or index >= PotionRules.SHORTCUTS:
		return
	if not sku.is_empty() and not PotionRules.known(sku):
		return
	if preview:
		for i in potion_slots.size():
			if str(potion_slots[i]) == sku and not sku.is_empty():
				potion_slots[i] = ""
		potion_slots[index] = sku
		wallet_changed.emit()
		return
	if tower and is_client_connected():
		server_assign_potion.rpc_id(1, index, sku)


@rpc("any_peer", "call_remote", "reliable")
func server_assign_potion(index: int, sku: String) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or index < 0 or index >= PotionRules.SHORTCUTS:
		return
	if not sku.is_empty() and not PotionRules.known(sku):
		return
	var wallet := _server_wallet(sender)
	var slots: Array = wallet["slots"]
	for i in slots.size():
		if str(slots[i]) == sku and not sku.is_empty():
			slots[i] = ""
	slots[index] = sku
	_push_wallet(sender)


func drink_local(pawn: Node, index: int) -> String:
	var wallet := {
		"potions": potions,
		"slots": potion_slots,
		"ready_at": potion_ready_at,
	}
	var reason := _drink_wallet(wallet, pawn, index, clock(), false)
	potion_ready_at = float(wallet["ready_at"])
	if reason == "":
		wallet_changed.emit()
		AudioDirector.play_pawn("potion_drink", pawn)
	return reason


func drink_authoritative(peer_id: int, pawn: Node, index: int) -> String:
	if not (is_server and multiplayer.is_server()):
		return "closed"
	var wallet := _server_wallet(peer_id)
	var reason := _drink_wallet(wallet, pawn, index, sim_clock, true)
	if reason == "":
		_push_wallet(peer_id)
		send_pawn_potion_drank(peer_id)
	return reason


func _drink_wallet(wallet: Dictionary, pawn: Node, index: int, now: float, _syncing: bool) -> String:
	var slots: Array = wallet["slots"]
	if index < 0 or index >= slots.size():
		return "empty"
	var sku := str(slots[index])
	var pots: Dictionary = wallet["potions"]
	var count := int(pots.get(sku, 0))
	if sku.is_empty() or count <= 0:
		return "empty"
	var reason := PotionRules.can_drink(pawn.state, sku, now, float(wallet.get("ready_at", 0.0)))
	if reason != "":
		return reason
	var gained := PotionRules.restore(pawn.state, sku)
	if gained <= 0:
		return "full"
	if count <= 1:
		pots.erase(sku)
	else:
		pots[sku] = count - 1
	wallet["ready_at"] = now + PotionRules.COOLDOWN
	var kind := str(PotionRules.sku(sku).get("kind", "hp"))
	if kind == "mp":
		pawn._emit_hit_event(int(pawn.owner_id), {"mp_restore": gained, "attacker_id": int(pawn.owner_id), "direct": false})
	else:
		pawn._emit_hit_event(int(pawn.owner_id), {"heal": gained, "attacker_id": int(pawn.owner_id), "direct": false})
	if pawn.has_method("_sync_vitals"):
		pawn._sync_vitals(now)
	return ""


## Last-hit gold. Preview credits the solo pawn. A war server credits the
## killer's wallet and tells every screen to play the burst.
func grant_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var winner := GoldRules.winner(winner_id)
	if amount <= 0 or winner == 0:
		return
	if preview:
		if winner == 1:
			gold = mini(GOLD_CAP, gold + amount)
			wallet_changed.emit()
		_present_drop(at, amount, winner)
		return
	if is_server and multiplayer.is_server():
		if players.has(winner):
			var wallet := _server_wallet(winner)
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + amount)
			_push_wallet(winner)
		for peer_id in live_peers():
			sync_gold_drop.rpc_id(peer_id, at, amount, winner)


@rpc("authority", "call_remote", "reliable")
func sync_gold_drop(at: Vector3, amount: int, winner_id: int) -> void:
	_present_drop(at, amount, winner_id)


func _present_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var home: Node3D = null
	if _drop_is_mine(winner_id):
		home = _pawn_with_camera()
	CoinFx.burst(get_tree(), at, amount, home)
	AudioDirector.play_at("coin_pickup", at)


func _drop_is_mine(winner_id: int) -> bool:
	if preview:
		return winner_id == 1
	if multiplayer.multiplayer_peer == null:
		return false
	return winner_id == multiplayer.get_unique_id()


func _pawn_with_camera() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("players"):
		if node.get("arm") != null:
			return node
	return null


## Floor-clear gold: solo pays local pawn, multiplayer Tower pays every player inside.
func grant_tower_clear_gold(at: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	if preview:
		grant_drop(at, amount, 1)
		return
	if is_server and multiplayer.is_server():
		for id in players:
			var wallet := _server_wallet(int(id))
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + amount)
			_push_wallet(int(id))
		for peer_id in live_peers():
			sync_tower_clear_gold.rpc_id(peer_id, at, amount)


@rpc("authority", "call_remote", "reliable")
func sync_tower_clear_gold(at: Vector3, amount: int) -> void:
	var home := _pawn_with_camera()
	CoinFx.burst(get_tree(), at, amount, home)
	AudioDirector.play_at("coin_pickup", at)


## Kill credit: the chat line for a death, by name.
## A fresh solo tower visit: floor 1, level 1, empty EXP.
func begin_tower() -> void:
	tower = true
	preview = true
	is_server = false
	_tower_closing = false
	tower_hold = true
	tower_stairs_open = false
	tower_floor = 1
	tower_level = 1
	tower_exp = 0
	tower_perfect_party = false
	record_party_floor()


## Death ends the visit. The highest floor stays on the session leaderboard.
func end_tower() -> void:
	if _tower_closing:
		return
	_tower_closing = true
	if preview and tower:
		record_party_floor()
	if not preview and not is_server and multiplayer.multiplayer_peer != null:
		close_peer()
		players.clear()
		npcs.clear()
	tower = false
	preview = false
	tower_hold = false
	tower_stairs_open = false
	tower_floor = 1
	tower_level = 1
	tower_exp = 0
	tower_perfect_party = false
	var tree := get_tree()
	if tree != null:
		tree.call_deferred("change_scene_to_file", "res://scenes/main.tscn")


## Recompute the 6-class Perfect Party (+20% HP & MP) flag.
func recompute_perfect_party() -> bool:
	var classes: Array = []
	if preview:
		classes.append(my_class)
	else:
		for id in players:
			classes.append(str(players[id].get("class", "paladin")))
	var next := tower and TowerData.is_perfect_party(classes)
	if next == tower_perfect_party:
		return false
	tower_perfect_party = next
	_tower_sync_dirty = true
	tower_state_changed.emit()
	var world := _world_node()
	if world != null and world.has_method("refresh_tower_player"):
		world.call_deferred("refresh_tower_player")
	if next:
		record_party_floor()
	if is_server and multiplayer.is_server():
		push_tower_state()
	return true


## Record one player's reached floor and broadcast when on a server.
func record_tower_floor(p_name: String, floor_n: int, class_code: String, party_size: int = 1, perfect: bool = false) -> void:
	if not TowerRank.record(tower_records, p_name, floor_n, class_code, party_size, perfect):
		return
	tower_rank_changed.emit()
	if is_server and multiplayer.is_server():
		var entries := TowerRank.sorted_entries(tower_records)
		for peer_id in live_peers():
			sync_tower_rank.rpc_id(peer_id, entries)


## Record every active party member's reached floor.
func record_party_floor() -> void:
	if not tower:
		return
	if preview:
		record_tower_floor(my_name, tower_floor, my_class, 1, false)
		return
	if not (is_server and multiplayer.is_server()) or players.is_empty():
		return
	var changed := false
	var count := players.size()
	for id in players:
		var entry: Dictionary = players[id]
		if TowerRank.record(tower_records, str(entry.get("name", "")), tower_floor, str(entry.get("class", "paladin")), count, tower_perfect_party):
			changed = true
	if changed:
		tower_rank_changed.emit()
		var entries := TowerRank.sorted_entries(tower_records)
		for peer_id in live_peers():
			sync_tower_rank.rpc_id(peer_id, entries)


func push_tower_state(peer_id: int = 0) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	if peer_id > 0:
		if is_peer_live(peer_id):
			sync_tower_state.rpc_id(peer_id, tower_floor, tower_level, tower_exp, tower_hold, tower_perfect_party, sim_clock, tower_stairs_open)
	else:
		for pid in live_peers():
			sync_tower_state.rpc_id(pid, tower_floor, tower_level, tower_exp, tower_hold, tower_perfect_party, sim_clock, tower_stairs_open)


@rpc("authority", "call_remote", "reliable")
func sync_tower_state(p_floor: int, p_level: int, p_exp: int, p_hold: bool, p_perfect: bool, p_clock: float, p_stairs_open: bool = false) -> void:
	tower = true
	tower_floor = maxi(1, p_floor)
	tower_level = maxi(1, p_level)
	tower_exp = maxi(0, p_exp)
	tower_hold = p_hold
	tower_stairs_open = p_stairs_open
	tower_perfect_party = p_perfect
	c_sim_clock = p_clock
	c_phase = "em_jogo"
	tower_state_changed.emit()


func broadcast_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float, peer_id: int = 0) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	if peer_id > 0:
		if is_peer_live(peer_id):
			sync_tower_card.rpc_id(peer_id, mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)
	else:
		for pid in live_peers():
			sync_tower_card.rpc_id(pid, mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)


@rpc("authority", "call_remote", "reliable")
func sync_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float) -> void:
	get_tree().call_group("world", "apply_remote_tower_card", mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)


@rpc("authority", "call_remote", "reliable")
func sync_tower_rank(entries: Array) -> void:
	if TowerRank.merge(tower_records, entries):
		tower_rank_changed.emit()


## Bank EXP. A level-up rescales every Tower pawn and leaves the remainder.
func add_tower_exp(amount: int) -> void:
	if not tower or amount <= 0:
		return
	var before := tower_level
	var granted := TowerData.grant(tower_level, tower_exp, amount)
	tower_level = int(granted["level"])
	tower_exp = int(granted["exp"])
	_tower_sync_dirty = true
	if tower_level == before:
		if is_server and multiplayer.is_server():
			push_tower_state()
		return
	var world := _world_node()
	if world != null and world.has_method("refresh_tower_player"):
		world.refresh_tower_player()
	if is_server and multiplayer.is_server():
		push_tower_state()


func report_kill(killer_name: String, victim_name: String) -> void:
	if preview:
		chat_received.emit("", "", "%s abateu %s." % [killer_name, victim_name], false)
		return
	if not multiplayer.is_server():
		return
	for id in live_peers():
		receive_chat.rpc_id(id, "", "", "%s abateu %s." % [killer_name, victim_name], false)


## --- Projectiles and blasts (milestone 3) -----------------------------------

func _resolve_projectiles(capped: float) -> void:
	for node in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node._server_flight(capped, sim_clock)


func _resolve_blasts() -> void:
	if pending_blasts.is_empty():
		return
	var due: Array = []
	for blast in pending_blasts:
		if float(blast["at"]) <= sim_clock:
			due.append(blast)
	for blast in due:
		pending_blasts.erase(blast)
		_detonate_blast(blast)


func _detonate_blast(blast: Dictionary) -> void:
	var center: Vector3 = blast["pos"]
	var caster_id := int(blast["caster_id"])
	var caster_name := str(blast.get("caster_name", "?"))
	var caster_faction := str(blast.get("caster_faction", "aethor"))
	for pawn in _live_pawns():
		if pawn.owner_id == caster_id or not pawn.alive or pawn._is_bystander():
			continue
		if are_allies(str(pawn.info.get("faction", "aethor")), caster_faction):
			continue
		if Vector2(pawn.position.x - center.x, pawn.position.z - center.z).length() > float(blast["radius"]):
			continue
		var amount := SkillEngine.roll_int(pawn.rng, blast["bounds"])
		for node in _live_pawns():
			if int(node.owner_id) == caster_id and node.has_method("tower_outgoing"):
				amount = node.tower_outgoing(amount)
				break
		var result: Dictionary = SkillEngine.damage(pawn.rng, {}, caster_id, pawn.state, amount, "physical", sim_clock, true)
		pawn.after_damage(caster_name, result, caster_id, center)


## Announce a pending Explosive Arrow blast so every viewer sees its pulsing
## ground circle during the delay window.
func announce_blast(pos: Vector3, radius: float, delay: float) -> void:
	if preview:
		AimIndicator.spawn_blast_pending(get_tree(), pos, radius, delay)
	elif multiplayer.is_server():
		for peer_id in live_peers():
			sync_blast_pending.rpc_id(peer_id, pos, radius, delay)


@rpc("authority", "call_remote", "reliable")
func sync_blast_pending(pos: Vector3, radius: float, delay: float) -> void:
	AimIndicator.spawn_blast_pending(get_tree(), pos, radius, delay)


## The ground circle an area skill leaves at its resolution point. A tag
## replaces the previous mark of that name (the armed trap).
func announce_area(pos: Vector3, radius: float, seconds: float, tag := "", skill_key := "", fx_ctx: Dictionary = {}) -> void:
	if radius <= 0.0 or seconds <= 0.0:
		return
	if preview:
		_apply_area_fx(pos, radius, seconds, tag, skill_key, fx_ctx)
	elif multiplayer.is_server():
		for peer_id in live_peers():
			sync_area_mark.rpc_id(peer_id, pos, radius, seconds, tag, skill_key, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_area_mark(pos: Vector3, radius: float, seconds: float, tag: String, skill_key: String = "", fx_ctx: Dictionary = {}) -> void:
	_apply_area_fx(pos, radius, seconds, tag, skill_key, fx_ctx)


func _apply_area_fx(pos: Vector3, radius: float, seconds: float, tag: String, skill_key: String, fx_ctx: Dictionary) -> void:
	AimIndicator.spawn_area_mark(get_tree(), pos, radius, seconds, tag)
	var ctx := fx_ctx.duplicate()
	ctx["duration"] = seconds
	ctx["tag"] = tag
	var cf := str(ctx.get("caster_faction", ""))
	if not cf.is_empty():
		ctx["hostile"] = not are_allies(cf, my_faction)
	FxLibrary.spawn_zone(get_tree(), skill_key, pos, radius, ctx)


## Visual-only impact announcement (explosive trap detonation, placed ground blasts).
func announce_impact(pos: Vector3, skill_key: String, fx_ctx: Dictionary = {}) -> void:
	if preview:
		FxLibrary.spawn_impact(get_tree(), skill_key, pos, fx_ctx)
	elif multiplayer.is_server():
		for peer_id in live_peers():
			sync_impact_fx.rpc_id(peer_id, pos, skill_key, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_impact_fx(pos: Vector3, skill_key: String, fx_ctx: Dictionary = {}) -> void:
	FxLibrary.spawn_impact(get_tree(), skill_key, pos, fx_ctx)


func clear_area(tag: String) -> void:
	if tag.is_empty():
		return
	if preview:
		AimIndicator.clear_area_mark(get_tree(), tag)
	elif multiplayer.is_server():
		for peer_id in live_peers():
			sync_clear_area.rpc_id(peer_id, tag)


@rpc("authority", "call_remote", "reliable")
func sync_clear_area(tag: String) -> void:
	AimIndicator.clear_area_mark(get_tree(), tag)


## --- Sync ---------------------------------------------------------------------

func _sync_frame(capped: float) -> void:
	var peers := live_peers()
	_match_sync_accum += capped
	if _match_sync_accum >= 1.0 or _match_dirty:
		_match_sync_accum = 0.0
		_match_dirty = false
		for peer_id in peers:
			sync_match.rpc_id(peer_id, score["aethor"], score["drakhar"], seconds_left, match_phase,
				end_winner, end_reason, sim_clock)
	_relic_sync_accum += capped
	if _relic_dirty or _relic_sync_accum >= 0.1:
		_relic_sync_accum = 0.0
		_relic_dirty = false
		for peer_id in peers:
			sync_relic.rpc_id(peer_id, control, contested, holder)


@rpc("authority", "call_remote", "reliable")
func sync_match(p_aethor: int, p_drakhar: int, p_seconds_left: float, p_phase: String,
		p_winner: String, p_reason: String, p_clock: float) -> void:
	var phase_before := c_phase
	c_score = {"aethor": p_aethor, "drakhar": p_drakhar}
	c_seconds_left = p_seconds_left
	c_phase = p_phase
	c_end_winner = p_winner
	c_end_reason = p_reason
	c_sim_clock = p_clock
	if phase_before != p_phase and p_phase == "encerrada":
		c_banner_left = MatchRules.END_BANNER_SECONDS


@rpc("authority", "call_remote", "reliable")
func sync_relic(p_control: float, p_contested: bool, p_holder: String) -> void:
	c_control = p_control
	c_contested = p_contested
	c_holder = p_holder


## Client-side clock and banner extrapolation between sync packets.
func _client_frame(capped: float) -> void:
	c_sim_clock += capped
	if c_phase == "em_jogo":
		c_seconds_left = maxf(0.0, c_seconds_left - capped)
	elif c_phase == "encerrada":
		c_banner_left = maxf(0.0, c_banner_left - capped)


## The clock every cooldown bar and the HUD use on a client.
func clock() -> float:
	if preview:
		return sim_clock
	return sim_clock if (is_server and multiplayer.is_server()) else c_sim_clock
