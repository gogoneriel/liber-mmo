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

	return {"pass": failures.is_empty(), "failures": failures}
