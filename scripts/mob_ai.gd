class_name MobAI
extends RefCounted
## Pure static state machine for training mobs (war field) and Torre Infinita
## tactical enemies.
## States: "wander", "chase", "windup", "return".
## No scene tree, no node access; driven by plain dictionaries so unit tests
## exercise every transition directly.

const HOME_ARRIVE_DIST := 0.75
const GOAL_ARRIVE_DIST := 0.5
const SEPARATION_RADIUS := 2.6
const SEPARATION_WEIGHT := 0.55
const FLANK_WEIGHT := 0.28


static func new_state(post: Vector3) -> Dictionary:
	return {
		"mode": "wander",
		"target_id": 0,
		"windup_start": 0.0,
		"windup_until": 0.0,
		"windup_yaw": 0.0,
		"windup_slot": 0,
		"windup_target": 0,
		"windup_has_point": false,
		"windup_point": Vector2.ZERO,
		"windup_kind": "sector",
		"windup_radius": SkillData.ATTACK_RANGE,
		"windup_length": 0.0,
		"windup_pos": post,
		"wander_goal": post,
		"wander_pause_until": 0.0,
		"provoked_by": 0,
		"flank_sign": 1.0,
		"strafe_flip_at": 0.0,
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
## `opts` (optional, used by Torre Infinita):
##   {"tower_mode": bool, "class_code": String, "is_boss": bool,
##    "allies": Array[{"id", "pos", "hp_ratio", "alive"}],
##    "ready_slots": Dictionary[skill_key -> {"slot": int, "skill": Dictionary}],
##    "next_skill_at": float, "self_hp_ratio": float}.
## Returns: {"intent": Vector2, "face_yaw": float (NAN if free),
##           "swing": bool, "telegraph": bool, "telegraph_yaw": float,
##           "cast_slot": int, "cast_target": int, "cast_has_point": bool,
##           "cast_point": Vector2, "telegraph_kind": String,
##           "telegraph_radius": float, "telegraph_length": float,
##           "telegraph_duration": float, "telegraph_pos": Vector3,
##           "windup_progress": float}.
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
		opts: Dictionary = {},
) -> Dictionary:
	var cmd := {
		"intent": Vector2.ZERO,
		"face_yaw": NAN,
		"swing": false,
		"cast_slot": 0,
		"cast_target": 0,
		"cast_has_point": false,
		"cast_point": Vector2.ZERO,
		"telegraph": false,
		"telegraph_yaw": 0.0,
		"telegraph_kind": "sector",
		"telegraph_radius": SkillData.ATTACK_RANGE,
		"telegraph_length": 0.0,
		"telegraph_duration": MobData.WINDUP_TIME,
		"telegraph_pos": pos,
		"windup_progress": 0.0,
	}
	var mode := str(ai.get("mode", "wander"))

	# Stun or polymorph interrupts an active wind-up and keeps the mob quiet.
	if not can_act:
		if mode == "windup":
			ai["mode"] = "chase"
			ai["windup_slot"] = 0
		return cmd

	if mode == "windup":
		var yaw := float(ai.get("windup_yaw", 0.0))
		var wu_start := float(ai.get("windup_start", now))
		var wu_until := float(ai.get("windup_until", now))
		var wu_dur := maxf(0.05, wu_until - wu_start)
		var slot := int(ai.get("windup_slot", 0))
		cmd["face_yaw"] = yaw
		if now >= wu_until:
			if slot > 0:
				cmd["cast_slot"] = slot
				cmd["cast_target"] = int(ai.get("windup_target", 0))
				cmd["cast_has_point"] = bool(ai.get("windup_has_point", false))
				cmd["cast_point"] = ai.get("windup_point", Vector2.ZERO)
			else:
				cmd["swing"] = true
			ai["mode"] = "chase"
			ai["windup_slot"] = 0
		else:
			cmd["telegraph"] = true
			cmd["telegraph_yaw"] = yaw
			cmd["telegraph_kind"] = str(ai.get("windup_kind", "sector"))
			cmd["telegraph_radius"] = float(ai.get("windup_radius", SkillData.ATTACK_RANGE))
			cmd["telegraph_length"] = float(ai.get("windup_length", 0.0))
			cmd["telegraph_duration"] = wu_dur
			cmd["telegraph_pos"] = ai.get("windup_pos", pos)
			cmd["windup_progress"] = clampf((now - wu_start) / wu_dur, 0.0, 1.0)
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
		var tower_mode := bool(opts.get("tower_mode", false))
		var leash := MobData.LEASH_RANGE * (1.8 if tower_mode else 1.0)
		if _dist_xz(pos, post) > leash:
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
		return _chase_target(ai, pos, target, now, next_swing_at, cmd, hold_dist, rng, opts)

	# Default: "wander".
	var provoked := _find_player(players, int(ai.get("provoked_by", 0)))
	if not provoked.is_empty():
		ai["mode"] = "chase"
		ai["target_id"] = int(provoked["id"])
		ai["provoked_by"] = 0
		return _chase_target(ai, pos, provoked, now, next_swing_at, cmd, hold_dist, rng, opts)
	ai["provoked_by"] = 0

	var spotted := _nearest_in_sight(pos, players)
	if not spotted.is_empty():
		ai["mode"] = "chase"
		ai["target_id"] = int(spotted["id"])
		return _chase_target(ai, pos, spotted, now, next_swing_at, cmd, hold_dist, rng, opts)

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


