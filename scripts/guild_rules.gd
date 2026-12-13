class_name GuildRules
extends RefCounted
## Pure static rules for single-nation Guilds (Rocket, Arbone, or Uni only)
## so guildmates are always allies in War of Nations.
## No scene tree, no disk I/O, no network.

const CREATE_FEE := 100
const MAX_MEMBERS := 30
const MIN_NAME_LEN := 3
const MAX_NAME_LEN := 20
const MIN_TAG_LEN := 2
const MAX_TAG_LEN := 5
const VALID_NATIONS := ["aethor", "drakhar", "uni"]
const VALID_ROLES := ["member", "officer", "leader"]
const MAX_MOTD_LEN := 120
const MAX_LOG_ENTRIES := 20
const MAX_TREASURY := 2_000_000_000


static func valid_nation(nation: String) -> bool:
	return VALID_NATIONS.has(nation)


static func sanitize_name(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	if out.length() > MAX_NAME_LEN:
		out = out.substr(0, MAX_NAME_LEN).strip_edges()
	return out


static func sanitize_tag(raw: String) -> String:
	var out := ""
	var up := raw.strip_edges().to_upper()
	for i in up.length():
		var c := up.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90)
		if ok:
			out += char(c)
			if out.length() >= MAX_TAG_LEN:
				break
	return out


static func validate_name(raw: String) -> Dictionary:
	var cleaned := sanitize_name(raw)
	if cleaned.length() < MIN_NAME_LEN:
		return {"ok": false, "error": "guild_name_short", "name": cleaned}
	return {"ok": true, "error": "", "name": cleaned}


static func validate_tag(raw: String) -> Dictionary:
	var cleaned := sanitize_tag(raw)
	if cleaned.length() < MIN_TAG_LEN:
		return {"ok": false, "error": "guild_tag_short", "tag": cleaned}
	return {"ok": true, "error": "", "tag": cleaned}


static func format_tag(tag: String) -> String:
	var t := sanitize_tag(tag)
	return "" if t.is_empty() else "[%s]" % t


static func sanitize_guild(raw: Variant, fallback_id: String = "") -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var gid := str(d.get("id", fallback_id)).strip_edges()
	var gname := sanitize_name(str(d.get("name", "")))
	var gtag := sanitize_tag(str(d.get("tag", "")))
	var nation := str(d.get("nation", "aethor"))
	if gid.is_empty() or gname.length() < MIN_NAME_LEN or gtag.length() < MIN_TAG_LEN:
		return {}
	if not valid_nation(nation):
		nation = "aethor"
	var members := {}
	if typeof(d.get("members")) == TYPE_DICTIONARY:
		for k in (d["members"] as Dictionary).keys():
			var mkey := str(k).strip_edges()
			if mkey.is_empty() or members.size() >= MAX_MEMBERS:
				continue
			var mval: Variant = (d["members"] as Dictionary)[k]
			if typeof(mval) != TYPE_DICTIONARY:
				continue
			var md: Dictionary = mval
			var role := str(md.get("role", "member"))
			if not VALID_ROLES.has(role):
				role = "member"
			members[mkey] = {
				"key": mkey,
				"name": CharacterRosterRules.sanitize_name(str(md.get("name", "Hero"))),
				"class": SkillData.normalize_class(str(md.get("class", "paladin"))),
				"role": role,
				"joined_at": maxi(0, int(md.get("joined_at", 0))),
			}
	if members.is_empty():
		return {}
	var leader_key := str(d.get("leader_key", ""))
	if not members.has(leader_key):
		leader_key = str(members.keys()[0])
	members[leader_key]["role"] = "leader"
	return {
		"id": gid,
		"name": gname,
		"tag": gtag,
		"nation": nation,
		"leader_key": leader_key,
		"created_at": maxi(0, int(d.get("created_at", 0))),
		"members": members,
		"motd": sanitize_motd(str(d.get("motd", ""))),
		"treasury": clampi(int(d.get("treasury", 0)), 0, MAX_TREASURY),
		"treasury_log": _sanitize_log(d.get("treasury_log", [])),
		"war_kills": maxi(0, int(d.get("war_kills", 0))),
		"tower_floor": maxi(0, int(d.get("tower_floor", 0))),
	}


