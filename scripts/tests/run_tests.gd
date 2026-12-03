extends SceneTree
## Headless unit test runner for the milestone-2 rules modules.
## Fixed list, skips files that do not exist yet (node tasks land one by
## one), prints one line per module and a summary, exits 0 only when
## every present module passes:
##
##   godot --headless -s res://scripts/tests/run_tests.gd
##
## No FileAccess, no DirAccess: the module list is static.

const TEST_MODULES := [
	"res://scripts/tests/test_skill_data.gd",
	"res://scripts/tests/test_combat_rules.gd",
	"res://scripts/tests/test_relic_rules.gd",
	"res://scripts/tests/test_match_rules.gd",
	"res://scripts/tests/test_respawn_rules.gd",
]


func _init() -> void:
	var present := 0
	var passed := 0
	for path in TEST_MODULES:
		if not ResourceLoader.exists(path):
			continue
		var module: GDScript = load(path)
		if module == null:
			print("unittest: FAIL %s (module did not load)" % path)
			present += 1
			continue
		present += 1
		var result: Variant = module.run()
		if typeof(result) == TYPE_DICTIONARY and result.get("pass", false) == true:
			print("unittest: pass %s" % path)
			passed += 1
		else:
			print("unittest: FAIL %s" % path)
			var failures: Variant = result.get("failures", []) if typeof(result) == TYPE_DICTIONARY else []
			if typeof(failures) == TYPE_ARRAY:
				for failure in failures:
					print("unittest:   - %s" % str(failure))
	if present == passed:
		print("unittests: pass %d/%d" % [passed, present])
		quit(0)
	else:
		print("unittests: pass %d/%d" % [passed, present])
		quit(1)
