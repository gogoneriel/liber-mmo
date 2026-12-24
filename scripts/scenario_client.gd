extends Node
## Headless scenario driver (milestones 2 and 3): one client role in one
## autotest scenario. It holds the real keys the player would hold
## (Input.parse_input_event) along the waypoint steps, watches only the
## synced state, prints exactly one selftest line and exits 0 — or prints
## `selftest: fail {scenario}` and exits 1. The choreography comes from
## docs/design/milestone-2.md and docs/design/classes.md.
##
## Steps are plain dictionaries so no lambdas live in literals:
##   {"type": "hold", "key": KEY_D, "x": 4.0, "cmp": ">="}
##   {"type": "hold", "key": KEY_S, "alive": true}   (until own life state)
##   {"type": "hold", "key": KEY_W, "moved": 2.0}    (until moved from arm point)
##   {"type": "tap", "key": KEY_1, "after": 1.0}
##   {"type": "wait", "time": 3.0, "collect": "capture_contest"}
##   {"type": "wait_until", "cond": "other_dead", "note": "death_clock"}
##   {"type": "check", "check": "combat_final"}

const STEP_TIMEOUT := 40.0
const CLASS_PASS_LINES := {
	"class-paladin": "selftest: class ok class=paladin mesh=tripo_paladin weapon=crystal_longsword shield=kite_shield",
	"class-warrior": "selftest: class ok class=warrior mesh=tripo_warrior weapon=crystal_greatsword silhouette=two-handed",
"class-assassin": "selftest: class ok class=assassin mesh=tripo_assassin weapon=crystal_daggers silhouette=dagger",
"class-archer": "selftest: class ok class=archer mesh=tripo_archer weapon=crystal_bow silhouette=bow",
"class-white_mage": "selftest: class ok class=white_mage mesh=tripo_white_mage weapon=radiant_staff silhouette=staff",
	"class-black_mage": "selftest: class ok class=black_mage mesh=tripo_black_mage weapon=shadow_staff silhouette=staff",
}

var scenario := ""
var steps: Array = []
var step_index := 0
var armed := false
var hold_key := 0
var hold_sprint := false
var steer_keys := {"x": 0, "z": 0}
var hold_from := Vector3.ZERO
var tap_released := false
var deadline := 0.0
var wait_left := 0.0
var finished := false
var notes := {}
var observations: Array = []
var _pending_duel_from := 0
var _pending_trade_from := 0
var _saw_duel_active := false
var _saw_war_superchat := false


func _ready() -> void:
	if not Game.duel_invite_received.is_connected(_on_duel_invite):
		Game.duel_invite_received.connect(_on_duel_invite)
	if not Game.trade_invite_received.is_connected(_on_trade_invite):
		Game.trade_invite_received.connect(_on_trade_invite)
	if Game.has_signal("war_superchat_received") and not Game.war_superchat_received.is_connected(_on_war_superchat_scn):
		Game.war_superchat_received.connect(_on_war_superchat_scn)
	_build_plan()


func _exit_tree() -> void:
	if Game.duel_invite_received.is_connected(_on_duel_invite):
		Game.duel_invite_received.disconnect(_on_duel_invite)
	if Game.trade_invite_received.is_connected(_on_trade_invite):
		Game.trade_invite_received.disconnect(_on_trade_invite)
	if Game.has_signal("war_superchat_received") and Game.war_superchat_received.is_connected(_on_war_superchat_scn):
		Game.war_superchat_received.disconnect(_on_war_superchat_scn)


func _on_war_superchat_scn(_s: String, _n: String, _t: String, _txt: String) -> void:
	_saw_war_superchat = true


func _on_duel_invite(challenger_id: int, _n: String, _c: String, _w: int) -> void:
	_pending_duel_from = challenger_id


func _on_trade_invite(from_id: int, _n: String) -> void:
	_pending_trade_from = from_id


func _physics_process(delta: float) -> void:
	if finished or steps.is_empty() or step_index >= steps.size():
		return
	_observe()
	var step: Dictionary = steps[step_index]
	if not armed:
		_arm(step)
	match str(step["type"]):
		"hold":
			if _hold_done(step):
				_release(hold_key)
				hold_key = 0
				_advance()
			elif Game.clock() > deadline:
				_fail()
		"wait":
			if "collect" in step:
				_collect(str(step["collect"]))
			wait_left -= delta
			if wait_left <= 0.0:
				_advance()
		"wait_until":
			if _cond_met(str(step["cond"])):
				if "note" in step and not notes.has(str(step["note"])):
					notes[str(step["note"])] = Game.clock()
				_advance()
			elif Game.clock() > deadline:
				_fail()
		"tap":
			# A spare Golpe after the kill must not postpone the death clock.
			if step.has("stop") and _cond_met(str(step["stop"])):
				_release(int(step["key"]))
				_advance()
			elif tap_released:
				wait_left -= delta
				if wait_left <= 0.0:
					_advance()
			else:
				_release(int(step["key"]))
				tap_released = true
				wait_left = float(step.get("after", 0.0))
		"hold_time":
			wait_left -= delta
			if wait_left <= 0.0:
				_release(hold_key)
				hold_key = 0
				if hold_sprint:
					_release(KEY_SHIFT)
					hold_sprint = false
				_advance()
		"steer_mob":
			if _steer_mob_step(step):
				_release_steer()
				_advance()
			elif Game.clock() > deadline:
				_release_steer()
				_fail()
		"act":
			_do_act(str(step["act"]), step)
			_advance()
		"kill_mob":
			if _kill_mob_step(step, delta):
				_release_steer()
				_advance()
			elif Game.clock() > deadline:
				_release_steer()
				_fail()
		"check":
			var verdict := _check(str(step["check"]))
			if bool(verdict.get("done", false)):
				_finish(str(verdict.get("line", "")), bool(verdict.get("pass", false)))
			elif bool(verdict.get("pass", false)):
				_advance()
			elif Game.clock() > deadline:
				_fail()


## ------------------------------------------------------------------ helpers --

func me() -> CharacterBody3D:
	for node in get_tree().get_nodes_in_group("players"):
		if node.is_mob or node.is_clone or str(node.info.get("faction", "")) == "npc":
			continue
		if CastleLayout.is_castle_npc_id(node.owner_id):
			continue
		if Game.preview or node.owner_id == multiplayer.get_unique_id():
			return node
	return null


func other() -> CharacterBody3D:
	var mine := multiplayer.get_unique_id()
	for node in get_tree().get_nodes_in_group("players"):
		if node.is_mob or node.is_clone or str(node.info.get("faction", "")) == "npc":
			continue
		if CastleLayout.is_castle_npc_id(node.owner_id):
			continue
		if not Game.players.has(node.owner_id):
			continue
		if node.owner_id != mine:
			return node
	return null


## Mob by camp index (0 = north, 1 = center, 2 = south), found by its fixed id.
func _mob_by_index(index: int) -> CharacterBody3D:
	var wanted := MobData.mob_id(index)
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and pawn.owner_id == wanted:
			return pawn
	return null


## The south training mob (closest to the Arbone spawn), for the mob scenario.
func _mob() -> CharacterBody3D:
	var south := _mob_by_index(2)
	if south != null:
		return south
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if str(pawn.info.get("faction", "")) == "mob":
			return pawn
	return null


## The aim scenario's target: the south mob, pinned by its fixed id so
## wandering never confuses which mob is tested.
func _aim_mob() -> CharacterBody3D:
	return _mob_by_index(2)


func hud() -> Node:
	return get_tree().get_first_node_in_group("hud")


func _arm(step: Dictionary) -> void:
	armed = true
	tap_released = false
	match str(step["type"]):
		"hold":
			hold_key = int(step["key"])
			hold_from = me().position if me() != null else Vector3.ZERO
			_press(hold_key)
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))
		"hold_time":
			hold_key = int(step["key"])
			hold_sprint = bool(step.get("sprint", false))
			if hold_sprint:
				_press(KEY_SHIFT)
			_press(hold_key)
			wait_left = float(step.get("time", 0.0))
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))
		"steer_mob", "kill_mob":
			_release_steer()
			notes["kill_seen_alive"] = false
			notes["attack_cd"] = 0.0
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))
		"wait":
			wait_left = float(step["time"])
		"wait_until":
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))
		"tap":
			_press(int(step["key"]))
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))
		"check":
			deadline = Game.clock() + float(step.get("timeout", STEP_TIMEOUT))


