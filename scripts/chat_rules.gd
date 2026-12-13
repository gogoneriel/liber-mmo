class_name ChatRules
extends RefCounted
## Chat rules that need no scene: the spam limit the server applies to every
## sender, the Trade/LFG line, and the scrollback that survives a zone change.
## Pure static functions, no clock, no disk.


## At most RATE_MAX lines in any RATE_WINDOW seconds, and the same line twice in
## a row only after REPEAT_GAP seconds.
const RATE_WINDOW := 6.0
const RATE_MAX := 5
const REPEAT_GAP := 4.0
const MAX_LINE := 200
const SCROLLBACK := 30
const TRADE_TAG := "Troca/LFG"


## Check one line against a sender's history. `history` is an Array of
## {"t": float, "text": String}. Returns {"ok": bool, "history": Array, "reason": String}.
static func check_rate(history: Array, text: String, now: float) -> Dictionary:
	var kept: Array = []
	for e in history:
		if typeof(e) == TYPE_DICTIONARY and now - float((e as Dictionary).get("t", 0.0)) < RATE_WINDOW:
			kept.append(e)
	var clean := text.strip_edges()
	if kept.size() >= RATE_MAX:
		return {"ok": false, "history": kept, "reason": "too_fast"}
	if not kept.is_empty():
		var last: Dictionary = kept[kept.size() - 1]
		if str(last.get("text", "")) == clean and now - float(last.get("t", 0.0)) < REPEAT_GAP:
			return {"ok": false, "history": kept, "reason": "repeat"}
	kept.append({"t": now, "text": clean})
	return {"ok": true, "history": kept, "reason": ""}


static func clean_line(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	return out.substr(0, MAX_LINE)


## Keep the last SCROLLBACK lines.
static func push_scrollback(lines: Array, line: String) -> Array:
	var out := lines.duplicate()
	out.append(line)
	while out.size() > SCROLLBACK:
		out.remove_at(0)
	return out
