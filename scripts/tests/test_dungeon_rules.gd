extends RefCounted
## Unit tests for DungeonRules, 7-dungeon ZoneRules/TravelRules integration,
## and TowerFloors.spec_for_dungeon across all 7 × 5 = 35 dungeon floors.


static func run() -> Dictionary:
	var failures: Array[String] = []
	_test_order_and_progression(failures)
	_test_y_band_and_id_isolation(failures)
	_test_castle_portal_geometry(failures)
	_test_zone_and_travel_integration(failures)
	_test_floor_blueprints_and_localization(failures)
	_test_horizon_and_enclosure_classification(failures)
	_test_clear_rewards_scaling(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _eq(failures: Array[String], a, b, msg: String) -> void:
	if a != b:
		failures.append("%s (got %s, want %s)" % [msg, str(a), str(b)])


static func _ok(failures: Array[String], cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


static func _test_order_and_progression(failures: Array[String]) -> void:
	_eq(failures, DungeonRules.ORDER.size(), 7, "exactly 7 dungeons")
	var prev_eff_max := 0
	var prev_min_rec := 0
	for i in DungeonRules.ORDER.size():
		var did := str(DungeonRules.ORDER[i])
		_ok(failures, DungeonRules.is_dungeon_zone(did), "is_dungeon_zone true for %s" % did)
		var spec := DungeonRules.dungeon_spec(did)
		_eq(failures, int(spec["tier"]), i + 1, "tier matches index for %s" % did)
		var eff_1 := DungeonRules.effective_floor(did, 1)
		var eff_5 := DungeonRules.effective_floor(did, 5)
		_eq(failures, eff_1, prev_eff_max + 1, "contiguous eff_floor start for %s" % did)
		_eq(failures, eff_5, eff_1 + 4, "5 floors per dungeon for %s" % did)
		prev_eff_max = eff_5
		var min_rec := int(spec["min_rec_level"])
		_ok(failures, min_rec > prev_min_rec, "min_rec_level rises monotonically for %s" % did)
		prev_min_rec = min_rec
		_ok(failures, not str(spec["boss"]).is_empty(), "boss defined for %s" % did)
		_ok(failures, (spec["trash"] as Array).size() >= 2, "at least 2 trash creatures for %s" % did)
	_eq(failures, prev_eff_max, 35, "7 dungeons span effective floors 1..35")


static func _test_y_band_and_id_isolation(failures: Array[String]) -> void:
	var seen_bands := {}
	var seen_ys := []
	var seen_mob_ids := {}
	var seen_alq_ids := {}
	for did in DungeonRules.ORDER:
		for pvp in [false, true]:
			for fl in range(1, DungeonRules.FLOORS_PER_DUNGEON + 1):
				var bidx := DungeonRules.band_index(did, pvp, fl)
				_ok(failures, not seen_bands.has(bidx), "unique band_index %d" % bidx)
				seen_bands[bidx] = true
				var y := DungeonRules.band_y(did, pvp, fl)
				_ok(failures, y >= DungeonRules.Y_BASE, "band_y >= Y_BASE (%s)" % did)
				seen_ys.append(y)
				var dec := DungeonRules.decode_y(y)
				_eq(failures, str(dec["dungeon_id"]), did, "decode_y dungeon_id round-trip")
				_eq(failures, bool(dec["pvp"]), pvp, "decode_y pvp round-trip")
				_eq(failures, int(dec["floor"]), fl, "decode_y floor round-trip")
				var aid := DungeonRules.alquimista_id(did, pvp, fl)
				_ok(failures, not seen_alq_ids.has(aid), "unique alquimista_id %d" % aid)
				_ok(failures, TowerData.is_alquimista_id(aid), "TowerData recognizes dungeon alquimista %d" % aid)
				seen_alq_ids[aid] = true
				for slot in range(10):
					var mid := DungeonRules.mob_id(did, pvp, fl, slot)
					_ok(failures, mid >= DungeonRules.DUNGEON_MOB_ID_BASE, "mob_id in dungeon band")
					_ok(failures, not seen_mob_ids.has(mid), "unique dungeon mob_id %d" % mid)
					seen_mob_ids[mid] = true
	_eq(failures, seen_bands.size(), 70, "70 distinct (dungeon, pvp, floor) bands")
	seen_ys.sort()
	_ok(failures, float(seen_ys[seen_ys.size() - 1]) < 8192.0, "all 70 dungeon Y bands stay below 2^13 (8192) float32 cliff")
	var seen_buckets := {}
	for yv in seen_ys:
		var b := int(round(float(yv) / 100.0))
		_ok(failures, not seen_buckets.has(b), "unique 100m pawn-sync bucket for y=%.0f" % float(yv))
		seen_buckets[b] = true
		var aim_y := AimIndicator.floor_ground_y(float(yv) + 1.5)
		_ok(failures, absf(aim_y - (float(yv) + AimIndicator.GROUND_Y)) < 0.01, "AimIndicator.floor_ground_y matches y=%.0f" % float(yv))
	for i in range(1, seen_ys.size()):
		_ok(failures, float(seen_ys[i]) - float(seen_ys[i - 1]) >= DungeonRules.Y_GAP - 0.01, "Y bands separated by >= Y_GAP")


static func _test_castle_portal_geometry(failures: Array[String]) -> void:
	var portals := DungeonRules.castle_portals()
	_eq(failures, portals.size(), 7, "7 walk-in portals in Castle Main Square")
	for i in portals.size():
		var p: Dictionary = portals[i]
		var pos: Vector3 = p["pos"]
		var did := str(p["dungeon_id"])
		_ok(failures, Vector2(pos.x, pos.z).length() > 12.0, "portal %s clear of central fountain" % did)
		_ok(failures, Vector2(pos.x - DungeonRules.WARSTONE_POS.x, pos.z - DungeonRules.WARSTONE_POS.z).length() >= 4.0, "portal %s clear of Warstone" % did)
		_eq(failures, str(DungeonRules.nearest_castle_portal(pos).get("dungeon_id", "")), did, "walk-in trigger hits %s at portal center" % did)
		for j in range(i + 1, portals.size()):
			var other: Vector3 = (portals[j] as Dictionary)["pos"]
			_ok(failures, Vector2(pos.x - other.x, pos.z - other.z).length() >= 5.0, "portals %d and %d spaced >= 5m" % [i, j])
	_ok(failures, DungeonRules.nearest_castle_portal(Vector3(0.0, 0.0, 14.0)).is_empty(), "Castle spawn does not trigger any portal")
	_ok(failures, DungeonRules.near_warstone(DungeonRules.WARSTONE_POS), "Warstone prompt active at Warstone")
	_ok(failures, not DungeonRules.near_warstone(Vector3(0.0, 0.0, 14.0)), "Warstone prompt off at Castle spawn")
	_ok(failures, DungeonRules.under_level_warning(1, DungeonRules.DUNGEON_ELVEN_WARD), "level 1 warns on Elven Ward")
	_ok(failures, not DungeonRules.under_level_warning(1, DungeonRules.DUNGEON_LOWER_MINES), "level 1 does not warn on Lower Mines")


static func _test_zone_and_travel_integration(failures: Array[String]) -> void:
	for did in DungeonRules.ORDER:
		_ok(failures, ZoneRules.is_dungeon_zone(did), "ZoneRules recognizes %s" % did)
		_eq(failures, ZoneRules.playable_zone(did), did, "playable_zone allows %s even with hunt_enabled=false" % did)
		_ok(failures, not ZoneRules.allows_pvp(did, false), "PvE dungeon disallows PvP for %s" % did)
		_ok(failures, ZoneRules.allows_pvp(did, true), "PvP dungeon allows PvP for %s" % did)
		var sp_pve := ZoneRules.spawn_point(did, 1, "aethor", 1, false)
		var sp_pvp := ZoneRules.spawn_point(did, 1, "aethor", 1, true)
		_ok(failures, absf(sp_pve.y - sp_pvp.y) >= DungeonRules.Y_GAP, "PvE and PvP spawns separated in Y for %s" % did)
		_ok(failures, ZoneRules.in_safe_zone(did, sp_pve), "spawn point inside Safe Zone for %s" % did)
		_eq(failures, TravelRules.travel_error(999, ZoneRules.ZONE_CASTLE, did), "travel_portal_only", "map fast travel rejects dungeon %s" % did)


static func _test_floor_blueprints_and_localization(failures: Array[String]) -> void:
	for lang in Locale.CODES:
		var clear_fmt := Locale.line(lang, "dungeon_floor_clear")
		_ok(failures, "%d" in clear_fmt, "dungeon_floor_clear has %%d placeholder in %s" % lang)
		_ok(failures, not (clear_fmt % 2).is_empty(), "dungeon_floor_clear formats cleanly in %s" % lang)
	for did in DungeonRules.ORDER:
		var dspec := DungeonRules.dungeon_spec(did)
		for lang in Locale.CODES:
			_ok(failures, not Locale.line(lang, str(dspec["name_key"])).is_empty(), "dungeon name localized (%s, %s)" % [did, lang])
		for fl in range(1, DungeonRules.FLOORS_PER_DUNGEON + 1):
			var fspec := TowerFloors.spec_for_dungeon(did, fl)
			_eq(failures, str(fspec["dungeon_id"]), did, "spec_for_dungeon id matches")
			_eq(failures, int(fspec["local_floor"]), fl, "spec_for_dungeon local_floor matches")
			var obs: Array = fspec.get("obstacles", [])
			for slot_i in range(6):
				var sp := DungeonRules.spawn_point(did, false, fl, slot_i)
				_ok(failures, TowerFloors._pos_clear_of_obstacles(sp, obs, 0.45), "%s floor %d spawn slot %d clear of obstacles" % [did, fl, slot_i])
			var enemies: Array = fspec["enemies"]
			var trash_n := 0
			var boss_n := 0
			var has_iconic_boss := false
			for e in enemies:
				var ed: Dictionary = e
				var epos: Vector3 = ed["pos"]
				_ok(failures, TowerFloors._pos_clear_of_obstacles(epos, obs, 0.45), "%s floor %d mob %s at (%.1f,%.1f) clear of obstacle" % [did, fl, str(ed["creature"]), epos.x, epos.z])
				var code := str(ed["creature"])
				_ok(failures, TowerData.CREATURE_SCALE.has(code), "creature %s in TowerData.CREATURE_SCALE" % code)
				for lang in Locale.CODES:
					_ok(failures, not Locale.line(lang, "mob_" + code).is_empty(), "mob_%s localized in %s" % [code, lang])
				if bool(ed["boss"]):
					boss_n += 1
					if code == str(dspec["boss"]):
						has_iconic_boss = true
				else:
					trash_n += 1
			_eq(failures, trash_n, 8, "%s floor %d has 8 trash mobs" % [did, fl])
			_ok(failures, boss_n >= 1, "%s floor %d has at least 1 boss" % [did, fl])
			if fl == 5:
				_ok(failures, has_iconic_boss, "%s floor 5 spawns iconic boss %s" % [did, str(dspec["boss"])])


static func _test_horizon_and_enclosure_classification(failures: Array[String]) -> void:
	var expected_enclosed := [
		DungeonRules.DUNGEON_LOWER_MINES,
		DungeonRules.DUNGEON_CONSTRUCT_FORGES,
		DungeonRules.DUNGEON_UNDERDARK_BREACH,
		DungeonRules.DUNGEON_SCROLL_VAULTS,
	]
	var expected_outdoor := [
		DungeonRules.DUNGEON_ELVEN_WARD,
		DungeonRules.DUNGEON_MYTHALLAR_SANCTUM,
		DungeonRules.DUNGEON_OBSIDIAN_SPIRE,
	]
	for did in DungeonRules.ORDER:
		var want_outdoor := expected_outdoor.has(did)
		var want_mode := TowerFloors.ENV_MODE_OUTDOOR if want_outdoor else TowerFloors.ENV_MODE_ENCLOSED
		_ok(failures, expected_enclosed.has(did) or expected_outdoor.has(did), "every dungeon classified: %s" % did)
		for fl in range(1, DungeonRules.FLOORS_PER_DUNGEON + 1):
			_eq(failures, TowerFloors.dungeon_env_mode(did, fl), want_mode, "%s floor %d env_mode" % [did, fl])
			_eq(failures, TowerFloors.is_outdoor_horizon(did, fl), want_outdoor, "%s floor %d is_outdoor_horizon" % [did, fl])
			var fspec := TowerFloors.spec_for_dungeon(did, fl)
			_eq(failures, str(fspec.get("env_mode", "")), want_mode, "%s floor %d spec env_mode" % [did, fl])
			_eq(failures, bool(fspec.get("is_outdoor", false)), want_outdoor, "%s floor %d spec is_outdoor" % [did, fl])
			var prof: Dictionary = fspec.get("biome_profile", {})
			_ok(failures, prof.has("minimap_ground") and prof.has("minimap_border"), "%s floor %d minimap palette" % [did, fl])
			_ok(failures, not (fspec.get("blocked_teases", []) as Array).is_empty(), "%s floor %d has visual teases" % [did, fl])
			if want_outdoor:
				_ok(failures, not (prof.get("horizon_landmarks", []) as Array).is_empty(), "%s outdoor floor %d has horizon landmarks" % [did, fl])
				_eq(failures, str(prof.get("ceiling_style", "")), "none", "%s outdoor floor %d has no roof" % [did, fl])
			else:
				_ok(failures, float(prof.get("ceiling_height", 0.0)) >= 10.0, "%s enclosed floor %d has sealed ceiling height" % [did, fl])
				_ok(failures, str(prof.get("ceiling_style", "none")) != "none", "%s enclosed floor %d has ceiling style" % [did, fl])


static func _test_clear_rewards_scaling(failures: Array[String]) -> void:
	var prev_xp := 0
	for did in DungeonRules.ORDER:
		var pve := DungeonRules.clear_bonus_rewards(did, false, false)
		var pvp := DungeonRules.clear_bonus_rewards(did, true, false)
		var perf := DungeonRules.clear_bonus_rewards(did, false, true)
		_ok(failures, int(pve["exp"]) > prev_xp, "clear bonus XP rises for %s" % did)
		_eq(failures, int(pvp["exp"]), int(pve["exp"]) * TowerData.PVP_XP_MULT, "PvP doubles clear bonus XP for %s" % did)
		_ok(failures, int(perf["exp"]) > int(pve["exp"]), "perfect party raises clear XP for %s" % did)
		_ok(failures, int(pve["gold"]) > 0 and int(pve["eth_shards"]) > 0, "clear bonus awards gold and shards for %s" % did)
		prev_xp = int(pve["exp"])
