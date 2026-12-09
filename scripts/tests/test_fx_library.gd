extends RefCounted
## Every class skill key resolves to one FX family and a bespoke choreography.
## The six specials are marked and each has a signature branch. The node
## budget evicts oldest first (FIFO and priority-tiered), evolution palettes
## transform visuals cleanly, and every active buff/debuff aura maps cleanly.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var families := ["slash", "impact", "projectile", "glyph", "aura", "bolt"]
	var ultimates: Array[String] = []
	var skill_count := 0
	for code in SkillData.CLASSES:
		for skill in SkillData.get_kit(code):
			skill_count += 1
			var key := str(skill.get("key", ""))
			var family := FxLibrary.family_for(key)
			if key == "" or not families.has(family):
				failures.append("%s %s -> %s" % [code, key, family])
			if not FxClassKits.has_skill(key):
				failures.append("missing bespoke kit handler for %s" % key)
			if FxLibrary.is_ultimate(key):
				ultimates.append(key)
	if skill_count != 36:
		failures.append("expected 36 class skills, saw %d" % skill_count)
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

	# Priority eviction: low-priority spark must never evict an ultimate or active zone.
	var q: Array = [
		{"node": "ult_a", "prio": FxLibrary.PRIO_ULTIMATE},
		{"node": "spark_a", "prio": FxLibrary.PRIO_SPARK},
		{"node": "zone_a", "prio": FxLibrary.PRIO_ZONE},
	]
	var prio_evicted: Array = FxLibrary.priority_evict(q, 3, FxLibrary.PRIO_SKILL)
	if prio_evicted.size() != 1 or str(prio_evicted[0]["node"]) != "spark_a":
		failures.append("priority_evict should drop spark_a first, got %s" % str(prio_evicted))
	var protected: Array = [
		{"node": "ult_1", "prio": FxLibrary.PRIO_ULTIMATE},
		{"node": "zone_1", "prio": FxLibrary.PRIO_ZONE},
	]
	var blocked_evict: Array = FxLibrary.priority_evict(protected, 2, FxLibrary.PRIO_SPARK)
	if not blocked_evict.is_empty():
		failures.append("spark must not evict higher priority entries: %s" % str(blocked_evict))

	# Evolution palettes transform elemental skills and hostile cues apply cleanly.
	var base_bolt := FxLibrary.palette_for("dark_bolt", "", false)
	var fire_bolt := FxLibrary.palette_for("dark_bolt", "fire", false)
	var ice_bolt := FxLibrary.palette_for("dark_bolt", "ice", false)
	if base_bolt["mid"] == fire_bolt["mid"] or base_bolt["mid"] == ice_bolt["mid"] or fire_bolt["mid"] == ice_bolt["mid"]:
		failures.append("dark_bolt fire/ice evolution palettes must be distinct")
	var hostile_rain := FxLibrary.palette_for("black_rain", "", true)
	if hostile_rain["hostile_rim"] != FxPalettes.HOSTILE_RIM:
		failures.append("hostile black_rain missing hostile rim")

	# Every registered buff/debuff aura status has a dedicated visual builder.
	for status_key in FxLibrary.AURA_STATUSES:
		if not FxAuras.has_status(str(status_key)):
			failures.append("missing aura builder for status %s" % str(status_key))

	if FxLibrary.family_for("golpe_bolt_white") != "bolt" \
			or FxLibrary.color_for_key("golpe_bolt_white") != FxLibrary.color_for_class("white_mage"):
		failures.append("golpe_bolt_white is not a white mage bolt")
	if FxLibrary.family_for("golpe_bolt_black") != "bolt" \
			or FxLibrary.color_for_key("golpe_bolt_black") != FxLibrary.color_for_class("black_mage"):
		failures.append("golpe_bolt_black is not a black mage bolt")
	return {"pass": failures.is_empty(), "failures": failures}