func _hold_done(step: Dictionary) -> bool:
	var pawn := me()
	if pawn == null:
		return false
	if "alive" in step:
		return pawn.alive == bool(step["alive"])
	# Position conditions read the freshest server position (remote_target),
	# not the interpolated view: the stop intent still lands up to one
	# 20 Hz tick late, so the server overshoots each waypoint by ~0.45 m.
	# The waypoints below carry margins for exactly that overshoot.
	var pos := _server_pos(pawn)
	if "moved" in step:
		return Vector2(pawn.position.x - hold_from.x, pawn.position.z - hold_from.z).length() >= float(step["moved"])
	if "x" in step:
		return pos.x >= float(step["x"]) if str(step["cmp"]) == ">=" else pos.x <= float(step["x"])
	if "z" in step:
		return pos.z >= float(step["z"]) if str(step["cmp"]) == ">=" else pos.z <= float(step["z"])
	return true


func _server_pos(pawn: CharacterBody3D) -> Vector3:
	if pawn.remote_has_target:
		return pawn.remote_target
	return pawn.position


func _steer_mob_step(step: Dictionary) -> bool:
	var pawn := me()
	var target_mob := _mob_by_index(int(step.get("index", 2)))
	if pawn == null or target_mob == null:
		return false
	var my_pos := _server_pos(pawn)
	var mob_pos := _server_pos(target_mob)
	if step.has("max_dz"):
		var max_dz := float(step["max_dz"])
		var min_dz := float(step.get("min_dz", 0.4))
		var max_dx := float(step.get("max_dx", 0.85))
		var rel_x := my_pos.x - mob_pos.x
		var rel_z := my_pos.z - mob_pos.z
		if absf(rel_x) <= max_dx and rel_z >= min_dz and rel_z <= max_dz:
			return true
		var want_x := 0
		if absf(rel_x) > max_dx * 0.6:
			want_x = KEY_A if rel_x > 0.0 else KEY_D
		var want_z := 0
		if rel_z > max_dz:
			want_z = KEY_W
		elif rel_z < min_dz:
			want_z = KEY_S
		_set_steer_axis("x", want_x)
		_set_steer_axis("z", want_z)
		return false
	var goal_x := mob_pos.x + float(step.get("dx", 0.0))
	var goal_z := mob_pos.z + float(step.get("dz", 0.0))
	var tol := float(step.get("tol", 1.1))
	var dx := goal_x - my_pos.x
	var dz := goal_z - my_pos.z
	if Vector2(dx, dz).length() <= tol:
		return true
	var want_x := 0
	if absf(dx) > tol * 0.55:
		want_x = KEY_D if dx > 0.0 else KEY_A
	var want_z := 0
	if absf(dz) > tol * 0.55:
		want_z = KEY_S if dz > 0.0 else KEY_W
	_set_steer_axis("x", want_x)
	_set_steer_axis("z", want_z)
	return false


func _set_steer_axis(axis: String, key: int) -> void:
	var current := int(steer_keys[axis])
	if current == key:
		return
	if current != 0:
		_release(current)
	steer_keys[axis] = key
	if key != 0:
		_press(key)


func _release_steer() -> void:
	_set_steer_axis("x", 0)
	_set_steer_axis("z", 0)


func _advance() -> void:
	armed = false
	step_index += 1


func _collect(name: String) -> void:
	if name == "capture_contest":
		if absf(Game.c_control - float(notes.get("contest_start_control", 0.0))) >= 0.5:
			notes["contest_broken"] = true
		if Game.c_score["aethor"] != 0 or Game.c_score["drakhar"] != 0:
			notes["contest_broken"] = true


func _cond_met(cond: String) -> bool:
	var pawn := me()
	var mate := other()
	match cond:
		"me_exists":
			return pawn != null
		"other_exists":
			return pawn != null and mate != null
		"me_outside_safe":
			return pawn != null and not TowerData.is_in_safe_zone(_server_pos(pawn))
		"other_outside_safe":
			return mate != null and not TowerData.is_in_safe_zone(_server_pos(mate))
		"other_dead":
			return mate != null and not mate.alive
		"other_close":
			if pawn == null or mate == null or not mate.alive:
				return false
			var a := _server_pos(pawn)
			var b := _server_pos(mate)
			return Vector2(a.x - b.x, a.z - b.z).length() <= 2.2
		"me_dead":
			return pawn != null and not pawn.alive
		"other_alive_full":
			return mate != null and mate.alive and int(float(mate.state.get("hp", 0.0))) >= 100
		"other_in_radius":
			return mate != null and _in_radius_xz(mate.position, 8.0)
		"other_out_radius":
			return mate == null or not _in_radius_xz(mate.position, 8.0)
		"phase_encerrada":
			return Game.c_phase == "encerrada"
		"phase_not_encerrada":
			return Game.c_phase != "encerrada"
		"draw_encerrada":
			return Game.c_phase == "encerrada" and Game.c_end_winner == "draw" and Game.c_end_reason == "draw"
		"score_aethor_5":
			return Game.c_score["aethor"] >= 5
		"score_aethor_6":
			return Game.c_score["aethor"] >= 6
		"score_aethor_15":
			return Game.c_score["aethor"] >= 15
		"clock_past_respawn_2_2":
			return Game.clock() >= float(notes.get("respawn_clock", 0.0)) + 2.2
		"other_hp_75":
			return mate != null and _golpe_remainder(int(float(mate.state.get("hp", 100.0))))
		"self_hp_75":
			return pawn != null and _golpe_remainder(int(float(pawn.state.get("hp", 0.0))))
		"self_landed":
			if pawn == null or not notes.has("ground_y"):
				return false
			var rel := _server_pos(pawn).y - float(notes["ground_y"])
			return bool(notes.get("was_air", false)) and absf(rel) <= 0.1
		"mob_exists":
			return _mob() != null
		"mob_dead":
			var dummy := _mob()
			return dummy != null and not dummy.alive
		"mob_alive_full":
			var dummy2 := _mob()
			return dummy2 != null and dummy2.alive and int(float(dummy2.state.get("hp", 0.0))) >= 130
		"aim_mob_exists":
			return _aim_mob() != null
		"aim_far_hit":
			# A kill counts: a hard crit (the black mage's Fireball can one-
			# shot a 130 hp mob) leaves hp 0, which is still "the far attack
			# landed". The near phase re-waits for the respawned, full mob.
			var aim_far := _aim_mob()
			return aim_far != null and int(float(aim_far.state.get("hp", 0.0))) < int(float(aim_far.state.get("max_hp", 130.0)))
		"aim_dummy_alive_full":
			var aim_back := _aim_mob()
			return aim_back != null and aim_back.alive \
				and int(float(aim_back.state.get("hp", 0.0))) >= int(float(aim_back.state.get("max_hp", 130.0)))
		"self_hurt":
			return pawn != null and int(float(pawn.state.get("hp", 80.0))) < 80
		"castle_ready":
			return pawn != null and mate != null and Game.is_peacetime_castle() and Game.gold >= 500
		"duel_invite_pending":
			return _pending_duel_from > 0
		"duel_active":
			var active_now := str(Game.c_my_duel.get("state", "")) == "active"
			if active_now:
				_saw_duel_active = true
			return active_now
		"duel_ended":
			if str(Game.c_my_duel.get("state", "")) == "active":
				_saw_duel_active = true
			return _saw_duel_active and Game.c_my_duel.is_empty()
		"trade_invite_pending":
			return _pending_trade_from > 0
		"trade_open":
			return not Game.c_my_trade.is_empty()
		"trade_unlocked_by_edit":
			return not Game.c_my_trade.is_empty() and not bool(Game.c_my_trade.get("my_locked", true)) and int((Game.c_my_trade.get("other_offer", {}) as Dictionary).get("gold", 0)) == 20
		"trade_both_locked":
			return not Game.c_my_trade.is_empty() and bool(Game.c_my_trade.get("my_locked", false)) and bool(Game.c_my_trade.get("other_locked", false))
		"trade_closed":
			return Game.c_my_trade.is_empty()
		"auction_has_listing":
			return Game.c_auction_listings.size() >= 1
		"auction_has_mail":
			return Game.c_auction_mail.size() >= 1
		"mmorpg_castle":
			return pawn != null and Game.is_mmorpg_active() and Game.my_zone_id == "castle"
		"mmorpg_meadow":
			return pawn != null and Game.my_zone_id == "hunt_meadow" and pawn.position.y < -150.0 and pawn.position.y > -210.0
		"mmorpg_back_castle":
			return pawn != null and Game.my_zone_id == "castle" and pawn.position.y > -10.0
		"mmorpg_quest_active":
			return str((Game.my_npc_quests.get("npc_welcome_patrol", {}) as Dictionary).get("status", "")) == "active"
		"nq_meet_trainer_active":
			return QuestRules.npc_quest_status(Game.my_npc_quests, "q_meet_trainer", Game.my_level, Game.my_materials) == "active"
		"nq_meet_trainer_ready":
			return QuestRules.npc_quest_status(Game.my_npc_quests, "q_meet_trainer", Game.my_level, Game.my_materials) == "ready_to_turn_in"
		"nq_meet_trainer_done":
			return QuestRules.npc_quest_status(Game.my_npc_quests, "q_meet_trainer", Game.my_level, Game.my_materials) == "completed"
		"nq_mines_hunt_active":
			return QuestRules.npc_quest_status(Game.my_npc_quests, "q_mines_hunt", Game.my_level, Game.my_materials) == "active"
		"mmorpg_exp_gained":
			return Game.my_level > 1 or Game.my_exp > 0
		"mmorpg_drop_visible":
			return not Game.c_ground_drops.is_empty() or notes.has("picked_up")
		"mmorpg_loot_taken":
			return Game.c_ground_drops.is_empty() and (Game.gold > 0 or not Game.my_materials.is_empty() or not Game.my_inventory.is_empty())
		"auction_mail_claimed":
			return Game.c_auction_mail.is_empty() and Game.gold == 690
		"cw_has_gold":
			return Game.gold >= 900
		"cw_has_guild":
			return not Game.my_guild.is_empty()
		"cw_enlisted":
			return bool(Game.c_castle_war.get("my_guild_enlisted", false)) and Game.c_castle_box >= 500
		"cw_war_open":
			return Game.is_castle_war_active_now()
		"cw_in_war_party":
			return pawn != null and Game.my_zone_id == "war" and Game.c_war_am_leader and Game.c_war_party.size() >= 1
		"cw_saw_superchat":
			return _saw_war_superchat
		"cw_finished_champion":
			return Game.my_zone_id == "castle" and Game.c_champion_nation == "aethor" and Game.champion_stat_multiplier("aethor") > 1.15
	return false