static func sanitize_motd(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	if out.length() > MAX_MOTD_LEN:
		out = out.substr(0, MAX_MOTD_LEN).strip_edges()
	return out


static func _sanitize_log(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for e in (raw as Array):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = e
		out.append({
			"who": CharacterRosterRules.sanitize_name(str(d.get("who", "?"))),
			"delta": clampi(int(d.get("delta", 0)), -MAX_TREASURY, MAX_TREASURY),
			"at": maxi(0, int(d.get("at", 0))),
		})
	while out.size() > MAX_LOG_ENTRIES:
		out.remove_at(0)
	return out


static func sanitize_guilds(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in (raw as Dictionary).keys():
		var g := sanitize_guild((raw as Dictionary)[k], str(k))
		if not g.is_empty():
			out[str(g["id"])] = g
	return out


static func find_member_guild_id(guilds: Dictionary, member_key: String) -> String:
	for gid in guilds.keys():
		var g: Dictionary = guilds[gid]
		var members: Dictionary = g.get("members", {})
		if members.has(member_key):
			return str(gid)
	return ""


static func next_guild_id(guilds: Dictionary, now_unix: int = 0) -> String:
	var seq := 1
	while true:
		var cand := "g%d_%d" % [maxi(1, now_unix), seq] if now_unix > 0 else "g%d" % seq
		if not guilds.has(cand):
			return cand
		seq += 1
	return "g1"


static func create_guild(
	guilds: Dictionary,
	p_name: String,
	p_tag: String,
	nation: String,
	leader_key: String,
	leader_name: String,
	leader_class: String,
	gold: int,
	now_unix: int = 0
) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not find_member_guild_id(copy, leader_key).is_empty():
		return {"ok": false, "error": "already_in_guild", "guilds": copy}
	if not valid_nation(nation):
		return {"ok": false, "error": "invalid_nation", "guilds": copy}
	if gold < CREATE_FEE:
		return {"ok": false, "error": "insufficient_gold", "guilds": copy}
	var nc := validate_name(p_name)
	if not bool(nc["ok"]):
		return {"ok": false, "error": str(nc["error"]), "guilds": copy}
	var tc := validate_tag(p_tag)
	if not bool(tc["ok"]):
		return {"ok": false, "error": str(tc["error"]), "guilds": copy}
	var clean_name := str(nc["name"])
	var clean_tag := str(tc["tag"])
	for gid in copy.keys():
		var g: Dictionary = copy[gid]
		if str(g["name"]).to_lower() == clean_name.to_lower():
			return {"ok": false, "error": "guild_name_taken", "guilds": copy}
		if str(g["tag"]).to_upper() == clean_tag:
			return {"ok": false, "error": "guild_tag_taken", "guilds": copy}
	var new_id := next_guild_id(copy, now_unix)
	var guild := {
		"id": new_id,
		"name": clean_name,
		"tag": clean_tag,
		"nation": nation,
		"leader_key": leader_key,
		"created_at": maxi(0, now_unix),
		"members": {
			leader_key: {
				"key": leader_key,
				"name": CharacterRosterRules.sanitize_name(leader_name),
				"class": SkillData.normalize_class(leader_class),
				"role": "leader",
				"joined_at": maxi(0, now_unix),
			}
		},
	}
	copy[new_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild}


static func can_invite(guild: Dictionary, actor_key: String, target_nation: String) -> Dictionary:
	if guild.is_empty():
		return {"ok": false, "error": "no_guild"}
	var members: Dictionary = guild.get("members", {})
	if not members.has(actor_key):
		return {"ok": false, "error": "not_member"}
	var role := str((members[actor_key] as Dictionary).get("role", "member"))
	if role != "leader" and role != "officer":
		return {"ok": false, "error": "no_permission"}
	if members.size() >= MAX_MEMBERS:
		return {"ok": false, "error": "guild_full"}
	if target_nation != str(guild.get("nation", "")):
		return {"ok": false, "error": "wrong_nation"}
	return {"ok": true, "error": ""}


static func add_member(
	guilds: Dictionary,
	guild_id: String,
	member_key: String,
	member_name: String,
	member_class: String,
	member_nation: String,
	now_unix: int = 0
) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	if not find_member_guild_id(copy, member_key).is_empty():
		return {"ok": false, "error": "already_in_guild", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	if str(guild["nation"]) != member_nation:
		return {"ok": false, "error": "wrong_nation", "guilds": copy}
	var members: Dictionary = guild["members"]
	if members.size() >= MAX_MEMBERS:
		return {"ok": false, "error": "guild_full", "guilds": copy}
	members[member_key] = {
		"key": member_key,
		"name": CharacterRosterRules.sanitize_name(member_name),
		"class": SkillData.normalize_class(member_class),
		"role": "member",
		"joined_at": maxi(0, now_unix),
	}
	guild["members"] = members
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild}


static func set_role(guilds: Dictionary, guild_id: String, actor_key: String, target_key: String, new_role: String) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	if not VALID_ROLES.has(new_role):
		return {"ok": false, "error": "invalid_role", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	var members: Dictionary = guild["members"]
	if str(guild.get("leader_key", "")) != actor_key:
		return {"ok": false, "error": "no_permission", "guilds": copy}
	if not members.has(target_key) or target_key == actor_key:
		return {"ok": false, "error": "invalid_target", "guilds": copy}
	if new_role == "leader":
		members[actor_key]["role"] = "officer"
		members[target_key]["role"] = "leader"
		guild["leader_key"] = target_key
	else:
		members[target_key]["role"] = new_role
	guild["members"] = members
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild}


static func kick_member(guilds: Dictionary, guild_id: String, actor_key: String, target_key: String) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	var members: Dictionary = guild["members"]
	if not members.has(actor_key) or not members.has(target_key) or actor_key == target_key:
		return {"ok": false, "error": "invalid_target", "guilds": copy}
	var actor_role := str((members[actor_key] as Dictionary).get("role", "member"))
	var target_role := str((members[target_key] as Dictionary).get("role", "member"))
	var allowed := (actor_role == "leader") or (actor_role == "officer" and target_role == "member")
	if not allowed:
		return {"ok": false, "error": "no_permission", "guilds": copy}
	members.erase(target_key)
	guild["members"] = members
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild}


static func leave_guild(guilds: Dictionary, guild_id: String, actor_key: String) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	var members: Dictionary = guild["members"]
	if not members.has(actor_key):
		return {"ok": false, "error": "not_member", "guilds": copy}
	members.erase(actor_key)
	if members.is_empty():
		copy.erase(guild_id)
		return {"ok": true, "error": "", "guilds": copy, "disbanded": true}
	if str(guild.get("leader_key", "")) == actor_key:
		var successor := _pick_successor(members)
		members[successor]["role"] = "leader"
		guild["leader_key"] = successor
	guild["members"] = members
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "disbanded": false, "guild": guild}


static func disband_guild(guilds: Dictionary, guild_id: String, actor_key: String) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	if str(guild.get("leader_key", "")) != actor_key:
		return {"ok": false, "error": "no_permission", "guilds": copy}
	copy.erase(guild_id)
	return {"ok": true, "error": "", "guilds": copy}


static func _pick_successor(members: Dictionary) -> String:
	var best_key := ""
	var best_score := -1
	for k in members.keys():
		var m: Dictionary = members[k]
		var role_rank := 2 if str(m.get("role", "")) == "officer" else 1
		if role_rank > best_score:
			best_score = role_rank
			best_key = str(k)
	return best_key


## Message of the day. The leader and the officers write it.
static func set_motd(guilds: Dictionary, guild_id: String, actor_key: String, text: String) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	var members: Dictionary = guild["members"]
	if not members.has(actor_key):
		return {"ok": false, "error": "not_member", "guilds": copy}
	var role := str((members[actor_key] as Dictionary).get("role", "member"))
	if role != "leader" and role != "officer":
		return {"ok": false, "error": "no_permission", "guilds": copy}
	guild["motd"] = sanitize_motd(text)
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild}


