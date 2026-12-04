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

	# Mesh states: all six classes ride their own meshes.
	var own_meshes := {
		"paladin": "tripo_paladin", "warrior": "tripo_warrior",
		"assassin": "tripo_assassin", "archer": "tripo_archer",
		"white_mage": "tripo_white_mage", "black_mage": "tripo_black_mage",
	}
	for code in own_meshes:
		if ClassData.mesh(code) != str(own_meshes[code]):
			failures.append("%s mesh is not %s" % [code, str(own_meshes[code])])

	# Weapon identity: every mesh is a fused body, so each weapon is an
	# identity string (documented in the class pass lines).
	var weapons := {
		"paladin": "crystal_longsword", "warrior": "crystal_greatsword",
		"assassin": "crystal_daggers", "archer": "crystal_bow",
		"white_mage": "radiant_staff", "black_mage": "shadow_staff",
	}
	for code in weapons:
		if ClassData.weapon(code) != str(weapons[code]):
			failures.append("%s weapon is not %s" % [code, str(weapons[code])])

	# Unknown codes fall back to paladin numbers.
	if ClassData.max_hp("druid") != 100 or ClassData.max_mp("druid") != 60:
		failures.append("unknown class does not fall back to paladin stats")

	return {"pass": failures.is_empty(), "failures": failures}