## A Golpe from a full Paladin bar leaves 75. One passive tick may add 1.
func _golpe_remainder(hp: int) -> bool:
	return hp == 75 or hp == 76


## Distinct victim HP samples. A full bar may lead. Each later sample is a
## +1 tick, a Golpe of 25 (drop of 24 when the tick shares the packet), or
## the killing blow from whatever 25 damage leaves.
func _combat_ladder_ok() -> bool:
	var prev := 100
	var drops := 0
	var seen_damage := false
	for raw in observations:
		var sample := int(raw)
		if not seen_damage and sample >= 100:
			prev = 100
			continue
		var delta := sample - prev
		if delta == 1:
			prev = sample
		elif delta == -24 or delta == -25:
			drops += 1
			prev = sample
			seen_damage = true
		elif sample == 0 and prev > 0 and prev <= 26:
			drops += 1
			prev = 0
			seen_damage = true
		else:
			return false
	return drops >= 4 and prev == 0


func _check(name: String) -> Dictionary:
	var mate := other()
	match name:
		"tower_pvp_safe":
			var me_pawn := me()
			if me_pawn == null or mate == null or not Game.tower or not Game.tower_pvp:
				return {"pass": false, "line": "", "done": false}
			var mine := str(me_pawn.info.get("faction", ""))
			var theirs := str(mate.info.get("faction", ""))
			if mine == theirs or Game.are_allies(mine, theirs):
				return {"pass": false, "line": "", "done": true}
			# Both just spawned at the entrance, inside the Alquimista Safe Zone.
			if not TowerData.is_in_safe_zone(_server_pos(me_pawn)) or not TowerData.is_in_safe_zone(_server_pos(mate)):
				return {"pass": false, "line": "", "done": false}
			if Game.can_pawns_harm(me_pawn.owner_id, mine, mate.owner_id, theirs) \
					or Game.can_pawns_harm(mate.owner_id, theirs, me_pawn.owner_id, mine):
				return {"pass": false, "line": "", "done": true}
			notes["safe"] = 1
			return {"pass": true, "line": "", "done": false}
		"tower_pvp_hostile":
			var me_out := me()
			if me_out == null or mate == null or int(notes.get("safe", 0)) != 1:
				return {"pass": false, "line": "", "done": true}
			var f_me := str(me_out.info.get("faction", ""))
			var f_other := str(mate.info.get("faction", ""))
			if not Game.can_pawns_harm(me_out.owner_id, f_me, mate.owner_id, f_other) \
					or not Game.can_pawns_harm(mate.owner_id, f_other, me_out.owner_id, f_me):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: tower-pvp ok mode=pvp safe=1 hostile=1", "done": true}
		"combat_final":
			# Golpe is still 25. A passive +1 between hits, or in the same
			# vitals packet, may turn 75 into 76 and a step into a drop of 24.
			var pawn := me()
			if not _combat_ladder_ok() or int(float(pawn.state.get("hp", 0.0))) != 100 or pawn.accepted_swings < 4:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: combat victim_hp=0 attacker_hp=100 swings=4", "done": true}
		"respawn_death_place":
			# Server truth: the frozen point where the victim died.
			var death_pos := _server_pos(mate)
			notes["death_pos"] = death_pos
			var spawn := Vector3(0.0, 1.5, -38.0)
			if Vector2(death_pos.x - spawn.x, death_pos.z - spawn.z).length() < 1.5:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"respawn_drift":
			if float(notes.get("max_drift", 99.0)) > 1.0:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"respawn_timing":
			var elapsed := float(notes["respawn_clock"]) - float(notes["death_clock"])
			if elapsed < 4.7 or elapsed > 5.5:
				return {"pass": false, "line": "", "done": true}
			# Server truth again: the client lerp is still converging after the
			# respawn teleport when this check runs. The position packet can
			# land a frame after the vitals packet, so retry until it does.
			var spawn2 := Vector3(0.0, 1.5, -38.0)
			var respawn_pos := _server_pos(mate)
			if Vector2(respawn_pos.x - spawn2.x, respawn_pos.z - spawn2.z).length() > 0.5:
				return {"pass": false, "line": "", "done": false}
			notes["swings_before"] = me().accepted_swings
			return {"pass": true, "line": "", "done": false}
		"respawn_invuln":
			var pawn2 := me()
			var held: bool = pawn2.accepted_swings - int(notes["swings_before"]) >= 2
			var hp_stayed := int(float(mate.state.get("hp", 0.0))) == 100
			if not (held and hp_stayed):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"respawn_final":
			if mate == null or not _golpe_remainder(int(float(mate.state.get("hp", 0.0)))):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: respawn hp=75 invuln=held", "done": true}
		"capture_contest_start":
			notes["contest_start_control"] = Game.c_control
			return {"pass": true, "line": "", "done": false}
		"capture_final":
			if bool(notes.get("contest_broken", false)):
				return {"pass": false, "line": "", "done": true}
			if absf(Game.c_control - 100.0) > 0.5 or Game.c_score["aethor"] < 6 or Game.c_score["drakhar"] != 0:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: capture control=100 score=6-0", "done": true}
		"match_time_banner":
			var hud_node: Node = hud()
			if hud_node == null or str(hud_node.banner_title_text) != "Empate":
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"match_time_gap":
			var gap := Game.clock() - float(notes["end_clock"])
			if gap < 9.5 or gap > 11.0:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: match-time ok", "done": true}
		"tiebreak_final":
			var hud_node2: Node = hud()
			# The banner table is the contract for reason "relic":
			# "Vitória — Reino de {vencedor}" (the scenario prose abbreviates).
			var title_ok := hud_node2 != null and str(hud_node2.banner_title_text) == "Vitória — Reino de Rocket"
			if not title_ok or Game.c_end_winner != "drakhar" or Game.c_end_reason != "relic":
				return {"pass": false, "line": "", "done": true}
			if Game.c_score["aethor"] != 5 or Game.c_score["drakhar"] != 5:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: match-tiebreak ok", "done": true}
		"match_points_final":
			if Game.c_end_winner != "aethor" or Game.c_end_reason != "points":
				return {"pass": false, "line": "", "done": true}
			if Game.c_seconds_left <= 0.0 or Game.c_score["drakhar"] != 0:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: match-points ok", "done": true}
		"class_spawn":
			notes["spawn_pos"] = me().position
			return {"pass": true, "line": "", "done": false}
		"class_final":
			return _check_class_final()
		"jump_ground":
			# Wait until the pawn settled on the floor (rest y is 0.9).
			var ground_y := _server_pos(me()).y
			if ground_y > 1.05:
				return {"pass": false, "line": "", "done": false}
			notes["ground_y"] = ground_y
			return {"pass": true, "line": "", "done": false}
		"jump_final":
			var max_rel := float(notes.get("max_rel", 0.0))
			var now_rel := absf(_server_pos(me()).y - float(notes["ground_y"]))
			if max_rel >= 1.2 and now_rel <= 0.1:
				return {"pass": true, "line": "selftest: jump double_ok=1 landed_ok=1", "done": true}
			return {"pass": false, "line": "", "done": true}
		"mob_record":
			var dummy := _mob()
			if dummy == null:
				return {"pass": false, "line": "", "done": true}
			notes["mob_post"] = MobData.POSTS[2]
			return {"pass": true, "line": "", "done": false}
		"mob_respawn_ok":
			var dummy2 := _mob()
			if dummy2 == null:
				return {"pass": false, "line": "", "done": true}
			if int(float(dummy2.state.get("hp", 0.0))) < 130:
				return {"pass": false, "line": "", "done": false}
			var post: Vector3 = notes["mob_post"]
			var respawn_pos := _server_pos(dummy2)
			# Allow for a brief wander step right after respawning at the post.
			if Vector2(respawn_pos.x - post.x, respawn_pos.z - post.z).length() > MobData.WANDER_RADIUS + 1.0:
				return {"pass": false, "line": "", "done": false}
			return {"pass": true, "line": "", "done": false}
		"mob_final":
			var dummy3 := _mob()
			if dummy3 == null or not dummy3.alive or int(float(dummy3.state.get("hp", 0.0))) < 130:
				return {"pass": false, "line": "", "done": true}
			var self_pawn := me()
			if self_pawn == null or int(float(self_pawn.state.get("hp", 80.0))) >= 80:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: mob kill=1 hitback=1 respawn=1", "done": true}
		"mmorpg_final":
			var kills := QuestRules.npc_quest_progress(Game.my_npc_quests, "npc_welcome_patrol", Game.my_materials)
			if Game.my_exp <= 0 and Game.my_level <= 1:
				return {"pass": false, "line": "", "done": true}
			if kills < 1:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: mmorpg ok zone=%s level=%d exp=%d kills=%d gold=%d" % [Game.my_zone_id, Game.my_level, Game.my_exp, kills, Game.gold], "done": true}
		"nq_record_gold":
			notes["nq_gold_before"] = Game.gold
			return {"pass": true, "line": "", "done": false}
		"netheriel_final":
			# The -1500 Netheriel chain works end to end: the trainer talk
			# completed and paid, the follow-up mines hunt is accepted, and
			# the level-2 drop quest stays locked for a fresh character.
			if QuestRules.npc_quest_status(Game.my_npc_quests, "q_meet_trainer", Game.my_level, Game.my_materials) != "completed":
				return {"pass": false, "line": "", "done": true}
			if QuestRules.npc_quest_status(Game.my_npc_quests, "q_mines_hunt", Game.my_level, Game.my_materials) != "active":
				return {"pass": false, "line": "", "done": true}
			if QuestRules.npc_quest_status(Game.my_npc_quests, "q_mines_drops", Game.my_level, Game.my_materials) != "locked":
				return {"pass": false, "line": "", "done": true}
			if Game.gold <= int(notes.get("nq_gold_before", -1)):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: netheriel-quests ok chain=trainer->mines gold=%d exp=%d" % [Game.gold, Game.my_exp], "done": true}
		"cw_record_base_hp":
			var p := me()
			notes["cw_base_hp"] = int(p.state.get("max_hp", 0)) if p != null else 0
			return {"pass": true, "line": "", "done": false}
		"cw_record_pre_end_gold":
			notes["cw_pre_end_gold"] = Game.gold
			notes["cw_box_before_end"] = Game.c_castle_box
			return {"pass": true, "line": "", "done": false}
		"castle_war_final":
			var p := me()
			var new_hp := int(p.state.get("max_hp", 0)) if p != null else 0
			var base_hp := int(notes.get("cw_base_hp", 0))
			var pre_g := int(notes.get("cw_pre_end_gold", 0))
			var box_g := int(notes.get("cw_box_before_end", 0))
			var paid_ok := Game.gold >= pre_g + box_g and box_g >= 500
			var buff_ok := base_hp > 0 and new_hp > base_hp and Game.c_champion_nation == "aethor"
			if not (paid_ok and buff_ok and _saw_war_superchat):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: castle-war ok enlisted=1 box=%d superchat=1 champ=%s hp=%d->%d" % [box_g, Game.c_champion_nation, base_hp, new_hp], "done": true}
		"sprint_mark_walk":
			notes["walk_start"] = _server_pos(me())
			return {"pass": true, "line": "", "done": false}
		"sprint_mark_run":
			var ws: Vector3 = notes["walk_start"]
			var wp := _server_pos(me())
			notes["walk_dist"] = Vector2(wp.x - ws.x, wp.z - ws.z).length()
			notes["run_start"] = wp
			return {"pass": true, "line": "", "done": false}
		"sprint_final":
			var rs: Vector3 = notes["run_start"]
			var rp := _server_pos(me())
			var run_dist := Vector2(rp.x - rs.x, rp.z - rs.z).length()
			var walk_dist := float(notes.get("walk_dist", 0.0))
			if walk_dist >= 8.0 and run_dist >= walk_dist * 1.3:
				return {"pass": true, "line": "selftest: sprint ok walk=%.1f sprint=%.1f" % [walk_dist, run_dist], "done": true}
			return {"pass": false, "line": "", "done": true}
		"aim_far_record":
			var aim_a := _aim_mob()
			if aim_a == null:
				return {"pass": false, "line": "", "done": true}
			var aim_max := int(float(aim_a.state.get("max_hp", 130.0)))
			notes["aim_far_dropped"] = 1 if int(float(aim_a.state.get("hp", 0.0))) < aim_max else 0
			return {"pass": true, "line": "", "done": false}
		"aim_near_record":
			var aim_b := _aim_mob()
			if aim_b == null or not aim_b.alive:
				return {"pass": false, "line": "", "done": false}
			notes["aim_near_base"] = int(float(aim_b.state.get("hp", 0.0)))
			return {"pass": true, "line": "", "done": false}
		"aim_near_ok":
			var aim_c := _aim_mob()
			if aim_c == null:
				return {"pass": false, "line": "", "done": true}
			if int(float(aim_c.state.get("hp", 0.0))) >= int(notes.get("aim_near_base", 999)):
				return {"pass": false, "line": "", "done": false}
			notes["aim_near_ok"] = true
			return {"pass": true, "line": "", "done": false}
		"aim_final":
			var aim_expected := 1 if ["archer", "white_mage", "black_mage"].has(Game.my_class) else 0
			var aim_far := int(notes.get("aim_far_dropped", -1))
			if aim_far != aim_expected or not bool(notes.get("aim_near_ok", false)):
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: aim class=%s far=%d near=1" % [Game.my_class, aim_far], "done": true}
		"castle_duel_send":
			if mate == null:
				return {"pass": false, "line": "", "done": true}
			Game.send_duel_request(mate.owner_id, 100)
			return {"pass": true, "line": "", "done": false}
		"castle_duel_accept":
			Game.send_duel_response(_pending_duel_from, true)
			return {"pass": true, "line": "", "done": false}
		"castle_duel_check_escrow":
			if Game.gold != 400:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"castle_duel_final":
			var pawn := me()
			var ok_gold: bool = Game.gold == 600
			var ok_nonlethal: bool = pawn != null and bool(pawn.alive) and mate != null and bool(mate.alive)
			if not ok_gold or not ok_nonlethal:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: castle-duel ok wager=100 gold=600 nonlethal=1", "done": true}
		"castle_trade_send":
			if mate == null:
				return {"pass": false, "line": "", "done": true}
			Game.send_trade_request(mate.owner_id)
			return {"pass": true, "line": "", "done": false}
		"castle_trade_accept":
			Game.send_trade_response(_pending_trade_from, true)
			return {"pass": true, "line": "", "done": false}
		"castle_trade_offer_a":
			Game.send_trade_offer({"gold": 120, "potions": {"hp5": 2}, "eth_shards": 0, "safeguards": 0, "spare_indices": []})
			Game.send_trade_lock(true)
			return {"pass": true, "line": "", "done": false}
		"castle_trade_offer_b":
			Game.send_trade_offer({"gold": 20, "potions": {"mp5": 1}, "eth_shards": 2, "safeguards": 0, "spare_indices": []})
			Game.send_trade_lock(true)
			return {"pass": true, "line": "", "done": false}
		"castle_trade_relock":
			Game.send_trade_lock(true)
			return {"pass": true, "line": "", "done": false}
		"castle_trade_confirm":
			Game.send_trade_confirm()
			return {"pass": true, "line": "", "done": false}
		"castle_trade_final":
			if Game.gold != 400 or Game.eth_shards != 7 or int(Game.potions.get("hp5", 0)) != 1 or int(Game.potions.get("mp5", 0)) != 3:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: castle-trade ok gold=400 shards=7", "done": true}
		"castle_auction_list":
			Game.send_auction_list({"kind": "safeguards", "qty": 1}, 100, 200, 60)
			return {"pass": true, "line": "", "done": false}
		"castle_auction_check_fee":
			if Game.gold != 490 or Game.safeguards != 1:
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "", "done": false}
		"castle_auction_buyout":
			if Game.c_auction_listings.is_empty():
				return {"pass": false, "line": "", "done": true}
			var lid := int((Game.c_auction_listings[0] as Dictionary).get("id", 0))
			Game.send_auction_buyout(lid)
			return {"pass": true, "line": "", "done": false}
		"castle_auction_claim":
			Game.send_auction_claim()
			return {"pass": true, "line": "", "done": false}
		"castle_auction_final":
			if Game.gold != 690 or not Game.c_auction_mail.is_empty():
				return {"pass": false, "line": "", "done": true}
			return {"pass": true, "line": "selftest: castle-auction ok fee=10 gold=690 mail_claimed=1", "done": true}
		"chat_voice_ui_final":
			var flags := Game.voice_ui_flags()
			var ok_notes := bool(flags.get("voice_notes", false)) and bool(Game.voice_notes_ready)
			var ok_voice := bool(flags.get("voice_ui", false)) and bool(Game.voice_ui_ready) and Game.voice_peer != null
			var note := VoiceNoteRules.can_send("dm", 2.0, 64)
			var party := VoiceCallRules.can_join_party_voice(true)
			if not ok_notes or not ok_voice:
				return {"pass": false, "line": "", "done": true}
			if not bool(note.get("ok", false)) or not bool(party.get("ok", false)):
				return {"pass": false, "line": "", "done": true}
			# A synthetic voice frame survives encode, jitter buffer and decode.
			var tone := PackedFloat32Array()
			tone.resize(VoiceCodec.FRAME_SAMPLES)
			for i in tone.size():
				tone[i] = 0.4 * sin(TAU * 220.0 * float(i) / float(VoiceCodec.SAMPLE_HZ))
			var jb := VoiceJitterBuffer.new()
			var state := VoiceCodec.new_state()
			for n in 3:
				jb.push(n, VoiceCodec.decode(VoiceCodec.encode(tone, state)))
			var got := jb.pop()
			if got.size() != VoiceCodec.FRAME_SAMPLES or VoiceMicProcessor.rms(got) < 0.2:
				return {"pass": false, "line": "", "done": true}
			return {
				"pass": true,
				"line": "selftest: chat-voice-ui ok voice_notes=1 voice_ui=1 codec=1",
				"done": true,
			}
		"ok_exit":
			return {"pass": true, "line": "", "done": true}
	return {"pass": false, "line": "", "done": true}


