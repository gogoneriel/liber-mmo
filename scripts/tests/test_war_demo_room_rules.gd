extends RefCounted
## Unit tests for WarDemoRoomRules: round-robin nation balancing (1v1 for 2
## players, balanced 3-nation split for 3+), leader assignment & failover,
## ready auto-start countdown (30s for 2+ ready, instant when all ready),
## and full lobby -> running -> ended -> lobby lifecycle.


static func run() -> Dictionary:
	var failures: Array[String] = []
	_test_round_robin_balancing(failures)
	_test_leader_and_failover(failures)
	_test_ready_countdown_and_lifecycle(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _test_round_robin_balancing(failures: Array[String]) -> void:
	# 2 players -> 1v1 Rocket vs Arbone.
	var two := WarDemoRoomRules.balance_nations([10, 20])
	if str(two.get(10, "")) != "drakhar" or str(two.get(20, "")) != "aethor":
		failures.append("2 players must split 1v1 Rocket vs Arbone, got %s" % str(two))

	# 3..9 players -> balanced across Rocket, Arbone, Uni (max 1 diff).
	for total in range(3, 10):
		var ids: Array = []
		for i in range(1, total + 1):
			ids.append(i * 10)
		var assigned := WarDemoRoomRules.balance_nations(ids)
		var counts := {"drakhar": 0, "aethor": 0, "uni": 0}
		for pid in ids:
			var nat := str(assigned.get(pid, ""))
			if not counts.has(nat):
				failures.append("invalid nation %s for %d players" % [nat, total])
			else:
				counts[nat] = int(counts[nat]) + 1
		var mn := mini(int(counts["drakhar"]), mini(int(counts["aethor"]), int(counts["uni"])))
		var mx := maxi(int(counts["drakhar"]), maxi(int(counts["aethor"]), int(counts["uni"])))
		if mx - mn > 1:
			failures.append("unbalanced 3-nation split for %d players: %s" % [total, str(counts)])


static func _test_leader_and_failover(failures: Array[String]) -> void:
	var st := WarDemoRoomRules.create_state()
	st = WarDemoRoomRules.add_player(st, 101, "Alpha", "warrior")
	st = WarDemoRoomRules.add_player(st, 102, "Beta", "archer")
	st = WarDemoRoomRules.add_player(st, 103, "Gamma", "paladin")
	if int(st["leader_id"]) != 101:
		failures.append("first player must be room leader")
	if bool(WarDemoRoomRules.can_leader_start(st, 102)["ok"]):
		failures.append("non-leader must not be allowed to start")
	if not bool(WarDemoRoomRules.can_leader_start(st, 101)["ok"]):
		failures.append("room leader must be allowed to start")
	# Leader leaves -> 102 takes over and nations rebalance to 1v1.
	st = WarDemoRoomRules.remove_player(st, 101)
	if int(st["leader_id"]) != 102:
		failures.append("leader must fail over to next player in join order (102)")
	var p102: Dictionary = (st["players"] as Dictionary)[102]
	var p103: Dictionary = (st["players"] as Dictionary)[103]
	if str(p102["nation"]) == str(p103["nation"]):
		failures.append("remaining 2 players in lobby must rebalance to 1v1")


static func _test_ready_countdown_and_lifecycle(failures: Array[String]) -> void:
	var st := WarDemoRoomRules.create_state()
	st = WarDemoRoomRules.add_player(st, 1, "One", "warrior")
	st = WarDemoRoomRules.add_player(st, 2, "Two", "paladin")
	st = WarDemoRoomRules.add_player(st, 3, "Three", "archer")

	# Only 1 ready -> no countdown.
	st = WarDemoRoomRules.set_ready(st, 1, true)
	var s1 := WarDemoRoomRules.step_lobby(st, 5.0)
	st = s1["state"]
	if bool(s1["auto_start"]) or float(st["countdown"]) >= 0.0:
		failures.append("1 ready player must not start countdown")

	# 2 of 3 ready -> 30s countdown starts.
	st = WarDemoRoomRules.set_ready(st, 2, true)
	var s2 := WarDemoRoomRules.step_lobby(st, 0.1)
	st = s2["state"]
	if bool(s2["auto_start"]) or float(st["countdown"]) <= 0.0:
		failures.append("2 ready players must start 30s countdown")

	# All 3 ready -> instant auto_start.
	st = WarDemoRoomRules.set_ready(st, 3, true)
	var s3 := WarDemoRoomRules.step_lobby(st, 0.1)
	if not bool(s3["auto_start"]):
		failures.append("all players ready (min 2) must trigger immediate auto_start")

	# Running -> Ended -> Return to Lobby.
	st = WarDemoRoomRules.start_match(st)
	if str(st["phase"]) != WarDemoRoomRules.PHASE_RUNNING:
		failures.append("start_match must enter running phase")
	st = WarDemoRoomRules.record_kd(st, 1, 2)
	if int(((st["players"] as Dictionary)[1] as Dictionary)["kills"]) != 1 or int(((st["players"] as Dictionary)[2] as Dictionary)["deaths"]) != 1:
		failures.append("record_kd must track killer kills and victim deaths")
	st = WarDemoRoomRules.end_match(st, "drakhar")
	if str(st["phase"]) != WarDemoRoomRules.PHASE_ENDED or str(st["winner"]) != "drakhar":
		failures.append("end_match must enter ended phase with winner")
	st = WarDemoRoomRules.return_to_lobby(st)
	if str(st["phase"]) != WarDemoRoomRules.PHASE_LOBBY or not str(st["winner"]).is_empty():
		failures.append("return_to_lobby must reset phase to lobby and clear winner")
