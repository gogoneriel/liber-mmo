class_name CharacterRosterRules
extends RefCounted
## Pure static rules for the 6-character account roster.
## Enforces slot limit (up to 6 per account), character name validation,
## per-character progression schema, and exact-name delete confirmation.
## No scene tree, no disk I/O, no network.

const MAX_SLOTS := 6
const MIN_NAME_LEN := 3
const MAX_NAME_LEN := 16
const VALID_FACTIONS := ["aethor", "drakhar", "uni"]


static func account_key(wallet: String, fallback_name: String = "local") -> String:
	var w := wallet.strip_edges().to_lower()
	if not w.is_empty():
		var clean_w := _alnum_only(w)
		if not clean_w.is_empty():
			return "w_" + clean_w.substr(0, 42)
	var fb := _alnum_only(fallback_name.strip_edges().to_lower())
	if fb.is_empty():
		fb = "local"
	return "l_" + fb.substr(0, 24)


static func _alnum_only(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or c == 95
		if ok:
			out += char(c)
	return out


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


static func validate_name(raw: String) -> Dictionary:
	var cleaned := sanitize_name(raw)
	if cleaned.length() < MIN_NAME_LEN:
		return {"ok": false, "error": "name_too_short", "name": cleaned}
	if cleaned.length() > MAX_NAME_LEN:
		return {"ok": false, "error": "name_too_long", "name": cleaned}
	return {"ok": true, "error": "", "name": cleaned}


static func normalize_faction(raw: String) -> String:
	if VALID_FACTIONS.has(raw):
		return raw
	return "aethor"


static func default_slot(
	slot_id: String,
	p_name: String,
	faction: String = "aethor",
	class_code: String = "paladin",
	appearance: Dictionary = {},
	created_at: int = 0
) -> Dictionary:
	var clean_name := sanitize_name(p_name)
	if clean_name.length() < MIN_NAME_LEN:
		clean_name = "Hero"
	var clean_id := _alnum_only(slot_id)
	if clean_id.is_empty():
		clean_id = "c1"
	var clean_class := SkillData.normalize_class(class_code)
	var clean_faction := normalize_faction(faction)
	return {
		"id": clean_id,
		"name": clean_name,
		"faction": clean_faction,
		"class": clean_class,
		"appearance": CharacterAppearance.sanitize(appearance),
		"evolutions": "",
		"learned_skills": SkillProgressionRules.default_learned_skills(),
		"tower_level": 1,
		"tower_exp": 0,
		"level": 1,
		"exp": 0,
		"equipment": ItemRules.empty_equipment(),
		"inventory": [],
		"materials": {},
		"best_floor": 0,
		"gold": 0,
		"potions": {},
		"potion_slots": PotionRules.empty_slots(),
		"eth_shards": 0,
		"eth_equipped": {},
		"eth_spares": [],
		"safeguards": 0,
		"daily_day": 0,
		"xp_buff_until": 0,
		"quests": QuestRules.default_state(),
		"npc_quests": QuestRules.default_npc_state(),
		"pinned_quests": QuestRules.default_pinned(),
		"zone_id": ZoneRules.ZONE_CASTLE,
		"guild_id": "",
		"duel_wins": 0,
		"duel_losses": 0,
		"created_at": maxi(0, created_at),
	}


static func sanitize_slot(raw: Variant, fallback_id: String = "c1") -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return default_slot(fallback_id, "Hero")
	var d: Dictionary = raw
	var sid := _alnum_only(str(d.get("id", fallback_id)))
	if sid.is_empty():
		sid = fallback_id
	var base := default_slot(
		sid,
		str(d.get("name", "Hero")),
		str(d.get("faction", "aethor")),
		str(d.get("class", "paladin")),
		d.get("appearance", {}) if typeof(d.get("appearance")) == TYPE_DICTIONARY else {},
		int(d.get("created_at", 0))
	)
	var raw_lvl := int(d.get("level", d.get("tower_level", 1)))
	var raw_exp := int(d.get("exp", d.get("tower_exp", 0)))
	var clean_lvl := clampi(raw_lvl, 1, LevelRules.MAX_LEVEL)
	var clean_exp := 0 if clean_lvl >= LevelRules.MAX_LEVEL else maxi(0, raw_exp)
	base["evolutions"] = SkillProgressionRules.filter_evolutions_for_level(
		str(base["class"]), str(d.get("evolutions", "")).substr(0, 128), clean_lvl
	)
	if d.has("learned_skills"):
		base["learned_skills"] = SkillProgressionRules.sanitize_learned_skills(d.get("learned_skills", []), clean_lvl)
	else:
		base["learned_skills"] = SkillProgressionRules.default_learned_skills_for_level(clean_lvl)
	base["level"] = clean_lvl
	base["exp"] = clean_exp
	base["tower_level"] = clean_lvl
	base["tower_exp"] = clean_exp
	base["equipment"] = ItemRules.sanitize_equipment(d.get("equipment", {}))
	base["inventory"] = ItemRules.sanitize_inventory(d.get("inventory", []))
	base["materials"] = ItemRules.sanitize_materials(d.get("materials", {}))
	base["best_floor"] = clampi(int(d.get("best_floor", 0)), 0, 999)
	base["gold"] = clampi(int(d.get("gold", 0)), 0, 99999)
	var clean_potions := {}
	if typeof(d.get("potions")) == TYPE_DICTIONARY:
		for k in (d["potions"] as Dictionary).keys():
			var pid := str(k)
			if PotionRules.known(pid):
				var qty := clampi(int((d["potions"] as Dictionary)[k]), 0, 999)
				if qty > 0:
					clean_potions[pid] = qty
	base["potions"] = clean_potions
	var slots := PotionRules.empty_slots()
	if typeof(d.get("potion_slots")) == TYPE_ARRAY:
		var raw_slots: Array = d["potion_slots"]
		for i in mini(raw_slots.size(), PotionRules.SHORTCUTS):
			var pid := str(raw_slots[i])
			slots[i] = pid if PotionRules.known(pid) else ""
	base["potion_slots"] = slots
	base["eth_shards"] = clampi(int(d.get("eth_shards", 0)), 0, EthRelicRules.SHARDS_CAP)
	base["safeguards"] = clampi(int(d.get("safeguards", 0)), 0, EthRelicRules.SAFEGUARD_CAP)
	base["daily_day"] = maxi(0, int(d.get("daily_day", 0)))
	base["xp_buff_until"] = maxi(0, int(d.get("xp_buff_until", 0)))
	base["eth_equipped"] = EthRelicRules.sanitize_relic(d.get("eth_equipped", {}))
	var spares: Array = []
	if typeof(d.get("eth_spares")) == TYPE_ARRAY:
		for item in (d["eth_spares"] as Array):
			var r := EthRelicRules.sanitize_relic(item)
			if not r.is_empty() and spares.size() < EthRelicRules.MAX_SPARES:
				spares.append(r)
	base["eth_spares"] = spares
	base["quests"] = QuestRules.sanitize_state(d.get("quests", {}))
	base["npc_quests"] = QuestRules.sanitize_npc_state(d.get("npc_quests", {}))
	base["pinned_quests"] = QuestRules.sanitize_pinned(d.get("pinned_quests", []))
	base["zone_id"] = ZoneRules.normalize_zone(str(d.get("zone_id", ZoneRules.ZONE_CASTLE)))
	base["guild_id"] = _alnum_only(str(d.get("guild_id", ""))).substr(0, 32)
	base["duel_wins"] = maxi(0, int(d.get("duel_wins", 0)))
	base["duel_losses"] = maxi(0, int(d.get("duel_losses", 0)))
	return base


static func sanitize_roster(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen_ids := {}
	var idx := 1
	for item in (raw as Array):
		if out.size() >= MAX_SLOTS:
			break
		var slot := sanitize_slot(item, "c%d" % idx)
		idx += 1
		var sid := str(slot["id"])
		while seen_ids.has(sid):
			sid = "c%d" % idx
			idx += 1
		slot["id"] = sid
		seen_ids[sid] = true
		out.append(slot)
	return out


static func can_create(roster: Array) -> bool:
	return roster.size() < MAX_SLOTS


static func find_index(roster: Array, char_id: String) -> int:
	for i in roster.size():
		if typeof(roster[i]) == TYPE_DICTIONARY and str(roster[i].get("id", "")) == char_id:
			return i
	return -1


static func find_slot(roster: Array, char_id: String) -> Dictionary:
	var idx := find_index(roster, char_id)
	if idx < 0:
		return {}
	return roster[idx]


## The class a saved character is bound to, or "" when the class is free to
## pick (no active slot, an unknown id, or the create-character form is open).
## The server plays the slot's class, so the menu must not offer another one.
static func locked_class(roster: Array, char_id: String, creating: bool = false) -> String:
	if creating or char_id.is_empty():
		return ""
	var slot := find_slot(roster, char_id)
	if slot.is_empty():
		return ""
	return SkillData.normalize_class(str(slot.get("class", "paladin")))


## True when `char_id` is a saved character: its name, nation, class and
## appearance were fixed at creation. The create form is never locked.
static func is_character_locked(roster: Array, char_id: String, creating: bool = false) -> bool:
	if creating or char_id.is_empty():
		return false
	return not find_slot(roster, char_id).is_empty()


## The nation a saved character is bound to, or "" when it is free to pick.
static func locked_faction(roster: Array, char_id: String, creating: bool = false) -> String:
	if not is_character_locked(roster, char_id, creating):
		return ""
	return normalize_faction(str(find_slot(roster, char_id).get("faction", "aethor")))


## The saved look stays. Only Hide Helmet follows the incoming appearance.
static func merge_locked_appearance(saved_appearance: Variant, incoming_appearance: Variant) -> Dictionary:
	var merged := CharacterAppearance.sanitize(saved_appearance)
	if typeof(incoming_appearance) == TYPE_DICTIONARY and (incoming_appearance as Dictionary).has("hide_helmet"):
		merged["hide_helmet"] = bool((incoming_appearance as Dictionary)["hide_helmet"])
	return merged


static func next_slot_id(roster: Array, now_unix: int = 0) -> String:
	var used := {}
	for slot in roster:
		if typeof(slot) == TYPE_DICTIONARY:
			used[str(slot.get("id", ""))] = true
	var seq := 1
	while true:
		var cand := "c%d_%d" % [maxi(1, now_unix), seq] if now_unix > 0 else "c%d" % seq
		if not used.has(cand):
			return cand
		seq += 1
	return "c1"


static func create_slot(
	roster: Array,
	p_name: String,
	faction: String,
	class_code: String,
	appearance: Dictionary = {},
	now_unix: int = 0
) -> Dictionary:
	var copy := sanitize_roster(roster)
	if not can_create(copy):
		return {"ok": false, "error": "roster_full", "roster": copy, "slot": {}}
	var check := validate_name(p_name)
	if not bool(check.get("ok", false)):
		return {"ok": false, "error": str(check.get("error", "name_invalid")), "roster": copy, "slot": {}}
	var clean_name := str(check["name"])
	var lower := clean_name.to_lower()
	for existing in copy:
		if str(existing.get("name", "")).to_lower() == lower:
			return {"ok": false, "error": "name_duplicate", "roster": copy, "slot": {}}
	var sid := next_slot_id(copy, now_unix)
	var slot := default_slot(sid, clean_name, faction, class_code, appearance, now_unix)
	copy.append(slot)
	return {"ok": true, "error": "", "roster": copy, "slot": slot}


static func delete_slot(roster: Array, char_id: String, confirm_name: String) -> Dictionary:
	var copy := sanitize_roster(roster)
	var idx := find_index(copy, char_id)
	if idx < 0:
		return {"ok": false, "error": "not_found", "roster": copy}
	var expected := str(copy[idx].get("name", ""))
	if confirm_name.strip_edges() != expected:
		return {"ok": false, "error": "name_mismatch", "roster": copy}
	copy.remove_at(idx)
	return {"ok": true, "error": "", "roster": copy, "deleted_id": char_id}
