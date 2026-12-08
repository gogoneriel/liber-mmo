extends RefCounted
## Unit tests for MobAI: wander, chase on sight or ranged hit, wind-up
## telegraph, swing delivery, CC interruption, stealth blind, and leash return.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var post := Vector3(-36.0, 1.5, -12.0)

	# 1. Wander picks a goal within WANDER_RADIUS and moves slowly toward it.
	var ai := MobAI.new_state(post)
	var cmd := MobAI.step(ai, post, post, 0.0, 0.0, true, [], rng)
	if str(ai["mode"]) != "wander":
		failures.append("initial state is not wander")
	var goal: Vector3 = ai["wander_goal"]
	if Vector2(goal.x - post.x, goal.z - post.z).length() > MobData.WANDER_RADIUS + 0.01:
		failures.append("wander goal exceeded WANDER_RADIUS")
	var cmd_walk := MobAI.step(ai, post, post, 5.0, 0.0, true, [], rng)
	if not is_equal_approx((cmd_walk["intent"] as Vector2).length(), MobData.WANDER_SPEED):
		failures.append("wander speed does not match WANDER_SPEED")

	# 2. Player outside sight does not aggro; stealthed player inside sight does not aggro.
	var far_player := [{"id": 2, "pos": post + Vector3(15.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	MobAI.step(ai, post, post, 6.0, 0.0, true, far_player, rng)
	if str(ai["mode"]) != "wander":
		failures.append("aggroed on player beyond SIGHT_RANGE")
	var stealth_player := [{"id": 2, "pos": post + Vector3(3.0, 0.0, 0.0), "alive": true, "stealthed": true, "same_faction": false}]
	MobAI.step(ai, post, post, 6.1, 0.0, true, stealth_player, rng)
	if str(ai["mode"]) != "wander":
		failures.append("aggroed on stealthed player")

	# 3. Sight inside 10 m starts chase at CHASE_SPEED.
	var near_player := [{"id": 2, "pos": post + Vector3(6.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_chase := MobAI.step(ai, post, post, 6.2, 0.0, true, near_player, rng)
	if str(ai["mode"]) != "chase" or int(ai["target_id"]) != 2:
		failures.append("did not enter chase for player within SIGHT_RANGE")
	if not is_equal_approx((cmd_chase["intent"] as Vector2).length(), MobData.CHASE_SPEED):
		failures.append("chase intent length is not CHASE_SPEED")

	# 4. Inside Golpe reach: enters windup, shows telegraph, locks facing, then swings at WINDUP_TIME.
	var melee_player := [{"id": 2, "pos": post + Vector3(2.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_wu := MobAI.step(ai, post, post, 7.0, 0.0, true, melee_player, rng)
	if str(ai["mode"]) != "windup" or not bool(cmd_wu["telegraph"]) or bool(cmd_wu["swing"]):
		failures.append("did not start windup with telegraph inside melee reach")
	var locked_yaw := float(cmd_wu["telegraph_yaw"])
	# Even if the player moves behind during windup, facing stays locked!
	var dodged_player := [{"id": 2, "pos": post + Vector3(-2.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_mid := MobAI.step(ai, post, post, 7.3, 0.0, true, dodged_player, rng)
	if not bool(cmd_mid["telegraph"]) or not is_equal_approx(float(cmd_mid["face_yaw"]), locked_yaw):
		failures.append("windup did not keep facing locked")
	var cmd_fire := MobAI.step(ai, post, post, 7.65, 0.0, true, dodged_player, rng)
	if not bool(cmd_fire["swing"]) or bool(cmd_fire["telegraph"]) or str(ai["mode"]) != "chase":
		failures.append("windup did not fire swing at WINDUP_TIME")

	# 5. Stun (can_act = false) interrupts windup and clears telegraph.
	MobAI.step(ai, post, post, 9.0, 0.0, true, melee_player, rng)
	if str(ai["mode"]) != "windup":
		failures.append("did not re-enter windup")
	var cmd_cc := MobAI.step(ai, post, post, 9.2, 0.0, false, melee_player, rng)
	if bool(cmd_cc["telegraph"]) or bool(cmd_cc["swing"]) or str(ai["mode"]) != "chase":
		failures.append("stun did not interrupt windup")

	# 6. Past LEASH_RANGE from post transitions to return and walks home to wander.
	var far_pos := post + Vector3(MobData.LEASH_RANGE + 1.0, 0.0, 0.0)
	var cmd_leash := MobAI.step(ai, far_pos, post, 10.0, 0.0, true, [{"id": 2, "pos": far_pos + Vector3(4.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}], rng)
	if str(ai["mode"]) != "return" or (cmd_leash["intent"] as Vector2).x >= 0.0:
		failures.append("did not leash and head back to post past LEASH_RANGE")
	MobAI.step(ai, post + Vector3(0.2, 0.0, 0.0), post, 12.0, 0.0, true, [], rng)
	if str(ai["mode"]) != "wander":
		failures.append("did not resume wander on reaching post")

	# 7. Hit from outside SIGHT_RANGE triggers aggro via on_damaged.
	var ai2 := MobAI.new_state(post)
	MobAI.on_damaged(ai2, 7)
	var sniper := [{"id": 7, "pos": post + Vector3(16.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_aggro := MobAI.step(ai2, post, post, 1.0, 0.0, true, sniper, rng)
	if str(ai2["mode"]) != "chase" or int(ai2["target_id"]) != 7 or (cmd_aggro["intent"] as Vector2).x <= 0.0:
		failures.append("ranged hit outside SIGHT_RANGE did not aggro the mob")

	# 8. A mage hold stops at the shot distance. Inside it, the mob casts
	# instead of walking into the Golpe arc. Past it, the mob still closes.
	var mage := MobAI.new_state(post)
	MobAI.on_damaged(mage, 9)
	var in_shot := [{"id": 9, "pos": post + Vector3(8.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_hold := MobAI.step(mage, post, post, 1.0, 0.0, true, in_shot, rng, AimRules.CHASE_ARROW_STOP)
	if (cmd_hold["intent"] as Vector2).length() > 0.01 or str(mage["mode"]) != "windup":
		failures.append("a mage inside the shot stop still walked toward melee")
	var far_shot := [{"id": 9, "pos": post + Vector3(18.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var closing := MobAI.new_state(post)
	MobAI.on_damaged(closing, 9)
	var cmd_close := MobAI.step(closing, post, post, 1.0, 0.0, true, far_shot, rng, AimRules.CHASE_ARROW_STOP)
	if str(closing["mode"]) != "chase" or (cmd_close["intent"] as Vector2).x <= 0.0:
		failures.append("a mage past the shot stop did not close to cast range")

	return {"pass": failures.is_empty(), "failures": failures}
