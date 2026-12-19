extends RefCounted
## Unit tests for NetInterp: first-spawn snap, jitter-buffered interpolation,
## angle wrap-around, bounded extrapolation, teleport snapping, and clock slew.

static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. First sample snaps directly without sliding from origin.
	var buf := NetInterp.new_state()
	var snapped := NetInterp.push(buf, 1.0, Vector3(11.0, 0.9, 0.0), -PI / 2.0, Vector3.ZERO, false)
	if not snapped:
		failures.append("first push should snap")
	var first := NetInterp.sample(buf, 1.0, 0.016)
	if (first["pos"] as Vector3).distance_to(Vector3(11.0, 0.9, 0.0)) > 0.001:
		failures.append("first sample pos mismatch: %s" % str(first["pos"]))
	if not bool(first["snapped"]):
		failures.append("first sample should report snapped=true")

	# 2. Midpoint interpolation between two timestamped snapshots.
	NetInterp.push(buf, 1.04, Vector3(11.32, 0.9, 0.0), -PI / 2.0, Vector3(8.0, 0.0, 0.0), false)
	NetInterp.push(buf, 1.08, Vector3(11.64, 0.9, 0.0), -PI / 2.0, Vector3(8.0, 0.0, 0.0), false)
	var mid := NetInterp.sample(buf, 1.06, 0.016)
	var mid_pos: Vector3 = mid["pos"]
	if absf(mid_pos.x - 11.48) > 0.01:
		failures.append("midpoint interp expected x=11.48 got %.3f" % mid_pos.x)
	if not bool(mid["moving"]):
		failures.append("midpoint moving should be true")

	# 3. Angle interpolation wraps cleanly across +PI / -PI without spinning.
	var yaw_buf := NetInterp.new_state()
	NetInterp.push(yaw_buf, 2.0, Vector3.ZERO, PI - 0.1, Vector3.ZERO, false)
	NetInterp.sample(yaw_buf, 2.0, 0.016)
	NetInterp.push(yaw_buf, 2.1, Vector3.ZERO, -PI + 0.1, Vector3.ZERO, false)
	var wrapped := NetInterp.sample(yaw_buf, 2.05, 0.2)
	if absf(absf(float(wrapped["yaw"])) - PI) > 0.15:
		failures.append("yaw wrap should pass near PI, got %.3f" % float(wrapped["yaw"]))

	# 4. Bounded extrapolation never overshoots past MAX_EXTRAP or arena/floor.
	var ext_buf := NetInterp.new_state()
	NetInterp.push(ext_buf, 3.0, Vector3(46.5, 0.9, 0.0), 0.0, Vector3(12.0, -5.0, 0.0), true)
	NetInterp.sample(ext_buf, 3.0, 0.016)
	var ext := NetInterp.sample(ext_buf, 4.0, 0.016)
	var ext_pos: Vector3 = ext["pos"]
	if ext_pos.x > NetInterp.ARENA_HALF + 0.001:
		failures.append("extrapolation escaped arena wall: %.3f" % ext_pos.x)
	if ext_pos.y < NetInterp.FLOOR_Y - 0.001:
		failures.append("extrapolation dipped below floor: %.3f" % ext_pos.y)

	# 5. Large teleport (> SNAP_DIST) snaps cleanly.
	var tele := NetInterp.push(buf, 1.12, Vector3(-30.0, 0.9, 0.0), 0.0, Vector3.ZERO, false)
	if not tele:
		failures.append("large teleport should snap")
	var after_tele := NetInterp.sample(buf, 1.12, 0.016)
	if (after_tele["pos"] as Vector3).distance_to(Vector3(-30.0, 0.9, 0.0)) > 0.001:
		failures.append("teleport sample pos mismatch")

	# 6. Out-of-order old packet is ignored.
	var old_ignored := NetInterp.push(buf, 0.5, Vector3(99.0, 0.9, 99.0), 0.0, Vector3.ZERO, false)
	if old_ignored or (buf["latest_pos"] as Vector3).distance_to(Vector3(-30.0, 0.9, 0.0)) > 0.001:
		failures.append("out-of-order packet should be ignored")

	# 7. Clock offset snaps first time and slews smoothly on small jitter.
	var off0 := NetInterp.update_clock_offset(0.0, false, 10.5, 1.0)
	if absf(off0 - 9.5) > 0.001:
		failures.append("initial clock offset expected 9.5 got %.3f" % off0)
	var off1 := NetInterp.update_clock_offset(off0, true, 10.64, 1.1)
	if off1 <= 9.5 or off1 >= 9.54:
		failures.append("clock offset should slew gently, got %.4f" % off1)

	# 8. Monotonic server-clock tracker: advances with wall time and ignores stale reliable packets.
	var cs := NetInterp.new_clock_state()
	var s0 := NetInterp.sync_clock_monotonic(cs, 10.0, 100.0)
	if not bool(s0["accepted"]) or absf(float(s0["clock"]) - 100.0) > 0.001:
		failures.append("initial monotonic sync expected 100.0 got %s" % str(s0))
	var t_later := NetInterp.sample_monotonic_clock(cs, 11.25, 0.0)
	if absf(t_later - 101.25) > 0.001:
		failures.append("monotonic clock should advance 1:1 with wall time, got %.3f" % t_later)
	# Delayed reliable sync_tower_state arrives 4s behind newest server timestamp.
	var stale := NetInterp.sync_clock_monotonic(cs, 11.30, 96.0)
	if bool(stale["accepted"]):
		failures.append("stale reliable timestamp should be rejected")
	if float(stale["clock"]) < t_later - 0.0001:
		failures.append("stale packet rewound client clock from %.3f to %.3f" % [t_later, float(stale["clock"])])
	var t_after_stale := NetInterp.sample_monotonic_clock(cs, 11.50, 0.0)
	if absf(t_after_stale - 101.50) > 0.001:
		failures.append("clock offset was corrupted by stale packet, got %.3f" % t_after_stale)
	# Slightly jittered newer packet must still never rewind sampled clock.
	var jitter := NetInterp.sync_clock_monotonic(cs, 11.51, 101.48)
	if float(jitter["clock"]) < t_after_stale - 0.0001:
		failures.append("jittered packet rewound monotonic clock from %.3f to %.3f" % [t_after_stale, float(jitter["clock"])])

	# 9. Multi-zone floor clamp: War zone (Y=-800) and Tower floor (Y=+400) never pull toward Y=0.9.
	var war_floor := -800.0 + 0.9
	var war_buf := NetInterp.new_state()
	NetInterp.push(war_buf, 5.0, Vector3(0.0, war_floor, 0.0), 0.0, Vector3(0.0, -4.0, 0.0), false)
	NetInterp.sample(war_buf, 5.0, 0.016, war_floor)
	var war_ext := NetInterp.sample(war_buf, 5.2, 0.016, war_floor)
	if absf((war_ext["pos"] as Vector3).y - war_floor) > 0.01:
		failures.append("war zone floor extrapolation expected %.2f got %.2f" % [war_floor, (war_ext["pos"] as Vector3).y])

	var tower_floor := 400.0 + 0.9
	var tower_buf := NetInterp.new_state()
	NetInterp.push(tower_buf, 6.0, Vector3(0.0, tower_floor, 0.0), 0.0, Vector3(0.0, -4.0, 0.0), false)
	NetInterp.sample(tower_buf, 6.0, 0.016, tower_floor)
	var tower_ext := NetInterp.sample(tower_buf, 6.2, 0.016, tower_floor)
	if absf((tower_ext["pos"] as Vector3).y - tower_floor) > 0.01:
		failures.append("tower floor extrapolation expected %.2f got %.2f" % [tower_floor, (tower_ext["pos"] as Vector3).y])

	# 10. CSP reconciliation. A snapshot is compared with what the client
	# predicted for the tick the server reports (acked input + ticks since),
	# so latency alone never moves the player.
	var csp := NetInterp.new_csp_state()
	var r0 := NetInterp.reconcile_csp(csp, Vector3.ZERO, Vector3(5.0, 0.9, 5.0), 0, 0, true, false)
	if not bool(r0["snapped"]) or (r0["pos"] as Vector3).distance_to(Vector3(5.0, 0.9, 5.0)) > 0.001:
		failures.append("forced CSP reconcile must snap to auth pos")
	# Walk +X at 0.1 m per tick for 40 ticks, one input every 2 ticks.
	var walk := Vector3(5.0, 0.9, 5.0)
	var seq := 0
	for tick in 40:
		if tick % 2 == 0:
			seq += 1
			NetInterp.record_csp_sample(csp, seq)
		NetInterp.begin_csp_tick(csp, walk)
		walk.x += 0.1
	# The server is 12 ticks behind (about 200 ms): it acks input 14, sent at
	# tick 26, and has run 2 ticks with it. Its position is the client's at 28.
	var behind := Vector3(5.0 + 0.1 * 28.0, 0.9, 5.0)
	var r1 := NetInterp.reconcile_csp(csp, walk, behind, 14, 2, false, true)
	if bool(r1["corrected"]) or float(r1["err"]) > 0.001:
		failures.append("CSP must not correct a snapshot that only lags, err=%.3f" % float(r1["err"]))
	# The same input acked again, one tick older, still lines up.
	var r1b := NetInterp.reconcile_csp(csp, walk, behind + Vector3(0.1, 0.0, 0.0), 14, 3, false, true)
	if bool(r1b["corrected"]) or not bool(r1b["matched"]):
		failures.append("CSP must match a repeated ack of the same input")
	# Small 0.15 m disagreement while moving stays inside the deadband.
	var r1c := NetInterp.reconcile_csp(csp, walk, behind + Vector3(0.25, 0.0, 0.0), 14, 3, false, true)
	if bool(r1c["corrected"]):
		failures.append("CSP 0.15 m disagreement while moving should stay inside deadband")
	# A real 1.2 m drift nudges partway without a hard snap.
	var drift := Vector3(5.0 + 0.1 * 30.0 - 1.2, 0.9, 5.0)
	var r2 := NetInterp.reconcile_csp(csp, walk, drift, 15, 2, false, true)
	if bool(r2["snapped"]) or not bool(r2["corrected"]):
		failures.append("CSP moderate drift 1.2m should soft-correct without snap")
	var stepped := (r2["pos"] as Vector3).x
	if stepped >= walk.x or stepped <= walk.x - 1.2:
		failures.append("CSP soft-correct should step partway toward auth pos, got %.3f" % stepped)
	# The nudge is hidden from the eye at first and fades out.
	if (csp["visual_error"] as Vector3).length() < 0.05:
		failures.append("CSP soft-correct must leave a visual error to fade")
	NetInterp.decay_csp_error(csp, 1.0)
	if (csp["visual_error"] as Vector3).length() > 0.001:
		failures.append("CSP visual error must fade out")
	# An ack with no recorded input only snaps on a very large gap.
	var r2b := NetInterp.reconcile_csp(csp, walk, walk - Vector3(2.0, 0.0, 0.0), 999, 0, false, true)
	if bool(r2b["corrected"]):
		failures.append("CSP must not soft-correct an unmatched ack")
	# Hard teleport (> CSP_HARD_SNAP_DIST) snaps immediately and clears visual error.
	var r3 := NetInterp.reconcile_csp(csp, walk, Vector3(30.0, 0.9, 5.0), 16, 0, false, false)
	if not bool(r3["snapped"]) or (r3["pos"] as Vector3).distance_to(Vector3(30.0, 0.9, 5.0)) > 0.001:
		failures.append("CSP teleport > 4.5m must hard-snap")

	return {"pass": failures.is_empty(), "failures": failures}
