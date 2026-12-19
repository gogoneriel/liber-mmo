extends RefCounted
## Unit tests for RelicCarryRules: 10s center pickup channel, damage & enemy
## contest interrupts, 85% carrier speed & stealth block, drop on death with
## 20s auto-return, 5s floor steal channel, delivery-only scoring, and first
## nation to 3 deliveries winning immediately.


static func run() -> Dictionary:
	var failures: Array[String] = []
	_test_center_10s_channel_and_interrupts(failures)
	_test_carrier_restrictions_drop_and_5s_steal(failures)
	_test_drop_20s_auto_return(failures)
	_test_delivery_only_and_first_to_3_wins(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _pawn(id: int, name: String, nation: String, pos: Vector3, alive: bool = true) -> Dictionary:
	return {"id": id, "name": name, "nation": nation, "pos": pos, "alive": alive}


static func _test_center_10s_channel_and_interrupts(failures: Array[String]) -> void:
	var st := RelicCarryRules.create_state(0.0)
	var p1 := _pawn(10, "Erza", "drakhar", Vector3(3.5, 1.5, 0.0))
	var p2 := _pawn(20, "Lia", "aethor", Vector3(3.5, 1.5, 0.5))

	# 9.5s is not enough for the 10s center channel.
	var r1 := RelicCarryRules.step(st, [p1], 9.5)
	st = r1["state"]
	if str(st["state"]) != RelicCarryRules.STATE_CENTER:
		failures.append("relic must still be at center after 9.5s")
	if int(st["channel_peer_id"]) != 10 or not is_equal_approx(float(st["channel_elapsed"]), 9.5):
		failures.append("expected peer 10 channeling at 9.5s")

	# Taking damage interrupts and resets the channel.
	var hit := RelicCarryRules.interrupt_channel_on_damage(st, 10)
	st = hit["state"]
	if not bool(hit["interrupted"]) or int(st["channel_peer_id"]) != 0 or float(st["channel_elapsed"]) != 0.0:
		failures.append("damage must interrupt and zero active channel")

	# Build 4s then enemy enters ring -> contested resets channel.
	st = RelicCarryRules.step(st, [p1], 4.0)["state"]
	var cont := RelicCarryRules.step(st, [p1, p2], 0.5)
	st = cont["state"]
	if not bool(st["contested"]) or int(st["channel_peer_id"]) != 0 or float(st["channel_elapsed"]) != 0.0:
		failures.append("enemy presence in pickup ring must contest and reset channel")

	# Full 10.0s uncontested claims the relic.
	st = RelicCarryRules.step(st, [p1], 5.0)["state"]
	var done := RelicCarryRules.step(st, [p1], 5.0)
	st = done["state"]
	if str(st["state"]) != RelicCarryRules.STATE_CARRIED or int(st["carrier_id"]) != 10:
		failures.append("10s uncontested channel must grant relic to peer 10")
	if str(done["event"]) != "picked_up":
		failures.append("expected picked_up event on center pickup, got %s" % str(done["event"]))


static func _test_carrier_restrictions_drop_and_5s_steal(failures: Array[String]) -> void:
	var st := RelicCarryRules.create_state(0.0)
	var p1 := _pawn(10, "Erza", "drakhar", Vector3(3.5, 1.5, 0.0))
	st = RelicCarryRules.step(st, [p1], 10.0)["state"]

	if not is_equal_approx(RelicCarryRules.carrier_speed_mult(st, 10), 0.85):
		failures.append("carrier speed multiplier must be 0.85")
	if not is_equal_approx(RelicCarryRules.carrier_speed_mult(st, 20), 1.0):
		failures.append("non-carrier speed multiplier must be 1.0")
	if not RelicCarryRules.blocks_stealth(st, 10) or RelicCarryRules.blocks_stealth(st, 20):
		failures.append("stealth must be blocked strictly for the carrier")

	# Carrier dies -> relic drops at death position.
	var drop_pos := Vector3(-30.0, 1.5, 12.0)
	var dr := RelicCarryRules.drop_relic_from_carrier(st, 10, drop_pos)
	st = dr["state"]
	if not bool(dr["dropped"]) or str(st["state"]) != RelicCarryRules.STATE_DROPPED:
		failures.append("carrier death must drop relic onto floor")
	if not is_equal_approx(float(st["drop_timer"]), 20.0):
		failures.append("dropped relic must start with 20s auto-return timer")

	# Floor steal requires 5.0s (4.5s is not enough, 5.0s steals it).
	var thief := _pawn(20, "Lia", "aethor", Vector3(-28.0, 1.5, 12.0))
	st = RelicCarryRules.step(st, [thief], 4.5)["state"]
	if str(st["state"]) != RelicCarryRules.STATE_DROPPED:
		failures.append("4.5s floor channel must not steal yet")
	var stolen := RelicCarryRules.step(st, [thief], 0.5)
	st = stolen["state"]
	if str(st["state"]) != RelicCarryRules.STATE_CARRIED or int(st["carrier_id"]) != 20:
		failures.append("5.0s floor channel must complete the steal for peer 20")
	if str(stolen["event"]) != "stolen":
		failures.append("expected stolen event on floor pickup, got %s" % str(stolen["event"]))


static func _test_drop_20s_auto_return(failures: Array[String]) -> void:
	var st := RelicCarryRules.create_state(0.0)
	var p1 := _pawn(10, "Erza", "drakhar", Vector3(3.5, 1.5, 0.0))
	st = RelicCarryRules.step(st, [p1], 10.0)["state"]
	st = RelicCarryRules.drop_relic_from_carrier(st, 10, Vector3(25.0, 1.5, 0.0))["state"]
	st = RelicCarryRules.step(st, [], 19.5)["state"]
	if str(st["state"]) != RelicCarryRules.STATE_DROPPED:
		failures.append("dropped relic should still wait at 19.5s")
	var ret := RelicCarryRules.step(st, [], 1.0)
	st = ret["state"]
	if str(st["state"]) != RelicCarryRules.STATE_CENTER or str(ret["event"]) != "returned":
		failures.append("untouched dropped relic must return to center after 20s")


static func _test_delivery_only_and_first_to_3_wins(failures: Array[String]) -> void:
	var st := RelicCarryRules.create_state(0.0)
	# Kills never increase match score (delivery-only scoring).
	st = RelicCarryRules.record_kill(st, "drakhar")
	st = RelicCarryRules.record_kill(st, "drakhar")
	if int((st["kills"] as Dictionary)["drakhar"]) != 2 or int((st["scores"] as Dictionary)["drakhar"]) != 0:
		failures.append("kills must track KDA without adding to delivery-only score")

	var altar_west := WarCastleLayout.base_altar_pos("drakhar", 0.0)
	for delivery in range(1, 4):
		var at_center := _pawn(10, "Erza", "drakhar", Vector3(3.5, 1.5, 0.0))
		st = RelicCarryRules.step(st, [at_center], 10.0)["state"]
		# Stepping into an ENEMY altar must not score.
		var enemy_altar := WarCastleLayout.base_altar_pos("aethor", 0.0)
		var wrong := RelicCarryRules.step(st, [_pawn(10, "Erza", "drakhar", enemy_altar)], 0.1)
		st = wrong["state"]
		if str(st["state"]) != RelicCarryRules.STATE_CARRIED:
			failures.append("enemy base altar must not accept delivery")
		# Stepping into own base altar delivers for +1.
		var deliv := RelicCarryRules.step(st, [_pawn(10, "Erza", "drakhar", altar_west)], 0.1)
		st = deliv["state"]
		if int((st["scores"] as Dictionary)["drakhar"]) != delivery:
			failures.append("expected drakhar score %d after delivery" % delivery)
		if delivery < 3:
			if str(deliv["event"]) != "delivered" or str(st["state"]) != RelicCarryRules.STATE_RESPAWNING:
				failures.append("deliveries 1 and 2 must trigger 5s relic respawn")
			var resp := RelicCarryRules.step(st, [], 5.0)
			st = resp["state"]
			if str(st["state"]) != RelicCarryRules.STATE_CENTER or str(resp["event"]) != "respawned":
				failures.append("relic must respawn at center after 5s")
		else:
			if str(deliv["event"]) != "won" or str(st["winner"]) != "drakhar":
				failures.append("3rd delivery must immediately crown drakhar as winner")