func _check_class_final() -> Dictionary:
	var pawn := me()
	var expected_class := scenario.substr(6)
	if pawn.class_code != expected_class:
		return {"pass": false, "line": "", "done": true}
	var line: String = str(CLASS_PASS_LINES.get(scenario, ""))
	if line.is_empty():
		return {"pass": false, "line": "", "done": true}
	var expected_mesh: String = ClassData.mesh(expected_class)
	if expected_mesh == "pending":
		# A placeholder class: the line keeps its silhouette and the
		# pending state, and the data must agree.
		var silhouette: String = ClassData.silhouette(expected_class)
		if not line.contains("silhouette=%s" % silhouette) or not line.contains("mesh=pending") or ClassData.mesh(expected_class) != "pending":
			return {"pass": false, "line": "", "done": true}
	else:
		# An own mesh (fused body, weapons included in the one skinned
		# mesh): the check reads the mesh and weapon identity the pawn
		# actually built its body from, not toggleable gear nodes.
		if pawn.mesh_code != expected_mesh or ClassData.mesh(expected_class) != expected_mesh:
			return {"pass": false, "line": "", "done": true}
		if not line.contains("mesh=%s" % expected_mesh) or not line.contains("weapon=%s" % ClassData.weapon(expected_class)):
			return {"pass": false, "line": "", "done": true}
	return {"pass": true, "line": line, "done": true}


