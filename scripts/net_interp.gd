class_name NetInterp
extends RefCounted
## Pure snapshot interpolation buffer for client-side pawn smoothing.
## No scene tree, no prediction of combat or damage: clients only interpolate
## authoritative server transforms with a short jitter buffer so movement,
## facing, and jumps stay smooth on a normal home connection.

const REMOTE_DELAY := 0.068
const LOCAL_DELAY := 0.035
const MAX_EXTRAP := 0.10
const SNAP_DIST := 8.0
const MAX_BUFFER := 16
const FLOOR_Y := 0.9
const ARENA_HALF := 47.0
const ERROR_DECAY := 16.0
const YAW_SMOOTH := 22.0

## Client-side prediction (CSP) reconciliation constants for the owning pawn.
const CSP_DEADBAND_MOVING := 0.35
const CSP_DEADBAND_IDLE := 0.05
const CSP_HARD_SNAP_DIST := 4.5
const CSP_RECONCILE_ALPHA := 0.28
const CSP_ERROR_DECAY := 18.0
const CSP_MAX_PENDING := 64
const CSP_HISTORY_TICKS := 128


static func new_state() -> Dictionary:
	return {
		"samples": [],
		"has": false,
		"latest_pos": Vector3.ZERO,
		"latest_yaw": 0.0,
		"latest_vel": Vector3.ZERO,
		"latest_sprint": false,
		"latest_t": -1.0,
		"display_pos": Vector3.ZERO,
		"display_yaw": 0.0,
		"error": Vector3.ZERO,
		"was_extrap": false,
		"snapped": false,
		"last_arrival_t": -1.0,
		"jitter_ema": 0.0,
	}


static func new_csp_state() -> Dictionary:
	return {
		"pending": [],
		"last_ack_seq": 0,
		"visual_error": Vector3.ZERO,
		"has_auth": false,
		"tick": 0,
		"hist": [],
		"hist_base": 0,
	}


## Call once at the start of every prediction tick with the position the pawn
## has before that tick moves it. The history is what a server snapshot is
## compared against.
static func begin_csp_tick(csp: Dictionary, pos: Vector3) -> void:
	var hist: Array = csp["hist"]
	hist.append(pos)
	csp["tick"] = int(csp["tick"]) + 1
	if hist.size() > CSP_HISTORY_TICKS:
		hist.pop_front()
		csp["hist_base"] = int(csp["hist_base"]) + 1


## Remember which prediction tick an outgoing input sequence number starts at.
## Call it before that tick runs.
static func record_csp_sample(csp: Dictionary, seq: int) -> void:
	if seq <= 0:
		return
	var pending: Array = csp["pending"]
	pending.append({"seq": seq, "tick": int(csp["tick"])})
	while pending.size() > CSP_MAX_PENDING:
		pending.pop_front()


## Forget the prediction history. Use it when the pawn was moved by something
## other than prediction (spawn, teleport, zone travel).
static func reset_csp_history(csp: Dictionary) -> void:
	(csp["pending"] as Array).clear()
	(csp["hist"] as Array).clear()
	csp["hist_base"] = int(csp["tick"])
	csp["visual_error"] = Vector3.ZERO


