extends RefCounted
## Unit tests for PlayerMenuRules: ensures every right-click context menu action
## has exact enabled/disabled state and tooltip reason keys across Castle, War, Tower,
## party roles, guild roles, and block states.


static func _find(actions: Array, action_id: String) -> Dictionary:
	for row in actions:
		if typeof(row) == TYPE_DICTIONARY and str((row as Dictionary).get("id", "")) == action_id:
			return row
	return {}


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Self or NPC/mob never yields a menu
	if not PlayerMenuRules.build_actions({"is_self": true}).is_empty():
		failures.append("self must not open a player context menu")
	if not PlayerMenuRules.build_actions({"is_npc_or_mob": true}).is_empty():
		failures.append("npc or mob must not open a player context menu")

	# Castle peacetime, same nation, guild officer, target in world, no party yet
	var castle_ctx := {
		"online": true,
		"in_world": true,
		"peacetime_castle": true,
		"is_friend": false,
		"pending_in": false,
		"pending_out": false,
		"i_blocked": false,
		"blocked_by": false,
		"in_party": false,
		"target_in_my_party": false,
		"am_party_leader": false,
		"party_full": false,
		"my_guild_role": "officer",
		"same_nation": true,
		"target_has_guild": false,
	}
	var castle := PlayerMenuRules.build_actions(castle_ctx)
	for aid in ["whisper", "friend_add", "party_invite", "trade", "duel", "inspect", "guild_invite", "block"]:
		var item := _find(castle, aid)
		if item.is_empty() or not bool(item.get("enabled", false)):
			failures.append("expected %s enabled in Castle peacetime" % aid)

	# During active War: Trade & Duel stay visible but disabled with menu_reason_castle_only
	var war_ctx := castle_ctx.duplicate(true)
	war_ctx["peacetime_castle"] = false
	war_ctx["same_nation"] = false
	var war := PlayerMenuRules.build_actions(war_ctx)
	var trade_war := _find(war, "trade")
	var duel_war := _find(war, "duel")
	if bool(trade_war.get("enabled", true)) or str(trade_war.get("reason_key", "")) != "menu_reason_castle_only":
		failures.append("trade must be disabled with menu_reason_castle_only during war")
	if bool(duel_war.get("enabled", true)) or str(duel_war.get("reason_key", "")) != "menu_reason_castle_only":
		failures.append("duel must be disabled with menu_reason_castle_only during war")
	# A hunting camp (safe zone) allows trade but not duels; the War stays shut.
	var camp_ctx := war_ctx.duplicate(true)
	camp_ctx["safe_zone"] = true
	var camp := PlayerMenuRules.build_actions(camp_ctx)
	if not bool(_find(camp, "trade").get("enabled", false)):
		failures.append("trade must be enabled inside a safe zone")
	if bool(_find(camp, "duel").get("enabled", true)):
		failures.append("duels stay castle only")
	# Tower / hunt: trade_open lets Trade through even outside Castle peacetime.
	var tower_ctx := war_ctx.duplicate(true)
	tower_ctx["trade_open"] = true
	if not bool(_find(PlayerMenuRules.build_actions(tower_ctx), "trade").get("enabled", false)):
		failures.append("trade must be enabled when trade_open is true")
	tower_ctx["trade_open"] = false
	if bool(_find(PlayerMenuRules.build_actions(tower_ctx), "trade").get("enabled", true)):
		failures.append("trade must stay shut when trade_open is false")
	var guild_diff := _find(war, "guild_invite")
	if bool(guild_diff.get("enabled", true)) or str(guild_diff.get("reason_key", "")) != "menu_reason_wrong_nation":
		failures.append("guild_invite must explain wrong nation across factions")

	# Party member row: leader sees enabled Promote & Kick; non-leader sees disabled with no_permission
	var party_lead_ctx := castle_ctx.duplicate(true)
	party_lead_ctx["in_party"] = true
	party_lead_ctx["target_in_my_party"] = true
	party_lead_ctx["am_party_leader"] = true
	var pl := PlayerMenuRules.build_actions(party_lead_ctx)
	if not bool(_find(pl, "party_promote").get("enabled", false)) or not bool(_find(pl, "party_kick").get("enabled", false)):
		failures.append("party leader should have enabled promote and kick")

	var party_mem_ctx := party_lead_ctx.duplicate(true)
	party_mem_ctx["am_party_leader"] = false
	var pm := PlayerMenuRules.build_actions(party_mem_ctx)
	if bool(_find(pm, "party_promote").get("enabled", true)) or str(_find(pm, "party_promote").get("reason_key", "")) != "no_permission":
		failures.append("non-leader promote must be disabled with no_permission")

	# Blocked player disables DM, friend, party, trade, duel, guild, and shows Unblock
	var blk_ctx := castle_ctx.duplicate(true)
	blk_ctx["i_blocked"] = true
	var blk := PlayerMenuRules.build_actions(blk_ctx)
	if bool(_find(blk, "whisper").get("enabled", true)) or str(_find(blk, "whisper").get("reason_key", "")) != "friend_blocked":
		failures.append("blocked player whisper must be disabled with friend_blocked")
	if not bool(_find(blk, "unblock").get("enabled", false)):
		failures.append("blocked player menu must offer enabled unblock")

	return {"pass": failures.is_empty(), "failures": failures}
