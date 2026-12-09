extends RefCounted
## Unit tests for BattleMotion: ground acceleration/deceleration, turn braking,
## smooth facing, speed-matched locomotion, action locomotion-cancel windows,
## hit-flinch gating, procedural rig tilt, and animated skill travel curves.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Ground acceleration ramps cleanly and caps at desired velocity.
	var v0 := BattleMotion.step_ground_velocity(Vector2.ZERO, Vector2(8.0, 0.0), 0.04, true)
	if v0.x <= 0.0 or v0.x >= 8.0:
		failures.append("ground accel should ramp smoothly in 0.04s, got %.2f" % v0.x)
	var v1 := BattleMotion.step_ground_velocity(v0, Vector2(8.0, 0.0), 0.10, true)
	if not is_equal_approx(v1.x, 8.0):
		failures.append("ground accel should reach target within 0.14s, got %.2f" % v1.x)

	# 2. Stopping decelerates smoothly to zero; reversing brakes faster than normal accel.
	var v_stop := BattleMotion.step_ground_velocity(Vector2(8.0, 0.0), Vector2.ZERO, 0.04, true)
	if v_stop.x <= 0.0 or v_stop.x >= 8.0:
		failures.append("ground decel should taper smoothly, got %.2f" % v_stop.x)
	var v_stop_end := BattleMotion.step_ground_velocity(v_stop, Vector2.ZERO, 0.10, true)
	if v_stop_end.length() > 0.001:
		failures.append("ground decel should reach zero cleanly")
	var v_rev := BattleMotion.step_ground_velocity(Vector2(8.0, 0.0), Vector2(-8.0, 0.0), 0.04, true)
	if (8.0 - v_rev.x) <= (8.0 - v_stop.x):
		failures.append("reversing direction should brake faster than coasting to stop")

	# 3. Smooth facing yaw turns incrementally without snapping 180 deg in one frame.
	var yaw1 := BattleMotion.step_facing_yaw(0.0, PI, 0.05, BattleMotion.FREE_TURN_RATE)
	if absf(yaw1) < 0.5 or absf(yaw1) > 1.5:
		failures.append("smooth facing should turn smoothly over 0.05s, got %.3f" % yaw1)

	# 4. Speed-matched locomotion: mobs switch to run when chasing; haste scales playback up.
	var idle := BattleMotion.locomotion_state(0.2, false, false, true)
	if str(idle["state"]) != "idle":
		failures.append("near-zero speed should be idle")
	var mob_wander := BattleMotion.locomotion_state(2.8, false, true, true)
	if str(mob_wander["state"]) != "walk":
		failures.append("mob wander (2.8 m/s) should use walk")
	var mob_chase := BattleMotion.locomotion_state(7.2, false, true, true)
	if str(mob_chase["state"]) != "run":
		failures.append("mob chase (7.2 m/s) should switch to run clip")
	var hasted := BattleMotion.locomotion_state(14.5, true, false, true)
	var normal_run := BattleMotion.locomotion_state(12.0, true, false, true)
	if float(hasted["speed_scale"]) <= float(normal_run["speed_scale"]):
		failures.append("hasted sprint should play faster than base sprint")

	# 5. Action locomotion cancel: blocked during commit, allowed in recovery tail, never cancels death/jump.
	if BattleMotion.can_cancel_action_for_move("attack", 0.15, 8.0):
		failures.append("should not cancel attack while commit_left > 0")
	if not BattleMotion.can_cancel_action_for_move("attack", 0.0, 6.0):
		failures.append("moving during attack recovery tail should cancel into locomotion")
	if BattleMotion.can_cancel_action_for_move("death", 0.0, 8.0):
		failures.append("movement must never cancel death clip")
	if BattleMotion.can_cancel_action_for_move("jump", 0.0, 8.0):
		failures.append("movement must never cancel jump clip")

	# 6. Hit-flinch gating: tiny dummy hits (2 dmg / 100 hp) or mid-attack hits do not flinch-lock.
	if BattleMotion.should_play_hit_flinch(2, 100, false, "", 0.0):
		failures.append("2-damage chip hit should not trigger full hit flinch")
	if not BattleMotion.should_play_hit_flinch(25, 100, false, "", 0.0):
		failures.append("heavy 25-damage hit while idle should play hit flinch")
	if BattleMotion.should_play_hit_flinch(25, 100, true, "skill", 0.3):
		failures.append("taking a hit mid-skill should not cancel the player's skill animation")

	# 7. Procedural rig tilt: forward sprint leans forward; windup leans back.
	var sprint_tilt := BattleMotion.compute_rig_tilt(Vector2(0.0, 12.0), 0.0, true, 0.0)
	if sprint_tilt.x <= 0.05:
		failures.append("forward sprint should pitch body slightly forward")
	var windup_tilt := BattleMotion.compute_rig_tilt(Vector2.ZERO, 0.0, false, 0.6)
	if windup_tilt.x >= -0.05:
		failures.append("windup anticipation should pull body back")

	# 8. Animated skill travel: Crushing Leap creates parabolic arc and lands cleanly at zero offset.
	var leap := BattleMotion.create_travel(Vector3(0.0, 0.9, 0.0), Vector3(0.0, 0.9, -8.0), "leap")
	if not bool(leap.get("active", false)):
		failures.append("leap travel should be active for 8 m jump")
	var mid := BattleMotion.sample_travel(leap, 0.14)
	if float(mid["arc_y"]) < 1.5:
		failures.append("leap midpoint should rise into parabolic arc, got %.2f" % float(mid["arc_y"]))
	if (mid["offset"] as Vector3).length() <= 0.1 or (mid["offset"] as Vector3).length() >= 8.0:
		failures.append("leap midpoint offset should interpolate smoothly")
	var done := BattleMotion.sample_travel(leap, 0.25)
	if bool(done["active"]) or (done["offset"] as Vector3).length() > 0.001 or absf(float(done["arc_y"])) > 0.001:
		failures.append("leap travel should finish cleanly at zero offset and zero arc")

	# 9. Combo timing escalation, hit-stop durations, trail width, and body impulse.
	var t0 := BattleMotion.attack_timing("paladin", 0)
	var t2 := BattleMotion.attack_timing("paladin", 2)
	if float(t2["span"]) <= float(t0["span"]) or float(t2["commit"]) <= float(t0["commit"]):
		failures.append("Hit 3 finisher should have longer dramatic span & commit than Hit 1")
	var hs0 := BattleMotion.hit_stop_duration(0, false, false)
	var hs2 := BattleMotion.hit_stop_duration(2, false, false)
	var hsc := BattleMotion.hit_stop_duration(0, true, false)
	if not (hs0 > 0.02 and hs2 > hs0 and hsc > hs2 and hsc < 0.12):
		failures.append("hit-stop should escalate Hit1 < Finisher < Crit within crisp bounds")
	var w0 := BattleMotion.combo_trail_width(0, false, false)
	var w1 := BattleMotion.combo_trail_width(1, false, false)
	var w2 := BattleMotion.combo_trail_width(2, false, false)
	if not (w0 < w1 and w1 < w2):
		failures.append("weapon trail width should escalate across combo hits 1 -> 2 -> 3")
	var imp_wind := BattleMotion.attack_body_impulse(2, 0.10)
	var imp_hit := BattleMotion.attack_body_impulse(2, 0.40)
	if imp_wind.z >= 0.0 or imp_hit.z <= 0.05:
		failures.append("attack body impulse should pull back on wind-up and lunge forward on strike")

	return {"pass": failures.is_empty(), "failures": failures}
