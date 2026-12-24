class_name BugReportRules
extends RefCounted
## Pure static rules for in-game early-stage Bug Reports with automatic
## character state snapshots and rate limiting.
## No scene tree, no disk I/O, no network (Gate 1 compliant).

const CATEGORIES := [
	"level_progress",
	"quests",
	"items_gold",
	"combat_skills",
	"network_zone",
	"ui_other",
]

const STATUSES := [
	"open",
	"investigating",
	"resolved",
	"wontfix",
]

const COOLDOWN_SECONDS := 60
const MIN_BODY_LEN := 8
const MAX_TITLE_LEN := 80
const MAX_BODY_LEN := 600
const MAX_TICKETS := 500
const MAX_SCREENSHOT_BYTES := 180000
const MAX_SCREENSHOT_B64_LEN := 240000


static func sanitize_screenshot_b64(raw: Variant) -> String:
	var s := str(raw).replace("\r", "").replace("\n", "").replace(" ", "").strip_edges()
	if s.is_empty() or s.length() > MAX_SCREENSHOT_B64_LEN:
		return ""
	# Require JPEG (/9j/) or PNG (iVBORw0KGgo) base64 header so only real images are stored.
	if not (s.begins_with("/9j/") or s.begins_with("iVBORw0KGgo")):
		return ""
	for i in s.length():
		var c := s.unicode_at(i)
		var ok := (
			(c >= 65 and c <= 90)
			or (c >= 97 and c <= 122)
			or (c >= 48 and c <= 57)
			or c == 43
			or c == 47
			or c == 61
		)
		if not ok:
			return ""
	return s


static func normalize_category(raw: String) -> String:
	var c := raw.strip_edges().to_lower()
	return c if CATEGORIES.has(c) else "ui_other"


