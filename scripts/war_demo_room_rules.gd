class_name WarDemoRoomRules
extends RefCounted
## Pure waiting-room & match lifecycle rules for the dedicated Castle War Demo
## server (UDP 7780, `--server --war-demo`):
##   - Phases: "lobby" (in-castle waiting room, PvP paused), "running" (active
##     first-to-3-relics battle), "ended" (recap with Return to Room / Play Again).
##   - Automatic round-robin nation balancing:
##       * 1-2 players: Rocket (drakhar) vs Arbone (aethor) for fair 1v1.
##       * 3+ players: round-robin across Rocket, Arbone, and Uni (max 1 diff).
##   - Room leader (first player in, fails over in join order) can click
##     "Iniciar Agora" with 1+ players; 2+ Ready players start a 30s auto-start
##     countdown (instant launch when all 2+ players are Ready).
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const PHASE_LOBBY := "lobby"
const PHASE_RUNNING := "running"
const PHASE_ENDED := "ended"

const MIN_AUTO_PLAYERS := 2
const READY_COUNTDOWN_SEC := 30.0
const TWO_PLAYER_NATIONS := ["drakhar", "aethor"]
const THREE_PLAYER_NATIONS := ["drakhar", "aethor", "uni"]


static func create_state() -> Dictionary:
	return {
		"phase": PHASE_LOBBY,
		"leader_id": 0,
		"countdown": -1.0,
		"players": {},
		"join_order": [],
		"winner": "",
	}


static func sanitize_state(raw: Variant) -> Dictionary:
	var out := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	var ph := str(d.get("phase", PHASE_LOBBY))
	if ph != PHASE_LOBBY and ph != PHASE_RUNNING and ph != PHASE_ENDED:
		ph = PHASE_LOBBY
	out["phase"] = ph
	out["leader_id"] = int(d.get("leader_id", 0))
	out["countdown"] = float(d.get("countdown", -1.0))
	out["winner"] = str(d.get("winner", ""))
	var players := {}
	if typeof(d.get("players")) == TYPE_DICTIONARY:
		for k in (d["players"] as Dictionary).keys():
			var pid := int(k)
			var entry: Variant = (d["players"] as Dictionary)[k]
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var ed: Dictionary = entry
			var nat := str(ed.get("nation", "drakhar"))
			if not THREE_PLAYER_NATIONS.has(nat):
				nat = "drakhar"
			players[pid] = {
				"id": pid,
				"name": str(ed.get("name", "Hero")),
				"class": str(ed.get("class", "paladin")),
				"nation": nat,
				"ready": bool(ed.get("ready", false)),
				"kills": maxi(0, int(ed.get("kills", 0))),
				"deaths": maxi(0, int(ed.get("deaths", 0))),
			}
	out["players"] = players
	var order: Array = []
	if typeof(d.get("join_order")) == TYPE_ARRAY:
		for item in (d["join_order"] as Array):
			var pid := int(item)
			if players.has(pid) and not order.has(pid):
				order.append(pid)
	for pid in players.keys():
		if not order.has(int(pid)):
			order.append(int(pid))
	out["join_order"] = order
	if order.is_empty():
		out["leader_id"] = 0
	elif not players.has(int(out["leader_id"])):
		out["leader_id"] = int(order[0])
	return out


## Compute round-robin balanced nations for a join-ordered list of peer IDs.
## 1-2 players split Rocket vs Arbone; 3+ split evenly across Rocket, Arbone, Uni.
static func balance_nations(join_order: Array) -> Dictionary:
	var assigned := {}
	var pool: Array = TWO_PLAYER_NATIONS if join_order.size() <= 2 else THREE_PLAYER_NATIONS
	for i in join_order.size():
		var pid := int(join_order[i])
		assigned[pid] = str(pool[i % pool.size()])
	return assigned


static func _apply_lobby_balance(st: Dictionary) -> void:
	var order: Array = st["join_order"]
	var assigned := balance_nations(order)
	var players: Dictionary = st["players"]
	for pid in assigned.keys():
		if players.has(pid):
			var p: Dictionary = players[pid]
			p["nation"] = str(assigned[pid])
			players[pid] = p
	st["players"] = players


## Pick the smallest nation when someone joins mid-match so running games stay balanced.
static func _smallest_nation_for_running(players: Dictionary) -> String:
	var counts := {"drakhar": 0, "aethor": 0, "uni": 0}
	for pid in players.keys():
		var nat := str((players[pid] as Dictionary).get("nation", "drakhar"))
		if counts.has(nat):
			counts[nat] = int(counts[nat]) + 1
	var pool: Array = TWO_PLAYER_NATIONS if players.size() < 2 else THREE_PLAYER_NATIONS
	var best := str(pool[0])
	var best_count := 999999
	for nat in pool:
		var c := int(counts[nat])
		if c < best_count:
			best_count = c
			best = str(nat)
	return best


static func add_player(raw_state: Dictionary, peer_id: int, player_name: String, class_code: String) -> Dictionary:
	var st := sanitize_state(raw_state)
	var players: Dictionary = st["players"]
	var order: Array = st["join_order"]
	if not order.has(peer_id):
		order.append(peer_id)
	var nat := _smallest_nation_for_running(players)
	players[peer_id] = {
		"id": peer_id,
		"name": player_name.strip_edges().substr(0, 16) if not player_name.strip_edges().is_empty() else "Hero",
		"class": class_code,
		"nation": nat,
		"ready": false,
		"kills": 0,
		"deaths": 0,
	}
	st["players"] = players
	st["join_order"] = order
	if int(st["leader_id"]) == 0 or not players.has(int(st["leader_id"])):
		st["leader_id"] = int(order[0])
	if str(st["phase"]) == PHASE_LOBBY:
		_apply_lobby_balance(st)
	return st


