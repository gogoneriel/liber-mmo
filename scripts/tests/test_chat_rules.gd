extends RefCounted
## Unit tests for ChatRules: spam limit, repeat guard, line cleaning, scrollback.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var hist: Array = []
	for i in ChatRules.RATE_MAX:
		var r := ChatRules.check_rate(hist, "msg %d" % i, 10.0 + float(i) * 0.1)
		if not bool(r["ok"]):
			failures.append("line %d inside the limit must pass" % i)
		hist = r["history"]
	var blocked := ChatRules.check_rate(hist, "one more", 11.0)
	if bool(blocked["ok"]) or str(blocked["reason"]) != "too_fast":
		failures.append("the sixth line in the window must be blocked")
	var later := ChatRules.check_rate(hist, "one more", 10.0 + ChatRules.RATE_WINDOW + 1.0)
	if not bool(later["ok"]):
		failures.append("the limit must lift after the window")
	var h2 := ChatRules.check_rate([], "oi", 1.0)["history"] as Array
	var rep := ChatRules.check_rate(h2, "oi", 2.0)
	if bool(rep["ok"]) or str(rep["reason"]) != "repeat":
		failures.append("the same line twice in a row must be blocked")
	if not bool(ChatRules.check_rate(h2, "oi", 1.0 + ChatRules.REPEAT_GAP + 0.1)["ok"]):
		failures.append("the same line passes after the repeat gap")
	if ChatRules.clean_line("  hi\u0007there  ") != "hithere":
		failures.append("control characters are stripped")
	if ChatRules.clean_line("x".repeat(500)).length() != ChatRules.MAX_LINE:
		failures.append("lines are capped")
	var lines: Array = []
	for i in 45:
		lines = ChatRules.push_scrollback(lines, "l%d" % i)
	if lines.size() != ChatRules.SCROLLBACK or str(lines[0]) != "l15" or str(lines[29]) != "l44":
		failures.append("scrollback keeps the last 30 lines")
	return {"pass": failures.is_empty(), "failures": failures}