static func _chase_target(
		ai: Dictionary,
		pos: Vector3,
		target: Dictionary,
		now: float,
		next_swing_at: float,
		cmd: Dictionary,
		hold_dist: float,
		rng: RandomNumberGenerator,
		opts: Dictionary,
) -> Dictionary:
	var target_pos: Vector3 = target.get("pos", Vector3.ZERO)
	var target_id := int(target.get("id", 0))
	var flat := Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
	var dist := flat.length()
	var dir := flat / dist if dist > 0.001 else Vector2(0.0, 1.0)
	var yaw := atan2(dir.x, dir.y)
	var tower_mode := bool(opts.get("tower_mode", false))

	# War-field training dummy path: keep 100% deterministic & gentle.
	if not tower_mode:
		var reach := SkillData.ATTACK_RANGE if hold_dist < 0.0 else hold_dist
		if dist <= reach:
			cmd["face_yaw"] = yaw
			if now >= next_swing_at:
				_begin_swing_windup(ai, pos, yaw, now, cmd)
			return cmd
		cmd["intent"] = dir * MobData.CHASE_SPEED
		return cmd

	# Torre Infinita tactical combat path:
	# 1. Flip strafe / flanking side periodically so footwork feels organic.
	if now >= float(ai.get("strafe_flip_at", 0.0)):
		ai["flank_sign"] = -1.0 if rng.randf() < 0.5 else 1.0
		ai["strafe_flip_at"] = now + rng.randf_range(2.4, 3.8)
	var flank_sign := float(ai.get("flank_sign", 1.0))
	var perp := Vector2(-dir.y, dir.x) * flank_sign
	var allies: Array = opts.get("allies", [])
	var sep := _separation_vector(pos, allies)

	# 2. Try to cast a class-authentic telegraphed skill when skill cadence is up.
	if now >= float(opts.get("next_skill_at", 0.0)):
		var pick := _pick_tower_skill(pos, target_pos, target_id, dist, yaw, opts)
		if not pick.is_empty():
			_begin_skill_windup(ai, pick, now, cmd)
			return cmd

	# 3. Ranged vs melee spacing, kiting, flanking, and strike wind-up.
	var creature := str(opts.get("creature", ""))
	var has_creature_kit := MobKits.has_kit(creature)
	var class_code := str(opts.get("class_code", "warrior"))
	var ranged := false if has_creature_kit else (hold_dist > 0.0 or TowerData.RANGED_CLASSES.has(class_code))
	var reach := (TowerData.RANGED_HOLD_DIST if hold_dist < 0.0 else hold_dist) if ranged else SkillData.ATTACK_RANGE

	if ranged:
		cmd["face_yaw"] = yaw
		if dist <= reach and now >= next_swing_at:
			_begin_swing_windup(ai, pos, yaw, now, cmd, 0.50)
			return cmd
		if dist < TowerData.KITE_MIN_DIST:
			# Actively kite backward + angled strafe when player closes in.
			var kite := (-dir * 0.72 + perp * 0.28 + sep * SEPARATION_WEIGHT)
			if kite.length() > 0.05:
				cmd["intent"] = kite.normalized() * minf(0.76, TowerData.TOWER_CHASE_SPEED)
			return cmd
		if dist <= reach:
			# Hold range with gentle lateral combat footwork + separation.
			var footwork := perp * 0.36 + sep * SEPARATION_WEIGHT
			if footwork.length() > 0.05:
				cmd["intent"] = footwork.limit_length(0.42)
			return cmd
		var close_r := dir + sep * SEPARATION_WEIGHT
		cmd["intent"] = close_r.normalized() * TowerData.TOWER_CHASE_SPEED
		return cmd

	# Melee tower creature: flank on approach, circle lightly on cooldown.
	if dist <= reach:
		cmd["face_yaw"] = yaw
		if now >= next_swing_at:
			_begin_swing_windup(ai, pos, yaw, now, cmd, 0.55)
			return cmd
		var orbit := perp * 0.30 + sep * 0.45
		if dist < 1.55:
			orbit -= dir * 0.25
		if orbit.length() > 0.05:
			cmd["intent"] = orbit.limit_length(0.38)
		return cmd

	var flank := perp * (FLANK_WEIGHT if dist < 6.5 else FLANK_WEIGHT * 0.45)
	var steer := dir + flank + sep * SEPARATION_WEIGHT
	if steer.length() < 0.05:
		steer = dir
	cmd["intent"] = steer.normalized() * TowerData.TOWER_CHASE_SPEED
	return cmd