static func remove_player(raw_state: Dictionary, peer_id: int) -> Dictionary:
	var st := sanitize_state(raw_state)
	var players: Dictionary = st["players"]
	var order: Array = st["join_order"]
	players.erase(peer_id)
	order.erase(peer_id)
	st["players"] = players
	st["join_order"] = order
	if order.is_empty():
		st["leader_id"] = 0
		st["countdown"] = -1.0
		st["phase"] = PHASE_LOBBY
		st["winner"] = ""
		return st
	if int(st["leader_id"]) == peer_id or not players.has(int(st["leader_id"])):
		st["leader_id"] = int(order[0])
	if str(st["phase"]) == PHASE_LOBBY:
		_apply_lobby_balance(st)
		if ready_count(st) < MIN_AUTO_PLAYERS:
			st["countdown"] = -1.0
	return st


static func set_ready(raw_state: Dictionary, peer_id: int, is_ready: bool) -> Dictionary:
	var st := sanitize_state(raw_state)
	if str(st["phase"]) != PHASE_LOBBY:
		return st
	var players: Dictionary = st["players"]
	if not players.has(peer_id):
		return st
	var p: Dictionary = players[peer_id]
	p["ready"] = is_ready
	players[peer_id] = p
	st["players"] = players
	if ready_count(st) < MIN_AUTO_PLAYERS:
		st["countdown"] = -1.0
	return st


static func ready_count(raw_state: Dictionary) -> int:
	var count := 0
	var players: Dictionary = raw_state.get("players", {})
	for pid in players.keys():
		if bool((players[pid] as Dictionary).get("ready", false)):
			count += 1
	return count


static func can_leader_start(raw_state: Dictionary, requester_id: int) -> Dictionary:
	var st := sanitize_state(raw_state)
	if str(st["phase"]) != PHASE_LOBBY:
		return {"ok": false, "error": "not_in_lobby"}
	var players: Dictionary = st["players"]
	if players.is_empty():
		return {"ok": false, "error": "room_empty"}
	if int(st["leader_id"]) != requester_id:
		return {"ok": false, "error": "leader_only"}
	return {"ok": true, "error": ""}


static func start_match(raw_state: Dictionary) -> Dictionary:
	var st := sanitize_state(raw_state)
	_apply_lobby_balance(st)
	var players: Dictionary = st["players"]
	for pid in players.keys():
		var p: Dictionary = players[pid]
		p["kills"] = 0
		p["deaths"] = 0
		p["ready"] = false
		players[pid] = p
	st["players"] = players
	st["phase"] = PHASE_RUNNING
	st["countdown"] = -1.0
	st["winner"] = ""
	return st


static func end_match(raw_state: Dictionary, winner_nation: String) -> Dictionary:
	var st := sanitize_state(raw_state)
	st["phase"] = PHASE_ENDED
	st["winner"] = winner_nation if THREE_PLAYER_NATIONS.has(winner_nation) else ""
	st["countdown"] = -1.0
	return st


static func return_to_lobby(raw_state: Dictionary) -> Dictionary:
	var st := sanitize_state(raw_state)
	st["phase"] = PHASE_LOBBY
	st["winner"] = ""
	st["countdown"] = -1.0
	var players: Dictionary = st["players"]
	for pid in players.keys():
		var p: Dictionary = players[pid]
		p["ready"] = false
		players[pid] = p
	st["players"] = players
	_apply_lobby_balance(st)
	return st


static func record_kd(raw_state: Dictionary, killer_id: int, victim_id: int) -> Dictionary:
	var st := sanitize_state(raw_state)
	var players: Dictionary = st["players"]
	if killer_id != 0 and killer_id != victim_id and players.has(killer_id):
		var kp: Dictionary = players[killer_id]
		kp["kills"] = int(kp.get("kills", 0)) + 1
		players[killer_id] = kp
	if victim_id != 0 and players.has(victim_id):
		var vp: Dictionary = players[victim_id]
		vp["deaths"] = int(vp.get("deaths", 0)) + 1
		players[victim_id] = vp
	st["players"] = players
	return st


## Tick lobby ready countdown. Returns {"state": Dictionary, "auto_start": bool, "changed": bool}.
static func step_lobby(raw_state: Dictionary, delta: float) -> Dictionary:
	var st := sanitize_state(raw_state)
	if str(st["phase"]) != PHASE_LOBBY:
		return {"state": st, "auto_start": false, "changed": false}
	var players: Dictionary = st["players"]
	var total := players.size()
	var ready := ready_count(st)
	var before_cd := float(st["countdown"])
	if total >= MIN_AUTO_PLAYERS and ready == total:
		return {"state": st, "auto_start": true, "changed": true}
	if ready >= MIN_AUTO_PLAYERS:
		var next_cd := READY_COUNTDOWN_SEC if before_cd < 0.0 else maxf(0.0, before_cd - maxf(0.0, delta))
		st["countdown"] = next_cd
		if next_cd <= 0.0:
			return {"state": st, "auto_start": true, "changed": true}
		return {"state": st, "auto_start": false, "changed": not is_equal_approx(next_cd, before_cd)}
	if before_cd >= 0.0:
		st["countdown"] = -1.0
		return {"state": st, "auto_start": false, "changed": true}
	return {"state": st, "auto_start": false, "changed": false}
