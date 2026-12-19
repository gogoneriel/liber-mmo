class_name CastleWarRules
extends RefCounted
## Pure static rules for the Weekly Sunday Castle War on the unified MMORPG
## server: 3-nation (Rocket/drakhar, Arbone/aethor, Uni/uni) Central Relic +
## kills battle, leader-only 500g guild enlistment (100% into castle_box) until
## 1h before war with roster snapshot lock, tie-breakers & unopposed resolution,
## weekly +20% HP/MP/ATK champion nation buff, and Nation War Party moderation
## (guild leader voice mute/unmute + tactical Superchat).
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const NATIONS := ["aethor", "drakhar", "uni"]
const ENLIST_FEE := 500
const RELIC_CAPTURE_POINTS := 5
const RELIC_HOLD_INTERVAL := 10.0
const RELIC_HOLD_POINTS := 1
const KILL_POINTS := 1
const CHAMPION_STAT_MULT := 1.20
const SUPERCHAT_COOLDOWN_SEC := 8.0
const SUPERCHAT_MAX_LEN := 140
const MAX_RECAP_TOP := 5


static func valid_nation(nation: String) -> bool:
	return NATIONS.has(nation)


static func empty_nation_ints() -> Dictionary:
	return {"aethor": 0, "drakhar": 0, "uni": 0}


static func create_relic_state() -> Dictionary:
	return {
		"owner": "",
		"progress": 0.0,
		"capturing": "",
		"contested": false,
		"last_owner": "",
		"hold_accum": 0.0,
	}


static func sanitize_relic_state(raw: Variant) -> Dictionary:
	var base := create_relic_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	var owner := str(d.get("owner", ""))
	if not valid_nation(owner):
		owner = ""
	var capturing := str(d.get("capturing", ""))
	if not valid_nation(capturing):
		capturing = ""
	var last_owner := str(d.get("last_owner", ""))
	if not valid_nation(last_owner):
		last_owner = ""
	base["owner"] = owner
	base["progress"] = clampf(float(d.get("progress", 0.0)), 0.0, 100.0)
	base["capturing"] = capturing
	base["contested"] = bool(d.get("contested", false))
	base["last_owner"] = last_owner
	base["hold_accum"] = clampf(float(d.get("hold_accum", 0.0)), 0.0, RELIC_HOLD_INTERVAL)
	return base


static func create_active_war(slot_start: int = 0, dry_run: bool = false, ends_at: int = 0) -> Dictionary:
	return {
		"active": false,
		"slot_start": maxi(0, slot_start),
		"dry_run": dry_run,
		"ends_at": maxi(0, ends_at),
		"scores": empty_nation_ints(),
		"kills": empty_nation_ints(),
		"relic": create_relic_state(),
		"participants": {},
		"war_muted_keys": {},
	}


static func create_champion_state() -> Dictionary:
	return {
		"nation": "",
		"won_at": 0,
		"expires_at": 0,
		"slot_start": 0,
	}


static func create_state(slot_start: int = 0) -> Dictionary:
	return {
		"slot_start": maxi(0, slot_start),
		"enlisted_guilds": {},
		"roster_locked": false,
		"locked_rosters": {},
		"active_war": create_active_war(slot_start),
		"champion": create_champion_state(),
		"last_recap": {},
	}


static func sanitize_champion(raw: Variant) -> Dictionary:
	var out := create_champion_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	var nat := str(d.get("nation", ""))
	if not valid_nation(nat):
		return out
	out["nation"] = nat
	out["won_at"] = maxi(0, int(d.get("won_at", 0)))
	out["expires_at"] = maxi(0, int(d.get("expires_at", 0)))
	out["slot_start"] = maxi(0, int(d.get("slot_start", 0)))
	return out


static func _sanitize_nation_ints(raw: Variant) -> Dictionary:
	var out := empty_nation_ints()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for n in NATIONS:
		out[n] = maxi(0, int(d.get(n, 0)))
	return out


