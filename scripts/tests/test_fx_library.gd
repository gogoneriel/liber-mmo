extends RefCounted
## Every class skill key resolves to one FX family. The six specials are marked.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var families := ["slash", "impact", "projectile", "glyph", "aura", "bolt"]
	var ultimates: Array[String] = []
	for code in SkillData.CLASSES:
		for skill in SkillData.get_kit(code):
			var key := str(skill.get("key", ""))
			var family := FxLibrary.family_for(key)
			if key == "" or not families.has(family):
				failures.append("%s %s -> %s" % [code, key, family])
			if FxLibrary.is_ultimate(key):
				ultimates.append(key)
	if ultimates.size() != 6:
		failures.append("ultimates %s" % str(ultimates))
	return {"pass": failures.is_empty(), "failures": failures}
