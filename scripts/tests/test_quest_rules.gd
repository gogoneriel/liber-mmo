extends RefCounted
## Unit tests for QuestRules (progress tracking, completion, claim rewards, pinning).


static func run() -> Dictionary:
	var failures: Array[String] = []
	var state := QuestRules.default_state()

	# Incremental quest progress (ETH Shards -> 10)
	var r1 := QuestRules.record_event(state, "eth_shards", 4)
	state = r1["state"]
	if not bool(r1["changed"]) or QuestRules.progress_of(state, "eth_shards_1") != 4:
		failures.append("eth_shards_1 should be 4")
	if QuestRules.can_claim(state, "eth_shards_1"):
		failures.append("eth_shards_1 should not be claimable at 4/10")

	var r2 := QuestRules.record_event(state, "eth_shards", 12)
	state = r2["state"]
	if QuestRules.progress_of(state, "eth_shards_1") != 10:
		failures.append("eth_shards_1 should clamp at 10")
	if not (r2["newly_completed"] as Array).has("eth_shards_1"):
		failures.append("eth_shards_1 should appear in newly_completed")
	if not QuestRules.can_claim(state, "eth_shards_1"):
		failures.append("eth_shards_1 should be claimable at 10/10")

	# Claim grants reward once, then blocks double-claim
	var cl := QuestRules.claim(state, "eth_shards_1")
	if not bool(cl["ok"]) or int((cl["reward"] as Dictionary).get("gold", 0)) <= 0:
		failures.append("claim eth_shards_1 should succeed with gold reward")
	state = cl["state"]
	var cl2 := QuestRules.claim(state, "eth_shards_1")
	if bool(cl2["ok"]) or str(cl2["error"]) != "already_claimed":
		failures.append("double-claim must fail with already_claimed")

	# Max-mode quest progress (tower floor milestones)
	var tf := QuestRules.record_event(state, "tower_floor", 6)
	state = tf["state"]
	if not QuestRules.is_complete(state, "tower_floor_3") or not QuestRules.is_complete(state, "tower_floor_6"):
		failures.append("floor 6 should complete floor 3 and floor 6 quests")
	if QuestRules.is_complete(state, "tower_floor_10"):
		failures.append("floor 6 must not complete floor 10")

	# Pinning max 3 quests
	var pinned := QuestRules.default_pinned()
	if pinned.size() != 3:
		failures.append("default_pinned should have 3 quests")
	pinned = QuestRules.toggle_pin(pinned, "war_kills_3")
	if pinned.size() != 3 or not pinned.has("war_kills_3"):
		failures.append("pinning a 4th quest should evict oldest and stay at 3")
	pinned = QuestRules.toggle_pin(pinned, "war_kills_3")
	if pinned.size() != 2 or pinned.has("war_kills_3"):
		failures.append("toggling pinned quest again should unpin it")

	return {"pass": failures.is_empty(), "failures": failures}