static func _begin_swing_windup(ai: Dictionary, pos: Vector3, yaw: float, now: float, cmd: Dictionary, duration: float = MobData.WINDUP_TIME) -> void:
	ai["mode"] = "windup"
	ai["windup_start"] = now
	ai["windup_until"] = now + duration
	ai["windup_yaw"] = yaw
	ai["windup_slot"] = 0
	ai["windup_target"] = 0
	ai["windup_has_point"] = false
	ai["windup_point"] = Vector2.ZERO
	ai["windup_kind"] = "sector"
	ai["windup_radius"] = SkillData.ATTACK_RANGE
	ai["windup_length"] = 0.0
	ai["windup_pos"] = pos
	cmd["face_yaw"] = yaw
	cmd["telegraph"] = true
	cmd["telegraph_yaw"] = yaw
	cmd["telegraph_kind"] = "sector"
	cmd["telegraph_radius"] = SkillData.ATTACK_RANGE
	cmd["telegraph_length"] = 0.0
	cmd["telegraph_duration"] = duration
	cmd["telegraph_pos"] = pos
	cmd["windup_progress"] = 0.0


static func _begin_skill_windup(ai: Dictionary, pick: Dictionary, now: float, cmd: Dictionary) -> void:
	var duration := float(pick.get("duration", 0.72))
	var yaw := float(pick.get("yaw", 0.0))
	var kind := str(pick.get("kind", "ring"))
	var radius := float(pick.get("radius", 3.5))
	var length := float(pick.get("length", 0.0))
	var tpos: Vector3 = pick.get("telegraph_pos", Vector3.ZERO)
	ai["mode"] = "windup"
	ai["windup_start"] = now
	ai["windup_until"] = now + duration
	ai["windup_yaw"] = yaw
	ai["windup_slot"] = int(pick.get("slot", 0))
	ai["windup_target"] = int(pick.get("target_id", 0))
	ai["windup_has_point"] = bool(pick.get("has_point", false))
	ai["windup_point"] = pick.get("point", Vector2.ZERO)
	ai["windup_kind"] = kind
	ai["windup_radius"] = radius
	ai["windup_length"] = length
	ai["windup_pos"] = tpos
	cmd["face_yaw"] = yaw
	cmd["telegraph"] = true
	cmd["telegraph_yaw"] = yaw
	cmd["telegraph_kind"] = kind
	cmd["telegraph_radius"] = radius
	cmd["telegraph_length"] = length
	cmd["telegraph_duration"] = duration
	cmd["telegraph_pos"] = tpos
	cmd["windup_progress"] = 0.0


