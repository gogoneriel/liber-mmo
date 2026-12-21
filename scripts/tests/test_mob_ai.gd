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

	# 2b. Mid-chase vanish: locked target going stealthed drops chase and returns home.
	var visible := [{"id": 2, "pos": post + Vector3(5.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	MobAI.step(ai, post, post, 6.15, 0.0, true, visible, rng)
	if str(ai["mode"]) != "chase":
		failures.append("setup chase before stealth drop failed")
	var vanished := [{"id": 2, "pos": post + Vector3(5.0, 0.0, 0.0), "alive": true, "stealthed": true, "same_faction": false}]
	var cmd_drop := MobAI.step(ai, post + Vector3(2.0, 0.0, 0.0), post, 6.2, 0.0, true, vanished, rng)
	if str(ai["mode"]) != "return" and str(ai["mode"]) != "wander":
		failures.append("chase did not drop when the target vanished")
	if int(ai.get("target_id", -1)) != 0:
		failures.append("vanished target stayed locked after stealth drop")
	var _drop_intent: Vector2 = cmd_drop.get("intent", Vector2.ZERO)

	# 3. Sight inside 10 m starts chase at CHASE_SPEED.
	ai = MobAI.new_state(post)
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

	# 9. Tower mode: flanking & ally separation push stacked mobs apart while chasing.
	var t_melee := MobAI.new_state(post)
	MobAI.on_damaged(t_melee, 11)
	var player_mid := [{"id": 11, "pos": post + Vector3(6.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var ally_south := [{"id": 99, "pos": post + Vector3(0.0, 0.0, 0.8), "hp_ratio": 1.0, "alive": true}]
	var cmd_sep := MobAI.step(t_melee, post, post, 1.0, 10.0, true, player_mid, rng, -1.0, {
		"tower_mode": true, "class_code": "warrior", "is_boss": false,
		"allies": ally_south, "ready_slots": {}, "next_skill_at": 99.0, "self_hp_ratio": 1.0,
	})
	var sep_intent: Vector2 = cmd_sep["intent"]
	if sep_intent.x <= 0.0 or sep_intent.y >= 0.0:
		failures.append("tower melee separation did not steer away from close south ally")

	# 10. Tower mode: ranged mob kites backward when player closes inside KITE_MIN_DIST.
	var t_archer := MobAI.new_state(post)
	MobAI.on_damaged(t_archer, 12)
	var close_player := [{"id": 12, "pos": post + Vector3(3.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var cmd_kite := MobAI.step(t_archer, post, post, 1.0, 10.0, true, close_player, rng, TowerData.RANGED_HOLD_DIST, {
		"tower_mode": true, "class_code": "archer", "is_boss": false,
		"allies": [], "ready_slots": {}, "next_skill_at": 99.0, "self_hp_ratio": 1.0,
	})
	if (cmd_kite["intent"] as Vector2).x >= -0.1:
		failures.append("tower ranged mob did not kite away from close player")

	# 11. Tower mode: class skill wind-up produces typed telegraph, fills, and emits cast_slot; CC interrupts it.
	var t_boss := MobAI.new_state(post)
	MobAI.on_damaged(t_boss, 13)
	var mid_foe := [{"id": 13, "pos": post + Vector3(9.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
	var w_kit := SkillData.get_kit("warrior")
	var ready := {"charge": {"slot": 1, "skill": w_kit[1]}}
	var boss_opts := {
		"tower_mode": true, "class_code": "warrior", "is_boss": true,
		"allies": [], "ready_slots": ready, "next_skill_at": 0.0, "self_hp_ratio": 1.0,
	}
	var cmd_sk_wu := MobAI.step(t_boss, post, post, 2.0, 10.0, true, mid_foe, rng, -1.0, boss_opts)
	if str(t_boss["mode"]) != "windup" or not bool(cmd_sk_wu["telegraph"]) or str(cmd_sk_wu["telegraph_kind"]) != "lane":
		failures.append("tower warrior did not wind up charge with lane telegraph")
	var cmd_sk_mid := MobAI.step(t_boss, post, post, 2.34, 10.0, true, mid_foe, rng, -1.0, boss_opts)
	if float(cmd_sk_mid["windup_progress"]) < 0.4 or float(cmd_sk_mid["windup_progress"]) > 0.65:
		failures.append("tower skill windup progress did not advance mid-windup")
	var cmd_sk_fire := MobAI.step(t_boss, post, post, 2.8, 10.0, true, mid_foe, rng, -1.0, boss_opts)
	if int(cmd_sk_fire["cast_slot"]) != 1 or bool(cmd_sk_fire["swing"]):
		failures.append("tower skill windup did not fire cast_slot 1")
	# CC interruption during skill windup clears windup_slot without firing cast.
	MobAI.step(t_boss, post, post, 5.0, 10.0, true, mid_foe, rng, -1.0, boss_opts)
	var cmd_sk_cc := MobAI.step(t_boss, post, post, 5.2, 10.0, false, mid_foe, rng, -1.0, boss_opts)
	if int(cmd_sk_cc["cast_slot"]) != 0 or bool(cmd_sk_cc["telegraph"]) or str(t_boss["mode"]) != "chase":
		failures.append("CC did not cleanly interrupt tower skill windup")

	# 12. Tower mode: White Mage heals a wounded ally mob when cure is ready.
	var t_healer := MobAI.new_state(post)
	MobAI.on_damaged(t_healer, 14)
	var wm_kit := SkillData.get_kit("white_mage")
	var cmd_heal := MobAI.step(t_healer, post, post, 3.0, 10.0, true, mid_foe, rng, TowerData.RANGED_HOLD_DIST, {
		"tower_mode": true, "class_code": "white_mage", "is_boss": false,
		"allies": [{"id": 77, "pos": post + Vector3(0.0, 0.0, 4.0), "hp_ratio": 0.4, "alive": true}],
		"ready_slots": {"cure": {"slot": 2, "skill": wm_kit[2]}},
		"next_skill_at": 0.0, "self_hp_ratio": 1.0,
	})
	if str(t_healer["mode"]) != "windup" or int(t_healer["windup_target"]) != 77 or int(t_healer["windup_slot"]) != 2:
		failures.append("tower white_mage did not target wounded ally with cure")

	# 13. The dummy casts an enemy or dash skill only inside that skill's own
	# reach. Every class kit is walked with just that skill ready: a quarter
	# meter past the reach picks nothing, a meter inside picks its slot.
	var reach_origin := Vector3.ZERO
	for class_code in SkillData.CLASSES:
		var reach_kit := SkillData.get_kit(class_code)
		for i in reach_kit.size():
			var reach_skill: Dictionary = reach_kit[i]
			var reach := float(reach_skill.get("range", 0.0))
			var reach_target := str(reach_skill.get("target", ""))
			if reach <= 0.0 or (reach_target != "enemy" and reach_target != "dash"):
				continue
			var reach_key := str(reach_skill.get("key", ""))
			var reach_opts := {
				"class_code": class_code, "is_boss": true, "allies": [], "self_hp_ratio": 1.0,
				"ready_slots": {reach_key: {"slot": i + 1, "skill": reach_skill}},
			}
			var past := MobAI._pick_tower_skill(reach_origin, Vector3(reach + 0.25, 0.0, 0.0), 5, reach + 0.25, 0.0, reach_opts)
			if not past.is_empty():
				failures.append("%s %s was cast past its %.0f m reach" % [class_code, reach_key, reach])
			var inside := MobAI._pick_tower_skill(reach_origin, Vector3(reach - 1.0, 0.0, 0.0), 5, reach - 1.0, 0.0, reach_opts)
			if int(inside.get("slot", 0)) != i + 1:
				failures.append("%s %s was not cast inside its %.0f m reach" % [class_code, reach_key, reach])

	# 14. Lower Mines creatures (MobKits): never kite like mages/archers even when
	# placed on legacy black_mage/white_mage/archer floor posts, and pick only their
	# own D&D creature skills (zero legacy spell fallback).
	for legacy_cls in ["black_mage", "white_mage", "archer"]:
		var lm_ai := MobAI.new_state(post)
		MobAI.on_damaged(lm_ai, 21)
		var lm_close := [{"id": 21, "pos": post + Vector3(3.0, 0.0, 0.0), "alive": true, "stealthed": false, "same_faction": false}]
		var cmd_lm := MobAI.step(lm_ai, post, post, 1.0, 10.0, true, lm_close, rng, TowerData.RANGED_HOLD_DIST, {
			"tower_mode": true, "class_code": legacy_cls, "creature": "mine_raider", "is_boss": false,
			"allies": [], "ready_slots": {}, "next_skill_at": 99.0, "self_hp_ratio": 1.0,
		})
		if (cmd_lm["intent"] as Vector2).x <= 0.0:
			failures.append("mine_raider on %s post kited instead of closing to melee" % legacy_cls)

	# 15. Lower Mines creature skill selection: each creature picks its own skills
	# and ignores any legacy class keys even if placed on a black_mage/white_mage slot.
	var bm_kit := SkillData.get_kit("black_mage")
	var fake_legacy_ready := {
		"black_rain": {"slot": 5, "skill": bm_kit[5]},
		"dark_bolt": {"slot": 4, "skill": bm_kit[4]},
	}
	var no_legacy := MobAI._pick_tower_skill(reach_origin, Vector3(7.0, 0.0, 0.0), 5, 7.0, 0.0, {
		"class_code": "black_mage", "creature": "mine_warchief", "is_boss": true,
		"allies": [], "self_hp_ratio": 1.0, "ready_slots": fake_legacy_ready,
	})
	if not no_legacy.is_empty():
		failures.append("mine_warchief picked legacy black_mage spell instead of returning empty")

	# Verify every Lower Mines creature picks its authored skills at tactical distances.
	var lm_checks := [
		{"creature": "mine_goblin", "key": "goblin_lunge", "slot": 1, "dist": 6.0, "kind": "lane"},
		{"creature": "mine_goblin", "key": "goblin_hamstring", "slot": 2, "dist": 2.4, "kind": "ring"},
		{"creature": "mine_goblin", "key": "goblin_powder_toss", "slot": 3, "dist": 7.0, "kind": "ring"},
		{"creature": "mine_raider", "key": "orc_aggressive_rush", "slot": 1, "dist": 7.0, "kind": "lane"},
		{"creature": "mine_raider", "key": "orc_reckless_cleave", "slot": 2, "dist": 2.6, "kind": "ring"},
		{"creature": "mine_ogre", "key": "ogre_greatclub_smash", "slot": 1, "dist": 3.2, "kind": "ring"},
		{"creature": "mine_ogre", "key": "ogre_boulder_hurl", "slot": 2, "dist": 9.0, "kind": "ring"},
		{"creature": "mine_warchief", "key": "orc_battle_cry", "slot": 1, "dist": 8.0, "kind": "ring"},
		{"creature": "mine_warchief", "key": "warchief_sundering_cleave", "slot": 2, "dist": 3.2, "kind": "ring"},
		{"creature": "mine_warchief", "key": "warchief_leap", "slot": 3, "dist": 8.5, "kind": "ring"},
	]
	for chk in lm_checks:
		var ccode := str(chk["creature"])
		var ckey := str(chk["key"])
		var cslot := int(chk["slot"])
		var cdist := float(chk["dist"])
		var cskill := MobKits.get_slot(ccode, cslot)
		var cpick := MobAI._pick_tower_skill(reach_origin, Vector3(cdist, 0.0, 0.0), 5, cdist, 0.0, {
			"class_code": "black_mage", "creature": ccode, "is_boss": ccode == "mine_warchief",
			"allies": [], "self_hp_ratio": 1.0,
			"ready_slots": {ckey: {"slot": cslot, "skill": cskill}},
		})
		if int(cpick.get("slot", 0)) != cslot or str(cpick.get("kind", "")) != str(chk["kind"]):
			failures.append("%s did not pick %s (got %s)" % [ccode, ckey, str(cpick)])

	# 16. Floors 6+ original creatures (e.g. tower_eye) retain original class-echo behavior.
	var eye_pick := MobAI._pick_tower_skill(reach_origin, Vector3(9.0, 0.0, 0.0), 5, 9.0, 0.0, {
		"class_code": "black_mage", "creature": "tower_eye", "is_boss": true,
		"allies": [], "self_hp_ratio": 1.0, "ready_slots": fake_legacy_ready,
	})
	if int(eye_pick.get("slot", 0)) != 5:
		failures.append("Floors 6+ tower_eye lost its original black_rain class-echo pick")

	return {"pass": failures.is_empty(), "failures": failures}