## Continuous observers, per scenario. The respawn drift reads the server
## truth and stops once the victim is alive again (the respawn teleports it).
func _observe() -> void:
	if scenario == "combat" or scenario == "respawn":
		var victim := other()
		if victim != null:
			var hp := int(float(victim.state.get("hp", 0.0)))
			if observations.is_empty() or observations.back() != hp:
				observations.append(hp)
	if scenario == "respawn" and notes.has("death_pos"):
		var victim2 := other()
		if victim2 != null and not victim2.alive:
			var death_pos: Vector3 = notes["death_pos"]
			var drift_pos := _server_pos(victim2)
			var drift := Vector2(drift_pos.x - death_pos.x, drift_pos.z - death_pos.z).length()
			notes["max_drift"] = maxf(float(notes.get("max_drift", 0.0)), drift)
	if scenario == "jump" and notes.has("ground_y"):
		var jumper := me()
		if jumper != null:
			var rel := _server_pos(jumper).y - float(notes["ground_y"])
			notes["max_rel"] = maxf(float(notes.get("max_rel", 0.0)), rel)
			if rel > 0.3:
				notes["was_air"] = true


func _press(key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key as Key
	event.pressed = true
	Input.parse_input_event(event)


func _release(key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key as Key
	event.pressed = false
	Input.parse_input_event(event)


func _finish(line: String, ok: bool) -> void:
	if finished:
		return
	finished = true
	if hold_key != 0:
		_release(hold_key)
		hold_key = 0
	if hold_sprint:
		_release(KEY_SHIFT)
		hold_sprint = false
	_release_steer()
	if ok:
		print(line)
		get_tree().quit(0)
	else:
		print("selftest: fail %s step=%d %s" % [scenario, step_index, str(steps[step_index]) if step_index < steps.size() else ""])
		get_tree().quit(1)


func _fail() -> void:
	_finish("", false)


func _in_radius_xz(pos: Vector3, radius: float) -> bool:
	return Vector2(pos.x, pos.z).length() <= radius


## -------------------------------------------------------------------- plans --

func _build_plan() -> void:
	var is_aethor := Game.my_faction == "aethor"
	match scenario:
		"combat":
			if is_aethor:
				_plan_combat_verifier()
			else:
				_plan_combat_companion()
		"respawn":
			if is_aethor:
				_plan_respawn_verifier()
			else:
				_plan_respawn_companion()
		"capture":
			if is_aethor:
				_plan_capture_verifier()
			else:
				_plan_capture_companion()
		"match-time":
			if is_aethor:
				_plan_match_time_verifier()
			else:
				_plan_wait_round_restart()
		"match-tiebreak":
			if is_aethor:
				_plan_tiebreak_verifier()
			else:
				_plan_tiebreak_companion()
		"match-points":
			if is_aethor:
				_plan_match_points_verifier()
			else:
				_plan_wait_encerrada()
		"class-paladin", "class-warrior", "class-assassin", "class-archer", "class-white_mage", "class-black_mage":
			_plan_class_check()
		"jump":
			_plan_jump()
		"sprint":
			_plan_sprint()
		"mob":
			_plan_mob()
		"aim":
			_plan_aim()
		"eth-play":
			_plan_eth_play()
		"castle-duel":
			if is_aethor:
				_plan_castle_duel_verifier()
			else:
				_plan_castle_duel_companion()
		"castle-trade":
			if is_aethor:
				_plan_castle_trade_verifier()
			else:
				_plan_castle_trade_companion()
		"castle-auction":
			if is_aethor:
				_plan_castle_auction_verifier()
			else:
				_plan_castle_auction_companion()
		"chat-voice-ui":
			_plan_chat_voice_ui()
		"mmorpg":
			_plan_mmorpg()
		"netheriel-quests":
			_plan_netheriel_quests()
		"castle-war":
			_plan_castle_war()
		"tower-pvp":
			if is_aethor:
				_plan_tower_pvp_verifier()
			else:
				_plan_tower_pvp_companion()
		_:
			_fail()


func _wait_pawn() -> Dictionary:
	return {"type": "wait_until", "cond": "me_exists", "timeout": 20.0}


func _hold(key: int, axis: String, cmp: String, value: float) -> Dictionary:
	var step := {"type": "hold", "key": key, "cmp": cmp}
	step[axis] = value
	return step


func _plan_combat_verifier() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_D, "x", ">=", 4.0),
		_hold(KEY_W, "z", "<=", -40.0),
		_hold(KEY_A, "x", "<=", 1.4),
		{"type": "wait_until", "cond": "other_close", "timeout": 8.0},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "wait_until", "cond": "other_dead", "timeout": 8.0},
		{"type": "check", "check": "combat_final"},
	]


func _plan_combat_companion() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_W, "z", "<=", -40.0),
		_hold(KEY_D, "x", ">=", -1.2),
		{"type": "wait_until", "cond": "me_dead", "timeout": 25.0},
		# Linger: quitting would despawn this pawn everywhere and the
		# verifier still reads it. The harness stops the process.
		{"type": "wait", "time": 25.0},
		{"type": "check", "check": "ok_exit"},
	]


