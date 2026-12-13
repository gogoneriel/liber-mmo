class_name PartyRules
extends RefCounted
## Pure static rules for a mixed-nation party of up to six.
## War frames hide. Shared Tower is open entry; parties are optional inside.
## No scene tree, no disk I/O, no network.

const MAX_MEMBERS := 6
const SHARED_PORT := 7778
const PVP_PORT := 7779
## Legacy aliases so older callers and tests still compile.
const PORT_START := SHARED_PORT
const PORT_COUNT := 2
const NATIONS := ["aethor", "drakhar", "uni"]


static func frames_visible(in_tower: bool, phase: String) -> bool:
	if in_tower:
		return true
	return phase == "aguardando"


static func room_number(port: int) -> int:
	if port == SHARED_PORT:
		return 1
	if port == PVP_PORT:
		return 2
	return 0


static func valid_port(port: int) -> bool:
	return port == SHARED_PORT or port == PVP_PORT


static func is_pvp_port(port: int) -> bool:
	return port == PVP_PORT


static func is_same_nation(party: Dictionary) -> bool:
	var members: Dictionary = party.get("members", {})
	var seen := ""
	for k in members.keys():
		var m: Dictionary = members[k]
		var nat := str(m.get("nation", "aethor"))
		if seen.is_empty():
			seen = nat
		elif nat != seen:
			return false
	return true


