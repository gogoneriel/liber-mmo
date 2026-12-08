extends Node
## Autoload "Game": owns the multiplayer peer, the room roster, chat and the
## authoritative match state — the simulation clock, the phases, the scores,
## the Relíquia Central and the round flow (milestone 2), plus the shared
## frame that drives pawn combat and statuses (milestone 3). Clients mirror
## the synced state and never simulate damage, capture or time.

const PORT := 7777
const MAX_PLAYERS := 32
## Display names and colors live in docs/design/vision.md. These codes stay.
const NATIONS := {
	"aethor": {"name": "Arbone", "color": Color(0.25, 0.5, 1.0)},
	"drakhar": {"name": "Rocket", "color": Color(0.95, 0.48, 0.12)},
	"uni": {"name": "Uni", "color": Color(0.96, 0.45, 0.7)},
	## Training dummies: a color and a tag name, not a nation — never in
	## FACTIONS, never selectable, never a relic pole or a banner winner.
	"mob": {"name": "Boneco", "color": Color(0.55, 0.15, 0.15)},
}
const FACTIONS := ["aethor", "drakhar", "uni"]
const REASON_TEXT := {
	"points": "limite de pontos",
	"time": "tempo esgotado",
	"relic": "relíquia na mão",
	"draw": "placar igual, relíquia neutra",
}

signal players_changed
signal chat_received(sender_name: String, faction: String, text: String, to_nation: bool)

var is_server := false
var autotest := false
## Solo battlefield view from the menu. No peer, so the window always has a camera.
var preview := false
## Torre Infinita: the same solo field, with floors instead of the war dummies.
var tower := false
var tower_floor := 1
var tower_level := 1
var tower_exp := 0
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
var server_address := "127.0.0.1"
## peer id -> { "name": String, "faction": String, "class": String }
var players := {}
## Server-known NPC identities (training dummies), same shape as a roster
## entry. The server registers them and every client mirrors them here.
var npcs := {}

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


func start_server() -> Error:
	preview = false
	tower = false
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
	tower = false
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


func _on_peer_connected(_id: int) -> void:
	# The roster entry only exists once the client registers (name/faction).
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if players.has(id):
		players.erase(id)
	_sync_players()
	_match_dirty = true
	get_tree().call_group("world", "despawn_player", id)


