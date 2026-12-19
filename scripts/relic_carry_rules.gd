class_name RelicCarryRules
extends RefCounted
## Pure state machine for the Castle Battle Capture-the-Relic loop shared by
## Solo Preview, Demo War Room (UDP 7780), and real ZONE_WAR:
##   - 1 Central Relic spawns at the Main Square altar (0, base_y, 0).
##   - Center pickup requires 10.0s uncontested channeling inside the pickup ring;
##     damage to the channeler, leaving the ring, or enemy presence interrupts it.
##   - Carrier gains a huge round golden shine, moves at 85% speed (no sprint),
##     and cannot enter or remain in stealth (Vanish / Fade / Predator blocked).
##   - Killing the carrier drops the relic at their death spot (20s auto-return
##     to center if uncollected); picking a dropped relic from the floor takes
##     5.0s uncontested channeling (same interrupt rules).
##   - Stepping into own nation's outer base altar ring delivers the relic for
##     +1 point (delivery-only scoring; kills tracked for KDA/tie-breaks only).
##   - First nation to 3 deliveries wins immediately (WIN_DELIVERIES = 3).
##   - Respawn is 5.0s at own nation's outer base with a 4.0s spawn shield.
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const NATIONS := ["drakhar", "aethor", "uni"]

const STATE_CENTER := "center"
const STATE_CARRIED := "carried"
const STATE_DROPPED := "dropped"
const STATE_RESPAWNING := "respawning"

const CENTER_CHANNEL_SEC := 10.0
const FLOOR_CHANNEL_SEC := 5.0
const DROP_RETURN_SEC := 20.0
const RESPAWN_DELAY_SEC := 5.0

const CENTER_PICKUP_RADIUS := 5.5
const FLOOR_PICKUP_RADIUS := 4.0
const BASE_DELIVERY_RADIUS := WarCastleLayout.BASE_ALTAR_RADIUS

const CARRIER_SPEED_MULT := 0.85
const WIN_DELIVERIES := 3
const WAR_RESPAWN_SEC := 5.0
const SPAWN_SHIELD_SEC := 4.0


static func valid_nation(nation: String) -> bool:
	return NATIONS.has(nation)


static func empty_nation_ints() -> Dictionary:
	return {"drakhar": 0, "aethor": 0, "uni": 0}


static func create_state(base_y: float = 0.0) -> Dictionary:
	return {
		"state": STATE_CENTER,
		"pos": Vector3(0.0, base_y, 0.0),
		"base_y": base_y,
		"carrier_id": 0,
		"carrier_name": "",
		"carrier_nation": "",
		"channel_peer_id": 0,
		"channel_name": "",
		"channel_nation": "",
		"channel_elapsed": 0.0,
		"channel_duration": CENTER_CHANNEL_SEC,
		"contested": false,
		"drop_timer": 0.0,
		"respawn_timer": 0.0,
		"scores": empty_nation_ints(),
		"kills": empty_nation_ints(),
		"winner": "",
	}