## Any member can put gold in the treasury. The caller takes the gold from the
## wallet only when this returns ok. Player-to-guild gold is never taxed.
static func deposit(guilds: Dictionary, guild_id: String, actor_key: String, amount: int, now_unix: int = 0) -> Dictionary:
	return _move_treasury(guilds, guild_id, actor_key, amount, now_unix, true)


## Only the leader can take gold out of the treasury.
static func withdraw(guilds: Dictionary, guild_id: String, actor_key: String, amount: int, now_unix: int = 0) -> Dictionary:
	return _move_treasury(guilds, guild_id, actor_key, amount, now_unix, false)


static func _move_treasury(guilds: Dictionary, guild_id: String, actor_key: String, amount: int, now_unix: int, is_deposit: bool) -> Dictionary:
	var copy := sanitize_guilds(guilds)
	if not copy.has(guild_id):
		return {"ok": false, "error": "guild_not_found", "guilds": copy}
	var guild: Dictionary = copy[guild_id]
	var members: Dictionary = guild["members"]
	if not members.has(actor_key):
		return {"ok": false, "error": "not_member", "guilds": copy}
	if amount <= 0:
		return {"ok": false, "error": "invalid_amount", "guilds": copy}
	var cur := int(guild.get("treasury", 0))
	if is_deposit:
		if cur + amount > MAX_TREASURY:
			return {"ok": false, "error": "treasury_full", "guilds": copy}
	else:
		if str(guild.get("leader_key", "")) != actor_key:
			return {"ok": false, "error": "no_permission", "guilds": copy}
		if amount > cur:
			return {"ok": false, "error": "insufficient_treasury", "guilds": copy}
	var delta := amount if is_deposit else -amount
	guild["treasury"] = cur + delta
	var log: Array = guild.get("treasury_log", [])
	log.append({"who": str((members[actor_key] as Dictionary).get("name", "?")), "delta": delta, "at": maxi(0, now_unix)})
	guild["treasury_log"] = _sanitize_log(log)
	copy[guild_id] = guild
	return {"ok": true, "error": "", "guilds": copy, "guild": guild, "amount": amount}