## Reconcile the owning client's predicted position against an authoritative
## server snapshot. The server echoes the last input it applied (`ack_seq`)
## and how many ticks it has simulated since (`ack_age`). The snapshot is
## compared with what the client predicted for that same moment, so network
## latency alone never moves the player (no rubberbanding).
static func reconcile_csp(
	csp: Dictionary,
	predicted_pos: Vector3,
	auth_pos: Vector3,
	ack_seq: int,
	ack_age: int = 0,
	force_snap: bool = false,
	is_moving: bool = false
) -> Dictionary:
	var pending: Array = csp["pending"]
	var had_auth := bool(csp.get("has_auth", false))
	csp["has_auth"] = true

	var ref_pos := predicted_pos
	var found_match := false
	if ack_seq > 0:
		if ack_seq > int(csp.get("last_ack_seq", 0)):
			csp["last_ack_seq"] = ack_seq
		var kept: Array = []
		var ref_tick := -1
		for entry in pending:
			var e: Dictionary = entry
			var eseq := int(e["seq"])
			if eseq == ack_seq:
				ref_tick = int(e["tick"]) + maxi(0, ack_age)
			# The acked input stays: the next snapshot can ack it again, older.
			if eseq >= ack_seq:
				kept.append(e)
		csp["pending"] = kept
		pending = kept
		if ref_tick >= 0:
			var hist: Array = csp["hist"]
			var idx := ref_tick - int(csp["hist_base"])
			if idx >= 0:
				found_match = true
				if idx < hist.size():
					ref_pos = hist[idx]

	var delta_err := auth_pos - ref_pos
	var should_snap := force_snap or not had_auth
	if not should_snap:
		# Without a matched input the error still holds the latency, so only
		# a much larger gap counts as a real divergence.
		var snap_dist := CSP_HARD_SNAP_DIST if found_match else CSP_HARD_SNAP_DIST * 2.0
		if delta_err.length() > snap_dist or absf(delta_err.y) > 2.5:
			should_snap = true

	if should_snap:
		reset_csp_history(csp)
		return {
			"pos": auth_pos,
			"snapped": true,
			"corrected": true,
			"delta": auth_pos - predicted_pos,
			"err": delta_err.length(),
			"matched": found_match,
		}

	var deadband := CSP_DEADBAND_MOVING if is_moving else CSP_DEADBAND_IDLE
	if not found_match or delta_err.length() <= deadband:
		return {
			"pos": predicted_pos,
			"snapped": false,
			"corrected": false,
			"delta": Vector3.ZERO,
			"err": delta_err.length(),
			"matched": found_match,
		}

	var nudge := delta_err * CSP_RECONCILE_ALPHA
	var hist_fix: Array = csp["hist"]
	for i in hist_fix.size():
		hist_fix[i] = (hist_fix[i] as Vector3) + nudge
	var prev_vis: Vector3 = csp.get("visual_error", Vector3.ZERO)
	csp["visual_error"] = (prev_vis - nudge).limit_length(2.0)
	return {
		"pos": predicted_pos + nudge,
		"snapped": false,
		"corrected": true,
		"delta": nudge,
		"err": delta_err.length(),
		"matched": found_match,
	}


## Exponentially decay residual CSP visual smoothing offset each render frame.
static func decay_csp_error(csp: Dictionary, delta: float) -> Vector3:
	var err: Vector3 = csp.get("visual_error", Vector3.ZERO)
	if err.length_squared() <= 0.000001:
		csp["visual_error"] = Vector3.ZERO
		return Vector3.ZERO
	err *= exp(-CSP_ERROR_DECAY * maxf(delta, 0.0))
	if err.length_squared() < 0.000001:
		err = Vector3.ZERO
	csp["visual_error"] = err
	return err


## Return an adaptive interpolation delay that absorbs observed packet jitter
## without exceeding a tight upper cap.
static func recommended_delay(buf: Dictionary, base_delay: float = REMOTE_DELAY) -> float:
	var jitter := float(buf.get("jitter_ema", 0.0))
	return clampf(base_delay + jitter * 1.5, base_delay, base_delay + 0.065)


## Slew the client's local-vs-server clock offset smoothly so jitter does not
## warp playback speed, while still snapping on initial sync or large jumps.
static func update_clock_offset(current_offset: float, has_offset: bool, local_now: float, server_t: float) -> float:
	var sample_offset := local_now - server_t
	if not has_offset or absf(sample_offset - current_offset) > 0.35:
		return sample_offset
	return lerpf(current_offset, sample_offset, 0.12)


## Monotonic client-side server-clock tracker. Ignores delayed reliable/stale
## timestamps older than the newest server time seen so ENet backlog never
## rewinds client skill cooldowns or portal timers backwards.
static func new_clock_state() -> Dictionary:
	return {
		"has": false,
		"offset": 0.0,
		"max_server_t": -1.0,
		"clock": 0.0,
	}