func _plan_respawn_verifier() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_D, "x", ">=", 4.0),
		_hold(KEY_W, "z", "<=", -40.0),
		_hold(KEY_A, "x", "<=", 1.0),
		{"type": "wait_until", "cond": "other_close", "timeout": 8.0},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "other_dead"},
		{"type": "wait_until", "cond": "other_dead", "note": "death_clock", "timeout": 8.0},
		{"type": "check", "check": "respawn_death_place"},
		{"type": "wait", "time": 4.0},
		{"type": "check", "check": "respawn_drift"},
		_hold(KEY_D, "x", ">=", 2.2),
		_hold(KEY_S, "z", ">=", -38.8),
		_hold(KEY_A, "x", "<=", 1.0),
		{"type": "wait_until", "cond": "other_alive_full", "note": "respawn_clock", "timeout": 10.0},
		{"type": "check", "check": "respawn_timing"},
		{"type": "tap", "key": KEY_1, "after": 0.8},
		{"type": "tap", "key": KEY_1, "after": 0.2},
		{"type": "check", "check": "respawn_invuln"},
		{"type": "wait_until", "cond": "clock_past_respawn_2_2", "timeout": 5.0},
		{"type": "tap", "key": KEY_1, "after": 0.5},
		{"type": "wait_until", "cond": "other_hp_75", "timeout": 5.0},
		{"type": "check", "check": "respawn_final"},
	]


func _plan_respawn_companion() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_W, "z", "<=", -40.0),
		_hold(KEY_D, "x", ">=", -1.2),
		{"type": "wait_until", "cond": "me_dead", "timeout": 25.0},
		# Hold S through the frozen window on a timer that ends before the
		# 5.0 s respawn: releasing after the respawn packet would let the
		# reborn pawn drift with the stale intent.
		{"type": "hold_time", "key": KEY_S, "time": 4.3},
		{"type": "wait_until", "cond": "self_hp_75", "timeout": 25.0},
		# Linger so the verifier can still read this pawn.
		{"type": "wait", "time": 15.0},
		{"type": "check", "check": "ok_exit"},
	]


func _plan_capture_verifier() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_W, "z", "<=", 4.5),
		{"type": "wait_until", "cond": "other_in_radius", "timeout": 20.0},
		{"type": "check", "check": "capture_contest_start"},
		{"type": "wait", "time": 3.0, "collect": "capture_contest"},
		{"type": "wait_until", "cond": "other_out_radius", "note": "exit_clock", "timeout": 20.0},
		{"type": "wait_until", "cond": "score_aethor_5", "timeout": 20.0},
		{"type": "wait", "time": 10.5},
		{"type": "check", "check": "capture_final"},
	]


func _plan_capture_companion() -> void:
	steps = [
		_wait_pawn(),
		# The doc: Rocket walks S until z >= -4.5 (into the radius), holds
		# through the contested window, then leaves with W to its own side.
		_hold(KEY_S, "z", ">=", -4.5),
		{"type": "wait", "time": 3.5},
		_hold(KEY_W, "z", "<=", -20.0),
		{"type": "wait_until", "cond": "score_aethor_6", "timeout": 30.0},
		{"type": "check", "check": "ok_exit"},
	]


func _plan_match_time_verifier() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "draw_encerrada", "note": "end_clock", "timeout": 35.0},
		{"type": "check", "check": "match_time_banner"},
		{"type": "wait_until", "cond": "phase_not_encerrada", "timeout": 15.0},
		{"type": "check", "check": "match_time_gap"},
	]


func _plan_wait_round_restart() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "phase_encerrada", "timeout": 35.0},
		{"type": "wait_until", "cond": "phase_not_encerrada", "timeout": 15.0},
		{"type": "check", "check": "ok_exit"},
	]


func _plan_tiebreak_verifier() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_W, "z", "<=", 4.5),
		{"type": "wait_until", "cond": "score_aethor_5", "timeout": 30.0},
		_hold(KEY_S, "z", ">=", 20.0),
		{"type": "wait_until", "cond": "phase_encerrada", "timeout": 40.0},
		{"type": "check", "check": "tiebreak_final"},
	]


func _plan_tiebreak_companion() -> void:
	steps = [
		_wait_pawn(),
		# Enter only after Arbone captured (score 5-0) and left the radius;
		# entering earlier would freeze the control and stall the capture.
		{"type": "wait_until", "cond": "score_aethor_5", "timeout": 40.0},
		_hold(KEY_S, "z", ">=", -4.5),
		{"type": "wait_until", "cond": "phase_encerrada", "timeout": 40.0},
		{"type": "check", "check": "ok_exit"},
	]


func _plan_match_points_verifier() -> void:
	steps = [
		_wait_pawn(),
		_hold(KEY_W, "z", "<=", 4.5),
		{"type": "wait_until", "cond": "score_aethor_15", "timeout": 190.0},
		{"type": "wait_until", "cond": "phase_encerrada", "timeout": 10.0},
		{"type": "check", "check": "match_points_final"},
	]


func _plan_wait_encerrada() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "phase_encerrada", "timeout": 190.0},
		{"type": "check", "check": "ok_exit"},
	]


## The milestone-3 mobs scenario: a black mage kills the south dummy from
## outside its 10 m sight, proves the 5 s respawn, then steps into the
## center dummy's reach and takes the counterattack. Meteor plus three
## Dark Bolts is the ranged kill (no single cast reaches 130 HP).
func _plan_mob() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "mob_exists", "timeout": 15.0},
		{"type": "check", "check": "mob_record"},
		{"type": "steer_mob", "index": 2, "dx": 0.0, "dz": 13.0, "tol": 1.0, "timeout": 20.0},
		{"type": "tap", "key": KEY_7, "after": 0.4},
		{"type": "tap", "key": KEY_5, "after": 0.6},
		{"type": "wait", "time": 5.2},
		{"type": "tap", "key": KEY_5, "after": 0.3},
		{"type": "wait", "time": 5.2},
		{"type": "tap", "key": KEY_5, "after": 0.3},
		{"type": "wait_until", "cond": "mob_dead", "timeout": 12.0},
		{"type": "wait", "time": 5.5},
		{"type": "wait_until", "cond": "mob_alive_full", "timeout": 6.0},
		{"type": "check", "check": "mob_respawn_ok"},
		{"type": "steer_mob", "index": 1, "dx": 0.0, "dz": 1.8, "tol": 1.0, "timeout": 15.0},
		{"type": "wait_until", "cond": "self_hurt", "timeout": 8.0},
		{"type": "hold_time", "key": KEY_S, "time": 1.2},
		{"type": "check", "check": "mob_final"},
	]


## The basic-arrow addendum scenario adapted to the wandering west camp:
## one client per class steers to 12 m south and 2 m off the south mob's live
## line (outside 10 m sight, inside the crosshair cone, outside a blind -Z
## shot's 0.9 m radius). Ranged classes hit (far=1); melee classes cannot
## (far=0) and close in to land their own near attack (near=1).
func _plan_aim() -> void:
	var class_code := Game.my_class
	var far_key := KEY_1
	if class_code == "white_mage":
		far_key = KEY_2
	elif class_code == "black_mage":
		far_key = KEY_5
	var near_key := KEY_1
	var near_dz := 2.1
	if class_code == "warrior":
		near_key = KEY_2
		near_dz = 7.0
	elif class_code == "assassin":
		near_key = KEY_2
		near_dz = 5.2
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "aim_mob_exists", "timeout": 15.0},
		{"type": "steer_mob", "index": 2, "dx": -2.0, "dz": 12.0, "tol": 1.1, "timeout": 20.0},
		{"type": "tap", "key": far_key, "after": 1.5},
	]
	if ["archer", "white_mage", "black_mage"].has(class_code):
		steps.append({"type": "wait_until", "cond": "aim_far_hit", "timeout": 8.0})
	steps.append({"type": "check", "check": "aim_far_record"})
	steps.append({"type": "steer_mob", "index": 2, "max_dz": near_dz, "max_dx": 0.85, "timeout": 15.0})
	steps.append({"type": "check", "check": "aim_near_record"})
	steps.append({"type": "tap", "key": near_key, "after": 1.2})
	steps.append({"type": "check", "check": "aim_near_ok"})
	steps.append({"type": "check", "check": "aim_final"})


## Free Shift sprint scenario: walk 1.5 s north, then sprint 1.5 s south
## with Shift held; server-authoritative distance must jump by >= 1.3x.
func _plan_sprint() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait", "time": 0.5},
		{"type": "check", "check": "sprint_mark_walk"},
		{"type": "hold_time", "key": KEY_W, "time": 1.5},
		{"type": "wait", "time": 0.25},
		{"type": "check", "check": "sprint_mark_run"},
		{"type": "hold_time", "key": KEY_S, "sprint": true, "time": 1.5},
		{"type": "wait", "time": 0.25},
		{"type": "check", "check": "sprint_final"},
	]


