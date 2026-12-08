extends RefCounted
## Every class skill key resolves to one FX family. The six specials are
## marked and each has a signature branch. The node budget evicts oldest
## first and never holds more than its cap.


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
	if FxLibrary.ULTIMATES.size() != 6:
		failures.append("signature list size %d" % FxLibrary.ULTIMATES.size())
	for key in ultimates:
		if not FxLibrary.ULTIMATES.has(str(key)):
			failures.append("ultimate %s has no signature branch" % str(key))
	# The effect budget: oldest entries go first, one more still fits.
	if FxLibrary.MAX_FX < 10 or FxLibrary.MAX_LIGHTS < 2:
		failures.append("caps %d/%d" % [FxLibrary.MAX_FX, FxLibrary.MAX_LIGHTS])
	var list: Array = [1, 2, 3, 4, 5]
	var evicted: Array = FxLibrary.budget_evict(list, 3)
	if str(evicted) != str([1, 2, 3]):
		failures.append("budget evicted %s" % str(evicted))
	list.append(6)
	if list.size() > 3:
		failures.append("budget keeps %d entries" % list.size())
	if FxLibrary.family_for("golpe_bolt_white") != "bolt" \
			or FxLibrary.color_for_key("golpe_bolt_white") != FxLibrary.color_for_class("white_mage"):
		failures.append("golpe_bolt_white is not a white mage bolt")
	if FxLibrary.family_for("golpe_bolt_black") != "bolt" \
			or FxLibrary.color_for_key("golpe_bolt_black") != FxLibrary.color_for_class("black_mage"):
		failures.append("golpe_bolt_black is not a black mage bolt")
	return {"pass": failures.is_empty(), "failures": failures}
