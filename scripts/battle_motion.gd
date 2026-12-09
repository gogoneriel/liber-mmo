class_name BattleMotion
extends RefCounted
## Pure static motion-feel math for character and mob battle UX.
## Owns ground acceleration/deceleration, smooth facing turn rates,
## speed-matched locomotion playback, action commit vs. locomotion-cancel
## windows, hit-flinch gating, procedural body lean/banking, and smooth
## visual travel arcs for dashes, leaps, pulls, backsteps, blinks and lunges.
## No scene tree, no node access, 100% unit-tested.

## Snappy ground response: reaches full walk speed in ~0.07s and stops in
## ~0.08s so movement feels weighty yet ultra-responsive without overshooting
## scenario waypoints.
const GROUND_ACCEL := 115.0
const GROUND_DECEL := 95.0
const TURN_ACCEL := 160.0
const AIR_ACCEL := 65.0
const AIR_DECEL := 35.0

## Smooth facing turn speeds (rad/s).
const FREE_TURN_RATE := 18.0
const LOCK_TURN_RATE := 14.0
const MOB_TURN_RATE := 11.0

## Reference speeds for animation playback scaling.
const WALK_REF_SPEED := 5.4
const RUN_REF_SPEED := 9.2
const MOB_RUN_THRESHOLD := 4.8
const PLAYER_RUN_THRESHOLD := 9.6

## Action clip timing: total clip span vs. uninterruptible commit window.
## After the commit window finishes, holding movement smoothly cancels the
## recovery tail into walk/run so kiting/orb-walking never skates.
const MELEE_ATTACK_SPAN := 0.72
const MELEE_ATTACK_COMMIT := 0.36
const MELEE_FINISHER_SPAN := 0.88
const MELEE_FINISHER_COMMIT := 0.48
const RANGED_ATTACK_SPAN := 0.70
const RANGED_ATTACK_COMMIT := 0.32
const RANGED_FINISHER_SPAN := 0.84
const RANGED_FINISHER_COMMIT := 0.42
const SKILL_COMMIT_RATIO := 0.56
const ULT_COMMIT_RATIO := 0.68

## Melee hit-stop (client-only impact freeze-frame) durations in seconds.
const HIT_STOP_NORMAL := 0.042
const HIT_STOP_FINISHER := 0.062
const HIT_STOP_CRIT := 0.082
const HIT_STOP_IMPACT_DELAY := 0.16

## Hit flinch gating: light chip hits trigger flash + recoil without breaking
## an active swing/cast or locking the player in a 0.55s hit stagger.
const HEAVY_HIT_RATIO := 0.08
const HEAVY_HIT_MIN := 6

## Client-side combat input buffer window (seconds).
const INPUT_BUFFER_WINDOW := 0.22

## Smooth visual travel presets for combat displacement skills.
## duration: seconds for visual body to glide from prev_pos to new_pos.
## arc: peak parabolic Y lift during travel.
## lean: forward/back pitch lean (rad) during travel.
const TRAVEL_PRESETS := {
	"lunge": {"duration": 0.12, "arc": 0.12, "lean": 0.14},
	"dash": {"duration": 0.18, "arc": 0.22, "lean": 0.24},
	"leap": {"duration": 0.28, "arc": 2.35, "lean": 0.20},
	"backstep": {"duration": 0.20, "arc": 0.78, "lean": -0.22},
	"pull": {"duration": 0.22, "arc": 0.28, "lean": -0.18},
	"blink": {"duration": 0.14, "arc": 0.10, "lean": 0.18},
}


## Smoothly accelerate or decelerate horizontal velocity toward `desired_xz`.
## Reversing direction applies extra braking (`TURN_ACCEL`) for crisp cuts.
static func step_ground_velocity(current_xz: Vector2, desired_xz: Vector2, delta: float, grounded: bool = true) -> Vector2:
	var dt := maxf(delta, 0.0)
	if dt <= 0.0:
		return current_xz
	var want_len := desired_xz.length()
	var rate := GROUND_DECEL if grounded else AIR_DECEL
	if want_len > 0.01:
		var cur_len := current_xz.length()
		if grounded and cur_len > 0.5 and current_xz.dot(desired_xz) < 0.0:
			rate = TURN_ACCEL
		else:
			rate = GROUND_ACCEL if grounded else AIR_ACCEL
	return current_xz.move_toward(desired_xz, rate * dt)