func _plan_class_check() -> void:
	steps = [
		_wait_pawn(),
		{"type": "check", "check": "class_spawn"},
		{"type": "hold", "key": KEY_W, "moved": 2.0, "timeout": 15.0},
		{"type": "check", "check": "class_final"},
	]


## The milestone-3 jump addendum: settle, ground jump, one air jump, land.
## A single jump caps at 1.033 m, so a peak of 1.2 m proves the double.
func _plan_jump() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait", "time": 1.0},
		{"type": "check", "check": "jump_ground"},
		{"type": "tap", "key": KEY_SPACE, "after": 0.35},
		{"type": "tap", "key": KEY_SPACE, "after": 0.1},
		{"type": "wait_until", "cond": "self_landed", "timeout": 6.0},
		{"type": "check", "check": "jump_final"},
	]


## Castle Main Square Phase 2: 1v1 wager duel with escrow, active Duel Ring
## combat, non-lethal 1 HP KO, full HP restore, and 2x wager payout.
func _plan_castle_duel_verifier() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_duel_send"},
		{"type": "wait_until", "cond": "duel_active", "timeout": 15.0},
		{"type": "check", "check": "castle_duel_check_escrow"},
		_hold(KEY_D, "x", ">=", 32.0),
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "tap", "key": KEY_1, "after": 1.0, "stop": "duel_ended"},
		{"type": "wait_until", "cond": "duel_ended", "timeout": 10.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_duel_final"},
	]


func _plan_castle_duel_companion() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait_until", "cond": "duel_invite_pending", "timeout": 15.0},
		{"type": "check", "check": "castle_duel_accept"},
		{"type": "wait_until", "cond": "duel_ended", "timeout": 25.0},
		{"type": "wait", "time": 10.0},
		{"type": "check", "check": "ok_exit"},
	]


## Castle Main Square Phase 3: 2-step player trade verifying offer edit unlocks
## both sides, dual lock + dual confirm executes atomic multi-asset swap.
func _plan_castle_trade_verifier() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_trade_send"},
		{"type": "wait_until", "cond": "trade_open", "timeout": 15.0},
		{"type": "check", "check": "castle_trade_offer_a"},
		{"type": "wait_until", "cond": "trade_unlocked_by_edit", "timeout": 15.0},
		{"type": "check", "check": "castle_trade_relock"},
		{"type": "wait_until", "cond": "trade_both_locked", "timeout": 10.0},
		{"type": "check", "check": "castle_trade_confirm"},
		{"type": "wait_until", "cond": "trade_closed", "timeout": 10.0},
		{"type": "wait", "time": 0.3},
		{"type": "check", "check": "castle_trade_final"},
	]


func _plan_castle_trade_companion() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait_until", "cond": "trade_invite_pending", "timeout": 15.0},
		{"type": "check", "check": "castle_trade_accept"},
		{"type": "wait_until", "cond": "trade_open", "timeout": 15.0},
		{"type": "wait", "time": 0.6},
		{"type": "check", "check": "castle_trade_offer_b"},
		{"type": "wait_until", "cond": "trade_both_locked", "timeout": 10.0},
		{"type": "check", "check": "castle_trade_confirm"},
		{"type": "wait_until", "cond": "trade_closed", "timeout": 10.0},
		{"type": "wait", "time": 10.0},
		{"type": "check", "check": "ok_exit"},
	]


## Castle Main Square Phase 3: Timed Auction House with 5% upfront fee,
## instant buyout, and Claim Mailbox payout + item delivery.
func _plan_castle_auction_verifier() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_auction_list"},
		{"type": "wait_until", "cond": "auction_has_listing", "timeout": 10.0},
		{"type": "check", "check": "castle_auction_check_fee"},
		{"type": "wait_until", "cond": "auction_has_mail", "timeout": 15.0},
		{"type": "check", "check": "castle_auction_claim"},
		{"type": "wait_until", "cond": "auction_mail_claimed", "timeout": 10.0},
		{"type": "check", "check": "castle_auction_final"},
	]


func _plan_castle_auction_companion() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "castle_ready", "timeout": 15.0},
		{"type": "wait_until", "cond": "auction_has_listing", "timeout": 15.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_auction_buyout"},
		{"type": "wait_until", "cond": "auction_has_mail", "timeout": 10.0},
		{"type": "check", "check": "castle_auction_claim"},
		{"type": "wait", "time": 10.0},
		{"type": "check", "check": "ok_exit"},
	]


## UI-flag scenario: voice notes, live voice and the codec pipeline are wired.
func _plan_chat_voice_ui() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait", "time": 0.5},
		{"type": "check", "check": "chat_voice_ui_final"},
	]


## PvP Tower: two nations spawn inside the Alquimista Safe Zone and cannot hurt
## each other there; once both walk out of it the same rules let them fight.
func _plan_tower_pvp_verifier() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "other_exists", "timeout": 30.0},
		{"type": "check", "check": "tower_pvp_safe", "timeout": 30.0},
		{"type": "hold", "key": KEY_W, "x": 2.0, "cmp": "<=", "timeout": 30.0},
		{"type": "wait_until", "cond": "me_outside_safe", "timeout": 10.0},
		{"type": "wait_until", "cond": "other_outside_safe", "timeout": 30.0},
		{"type": "check", "check": "tower_pvp_hostile", "timeout": 10.0},
	]


func _plan_tower_pvp_companion() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "other_exists", "timeout": 30.0},
		{"type": "hold", "key": KEY_W, "x": 2.0, "cmp": "<=", "timeout": 30.0},
		{"type": "wait", "time": 60.0},
	]


## The -1500 Netheriel campaign chain on a single --mmorpg server: accept the
## Comandante's trainer quest, talk to the class master, turn it in with
## rewards, accept the follow-up mines hunt, and verify chain gating.
func _plan_netheriel_quests() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "mmorpg_castle", "timeout": 30.0},
		{"type": "act", "act": "accept_quest", "qid": "q_meet_trainer"},
		{"type": "wait_until", "cond": "nq_meet_trainer_active", "timeout": 10.0},
		{"type": "act", "act": "npc_interact", "npc": "own_trainer"},
		{"type": "wait_until", "cond": "nq_meet_trainer_ready", "timeout": 10.0},
		{"type": "check", "check": "nq_record_gold"},
		{"type": "act", "act": "turnin_quest", "qid": "q_meet_trainer"},
		{"type": "wait_until", "cond": "nq_meet_trainer_done", "timeout": 10.0},
		{"type": "act", "act": "accept_quest", "qid": "q_mines_hunt"},
		{"type": "wait_until", "cond": "nq_mines_hunt_active", "timeout": 10.0},
		{"type": "check", "check": "netheriel_final", "timeout": 10.0},
	]


## Unified MMORPG: one client walks the whole loop on a single --mmorpg server:
## castle -> accept NPC quest -> portal to the Prado -> kill a hunting mob
## (XP + quest kill + ground drop) -> pick the loot up -> portal back home.
func _plan_mmorpg() -> void:
	var first_mob := ZoneRules.hunt_mob_id(0, 0)
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "mmorpg_castle", "timeout": 30.0},
		{"type": "act", "act": "accept_quest", "qid": "npc_welcome_patrol"},
		{"type": "wait_until", "cond": "mmorpg_quest_active", "timeout": 10.0},
		{"type": "act", "act": "travel", "zone": "hunt_meadow"},
		{"type": "wait_until", "cond": "mmorpg_meadow", "timeout": 15.0},
		{"type": "wait", "time": 1.0},
		{"type": "kill_mob", "mob_id": first_mob, "timeout": 75.0},
		{"type": "wait_until", "cond": "mmorpg_exp_gained", "timeout": 10.0},
		{"type": "wait_until", "cond": "mmorpg_drop_visible", "timeout": 10.0},
		{"type": "act", "act": "pickup_all"},
		{"type": "wait_until", "cond": "mmorpg_loot_taken", "timeout": 10.0},
		{"type": "act", "act": "travel", "zone": "castle"},
		{"type": "wait_until", "cond": "mmorpg_back_castle", "timeout": 15.0},
		{"type": "check", "check": "mmorpg_final", "timeout": 10.0},
	]


