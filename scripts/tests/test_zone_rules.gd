extends RefCounted
## Unit tests for ZoneRules: Y isolation, portals, NPCs, hunt spawns.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var was_open := ZoneRules.hunt_enabled
	ZoneRules.hunt_enabled = true
	_check_open(failures)
	ZoneRules.hunt_enabled = false
	_check_closed(failures)
	ZoneRules.hunt_enabled = was_open
	return {"pass": failures.is_empty(), "failures": failures}


## Hunting zones closed (the live default): nothing reaches a player.
static func _check_closed(failures: Array[String]) -> void:
	if not ZoneRules.portals_in_zone(ZoneRules.ZONE_CASTLE).is_empty():
		failures.append("closed: the castle must show no hunt portals")
	if not ZoneRules.nearest_portal(ZoneRules.ZONE_CASTLE, Vector3(0.0, 0.0, 35.0)).is_empty():
		failures.append("closed: the south gate must have no portal in reach")
	if ZoneRules.npcs_in_zone(ZoneRules.ZONE_CASTLE).is_empty():
		failures.append("closed: the Comandante da Guarda must remain in Castle Square for live dungeon quests")
	for hz in ZoneRules.HUNT_ZONES:
		if not ZoneRules.npcs_in_zone(str(hz)).is_empty():
			failures.append("closed: %s must have no NPCs" % hz)
		if ZoneRules.playable_zone(str(hz)) != ZoneRules.ZONE_CASTLE:
			failures.append("closed: a saved %s slot must start in the castle" % hz)
	if ZoneRules.playable_zone(ZoneRules.ZONE_WAR) != ZoneRules.ZONE_WAR:
		failures.append("closed: the war zone is not a hunt zone")
	if ZoneRules.portals_in_zone(ZoneRules.ZONE_WAR).is_empty():
		failures.append("closed: the war zone keeps its way home")
	for qid in QuestRules.NPC_QUEST_ORDER:
		var hunt_quest := ZoneRules.is_hunt_zone(str((QuestRules.NPC_CATALOG[qid] as Dictionary).get("zone_id", "")))
		if QuestRules.npc_quest_open(str(qid)) == hunt_quest:
			failures.append("closed: quest %s open state is wrong" % qid)
	if QuestRules.open_npc_quest_order().is_empty():
		failures.append("closed: live Castle + Dungeon quests must remain open when hunt zones are closed")
	var res := QuestRules.accept_npc_quest(QuestRules.default_npc_state(), "npc_welcome_patrol", 5)
	if bool(res["ok"]) or str(res["error"]) != "closed":
		failures.append("closed: a hunt quest cannot be accepted")