static func sanitize_state(raw: Variant) -> Dictionary:
	var out := create_state(0.0)
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	var base_y := float(d.get("base_y", 0.0))
	out["base_y"] = base_y
	var st := str(d.get("state", STATE_CENTER))
	if st != STATE_CENTER and st != STATE_CARRIED and st != STATE_DROPPED and st != STATE_RESPAWNING:
		st = STATE_CENTER
	out["state"] = st
	var p: Variant = d.get("pos", Vector3(0.0, base_y, 0.0))
	out["pos"] = p if p is Vector3 else Vector3(0.0, base_y, 0.0)
	out["carrier_id"] = int(d.get("carrier_id", 0))
	out["carrier_name"] = str(d.get("carrier_name", ""))
	var cn := str(d.get("carrier_nation", ""))
	out["carrier_nation"] = cn if valid_nation(cn) else ""
	out["channel_peer_id"] = int(d.get("channel_peer_id", 0))
	out["channel_name"] = str(d.get("channel_name", ""))
	var chn := str(d.get("channel_nation", ""))
	out["channel_nation"] = chn if valid_nation(chn) else ""
	var dur := float(d.get("channel_duration", CENTER_CHANNEL_SEC))
	if dur <= 0.0:
		dur = CENTER_CHANNEL_SEC
	out["channel_duration"] = dur
	out["channel_elapsed"] = clampf(float(d.get("channel_elapsed", 0.0)), 0.0, dur)
	out["contested"] = bool(d.get("contested", false))
	out["drop_timer"] = clampf(float(d.get("drop_timer", 0.0)), 0.0, DROP_RETURN_SEC)
	out["respawn_timer"] = clampf(float(d.get("respawn_timer", 0.0)), 0.0, RESPAWN_DELAY_SEC)
	var sc := empty_nation_ints()
	if typeof(d.get("scores")) == TYPE_DICTIONARY:
		for n in NATIONS:
			sc[n] = maxi(0, int((d["scores"] as Dictionary).get(n, 0)))
	out["scores"] = sc
	var kl := empty_nation_ints()
	if typeof(d.get("kills")) == TYPE_DICTIONARY:
		for n in NATIONS:
			kl[n] = maxi(0, int((d["kills"] as Dictionary).get(n, 0)))
	out["kills"] = kl
	var win := str(d.get("winner", ""))
	out["winner"] = win if valid_nation(win) else ""
	return out


static func is_carrier(raw_state: Dictionary, peer_id: int) -> bool:
	return peer_id != 0 and str(raw_state.get("state", "")) == STATE_CARRIED and int(raw_state.get("carrier_id", 0)) == peer_id


static func carrier_speed_mult(raw_state: Dictionary, peer_id: int) -> float:
	return CARRIER_SPEED_MULT if is_carrier(raw_state, peer_id) else 1.0


static func blocks_stealth(raw_state: Dictionary, peer_id: int) -> bool:
	return is_carrier(raw_state, peer_id)


static func channel_ratio(raw_state: Dictionary) -> float:
	var dur := float(raw_state.get("channel_duration", CENTER_CHANNEL_SEC))
	if dur <= 0.0 or int(raw_state.get("channel_peer_id", 0)) == 0:
		return 0.0
	return clampf(float(raw_state.get("channel_elapsed", 0.0)) / dur, 0.0, 1.0)


static func channel_remaining_sec(raw_state: Dictionary) -> float:
	var dur := float(raw_state.get("channel_duration", CENTER_CHANNEL_SEC))
	if int(raw_state.get("channel_peer_id", 0)) == 0:
		return dur
	return maxf(0.0, dur - float(raw_state.get("channel_elapsed", 0.0)))


static func _clear_channel(st: Dictionary) -> void:
	st["channel_peer_id"] = 0
	st["channel_name"] = ""
	st["channel_nation"] = ""
	st["channel_elapsed"] = 0.0


static func _clear_carrier(st: Dictionary) -> void:
	st["carrier_id"] = 0
	st["carrier_name"] = ""
	st["carrier_nation"] = ""


## Damage dealt to an actively channeling player interrupts and resets their channel.
static func interrupt_channel_on_damage(raw_state: Dictionary, victim_peer_id: int) -> Dictionary:
	var st := sanitize_state(raw_state)
	if victim_peer_id != 0 and int(st["channel_peer_id"]) == victim_peer_id:
		_clear_channel(st)
		return {"state": st, "interrupted": true}
	return {"state": st, "interrupted": false}


## Drop the relic at `drop_pos` when the carrier dies or disconnects.
static func drop_relic_from_carrier(raw_state: Dictionary, carrier_peer_id: int, drop_pos: Vector3) -> Dictionary:
	var st := sanitize_state(raw_state)
	if str(st["state"]) != STATE_CARRIED or int(st["carrier_id"]) != carrier_peer_id:
		return {"state": st, "dropped": false}
	var base_y := float(st["base_y"])
	var clamped_x := clampf(drop_pos.x, -WarCastleLayout.OUTER_HALF_EXTENT + 2.0, WarCastleLayout.OUTER_HALF_EXTENT - 2.0)
	var clamped_z := clampf(drop_pos.z, -WarCastleLayout.OUTER_HALF_EXTENT + 2.0, WarCastleLayout.OUTER_HALF_EXTENT - 2.0)
	_clear_carrier(st)
	_clear_channel(st)
	st["state"] = STATE_DROPPED
	st["pos"] = Vector3(clamped_x, base_y, clamped_z)
	st["drop_timer"] = DROP_RETURN_SEC
	st["channel_duration"] = FLOOR_CHANNEL_SEC
	st["contested"] = false
	return {"state": st, "dropped": true}


