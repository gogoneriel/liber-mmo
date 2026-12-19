class_name AuditRules
extends RefCounted
## Pure static rules for the MMORPG audit ledger, player activity log, and
## live/offline GM recovery actions.
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const AUDIT_PREFIX := "LIBER_AUDIT "
const MAX_ACTIVITY_ENTRIES := 40
const MAX_REASON_LEN := 200
const MAX_ACTOR_LEN := 64
const MAX_NOTICE_LEN := 240
const MAX_GOLD := 99999

const EVENT_KINDS := [
	"level_change",
	"gold_change",
	"item_change",
	"relic_change",
	"currency_change",
	"zone_transfer",
	"char_lifecycle",
	"gm_action",
	"bug_report",
]

const GM_ACTION_TYPES := [
	"set_level_exp",
	"adjust_gold",
	"adjust_shards_safeguards",
	"grant_item",
	"remove_item",
	"grant_relic",
	"remove_relic",
	"set_best_floor",
	"rename_character",
	"change_nation",
	"rollback_snapshot",
	"send_notice",
	"castle_war_status",
	"castle_war_start",
	"castle_war_end",
	"castle_war_set_box",
	"castle_war_set_champion",
]

const SERVER_WIDE_GM_ACTIONS := [
	"castle_war_status",
	"castle_war_start",
	"castle_war_end",
	"castle_war_set_box",
	"castle_war_set_champion",
]


static func is_server_wide_gm_action(action_type: String) -> bool:
	return SERVER_WIDE_GM_ACTIONS.has(action_type.strip_edges().to_lower())


static func sanitize_text(raw: Variant, max_len: int) -> String:
	var s := str(raw).replace("\r", " ").replace("\n", " ").strip_edges()
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	if out.length() > max_len:
		out = out.substr(0, max_len).strip_edges()
	return out


static func normalize_kind(raw: String) -> String:
	var k := raw.strip_edges().to_lower()
	return k if EVENT_KINDS.has(k) else "char_lifecycle"


static func build_event(
	ts_unix: int,
	server_port: int,
	account_key: String,
	char_id: String,
	char_name: String,
	kind: String,
	reason: String,
	delta: Dictionary = {},
	after: Dictionary = {}
) -> Dictionary:
	return {
		"ts": maxi(0, ts_unix),
		"port": maxi(0, server_port),
		"account_key": sanitize_text(account_key, 64),
		"char_id": sanitize_text(char_id, 48),
		"char_name": sanitize_text(char_name, 32),
		"kind": normalize_kind(kind),
		"reason": sanitize_text(reason, MAX_REASON_LEN),
		"delta": delta.duplicate(true) if typeof(delta) == TYPE_DICTIONARY else {},
		"after": after.duplicate(true) if typeof(after) == TYPE_DICTIONARY else {},
	}


static func format_log_line(event: Dictionary) -> String:
	return AUDIT_PREFIX + JSON.stringify(event)


static func make_activity_entry(
	ts_unix: int,
	kind: String,
	summary: String,
	details: Dictionary = {}
) -> Dictionary:
	return {
		"ts": maxi(0, ts_unix),
		"kind": normalize_kind(kind),
		"summary": sanitize_text(summary, 180),
		"details": details.duplicate(true) if typeof(details) == TYPE_DICTIONARY else {},
	}


static func append_activity(entries: Variant, entry: Dictionary, max_entries: int = MAX_ACTIVITY_ENTRIES) -> Array:
	var out: Array = []
	if typeof(entries) == TYPE_ARRAY:
		for item in (entries as Array):
			if typeof(item) == TYPE_DICTIONARY:
				out.append((item as Dictionary).duplicate(true))
	out.append(entry.duplicate(true))
	var cap := maxi(1, max_entries)
	while out.size() > cap:
		out.remove_at(0)
	return out