static func _check_open(failures: Array[String]) -> void:
	# Zones live on distinct Y bands and map back from their own height.
	var seen := {}
	for z in ZoneRules.ALL_ZONES:
		var y := ZoneRules.zone_y(str(z))
		if seen.has(y):
			failures.append("zone %s shares y=%s with another zone" % [z, str(y)])
		seen[y] = true
		if str(z) != ZoneRules.ZONE_TOWER and ZoneRules.zone_for_y(y - 1.0) != str(z):
			failures.append("zone_for_y must map %s's own height back to it" % z)
	if ZoneRules.normalize_zone("../etc") != ZoneRules.ZONE_CASTLE:
		failures.append("unknown zones normalize to the castle")

	# Spawn points sit inside their own zone band and inside the arena.
	for z in [ZoneRules.ZONE_CASTLE, ZoneRules.ZONE_HUNT_MEADOW, ZoneRules.ZONE_HUNT_RUINS, ZoneRules.ZONE_HUNT_ABYSS, ZoneRules.ZONE_WAR]:
		var p := ZoneRules.spawn_point(str(z), 3, "aethor", 1)
		if absf(p.y - ZoneRules.zone_y(str(z))) > 3.0:
			failures.append("spawn for %s is off its Y band: %s" % [z, str(p)])
		var max_extent := WarCastleLayout.OUTER_HALF_EXTENT if str(z) == ZoneRules.ZONE_WAR else 48.0
		if absf(p.x) > max_extent or absf(p.z) > max_extent:
			failures.append("spawn for %s is outside the arena" % z)

	# Portals connect zones both ways and sit on their zone's floor.
	for portal in ZoneRules.PORTALS:
		var spec: Dictionary = portal
		var pos: Vector3 = spec["pos"]
		if absf(pos.y - ZoneRules.zone_y(str(spec["from_zone"]))) > 0.5:
			failures.append("portal %s is off its floor" % str(spec["id"]))
		if not ZoneRules.ZONES.has(str(spec["to_zone"])):
			failures.append("portal %s targets an unknown zone" % str(spec["id"]))
	for hz in ZoneRules.HUNT_ZONES:
		var back := false
		for portal in ZoneRules.portals_in_zone(str(hz)):
			if str((portal as Dictionary)["to_zone"]) == ZoneRules.ZONE_CASTLE:
				back = true
		if not back:
			failures.append("hunt zone %s needs a portal home" % hz)
	var near := ZoneRules.nearest_portal(ZoneRules.ZONE_CASTLE, Vector3(0.0, 0.0, 35.0))
	if near.is_empty():
		failures.append("castle south gate should find a portal")
	if not ZoneRules.nearest_portal(ZoneRules.ZONE_CASTLE, Vector3(0.0, 0.0, 0.0)).is_empty():
		failures.append("no portal should be in reach at the fountain")

	# Hunt spawns: ids unique, inside the arena, on the zone's floor, levels in range.
	var ids := {}
	for hz in ZoneRules.HUNT_ZONES:
		var zi := ZoneRules.zone_index_for_hunt(str(hz))
		var spawns: Array = ZoneRules.HUNT_SPAWNS[hz]
		var spec := ZoneRules.zone_spec(str(hz))
		var boss_count := 0
		for i in spawns.size():
			var sp: Dictionary = spawns[i]
			var mid := ZoneRules.hunt_mob_id(zi, i)
			if ids.has(mid):
				failures.append("duplicate hunt mob id %d" % mid)
			ids[mid] = true
			var p: Vector3 = sp["pos"]
			if absf(p.y - float(spec["y"])) > 2.0 or absf(p.x) > 46.0 or absf(p.z) > 46.0:
				failures.append("mob %d out of bounds %s" % [mid, str(p)])
			if ZoneRules.in_safe_zone(str(hz), p):
				failures.append("mob %d spawns inside the safe camp" % mid)
			if int(sp["level"]) > int(spec["max_level"]) + 1 or int(sp["level"]) < int(spec["min_level"]) - 1:
				failures.append("mob %d level %d outside zone range" % [mid, int(sp["level"])])
			if TowerData.creature_mesh(str(sp["code"])).is_empty():
				failures.append("mob %d has no mesh" % mid)
			if bool(sp["boss"]):
				boss_count += 1
		if boss_count != 1:
			failures.append("%s needs exactly one field boss" % hz)
	if ZoneRules.hunt_mob_id(0, 0) < ZoneRules.HUNT_MOB_ID_BASE:
		failures.append("hunt mob ids must not collide with war/tower ids")

	# Safe camp and PvP flags.
	var camp := ZoneRules.spawn_point(ZoneRules.ZONE_HUNT_MEADOW, 1)
	if not ZoneRules.in_safe_zone(ZoneRules.ZONE_HUNT_MEADOW, camp):
		failures.append("the hunting-zone spawn must be inside the safe camp")
	if ZoneRules.allows_pvp(ZoneRules.ZONE_CASTLE) or not ZoneRules.allows_pvp(ZoneRules.ZONE_WAR):
		failures.append("castle is peaceful, war is PvP")

	# Quest-giver NPCs exist where the quest catalog expects them.
	for npc in ZoneRules.ZONE_NPCS:
		var code := str((npc as Dictionary)["code"])
		if QuestRules.npc_quests_for_giver(code).is_empty():
			failures.append("npc %s gives no quests" % code)
		if not ZoneRules.is_zone_npc_id(int((npc as Dictionary)["id"])):
			failures.append("npc %s is not resolvable by id" % code)
	if ZoneRules.npcs_in_zone(ZoneRules.ZONE_HUNT_RUINS).size() != 1:
		failures.append("ruins should have its erudito")
