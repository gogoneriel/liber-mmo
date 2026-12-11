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

	# New leader disbands guild
	var dis := GuildRules.disband_guild(guilds, gid, "p2")
	if not bool(dis["ok"]) or (dis["guilds"] as Dictionary).has(gid):
		failures.append("leader disband should remove guild")

	return {"pass": failures.is_empty(), "failures": failures}