## Smoothly turn `current_yaw` toward `target_yaw` at `rate` rad/s.
static func step_facing_yaw(current_yaw: float, target_yaw: float, delta: float, rate: float = FREE_TURN_RATE) -> float:
	var dt := maxf(delta, 0.0)
	if dt <= 0.0:
		return current_yaw
	return rotate_toward(current_yaw, target_yaw, maxf(rate, 0.1) * dt)


## Choose locomotion state ("idle" | "walk" | "run") and speed-matched
## AnimationPlayer speed_scale from horizontal speed.
static func locomotion_state(horiz_speed: float, sprinting: bool, is_mob: bool, has_run_clip: bool) -> Dictionary:
	if horiz_speed < 0.8:
		return {"state": "idle", "speed_scale": 1.0}
	var use_run := has_run_clip and (
		sprinting
		or (is_mob and horiz_speed >= MOB_RUN_THRESHOLD)
		or horiz_speed >= PLAYER_RUN_THRESHOLD
	)
	if use_run:
		return {
			"state": "run",
			"speed_scale": clampf(horiz_speed / RUN_REF_SPEED, 0.72, 1.85),
		}
	var walk_scale := clampf(horiz_speed / WALK_REF_SPEED, 0.55, 1.75)
	if sprinting and not has_run_clip:
		walk_scale = clampf(walk_scale * 1.15, 0.8, 1.9)
	return {
		"state": "walk",
		"speed_scale": walk_scale,
	}


## Attack animation span and uninterruptible commit duration per class and
## combo step (variant 0 = Hit 1, 1 = Hit 2, 2 = Hit 3 finisher).
static func attack_timing(class_code: String, variant: int = 0) -> Dictionary:
	var code := SkillData.normalize_class(class_code)
	var step := posmod(variant, 3)
	var ranged := code == "archer" or code == "white_mage" or code == "black_mage"
	if step == 2:
		if ranged:
			return {"span": RANGED_FINISHER_SPAN, "commit": RANGED_FINISHER_COMMIT}
		return {"span": MELEE_FINISHER_SPAN, "commit": MELEE_FINISHER_COMMIT}
	if ranged:
		var extra := 0.02 if step == 1 else 0.0
		return {"span": RANGED_ATTACK_SPAN + extra, "commit": RANGED_ATTACK_COMMIT + extra}
	var melee_extra := 0.02 if step == 1 else 0.0
	return {"span": MELEE_ATTACK_SPAN + melee_extra, "commit": MELEE_ATTACK_COMMIT + melee_extra}


## Client-only melee hit-stop duration (seconds) when a basic attack lands.
static func hit_stop_duration(variant: int, is_crit: bool, is_kill: bool) -> float:
	if is_crit or is_kill:
		return HIT_STOP_CRIT
	if posmod(variant, 3) == 2:
		return HIT_STOP_FINISHER
	return HIT_STOP_NORMAL


## Weapon trail width multiplier escalating across combo steps 1 -> 2 -> 3.
static func combo_trail_width(variant: int, is_skill: bool, traveling: bool) -> float:
	if is_skill or traveling:
		return 1.48
	match posmod(variant, 3):
		0:
			return 1.05
		1:
			return 1.24
		_:
			return 1.50


## Subtle procedural body accent during a basic attack:
## returns Vector3(pitch_rad, yaw_rad, forward_z_meters) for _body_pivot.
static func attack_body_impulse(variant: int, progress: float) -> Vector3:
	var p := clampf(progress, 0.0, 1.0)
	if p <= 0.0 or p >= 0.85:
		return Vector3.ZERO
	var step := posmod(variant, 3)
	# Wind-up pullback (0..0.22), explosive forward whip (0.22..0.52), settle (0.52..0.85).
	var wind := sin(clampf(p / 0.22, 0.0, 1.0) * PI) if p < 0.22 else 0.0
	var strike := sin(clampf((p - 0.18) / 0.44, 0.0, 1.0) * PI) if (p >= 0.18 and p <= 0.62) else 0.0
	var power := 1.38 if step == 2 else (1.12 if step == 1 else 1.0)
	var pitch := -0.07 * wind * power + 0.13 * strike * power
	var yaw_dir := -1.0 if step == 1 else 1.0
	var yaw := (-0.09 * wind + 0.14 * strike) * yaw_dir * power
	var fwd := (-0.06 * wind + 0.14 * strike) * power
	return Vector3(pitch, yaw, fwd)


## Skill animation commit duration given clip span and ultimate status.
static func skill_commit(span: float, is_ultimate: bool = false) -> float:
	var ratio := ULT_COMMIT_RATIO if is_ultimate else SKILL_COMMIT_RATIO
	return clampf(span * ratio, 0.22, maxf(0.22, span))