static func _pick_tower_skill(pos: Vector3, target_pos: Vector3, target_id: int, dist: float, yaw: float, opts: Dictionary) -> Dictionary:
	var ready: Dictionary = opts.get("ready_slots", {})
	if ready.is_empty():
		return {}
	var creature := str(opts.get("creature", ""))
	if MobKits.has_kit(creature):
		return _pick_creature_skill(creature, pos, target_pos, target_id, dist, yaw, ready)
	var class_code := str(opts.get("class_code", "warrior"))
	var is_boss := bool(opts.get("is_boss", false))
	var self_hp := float(opts.get("self_hp_ratio", 1.0))
	var allies: Array = opts.get("allies", [])
	var tpt := Vector2(target_pos.x, target_pos.z)

	match class_code:
		"warrior":
			if ready.has("crushing_leap") and dist >= 4.5 and dist <= 12.0:
				var e: Dictionary = ready["crushing_leap"]
				var r := float((e["skill"] as Dictionary).get("radius", 3.5))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 0.85}
			if ready.has("charge") and dist >= 4.2 and dist <= 12.0:
				var e: Dictionary = ready["charge"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "lane", "radius": 1.8, "length": minf(dist + 0.8, 13.5), "telegraph_pos": pos, "yaw": yaw, "duration": 0.68}
			if ready.has("war_stomp") and dist <= 4.3:
				var e: Dictionary = ready["war_stomp"]
				var r := float((e["skill"] as Dictionary).get("radius", 4.0))
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.72}
			if ready.has("unbreakable") and dist <= 6.5:
				var e: Dictionary = ready["unbreakable"]
				var r := float((e["skill"] as Dictionary).get("radius", 2.0))
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.75}
		"paladin":
			if ready.has("hook") and dist >= 4.5 and dist <= 11.5:
				var e: Dictionary = ready["hook"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "lane", "radius": 1.5, "length": minf(dist + 0.8, 12.0), "telegraph_pos": pos, "yaw": yaw, "duration": 0.74}
			if ready.has("still_field") and dist <= 4.8:
				var e: Dictionary = ready["still_field"]
				var r := float((e["skill"] as Dictionary).get("radius", 4.5))
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.76}
			if ready.has("aegis") and self_hp < 0.72:
				var e: Dictionary = ready["aegis"]
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": 2.0, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.55}
		"assassin":
			if ready.has("shadow_blink") and dist >= 3.8 and dist <= 11.5:
				var e: Dictionary = ready["shadow_blink"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "lane", "radius": 1.3, "length": minf(dist + 0.6, 12.0), "telegraph_pos": pos, "yaw": yaw, "duration": 0.62}
			if ready.has("blinding_powder") and dist <= 5.0:
				var e: Dictionary = ready["blinding_powder"]
				var r := float((e["skill"] as Dictionary).get("radius", 5.0))
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.65}
			if ready.has("adrenaline") and dist <= 9.5:
				var e: Dictionary = ready["adrenaline"]
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": 1.8, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.50}
		"archer":
			if ready.has("backstep_volley") and dist <= 5.0:
				var e: Dictionary = ready["backstep_volley"]
				var r := float((e["skill"] as Dictionary).get("radius", 5.0))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "sector", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.60}
			if ready.has("arrow_rain") and dist >= 3.5 and dist <= 16.0:
				var e: Dictionary = ready["arrow_rain"]
				var r := float((e["skill"] as Dictionary).get("radius", 4.0))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 0.88}
			if ready.has("pinning_shot") and dist >= 3.0 and dist <= 20.0:
				var e: Dictionary = ready["pinning_shot"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "lane", "radius": 1.3, "length": minf(dist + 1.5, 21.0), "telegraph_pos": pos, "yaw": yaw, "duration": 0.68}
		"black_mage":
			if is_boss and ready.has("meteor") and dist <= 16.0:
				var e: Dictionary = ready["meteor"]
				var r := float((e["skill"] as Dictionary).get("radius", 5.0))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 1.0}
			if ready.has("black_rain") and dist >= 3.0 and dist <= 16.0:
				var e: Dictionary = ready["black_rain"]
				var r := float((e["skill"] as Dictionary).get("radius", 4.2))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 0.85}
			if ready.has("dark_bolt") and dist >= 3.0 and dist <= 16.0:
				var e: Dictionary = ready["dark_bolt"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "lane", "radius": 1.4, "length": minf(dist + 1.5, 20.0), "telegraph_pos": pos, "yaw": yaw, "duration": 0.68}
			if ready.has("shrink") and dist <= 16.0:
				var e: Dictionary = ready["shrink"]
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": 2.2, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 0.70}
		"white_mage":
			if ready.has("cure"):
				var hurt_id := _most_hurt_ally(pos, allies, 16.0)
				if hurt_id > 0:
					var e: Dictionary = ready["cure"]
					return {"slot": int(e["slot"]), "target_id": hurt_id, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": 2.2, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.65}
				if self_hp < 0.68:
					var e: Dictionary = ready["cure"]
					return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": 2.2, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.65}
			if ready.has("bastion") and self_hp < 0.75:
				var e: Dictionary = ready["bastion"]
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": 2.2, "length": 0.0, "telegraph_pos": pos, "yaw": yaw, "duration": 0.55}
			if ready.has("white_rain") and dist <= 16.0:
				var e: Dictionary = ready["white_rain"]
				var r := float((e["skill"] as Dictionary).get("radius", 4.0))
				return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
					"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": target_pos, "yaw": yaw, "duration": 0.82}
	return {}


