extends RefCounted
## Unit tests for CharacterRosterRules (6-character account cap, validation,
## per-character schema, and exact-name deletion safeguard).


static func run() -> Dictionary:
	var failures: Array[String] = []
	var roster: Array = []

	# Create up to 6 characters
	for i in range(1, 7):
		var res := CharacterRosterRules.create_slot(
			roster,
			"Hero%d" % i,
			"drakhar" if i % 3 == 1 else ("aethor" if i % 3 == 2 else "uni"),
			"paladin" if i % 2 == 0 else "assassin",
			{},
			1000 + i
		)
		if not bool(res.get("ok", false)):
			failures.append("create %d failed: %s" % [i, str(res.get("error", ""))])
		roster = res["roster"]
	if roster.size() != 6:
		failures.append("expected 6 slots, got %d" % roster.size())
	if CharacterRosterRules.can_create(roster):
		failures.append("can_create should be false at 6/6")

	# 7th character must be rejected with roster_full
	var full_res := CharacterRosterRules.create_slot(roster, "Seventh", "aethor", "archer", {}, 2000)
	if bool(full_res.get("ok", false)) or str(full_res.get("error", "")) != "roster_full":
		failures.append("expected roster_full on 7th create, got %s" % str(full_res))

	# Delete with wrong confirmation name must fail
	var first_id := str(roster[0]["id"])
	var bad_del := CharacterRosterRules.delete_slot(roster, first_id, "WrongName")
	if bool(bad_del.get("ok", false)) or str(bad_del.get("error", "")) != "name_mismatch":
		failures.append("expected name_mismatch on wrong confirm name")
	if (bad_del["roster"] as Array).size() != 6:
		failures.append("failed delete should keep 6 slots")

	# Delete with exact name succeeds and frees a slot
	var ok_del := CharacterRosterRules.delete_slot(roster, first_id, "Hero1")
	if not bool(ok_del.get("ok", false)):
		failures.append("exact name delete should succeed")
	roster = ok_del["roster"]
	if roster.size() != 5 or not CharacterRosterRules.can_create(roster):
		failures.append("expected 5 slots and can_create=true after delete")

	# Duplicate name (case-insensitive) is rejected
	var dup_res := CharacterRosterRules.create_slot(roster, "hero2", "uni", "warrior", {}, 3000)
	if bool(dup_res.get("ok", false)) or str(dup_res.get("error", "")) != "name_duplicate":
		failures.append("expected name_duplicate on case-insensitive duplicate")

	# Short name is rejected
	var short_res := CharacterRosterRules.create_slot(roster, "Ab", "uni", "warrior", {}, 3001)
	if bool(short_res.get("ok", false)) or str(short_res.get("error", "")) != "name_too_short":
		failures.append("expected name_too_short")

	# Valid 6th character can now be created again
	var reborn := CharacterRosterRules.create_slot(roster, "NewLegend", "uni", "white_mage", {"hide_helmet": true}, 3002)
	if not bool(reborn.get("ok", false)):
		failures.append("expected 6th create after delete to succeed")
	var slot: Dictionary = reborn["slot"]
	if str(slot.get("faction", "")) != "uni" or str(slot.get("class", "")) != "white_mage":
		failures.append("slot faction/class mismatch")
	if not bool((slot.get("appearance", {}) as Dictionary).get("hide_helmet", false)):
		failures.append("slot appearance hide_helmet not preserved")

	# Account key normalization
	var k1 := CharacterRosterRules.account_key("0xAbCd1234", "ignored")
	var k2 := CharacterRosterRules.account_key("  0xabcd1234 ", "other")
	if k1 != k2 or not k1.begins_with("w_"):
		failures.append("account_key wallet normalization failed: %s vs %s" % [k1, k2])

	# A saved character is bound to its class; create mode and an empty
	# roster leave the class free.
	var bound := CharacterRosterRules.create_slot([], "Fernando", "aethor", "assassin", {}, 4000)
	var bound_roster: Array = bound["roster"]
	var bound_id := str((bound["slot"] as Dictionary)["id"])
	if CharacterRosterRules.locked_class(bound_roster, bound_id) != "assassin":
		failures.append("locked_class should return the slot class")
	if CharacterRosterRules.locked_class(bound_roster, bound_id, true) != "":
		failures.append("locked_class should be free while creating a character")
	if CharacterRosterRules.locked_class([], "") != "":
		failures.append("locked_class should be free on an empty roster")
	if CharacterRosterRules.locked_class(bound_roster, "nope") != "":
		failures.append("locked_class should be free for an unknown id")

	# Nation and look are fixed on a saved character; Hide Helmet stays free.
	if not CharacterRosterRules.is_character_locked(bound_roster, bound_id):
		failures.append("a saved character should be locked")
	if CharacterRosterRules.is_character_locked(bound_roster, bound_id, true):
		failures.append("the create form should never be locked")
	if CharacterRosterRules.locked_faction(bound_roster, bound_id) != "aethor":
		failures.append("locked_faction should return the slot nation")
	if CharacterRosterRules.locked_faction(bound_roster, bound_id, true) != "":
		failures.append("locked_faction should be free while creating")
	var merged := CharacterRosterRules.merge_locked_appearance(
		{"gender": "female", "hide_helmet": false},
		{"gender": "male", "hide_helmet": true}
	)
	if str(merged.get("gender", "")) != "female":
		failures.append("merge_locked_appearance let the gender change")
	if not bool(merged.get("hide_helmet", false)):
		failures.append("merge_locked_appearance dropped the Hide Helmet toggle")

	# Levels above the cap clamp to 50, and picks above the level are dropped.
	var old := CharacterRosterRules.sanitize_slot({
		"id": "c9", "name": "Veteran", "faction": "drakhar", "class": "warrior",
		"level": 87, "exp": 4000, "evolutions": "charge=range,unbreakable=cooldown",
	})
	if int(old["level"]) != 50 or int(old["exp"]) != 0:
		failures.append("level 87 should clamp to 50 with 0 EXP, got %s/%s" % [str(old["level"]), str(old["exp"])])
	var young := CharacterRosterRules.sanitize_slot({
		"id": "c8", "name": "Rookie", "faction": "uni", "class": "warrior",
		"level": 10, "evolutions": "charge=range,unbreakable=cooldown",
	})
	if str(young["evolutions"]) != "charge=range":
		failures.append("level 10 should keep only the slot 1 evolution, got %s" % str(young["evolutions"]))
	# New slots start with [1]; legacy saves without learned_skills backfill up to level.
	var fresh_ls: Array = slot.get("learned_skills", [])
	if fresh_ls != [1]:
		failures.append("new character should default to learned_skills=[1], got %s" % str(fresh_ls))
	var legacy_ls: Array = young.get("learned_skills", [])
	if legacy_ls != [1, 2]:
		failures.append("legacy Lv 10 save missing learned_skills should backfill [1, 2], got %s" % str(legacy_ls))
	var explicit := CharacterRosterRules.sanitize_slot({
		"id": "c7", "name": "Trainee", "faction": "uni", "class": "paladin",
		"level": 12, "learned_skills": [1, 2, 6],
	})
	if (explicit.get("learned_skills", []) as Array) != [1, 2]:
		failures.append("sanitize_slot must drop learned skills above character level, got %s" % str(explicit.get("learned_skills", [])))

	return {"pass": failures.is_empty(), "failures": failures}