## True when active movement should smoothly cancel the recovery tail of the
## current action animation so characters never skate across the floor.
static func can_cancel_action_for_move(action_kind: String, commit_left: float, horiz_speed: float) -> bool:
	if commit_left > 0.0:
		return false
	if action_kind == "death" or action_kind == "jump":
		return false
	return horiz_speed >= 1.8


## Decide whether an incoming hit should play a full hit-flinch animation and
## hit-pause. Tiny chip hits or hits taken mid-attack/skill only flash + recoil
## so combat flow never feels sticky or interrupted.
static func should_play_hit_flinch(dealt: int, max_hp: int, crit: bool, current_action_kind: String, action_left: float) -> bool:
	if dealt <= 0:
		return false
	if current_action_kind == "death":
		return false
	var threshold := maxi(HEAVY_HIT_MIN, int(ceil(float(maxi(1, max_hp)) * HEAVY_HIT_RATIO)))
	var heavy := crit or dealt >= threshold
	if action_left > 0.0 and (current_action_kind == "attack" or current_action_kind == "skill"):
		return false
	return heavy


## Compute subtle procedural lean (pitch X) and bank (roll Z) in radians for
## the visual body pivot aligned with the pawn's +Z forward axis.
static func compute_rig_tilt(local_vel: Vector2, yaw_rate: float, sprinting: bool, windup_progress: float = 0.0) -> Vector2:
	# local_vel.y = forward (+Z), local_vel.x = right (+X).
	var speed_norm := clampf(local_vel.length() / 12.0, 0.0, 1.2)
	var fwd_norm := clampf(local_vel.y / 12.0, -1.0, 1.2)
	var side_norm := clampf(local_vel.x / 10.0, -1.0, 1.0)
	# Pitch X > 0 tilts top forward (+Z) in Godot right-handed coordinates.
	var pitch := fwd_norm * (0.14 if sprinting else 0.08)
	if windup_progress > 0.0:
		# Subtle crouch-back anticipation before releasing a telegraphed blow.
		pitch -= sin(clampf(windup_progress, 0.0, 1.0) * PI * 0.85) * 0.22
	# Roll Z leans gently into turns and strafes.
	var bank_turn := clampf(yaw_rate * 0.025, -0.14, 0.14) * speed_norm
	var bank_strafe := -side_norm * 0.10
	var roll := clampf(bank_turn + bank_strafe, -0.20, 0.20)
	return Vector2(clampf(pitch, -0.28, 0.28), roll)


## Create a smooth visual travel state for a displacement from `from_pos` to
## `to_pos` (where the authoritative pawn is already at `to_pos`).
static func create_travel(from_pos: Vector3, to_pos: Vector3, kind: String) -> Dictionary:
	var preset: Dictionary = TRAVEL_PRESETS.get(kind, TRAVEL_PRESETS["dash"])
	var offset := Vector3(from_pos.x - to_pos.x, 0.0, from_pos.z - to_pos.z)
	if offset.length() < 0.08:
		return {"active": false}
	return {
		"active": true,
		"kind": kind,
		"start_offset": offset,
		"elapsed": 0.0,
		"duration": float(preset["duration"]),
		"arc": float(preset["arc"]),
		"lean": float(preset["lean"]),
	}


## Advance and sample a travel state by `delta`. Returns world XZ offset,
## vertical parabolic arc Y, pitch lean, and whether travel is still active.
static func sample_travel(travel: Dictionary, delta: float) -> Dictionary:
	if not bool(travel.get("active", false)):
		return {"active": false, "offset": Vector3.ZERO, "arc_y": 0.0, "lean": 0.0}
	var dur := maxf(0.01, float(travel.get("duration", 0.18)))
	var elapsed := float(travel.get("elapsed", 0.0)) + maxf(delta, 0.0)
	travel["elapsed"] = elapsed
	if elapsed >= dur:
		travel["active"] = false
		return {"active": false, "offset": Vector3.ZERO, "arc_y": 0.0, "lean": 0.0}
	var t := clampf(elapsed / dur, 0.0, 1.0)
	# Ease-out cubic for snappy burst departure and clean landing.
	var remain := pow(1.0 - t, 2.4)
	var start_off: Vector3 = travel.get("start_offset", Vector3.ZERO)
	var arc_h := float(travel.get("arc", 0.0))
	var arc_y := 4.0 * arc_h * t * (1.0 - t)
	var lean := float(travel.get("lean", 0.0)) * sin(t * PI)
	return {
		"active": true,
		"offset": start_off * remain,
		"arc_y": arc_y,
		"lean": lean,
	}