static func slot_summary(slot: Dictionary) -> Dictionary:
	var clean := CharacterRosterRules.sanitize_slot(slot, str(slot.get("id", "c1")))
	var eq: Dictionary = clean.get("equipment", {})
	var equipped_count := 0
	for k in eq.keys():
		if typeof(eq[k]) == TYPE_DICTIONARY and not (eq[k] as Dictionary).is_empty():
			equipped_count += 1
	return {
		"faction": str(clean.get("faction", "aethor")),
		"level": int(clean.get("level", 1)),
		"exp": int(clean.get("exp", 0)),
		"gold": int(clean.get("gold", 0)),
		"eth_shards": int(clean.get("eth_shards", 0)),
		"safeguards": int(clean.get("safeguards", 0)),
		"best_floor": int(clean.get("best_floor", 0)),
		"zone_id": str(clean.get("zone_id", ZoneRules.ZONE_CASTLE)),
		"equipped_count": equipped_count,
		"bag_count": (clean.get("inventory", []) as Array).size(),
		"eth_equipped": (clean.get("eth_equipped", {}) as Dictionary).duplicate(true),
		"eth_spares_count": (clean.get("eth_spares", []) as Array).size(),
	}


static func validate_gm_action(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalid_payload", "action": {}}
	var d: Dictionary = raw
	var action_id := sanitize_text(d.get("action_id", ""), 64)
	if action_id.is_empty():
		return {"ok": false, "error": "missing_action_id", "action": {}}
	var action_type := str(d.get("type", "")).strip_edges().to_lower()
	if not GM_ACTION_TYPES.has(action_type):
		return {"ok": false, "error": "unknown_action_type", "action": {}}
	var server_wide := is_server_wide_gm_action(action_type)
	var account_key := sanitize_text(d.get("account_key", ""), 64)
	if account_key.is_empty():
		if server_wide:
			account_key = "__server__"
		else:
			return {"ok": false, "error": "missing_account_key", "action": {}}
	var char_id := sanitize_text(d.get("char_id", ""), 48)
	if char_id.is_empty():
		if server_wide:
			char_id = "__castle_war__"
		else:
			return {"ok": false, "error": "missing_char_id", "action": {}}
	var reason := sanitize_text(d.get("reason", ""), MAX_REASON_LEN)
	if reason.length() < 3:
		return {"ok": false, "error": "reason_required", "action": {}}
	var gm_actor := sanitize_text(d.get("gm_actor", "gm"), MAX_ACTOR_LEN)
	if gm_actor.is_empty():
		gm_actor = "gm"
	var params: Dictionary = d.get("params", {}) if typeof(d.get("params")) == TYPE_DICTIONARY else {}
	var status := str(d.get("status", "pending")).strip_edges().to_lower()
	if status.is_empty():
		status = "pending"
	var clean := {
		"action_id": action_id,
		"account_key": account_key,
		"char_id": char_id,
		"type": action_type,
		"reason": reason,
		"gm_actor": gm_actor,
		"params": params.duplicate(true),
		"status": status,
		"created_at": maxi(0, int(d.get("created_at", 0))),
		"applied_at": maxi(0, int(d.get("applied_at", 0))),
		"applied_port": maxi(0, int(d.get("applied_port", 0))),
		"result_error": sanitize_text(d.get("result_error", ""), 160),
		"result_summary": sanitize_text(d.get("result_summary", ""), 200),
	}
	return {"ok": true, "error": "", "action": clean}


static func _next_unique_uid(inventory: Array, base_uid: String) -> String:
	var used := {}
	for entry in inventory:
		if typeof(entry) == TYPE_DICTIONARY:
			used[str((entry as Dictionary).get("uid", ""))] = true
	var cand := base_uid.substr(0, 40)
	var seq := 1
	while used.has(cand) or cand.is_empty():
		cand = ("%s_%d" % [base_uid.substr(0, 32), seq]).substr(0, 40)
		seq += 1
	return cand


static func apply_action_to_slot(slot: Dictionary, raw_action: Dictionary) -> Dictionary:
	var checked := validate_gm_action(raw_action)
	if not bool(checked.get("ok", false)):
		return {
			"ok": false,
			"error": str(checked.get("error", "invalid_action")),
			"slot": slot.duplicate(true),
			"before": {},
			"after": {},
			"summary": "",
			"notice_text": "",
		}
	var action: Dictionary = checked["action"]
	var char_id := str(slot.get("id", action["char_id"]))
	var next := CharacterRosterRules.sanitize_slot(slot, char_id)
	var before := slot_summary(next)
	var atype := str(action["type"])
	var params: Dictionary = action["params"]
	var summary := ""
	var notice_text := ""

	match atype:
		"set_level_exp":
			var target_lvl := clampi(int(params.get("level", next["level"])), 1, LevelRules.MAX_LEVEL)
			var target_exp := maxi(0, int(params.get("exp", 0)))
			if target_lvl >= LevelRules.MAX_LEVEL:
				target_exp = 0
			else:
				var cap := maxi(0, LevelRules.xp_to_next(target_lvl) - 1)
				target_exp = mini(target_exp, cap)
			next["level"] = target_lvl
			next["exp"] = target_exp
			next["tower_level"] = target_lvl
			next["tower_exp"] = target_exp
			summary = "Level %d -> %d (XP %d)" % [int(before["level"]), target_lvl, target_exp]
			notice_text = "GM restored %s to Lv %d (%s)" % [str(next["name"]), target_lvl, str(action["reason"])]

		"adjust_gold":
			var mode := str(params.get("mode", "delta")).strip_edges().to_lower()
			var amount := int(params.get("amount", 0))
			var cur := int(next["gold"])
			var updated := clampi(amount if mode == "set" else cur + amount, 0, MAX_GOLD)
			next["gold"] = updated
			summary = "Gold %d -> %d" % [cur, updated]
			notice_text = "GM updated gold to %d (%s)" % [updated, str(action["reason"])]

		"adjust_shards_safeguards":
			var mode := str(params.get("mode", "delta")).strip_edges().to_lower()
			var cur_shards := int(next["eth_shards"])
			var cur_sg := int(next["safeguards"])
			var next_shards := cur_shards
			var next_sg := cur_sg
			if params.has("eth_shards"):
				var v := int(params["eth_shards"])
				next_shards = clampi(v if mode == "set" else cur_shards + v, 0, EthRelicRules.SHARDS_CAP)
			if params.has("safeguards"):
				var v2 := int(params["safeguards"])
				next_sg = clampi(v2 if mode == "set" else cur_sg + v2, 0, EthRelicRules.SAFEGUARD_CAP)
			next["eth_shards"] = next_shards
			next["safeguards"] = next_sg
			summary = "ETH Shards %d->%d, SLETH %d->%d" % [cur_shards, next_shards, cur_sg, next_sg]
			notice_text = "GM updated currencies: %s (%s)" % [summary, str(action["reason"])]

		"grant_item":
			var kind := str(params.get("kind", "gear")).strip_edges().to_lower()
			var item_id := str(params.get("item_id", "")).strip_edges()
			if kind == "gear":
				if not ItemRules.known_gear(item_id):
					return _fail_result(next, before, "unknown_gear_id")
				var inv: Array = (next.get("inventory", []) as Array).duplicate(true)
				if inv.size() >= ItemRules.MAX_BAG_ITEMS:
					return _fail_result(next, before, "bag_full")
				var rarity := ItemRules.normalize_rarity(str(params.get("rarity", "common")))
				var raw_uid := sanitize_text(params.get("uid", "gm_%s_%s" % [action["action_id"], item_id]), 40)
				var uid := _next_unique_uid(inv, raw_uid)
				var item := ItemRules.make_item(item_id, rarity, uid)
				inv.append(item)
				next["inventory"] = inv
				summary = "Granted %s (%s)" % [ItemRules.item_name(item), rarity]
				notice_text = "GM granted item: %s (%s)" % [ItemRules.item_name(item), str(action["reason"])]
			elif kind == "material":
				if not ItemRules.known_material(item_id):
					return _fail_result(next, before, "unknown_material_id")
				var qty := maxi(1, int(params.get("qty", 1)))
				var mats: Dictionary = (next.get("materials", {}) as Dictionary).duplicate(true)
				var prev := int(mats.get(item_id, 0))
				mats[item_id] = clampi(prev + qty, 0, ItemRules.MAX_MATERIAL_STACK)
				next["materials"] = mats
				summary = "Granted %dx %s" % [qty, ItemRules.material_name(item_id)]
				notice_text = "GM granted %dx %s (%s)" % [qty, ItemRules.material_name(item_id), str(action["reason"])]
			elif kind == "potion":
				if not PotionRules.known(item_id):
					return _fail_result(next, before, "unknown_potion_id")
				var qty := maxi(1, int(params.get("qty", 1)))
				var pots: Dictionary = (next.get("potions", {}) as Dictionary).duplicate(true)
				var prev := int(pots.get(item_id, 0))
				pots[item_id] = clampi(prev + qty, 0, 999)
				next["potions"] = pots
				summary = "Granted %dx potion %s" % [qty, item_id]
				notice_text = "GM granted %dx %s potion (%s)" % [qty, item_id, str(action["reason"])]
			else:
				return _fail_result(next, before, "unknown_item_kind")

		"remove_item":
			var kind := str(params.get("kind", "gear")).strip_edges().to_lower()
			if kind == "gear":
				var uid := str(params.get("uid", "")).strip_edges()
				var item_id := str(params.get("item_id", "")).strip_edges()
				var removed := false
				var inv: Array = (next.get("inventory", []) as Array).duplicate(true)
				for i in inv.size():
					var row: Dictionary = inv[i]
					if (not uid.is_empty() and str(row.get("uid", "")) == uid) or (uid.is_empty() and not item_id.is_empty() and str(row.get("item_id", "")) == item_id):
						summary = "Removed bag gear %s" % ItemRules.item_name(row)
						inv.remove_at(i)
						removed = true
						break
				if removed:
					next["inventory"] = inv
				else:
					var eq: Dictionary = (next.get("equipment", {}) as Dictionary).duplicate(true)
					for eq_slot in ItemRules.EQUIP_SLOTS:
						var row: Dictionary = eq.get(eq_slot, {})
						if row.is_empty():
							continue
						if (not uid.is_empty() and str(row.get("uid", "")) == uid) or (uid.is_empty() and not item_id.is_empty() and str(row.get("item_id", "")) == item_id):
							summary = "Removed equipped %s" % ItemRules.item_name(row)
							eq[eq_slot] = {}
							removed = true
							break
					if not removed:
						return _fail_result(next, before, "item_not_found")
					next["equipment"] = eq
				notice_text = "GM adjusted inventory: %s (%s)" % [summary, str(action["reason"])]
			elif kind == "material":
				var item_id := str(params.get("item_id", "")).strip_edges()
				var qty := maxi(1, int(params.get("qty", 1)))
				var mats: Dictionary = (next.get("materials", {}) as Dictionary).duplicate(true)
				if not mats.has(item_id):
					return _fail_result(next, before, "material_not_found")
				var rem := maxi(0, int(mats[item_id]) - qty)
				if rem <= 0:
					mats.erase(item_id)
				else:
					mats[item_id] = rem
				next["materials"] = mats
				summary = "Removed %dx %s" % [qty, ItemRules.material_name(item_id)]
				notice_text = "GM adjusted materials: %s (%s)" % [summary, str(action["reason"])]
			elif kind == "potion":
				var item_id := str(params.get("item_id", "")).strip_edges()
				var qty := maxi(1, int(params.get("qty", 1)))
				var pots: Dictionary = (next.get("potions", {}) as Dictionary).duplicate(true)
				if not pots.has(item_id):
					return _fail_result(next, before, "potion_not_found")
				var rem := maxi(0, int(pots[item_id]) - qty)
				if rem <= 0:
					pots.erase(item_id)
				else:
					pots[item_id] = rem
				next["potions"] = pots
				summary = "Removed %dx potion %s" % [qty, item_id]
				notice_text = "GM adjusted potions: %s (%s)" % [summary, str(action["reason"])]
			else:
				return _fail_result(next, before, "unknown_item_kind")

		"grant_relic":
			var refine := clampi(int(params.get("refine", 0)), 0, EthRelicRules.MAX_REFINE)
			var element := str(params.get("element", "")).strip_edges().to_lower()
			var sleth := maxi(0, int(params.get("sleth", 0)))
			var relic := EthRelicRules.new_relic(refine, element, sleth)
			var target := str(params.get("target", "spare")).strip_edges().to_lower()
			var spares: Array = (next.get("eth_spares", []) as Array).duplicate(true)
			if target == "equipped":
				var prev_eq: Dictionary = next.get("eth_equipped", {})
				if EthRelicRules.has_relic(prev_eq) and spares.size() < EthRelicRules.MAX_SPARES:
					spares.append(prev_eq.duplicate(true))
				next["eth_equipped"] = relic
				next["eth_spares"] = spares
			else:
				if spares.size() >= EthRelicRules.MAX_SPARES:
					return _fail_result(next, before, "eth_spares_full")
				spares.append(relic)
				next["eth_spares"] = spares
			var el_tag := (" " + str(relic["element"])) if not str(relic.get("element", "")).is_empty() else ""
			summary = "Granted +%d%s ETH Relic (%s)" % [refine, el_tag, target]
			notice_text = "GM granted +%d%s Ethereum Relic (%s)" % [refine, el_tag, str(action["reason"])]

		"remove_relic":
			var target := str(params.get("target", "spare")).strip_edges().to_lower()
			if target == "equipped":
				if not EthRelicRules.has_relic(next.get("eth_equipped", {})):
					return _fail_result(next, before, "relic_not_found")
				next["eth_equipped"] = {}
				summary = "Removed equipped ETH Relic"
			else:
				var idx := int(params.get("index", 0))
				var spares: Array = (next.get("eth_spares", []) as Array).duplicate(true)
				if idx < 0 or idx >= spares.size():
					return _fail_result(next, before, "relic_index_out_of_range")
				spares.remove_at(idx)
				next["eth_spares"] = spares
				summary = "Removed spare ETH Relic #%d" % idx
			notice_text = "GM adjusted ETH Relics: %s (%s)" % [summary, str(action["reason"])]

		"set_best_floor":
			var fl := clampi(int(params.get("best_floor", next["best_floor"])), 0, 999)
			var prev_fl := int(next["best_floor"])
			next["best_floor"] = fl
			summary = "Best Floor %d -> %d" % [prev_fl, fl]
			notice_text = "GM updated Best Floor to %d (%s)" % [fl, str(action["reason"])]

		"rename_character":
			var new_name := CharacterRosterRules.sanitize_name(str(params.get("name", "")))
			if new_name.is_empty():
				return _fail_result(next, before, "invalid_name")
			var prev_name := str(next.get("name", "Hero"))
			next["name"] = new_name
			summary = "Name '%s' -> '%s'" % [prev_name, new_name]
			notice_text = "GM renamed character to %s (%s)" % [new_name, str(action["reason"])]

		"change_nation":
			var raw_faction := str(params.get("faction", params.get("nation", ""))).strip_edges().to_lower()
			if not CharacterRosterRules.VALID_FACTIONS.has(raw_faction):
				return _fail_result(next, before, "invalid_nation")
			var prev_faction := CharacterRosterRules.normalize_faction(str(next.get("faction", "aethor")))
			if raw_faction == prev_faction:
				return _fail_result(next, before, "same_nation")
			next["faction"] = raw_faction
			if not str(next.get("guild_id", "")).is_empty():
				next["guild_id"] = ""
			summary = "Nation %s -> %s" % [_nation_label(prev_faction), _nation_label(raw_faction)]
			notice_text = "GM changed nation to %s (%s)" % [_nation_label(raw_faction), str(action["reason"])]

		"rollback_snapshot":
			var snap: Variant = params.get("snapshot", {})
			if typeof(snap) != TYPE_DICTIONARY or (snap as Dictionary).is_empty():
				return _fail_result(next, before, "missing_snapshot")
			var restored := CharacterRosterRules.sanitize_slot(snap, char_id)
			restored["id"] = char_id
			if int(restored.get("created_at", 0)) <= 0:
				restored["created_at"] = int(next.get("created_at", 0))
			next = restored
			summary = "Rolled back %s to Lv %d / %d gold snapshot" % [
				str(next["name"]),
				int(next["level"]),
				int(next["gold"]),
			]
			notice_text = "GM restored %s from backup snapshot (%s)" % [str(next["name"]), str(action["reason"])]

		"send_notice":
			var msg := sanitize_text(params.get("message", action["reason"]), MAX_NOTICE_LEN)
			if msg.is_empty():
				msg = str(action["reason"])
			summary = "Notice sent: %s" % msg.substr(0, 120)
			notice_text = msg

	var clean_after := CharacterRosterRules.sanitize_slot(next, char_id)
	return {
		"ok": true,
		"error": "",
		"slot": clean_after,
		"before": before,
		"after": slot_summary(clean_after),
		"summary": summary,
		"notice_text": sanitize_text(notice_text, MAX_NOTICE_LEN),
	}


static func _nation_label(code: String) -> String:
	match code:
		"drakhar":
			return "Rocket"
		"aethor":
			return "Arbone"
		"uni":
			return "Uni"
		_:
			return code


static func _fail_result(slot: Dictionary, before: Dictionary, err: String) -> Dictionary:
	return {
		"ok": false,
		"error": err,
		"slot": slot,
		"before": before,
		"after": before,
		"summary": "",
		"notice_text": "",
	}
