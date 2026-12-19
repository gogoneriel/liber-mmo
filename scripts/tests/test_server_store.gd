extends RefCounted
## Unit tests for ServerStore: roster persistence, global unique names,
## .bak recovery, cross-process merge, and the auction ledger.

const ROSTER := "user://_t_store_roster.cfg"
const AUCTION := "user://_t_store_auction.cfg"
const NAMES := "user://_t_store_names.cfg"
const ECONOMY := "user://_t_store_economy.cfg"
const GM_QUEUE := "user://_t_store_gm_queue.cfg"
const GM_RECEIPTS := "user://_t_store_gm_receipts.cfg"
const GM_NOTICES := "user://_t_store_gm_notices.cfg"
const PRESENCE := "user://_t_store_presence.cfg"
const BUGS := "user://_t_store_bugs.cfg"
const ACTIVITY := "user://_t_store_activity.cfg"
const CASTLE_WAR := "user://_t_store_castle_war.cfg"


static func _reset() -> void:
	for path in [
		ROSTER, AUCTION, NAMES, ECONOMY, GM_QUEUE, GM_RECEIPTS, GM_NOTICES,
		PRESENCE, "user://_t_store_presence_7777.cfg", "user://_t_store_presence_7778.cfg", "user://_t_store_presence_7779.cfg",
		BUGS, ACTIVITY, CASTLE_WAR,
	]:
		ConfigFile.new().save(path)
		ConfigFile.new().save(ServerStore._bak_path(path))


static func _store() -> ServerStore:
	var store := ServerStore.new(ROSTER, AUCTION, NAMES, true, ECONOMY, GM_QUEUE, GM_NOTICES, PRESENCE, BUGS, ACTIVITY, GM_RECEIPTS, CASTLE_WAR)
	store.load_all()
	return store