static func sanitize_enlisted_guilds(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in (raw as Dictionary).keys():
		var gid := str(k).strip_edges()
		if gid.is_empty():
			continue
		var entry: Variant = (raw as Dictionary)[k]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var nat := str(d.get("nation", ""))
		if not valid_nation(nat):
			continue
		var paid_from := str(d.get("paid_from", "treasury"))
		if paid_from != "treasury" and paid_from != "wallet":
			paid_from = "treasury"
		out[gid] = {
			"id": gid,
			"name": GuildRules.sanitize_name(str(d.get("name", ""))),
			"tag": GuildRules.sanitize_tag(str(d.get("tag", ""))),
			"nation": nat,
			"leader_key": str(d.get("leader_key", "")).strip_edges(),
			"paid_from": paid_from,
			"enlisted_at": maxi(0, int(d.get("enlisted_at", 0))),
			"member_count": maxi(1, int(d.get("member_count", 1))),
		}
	return out


static func sanitize_locked_rosters(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in (raw as Dictionary).keys():
		var gid := str(k).strip_edges()
		if gid.is_empty():
			continue
		var arr: Variant = (raw as Dictionary)[k]
		if typeof(arr) != TYPE_ARRAY:
			continue
		var clean: Array = []
		var seen := {}
		for mk in (arr as Array):
			var key := str(mk).strip_edges()
			if key.is_empty() or seen.has(key):
				continue
			seen[key] = true
			clean.append(key)
		out[gid] = clean
	return out


static func sanitize_participants(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in (raw as Dictionary).keys():
		var ck := str(k).strip_edges()
		if ck.is_empty():
			continue
		var entry: Variant = (raw as Dictionary)[k]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var nat := str(d.get("nation", ""))
		if not valid_nation(nat):
			continue
		out[ck] = {
			"char_key": ck,
			"account_key": str(d.get("account_key", "")).strip_edges(),
			"char_id": str(d.get("char_id", "")).strip_edges(),
			"name": CharacterRosterRules.sanitize_name(str(d.get("name", "Hero"))),
			"nation": nat,
			"guild_id": str(d.get("guild_id", "")).strip_edges(),
			"guild_tag": GuildRules.sanitize_tag(str(d.get("guild_tag", ""))),
			"kills": maxi(0, int(d.get("kills", 0))),
			"deaths": maxi(0, int(d.get("deaths", 0))),
			"entered": bool(d.get("entered", true)),
		}
	return out


static func sanitize_active_war(raw: Variant) -> Dictionary:
	var out := create_active_war()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	out["active"] = bool(d.get("active", false))
	out["slot_start"] = maxi(0, int(d.get("slot_start", 0)))
	out["dry_run"] = bool(d.get("dry_run", false))
	out["ends_at"] = maxi(0, int(d.get("ends_at", 0)))
	out["scores"] = _sanitize_nation_ints(d.get("scores", {}))
	out["kills"] = _sanitize_nation_ints(d.get("kills", {}))
	out["relic"] = sanitize_relic_state(d.get("relic", {}))
	out["participants"] = sanitize_participants(d.get("participants", {}))
	var muted := {}
	if typeof(d.get("war_muted_keys")) == TYPE_DICTIONARY:
		for mk in (d["war_muted_keys"] as Dictionary).keys():
			var clean_k := str(mk).strip_edges()
			if not clean_k.is_empty() and bool((d["war_muted_keys"] as Dictionary)[mk]):
				muted[clean_k] = true
	out["war_muted_keys"] = muted
	return out


static func sanitize_recap(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	if int(d.get("slot_start", 0)) <= 0 and str(d.get("winner", "")).is_empty():
		return {}
	var winner := str(d.get("winner", "draw"))
	if winner != "draw" and winner != "none" and not valid_nation(winner):
		winner = "draw"
	var top: Array = []
	if typeof(d.get("top_fighters")) == TYPE_ARRAY:
		for item in (d["top_fighters"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var fd: Dictionary = item
			var nat := str(fd.get("nation", "aethor"))
			if not valid_nation(nat):
				nat = "aethor"
			top.append({
				"name": CharacterRosterRules.sanitize_name(str(fd.get("name", "Hero"))),
				"nation": nat,
				"guild_tag": GuildRules.sanitize_tag(str(fd.get("guild_tag", ""))),
				"kills": maxi(0, int(fd.get("kills", 0))),
				"deaths": maxi(0, int(fd.get("deaths", 0))),
				"gold": maxi(0, int(fd.get("gold", 0))),
			})
			if top.size() >= MAX_RECAP_TOP:
				break
	return {
		"slot_start": maxi(0, int(d.get("slot_start", 0))),
		"ended_at": maxi(0, int(d.get("ended_at", 0))),
		"winner": winner,
		"reason": str(d.get("reason", "")).strip_edges(),
		"scores": _sanitize_nation_ints(d.get("scores", {})),
		"kills": _sanitize_nation_ints(d.get("kills", {})),
		"box_paid": maxi(0, int(d.get("box_paid", 0))),
		"winners_paid": maxi(0, int(d.get("winners_paid", 0))),
		"top_fighters": top,
	}


static func sanitize_state(raw: Variant) -> Dictionary:
	var out := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	out["slot_start"] = maxi(0, int(d.get("slot_start", 0)))
	out["enlisted_guilds"] = sanitize_enlisted_guilds(d.get("enlisted_guilds", {}))
	out["roster_locked"] = bool(d.get("roster_locked", false))
	out["locked_rosters"] = sanitize_locked_rosters(d.get("locked_rosters", {}))
	out["active_war"] = sanitize_active_war(d.get("active_war", {}))
	out["champion"] = sanitize_champion(d.get("champion", {}))
	out["last_recap"] = sanitize_recap(d.get("last_recap", {}))
	return out


## Validate guild enlistment by the guild leader before the 1-hour cutoff.
## Returns {"ok": bool, "error": String, "paid_from": String}.
static func can_enlist(
	war_state: Dictionary,
	guild: Dictionary,
	actor_key: String,
	actor_wallet_gold: int,
	prefer_treasury: bool,
	now_unix: int,
	bypass_schedule: bool = false
) -> Dictionary:
	if guild.is_empty():
		return {"ok": false, "error": "no_guild", "paid_from": ""}
	var gid := str(guild.get("id", "")).strip_edges()
	if gid.is_empty():
		return {"ok": false, "error": "no_guild", "paid_from": ""}
	if str(guild.get("leader_key", "")) != actor_key:
		return {"ok": false, "error": "leader_only", "paid_from": ""}
	if not valid_nation(str(guild.get("nation", ""))):
		return {"ok": false, "error": "invalid_nation", "paid_from": ""}
	if not bypass_schedule:
		if WarScheduleRules.is_open(now_unix):
			return {"ok": false, "error": "war_in_progress", "paid_from": ""}
		if not WarScheduleRules.is_enlistment_open(now_unix) or bool(war_state.get("roster_locked", false)):
			return {"ok": false, "error": "enlistment_closed", "paid_from": ""}
	elif bool(war_state.get("roster_locked", false)):
		return {"ok": false, "error": "enlistment_closed", "paid_from": ""}
	var enlisted: Dictionary = war_state.get("enlisted_guilds", {})
	if enlisted.has(gid):
		return {"ok": false, "error": "already_enlisted", "paid_from": ""}
	var treasury := int(guild.get("treasury", 0))
	if prefer_treasury:
		if treasury >= ENLIST_FEE:
			return {"ok": true, "error": "", "paid_from": "treasury"}
		if actor_wallet_gold >= ENLIST_FEE:
			return {"ok": true, "error": "", "paid_from": "wallet"}
		return {"ok": false, "error": "insufficient_gold", "paid_from": ""}
	if actor_wallet_gold >= ENLIST_FEE:
		return {"ok": true, "error": "", "paid_from": "wallet"}
	return {"ok": false, "error": "insufficient_gold", "paid_from": ""}


## Register an enlisted guild into a copy of `war_state`. Caller deducts the
## 500 gold from treasury or wallet and adds 100% (ENLIST_FEE) to castle_box.
static func enlist_guild(
	war_state: Dictionary,
	guild: Dictionary,
	actor_key: String,
	actor_wallet_gold: int,
	prefer_treasury: bool,
	now_unix: int,
	bypass_schedule: bool = false
) -> Dictionary:
	var check := can_enlist(war_state, guild, actor_key, actor_wallet_gold, prefer_treasury, now_unix, bypass_schedule)
	if not bool(check["ok"]):
		return {"ok": false, "error": str(check["error"]), "paid_from": "", "state": war_state}
	var copy := sanitize_state(war_state)
	var gid := str(guild["id"])
	var members: Dictionary = guild.get("members", {})
	var entry := {
		"id": gid,
		"name": GuildRules.sanitize_name(str(guild.get("name", ""))),
		"tag": GuildRules.sanitize_tag(str(guild.get("tag", ""))),
		"nation": str(guild.get("nation", "aethor")),
		"leader_key": actor_key,
		"paid_from": str(check["paid_from"]),
		"enlisted_at": maxi(0, now_unix),
		"member_count": maxi(1, members.size()),
	}
	var enlisted: Dictionary = copy["enlisted_guilds"]
	enlisted[gid] = entry
	copy["enlisted_guilds"] = enlisted
	return {"ok": true, "error": "", "paid_from": str(check["paid_from"]), "entry": entry, "state": copy}


static func enlisted_counts_by_nation(war_state: Dictionary) -> Dictionary:
	var counts := empty_nation_ints()
	var enlisted: Dictionary = war_state.get("enlisted_guilds", {})
	for gid in enlisted.keys():
		var nat := str((enlisted[gid] as Dictionary).get("nation", ""))
		if counts.has(nat):
			counts[nat] = int(counts[nat]) + 1
	return counts


## Snapshot every enlisted guild's current member keys at the 1-hour cutoff.
## After this lock, only snapshotted members may enter ZONE_WAR.
static func lock_rosters(war_state: Dictionary, guilds: Dictionary) -> Dictionary:
	var copy := sanitize_state(war_state)
	var enlisted: Dictionary = copy["enlisted_guilds"]
	var locked := {}
	for gid in enlisted.keys():
		var entry: Dictionary = enlisted[gid]
		var keys: Array = []
		if guilds.has(gid):
			var g: Dictionary = guilds[gid]
			var members: Dictionary = g.get("members", {})
			for mk in members.keys():
				var s := str(mk).strip_edges()
				if not s.is_empty():
					keys.append(s)
			entry["member_count"] = maxi(1, keys.size())
			# Keep current guild leader key authoritative at lock time.
			entry["leader_key"] = str(g.get("leader_key", entry.get("leader_key", "")))
			enlisted[gid] = entry
		else:
			var lk := str(entry.get("leader_key", "")).strip_edges()
			if not lk.is_empty():
				keys.append(lk)
		locked[gid] = keys
	copy["enlisted_guilds"] = enlisted
	copy["locked_rosters"] = locked
	copy["roster_locked"] = true
	return copy


## Check whether `member_key` (matching GuildRules member keys) is eligible to
## enter ZONE_WAR during the Sunday Castle War.
## Returns {"ok": bool, "error": String, "guild_id": String, "guild_tag": String}.
static func can_enter_war(war_state: Dictionary, guilds: Dictionary, member_key: String, nation: String) -> Dictionary:
	if member_key.strip_edges().is_empty() or not valid_nation(nation):
		return {"ok": false, "error": "invalid_player", "guild_id": "", "guild_tag": ""}
	var enlisted: Dictionary = war_state.get("enlisted_guilds", {})
	if enlisted.is_empty():
		return {"ok": false, "error": "no_enlisted_guilds", "guild_id": "", "guild_tag": ""}
	if bool(war_state.get("roster_locked", false)):
		var locked: Dictionary = war_state.get("locked_rosters", {})
		for gid in enlisted.keys():
			var entry: Dictionary = enlisted[gid]
			if str(entry.get("nation", "")) != nation:
				continue
			var roster: Array = locked.get(gid, [])
			if roster.has(member_key):
				return {"ok": true, "error": "", "guild_id": str(gid), "guild_tag": str(entry.get("tag", ""))}
		# Distinguish players who belong to an enlisted guild now (joined post-cutoff)
		# from players with no guild or an unenlisted guild.
		var cur_gid := GuildRules.find_member_guild_id(guilds, member_key)
		if cur_gid.is_empty():
			return {"ok": false, "error": "need_guild", "guild_id": "", "guild_tag": ""}
		if enlisted.has(cur_gid):
			return {"ok": false, "error": "joined_after_cutoff", "guild_id": "", "guild_tag": ""}
		return {"ok": false, "error": "guild_not_enlisted", "guild_id": "", "guild_tag": ""}
	# Fallback before lock (e.g., GM dry-run war started before cutoff).
	var live_gid := GuildRules.find_member_guild_id(guilds, member_key)
	if live_gid.is_empty():
		return {"ok": false, "error": "need_guild", "guild_id": "", "guild_tag": ""}
	if not enlisted.has(live_gid):
		return {"ok": false, "error": "guild_not_enlisted", "guild_id": "", "guild_tag": ""}
	var e: Dictionary = enlisted[live_gid]
	if str(e.get("nation", "")) != nation:
		return {"ok": false, "error": "wrong_nation", "guild_id": "", "guild_tag": ""}
	return {"ok": true, "error": "", "guild_id": live_gid, "guild_tag": str(e.get("tag", ""))}


## True if `actor_key` is the leader of an enlisted guild for `nation`.
static func is_enlisted_leader(war_state: Dictionary, guilds: Dictionary, actor_key: String, nation: String) -> bool:
	if actor_key.strip_edges().is_empty() or not valid_nation(nation):
		return false
	var enlisted: Dictionary = war_state.get("enlisted_guilds", {})
	for gid in enlisted.keys():
		var entry: Dictionary = enlisted[gid]
		if str(entry.get("nation", "")) != nation:
			continue
		if str(entry.get("leader_key", "")) == actor_key:
			return true
		if guilds.has(gid) and str((guilds[gid] as Dictionary).get("leader_key", "")) == actor_key:
			return true
	return false


## 3-Nation Central Relic step.
## `counts`: {"aethor": int, "drakhar": int, "uni": int} living non-clone pawns
## inside RelicRules.RELIC_RADIUS of (0, z=0) in ZONE_WAR.
## Returns {"relic": Dictionary, "captured_by": String, "capture_points": int,
##          "hold_nation": String, "hold_points": int, "changed": bool}.
static func step_relic(relic_raw: Dictionary, counts: Dictionary, delta: float) -> Dictionary:
	var r := sanitize_relic_state(relic_raw)
	var before_owner := str(r["owner"])
	var before_progress := float(r["progress"])
	var before_capturing := str(r["capturing"])
	var before_contested := bool(r["contested"])

	var present: Array[String] = []
	for n in NATIONS:
		if int(counts.get(n, 0)) > 0:
			present.append(n)

	var contested := present.size() >= 2
	r["contested"] = contested
	var captured_by := ""
	var capture_points := 0
	var hold_nation := ""
	var hold_points := 0

	if not contested and present.size() == 1:
		var nat := present[0]
		var bodies := mini(4, int(counts.get(nat, 1)))
		var speed: float = RelicRules.SPEEDS[maxi(0, bodies - 1)]
		var step := speed * maxf(0.0, delta)
		var cur_owner := str(r["owner"])
		var cur_cap := str(r["capturing"])
		var prog := float(r["progress"])

		if cur_owner == nat:
			# Reinforce own relic back to 100 if partially drained.
			prog = minf(100.0, prog + step)
			r["progress"] = prog
			r["capturing"] = nat
		elif not cur_owner.is_empty():
			# Drain enemy ownership toward 0; once depleted, flip capturing nation.
			prog -= step
			if prog <= 0.0:
				var overflow := -prog
				r["owner"] = ""
				r["hold_accum"] = 0.0
				r["capturing"] = nat
				r["progress"] = minf(100.0, overflow)
			else:
				r["progress"] = prog
		elif cur_cap.is_empty() or cur_cap == nat:
			# Build neutral/own progress toward 100.
			r["capturing"] = nat
			prog = minf(100.0, prog + step)
			r["progress"] = prog
		else:
			# Drain another nation's partial capture down to 0, then flip.
			prog -= step
			if prog <= 0.0:
				var overflow2 := -prog
				r["capturing"] = nat
				r["progress"] = minf(100.0, overflow2)
			else:
				r["progress"] = prog

		if str(r["owner"]) != nat and str(r["capturing"]) == nat and float(r["progress"]) >= 100.0:
			r["owner"] = nat
			r["progress"] = 100.0
			r["hold_accum"] = 0.0
			if str(r["last_owner"]) != nat:
				captured_by = nat
				capture_points = RELIC_CAPTURE_POINTS
				r["last_owner"] = nat

	# Hold tick: uncontested full ownership pays +1 point every 10.0 seconds.
	var owner_now := str(r["owner"])
	if capture_points == 0 and not owner_now.is_empty() and float(r["progress"]) >= 100.0:
		if not contested:
			var next_acc := float(r["hold_accum"]) + maxf(0.0, delta)
			var pts := int(next_acc / RELIC_HOLD_INTERVAL)
			if pts > 0:
				hold_nation = owner_now
				hold_points = pts * RELIC_HOLD_POINTS
			r["hold_accum"] = next_acc - float(pts) * RELIC_HOLD_INTERVAL
	elif owner_now.is_empty():
		r["hold_accum"] = 0.0

	var changed := (
		str(r["owner"]) != before_owner
		or not is_equal_approx(float(r["progress"]), before_progress)
		or str(r["capturing"]) != before_capturing
		or bool(r["contested"]) != before_contested
	)
	return {
		"relic": r,
		"captured_by": captured_by,
		"capture_points": capture_points,
		"hold_nation": hold_nation,
		"hold_points": hold_points,
		"changed": changed,
	}


## Resolve the Sunday Castle War winner when the 30-minute window ends.
## Rules:
## - 0 enlisted guilds -> winner="none", reason="no_enlistments" (box rolls over)
## - Only 1 enlisted nation: wins unopposed if >=1 member entered; otherwise "none"
## - 2+ enlisted nations:
##     1) Highest total war points (relic captures + hold ticks + kills)
##     2) Tie -> current Central Relic owner (if among tied nations)
##     3) Tie -> highest total nation kills (if unique among tied nations)
##     4) Still tied -> winner="draw", reason="draw" (box rolls over, no buff)
static func resolve_winner(
	scores: Dictionary,
	kills: Dictionary,
	relic_owner: String,
	enlisted_by_nation: Dictionary,
	entered_by_nation: Dictionary
) -> Dictionary:
	var enlisted_nations: Array[String] = []
	for n in NATIONS:
		if int(enlisted_by_nation.get(n, 0)) > 0:
			enlisted_nations.append(n)
	if enlisted_nations.is_empty():
		return {"winner": "none", "reason": "no_enlistments"}
	if enlisted_nations.size() == 1:
		var solo := enlisted_nations[0]
		if int(entered_by_nation.get(solo, 0)) >= 1:
			return {"winner": solo, "reason": "unopposed"}
		return {"winner": "none", "reason": "no_show"}

	var best_score := -1
	var leaders: Array[String] = []
	for n in enlisted_nations:
		var s := int(scores.get(n, 0))
		if s > best_score:
			best_score = s
			leaders = [n]
		elif s == best_score:
			leaders.append(n)

	if leaders.size() == 1:
		if best_score <= 0 and int(entered_by_nation.get(leaders[0], 0)) <= 0:
			return {"winner": "draw", "reason": "draw"}
		return {"winner": leaders[0], "reason": "points"}

	# Tie-breaker 1: current Central Relic owner among tied nations.
	if leaders.has(relic_owner):
		return {"winner": relic_owner, "reason": "relic"}

	# Tie-breaker 2: highest kills among tied nations.
	var best_kills := -1
	var kill_leaders: Array[String] = []
	for n in leaders:
		var k := int(kills.get(n, 0))
		if k > best_kills:
			best_kills = k
			kill_leaders = [n]
		elif k == best_kills:
			kill_leaders.append(n)
	if kill_leaders.size() == 1 and best_kills > 0:
		return {"winner": kill_leaders[0], "reason": "kills"}

	return {"winner": "draw", "reason": "draw"}


## True while `nation` holds the weekly +20% HP/MP/ATK Castle Champion buff.
## Turns off cleanly as soon as the next Sunday Castle War starts (`in_active_war`).
static func champion_active(champion: Dictionary, nation: String, now_unix: int, in_active_war: bool) -> bool:
	if in_active_war or not valid_nation(nation):
		return false
	var champ_nation := str(champion.get("nation", ""))
	if champ_nation != nation:
		return false
	var exp := int(champion.get("expires_at", 0))
	return exp > 0 and now_unix < exp


static func stat_multiplier(champion: Dictionary, nation: String, now_unix: int, in_active_war: bool) -> float:
	return CHAMPION_STAT_MULT if champion_active(champion, nation, now_unix, in_active_war) else 1.0


static func scale_stat(base_value: int, mult: float) -> int:
	if base_value <= 0:
		return 0
	return maxi(1, int(round(float(base_value) * mult)))


static func seconds_left_champion(champion: Dictionary, now_unix: int) -> int:
	var exp := int(champion.get("expires_at", 0))
	if exp <= 0 or now_unix >= exp:
		return 0
	return exp - now_unix


## War Party voice moderation: an enlisted guild leader may mute/unmute any
## same-nation member (other than themselves).
static func can_moderate_voice(
	war_state: Dictionary,
	guilds: Dictionary,
	actor_key: String,
	actor_nation: String,
	target_key: String,
	target_nation: String
) -> Dictionary:
	if actor_key.strip_edges().is_empty() or target_key.strip_edges().is_empty():
		return {"ok": false, "error": "invalid_target"}
	if actor_key == target_key:
		return {"ok": false, "error": "cannot_mute_self"}
	if actor_nation != target_nation or not valid_nation(actor_nation):
		return {"ok": false, "error": "wrong_nation"}
	if not is_enlisted_leader(war_state, guilds, actor_key, actor_nation):
		return {"ok": false, "error": "leader_only"}
	return {"ok": true, "error": ""}


static func set_voice_muted(active_war: Dictionary, target_key: String, muted: bool) -> Dictionary:
	var copy := sanitize_active_war(active_war)
	var m: Dictionary = copy["war_muted_keys"]
	var k := target_key.strip_edges()
	if not k.is_empty():
		if muted:
			m[k] = true
		else:
			m.erase(k)
	copy["war_muted_keys"] = m
	return copy


static func is_voice_muted(active_war: Dictionary, member_key: String) -> bool:
	var m: Dictionary = active_war.get("war_muted_keys", {})
	return bool(m.get(member_key, false))


## War Superchat: enlisted guild leaders can broadcast tactical banners to
## every ally in their Nation War Party, subject to cooldown.
static func can_send_superchat(
	war_state: Dictionary,
	guilds: Dictionary,
	actor_key: String,
	actor_nation: String,
	raw_text: String,
	last_sent_at: float,
	now_sec: float
) -> Dictionary:
	if not is_enlisted_leader(war_state, guilds, actor_key, actor_nation):
		return {"ok": false, "error": "leader_only", "text": "", "wait_sec": 0.0}
	var clean := ChatRules.clean_line(raw_text)
	if clean.length() > SUPERCHAT_MAX_LEN:
		clean = clean.substr(0, SUPERCHAT_MAX_LEN).strip_edges()
	if clean.is_empty():
		return {"ok": false, "error": "empty_message", "text": "", "wait_sec": 0.0}
	var elapsed := now_sec - last_sent_at
	if last_sent_at > 0.0 and elapsed < SUPERCHAT_COOLDOWN_SEC:
		return {"ok": false, "error": "cooldown", "text": clean, "wait_sec": SUPERCHAT_COOLDOWN_SEC - elapsed}
	return {"ok": true, "error": "", "text": clean, "wait_sec": 0.0}


## Build the persistent Last War Recap summary saved in ServerStore.
static func build_recap(
	slot_start: int,
	ended_at: int,
	winner: String,
	reason: String,
	scores: Dictionary,
	kills: Dictionary,
	box_paid: int,
	participants: Dictionary,
	payout_by_char: Dictionary
) -> Dictionary:
	var rows: Array = []
	for ck in participants.keys():
		var p: Dictionary = participants[ck]
		if not bool(p.get("entered", false)):
			continue
		rows.append({
			"name": str(p.get("name", "Hero")),
			"nation": str(p.get("nation", "aethor")),
			"guild_tag": str(p.get("guild_tag", "")),
			"kills": int(p.get("kills", 0)),
			"deaths": int(p.get("deaths", 0)),
			"gold": int(payout_by_char.get(ck, 0)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa := GoldSinkRules.weight(int(a["kills"]), int(a["deaths"]))
		var wb := GoldSinkRules.weight(int(b["kills"]), int(b["deaths"]))
		if wa != wb:
			return wa > wb
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return str(a["name"]).to_lower() < str(b["name"]).to_lower())
	if rows.size() > MAX_RECAP_TOP:
		rows.resize(MAX_RECAP_TOP)
	return sanitize_recap({
		"slot_start": slot_start,
		"ended_at": ended_at,
		"winner": winner,
		"reason": reason,
		"scores": scores,
		"kills": kills,
		"box_paid": box_paid,
		"winners_paid": payout_by_char.size(),
		"top_fighters": rows,
	})
