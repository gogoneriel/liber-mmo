extends RefCounted
## Unit tests for ClassData: per-class stats, silhouettes, mesh states and
## gear, locked to docs/design/milestone-3.md. Paladin keeps 100 HP so every
## milestone-2 rule and scenario stays exact.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var expected := {
		"paladin": {"hp": 100, "mp": 60},
		"warrior": {"hp": 130, "mp": 50},
		"assassin": {"hp": 95, "mp": 70},
		"archer": {"hp": 90, "mp": 70},
		"white_mage": {"hp": 80, "mp": 130},
		"black_mage": {"hp": 80, "mp": 150},
	}
	for code in expected:
		if ClassData.max_hp(code) != int(expected[code]["hp"]):
			failures.append("%s max_hp is not %d" % [code, int(expected[code]["hp"])])
		if ClassData.max_mp(code) != int(expected[code]["mp"]):
			failures.append("%s max_mp is not %d" % [code, int(expected[code]["mp"])])

	# Paladin pinned to the milestone-2 HP so Golpe math stays exact.
	if ClassData.max_hp("paladin") != SkillData.MAX_HP:
		failures.append("paladin HP does not match the milestone-2 MAX_HP")

	# Flat MP regeneration for every class.
	if ClassData.MP_REGEN != 6.0:
		failures.append("MP_REGEN is not 6.0")

	# Silhouettes from classes.md.
	var silhouettes := {
		"paladin": "one-handed sword and shield",
		"warrior": "two-handed",
		"assassin": "dagger",
		"archer": "bow",
		"white_mage": "staff",
		"black_mage": "staff",
	}
	for code in silhouettes:
		if ClassData.silhouette(code) != str(silhouettes[code]):
			failures.append("%s silhouette is not %s" % [code, str(silhouettes[code])])

	# Mesh states: paladin and warrior ride their own meshes, the rest stay
	# pending.
	if ClassData.mesh("paladin") != "tripo_paladin":
		failures.append("paladin mesh is not tripo_paladin")
	if ClassData.mesh("warrior") != "tripo_warrior":
		failures.append("warrior mesh is not tripo_warrior")
	for code in ["assassin", "archer", "white_mage", "black_mage"]:
		if ClassData.mesh(code) != "pending":
			failures.append("%s mesh is not pending" % code)

	# Weapon identity: own meshes carry identity strings (paladin a crystal
	# longsword, warrior a crystal greatsword); the pending classes read the
	# knight gear variants (everyone the one-handed sword).
	var weapons := {
		"paladin": "crystal_longsword", "warrior": "crystal_greatsword", "assassin": "1H_Sword",
		"archer": "1H_Sword", "white_mage": "1H_Sword", "black_mage": "1H_Sword",
	}
	for code in weapons:
		if ClassData.weapon(code) != str(weapons[code]):
			failures.append("%s weapon is not %s" % [code, str(weapons[code])])

	# Unknown codes fall back to paladin numbers.
	if ClassData.max_hp("druid") != 100 or ClassData.max_mp("druid") != 60:
		failures.append("unknown class does not fall back to paladin stats")

	return {"pass": failures.is_empty(), "failures": failures}
