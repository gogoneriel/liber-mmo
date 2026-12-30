extends SceneTree
## Headless unit test runner for the milestone-2 rules modules and the
## milestone-3 class/skill modules. Fixed list, skips files that do not
## exist yet (node tasks land one by one), prints one line per module and a
## summary, exits 0 only when every present module passes:
##
##   godot --headless -s res://scripts/tests/run_tests.gd
##
## The project import (godot --headless --import) must run once before, so
## the global class cache knows the class_name modules. No FileAccess, no
## DirAccess: the module list is static. A module that exists but fails to
## load or has no run() counts as a failure, never as a hang. So does a module
## that logs any engine or script error while it loads or runs: a runtime
## error aborts the test function before it can record a failure.


class ErrorCounter extends Logger:
	var count := 0
	var first := ""
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		count += 1
		if first.is_empty():
			var what := rationale if not rationale.is_empty() else code
			first = "%s (%s:%d in %s)" % [what, file, line, function]
		_lock.unlock()

	func take() -> Dictionary:
		_lock.lock()
		var out := {"count": count, "first": first}
		count = 0
		first = ""
		_lock.unlock()
		return out


const TEST_MODULES := [
	"res://scripts/tests/test_skill_data.gd",
	"res://scripts/tests/test_combat_rules.gd",
	"res://scripts/tests/test_relic_rules.gd",
	"res://scripts/tests/test_match_rules.gd",
	"res://scripts/tests/test_respawn_rules.gd",
	"res://scripts/tests/test_jump_rules.gd",
	"res://scripts/tests/test_mob_data.gd",
	"res://scripts/tests/test_class_rules.gd",
	"res://scripts/tests/test_status_effects.gd",
	"res://scripts/tests/test_skill_engine.gd",
	"res://scripts/tests/test_paladin_kit.gd",
	"res://scripts/tests/test_warrior_kit.gd",
	"res://scripts/tests/test_assassin_kit.gd",
	"res://scripts/tests/test_archer_kit.gd",
	"res://scripts/tests/test_white_mage_kit.gd",
	"res://scripts/tests/test_black_mage_kit.gd",
	"res://scripts/tests/test_aim_rules.gd",
	"res://scripts/tests/test_aim_shapes.gd",
	"res://scripts/tests/test_mob_ai.gd",
	"res://scripts/tests/test_mob_kits.gd",
	"res://scripts/tests/test_level_rules.gd",
	"res://scripts/tests/test_skill_progression_rules.gd",
	"res://scripts/tests/test_daily_rules.gd",
	"res://scripts/tests/test_gold_sink_rules.gd",
	"res://scripts/tests/test_tower_data.gd",
	"res://scripts/tests/test_tower_floors.gd",
	"res://scripts/tests/test_eth_relic_rules.gd",
	"res://scripts/tests/test_tower_rank.gd",
	"res://scripts/tests/test_locale.gd",
	"res://scripts/tests/test_audio_cues.gd",
	"res://scripts/tests/test_attack_variants.gd",
	"res://scripts/tests/test_fx_library.gd",
	"res://scripts/tests/test_gold_rules.gd",
	"res://scripts/tests/test_potion_rules.gd",
	"res://scripts/tests/test_net_interp.gd",
	"res://scripts/tests/test_battle_motion.gd",
	"res://scripts/tests/test_clone_rules.gd",
	"res://scripts/tests/test_ui_scale_rules.gd",
	"res://scripts/tests/test_auth_ticket.gd",
	"res://scripts/tests/test_character_appearance.gd",
	"res://scripts/tests/test_duel_rules.gd",
	"res://scripts/tests/test_trade_rules.gd",
	"res://scripts/tests/test_auction_rules.gd",
	"res://scripts/tests/test_character_roster_rules.gd",
	"res://scripts/tests/test_quest_rules.gd",
	"res://scripts/tests/test_guild_rules.gd",
	"res://scripts/tests/test_friend_rules.gd",
	"res://scripts/tests/test_party_rules.gd",
	"res://scripts/tests/test_player_menu_rules.gd",
	"res://scripts/tests/test_voice.gd",
	"res://scripts/tests/test_wallet_friends_claim.gd",
	"res://scripts/tests/test_changelog_data.gd",
	"res://scripts/tests/test_settings_store.gd",
	"res://scripts/tests/test_server_store.gd",
	"res://scripts/tests/test_item_rules.gd",
	"res://scripts/tests/test_loot_rules.gd",
	"res://scripts/tests/test_zone_rules.gd",
	"res://scripts/tests/test_update_gate.gd",
	"res://scripts/tests/test_npc_quest_rules.gd",
	"res://scripts/tests/test_war_schedule_rules.gd",
	"res://scripts/tests/test_castle_war_rules.gd",
	"res://scripts/tests/test_chat_rules.gd",
	"res://scripts/tests/test_capture_rules.gd",
	"res://scripts/tests/test_wallet_nft_claim.gd",
	"res://scripts/tests/test_wallet_nft_sync.gd",
	"res://scripts/tests/test_wallet_link.gd",
	"res://scripts/tests/test_audit_rules.gd",
	"res://scripts/tests/test_bug_report_rules.gd",
	"res://scripts/tests/test_war_castle_layout.gd",
	"res://scripts/tests/test_relic_carry_rules.gd",
	"res://scripts/tests/test_war_demo_room_rules.gd",
	"res://scripts/tests/test_intro_lore.gd",
	"res://scripts/tests/test_server_region_rules.gd",
	"res://scripts/tests/test_travel_rules.gd",
	"res://scripts/tests/test_dungeon_rules.gd",
	"res://scripts/tests/test_gm_race_rules.gd",
]


func _init() -> void:
	var present := 0
	var passed := 0
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	for path in TEST_MODULES:
		if not ResourceLoader.exists(path):
			continue
		errors.take()
		var module: GDScript = load(path)
		present += 1
		if module == null:
			print("unittest: FAIL %s (module did not load)" % path)
			continue
		if not module.has_method("run"):
			print("unittest: FAIL %s (module has no run())" % path)
			continue
		var result: Variant = module.run()
		var logged := errors.take()
		if int(logged["count"]) > 0:
			print("unittest: FAIL %s (%d engine/script errors, first: %s)" % [path, int(logged["count"]), str(logged["first"])])
			continue
		if typeof(result) == TYPE_DICTIONARY and result.get("pass", false) == true:
			print("unittest: pass %s" % path)
			passed += 1
		else:
			print("unittest: FAIL %s" % path)
			var failures: Variant = result.get("failures", []) if typeof(result) == TYPE_DICTIONARY else []
			if typeof(failures) == TYPE_ARRAY:
				for failure in failures:
					print("unittest:   - %s" % str(failure))
	OS.remove_logger(errors)
	if present == passed:
		print("unittests: pass %d/%d" % [passed, present])
		quit(0)
	else:
		print("unittests: pass %d/%d" % [passed, present])
		quit(1)
