extends RefCounted
## Verifies the 20 hand-crafted Infinity Tower floor blueprints: 4 atmospheric
## tiers, distinct interior cover layouts, safe entrance/alquimista spacing,
## valid mob rosters, milestone bosses, elemental weaknesses, and 21+ looping.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if TowerFloors.FLOOR_COUNT != 20:
		failures.append("TowerFloors.FLOOR_COUNT is not 20")

	var seen_layouts := {}
	var seen_creatures := {}
	var seen_original_creatures := {}
	var seen_weaknesses := {}
	var safe_reach := 11.0
	var lm_trash_set := {"mine_goblin": true, "mine_raider": true, "mine_ogre": true}
	var lm_all_set := {"mine_goblin": true, "mine_raider": true, "mine_ogre": true, "mine_warchief": true}

	for floor_n in range(1, TowerFloors.FLOOR_COUNT + 1):
		var spec := TowerFloors.spec(floor_n)
		var tier := int(spec.get("tier", 0))
		var expected_tier := ((floor_n - 1) / 5) + 1
		if tier != expected_tier:
			failures.append("floor %d tier %d != %d" % [floor_n, tier, expected_tier])

		# Localization completeness for floor name, tier, and optional modifier
		var name_key := str(spec.get("name_key", ""))
		var tier_key := str(spec.get("tier_key", ""))
		if floor_n <= TowerData.LOWER_MINES_MAX_FLOOR:
			if tier_key != "tower_tier_lower_mines" or name_key != "tower_lm_f%d" % floor_n:
				failures.append("floor %d missing Lower Mines locale keys (%s / %s)" % [floor_n, tier_key, name_key])
		var mod_key := str(spec.get("modifier", ""))
		for lang in Locale.CODES:
			if Locale.line(lang, name_key).is_empty():
				failures.append("floor %d missing name_key %s in %s" % [floor_n, name_key, lang])
			if Locale.line(lang, tier_key).is_empty():
				failures.append("floor %d missing tier_key %s in %s" % [floor_n, tier_key, lang])
			if not mod_key.is_empty() and Locale.line(lang, "mod_" + mod_key).is_empty():
				failures.append("floor %d missing mod_%s in %s" % [floor_n, mod_key, lang])

		# Weakness rules: none on floors 1..5, valid element on floors 6..20
		var weakness := str(spec.get("weakness", ""))
		if floor_n <= 5 and not weakness.is_empty():
			failures.append("floor %d should not have elemental weakness yet" % floor_n)
		if floor_n >= 6:
			if not (weakness in EthRelicRules.ELEMENTS):
				failures.append("floor %d has invalid weakness '%s'" % [floor_n, weakness])
			else:
				seen_weaknesses[weakness] = true

		# Interior cover obstacles & pieces
		var obstacles: Array = spec.get("obstacles", [])
		var pieces: Array = spec.get("pieces", [])
		if obstacles.size() < 2:
			failures.append("floor %d has fewer than 2 interior cover obstacles" % floor_n)
		if pieces.size() < 6:
			failures.append("floor %d has fewer than 6 floor pieces" % floor_n)
		for p in pieces:
			var code := str((p as Dictionary).get("code", ""))
			if not TowerFloors.VALID_PIECES.has(code):
				failures.append("floor %d uses unknown piece '%s'" % [floor_n, code])
			if floor_n <= TowerData.LOWER_MINES_MAX_FLOOR:
				if not TowerFloors.LOWER_MINES_PIECES.has(code):
					failures.append("floor %d Lower Mines leaked non-mine piece '%s'" % [floor_n, code])
			else:
				if not TowerFloors.STONE_HALL_PIECES.has(code):
					failures.append("floor %d stone hall leaked Lower Mines piece '%s'" % [floor_n, code])

		var sig_parts: PackedStringArray = []
		for ob in obstacles:
			var d := ob as Dictionary
			var pos: Vector3 = d.get("pos", Vector3.ZERO)
			var shape := str(d.get("shape", ""))
			if shape == "cylinder":
				if float(d.get("radius", 0.0)) <= 0.0 or float(d.get("height", 0.0)) <= 0.0:
					failures.append("floor %d cylinder obstacle has non-positive dimensions" % floor_n)
			elif shape == "box":
				var sz: Vector3 = d.get("size", Vector3.ZERO)
				if sz.x <= 0.0 or sz.y <= 0.0 or sz.z <= 0.0:
					failures.append("floor %d box obstacle has non-positive size" % floor_n)
			else:
				failures.append("floor %d obstacle has unknown shape '%s'" % [floor_n, shape])
			if absf(pos.x) > 48.0 or absf(pos.z) > 48.0:
				failures.append("floor %d obstacle outside arena at %s" % [floor_n, str(pos)])
			if Vector2(pos.x - TowerData.PLAYER_SPAWN.x, pos.z - TowerData.PLAYER_SPAWN.z).length() < 4.5:
				failures.append("floor %d obstacle blocks player spawn" % floor_n)
			if Vector2(pos.x - TowerFloors.STAIRS_POS.x, pos.z - TowerFloors.STAIRS_POS.z).length() < 4.0:
				failures.append("floor %d obstacle blocks stairs portal" % floor_n)
			sig_parts.append("%d,%d" % [int(round(pos.x)), int(round(pos.z))])
		seen_layouts[";".join(sig_parts)] = true

		# Enemies: 8 trash + boss(es), safe distance, valid class & creature
		var enemies: Array = spec.get("enemies", [])
		var boss_count := 0
		var trash_count := 0
		var lm_counts := {"mine_goblin": 0, "mine_raider": 0, "mine_ogre": 0}
		for e in enemies:
			var md := e as Dictionary
			var cls := str(md.get("class", ""))
			if not SkillData.CLASSES.has(cls):
				failures.append("floor %d enemy has unknown class '%s'" % [floor_n, cls])
			var creature := str(md.get("creature", ""))
			if not TowerData.CREATURE_SCALE.has(creature):
				failures.append("floor %d enemy has unknown creature '%s'" % [floor_n, creature])
			else:
				seen_creatures[creature] = true
				if floor_n >= 6 and not lm_all_set.has(creature):
					seen_original_creatures[creature] = true
			var mpos: Vector3 = md.get("pos", Vector3.ZERO)
			if Vector2(mpos.x - TowerData.PLAYER_SPAWN.x, mpos.z - TowerData.PLAYER_SPAWN.z).length() < safe_reach:
				failures.append("floor %d enemy at %s is too close to player spawn" % [floor_n, str(mpos)])
			var is_boss := bool(md.get("boss", false))
			if floor_n <= TowerData.LOWER_MINES_MAX_FLOOR:
				if is_boss:
					if creature != TowerData.LOWER_MINES_BOSS:
						failures.append("floor %d boss '%s' is not %s" % [floor_n, creature, TowerData.LOWER_MINES_BOSS])
				else:
					if not lm_trash_set.has(creature):
						failures.append("floor %d trash '%s' is not a Lower Mines creature" % [floor_n, creature])
					else:
						lm_counts[creature] = int(lm_counts[creature]) + 1
			elif lm_all_set.has(creature):
				failures.append("floor %d should not spawn Lower Mines creature '%s'" % [floor_n, creature])
			if is_boss:
				boss_count += 1
			else:
				trash_count += 1
		if trash_count < TowerData.TRASH_PER_FLOOR:
			failures.append("floor %d has %d trash, need %d" % [floor_n, trash_count, TowerData.TRASH_PER_FLOOR])
		if floor_n <= TowerData.LOWER_MINES_MAX_FLOOR:
			var goblins := int(lm_counts["mine_goblin"])
			if goblins <= int(lm_counts["mine_raider"]) or goblins <= int(lm_counts["mine_ogre"]):
				failures.append("floor %d mine_goblin (%d) is not strictly the majority (%s)" % [floor_n, goblins, str(lm_counts)])
			if boss_count != 1:
				failures.append("floor %d Lower Mines should have 1 boss, got %d" % [floor_n, boss_count])
		if floor_n in [5, 10, 15] and boss_count < 1:
			failures.append("milestone floor %d has no boss" % floor_n)
		if floor_n == 20 and boss_count < 2:
			failures.append("floor 20 finale does not have Twin Sovereigns (2 bosses)")

		var summary := TowerFloors.foe_summary_creatures(floor_n)
		if summary.is_empty():
			failures.append("floor %d has empty foe summary" % floor_n)

	if seen_layouts.size() < 15:
		failures.append("20 floors do not have distinct enough obstacle layouts (got %d)" % seen_layouts.size())
	if seen_original_creatures.size() < 8:
		failures.append("floors 6..20 do not cover all 8 original tower creatures (got %d)" % seen_original_creatures.size())
	if seen_creatures.size() < 12:
		failures.append("floors 1..20 do not cover all 12 tower creatures (got %d)" % seen_creatures.size())
	if seen_weaknesses.size() < 4:
		failures.append("floors 6..20 do not cover all 4 elemental weaknesses")

	# Looping past floor 20 works cleanly, keeps elemental weaknesses active,
	# and Floors 21..25 keep the original roster/tier (Lower Mines is Floors 1..5 only).
	for deep_f in [21, 22, 23, 24, 25, 45]:
		var loop_spec := TowerFloors.spec(deep_f)
		if int(loop_spec.get("floor", 0)) != deep_f or (loop_spec.get("enemies", []) as Array).is_empty():
			failures.append("floor %d loop did not build a valid spec" % deep_f)
		if int(loop_spec.get("loop", 0)) < 1:
			failures.append("floor %d loop count < 1" % deep_f)
		var deep_weak := str(loop_spec.get("weakness", ""))
		if not (deep_weak in EthRelicRules.ELEMENTS):
			failures.append("endless cycle floor %d missing valid elemental weakness '%s'" % [deep_f, deep_weak])
		if deep_f <= 25:
			if str(loop_spec.get("tier_key", "")) != "tower_tier_1" or str(loop_spec.get("name_key", "")) != "tower_f%d" % (deep_f - 20):
				failures.append("endless floor %d lost original tier/name keys" % deep_f)
		for e in loop_spec.get("enemies", []):
			var c := str((e as Dictionary).get("creature", ""))
			if lm_all_set.has(c):
				failures.append("endless floor %d leaked Lower Mines creature '%s'" % [deep_f, c])
		for p in loop_spec.get("pieces", []):
			var pc := str((p as Dictionary).get("code", ""))
			if not TowerFloors.STONE_HALL_PIECES.has(pc):
				failures.append("endless floor %d leaked Lower Mines piece '%s'" % [deep_f, pc])
	for lang in Locale.CODES:
		if Locale.line(lang, "tower_cycle").is_empty():
			failures.append("missing tower_cycle locale key in %s" % lang)

	return {"pass": failures.is_empty(), "failures": failures}
