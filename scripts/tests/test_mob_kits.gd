extends RefCounted
## Unit tests for MobKits (Floors 1-5 Lower Mines D&D -1500 Netheril martial
## creature kits): physical-only skills, zero recycled class magic/archer keys,
## FxMobKits coverage, steel/light audio routing, and zero leakage onto Floors 6+.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Collect every player class skill key so we can assert zero overlap.
	var class_keys := {}
	for code in SkillData.CLASSES:
		for sk in SkillData.get_kit(code):
			class_keys[str((sk as Dictionary).get("key", ""))] = true

	var expected_creatures := ["mine_goblin", "mine_raider", "mine_ogre", "mine_warchief"]
	for code in expected_creatures:
		if not MobKits.has_kit(code):
			failures.append("missing MobKits entry for %s" % code)
			continue
		var kit := MobKits.get_kit(code)
		if kit.size() < 3:
			failures.append("%s kit too small (%d entries)" % [code, kit.size()])
			continue
		var golpe: Dictionary = kit[0]
		if str(golpe.get("key", "")) != "golpe" or bool(golpe.get("active", true)):
			failures.append("%s slot 0 must be inactive golpe metadata" % code)
		if str(golpe.get("damage_type", "")) != "physical":
			failures.append("%s golpe is not physical" % code)
		var g_cue := AudioCues.golpe_cue(code)
		var expected_golpe := "golpe_light" if code == "mine_goblin" else "golpe_steel"
		if g_cue != expected_golpe:
			failures.append("%s golpe_cue=%s expected %s" % [code, g_cue, expected_golpe])

		for slot_i in range(1, kit.size()):
			var sk: Dictionary = kit[slot_i]
			var key := str(sk.get("key", ""))
			if key.is_empty():
				failures.append("%s slot %d missing key" % [code, slot_i])
				continue
			if not bool(sk.get("active", false)):
				failures.append("%s %s must be active" % [code, key])
			if class_keys.has(key):
				failures.append("%s reuses player class skill key %s" % [code, key])
			if FxLibrary.SKILLS.has(key):
				failures.append("MobKits skill %s must not pollute FxLibrary.SKILLS" % key)
			if not MobKits.has_skill_key(key):
				failures.append("MobKits.has_skill_key(%s) returned false" % key)
			if not FxMobKits.has_skill(key):
				failures.append("missing FxMobKits handler for %s" % key)
			if sk.has("damage") and str(sk.get("damage_type", "")) != "physical":
				failures.append("%s %s deals non-physical damage (%s)" % [code, key, str(sk.get("damage_type", ""))])
			if str(sk.get("delivery", "instant")) == "projectile":
				failures.append("%s %s must not use legacy mage/archer projectile delivery" % [code, key])
			var anim_name := str(sk.get("anim", ""))
			if not (anim_name in ["strike", "strike_b", "war_cry"]):
				failures.append("%s %s invalid anim '%s'" % [code, key, anim_name])
			if anim_name == "war_cry" and code != "mine_warchief":
				failures.append("only mine_warchief has war_cry clip (%s %s)" % [code, key])
			# Audio routing: even if placed on a legacy black_mage/white_mage/archer post,
			# cast_cue must resolve to cast_steel, never cast_void/cast_holy/cast_bow.
			for legacy_cls in ["black_mage", "white_mage", "archer", "warrior"]:
				var cue := AudioCues.cast_cue(legacy_cls, key)
				if cue != "cast_steel":
					failures.append("AudioCues.cast_cue(%s, %s) -> %s (expected cast_steel)" % [legacy_cls, key, cue])
			var fetched := MobKits.get_slot(code, slot_i)
			if str(fetched.get("key", "")) != key:
				failures.append("MobKits.get_slot(%s, %d) mismatch" % [code, slot_i])

	# Original 8 Tower creatures (Floors 6+) and War-field empty code must stay untouched.
	var original_eight := [
		"",
		"crypt_brute",
		"obsidian_stalker",
		"ether_fletcher",
		"ash_acolyte",
		"seal_warden",
		"lumen_monk",
		"floor_warden",
		"tower_eye",
	]
	for orig in original_eight:
		if MobKits.has_kit(orig):
			failures.append("Floors 6+ / War creature '%s' must not have a MobKits override" % orig)
		if not MobKits.get_kit(orig).is_empty():
			failures.append("MobKits.get_kit('%s') should be empty" % orig)

	# All 10 Lower Mines skill keys accounted for.
	if MobKits.all_skill_keys().size() != 10:
		failures.append("expected 10 Lower Mines creature skills, got %d" % MobKits.all_skill_keys().size())

	return {"pass": failures.is_empty(), "failures": failures}