func _on_connected_to_server() -> void:
	register.rpc_id(1, my_name, my_faction, my_class, my_evolutions)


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
func register(p_name: String, p_faction: String, p_class: String, p_evolutions: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var clean_name := p_name.strip_edges().substr(0, 16)
	if clean_name.is_empty():
		clean_name = "Player%d" % sender
	var faction := p_faction if FACTIONS.has(p_faction) else "aethor"
	var class_code := SkillData.normalize_class(p_class)
	players[sender] = {
		"name": clean_name,
		"faction": faction,
		"class": class_code,
		"evolutions": SkillData.sanitize_evolutions(class_code, p_evolutions),
	}
	_sync_players()
	# The dummy identities precede the spawner packet on the same ordered
	# channel, so a fresh client builds the right gear and tag on arrival.
	for npc_id in npcs:
		var npc: Dictionary = npcs[npc_id]
		sync_npc.rpc_id(sender, int(npc_id), str(npc["name"]), str(npc["faction"]), str(npc["class"]))
	# The spawner's copies of the dummies still started on the fallback
	# class, so their state mirrors are stale until the first change: push
	# each dummy's authoritative vitals, flags and position to this peer.
	get_tree().call_group("world", "push_npc_state", sender)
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
		receive_chat.rpc_id(id, str(info["name"]), str(info["faction"]), text.strip_edges(), to_nation)


@rpc("authority", "call_remote", "reliable")
func receive_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	chat_received.emit(sender_name, faction, text, to_nation)


## Server only: one system line in the Geral chat. An empty sender marks it.
func system_chat(text: String) -> void:
	if not multiplayer.is_server():
		return
	for id in players:
		receive_chat.rpc_id(id, "", "", text, false)


## Server only: register an NPC identity and tell every connected client.
func register_npc(id: int, p_name: String, p_faction: String, p_class: String) -> void:
	if not multiplayer.is_server():
		return
	npcs[id] = {"name": p_name, "faction": p_faction, "class": p_class}
	for peer in players:
		sync_npc.rpc_id(int(peer), id, p_name, p_faction, p_class)


@rpc("authority", "call_remote", "reliable")
func sync_npc(id: int, p_name: String, p_faction: String, p_class: String) -> void:
	npcs[id] = {"name": p_name, "faction": p_faction, "class": p_class}
	# The spawner state can land before this identity does, so the NPC pawns
	# built with the default info need one refresh to wear their real faces.
	get_tree().call_group("players", "_refresh_info")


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


## The milestone-2 frame order: movement, swings, casts (M3), respawns,
## statuses (M3), relic, points, time, banner.
func _server_frame(capped: float) -> void:
	sim_clock += capped
	if match_phase == "aguardando" and _both_poles_present():
		match_phase = "em_jogo"
		print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
		_match_dirty = true
	var pawns := get_tree().get_nodes_in_group("players")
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

	# 3.6 Milestone-3 mobs: face and queue a Golpe at nearby players; the
	# swing step on the next frame enforces the 0.8 s cooldown and the arc.
	for pawn in pawns:
		pawn._mob_ai_step(sim_clock, phase_running)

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
		if not pawn.alive:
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
		node.queue_free()
	for pawn in get_tree().get_nodes_in_group("players"):
		pawn._server_round_reset(sim_clock)
	system_chat("Nova rodada.")
	if _both_poles_present():
		match_phase = "em_jogo"
		print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
	else:
		match_phase = "aguardando"
	_match_dirty = true
	_relic_dirty = true


## Kill credit: the chat line for a death, by name.
## A fresh tower visit: floor 1, level 1, empty EXP.
func begin_tower() -> void:
	tower = true
	preview = true
	is_server = false
	_tower_closing = false
	tower_hold = true
	tower_floor = 1
	tower_level = 1
	tower_exp = 0


## Death ends the visit. The menu is the only record, and it starts over.
func end_tower() -> void:
	if _tower_closing:
		return
	_tower_closing = true
	tower = false
	preview = false
	tower_hold = false
	tower_floor = 1
	tower_level = 1
	tower_exp = 0
	var tree := get_tree()
	if tree != null:
		tree.call_deferred("change_scene_to_file", "res://scenes/main.tscn")


## Bank EXP. A level-up rescales the solo pawn and leaves the remainder.
func add_tower_exp(amount: int) -> void:
	if not tower or amount <= 0:
		return
	var before := tower_level
	var granted := TowerData.grant(tower_level, tower_exp, amount)
	tower_level = int(granted["level"])
	tower_exp = int(granted["exp"])
	if tower_level == before:
		return
	var world := get_tree().get_first_node_in_group("world")
	if world != null and world.has_method("refresh_tower_player"):
		world.refresh_tower_player()


func report_kill(killer_name: String, victim_name: String) -> void:
	if preview:
		chat_received.emit("", "", "%s abateu %s." % [killer_name, victim_name], false)
		return
	if not multiplayer.is_server():
		return
	for id in players:
		receive_chat.rpc_id(id, "", "", "%s abateu %s." % [killer_name, victim_name], false)


## --- Projectiles and blasts (milestone 3) -----------------------------------

func _resolve_projectiles(capped: float) -> void:
	for node in get_tree().get_nodes_in_group("projectiles"):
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
	for pawn in get_tree().get_nodes_in_group("players"):
		if pawn.owner_id == caster_id or not pawn.alive:
			continue
		if str(pawn.info.get("faction", "aethor")) == caster_faction:
			continue
		if Vector2(pawn.position.x - center.x, pawn.position.z - center.z).length() > float(blast["radius"]):
			continue
		var amount := SkillEngine.roll_int(pawn.rng, blast["bounds"])
		if tower:
			for node in get_tree().get_nodes_in_group("players"):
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
		sync_blast_pending.rpc(pos, radius, delay)


@rpc("authority", "call_remote", "reliable")
func sync_blast_pending(pos: Vector3, radius: float, delay: float) -> void:
	AimIndicator.spawn_blast_pending(get_tree(), pos, radius, delay)


## The ground circle an area skill leaves at its resolution point. A tag
## replaces the previous mark of that name (the armed trap).
func announce_area(pos: Vector3, radius: float, seconds: float, tag := "", skill_key := "") -> void:
	if radius <= 0.0 or seconds <= 0.0:
		return
	if preview:
		AimIndicator.spawn_area_mark(get_tree(), pos, radius, seconds, tag)
		FxLibrary.spawn_zone(get_tree(), skill_key, pos, radius)
	elif multiplayer.is_server():
		sync_area_mark.rpc(pos, radius, seconds, tag, skill_key)


@rpc("authority", "call_remote", "reliable")
func sync_area_mark(pos: Vector3, radius: float, seconds: float, tag: String, skill_key: String = "") -> void:
	AimIndicator.spawn_area_mark(get_tree(), pos, radius, seconds, tag)
	FxLibrary.spawn_zone(get_tree(), skill_key, pos, radius)


func clear_area(tag: String) -> void:
	if tag.is_empty():
		return
	if preview:
		AimIndicator.clear_area_mark(get_tree(), tag)
	elif multiplayer.is_server():
		sync_clear_area.rpc(tag)


@rpc("authority", "call_remote", "reliable")
func sync_clear_area(tag: String) -> void:
	AimIndicator.clear_area_mark(get_tree(), tag)


## --- Sync ---------------------------------------------------------------------

func _sync_frame(capped: float) -> void:
	_match_sync_accum += capped
	if _match_sync_accum >= 1.0 or _match_dirty:
		_match_sync_accum = 0.0
		_match_dirty = false
		sync_match.rpc(score["aethor"], score["drakhar"], seconds_left, match_phase,
			end_winner, end_reason, sim_clock)
	_relic_sync_accum += capped
	if _relic_dirty or _relic_sync_accum >= 0.1:
		_relic_sync_accum = 0.0
		_relic_dirty = false
		sync_relic.rpc(control, contested, holder)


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
