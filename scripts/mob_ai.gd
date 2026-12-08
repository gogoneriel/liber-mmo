class_name MobAI
extends RefCounted
## Pure static state machine for training mobs (battle-feel addendum).
## States: "wander", "chase", "windup", "return".
## No scene tree, no node access; driven by plain dictionaries so unit tests
## exercise every transition directly.

const HOME_ARRIVE_DIST := 0.75
const GOAL_ARRIVE_DIST := 0.5


static func new_state(post: Vector3) -> Dictionary:
	return {
		"mode": "wander",
		"target_id": 0,
		"windup_until": 0.0,
		"windup_yaw": 0.0,
		"wander_goal": post,
		"wander_pause_until": 0.0,
		"provoked_by": 0,
	}


## Record an attacker who hurt this mob from any range so ranged classes
## cannot farm it from outside SIGHT_RANGE without aggro.
static func on_damaged(ai: Dictionary, attacker_id: int) -> void:
	if attacker_id <= 0:
		return
	var mode := str(ai.get("mode", "wander"))
	if mode == "return":
		return
	ai["provoked_by"] = attacker_id
	if mode == "wander":
		ai["mode"] = "chase"
		ai["target_id"] = attacker_id


## Advance one simulation frame of the mob's AI.
## `players` entries: {"id": int, "pos": Vector3, "alive": bool,
##                     "stealthed": bool, "same_faction": bool}.
## Returns: {"intent": Vector2, "face_yaw": float (NAN if free),
##           "swing": bool, "telegraph": bool, "telegraph_yaw": float}.
static func step(
		ai: Dictionary,
		pos: Vector3,
		post: Vector3,
		now: float,
		next_swing_at: float,
		can_act: bool,
		players: Array,
		rng: RandomNumberGenerator,
		hold_dist: float = -1.0,
) -> Dictionary:
	var cmd := {
		"intent": Vector2.ZERO,
		"face_yaw": NAN,
		"swing": false,
		"telegraph": false,
		"telegraph_yaw": 0.0,
	}
	var mode := str(ai.get("mode", "wander"))

	# Stun or polymorph interrupts an active wind-up and keeps the mob quiet.
	if not can_act:
		if mode == "windup":
			ai["mode"] = "chase"
		return cmd

	if mode == "windup":
		var yaw := float(ai.get("windup_yaw", 0.0))
		cmd["face_yaw"] = yaw
		if now >= float(ai.get("windup_until", 0.0)):
			cmd["swing"] = true
			ai["mode"] = "chase"
		else:
			cmd["telegraph"] = true
			cmd["telegraph_yaw"] = yaw
		return cmd

	if mode == "return":
		ai["target_id"] = 0
		ai["provoked_by"] = 0
		var home_flat := Vector2(post.x - pos.x, post.z - pos.z)
		if home_flat.length() <= HOME_ARRIVE_DIST:
			ai["mode"] = "wander"
			ai["wander_goal"] = post
			ai["wander_pause_until"] = now + 1.5
			return cmd
		cmd["intent"] = home_flat.normalized() * MobData.RETURN_SPEED
		return cmd

	if mode == "chase":
		if _dist_xz(pos, post) > MobData.LEASH_RANGE:
			ai["mode"] = "return"
			ai["target_id"] = 0
			ai["provoked_by"] = 0
			var back := Vector2(post.x - pos.x, post.z - pos.z)
			if back.length() > 0.001:
				cmd["intent"] = back.normalized() * MobData.RETURN_SPEED
			return cmd
		var target := _find_player(players, int(ai.get("target_id", 0)))
		if target.is_empty() and int(ai.get("provoked_by", 0)) > 0:
			target = _find_player(players, int(ai.get("provoked_by", 0)))
		if target.is_empty():
			target = _nearest_in_sight(pos, players)
		if target.is_empty():
			ai["mode"] = "return"
			ai["target_id"] = 0
			ai["provoked_by"] = 0
			var home := Vector2(post.x - pos.x, post.z - pos.z)
			if home.length() > HOME_ARRIVE_DIST:
				cmd["intent"] = home.normalized() * MobData.RETURN_SPEED
			return cmd
		ai["target_id"] = int(target["id"])
		ai["provoked_by"] = 0
		return _chase_target(ai, pos, target["pos"], now, next_swing_at, cmd, hold_dist)

	# Default: "wander".
	var provoked := _find_player(players, int(ai.get("provoked_by", 0)))
	if not provoked.is_empty():
		ai["mode"] = "chase"
		ai["target_id"] = int(provoked["id"])
		ai["provoked_by"] = 0
		return _chase_target(ai, pos, provoked["pos"], now, next_swing_at, cmd, hold_dist)
	ai["provoked_by"] = 0

	var spotted := _nearest_in_sight(pos, players)
	if not spotted.is_empty():
		ai["mode"] = "chase"
		ai["target_id"] = int(spotted["id"])
		return _chase_target(ai, pos, spotted["pos"], now, next_swing_at, cmd, hold_dist)

	if now < float(ai.get("wander_pause_until", 0.0)):
		return cmd
	var goal: Vector3 = ai.get("wander_goal", post)
	var to_goal := Vector2(goal.x - pos.x, goal.z - pos.z)
	if to_goal.length() <= GOAL_ARRIVE_DIST:
		ai["wander_pause_until"] = now + rng.randf_range(2.0, 3.5)
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(1.2, MobData.WANDER_RADIUS)
		ai["wander_goal"] = Vector3(post.x + cos(angle) * radius, post.y, post.z + sin(angle) * radius)
		return cmd
	cmd["intent"] = to_goal.normalized() * MobData.WANDER_SPEED
	return cmd


static func _chase_target(ai: Dictionary, pos: Vector3, target_pos: Vector3, now: float, next_swing_at: float, cmd: Dictionary, hold_dist: float = -1.0) -> Dictionary:
	var flat := Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
	var dist := flat.length()
	var yaw := atan2(flat.x, flat.y) if dist > 0.001 else 0.0
	# Melee classes close to the Golpe arc. A mage holds at the shot stop
	# and casts from there, so it never walks into the pocket.
	var reach := SkillData.ATTACK_RANGE if hold_dist < 0.0 else hold_dist
	if dist <= reach:
		cmd["face_yaw"] = yaw
		if now >= next_swing_at:
			ai["mode"] = "windup"
			ai["windup_until"] = now + MobData.WINDUP_TIME
			ai["windup_yaw"] = yaw
			cmd["telegraph"] = true
			cmd["telegraph_yaw"] = yaw
		return cmd
	cmd["intent"] = flat.normalized() * MobData.CHASE_SPEED
	return cmd


static func _find_player(players: Array, target_id: int) -> Dictionary:
	if target_id <= 0:
		return {}
	for entry in players:
		if not (entry is Dictionary):
			continue
		var p: Dictionary = entry
		if int(p.get("id", 0)) != target_id:
			continue
		if not bool(p.get("alive", false)) or bool(p.get("stealthed", false)) or bool(p.get("same_faction", false)):
			return {}
		return p
	return {}


static func _nearest_in_sight(pos: Vector3, players: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := MobData.SIGHT_RANGE
	for entry in players:
		if not (entry is Dictionary):
			continue
		var p: Dictionary = entry
		if not bool(p.get("alive", false)) or bool(p.get("stealthed", false)) or bool(p.get("same_faction", false)):
			continue
		var dist := _dist_xz(pos, p.get("pos", Vector3.ZERO))
		if dist <= best_dist:
			best_dist = dist
			best = p
	return best


static func _dist_xz(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