static func normalize_status(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	return s if STATUSES.has(s) else "open"


static func validate_submission(
	category: String,
	title: String,
	body: String,
	last_submit_unix: int,
	now_unix: int
) -> Dictionary:
	var clean_cat := normalize_category(category)
	var clean_title := AuditRules.sanitize_text(title, MAX_TITLE_LEN)
	var clean_body := AuditRules.sanitize_text(body, MAX_BODY_LEN)
	if clean_body.length() < MIN_BODY_LEN:
		return {"ok": false, "error": "bug_body_too_short", "category": clean_cat, "title": clean_title, "body": clean_body}
	if clean_title.is_empty():
		clean_title = clean_body.substr(0, mini(clean_body.length(), 48))
	if last_submit_unix > 0 and now_unix > 0 and (now_unix - last_submit_unix) < COOLDOWN_SECONDS:
		return {
			"ok": false,
			"error": "bug_rate_limited",
			"retry_in": COOLDOWN_SECONDS - (now_unix - last_submit_unix),
			"category": clean_cat,
			"title": clean_title,
			"body": clean_body,
		}
	return {
		"ok": true,
		"error": "",
		"category": clean_cat,
		"title": clean_title,
		"body": clean_body,
	}


static func build_snapshot(
	slot: Dictionary,
	account_key: String,
	build_id: String,
	server_port: int,
	zone_id: String,
	recent_activity: Array = [],
	extra_diag: Dictionary = {}
) -> Dictionary:
	var clean := CharacterRosterRules.sanitize_slot(slot, str(slot.get("id", "c1"))) if not slot.is_empty() else {}
	var trimmed_events: Array = []
	var start := maxi(0, recent_activity.size() - 10)
	for i in range(start, recent_activity.size()):
		if typeof(recent_activity[i]) == TYPE_DICTIONARY:
			trimmed_events.append((recent_activity[i] as Dictionary).duplicate(true))
	var clean_pos := {}
	if typeof(extra_diag.get("player_pos", null)) == TYPE_DICTIONARY:
		var pd: Dictionary = extra_diag["player_pos"]
		clean_pos = {
			"x": snappedf(float(pd.get("x", 0.0)), 0.1),
			"y": snappedf(float(pd.get("y", 0.0)), 0.1),
			"z": snappedf(float(pd.get("z", 0.0)), 0.1),
		}
	var clean_feedback: Array = []
	var raw_fb: Variant = extra_diag.get("recent_feedback", [])
	if typeof(raw_fb) == TYPE_ARRAY:
		var fb_start := maxi(0, (raw_fb as Array).size() - 8)
		for i in range(fb_start, (raw_fb as Array).size()):
			var line := AuditRules.sanitize_text(str((raw_fb as Array)[i]), 140)
			if not line.is_empty():
				clean_feedback.append(line)
	return {
		"account_key": AuditRules.sanitize_text(account_key, 64),
		"char_id": str(clean.get("id", "")),
		"char_name": str(clean.get("name", "")),
		"class": str(clean.get("class", "")),
		"faction": str(clean.get("faction", "")),
		"level": int(clean.get("level", 1)),
		"exp": int(clean.get("exp", 0)),
		"gold": int(clean.get("gold", 0)),
		"eth_shards": int(clean.get("eth_shards", 0)),
		"safeguards": int(clean.get("safeguards", 0)),
		"best_floor": int(clean.get("best_floor", 0)),
		"zone_id": ZoneRules.normalize_zone(zone_id if not zone_id.is_empty() else str(clean.get("zone_id", ZoneRules.ZONE_CASTLE))),
		"dungeon_floor": clampi(int(extra_diag.get("dungeon_floor", 1)), 1, 5),
		"dungeon_pvp": bool(extra_diag.get("dungeon_pvp", false)),
		"player_pos": clean_pos,
		"build_id": AuditRules.sanitize_text(build_id, 24),
		"server_port": maxi(0, server_port),
		"equipment": (clean.get("equipment", {}) as Dictionary).duplicate(true),
		"inventory": (clean.get("inventory", []) as Array).duplicate(true),
		"materials": (clean.get("materials", {}) as Dictionary).duplicate(true),
		"potions": (clean.get("potions", {}) as Dictionary).duplicate(true),
		"eth_equipped": (clean.get("eth_equipped", {}) as Dictionary).duplicate(true),
		"eth_spares": (clean.get("eth_spares", []) as Array).duplicate(true),
		"npc_quests": (clean.get("npc_quests", {}) as Dictionary).duplicate(true),
		"quests": (clean.get("quests", {}) as Dictionary).duplicate(true),
		"recent_feedback": clean_feedback,
		"recent_events": trimmed_events,
	}


static func make_ticket(
	ticket_id: String,
	account_key: String,
	char_id: String,
	char_name: String,
	category: String,
	title: String,
	body: String,
	snapshot: Dictionary,
	now_unix: int,
	screenshot_b64: String = "",
	video_meta: Dictionary = {}
) -> Dictionary:
	var clean_shot := sanitize_screenshot_b64(screenshot_b64)
	var has_video := bool(video_meta.get("has_video", false)) and int(video_meta.get("frames", 0)) > 0
	return {
		"ticket_id": AuditRules.sanitize_text(ticket_id, 48),
		"status": "open",
		"created_at": maxi(0, now_unix),
		"updated_at": maxi(0, now_unix),
		"account_key": AuditRules.sanitize_text(account_key, 64),
		"char_id": AuditRules.sanitize_text(char_id, 48),
		"char_name": AuditRules.sanitize_text(char_name, 32),
		"category": normalize_category(category),
		"title": AuditRules.sanitize_text(title, MAX_TITLE_LEN),
		"body": AuditRules.sanitize_text(body, MAX_BODY_LEN),
		"snapshot": snapshot.duplicate(true) if typeof(snapshot) == TYPE_DICTIONARY else {},
		"screenshot_b64": clean_shot,
		"has_screenshot": not clean_shot.is_empty(),
		"has_video": has_video,
		"video_frames": maxi(0, int(video_meta.get("frames", 0))) if has_video else 0,
		"video_fps": clampi(int(video_meta.get("fps", BugClipRules.CLIP_FPS)), 1, 10) if has_video else 0,
		"resolution_note": "",
		"resolved_by": "",
	}