func _plan_castle_war() -> void:
	steps = [
		_wait_pawn(),
		{"type": "wait_until", "cond": "mmorpg_castle", "timeout": 30.0},
		{"type": "check", "check": "cw_record_base_hp"},
		{"type": "act", "act": "cw_cmd", "cmd": "grant_gold", "arg": {"amount": 1000}},
		{"type": "wait_until", "cond": "cw_has_gold", "timeout": 10.0},
		{"type": "act", "act": "cw_create_guild"},
		{"type": "wait_until", "cond": "cw_has_guild", "timeout": 10.0},
		{"type": "act", "act": "cw_enlist"},
		{"type": "wait_until", "cond": "cw_enlisted", "timeout": 10.0},
		{"type": "act", "act": "cw_cmd", "cmd": "lock_rosters", "arg": {}},
		{"type": "act", "act": "cw_cmd", "cmd": "begin_war", "arg": {"dry_run": false, "duration_sec": 120}},
		{"type": "wait_until", "cond": "cw_war_open", "timeout": 10.0},
		{"type": "act", "act": "travel", "zone": "war"},
		{"type": "wait_until", "cond": "cw_in_war_party", "timeout": 15.0},
		{"type": "act", "act": "cw_superchat"},
		{"type": "wait_until", "cond": "cw_saw_superchat", "timeout": 10.0},
		{"type": "check", "check": "cw_record_pre_end_gold"},
		{"type": "act", "act": "cw_cmd", "cmd": "end_war", "arg": {}},
		{"type": "wait_until", "cond": "cw_finished_champion", "timeout": 15.0},
		{"type": "wait", "time": 0.4},
		{"type": "check", "check": "castle_war_final", "timeout": 10.0},
	]


func _do_act(act: String, step: Dictionary) -> void:
	match act:
		"accept_quest":
			Game.accept_npc_quest(str(step["qid"]))
		"npc_interact":
			var npc_code := str(step.get("npc", ""))
			if npc_code == "own_trainer":
				npc_code = SkillProgressionRules.trainer_for_class(Game.my_class)
			Game.record_npc_interaction({"code": npc_code})
		"turnin_quest":
			Game.turnin_npc_quest(str(step["qid"]))
		"travel":
			Game.request_zone_travel(str(step["zone"]))
		"pickup_all":
			for did in Game.c_ground_drops.keys():
				Game.pickup_ground_drop(int(did))
			notes["picked_up"] = true
		"cw_cmd":
			Game.server_autotest_castle_war_cmd.rpc_id(1, str(step["cmd"]), step.get("arg", {}))
		"cw_create_guild":
			Game.request_guild_create("ArboneGuard", "ARB")
		"cw_enlist":
			Game.request_castle_war_enlist(false)
		"cw_superchat":
			Game.request_war_superchat("Avancar na Reliquia Central!")
		"eth_play_run":
			_run_eth_play_check()


## Walk at the mob and keep swinging the basic attack; done once it dies.
func _kill_mob_step(step: Dictionary, delta: float) -> bool:
	var pawn := me()
	var wanted := int(step["mob_id"])
	var target: CharacterBody3D = null
	for node in get_tree().get_nodes_in_group("players"):
		var cand := node as CharacterBody3D
		if cand != null and cand.owner_id == wanted:
			target = cand
			break
	if pawn == null or target == null:
		return false
	if target.alive:
		notes["kill_seen_alive"] = true
	elif bool(notes.get("kill_seen_alive", false)):
		return true
	if not target.alive:
		return false
	var my_pos := _server_pos(pawn)
	var mob_pos := _server_pos(target)
	var dx := mob_pos.x - my_pos.x
	var dz := mob_pos.z - my_pos.z
	var dist := Vector2(dx, dz).length()
	var want_x := 0
	var want_z := 0
	if dist > 1.6:
		if absf(dx) > 0.5:
			want_x = KEY_D if dx > 0.0 else KEY_A
		if absf(dz) > 0.5:
			want_z = KEY_S if dz > 0.0 else KEY_W
	_set_steer_axis("x", want_x)
	_set_steer_axis("z", want_z)
	var cd := float(notes.get("attack_cd", 0.0)) - delta
	if cd <= 0.0 and dist <= 3.2:
		_press(KEY_1)
		_release(KEY_1)
		cd = 0.45
	notes["attack_cd"] = cd
	return false


func _plan_eth_play() -> void:
	steps = [
		{"type": "wait", "time": 1.2},
		{"type": "act", "act": "eth_play_run"},
		{"type": "wait", "time": 0.6},
	]


func _run_eth_play_check() -> void:
	var hero := me()
	var world := get_tree().get_first_node_in_group("world")
	if hero == null or world == null:
		printerr("play: FAIL missing hero or world")
		finished = true
		get_tree().quit(1)
		return
	var mob: CharacterBody3D = null
	var best_d := 1e9
	for node in get_tree().get_nodes_in_group("players"):
		var cand := node as CharacterBody3D
		if cand == null or not bool(cand.get("is_mob")) or not bool(cand.get("alive")):
			continue
		var d := cand.global_position.distance_to(hero.global_position)
		if d < best_d:
			best_d = d
			mob = cand
	if mob == null:
		printerr("play: FAIL no alive mob in solo field")
		finished = true
		get_tree().quit(1)
		return

	# Position hero & mob on an open patch close together for clear framing and keep mob alive for all checks.
	var dir := Vector3(0.0, 0.0, -1.0)
	var base_pos := Vector3(hero.global_position.x + 6.0, hero.global_position.y, hero.global_position.z - 6.0)
	hero.global_position = base_pos
	mob.global_position = base_pos + dir * 4.5
	hero.rotation.y = atan2(dir.x, dir.z)
	hero.set("_cam_yaw", 0.35)
	mob.state["max_hp"] = 12000
	mob.state["hp"] = 12000
	var now := Game.clock()
	hero.call("_mark_combat", now)
	mob.call("_mark_combat", now)

	var saw: Array[String] = []
	# 1. Hero (+20 Water) attack proc -> bonus magic hit + 2 s water mark + attack_water VFX.
	var hp_pre := int(mob.state.get("hp", 12000))
	for _i in 120:
		hero.call("_trigger_eth_element_proc", mob, {"dealt": 80, "crit": false}, Game.clock())
		if StatusEffects.has(mob.state["statuses"], "eth_mark", Game.clock()):
			break
	if StatusEffects.has(mob.state["statuses"], "eth_mark", Game.clock()) and int(mob.state.get("hp", 12000)) < hp_pre:
		saw.append("attack_water")

	# 2. Test clone (+20 Air, distinct owner_id) hits the marked mob -> Ice combo (freeze + combo_immune).
	var side := Vector3(-dir.z, 0.0, dir.x)
	var clone: CharacterBody3D = world.call("spawn_shadow_clone", hero, hero.global_position + side * 2.2, hero.rotation.y, Game.clock() + 30.0, 1.0, 0)
	if clone != null:
		clone.set("is_clone", false)
		clone.set("owner_id", 999001)
		clone.set("eth_relic", EthRelicRules.sanitize_relic({"refine": 20, "element": "air"}))
		for _i in 120:
			clone.call("_trigger_eth_element_proc", mob, {"dealt": 80, "crit": false}, Game.clock())
			if StatusEffects.has(mob.state["statuses"], "freeze", Game.clock()):
				break
		var mst: Dictionary = mob.state["statuses"]
		if StatusEffects.has(mst, "freeze", Game.clock()) \
				and not StatusEffects.has(mst, "eth_mark", Game.clock()) \
				and StatusEffects.has(mst, "combo_immune", Game.clock()):
			saw.append("ice_combo")

	# 3. Hero self-heal buff proc while in combat -> eth_water (+20% max HP + heal + buff_water VFX).
	var max_hp_pre := int(hero.state.get("max_hp", 100))
	hero.state["hp"] = maxi(1, max_hp_pre - 200)
	var hero_hp_pre := int(hero.state["hp"])
	for _i in 120:
		hero.call("_trigger_eth_buff_proc", hero, Game.clock())
		if StatusEffects.has(hero.state["statuses"], "eth_water", Game.clock()):
			break
	if StatusEffects.has(hero.state["statuses"], "eth_water", Game.clock()) \
			and int(hero.state.get("max_hp", 0)) > max_hp_pre \
			and int(hero.state.get("hp", 0)) > hero_hp_pre:
		saw.append("water_buff")

	# Spawn a fresh attack_water surge so all three visuals (attack wave, ice prison, water aura) show in the frame.
	EthVfx.spawn_from_event(get_tree(), mob, {
		"kind": "attack",
		"element": "water",
		"from_pos": hero.global_position + Vector3(0.0, 1.6, 0.0),
		"to_pos": mob.global_position,
	})

	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var shot_path := "/tmp/eth_rework_play.png"
	var vp := get_viewport()
	if vp != null and vp.get_texture() != null:
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(shot_path)
	var ok := saw.has("attack_water") and saw.has("ice_combo") and saw.has("water_buff")
	if ok:
		print("play: ok path=%s saw=%s" % [shot_path, ",".join(saw)])
	else:
		printerr("play: FAIL saw=%s" % ",".join(saw))
	finished = true
	get_tree().quit(0 if ok else 1)
