extends RefCounted
## Unit tests for CastleWarRules: 3-nation relic, leader 500g guild enlistment,
## 1-hour roster snapshot lock, tie-breakers & unopposed resolution, weekly
## +20% champion nation buff, War Party voice mute/unmute, leader Superchat,
## and server-wide GM Castle War actions.

const SUN := 1797174000  # 2026-12-13 15:00:00 UTC (Sunday 12:00 Brasilia)


static func run() -> Dictionary:
	var failures: Array[String] = []
	_test_enlistment_and_roster_lock(failures)
	_test_three_nation_relic(failures)
	_test_resolution_and_tiebreaks(failures)
	_test_champion_buff(failures)
	_test_war_party_voice_and_superchat(failures)
	_test_recap_and_gm_actions(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _make_guild(gid: String, name: String, tag: String, nation: String, leader_key: String, treasury: int, extra_members: Array = []) -> Dictionary:
	var members := {
		leader_key: {"key": leader_key, "name": "Ldr_" + tag, "class": "paladin", "role": "leader", "joined_at": 100},
	}
	for mk in extra_members:
		members[str(mk)] = {"key": str(mk), "name": "Mem_" + str(mk), "class": "warrior", "role": "member", "joined_at": 101}
	return {
		"id": gid,
		"name": name,
		"tag": tag,
		"nation": nation,
		"leader_key": leader_key,
		"created_at": 100,
		"members": members,
		"motd": "",
		"treasury": treasury,
		"treasury_log": [],
		"war_kills": 0,
		"tower_floor": 0,
	}


static func _test_enlistment_and_roster_lock(failures: Array[String]) -> void:
	var st := CastleWarRules.create_state(SUN)
	var g_arb := _make_guild("g1", "Arbone Knights", "ARB", "aethor", "acc1:c1", 600, ["acc2:c1"])
	var g_roc := _make_guild("g2", "Rocket Legion", "ROC", "drakhar", "acc3:c1", 100, [])
	var g_uni := _make_guild("g3", "Uni Stars", "UNI", "uni", "acc4:c1", 0, [])
	var guilds := {"g1": g_arb, "g2": g_roc, "g3": g_uni}

	var open_time := SUN - 7200  # 2 hours before war (10:00 Brasilia)
	var closed_time := SUN - 1800  # 30 min before war (11:30 Brasilia, past 1h cutoff)

	# Non-leader cannot enlist.
	var non_ldr := CastleWarRules.enlist_guild(st, g_arb, "acc2:c1", 900, true, open_time)
	if bool(non_ldr["ok"]) or str(non_ldr["error"]) != "leader_only":
		failures.append("non-leader must be rejected with leader_only")

	# Cutoff closes enlistment 1h before war.
	var late := CastleWarRules.enlist_guild(st, g_arb, "acc1:c1", 900, true, closed_time)
	if bool(late["ok"]) or str(late["error"]) != "enlistment_closed":
		failures.append("enlistment after 1h cutoff must fail with enlistment_closed")

	# Leader chooses Treasury when funded (>= 500g).
	var e1 := CastleWarRules.enlist_guild(st, g_arb, "acc1:c1", 100, true, open_time)
	if not bool(e1["ok"]) or str(e1["paid_from"]) != "treasury":
		failures.append("funded treasury must pay 500g from treasury")
	st = e1["state"]

	# Duplicate enlistment is rejected.
	var dup := CastleWarRules.enlist_guild(st, g_arb, "acc1:c1", 900, true, open_time)
	if bool(dup["ok"]) or str(dup["error"]) != "already_enlisted":
		failures.append("duplicate guild enlistment must fail with already_enlisted")

	# Treasury short -> falls back to leader wallet when prefer_treasury is true.
	var e2 := CastleWarRules.enlist_guild(st, g_roc, "acc3:c1", 500, true, open_time)
	if not bool(e2["ok"]) or str(e2["paid_from"]) != "wallet":
		failures.append("short treasury must fall back to leader wallet when wallet >= 500g")
	st = e2["state"]

	# Neither treasury nor wallet has 500g -> insufficient_gold.
	var broke := CastleWarRules.enlist_guild(st, g_uni, "acc4:c1", 499, true, open_time)
	if bool(broke["ok"]) or str(broke["error"]) != "insufficient_gold":
		failures.append("499g must fail with insufficient_gold")

	# Snapshot rosters at 1h cutoff.
	st = CastleWarRules.lock_rosters(st, guilds)
	if not bool(st["roster_locked"]):
		failures.append("lock_rosters must set roster_locked=true")

	# Add a late joiner AFTER cutoff: must be blocked with joined_after_cutoff.
	(guilds["g1"]["members"] as Dictionary)["acc9:c1"] = {"key": "acc9:c1", "name": "Ringer", "class": "assassin", "role": "member", "joined_at": SUN - 100}
	var ok_mem := CastleWarRules.can_enter_war(st, guilds, "acc2:c1", "aethor")
	if not bool(ok_mem["ok"]):
		failures.append("snapshotted guild member must be allowed to enter war")
	var late_mem := CastleWarRules.can_enter_war(st, guilds, "acc9:c1", "aethor")
	if bool(late_mem["ok"]) or str(late_mem["error"]) != "joined_after_cutoff":
		failures.append("member who joined after 1h cutoff must be blocked with joined_after_cutoff, got %s" % str(late_mem))
	var unenlisted := CastleWarRules.can_enter_war(st, guilds, "acc4:c1", "uni")
	if bool(unenlisted["ok"]) or str(unenlisted["error"]) != "guild_not_enlisted":
		failures.append("member of unenlisted guild must fail with guild_not_enlisted")
	var solo := CastleWarRules.can_enter_war(st, guilds, "acc_none:c1", "aethor")
	if bool(solo["ok"]) or str(solo["error"]) != "need_guild":
		failures.append("guildless player must fail with need_guild")


static func _test_three_nation_relic(failures: Array[String]) -> void:
	var rel := CastleWarRules.create_relic_state()
	# Uni captures solo (1 body = 10/s -> 10s fills 100%).
	var s1 := CastleWarRules.step_relic(rel, {"aethor": 0, "drakhar": 0, "uni": 1}, 10.0)
	rel = s1["relic"]
	if str(s1["captured_by"]) != "uni" or int(s1["capture_points"]) != 5 or str(rel["owner"]) != "uni":
		failures.append("Uni solo 10s must capture relic for +5 points, got %s" % str(s1))

	# Hold tick: 10s uncontested pays +1 point to Uni.
	var s2 := CastleWarRules.step_relic(rel, {"aethor": 0, "drakhar": 0, "uni": 0}, 10.0)
	rel = s2["relic"]
	if str(s2["hold_nation"]) != "uni" or int(s2["hold_points"]) != 1:
		failures.append("holding relic 10s uncontested must pay +1 point to Uni")

	# Contested (Arbone + Rocket + Uni present): freezes progress and pauses hold.
	var s3 := CastleWarRules.step_relic(rel, {"aethor": 1, "drakhar": 1, "uni": 1}, 15.0)
	rel = s3["relic"]
	if not bool(rel["contested"]) or int(s3["hold_points"]) != 0 or str(rel["owner"]) != "uni":
		failures.append("contested relic must freeze ownership and hold ticks")

	# Rocket (2 bodies = 15/s) drains Uni from 100 -> 0 in 6.67s, then fills to 100 in another 6.67s (14s total).
	var s4 := CastleWarRules.step_relic(rel, {"aethor": 0, "drakhar": 2, "uni": 0}, 14.0)
	rel = s4["relic"]
	if str(s4["captured_by"]) != "drakhar" or int(s4["capture_points"]) != 5 or str(rel["owner"]) != "drakhar":
		failures.append("Rocket draining Uni and capturing must award +5 to Rocket, got %s" % str(s4))

	# Partial drain by Arbone then Rocket reinforces back to 100: NO second +5 capture award for Rocket.
	var s5 := CastleWarRules.step_relic(rel, {"aethor": 1, "drakhar": 0, "uni": 0}, 3.0)
	rel = s5["relic"]
	var s6 := CastleWarRules.step_relic(rel, {"aethor": 0, "drakhar": 1, "uni": 0}, 5.0)
	rel = s6["relic"]
	if int(s6["capture_points"]) != 0 or str(rel["owner"]) != "drakhar":
		failures.append("re-filling own relic must not double-award +5 capture points")


static func _test_resolution_and_tiebreaks(failures: Array[String]) -> void:
	# 0 enlisted guilds -> none
	var r0 := CastleWarRules.resolve_winner({"aethor": 0, "drakhar": 0, "uni": 0}, {"aethor": 0, "drakhar": 0, "uni": 0}, "", {"aethor": 0, "drakhar": 0, "uni": 0}, {"aethor": 0, "drakhar": 0, "uni": 0})
	if str(r0["winner"]) != "none":
		failures.append("0 enlisted guilds must resolve to none")

	# 1 enlisted nation with >=1 entrant -> unopposed win
	var r1 := CastleWarRules.resolve_winner({"aethor": 0, "drakhar": 0, "uni": 0}, {"aethor": 0, "drakhar": 0, "uni": 0}, "", {"aethor": 0, "drakhar": 0, "uni": 1}, {"aethor": 0, "drakhar": 0, "uni": 2})
	if str(r1["winner"]) != "uni" or str(r1["reason"]) != "unopposed":
		failures.append("1 enlisted nation with entrants must win unopposed")

	# 3-way highest points wins
	var en3 := {"aethor": 1, "drakhar": 1, "uni": 1}
	var ent3 := {"aethor": 3, "drakhar": 3, "uni": 3}
	var r2 := CastleWarRules.resolve_winner({"aethor": 12, "drakhar": 18, "uni": 25}, {"aethor": 5, "drakhar": 8, "uni": 6}, "drakhar", en3, ent3)
	if str(r2["winner"]) != "uni" or str(r2["reason"]) != "points":
		failures.append("highest points must win")

	# Tied points -> current relic holder wins
	var r3 := CastleWarRules.resolve_winner({"aethor": 20, "drakhar": 20, "uni": 10}, {"aethor": 5, "drakhar": 9, "uni": 3}, "aethor", en3, ent3)
	if str(r3["winner"]) != "aethor" or str(r3["reason"]) != "relic":
		failures.append("tied points must break by current relic holder")

	# Tied points & no relic holder among tied -> highest kills wins
	var r4 := CastleWarRules.resolve_winner({"aethor": 20, "drakhar": 20, "uni": 10}, {"aethor": 5, "drakhar": 9, "uni": 3}, "uni", en3, ent3)
	if str(r4["winner"]) != "drakhar" or str(r4["reason"]) != "kills":
		failures.append("tied points with neutral/other relic must break by kills")

	# Complete tie -> draw
	var r5 := CastleWarRules.resolve_winner({"aethor": 15, "drakhar": 15, "uni": 15}, {"aethor": 4, "drakhar": 4, "uni": 4}, "", en3, ent3)
	if str(r5["winner"]) != "draw":
		failures.append("full tie must resolve to draw")


static func _test_champion_buff(failures: Array[String]) -> void:
	var next_sun := WarScheduleRules.next_war_start_after(SUN)
	var champ := {"nation": "uni", "won_at": SUN + 1800, "expires_at": next_sun, "slot_start": SUN}
	if not CastleWarRules.champion_active(champ, "uni", SUN + 3600, false):
		failures.append("winning nation must have active champion buff during the week")
	if CastleWarRules.champion_active(champ, "aethor", SUN + 3600, false):
		failures.append("non-winning nation must not receive champion buff")
	if CastleWarRules.champion_active(champ, "uni", SUN + 3600, true):
		failures.append("champion buff must turn off during an active Castle War")
	if CastleWarRules.champion_active(champ, "uni", next_sun, false):
		failures.append("champion buff must expire at next Sunday 12:00")
	if CastleWarRules.scale_stat(100, CastleWarRules.stat_multiplier(champ, "uni", SUN + 3600, false)) != 120:
		failures.append("champion stat multiplier must grant +20% (100 -> 120)")


static func _test_war_party_voice_and_superchat(failures: Array[String]) -> void:
	var g_arb := _make_guild("g1", "Arbone Knights", "ARB", "aethor", "acc1:c1", 500, ["acc2:c1"])
	var guilds := {"g1": g_arb}
	var st := CastleWarRules.create_state(SUN)
	st = CastleWarRules.enlist_guild(st, g_arb, "acc1:c1", 500, true, SUN - 7200)["state"]

	# Enlisted guild leader can mute same-nation member.
	var ok_mute := CastleWarRules.can_moderate_voice(st, guilds, "acc1:c1", "aethor", "acc2:c1", "aethor")
	if not bool(ok_mute["ok"]):
		failures.append("enlisted guild leader must be allowed to mute same-nation member")
	# Non-leader cannot mute.
	var bad_mute := CastleWarRules.can_moderate_voice(st, guilds, "acc2:c1", "aethor", "acc1:c1", "aethor")
	if bool(bad_mute["ok"]) or str(bad_mute["error"]) != "leader_only":
		failures.append("non-leader must not be allowed to mute war voice")
	# Cross-nation mute blocked.
	var cross_mute := CastleWarRules.can_moderate_voice(st, guilds, "acc1:c1", "aethor", "acc3:c1", "drakhar")
	if bool(cross_mute["ok"]) or str(cross_mute["error"]) != "wrong_nation":
		failures.append("leader must not mute enemy nation voice")

	# VoiceCallRules drops muted sender in ZONE_WAR.
	var aw := CastleWarRules.set_voice_muted(st["active_war"], "acc2:c1", true)
	if not CastleWarRules.is_voice_muted(aw, "acc2:c1"):
		failures.append("set_voice_muted(true) must record muted key")
	var muted_sender := {"id": 2, "nation": "aethor", "zone": "war", "war_muted": true, "pos": Vector3.ZERO, "deaf": false, "blocked": false}
	var ally := {"id": 3, "nation": "aethor", "zone": "war", "war_muted": false, "pos": Vector3.ZERO, "deaf": false, "blocked": false}
	if not VoiceCallRules.recipients(VoiceCallRules.KIND_NATION, muted_sender, [muted_sender, ally], true).is_empty():
		failures.append("muted war sender must not reach nation voice recipients")
	aw = CastleWarRules.set_voice_muted(aw, "acc2:c1", false)
	if CastleWarRules.is_voice_muted(aw, "acc2:c1"):
		failures.append("set_voice_muted(false) must unmute key")

	# Superchat: leader allowed, cooldown enforced, non-leader blocked.
	var sc_ok := CastleWarRules.can_send_superchat(st, guilds, "acc1:c1", "aethor", "Avancem na Reliquia!", 0.0, 50.0)
	if not bool(sc_ok["ok"]) or str(sc_ok["text"]) != "Avancem na Reliquia!":
		failures.append("enlisted guild leader must be allowed to send Superchat")
	var sc_cd := CastleWarRules.can_send_superchat(st, guilds, "acc1:c1", "aethor", "Spam!", 50.0, 53.0)
	if bool(sc_cd["ok"]) or str(sc_cd["error"]) != "cooldown":
		failures.append("Superchat cooldown must be enforced")
	var sc_non := CastleWarRules.can_send_superchat(st, guilds, "acc2:c1", "aethor", "Oi", 0.0, 60.0)
	if bool(sc_non["ok"]) or str(sc_non["error"]) != "leader_only":
		failures.append("non-leader must be blocked from Superchat")


static func _test_recap_and_gm_actions(failures: Array[String]) -> void:
	var parts := {
		"a:1": {"name": "Ace", "nation": "drakhar", "guild_tag": "ROC", "kills": 10, "deaths": 1, "entered": true},
		"a:2": {"name": "Tank", "nation": "drakhar", "guild_tag": "ROC", "kills": 2, "deaths": 3, "entered": true},
	}
	var recap := CastleWarRules.build_recap(SUN, SUN + 1800, "drakhar", "points", {"aethor": 10, "drakhar": 22, "uni": 8}, {"aethor": 4, "drakhar": 12, "uni": 3}, 5000, parts, {"a:1": 4500, "a:2": 500})
	if str(recap.get("winner", "")) != "drakhar" or int(recap.get("box_paid", 0)) != 5000:
		failures.append("build_recap must record winner and box_paid")
	var top: Array = recap.get("top_fighters", [])
	if top.size() != 2 or str((top[0] as Dictionary).get("name", "")) != "Ace":
		failures.append("build_recap must sort top fighters by K/D weight")

	for gm_type in ["castle_war_status", "castle_war_start", "castle_war_end", "castle_war_set_box", "castle_war_set_champion"]:
		var chk := AuditRules.validate_gm_action({
			"action_id": "cw_" + gm_type,
			"type": gm_type,
			"reason": "Scheduled maintenance check",
			"gm_actor": "gm-owner",
			"params": {"dry_run": true},
		})
		if not bool(chk.get("ok", false)):
			failures.append("AuditRules must validate server-wide GM action %s: %s" % [gm_type, str(chk)])
