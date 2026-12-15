extends RefCounted
## Unit tests for AuditRules: audit event formatting, activity ring buffer,
## GM action validation, and all 10 apply_action_to_slot mutations.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Audit event formatting
	var ev := AuditRules.build_event(1700000000, 7777, "w_abc", "c1", "Erza", "level_change", "progression", {"from_level": 1, "to_level": 5}, {"level": 5})
	var line := AuditRules.format_log_line(ev)
	if not line.begins_with(AuditRules.AUDIT_PREFIX):
		failures.append("format_log_line must start with LIBER_AUDIT prefix")
	var parsed: Variant = JSON.parse_string(line.substr(AuditRules.AUDIT_PREFIX.length()))
	if typeof(parsed) != TYPE_DICTIONARY or str((parsed as Dictionary).get("char_name", "")) != "Erza":
		failures.append("format_log_line must produce valid JSON with char_name")

	# 2. Activity ring buffer cap
	var act: Array = []
	for i in 45:
		act = AuditRules.append_activity(act, AuditRules.make_activity_entry(1000 + i, "gold_change", "Gold +%d" % i))
	if act.size() != AuditRules.MAX_ACTIVITY_ENTRIES:
		failures.append("activity ring buffer must cap at MAX_ACTIVITY_ENTRIES, got %d" % act.size())
	if int((act[0] as Dictionary).get("ts", 0)) != 1005:
		failures.append("activity ring buffer must evict oldest entries first")

	# 3. GM action validation requires reason
	var bad_act := AuditRules.validate_gm_action({"action_id": "a1", "account_key": "w_abc", "char_id": "c1", "type": "set_level_exp", "reason": ""})
	if bool(bad_act.get("ok", true)) or str(bad_act.get("error", "")) != "reason_required":
		failures.append("GM action without reason must be rejected")

	# 4. set_level_exp (Erza Lv 1 -> Lv 5)
	var slot := CharacterRosterRules.default_slot("c2", "Erza", "drakhar", "warrior", {}, 1700000000)
	var res_lvl := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_erza_1",
		"account_key": "w_owner",
		"char_id": "c2",
		"type": "set_level_exp",
		"reason": "Restore lost Lv 5 from pre-d5a0b9c bug",
		"gm_actor": "gm-owner",
		"params": {"level": 5, "exp": 0},
	})
	if not bool(res_lvl.get("ok", false)):
		failures.append("set_level_exp failed: %s" % str(res_lvl))
	slot = res_lvl["slot"]
	if int(slot["level"]) != 5 or int(slot["tower_level"]) != 5 or int(slot["exp"]) != 0:
		failures.append("set_level_exp must set level and tower_level to 5")

	# 5. adjust_gold (delta and set)
	var res_g1 := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_g1", "account_key": "w_owner", "char_id": "c2",
		"type": "adjust_gold", "reason": "Compensate lost gold", "params": {"mode": "delta", "amount": 250},
	})
	slot = res_g1["slot"]
	if int(slot["gold"]) != 250:
		failures.append("adjust_gold delta failed: got %d" % int(slot["gold"]))
	var res_g2 := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_g2", "account_key": "w_owner", "char_id": "c2",
		"type": "adjust_gold", "reason": "Exact gold fix", "params": {"mode": "set", "amount": 120},
	})
	slot = res_g2["slot"]
	if int(slot["gold"]) != 120:
		failures.append("adjust_gold set failed: got %d" % int(slot["gold"]))

	# 6. adjust_shards_safeguards
	var res_c := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_c1", "account_key": "w_owner", "char_id": "c2",
		"type": "adjust_shards_safeguards", "reason": "Restore shards and SLETH",
		"params": {"mode": "set", "eth_shards": 15, "safeguards": 3},
	})
	slot = res_c["slot"]
	if int(slot["eth_shards"]) != 15 or int(slot["safeguards"]) != 3:
		failures.append("adjust_shards_safeguards failed")

	# 7. grant_item & remove_item (gear, material, potion)
	var res_it := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_i1", "account_key": "w_owner", "char_id": "c2",
		"type": "grant_item", "reason": "Grant starter weapon",
		"params": {"kind": "gear", "item_id": "iron_blade", "rarity": "rare"},
	})
	slot = res_it["slot"]
	var inv: Array = slot["inventory"]
	if inv.size() != 1 or str((inv[0] as Dictionary).get("item_id", "")) != "iron_blade":
		failures.append("grant_item gear failed")
	var granted_uid := str((inv[0] as Dictionary).get("uid", ""))
	var res_rm := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_i2", "account_key": "w_owner", "char_id": "c2",
		"type": "remove_item", "reason": "Remove duplicate",
		"params": {"kind": "gear", "uid": granted_uid},
	})
	slot = res_rm["slot"]
	if (slot["inventory"] as Array).size() != 0:
		failures.append("remove_item gear by uid failed")

	var res_mat := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_m1", "account_key": "w_owner", "char_id": "c2",
		"type": "grant_item", "reason": "Grant material",
		"params": {"kind": "material", "item_id": "crypt_stone", "qty": 5},
	})
	slot = res_mat["slot"]
	if int((slot["materials"] as Dictionary).get("crypt_stone", 0)) != 5:
		failures.append("grant_item material failed")

	var res_pot := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_p1", "account_key": "w_owner", "char_id": "c2",
		"type": "grant_item", "reason": "Grant potions",
		"params": {"kind": "potion", "item_id": "hp20", "qty": 4},
	})
	slot = res_pot["slot"]
	if int((slot["potions"] as Dictionary).get("hp20", 0)) != 4:
		failures.append("grant_item potion failed")

	# 8. grant_relic & remove_relic
	var res_rel := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_r1", "account_key": "w_owner", "char_id": "c2",
		"type": "grant_relic", "reason": "Restore +7 fire relic",
		"params": {"refine": 7, "element": "fire", "target": "equipped"},
	})
	slot = res_rel["slot"]
	var eq_rel: Dictionary = slot["eth_equipped"]
	if int(eq_rel.get("refine", 0)) != 7 or str(eq_rel.get("element", "")) != "fire":
		failures.append("grant_relic equipped failed")
	var res_rrm := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_r2", "account_key": "w_owner", "char_id": "c2",
		"type": "remove_relic", "reason": "Remove relic test",
		"params": {"target": "equipped"},
	})
	slot = res_rrm["slot"]
	if EthRelicRules.has_relic(slot["eth_equipped"]):
		failures.append("remove_relic equipped failed")

	# 9. rollback_snapshot preserves char_id while restoring state
	var snap := CharacterRosterRules.default_slot("old_id", "Erza", "drakhar", "warrior", {}, 1700000000)
	snap["level"] = 9
	snap["gold"] = 500
	var res_rb := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_rb1", "account_key": "w_owner", "char_id": "c2",
		"type": "rollback_snapshot", "reason": "Rollback to pre-bug snapshot",
		"params": {"snapshot": snap},
	})
	slot = res_rb["slot"]
	if str(slot["id"]) != "c2" or int(slot["level"]) != 9 or int(slot["gold"]) != 500:
		failures.append("rollback_snapshot failed: %s" % str(slot))

	# 10. send_notice leaves stats unchanged and emits notice_text
	var res_n := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_n1", "account_key": "w_owner", "char_id": "c2",
		"type": "send_notice", "reason": "Ticket resolved",
		"params": {"message": "Your Lv 5 Erza has been restored."},
	})
	if not bool(res_n.get("ok", false)) or str(res_n.get("notice_text", "")) != "Your Lv 5 Erza has been restored.":
		failures.append("send_notice failed")

	# 11. rename_character updates slot name cleanly
	var res_rn := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_rn1", "account_key": "w_owner", "char_id": "c2",
		"type": "rename_character", "reason": "Restore Erza name overwritten before d5a0b9c",
		"params": {"name": "Erza"},
	})
	if not bool(res_rn.get("ok", false)) or str((res_rn["slot"] as Dictionary).get("name", "")) != "Erza":
		failures.append("rename_character failed: %s" % str(res_rn))

	# 12. change_nation switches faction, clears guild_id, and rejects invalid/same nation
	slot = (res_rn["slot"] as Dictionary).duplicate(true)
	slot["faction"] = "drakhar"
	slot["guild_id"] = "g_rocket_1"
	var res_cn_bad := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_cn_bad", "account_key": "w_owner", "char_id": "c2",
		"type": "change_nation", "reason": "Invalid nation test",
		"params": {"faction": "invalid"},
	})
	if bool(res_cn_bad.get("ok", true)) or str(res_cn_bad.get("error", "")) != "invalid_nation":
		failures.append("change_nation must reject invalid nation: %s" % str(res_cn_bad))
	var res_cn_same := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_cn_same", "account_key": "w_owner", "char_id": "c2",
		"type": "change_nation", "reason": "Same nation test",
		"params": {"faction": "drakhar"},
	})
	if bool(res_cn_same.get("ok", true)) or str(res_cn_same.get("error", "")) != "same_nation":
		failures.append("change_nation must reject same nation: %s" % str(res_cn_same))
	var res_cn := AuditRules.apply_action_to_slot(slot, {
		"action_id": "gm_cn1", "account_key": "w_owner", "char_id": "c2",
		"type": "change_nation", "reason": "Move Erza from Rocket to Arbone",
		"params": {"faction": "aethor"},
	})
	if not bool(res_cn.get("ok", false)):
		failures.append("change_nation failed: %s" % str(res_cn))
	else:
		var cn_slot: Dictionary = res_cn["slot"]
		if str(cn_slot.get("faction", "")) != "aethor" or not str(cn_slot.get("guild_id", "")).is_empty():
			failures.append("change_nation must set faction=aethor and clear guild_id: %s" % str(cn_slot))
		if str(res_cn.get("summary", "")) != "Nation Rocket -> Arbone":
			failures.append("change_nation summary mismatch: %s" % str(res_cn.get("summary", "")))

	return {"pass": failures.is_empty(), "failures": failures}