static func run() -> Dictionary:
	var failures: Array[String] = []
	_reset()

	var a := _store()
	var made := a.create_character("acc_a", "Aldrin", "aethor", "paladin", {}, 1000)
	if not bool(made.get("ok", false)):
		failures.append("create_character should succeed for a fresh name: %s" % str(made))
	var dup := a.create_character("acc_b", "aldrin", "uni", "archer", {}, 1001)
	if bool(dup.get("ok", true)) or str(dup.get("error", "")) != "name_taken":
		failures.append("duplicate name (case-insensitive) must be rejected as name_taken")
	if not a.is_name_taken("ALDRIN"):
		failures.append("is_name_taken must be case-insensitive")
	if a.is_name_taken("Aldrin", "acc_a"):
		failures.append("own account must be able to keep its own name")
	var bad := a.create_character("acc_b", "x", "uni", "archer", {}, 1002)
	if bool(bad.get("ok", true)):
		failures.append("a one-letter name must be rejected")

	# Persistence survives a restart (new instance reads the files).
	var b := _store()
	var roster := b.get_roster("acc_a")
	if roster.size() != 1 or str((roster[0] as Dictionary).get("name", "")) != "Aldrin":
		failures.append("roster must persist across store instances")
	if not b.is_name_taken("aldrin"):
		failures.append("name index must be rebuilt from persisted rosters")

	# Progress mutation + deferred flush.
	var slot: Dictionary = (roster[0] as Dictionary).duplicate(true)
	slot["level"] = 12
	slot["exp"] = 345
	slot["gold"] = 777
	b.set_roster("acc_a", [slot], false)
	b.flush(false)
	var c := _store()
	var back: Dictionary = (c.get_roster("acc_a")[0] as Dictionary)
	if int(back.get("level", 0)) != 12 or int(back.get("exp", 0)) != 345:
		failures.append("level/exp must persist after flush")

	# Two processes: each only overwrites the accounts it changed.
	var p1 := _store()
	var p2 := _store()
	var s1 := (p1.get_roster("acc_a")[0] as Dictionary).duplicate(true)
	s1["gold"] = 901
	p1.set_roster("acc_a", [s1], true)
	var made2 := p2.create_character("acc_z", "Zorro", "drakhar", "assassin", {}, 2000)
	if not bool(made2.get("ok", false)):
		failures.append("second process must be able to create another account's character")
	var merged := _store()
	if int((merged.get_roster("acc_a")[0] as Dictionary).get("gold", 0)) != 901:
		failures.append("process 2 flush must not clobber process 1's acc_a update")
	if merged.get_roster("acc_z").size() != 1:
		failures.append("process 2's new account must be on disk")
	var clash := p1.create_character("acc_q", "zorro", "uni", "archer", {}, 2001)
	if bool(clash.get("ok", true)):
		failures.append("name created by another process must be rejected after refresh_from_disk")

	# Cross-process refresh_account + update_slot (Castle 7777 <-> Tower 7778):
	# Castle creates a 2nd character "Erza" Lv 1, Tower refreshes from disk,
	# levels Erza to Lv 5 via update_slot, and Castle sees Lv 5 without
	# clobbering sibling slot "Aldrin".
	var castle := _store()
	var tower := _store()
	var made_erza := castle.create_character("acc_a", "Erza", "aethor", "warrior", {}, 2100)
	if not bool(made_erza.get("ok", false)):
		failures.append("castle create_character Erza must succeed")
	var erza_id := str((made_erza["slot"] as Dictionary).get("id", ""))
	var tower_roster := tower.get_roster("acc_a", true)
	var erza_on_tower := CharacterRosterRules.find_slot(tower_roster, erza_id)
	if erza_on_tower.is_empty() or str(erza_on_tower.get("name", "")) != "Erza":
		failures.append("tower get_roster(refresh=true) must see Erza created on castle")
	erza_on_tower["level"] = 5
	erza_on_tower["tower_level"] = 5
	erza_on_tower["exp"] = 42
	erza_on_tower["tower_exp"] = 42
	if not tower.update_slot("acc_a", erza_id, erza_on_tower, true):
		failures.append("tower update_slot must succeed for Erza")
	var castle_back := castle.get_roster("acc_a", true)
	var erza_on_castle := CharacterRosterRules.find_slot(castle_back, erza_id)
	if int(erza_on_castle.get("level", 0)) != 5 or int(erza_on_castle.get("tower_level", 0)) != 5:
		failures.append("castle get_roster(refresh=true) must read Erza Lv 5 written by tower")
	if castle_back.size() != 2 or str((castle_back[0] as Dictionary).get("name", "")) != "Aldrin":
		failures.append("update_slot must preserve sibling slot Aldrin")

	# Corrupt primary falls back to the .bak copy.
	var writer := _store()
	var s2 := (writer.get_roster("acc_a")[0] as Dictionary).duplicate(true)
	s2["gold"] = 1234
	writer.set_roster("acc_a", [s2], true)
	var s3 := s2.duplicate(true)
	s3["gold"] = 4321
	writer.set_roster("acc_a", [s3], true)
	var junk := ConfigFile.new()
	junk.save(ROSTER)
	var recovered := _store()
	if recovered.get_roster("acc_a").is_empty():
		failures.append("an emptied primary roster must recover from .bak")

	# Auction ledger round trip.
	var st := AuctionRules.create_state()
	st["next_id"] = 42
	var d := _store()
	d.mark_auction_dirty(st, true)
	var e := _store()
	if int(e.get_auction_state().get("next_id", 0)) != 42:
		failures.append("auction state must persist")

	# The castle box and the staker pool survive a restart, with a .bak copy.
	var eco := _store()
	eco.set_economy(1234, 56, true)
	eco.set_economy(1500, 70, true)
	var eco_back := _store()
	var saved := eco_back.get_economy()
	if int(saved["castle_box"]) != 1500 or int(saved["sleth_staker_pool"]) != 70:
		failures.append("economy pools must persist: %s" % str(saved))
	ConfigFile.new().save(ECONOMY)
	var eco_rec := _store()
	if int(eco_rec.get_economy()["castle_box"]) != 1234:
		failures.append("economy must recover from the .bak copy")
	eco_rec.set_economy(-5, -9)
	if int(eco_rec.get_economy()["castle_box"]) != 0:
		failures.append("negative pools must clamp to zero")

	# GM action queue + single-writer receipts + offline notices + presence + bugs + activity.
	var gm := _store()
	var enq := gm.enqueue_gm_action({
		"action_id": "gm_test_1",
		"account_key": "acc_a",
		"char_id": "c1",
		"type": "set_level_exp",
		"reason": "Restore lost level",
		"gm_actor": "gm-owner",
		"params": {"level": 5, "exp": 0},
		"created_at": 2000,
	})
	if not bool(enq.get("ok", false)):
		failures.append("enqueue_gm_action must accept valid action")
	if gm.list_pending_gm_actions().size() != 1:
		failures.append("list_pending_gm_actions must return 1 pending action")
	gm.complete_gm_action("gm_test_1", "applied", 7777, 2005, "Level 1 -> 5")
	if not gm.list_pending_gm_actions().is_empty():
		failures.append("completed GM action must no longer appear pending")
	var rec := gm.get_gm_receipt("gm_test_1")
	if str(rec.get("status", "")) != "applied" or int(rec.get("applied_port", 0)) != 7777:
		failures.append("gm receipt must record applied status and port")

	gm.queue_gm_notice("acc_a", "c1", {"id": "gm_test_1", "text": "Restored to Lv 5"})
	var popped := gm.pop_gm_notices("acc_a", "c1")
	if popped.size() != 1 or str((popped[0] as Dictionary).get("text", "")) != "Restored to Lv 5":
		failures.append("pop_gm_notices must return queued notice once")
	if not gm.pop_gm_notices("acc_a", "c1").is_empty():
		failures.append("pop_gm_notices must clear delivered notices")

	gm.write_presence(7777, {}, 3000)
	gm.write_presence(7778, {"acc_a:c1": {"account_key": "acc_a", "char_id": "c1", "zone_id": "tower", "port": 7778}}, 3000)
	if not gm.is_character_online_elsewhere("acc_a", "c1", 7777, 3005):
		failures.append("character online on 7778 must be detected as online elsewhere from 7777")
	if gm.is_character_online_elsewhere("acc_a", "c1", 7777, 3050):
		failures.append("stale presence lease must not block offline GM action")

	var aldrin_id := str((made["slot"] as Dictionary).get("id", ""))
	gm.rename_character_index("acc_a", aldrin_id, "Aldrin", "Erza", true)
	if gm.is_name_taken("Aldrin") or not gm.is_name_taken("Erza"):
		failures.append("rename_character_index must release old name and register new name")

	gm.add_bug_report(BugReportRules.make_ticket("bug_t1", "acc_a", "c1", "Aldrin", "level_progress", "Test", "Lost level", {}, 3010))
	if gm.list_bug_reports().size() != 1:
		failures.append("bug report must persist in server_bug_reports.cfg")

	gm.append_activity("acc_a", "c1", AuditRules.make_activity_entry(3020, "level_change", "Level 1 -> 5"))
	var act := gm.get_activity("acc_a", "c1", 10)
	if act.size() != 1 or str((act[0] as Dictionary).get("summary", "")) != "Level 1 -> 5":
		failures.append("activity log must persist per character")

	# Castle War crash-safe persistence + .bak recovery + offline gold payout crediting.
	var cw_store := _store()
	var cw1 := CastleWarRules.create_state(1797174000)
	cw1["champion"] = {"nation": "uni", "won_at": 1797175800, "expires_at": 1797778800, "slot_start": 1797174000}
	cw_store.set_castle_war_state(cw1, true)
	var cw2 := cw1.duplicate(true)
	cw2["roster_locked"] = true
	cw2["locked_rosters"] = {"g1": ["acc_a:c1"]}
	cw_store.set_castle_war_state(cw2, true)
	var cw_reloaded := _store().get_castle_war_state()
	if not bool(cw_reloaded.get("roster_locked", false)) or str((cw_reloaded.get("champion", {}) as Dictionary).get("nation", "")) != "uni":
		failures.append("castle war state must persist across restarts")
	ConfigFile.new().save(CASTLE_WAR)
	var cw_bak := _store().get_castle_war_state()
	if str((cw_bak.get("champion", {}) as Dictionary).get("nation", "")) != "uni":
		failures.append("castle war state must recover from .bak when primary is wiped")
	var pre_gold := int((_store().get_roster("acc_a")[0] as Dictionary).get("gold", 0))
	var credited := _store().credit_character_gold("acc_a", str((_store().get_roster("acc_a")[0] as Dictionary).get("id", "")), 777, 99999, true)
	if not bool(credited.get("ok", false)) or int(credited.get("after", 0)) != mini(99999, pre_gold + 777):
		failures.append("credit_character_gold must safely pay offline character gold")

	# Disabled store (autotest) never touches disk.
	var off := ServerStore.new(ROSTER, AUCTION, NAMES, false)
	off.load_all()
	off.set_roster("acc_off", [], true)
	off.flush(true)

	_reset()
	return {"pass": failures.is_empty(), "failures": failures}
