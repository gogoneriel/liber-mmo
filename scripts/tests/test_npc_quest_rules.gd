extends RefCounted
## Unit tests for the NPC quest-giver loop in QuestRules.


static func run() -> Dictionary:
	# The hunt quests are tested open; ZoneRules tests cover the closed default.
	var was_open := ZoneRules.hunt_enabled
	ZoneRules.hunt_enabled = true
	var result := _run_open()
	ZoneRules.hunt_enabled = was_open
	return result


static func _run_open() -> Dictionary:
	var failures: Array[String] = []

	for qid in QuestRules.NPC_QUEST_ORDER:
		if not QuestRules.NPC_CATALOG.has(qid):
			failures.append("order lists unknown quest %s" % qid)
	for qid in QuestRules.NPC_CATALOG.keys():
		var def: Dictionary = QuestRules.NPC_CATALOG[qid]
		var reward_item := str(def.get("reward_item", ""))
		if not reward_item.is_empty() and not ItemRules.known_gear(reward_item):
			failures.append("quest %s rewards unknown gear %s" % [qid, reward_item])
		var prereq := str(def.get("prereq", ""))
		if not prereq.is_empty() and not QuestRules.NPC_CATALOG.has(prereq):
			failures.append("quest %s has unknown prereq" % qid)
		if str(def["kind"]) == "gather_item" and not ItemRules.known_material(str(def["target_code"])):
			failures.append("quest %s gathers unknown material" % qid)

	var state := QuestRules.default_npc_state()
	if QuestRules.npc_marker_for("comandante_guarda", state, 1) != "available":
		failures.append("fresh player must see a ! on the comandante")
	var acc := QuestRules.accept_npc_quest(state, "npc_welcome_patrol", 1)
	if not bool(acc["ok"]):
		failures.append("accepting the first quest should work")
	state = acc["state"]
	if bool(QuestRules.accept_npc_quest(state, "npc_welcome_patrol", 1)["ok"]):
		failures.append("an active quest cannot be accepted twice")
	# Accepting all Lv 1 non-repeatable + repeatable quests on comandante leaves only "active"
	var all_acc := state.duplicate(true)
	for qid in ["q_meet_trainer", "q_rep_mines_kill", "npc_bounty_meadow"]:
		var r := QuestRules.accept_npc_quest(all_acc, qid, 1)
		if bool(r["ok"]):
			all_acc = r["state"]
	if QuestRules.npc_marker_for("comandante_guarda", all_acc, 1) != "active":
		failures.append("active-only quests should show a grey ?")

	# Wrong creature/zone do not count; three brutes in the meadow do.
	var wrong := QuestRules.record_npc_kill(state, "obsidian_stalker", "hunt_meadow", false)
	if bool(wrong["changed"]):
		failures.append("the wrong creature must not progress the quest")
	var wrong_zone := QuestRules.record_npc_kill(state, "crypt_brute", "hunt_ruins", false)
	if bool(wrong_zone["changed"]):
		failures.append("the wrong zone must not progress the quest")
	for i in 3:
		var kill := QuestRules.record_npc_kill(state, "crypt_brute", "hunt_meadow", false)
		state = kill["state"]
		if i == 2 and (kill["newly_ready"] as Array).is_empty():
			failures.append("the third kill must flag the quest ready")
	if QuestRules.npc_marker_for("comandante_guarda", state, 1) != "turnin":
		failures.append("a finished quest shows a gold ?")
	var extra := QuestRules.record_npc_kill(state, "crypt_brute", "hunt_meadow", false)
	if bool(extra["changed"]):
		failures.append("progress must stop at the target")

	var early := QuestRules.turnin_npc_quest(acc["state"], "npc_welcome_patrol")
	if bool(early["ok"]):
		failures.append("turn-in before completion must fail")
	var done := QuestRules.turnin_npc_quest(state, "npc_welcome_patrol")
	if not bool(done["ok"]) or int((done["reward"] as Dictionary)["exp"]) <= 0:
		failures.append("turn-in should pay rewards")
	state = done["state"]
	if bool(QuestRules.turnin_npc_quest(state, "npc_welcome_patrol")["ok"]):
		failures.append("a one-shot quest cannot be turned in twice")
	if QuestRules.npc_quest_status(state, "npc_welcome_patrol") != "completed":
		failures.append("status should read completed")

	# Chains and level gates.
	if QuestRules.npc_quest_status(state, "npc_meadow_stones", 2) != "available":
		failures.append("finishing the patrol must unlock the stones quest")
	if QuestRules.npc_quest_status(QuestRules.default_npc_state(), "npc_meadow_stones", 5) != "locked":
		failures.append("a chain quest stays locked without its prereq")
	if QuestRules.npc_quest_status(QuestRules.default_npc_state(), "npc_abyss_eye", 5) != "locked":
		failures.append("level gate must hold")

	# Repeatable quests re-open after turn-in.
	var rep := QuestRules.accept_npc_quest(QuestRules.default_npc_state(), "npc_bounty_meadow", 1)
	var rstate: Dictionary = rep["state"]
	for i in 5:
		rstate = QuestRules.record_npc_kill(rstate, "crypt_brute", "hunt_meadow", false)["state"]
	rstate = QuestRules.turnin_npc_quest(rstate, "npc_bounty_meadow")["state"]
	if QuestRules.npc_quest_status(rstate, "npc_bounty_meadow", 1) != "available":
		failures.append("repeatable quests must become available again")

	# Gather quests consume materials on turn-in.
	var gq := QuestRules.accept_npc_quest(QuestRules.default_npc_state(), "npc_alquimista_shards", 1)
	var mats := {"obsidian_shard": 3}
	if QuestRules.npc_quest_progress(gq["state"], "npc_alquimista_shards", mats) != 2:
		failures.append("gather progress reads the bag, clamped at target")
	var gturn := QuestRules.turnin_npc_quest(gq["state"], "npc_alquimista_shards", mats)
	if not bool(gturn["ok"]) or int((gturn["materials"] as Dictionary).get("obsidian_shard", 0)) != 1:
		failures.append("gather turn-in must consume exactly the target amount")

	# Abandon and sanitize.
	var ab := QuestRules.abandon_npc_quest(acc["state"], "npc_welcome_patrol")
	if not bool(ab["ok"]) or (ab["state"] as Dictionary).has("npc_welcome_patrol"):
		failures.append("abandoning a fresh quest clears it")
	var dirty := QuestRules.sanitize_npc_state({"npc_welcome_patrol": {"status": "active", "progress": 999}, "evil": {"status": "active"}})
	if int((dirty["npc_welcome_patrol"] as Dictionary)["progress"]) != 3 or dirty.has("evil"):
		failures.append("sanitize clamps progress and drops unknown quests")

	# Live Castle + Dungeon onboarding chain (works even when hunt_enabled == false)
	var prev_hunt := ZoneRules.hunt_enabled
	ZoneRules.hunt_enabled = false
	var cstate := QuestRules.default_npc_state()
	if QuestRules.npc_quest_status(cstate, "q_meet_trainer", 1) != "available":
		failures.append("q_meet_trainer must be available with hunt_enabled=false")
	cstate = QuestRules.accept_npc_quest(cstate, "q_meet_trainer", 1)["state"]
	var tr_obj := QuestRules.tracked_objective(cstate, 1, {}, "paladin")
	if str(tr_obj.get("kind", "")) != "npc" or str(tr_obj.get("code", "")) != "mestre_guerra":
		failures.append("q_meet_trainer tracked_objective should point to mestre_guerra for paladin")
	var visit := QuestRules.record_npc_action(cstate, "visit_trainer", "own_trainer")
	if not bool(visit["changed"]) or (visit["newly_ready"] as Array).is_empty():
		failures.append("visiting trainer must complete q_meet_trainer")
	cstate = QuestRules.turnin_npc_quest(visit["state"], "q_meet_trainer")["state"]
	if QuestRules.npc_quest_status(cstate, "q_mines_hunt", 1) != "available":
		failures.append("q_mines_hunt must unlock after q_meet_trainer")
	cstate = QuestRules.accept_npc_quest(cstate, "q_mines_hunt", 1)["state"]
	var p_obj := QuestRules.tracked_objective(cstate, 1, {}, "paladin")
	if str(p_obj.get("kind", "")) != "portal" or str(p_obj.get("code", "")) != DungeonRules.DUNGEON_LOWER_MINES:
		failures.append("q_mines_hunt tracked_objective should point to Lower Mines portal")
	for _i in 5:
		cstate = QuestRules.record_npc_kill(cstate, "crypt_brute", DungeonRules.DUNGEON_LOWER_MINES, false)["state"]
	cstate = QuestRules.turnin_npc_quest(cstate, "q_mines_hunt")["state"]

	# Kill-to-drop quest: active-only quest drop eligibility + cleanup on abandon/turn-in
	if QuestRules.active_quest_drop_for(cstate, DungeonRules.DUNGEON_LOWER_MINES, {}) != "":
		failures.append("quest drop must NOT roll before q_mines_drops is accepted")
	cstate = QuestRules.accept_npc_quest(cstate, "q_mines_drops", 2)["state"]
	if QuestRules.active_quest_drop_for(cstate, DungeonRules.DUNGEON_LOWER_MINES, {}) != "mine_trinket":
		failures.append("active q_mines_drops must request mine_trinket in Lower Mines")
	if QuestRules.active_quest_drop_for(cstate, DungeonRules.DUNGEON_ELVEN_WARD, {}) != "":
		failures.append("mine_trinket must not roll in wrong dungeon")
	if QuestRules.active_quest_drop_for(cstate, DungeonRules.DUNGEON_LOWER_MINES, {"mine_trinket": 3}) != "":
		failures.append("mine_trinket must stop rolling once target is reached")
	if not ItemRules.is_quest_material("mine_trinket"):
		failures.append("mine_trinket must be flagged quest_only")
	var cleaned := QuestRules.cleanup_quest_materials(QuestRules.default_npc_state(), {"mine_trinket": 2, "obsidian_shard": 5}, "q_mines_drops")
	if cleaned.has("mine_trinket") or int(cleaned.get("obsidian_shard", 0)) != 5:
		failures.append("cleanup_quest_materials must remove only the quest_only material")
	ZoneRules.hunt_enabled = prev_hunt

	# --- The full -1500 Netheriel saga: walk every campaign quest in order,
	# completing each and verifying the chain unlocks the next one.
	var saga := QuestRules.default_npc_state()
	var saga_mats := {}
	var saga_level := 50
	var last_qid := ""
	for qid in QuestRules.NPC_QUEST_ORDER:
		var def: Dictionary = QuestRules.NPC_CATALOG[qid]
		if bool(def.get("repeatable", false)) or not str(qid).begins_with("q_"):
			continue
		if QuestRules.npc_quest_status(saga, qid, saga_level, saga_mats) != "available":
			failures.append("saga: %s must be available after %s" % [qid, last_qid])
			break
		var acc2 := QuestRules.accept_npc_quest(saga, qid, saga_level)
		if not bool(acc2["ok"]):
			failures.append("saga: accepting %s failed" % qid)
			break
		saga = acc2["state"]
		var kind := str(def["kind"])
		var target := int(def["target"])
		if kind == "visit_trainer" or kind == "learn_skill":
			var act := QuestRules.record_npc_action(saga, kind, "own_trainer")
			saga = act["state"]
		elif kind == "visit_npc":
			var act2 := QuestRules.record_npc_action(saga, "visit_npc", str(def["target_code"]))
			saga = act2["state"]
		elif kind == "use_skill" or kind == "forge_or_potion" or kind == "arena_action":
			for _i in target:
				saga = QuestRules.record_npc_action(saga, kind, str(def["target_code"]))["state"]
		elif kind == "reach_floor":
			saga = QuestRules.record_npc_floor(saga, str(def.get("zone_id", "")), target)["state"]
		elif kind == "kill_mob":
			for _i in target:
				saga = QuestRules.record_npc_kill(saga, "crypt_brute", str(def["zone_id"]), false)["state"]
		elif kind == "clear_boss":
			saga = QuestRules.record_npc_kill(saga, "the_boss", str(def["target_code"]), true)["state"]
		elif kind == "gather_item":
			saga_mats[str(def["target_code"])] = target
		if QuestRules.npc_quest_status(saga, qid, saga_level, saga_mats) != "ready_to_turn_in":
			failures.append("saga: %s (%s) must be ready after its objective" % [qid, kind])
			break
		var turn := QuestRules.turnin_npc_quest(saga, qid, saga_mats, "warrior")
		if not bool(turn["ok"]):
			failures.append("saga: turning in %s failed (%s)" % [qid, str(turn["error"])])
			break
		if qid == "q_mines_boss":
			var rw: Dictionary = turn["reward"]
			if str(rw.get("item_id", "")).is_empty() or not ItemRules.known_gear(str(rw.get("item_id", ""))):
				failures.append("q_mines_boss turn-in must award valid class gear")
		saga = turn["state"]
		saga_mats = turn["materials"]
		last_qid = qid
	if failures.is_empty():
		for qid in QuestRules.NPC_QUEST_ORDER:
			var def2: Dictionary = QuestRules.NPC_CATALOG[qid]
			if bool(def2.get("repeatable", false)) or not str(qid).begins_with("q_"):
				continue
			if QuestRules.npc_quest_status(saga, qid, saga_level, {}) != "completed":
				failures.append("saga: %s should read completed at the end" % qid)

	# Retroactive soft-lock prevention: learning a skill / forging a relic / reaching Floor 3
	# BEFORE accepting the quest must credit it automatically via sync_retroactive_progress.
	var retro := {
		"q_learn_skill": {"status": "active", "progress": 0},
		"q_alchemist_brew": {"status": "active", "progress": 0},
		"q_warstone_oath": {"status": "active", "progress": 0},
	}
	var retro_res := QuestRules.sync_retroactive_progress(retro, ["strike", "cleave"], true, 3)
	if not bool(retro_res["changed"]):
		failures.append("sync_retroactive_progress must credit already-earned skill/relic/floor")
	var r_after: Dictionary = retro_res["state"]
	for rq in ["q_learn_skill", "q_alchemist_brew", "q_warstone_oath"]:
		if QuestRules.npc_quest_status(r_after, rq, 10) != "ready_to_turn_in":
			failures.append("retroactive sync failed to ready %s" % rq)

	# Class-appropriate milestone weapon rewards across all 6 classes
	for cls in ["paladin", "warrior", "assassin", "archer", "white_mage", "black_mage"]:
		var g1 := QuestRules.reward_gear_for_class("q_mines_boss", cls)
		if g1.is_empty() or not ItemRules.known_gear(g1):
			failures.append("q_mines_boss must resolve valid gear for %s" % cls)

	# Localization helpers (PT-BR + EN) & focused compass tracking
	if QuestRules.quest_title("q_combat_drill", "pt").is_empty() or QuestRules.quest_title("q_combat_drill", "en").is_empty():
		failures.append("quest_title must return non-empty PT and EN titles for q_combat_drill")
	if QuestRules.quest_tip("q_combat_drill", "en").is_empty():
		failures.append("quest_tip must return control hint for q_combat_drill")
	var focus_state := {
		"q_mines_hunt": {"status": "active", "progress": 2},
		"q_combat_drill": {"status": "active", "progress": 1},
	}
	var focus_obj := QuestRules.tracked_objective(focus_state, 2, {}, "paladin", "q_combat_drill")
	if str(focus_obj.get("qid", "")) != "q_combat_drill" or int(focus_obj.get("progress", -1)) != 1 or int(focus_obj.get("target", 0)) != 3:
		failures.append("tracked_objective must honor focused_qid and expose progress/target")

	# The six campaign givers each carry part of the saga, and every
	# campaign quest has full PT-BR dialogue lines.
	var givers := {}
	for qid in QuestRules.NPC_QUEST_ORDER:
		var def3: Dictionary = QuestRules.NPC_CATALOG[qid]
		if bool(def3.get("repeatable", false)) or not str(qid).begins_with("q_"):
			continue
		var giver := str(def3["giver"])
		givers[giver] = int(givers.get(giver, 0)) + 1
		for line_key in ["intro", "accept", "done"]:
			if NpcDialogue.quest_line(giver, qid, line_key).is_empty():
				failures.append("dialogue: %s/%s has no %s line" % [giver, qid, line_key])
	for wanted in ["comandante_guarda", "guardiao_torre", "arauto_guerra", "mestre_arcano", "alquimista", "mestre_arena"]:
		if not givers.has(wanted):
			failures.append("saga: giver %s carries no campaign quest" % wanted)
		elif NpcDialogue.greeting(wanted).is_empty():
			failures.append("dialogue: %s has no greeting" % wanted)

	# The tier 4-6 quest materials exist and are quest-only.
	for mat in ["breach_ichor", "vault_scroll", "sanctum_ether"]:
		if not ItemRules.known_material(mat):
			failures.append("material %s must exist" % mat)
		elif not ItemRules.is_quest_material(mat):
			failures.append("material %s must be quest_only" % mat)

	return {"pass": failures.is_empty(), "failures": failures}