static func add_war_kills(guilds: Dictionary, guild_id: String, kills: int) -> Dictionary:
	var copy := guilds.duplicate(true)
	if kills > 0 and copy.has(guild_id):
		(copy[guild_id] as Dictionary)["war_kills"] = int((copy[guild_id] as Dictionary).get("war_kills", 0)) + kills
	return copy


static func record_tower_floor(guilds: Dictionary, guild_id: String, floor_n: int) -> Dictionary:
	var copy := guilds.duplicate(true)
	if copy.has(guild_id) and floor_n > int((copy[guild_id] as Dictionary).get("tower_floor", 0)):
		(copy[guild_id] as Dictionary)["tower_floor"] = floor_n
	return copy


## Guild ranking: more War kills first, then the higher Tower floor, then the
## name. Returns at most `limit` rows of {id, name, tag, nation, members, war_kills, tower_floor}.
static func leaderboard(guilds: Dictionary, limit: int = 10) -> Array:
	var rows: Array = []
	for gid in guilds.keys():
		var g: Dictionary = guilds[gid]
		rows.append({
			"id": str(gid),
			"name": str(g.get("name", "")),
			"tag": str(g.get("tag", "")),
			"nation": str(g.get("nation", "aethor")),
			"members": (g.get("members", {}) as Dictionary).size(),
			"war_kills": int(g.get("war_kills", 0)),
			"tower_floor": int(g.get("tower_floor", 0)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["war_kills"]) != int(b["war_kills"]):
			return int(a["war_kills"]) > int(b["war_kills"])
		if int(a["tower_floor"]) != int(b["tower_floor"]):
			return int(a["tower_floor"]) > int(b["tower_floor"])
		return str(a["name"]).to_lower() < str(b["name"]).to_lower())
	if rows.size() > limit:
		rows.resize(maxi(0, limit))
	return rows