static func sync_clock_monotonic(state: Dictionary, local_now: float, server_t: float) -> Dictionary:
	var has := bool(state.get("has", false))
	var max_seen := float(state.get("max_server_t", -1.0))
	var prev_clock := float(state.get("clock", 0.0))
	if has and server_t < max_seen - 0.05:
		var kept := maxf(prev_clock, local_now - float(state.get("offset", 0.0)))
		state["clock"] = kept
		return {"accepted": false, "clock": kept}
	var new_offset := update_clock_offset(float(state.get("offset", 0.0)), has, local_now, server_t)
	var est := local_now - new_offset
	var mono := maxf(prev_clock, est) if has else est
	state["has"] = true
	state["offset"] = new_offset
	state["max_server_t"] = maxf(max_seen, server_t) if has else server_t
	state["clock"] = mono
	return {"accepted": true, "clock": mono}


static func sample_monotonic_clock(state: Dictionary, local_now: float, fallback_clock: float) -> float:
	if not bool(state.get("has", false)):
		return fallback_clock
	var est := local_now - float(state.get("offset", 0.0))
	var mono := maxf(float(state.get("clock", est)), est)
	state["clock"] = mono
	return mono


## Push one authoritative server snapshot into the buffer. Returns true when
## the update triggered an immediate snap (first spawn, teleport, or flag).
static func push(buf: Dictionary, server_t: float, pos: Vector3, yaw: float, vel: Vector3, sprint: bool, force_snap: bool = false, local_now: float = -1.0) -> bool:
	var had := bool(buf.get("has", false))
	var latest_t := float(buf.get("latest_t", -1.0))
	var latest_pos: Vector3 = buf.get("latest_pos", Vector3.ZERO)
	if had and not force_snap and server_t < latest_t - 0.001:
		return false
	if local_now >= 0.0:
		var prev_arr := float(buf.get("last_arrival_t", -1.0))
		if had and prev_arr >= 0.0 and server_t > latest_t:
			var expected_dt := server_t - latest_t
			var actual_dt := maxf(0.0, local_now - prev_arr)
			var inst_jitter := minf(absf(actual_dt - expected_dt), 0.12)
			var prev_j := float(buf.get("jitter_ema", 0.0))
			buf["jitter_ema"] = lerpf(prev_j, inst_jitter, 0.18 if inst_jitter > prev_j else 0.06)
		buf["last_arrival_t"] = local_now
	var should_snap := (not had) or force_snap or pos.distance_to(latest_pos) > SNAP_DIST
	var entry := {
		"t": server_t,
		"pos": pos,
		"yaw": yaw,
		"vel": vel,
		"sprint": sprint,
	}
	var samples: Array = buf["samples"]
	if should_snap:
		samples.clear()
		samples.append(entry)
		buf["display_pos"] = pos
		buf["display_yaw"] = yaw
		buf["error"] = Vector3.ZERO
		buf["was_extrap"] = false
		buf["snapped"] = true
	else:
		if not samples.is_empty() and absf(float((samples.back() as Dictionary)["t"]) - server_t) < 0.0005:
			samples[samples.size() - 1] = entry
		else:
			samples.append(entry)
		while samples.size() > MAX_BUFFER:
			samples.pop_front()
	buf["has"] = true
	buf["latest_pos"] = pos
	buf["latest_yaw"] = yaw
	buf["latest_vel"] = vel
	buf["latest_sprint"] = sprint
	buf["latest_t"] = server_t
	return should_snap


