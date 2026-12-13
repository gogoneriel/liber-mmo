extends RefCounted
## Unit tests for GuildRules (single-nation enforcement, roles, invites, kick, leave, disband).


static func run() -> Dictionary:
	var failures: Array[String] = []
	var guilds := {}

	# Create requires sufficient gold
	var poor := GuildRules.create_guild(guilds, "Solar Knights", "SOL", "drakhar", "p1", "Alice", "paladin", 50, 100)
	if bool(poor["ok"]) or str(poor["error"]) != "insufficient_gold":
		failures.append("expected insufficient_gold when gold < CREATE_FEE")

	# Create valid Rocket (drakhar) guild
	var c1 := GuildRules.create_guild(guilds, "Solar Knights", "sol", "drakhar", "p1", "Alice", "paladin", 150, 100)
	if not bool(c1["ok"]):
		failures.append("valid guild create failed: %s" % str(c1))
	guilds = c1["guilds"]
	var gid := str((c1["guild"] as Dictionary)["id"])
	if GuildRules.format_tag(str((c1["guild"] as Dictionary)["tag"])) != "[SOL]":
		failures.append("expected formatted tag [SOL]")

	# Duplicate tag rejected
	var dup := GuildRules.create_guild(guilds, "Other Guild", "SOL", "aethor", "p2", "Bob", "warrior", 200, 101)
	if bool(dup["ok"]) or str(dup["error"]) != "guild_tag_taken":
		failures.append("duplicate tag must be rejected")

	# Single-nation invite enforcement: Arbone (aethor) cannot join Rocket (drakhar) guild
	var wrong_nat := GuildRules.can_invite(guilds[gid], "p1", "aethor")
	if bool(wrong_nat["ok"]) or str(wrong_nat["error"]) != "wrong_nation":
		failures.append("cross-nation invite must fail with wrong_nation")
	var add_wrong := GuildRules.add_member(guilds, gid, "p2", "Bob", "warrior", "aethor", 102)
	if bool(add_wrong["ok"]) or str(add_wrong["error"]) != "wrong_nation":
		failures.append("cross-nation add_member must fail with wrong_nation")

	# Same-nation invite & join succeeds
	var add_ok := GuildRules.add_member(guilds, gid, "p2", "Bob", "warrior", "drakhar", 103)
	if not bool(add_ok["ok"]):
		failures.append("same-nation add_member should succeed")
	guilds = add_ok["guilds"]

	# Promote Bob to officer; Bob can add/kick members, cannot kick leader
	var prom := GuildRules.set_role(guilds, gid, "p1", "p2", "officer")
	if not bool(prom["ok"]):
		failures.append("leader should promote member to officer")
	guilds = prom["guilds"]
	var add_p3 := GuildRules.add_member(guilds, gid, "p3", "Cara", "archer", "drakhar", 104)
	guilds = add_p3["guilds"]

	var kick_leader := GuildRules.kick_member(guilds, gid, "p2", "p1")
	if bool(kick_leader["ok"]):
		failures.append("officer must not be able to kick leader")
	var kick_mem := GuildRules.kick_member(guilds, gid, "p2", "p3")
	if not bool(kick_mem["ok"]):
		failures.append("officer should be able to kick regular member")
	guilds = kick_mem["guilds"]

	# Leader leaves -> officer Bob becomes new leader
	var lv := GuildRules.leave_guild(guilds, gid, "p1")
	if not bool(lv["ok"]) or bool(lv["disbanded"]):
		failures.append("leader leave with officer remaining should transfer leadership")
	guilds = lv["guilds"]
	if str((guilds[gid] as Dictionary)["leader_key"]) != "p2":
		failures.append("expected p2 to inherit leadership")

	# MOTD: officers and the leader only.
	var motd_ok := GuildRules.set_motd(guilds, gid, "p2", "  Guerra domingo 12h!  ")
	if not bool(motd_ok["ok"]) or str((motd_ok["guilds"][gid] as Dictionary)["motd"]) != "Guerra domingo 12h!":
		failures.append("leader sets a trimmed MOTD")
	if bool(GuildRules.set_motd(guilds, gid, "nobody", "x")["ok"]):
		failures.append("a non-member cannot set the MOTD")
	var long_motd := GuildRules.set_motd(guilds, gid, "p2", "x".repeat(400))
	if str((long_motd["guilds"][gid] as Dictionary)["motd"]).length() != GuildRules.MAX_MOTD_LEN:
		failures.append("MOTD is capped")

	# Treasury: any member deposits, only the leader withdraws, and a log is kept.
	var dep := GuildRules.deposit(guilds, gid, "p2", 500, 200)
	if not bool(dep["ok"]) or int((dep["guilds"][gid] as Dictionary)["treasury"]) != 500:
		failures.append("a member deposit must reach the treasury")
	var dep_bad := GuildRules.deposit(dep["guilds"], gid, "p2", 0, 201)
	if bool(dep_bad["ok"]):
		failures.append("a zero deposit must fail")
	var with_officer: Dictionary = GuildRules.add_member(dep["guilds"], gid, "p4", "Dan", "archer", "drakhar", 205)["guilds"]
	with_officer = GuildRules.set_role(with_officer, gid, "p2", "p4", "officer")["guilds"]
	var wd_bad := GuildRules.withdraw(with_officer, gid, "p4", 100, 202)
	if bool(wd_bad["ok"]):
		failures.append("an officer must not withdraw: only the leader")
	var wd_over := GuildRules.withdraw(dep["guilds"], gid, "p2", 501, 203)
	if bool(wd_over["ok"]) or str(wd_over["error"]) != "insufficient_treasury":
		failures.append("cannot withdraw more than the treasury holds")
	var wd := GuildRules.withdraw(dep["guilds"], gid, "p2", 200, 204)
	var tg: Dictionary = wd["guilds"][gid]
	if not bool(wd["ok"]) or int(tg["treasury"]) != 300 or (tg["treasury_log"] as Array).size() != 2:
		failures.append("leader withdraw must update the treasury and the audit log")
	var spam: Dictionary = dep["guilds"]
	for i in 30:
		spam = GuildRules.deposit(spam, gid, "p2", 1, 300 + i)["guilds"]
	if ((spam[gid] as Dictionary)["treasury_log"] as Array).size() != GuildRules.MAX_LOG_ENTRIES:
		failures.append("the audit log keeps only the latest entries")

	# Leaderboard: war kills, then tower floor, then name.
	var lb_guilds: Dictionary = GuildRules.create_guild({}, "Alpha Wolves", "ALP", "aethor", "a1", "A", "paladin", 200, 1)["guilds"]
	lb_guilds = GuildRules.create_guild(lb_guilds, "Beta Hawks", "BET", "drakhar", "b1", "B", "archer", 200, 2)["guilds"]
	var ids: Array = lb_guilds.keys()
	var alpha := ""
	var beta := ""
	for k in ids:
		if str((lb_guilds[k] as Dictionary)["tag"]) == "ALP":
			alpha = str(k)
		else:
			beta = str(k)
	lb_guilds = GuildRules.add_war_kills(lb_guilds, beta, 5)
	lb_guilds = GuildRules.record_tower_floor(lb_guilds, alpha, 12)
	lb_guilds = GuildRules.record_tower_floor(lb_guilds, alpha, 7)
	var board := GuildRules.leaderboard(lb_guilds)
	if board.size() != 2 or str((board[0] as Dictionary)["tag"]) != "BET" or int((board[1] as Dictionary)["tower_floor"]) != 12:
		failures.append("leaderboard order is wrong: %s" % str(board))
	if GuildRules.leaderboard(lb_guilds, 1).size() != 1:
		failures.append("leaderboard honours its limit")

	# New leader disbands guild
	var dis := GuildRules.disband_guild(guilds, gid, "p2")
	if not bool(dis["ok"]) or (dis["guilds"] as Dictionary).has(gid):
		failures.append("leader disband should remove guild")

	return {"pass": failures.is_empty(), "failures": failures}
