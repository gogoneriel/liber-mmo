extends Node
## Autoload "Game": owns the multiplayer peer, the room roster, chat and the
## relic objective state. The server is authoritative for all of it.

const PORT := 7777
const MAX_PLAYERS := 32
## Display names and colors live in docs/design/vision.md. These codes stay.
const NATIONS := {
	"aethor": {"name": "Arbone", "color": Color(0.25, 0.5, 1.0)},
	"drakhar": {"name": "Rocket", "color": Color(0.95, 0.48, 0.12)},
	"uni": {"name": "Uni", "color": Color(0.96, 0.45, 0.7)},
}
const FACTIONS := ["aethor", "drakhar", "uni"]

signal players_changed
signal chat_received(sender_name: String, faction: String, text: String, to_nation: bool)

var is_server := false
var autotest := false
## Solo battlefield view from the menu. No peer, so the window always has a camera.
var preview := false
var my_name := "Ralph"
var my_faction := "aethor"
var server_address := "127.0.0.1"
## peer id -> { "name": String, "faction": String }
var players := {}


func start_server() -> Error:
	preview = false
	is_server = true
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[game] server listening on port %d" % PORT)
	return OK


func start_client(address: String) -> Error:
	preview = false
	server_address = address
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	print("[game] connecting to %s:%d" % [address, PORT])
	return OK


func _on_peer_connected(id: int) -> void:
	# The roster entry only exists once the client registers (name/faction).
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if players.has(id):
		players.erase(id)
	_sync_players()
	get_tree().call_group("world", "despawn_player", id)


func _on_connected_to_server() -> void:
	register.rpc_id(1, my_name, my_faction)


func _on_connection_failed() -> void:
	print("[game] connection failed")
	multiplayer.multiplayer_peer = null
	get_tree().call_group("world", "connection_lost")


func _on_server_disconnected() -> void:
	print("[game] server disconnected")
	players.clear()
	players_changed.emit()
	get_tree().call_group("world", "connection_lost")


@rpc("any_peer", "call_remote", "reliable")
func register(p_name: String, p_faction: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var clean_name := p_name.strip_edges().substr(0, 16)
	if clean_name.is_empty():
		clean_name = "Player%d" % sender
	var faction := p_faction if FACTIONS.has(p_faction) else "aethor"
	players[sender] = {"name": clean_name, "faction": faction}
	_sync_players()
	get_tree().call_group("world", "spawn_player", sender)


## Server only: push the roster to every client.
func _sync_players() -> void:
	if not multiplayer.is_server():
		return
	sync_players.rpc(players)


@rpc("authority", "call_remote", "reliable")
func sync_players(roster: Dictionary) -> void:
	players = roster
	players_changed.emit()


## Client side: send a chat line through the server.
func send_chat(text: String, to_nation: bool) -> void:
	if multiplayer.multiplayer_peer == null:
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
	for id in players:
		if to_nation and players[id]["faction"] != info["faction"]:
			continue
		receive_chat.rpc_id(id, info["name"], info["faction"], text.strip_edges(), to_nation)


@rpc("authority", "call_remote", "reliable")
func receive_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	chat_received.emit(sender_name, faction, text, to_nation)


func nation_name(code: String) -> String:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return str(row["name"])


func nation_color(code: String) -> Color:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return row["color"]


## Share of Arbone among connected players (0..1). The counts are the three nations.
func relic_share() -> Dictionary:
	var arbone := 0
	var rocket := 0
	var uni := 0
	for id in players:
		var faction := str(players[id]["faction"])
		if faction == "aethor":
			arbone += 1
		elif faction == "uni":
			uni += 1
		else:
			rocket += 1
	var total := arbone + rocket + uni
	return {
		"blue": float(arbone) / float(total) if total > 0 else 0.5,
		"blue_count": arbone,
		"red_count": rocket,
		"uni_count": uni,
	}