## Delivery-only scoring: kills increment KDA/tie-break totals, never match score.
static func record_kill(raw_state: Dictionary, killer_nation: String) -> Dictionary:
	var st := sanitize_state(raw_state)
	if str(st["winner"]) != "" or not valid_nation(killer_nation):
		return st
	var kills: Dictionary = st["kills"]
	kills[killer_nation] = int(kills.get(killer_nation, 0)) + 1
	st["kills"] = kills
	return st


## Advance the relic state by `delta` seconds given living/dead pawn snapshots:
## each element of `pawns` is `{"id": int, "name": String, "nation": String, "pos": Vector3, "alive": bool}`.
## Returns `{"state": Dictionary, "event": String, "event_nation": String, "event_actor": String, "changed": bool}`.
static func step(raw_state: Dictionary, pawns: Array, delta: float) -> Dictionary:
	var st := sanitize_state(raw_state)
	var dt := maxf(0.0, delta)
	var base_y := float(st["base_y"])
	var before_state := str(st["state"])
	var before_carrier := int(st["carrier_id"])
	var before_ch_id := int(st["channel_peer_id"])
	var before_ch_el := float(st["channel_elapsed"])
	var before_contested := bool(st["contested"])
	var before_drop := float(st["drop_timer"])
	var before_resp := float(st["respawn_timer"])
	var before_pos: Vector3 = st["pos"]

	var event := ""
	var event_nation := ""
	var event_actor := ""

	if not str(st["winner"]).is_empty():
		return {"state": st, "event": "", "event_nation": "", "event_actor": "", "changed": false}

	var mode := str(st["state"])
	if mode == STATE_RESPAWNING:
		var next_r := float(st["respawn_timer"]) - dt
		if next_r <= 0.0:
			st["state"] = STATE_CENTER
			st["pos"] = Vector3(0.0, base_y, 0.0)
			st["respawn_timer"] = 0.0
			st["channel_duration"] = CENTER_CHANNEL_SEC
			_clear_channel(st)
			st["contested"] = false
			event = "respawned"
		else:
			st["respawn_timer"] = next_r
	elif mode == STATE_CARRIED:
		var cid := int(st["carrier_id"])
		var found := {}
		for item in pawns:
			if typeof(item) == TYPE_DICTIONARY and int((item as Dictionary).get("id", 0)) == cid:
				found = item as Dictionary
				break
		if found.is_empty() or not bool(found.get("alive", false)):
			var dropped := drop_relic_from_carrier(st, cid, st["pos"] as Vector3)
			st = dropped["state"]
			event = "dropped"
			event_nation = str(before_carrier)
		else:
			var cpos: Vector3 = found.get("pos", st["pos"])
			var cnat := str(st["carrier_nation"])
			st["pos"] = Vector3(cpos.x, base_y, cpos.z)
			if WarCastleLayout.in_nation_altar(cpos, cnat, base_y):
				var scores: Dictionary = st["scores"]
				scores[cnat] = int(scores.get(cnat, 0)) + 1
				st["scores"] = scores
				event_nation = cnat
				event_actor = str(st["carrier_name"])
				_clear_carrier(st)
				_clear_channel(st)
				st["contested"] = false
				if int(scores[cnat]) >= WIN_DELIVERIES:
					st["winner"] = cnat
					st["state"] = STATE_CENTER
					st["pos"] = Vector3(0.0, base_y, 0.0)
					st["respawn_timer"] = 0.0
					event = "won"
				else:
					st["state"] = STATE_RESPAWNING
					st["pos"] = Vector3(0.0, base_y, 0.0)
					st["respawn_timer"] = RESPAWN_DELAY_SEC
					event = "delivered"
	else:
		# STATE_CENTER or STATE_DROPPED
		var is_dropped := mode == STATE_DROPPED
		var pickup_radius := FLOOR_PICKUP_RADIUS if is_dropped else CENTER_PICKUP_RADIUS
		var required_sec := FLOOR_CHANNEL_SEC if is_dropped else CENTER_CHANNEL_SEC
		st["channel_duration"] = required_sec
		var rpos: Vector3 = st["pos"]

		var candidates: Array = []
		var nations_present := {}
		for item in pawns:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var p: Dictionary = item
			if not bool(p.get("alive", false)):
				continue
			var pnat := str(p.get("nation", ""))
			if not valid_nation(pnat):
				continue
			var ppos: Vector3 = p.get("pos", Vector3.ZERO)
			var dist := Vector2(ppos.x - rpos.x, ppos.z - rpos.z).length()
			if dist <= pickup_radius:
				candidates.append({"pawn": p, "dist": dist})
				nations_present[pnat] = true

		if nations_present.size() >= 2:
			st["contested"] = true
			_clear_channel(st)
		elif nations_present.size() == 1 and not candidates.is_empty():
			st["contested"] = false
			var cur_ch := int(st["channel_peer_id"])
			var chosen: Dictionary = {}
			for c in candidates:
				var cp: Dictionary = (c as Dictionary)["pawn"]
				if int(cp.get("id", 0)) == cur_ch:
					chosen = cp
					break
			if chosen.is_empty():
				candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					var da := float(a["dist"])
					var db := float(b["dist"])
					if not is_equal_approx(da, db):
						return da < db
					return int((a["pawn"] as Dictionary).get("id", 0)) < int((b["pawn"] as Dictionary).get("id", 0)))
				chosen = (candidates[0] as Dictionary)["pawn"]
				st["channel_elapsed"] = 0.0
			st["channel_peer_id"] = int(chosen.get("id", 0))
			st["channel_name"] = str(chosen.get("name", "Hero"))
			st["channel_nation"] = str(chosen.get("nation", ""))
			var next_el := float(st["channel_elapsed"]) + dt
			if next_el >= required_sec:
				st["state"] = STATE_CARRIED
				st["carrier_id"] = int(chosen.get("id", 0))
				st["carrier_name"] = str(chosen.get("name", "Hero"))
				st["carrier_nation"] = str(chosen.get("nation", ""))
				var cpos2: Vector3 = chosen.get("pos", rpos)
				st["pos"] = Vector3(cpos2.x, base_y, cpos2.z)
				st["drop_timer"] = 0.0
				_clear_channel(st)
				st["contested"] = false
				event = "stolen" if is_dropped else "picked_up"
				event_nation = str(st["carrier_nation"])
				event_actor = str(st["carrier_name"])
			else:
				st["channel_elapsed"] = next_el
		else:
			st["contested"] = false
			_clear_channel(st)
			if is_dropped:
				var next_drop := float(st["drop_timer"]) - dt
				if next_drop <= 0.0:
					st["state"] = STATE_CENTER
					st["pos"] = Vector3(0.0, base_y, 0.0)
					st["drop_timer"] = 0.0
					st["channel_duration"] = CENTER_CHANNEL_SEC
					event = "returned"
				else:
					st["drop_timer"] = next_drop

	var changed := (
		str(st["state"]) != before_state
		or int(st["carrier_id"]) != before_carrier
		or int(st["channel_peer_id"]) != before_ch_id
		or not is_equal_approx(float(st["channel_elapsed"]), before_ch_el)
		or bool(st["contested"]) != before_contested
		or not is_equal_approx(float(st["drop_timer"]), before_drop)
		or not is_equal_approx(float(st["respawn_timer"]), before_resp)
		or (st["pos"] as Vector3).distance_squared_to(before_pos) > 0.0001
		or not event.is_empty()
	)
	return {
		"state": st,
		"event": event,
		"event_nation": event_nation,
		"event_actor": event_actor,
		"changed": changed,
	}