static func sanitize(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var src: Dictionary = raw
	for k in src.keys():
		var party := _sanitize_party(src[k], str(k))
		if not party.is_empty():
			out[str(party["id"])] = party
	return out


static func find_member_party_id(parties: Dictionary, member_key: String) -> String:
	var key := member_key.strip_edges()
	if key.is_empty():
		return ""
	for pid in parties.keys():
		var members: Dictionary = (parties[pid] as Dictionary).get("members", {})
		if members.has(key):
			return str(pid)
	return ""


static func find_port_party_id(parties: Dictionary, port: int) -> String:
	if not valid_port(port):
		return ""
	for pid in parties.keys():
		if int((parties[pid] as Dictionary).get("room_port", 0)) == port:
			return str(pid)
	return ""


static func invite(
	parties: Dictionary,
	actor_key: String,
	actor_name: String,
	actor_nation: String,
	actor_class: String,
	target_key: String,
	target_name: String,
	target_nation: String,
	target_class: String,
	now_unix: int = 0,
	same_nation_only: bool = false
) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	if ak.is_empty() or tk.is_empty():
		return {"ok": false, "error": "friend_unknown", "parties": copy}
	if ak == tk:
		return {"ok": false, "error": "party_self", "parties": copy}
	if same_nation_only:
		var an := actor_nation if NATIONS.has(actor_nation) else "aethor"
		var tn := target_nation if NATIONS.has(target_nation) else "aethor"
		if an != tn:
			return {"ok": false, "error": "party_pvp_same_nation", "parties": copy}
	if not find_member_party_id(copy, tk).is_empty():
		return {"ok": false, "error": "already_in_party", "parties": copy}
	var pid := find_member_party_id(copy, ak)
	var party := {}
	if pid.is_empty():
		pid = _next_id(copy, now_unix)
		party = {
			"id": pid,
			"leader_key": ak,
			"created_at": maxi(0, now_unix),
			"room_port": 0,
			"members": {
				ak: _member(ak, actor_name, actor_nation, actor_class, now_unix),
			},
			"invites": {},
		}
		copy[pid] = party
	else:
		party = copy[pid]
		if str(party.get("leader_key", "")) != ak:
			return {"ok": false, "error": "no_permission", "parties": copy}
	var members: Dictionary = party["members"]
	if members.size() >= MAX_MEMBERS:
		return {"ok": false, "error": "party_full", "parties": copy}
	_clear_invites_for(copy, tk)
	party = copy[pid]
	var invites: Dictionary = party["invites"]
	invites[tk] = _member(tk, target_name, target_nation, target_class, now_unix)
	(invites[tk] as Dictionary)["from_key"] = ak
	return {"ok": true, "error": "", "parties": copy, "party": party}


static func accept(
	parties: Dictionary,
	actor_key: String,
	party_id: String,
	actor_name: String,
	actor_nation: String,
	actor_class: String,
	now_unix: int = 0,
	same_nation_only: bool = false
) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	if not copy.has(party_id):
		return {"ok": false, "error": "no_party", "parties": copy}
	if not find_member_party_id(copy, ak).is_empty():
		return {"ok": false, "error": "already_in_party", "parties": copy}
	var party: Dictionary = copy[party_id]
	var invites: Dictionary = party["invites"]
	if not invites.has(ak):
		return {"ok": false, "error": "friend_unknown", "parties": copy}
	var members: Dictionary = party["members"]
	if members.size() >= MAX_MEMBERS:
		return {"ok": false, "error": "party_full", "parties": copy}
	if same_nation_only:
		var an := actor_nation if NATIONS.has(actor_nation) else "aethor"
		for mk in members.keys():
			if str((members[mk] as Dictionary).get("nation", "aethor")) != an:
				return {"ok": false, "error": "party_pvp_same_nation", "parties": copy}
	invites.erase(ak)
	_clear_invites_for(copy, ak)
	party = copy[party_id]
	members = party["members"]
	members[ak] = _member(ak, actor_name, actor_nation, actor_class, now_unix)
	return {"ok": true, "error": "", "parties": copy, "party": party}


static func decline(parties: Dictionary, actor_key: String, party_id: String) -> Dictionary:
	var copy := sanitize(parties)
	if copy.has(party_id):
		var invites: Dictionary = (copy[party_id] as Dictionary)["invites"]
		invites.erase(actor_key.strip_edges())
	return {"ok": true, "error": "", "parties": copy}


static func kick(parties: Dictionary, actor_key: String, target_key: String) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	var pid := find_member_party_id(copy, ak)
	if pid.is_empty():
		return {"ok": false, "error": "no_party", "parties": copy}
	var party: Dictionary = copy[pid]
	if str(party.get("leader_key", "")) != ak:
		return {"ok": false, "error": "no_permission", "parties": copy}
	if ak == tk:
		return {"ok": false, "error": "invalid_target", "parties": copy}
	var members: Dictionary = party["members"]
	if not members.has(tk):
		return {"ok": false, "error": "invalid_target", "parties": copy}
	members.erase(tk)
	if members.is_empty():
		copy.erase(pid)
		return {"ok": true, "error": "", "parties": copy, "disbanded": true}
	return {"ok": true, "error": "", "parties": copy, "disbanded": false, "party": party}


static func leave(parties: Dictionary, actor_key: String) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var pid := find_member_party_id(copy, ak)
	if pid.is_empty():
		return {"ok": false, "error": "no_party", "parties": copy}
	var party: Dictionary = copy[pid]
	var members: Dictionary = party["members"]
	members.erase(ak)
	if members.is_empty():
		copy.erase(pid)
		return {"ok": true, "error": "", "parties": copy, "disbanded": true}
	if str(party.get("leader_key", "")) == ak:
		var successor := _oldest_key(members)
		party["leader_key"] = successor
	return {"ok": true, "error": "", "parties": copy, "disbanded": false, "party": party}


static func promote(parties: Dictionary, actor_key: String, target_key: String) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	var pid := find_member_party_id(copy, ak)
	if pid.is_empty():
		return {"ok": false, "error": "no_party", "parties": copy}
	var party: Dictionary = copy[pid]
	if str(party.get("leader_key", "")) != ak:
		return {"ok": false, "error": "no_permission", "parties": copy}
	var members: Dictionary = party["members"]
	if ak == tk or not members.has(tk):
		return {"ok": false, "error": "invalid_target", "parties": copy}
	party["leader_key"] = tk
	return {"ok": true, "error": "", "parties": copy, "party": party}


static func disband(parties: Dictionary, actor_key: String) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var pid := find_member_party_id(copy, ak)
	if pid.is_empty():
		return {"ok": false, "error": "no_party", "parties": copy}
	var party: Dictionary = copy[pid]
	if str(party.get("leader_key", "")) != ak:
		return {"ok": false, "error": "no_permission", "parties": copy}
	var former_members: Array = []
	for mk in (party["members"] as Dictionary).keys():
		former_members.append(str(mk))
	copy.erase(pid)
	return {"ok": true, "error": "", "parties": copy, "former_members": former_members}


## Leader marks the party ready for the PvE (7778) or PvP (7779) Tower. Solo leaders OK.
static func reserve_room(parties: Dictionary, actor_key: String, port: int = SHARED_PORT) -> Dictionary:
	var copy := sanitize(parties)
	var ak := actor_key.strip_edges()
	var pid := find_member_party_id(copy, ak)
	if pid.is_empty():
		return {"ok": false, "error": "no_party", "parties": copy, "port": 0}
	if not valid_port(port):
		return {"ok": false, "error": "tower_closed", "parties": copy, "port": 0}
	var party: Dictionary = copy[pid]
	if str(party.get("leader_key", "")) != ak:
		return {"ok": false, "error": "no_permission", "parties": copy, "port": 0}
	if is_pvp_port(port) and not is_same_nation(party):
		return {"ok": false, "error": "party_pvp_same_nation", "parties": copy, "port": 0}
	party["room_port"] = port
	return {"ok": true, "error": "", "parties": copy, "port": port, "party": party}


static func release_port(parties: Dictionary, port: int) -> Dictionary:
	var copy := sanitize(parties)
	if not valid_port(port):
		return copy
	for pid in copy.keys():
		var party: Dictionary = copy[pid]
		if int(party.get("room_port", 0)) == port:
			party["room_port"] = 0
	return copy


## Shared Tower register gate: open entry on PvE (7778) or PvP (7779).
## PvP Tower enforces same-nation parties; solo climbers enter freely.
static func admission(parties: Dictionary, port: int, member_key: String) -> Dictionary:
	var copy := sanitize(parties)
	if not valid_port(port):
		return {"ok": false, "error": "tower_closed", "parties": copy, "claim": false}
	var key := member_key.strip_edges()
	var pid := find_member_party_id(copy, key)
	if pid.is_empty():
		return {"ok": true, "error": "", "parties": copy, "claim": false}
	var party: Dictionary = copy[pid]
	if is_pvp_port(port) and not is_same_nation(party):
		return {"ok": false, "error": "tower_pvp_mixed_party", "parties": copy, "claim": false}
	var reserved := int(party.get("room_port", 0))
	var is_leader := str(party.get("leader_key", "")) == key
	if reserved != port and is_leader:
		party["room_port"] = port
		return {"ok": true, "error": "", "parties": copy, "claim": true}
	return {"ok": true, "error": "", "parties": copy, "claim": false}


static func can_join_room(parties: Dictionary, port: int, member_key: String) -> Dictionary:
	var gate := admission(parties, port, member_key)
	return {"ok": bool(gate["ok"]), "error": str(gate["error"])}


static func _member(key: String, p_name: String, nation: String, class_code: String, now_unix: int) -> Dictionary:
	var clean_name := CharacterRosterRules.sanitize_name(p_name)
	if clean_name.length() < CharacterRosterRules.MIN_NAME_LEN:
		clean_name = "Hero"
	var clean_nation := nation if NATIONS.has(nation) else "aethor"
	return {
		"key": key,
		"name": clean_name,
		"nation": clean_nation,
		"class": SkillData.normalize_class(class_code),
		"joined_at": maxi(0, now_unix),
		"from_key": "",
	}


static func _sanitize_party(raw: Variant, fallback_id: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var pid := str(d.get("id", fallback_id)).strip_edges()
	if pid.is_empty():
		return {}
	var members := {}
	if typeof(d.get("members")) == TYPE_DICTIONARY:
		for k in (d["members"] as Dictionary).keys():
			if members.size() >= MAX_MEMBERS:
				break
			var key := str(k).strip_edges()
			var val: Variant = (d["members"] as Dictionary)[k]
			if key.is_empty() or typeof(val) != TYPE_DICTIONARY:
				continue
			var md: Dictionary = val
			members[key] = _member(
				key,
				str(md.get("name", "Hero")),
				str(md.get("nation", "aethor")),
				str(md.get("class", "paladin")),
				int(md.get("joined_at", 0))
			)
	if members.is_empty():
		return {}
	var leader := str(d.get("leader_key", ""))
	if not members.has(leader):
		leader = _oldest_key(members)
	var invites := {}
	if typeof(d.get("invites")) == TYPE_DICTIONARY:
		for k in (d["invites"] as Dictionary).keys():
			var key := str(k).strip_edges()
			var val: Variant = (d["invites"] as Dictionary)[k]
			if key.is_empty() or members.has(key) or typeof(val) != TYPE_DICTIONARY:
				continue
			var md: Dictionary = val
			var row := _member(key, str(md.get("name", "Hero")), str(md.get("nation", "aethor")), str(md.get("class", "paladin")), int(md.get("since", md.get("joined_at", 0))))
			row["from_key"] = str(md.get("from_key", leader))
			invites[key] = row
	var port := int(d.get("room_port", 0))
	if not valid_port(port):
		port = 0
	return {
		"id": pid,
		"leader_key": leader,
		"created_at": maxi(0, int(d.get("created_at", 0))),
		"room_port": port,
		"members": members,
		"invites": invites,
	}


static func _clear_invites_for(parties: Dictionary, target_key: String) -> void:
	for pid in parties.keys():
		var invites: Dictionary = (parties[pid] as Dictionary)["invites"]
		invites.erase(target_key)


static func _oldest_key(members: Dictionary) -> String:
	var best := ""
	var best_at := 0
	for k in members.keys():
		var at := int((members[k] as Dictionary).get("joined_at", 0))
		var key := str(k)
		if best.is_empty() or at < best_at or (at == best_at and key < best):
			best = key
			best_at = at
	return best


static func _next_id(parties: Dictionary, now_unix: int) -> String:
	var seq := 1
	while true:
		var cand := "p%d_%d" % [maxi(1, now_unix), seq] if now_unix > 0 else "p%d" % seq
		if not parties.has(cand):
			return cand
		seq += 1
	return "p1"
