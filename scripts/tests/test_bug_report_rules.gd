extends RefCounted
## Unit tests for BugReportRules: validation, rate limiting, auto-snapshot,
## and ticket creation.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var short := BugReportRules.validate_submission("level_progress", "", "short", 0, 1000)
	if bool(short.get("ok", true)) or str(short.get("error", "")) != "bug_body_too_short":
		failures.append("body shorter than MIN_BODY_LEN must be rejected")

	var ok := BugReportRules.validate_submission("level_progress", "Erza lost levels", "Leveled Erza to Lv 5 and reverted to Lv 1 on relog.", 0, 1000)
	if not bool(ok.get("ok", false)) or str(ok.get("category", "")) != "level_progress":
		failures.append("valid bug submission must succeed")

	var limited := BugReportRules.validate_submission("items_gold", "Dup", "Another valid report within cooldown window.", 1000, 1030)
	if bool(limited.get("ok", true)) or str(limited.get("error", "")) != "bug_rate_limited":
		failures.append("submission within 60s cooldown must be rate limited")

	var after_cd := BugReportRules.validate_submission("unknown_cat", "", "Valid report after cooldown elapsed cleanly.", 1000, 1065)
	if not bool(after_cd.get("ok", false)) or str(after_cd.get("category", "")) != "ui_other":
		failures.append("unknown category must normalize to ui_other after cooldown")
	if str(after_cd.get("title", "")).is_empty():
		failures.append("blank title must auto-fill from body prefix")

	var slot := CharacterRosterRules.default_slot("c2", "Erza", "drakhar", "warrior", {}, 1700000000)
	slot["level"] = 5
	slot["gold"] = 321
	var snap := BugReportRules.build_snapshot(slot, "w_owner", "20", 7777, "castle", [
		AuditRules.make_activity_entry(1000, "level_change", "Level 4 -> 5"),
	])
	if str(snap.get("char_name", "")) != "Erza" or int(snap.get("level", 0)) != 5 or int(snap.get("gold", 0)) != 321:
		failures.append("snapshot must include character level and gold")
	if (snap.get("recent_events", []) as Array).size() != 1:
		failures.append("snapshot must carry recent_events")

	var ticket := BugReportRules.make_ticket("bug_1", "w_owner", "c2", "Erza", "level_progress", "Erza Lv 5", "Lost levels.", snap, 1065)
	if str(ticket.get("status", "")) != "open" or str(ticket.get("ticket_id", "")) != "bug_1":
		failures.append("make_ticket must default to open status")
	if bool(ticket.get("has_screenshot", true)):
		failures.append("ticket without screenshot must report has_screenshot=false")

	# Screenshot base64 sanitization (JPEG / PNG magic prefix + charset + size cap)
	var valid_jpg := "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA=="
	var valid_png := "iVBORw0KGgoAAAANSUhEUgAAAAEAAAAB"
	if BugReportRules.sanitize_screenshot_b64(valid_jpg) != valid_jpg:
		failures.append("valid JPEG base64 must be accepted")
	if BugReportRules.sanitize_screenshot_b64(valid_png) != valid_png:
		failures.append("valid PNG base64 must be accepted")
	if not BugReportRules.sanitize_screenshot_b64("<html>alert(1)</html>").is_empty():
		failures.append("non-image payload must be rejected")
	if not BugReportRules.sanitize_screenshot_b64("/9j/bad!chars").is_empty():
		failures.append("invalid base64 characters must be rejected")
	var shot_ticket := BugReportRules.make_ticket("bug_2", "w_owner", "c2", "Erza", "ui_other", "Painted bug", "Red circle marks the glitch.", snap, 1070, valid_jpg)
	if not bool(shot_ticket.get("has_screenshot", false)) or str(shot_ticket.get("screenshot_b64", "")) != valid_jpg:
		failures.append("make_ticket must preserve sanitized screenshot_b64")

	# Quests category + enriched diagnostics snapshot
	var q_ok := BugReportRules.validate_submission("quests", "Compass stuck", "Quest compass points wrong way in Lower Mines.", 0, 2000)
	if not bool(q_ok.get("ok", false)) or str(q_ok.get("category", "")) != "quests":
		failures.append("quests category must be accepted verbatim")
	slot["npc_quests"] = {"q_mines_hunt": {"status": "active", "progress": 2}}
	var rich_snap := BugReportRules.build_snapshot(slot, "w_owner", "21", 7777, "dungeon_lower_mines", [], {
		"player_pos": {"x": 12.5, "y": 0.0, "z": -18.2},
		"dungeon_floor": 2,
		"dungeon_pvp": true,
		"recent_feedback": ["Entered Floor 2", "Quest updated 2/5"],
	})
	if int(rich_snap.get("dungeon_floor", 0)) != 2 or not bool(rich_snap.get("dungeon_pvp", false)):
		failures.append("rich snapshot must include dungeon_floor and dungeon_pvp")
	if not (rich_snap.get("npc_quests", {}) as Dictionary).has("q_mines_hunt"):
		failures.append("rich snapshot must include npc_quests state")
	if (rich_snap.get("recent_feedback", []) as Array).size() != 2:
		failures.append("rich snapshot must carry recent_feedback")

	# BugClipRules: validation, encoding/decoding, chunking, and summary
	var raw_clip := {
		"fps": 4,
		"w": 426,
		"h": 240,
		"frames": [valid_jpg, "<html>bad</html>", valid_jpg],
	}
	var clean_clip := BugClipRules.sanitize_clip(raw_clip)
	if (clean_clip.get("frames", []) as Array).size() != 2:
		failures.append("sanitize_clip must drop invalid frames and keep valid JPEG frames")
	var clip_json := BugClipRules.encode_clip_json(clean_clip)
	if clip_json.is_empty():
		failures.append("encode_clip_json must serialize valid clip")
	var decoded := BugClipRules.decode_clip_json(clip_json)
	if (decoded.get("frames", []) as Array).size() != 2 or int(decoded.get("fps", 0)) != 4:
		failures.append("decode_clip_json must roundtrip clip cleanly")
	var chunks := BugClipRules.split_chunks(clip_json, 32)
	if chunks.size() < 2:
		failures.append("split_chunks must split clip_json into multiple chunks with small chunk size")
	var chunk_map := {}
	for ci in chunks.size():
		chunk_map[ci] = chunks[ci]
	if BugClipRules.reassemble_chunks(chunk_map, chunks.size()) != clip_json:
		failures.append("reassemble_chunks must reconstruct original clip_json")
	var summary := BugClipRules.clip_summary(decoded)
	if not bool(summary.get("has_video", false)) or int(summary.get("frames", 0)) != 2:
		failures.append("clip_summary must report has_video=true and frame count")
	var vid_ticket := BugReportRules.make_ticket("bug_3", "w_owner", "c2", "Erza", "quests", "Clip test", "Has video attached.", rich_snap, 2005, valid_jpg, summary)
	if not bool(vid_ticket.get("has_video", false)) or int(vid_ticket.get("video_frames", 0)) != 2:
		failures.append("make_ticket must record video metadata")

	# ServerStore rolling 50-clip eviction
	var tmp_clips_path := "user://test_bug_clips_%d.cfg" % Time.get_ticks_usec()
	var store := ServerStore.new(
		ServerStore.DEFAULT_ROSTER_PATH,
		ServerStore.DEFAULT_AUCTION_PATH,
		ServerStore.DEFAULT_NAMES_PATH,
		true,
		ServerStore.DEFAULT_ECONOMY_PATH,
		ServerStore.DEFAULT_GM_QUEUE_PATH,
		ServerStore.DEFAULT_GM_NOTICES_PATH,
		ServerStore.DEFAULT_PRESENCE_PATH,
		ServerStore.DEFAULT_BUG_REPORTS_PATH,
		ServerStore.DEFAULT_ACTIVITY_PATH,
		ServerStore.DEFAULT_GM_RECEIPTS_PATH,
		ServerStore.DEFAULT_CASTLE_WAR_PATH,
		tmp_clips_path
	)
	for n in (BugClipRules.MAX_STORED_CLIPS + 5):
		var saved := store.save_bug_clip("bug_evict_%03d" % n, clip_json, 1700000000 + n)
		if not saved:
			failures.append("save_bug_clip failed at index %d" % n)
			break
	var kept_ids := store.list_bug_clip_ids()
	if kept_ids.size() != BugClipRules.MAX_STORED_CLIPS:
		failures.append("server_bug_clips.cfg must cap stored clips at %d (got %d)" % [BugClipRules.MAX_STORED_CLIPS, kept_ids.size()])
	if not store.get_bug_clip("bug_evict_000").is_empty():
		failures.append("oldest clip must be evicted beyond cap")
	if (store.get_bug_clip("bug_evict_%03d" % (BugClipRules.MAX_STORED_CLIPS + 4)).get("frames", []) as Array).size() != 2:
		failures.append("newest clip must remain readable")

	return {"pass": failures.is_empty(), "failures": failures}