static func _pick_creature_skill(
		creature: String,
		pos: Vector3,
		target_pos: Vector3,
		target_id: int,
		dist: float,
		yaw: float,
		ready: Dictionary,
) -> Dictionary:
	var tpt := Vector2(target_pos.x, target_pos.z)
	match creature:
		"mine_goblin":
			if ready.has("goblin_lunge"):
				var e: Dictionary = ready["goblin_lunge"]
				var sk: Dictionary = e["skill"]
				var min_r := float(sk.get("min_range", 3.2))
				var max_r := float(sk.get("range", 9.0))
				if dist >= min_r and dist <= max_r:
					return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
						"kind": "lane", "radius": float(sk.get("telegraph_radius", 1.3)),
						"length": minf(dist + 0.6, max_r + 0.5), "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.58))}
			if ready.has("goblin_hamstring"):
				var e: Dictionary = ready["goblin_hamstring"]
				var sk: Dictionary = e["skill"]
				var r := float(sk.get("radius", 3.0))
				if dist <= r:
					return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.62))}
			if ready.has("goblin_powder_toss"):
				var e: Dictionary = ready["goblin_powder_toss"]
				var sk: Dictionary = e["skill"]
				var min_r := float(sk.get("min_range", 4.0))
				var max_r := float(sk.get("range", 10.0))
				if dist >= min_r and dist <= max_r:
					return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
						"kind": "ring", "radius": float(sk.get("radius", 3.2)), "length": 0.0,
						"telegraph_pos": target_pos, "yaw": yaw, "duration": float(sk.get("windup", 0.78))}
		"mine_raider":
			if ready.has("orc_aggressive_rush"):
				var e: Dictionary = ready["orc_aggressive_rush"]
				var sk: Dictionary = e["skill"]
				var min_r := float(sk.get("min_range", 3.6))
				var max_r := float(sk.get("range", 11.0))
				if dist >= min_r and dist <= max_r:
					return {"slot": int(e["slot"]), "target_id": target_id, "has_point": false, "point": Vector2.ZERO,
						"kind": "lane", "radius": float(sk.get("telegraph_radius", 1.6)),
						"length": minf(dist + 0.8, max_r + 0.5), "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.68))}
			if ready.has("orc_reckless_cleave"):
				var e: Dictionary = ready["orc_reckless_cleave"]
				var sk: Dictionary = e["skill"]
				var r := float(sk.get("radius", 3.6))
				if dist <= r:
					return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.70))}
		"mine_ogre":
			if ready.has("ogre_greatclub_smash"):
				var e: Dictionary = ready["ogre_greatclub_smash"]
				var sk: Dictionary = e["skill"]
				var r := float(sk.get("radius", 4.2))
				if dist <= r:
					return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.85))}
			if ready.has("ogre_boulder_hurl"):
				var e: Dictionary = ready["ogre_boulder_hurl"]
				var sk: Dictionary = e["skill"]
				var min_r := float(sk.get("min_range", 5.5))
				var max_r := float(sk.get("range", 13.0))
				if dist >= min_r and dist <= max_r:
					return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
						"kind": "ring", "radius": float(sk.get("radius", 2.8)), "length": 0.0,
						"telegraph_pos": target_pos, "yaw": yaw, "duration": float(sk.get("windup", 0.88))}
		"mine_warchief":
			if ready.has("orc_battle_cry") and dist <= 14.0:
				var e: Dictionary = ready["orc_battle_cry"]
				var sk: Dictionary = e["skill"]
				return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
					"kind": "ring", "radius": float(sk.get("telegraph_radius", 4.5)), "length": 0.0,
					"telegraph_pos": pos, "yaw": yaw, "duration": float(sk.get("windup", 0.72))}
			if ready.has("warchief_leap"):
				var e: Dictionary = ready["warchief_leap"]
				var sk: Dictionary = e["skill"]
				var min_r := float(sk.get("min_range", 4.5))
				var max_r := float(sk.get("range", 12.5))
				if dist >= min_r and dist <= max_r:
					return {"slot": int(e["slot"]), "target_id": target_id, "has_point": true, "point": tpt,
						"kind": "ring", "radius": float(sk.get("radius", 4.2)), "length": 0.0,
						"telegraph_pos": target_pos, "yaw": yaw, "duration": float(sk.get("windup", 0.88))}
			if ready.has("warchief_sundering_cleave"):
				var e: Dictionary = ready["warchief_sundering_cleave"]
				var sk: Dictionary = e["skill"]
				var r := float(sk.get("radius", 4.6))
				if dist <= r:
					return {"slot": int(e["slot"]), "target_id": 0, "has_point": false, "point": Vector2.ZERO,
						"kind": "ring", "radius": r, "length": 0.0, "telegraph_pos": pos, "yaw": yaw,
						"duration": float(sk.get("windup", 0.78))}
	return {}


static func _most_hurt_ally(pos: Vector3, allies: Array, max_range: float) -> int:
	var best_id := 0
	var lowest := 0.68
	for entry in allies:
		if not (entry is Dictionary):
			continue
		var a: Dictionary = entry
		if not bool(a.get("alive", false)):
			continue
		var ratio := float(a.get("hp_ratio", 1.0))
		if ratio >= lowest:
			continue
		if _dist_xz(pos, a.get("pos", Vector3.ZERO)) <= max_range:
			lowest = ratio
			best_id = int(a.get("id", 0))
	return best_id


static func _separation_vector(pos: Vector3, allies: Array) -> Vector2:
	var push := Vector2.ZERO
	for entry in allies:
		if not (entry is Dictionary):
			continue
		var a: Dictionary = entry
		if not bool(a.get("alive", true)):
			continue
		var apos: Vector3 = a.get("pos", Vector3.ZERO)
		var away := Vector2(pos.x - apos.x, pos.z - apos.z)
		var d := away.length()
		if d > 0.001 and d < SEPARATION_RADIUS:
			var weight := (SEPARATION_RADIUS - d) / SEPARATION_RADIUS
			push += (away / d) * weight
	if push.length() > 1.0:
		push = push.normalized()
	return push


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