## Evaluate the smoothed visual pose at `render_t` (estimated server clock minus
## the interpolation delay). Advances residual error decay by `delta`.
static func sample(buf: Dictionary, render_t: float, delta: float = 0.016, floor_y: float = FLOOR_Y, arena_half: float = ARENA_HALF) -> Dictionary:
	if not bool(buf.get("has", false)):
		return {"pos": Vector3.ZERO, "yaw": 0.0, "sprint": false, "moving": false, "snapped": false}
	var samples: Array = buf["samples"]
	if samples.is_empty():
		return {
			"pos": buf["latest_pos"],
			"yaw": float(buf["latest_yaw"]),
			"sprint": bool(buf["latest_sprint"]),
			"moving": false,
			"snapped": false,
		}
	if bool(buf.get("snapped", false)):
		buf["snapped"] = false
		return {
			"pos": buf["display_pos"],
			"yaw": float(buf["display_yaw"]),
			"sprint": bool(buf["latest_sprint"]),
			"moving": false,
			"snapped": true,
		}

	var target_pos: Vector3
	var target_yaw: float
	var sprint: bool
	var moving := false
	var extrap := false

	var first: Dictionary = samples[0]
	var last: Dictionary = samples[samples.size() - 1]
	if samples.size() == 1 or render_t <= float(first["t"]):
		target_pos = first["pos"]
		target_yaw = float(first["yaw"])
		sprint = bool(first["sprint"])
		moving = (first["vel"] as Vector3).length() > 0.15
	elif render_t >= float(last["t"]):
		extrap = true
		var extra := minf(render_t - float(last["t"]), MAX_EXTRAP)
		var damp := 1.0 - 0.35 * (extra / MAX_EXTRAP)
		var lpos: Vector3 = last["pos"]
		var lvel: Vector3 = last["vel"]
		target_pos = lpos + lvel * (extra * damp)
		target_pos.x = clampf(target_pos.x, -arena_half, arena_half)
		target_pos.z = clampf(target_pos.z, -arena_half, arena_half)
		if lpos.y >= floor_y - 0.02:
			target_pos.y = maxf(target_pos.y, floor_y)
		target_yaw = float(last["yaw"])
		sprint = bool(last["sprint"])
		moving = lvel.length() > 0.15
	else:
		var a: Dictionary = first
		var b: Dictionary = last
		for i in range(samples.size() - 1):
			var s0: Dictionary = samples[i]
			var s1: Dictionary = samples[i + 1]
			if float(s0["t"]) <= render_t and render_t <= float(s1["t"]):
				a = s0
				b = s1
				break
		var span := maxf(float(b["t"]) - float(a["t"]), 0.0001)
		var alpha := clampf((render_t - float(a["t"])) / span, 0.0, 1.0)
		var apos: Vector3 = a["pos"]
		var bpos: Vector3 = b["pos"]
		target_pos = apos.lerp(bpos, alpha)
		target_yaw = lerp_angle(float(a["yaw"]), float(b["yaw"]), alpha)
		sprint = bool(b["sprint"])
		var seg_speed := Vector2(bpos.x - apos.x, bpos.z - apos.z).length() / span
		moving = seg_speed > 0.4 or (b["vel"] as Vector3).length() > 0.15

	var prev_display: Vector3 = buf["display_pos"]
	var err: Vector3 = buf["error"]
	if bool(buf.get("was_extrap", false)) and not extrap:
		var jump := prev_display - target_pos
		if jump.length() <= SNAP_DIST:
			err = (err + jump).limit_length(1.5)
	buf["was_extrap"] = extrap

	var dt := maxf(delta, 0.0)
	if err.length_squared() > 0.000001:
		err *= exp(-ERROR_DECAY * dt)
		if err.length_squared() < 0.000001:
			err = Vector3.ZERO
	buf["error"] = err

	var out_pos := target_pos + err
	var yaw_blend := 1.0 - exp(-YAW_SMOOTH * maxf(dt, 0.001))
	var out_yaw := lerp_angle(float(buf["display_yaw"]), target_yaw, yaw_blend)
	buf["display_pos"] = out_pos
	buf["display_yaw"] = out_yaw

	# Keep at least the two newest samples so interpolation never starves.
	while samples.size() > 2 and float((samples[1] as Dictionary)["t"]) < render_t - 0.25:
		samples.pop_front()

	return {
		"pos": out_pos,
		"yaw": out_yaw,
		"sprint": sprint,
		"moving": moving,
		"snapped": false,
	}
