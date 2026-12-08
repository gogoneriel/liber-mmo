extends RefCounted
## Cue names only. Playback stays in the audio director. Every class skill
## must resolve to a family cast or to its own imported file.

static func run() -> Dictionary:
	var failures: Array[String] = []
	for code in SkillData.CLASSES:
		var golpe := AudioCues.golpe_cue(code)
		if not AudioCues.FAMILIES.has(golpe):
			failures.append("golpe %s -> %s" % [code, golpe])
		for skill in SkillData.get_kit(code):
			var key := str(skill.get("key", ""))
			var cue := AudioCues.cast_cue(code, key)
			var known := AudioCues.FAMILIES.has(cue) or cue.begins_with("res://assets/audio/skills/")
			if key == "" or not known:
				failures.append("cast %s %s -> %s" % [code, key, cue])
	return {"pass": failures.is_empty(), "failures": failures}
