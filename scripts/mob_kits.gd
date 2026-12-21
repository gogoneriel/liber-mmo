class_name MobKits
extends RefCounted
## Pure static D&D -1500 Netheril creature combat kits for the Lower Mines
## (Floors 1-5). Keyed strictly by `creature` code so Floors 6+ original
## Tower creatures, player classes, and War-field training mobs stay untouched.
##
## Slot 0 holds basic melee metadata; slots 1..N hold active creature skills
## using the same dictionary fields SkillEngine and player.gd already resolve.

const CREATURES := ["mine_goblin", "mine_raider", "mine_ogre", "mine_warchief"]

const GOLPE_CUES := {
	"mine_goblin": "golpe_light",
	"mine_raider": "golpe_steel",
	"mine_ogre": "golpe_steel",
	"mine_warchief": "golpe_steel",
}

const SLASH_TINTS := {
	"mine_goblin": Color(0.84, 0.76, 0.56),
	"mine_raider": Color(0.88, 0.66, 0.42),
	"mine_ogre": Color(0.76, 0.64, 0.46),
	"mine_warchief": Color(0.92, 0.44, 0.24),
}

const KITS := {
	# Goblin Sapper (D&D Goblin Skirmisher / Sapper)
	"mine_goblin": [
		{
			"key": "golpe", "name": "Pickaxe Jab", "active": false,
			"damage_type": "physical", "anim": "strike",
		},
		{
			"key": "goblin_lunge", "name": "Pickaxe Lunge", "active": true,
			"mp": 0, "cooldown": 7.0, "target": "dash", "delivery": "instant",
			"range": 9.0, "min_range": 3.2, "dash_stop": 1.6,
			"damage": Vector2i(14, 18), "damage_type": "physical",
			"anim": "strike", "telegraph_kind": "lane", "telegraph_radius": 1.3,
			"windup": 0.58,
		},
		{
			"key": "goblin_hamstring", "name": "Ankle Pick", "active": true,
			"mp": 0, "cooldown": 9.0, "target": "self", "delivery": "instant",
			"range": 0.0, "radius": 3.0,
			"damage": Vector2i(12, 16), "damage_type": "physical",
			"slow": 0.35, "slow_time": 3.0,
			"anim": "strike_b", "telegraph_kind": "ring",
			"windup": 0.62,
		},
		{
			"key": "goblin_powder_toss", "name": "Blasting Powder", "active": true,
			"mp": 0, "cooldown": 11.0, "target": "enemy", "delivery": "instant",
			"range": 10.0, "min_range": 4.0, "radius": 3.2,
			"damage": Vector2i(14, 18), "damage_type": "physical",
			"blind": 2.5,
			"anim": "strike", "telegraph_kind": "ring",
			"windup": 0.78,
		},
	],
	# Orc Mine Raider (D&D Orc Aggressive + Battleaxe)
	"mine_raider": [
		{
			"key": "golpe", "name": "Battleaxe Hack", "active": false,
			"damage_type": "physical", "anim": "strike",
		},
		{
			"key": "orc_aggressive_rush", "name": "Aggressive Rush", "active": true,
			"mp": 0, "cooldown": 8.5, "target": "dash", "delivery": "instant",
			"range": 11.0, "min_range": 3.6, "dash_stop": 1.7,
			"damage": Vector2i(18, 22), "damage_type": "physical",
			"stun": 1.5,
			"anim": "strike_b", "telegraph_kind": "lane", "telegraph_radius": 1.6,
			"windup": 0.68,
		},
		{
			"key": "orc_reckless_cleave", "name": "Reckless Cleave", "active": true,
			"mp": 0, "cooldown": 10.0, "target": "self", "delivery": "instant",
			"range": 0.0, "radius": 3.6,
			"damage": Vector2i(20, 26), "damage_type": "physical",
			"self_damage_bonus": 0.20, "buff_time": 5.0,
			"anim": "strike", "telegraph_kind": "ring",
			"windup": 0.70,
		},
	],
	# Cave Ogre Brute (D&D Ogre Greatclub + Giant-kin)
	"mine_ogre": [
		{
			"key": "golpe", "name": "Greatclub Wallop", "active": false,
			"damage_type": "physical", "anim": "strike",
		},
		{
			"key": "ogre_greatclub_smash", "name": "Greatclub Smash", "active": true,
			"mp": 0, "cooldown": 9.5, "target": "self", "delivery": "instant",
			"range": 0.0, "radius": 4.2,
			"damage": Vector2i(26, 32), "damage_type": "physical",
			"stun": 2.2,
			"anim": "strike_b", "telegraph_kind": "ring",
			"windup": 0.85,
		},
		{
			"key": "ogre_boulder_hurl", "name": "Boulder Hurl", "active": true,
			"mp": 0, "cooldown": 11.5, "target": "enemy", "delivery": "instant",
			"range": 13.0, "min_range": 5.5, "radius": 2.8,
			"damage": Vector2i(22, 28), "damage_type": "physical",
			"anim": "strike", "telegraph_kind": "ring",
			"windup": 0.88,
		},
	],
	# Orc Warchief Boss (D&D Orc War Chief CR 4)
	"mine_warchief": [
		{
			"key": "golpe", "name": "Greataxe Cleave", "active": false,
			"damage_type": "physical", "anim": "strike",
		},
		{
			"key": "orc_battle_cry", "name": "Warchief's Battle Cry", "active": true,
			"mp": 0, "cooldown": 16.0, "target": "self", "delivery": "instant",
			"range": 0.0, "radius": 14.0, "ally_rally_radius": 14.0,
			"haste": 0.20, "damage_bonus": 0.20, "buff_time": 8.0,
			"anim": "war_cry", "telegraph_kind": "ring", "telegraph_radius": 4.5,
			"windup": 0.72,
		},
		{
			"key": "warchief_sundering_cleave", "name": "Sundering Cleave", "active": true,
			"mp": 0, "cooldown": 9.0, "target": "self", "delivery": "instant",
			"range": 0.0, "radius": 4.6,
			"damage": Vector2i(28, 34), "damage_type": "physical",
			"vulnerability": 0.25, "vulnerability_time": 5.0,
			"anim": "strike_b", "telegraph_kind": "ring",
			"windup": 0.78,
		},
		{
			"key": "warchief_leap", "name": "Warlord's Leap", "active": true,
			"mp": 0, "cooldown": 12.0, "target": "dash", "delivery": "instant",
			"range": 12.5, "min_range": 4.5, "radius": 4.2, "dash_stop": 2.0,
			"leap": true,
			"damage": Vector2i(30, 38), "damage_type": "physical",
			"stun": 2.0,
			"anim": "strike_b", "telegraph_kind": "ring",
			"windup": 0.88,
		},
	],
}


static func has_kit(creature: String) -> bool:
	return not creature.is_empty() and KITS.has(creature)


static func get_kit(creature: String) -> Array:
	if not has_kit(creature):
		return []
	var src: Array = KITS[creature]
	var out: Array = []
	for entry in src:
		out.append((entry as Dictionary).duplicate(true))
	return out


static func get_slot(creature: String, slot: int) -> Dictionary:
	if not has_kit(creature):
		return {}
	var src: Array = KITS[creature]
	if slot < 0 or slot >= src.size():
		return {}
	return (src[slot] as Dictionary).duplicate(true)


static func has_skill_key(key: String) -> bool:
	if key.is_empty() or key == "golpe":
		return false
	for code in CREATURES:
		var kit: Array = KITS[code]
		for i in range(1, kit.size()):
			if str((kit[i] as Dictionary).get("key", "")) == key:
				return true
	return false


static func all_skill_keys() -> Array[String]:
	var keys: Array[String] = []
	for code in CREATURES:
		var kit: Array = KITS[code]
		for i in range(1, kit.size()):
			var k := str((kit[i] as Dictionary).get("key", ""))
			if not k.is_empty():
				keys.append(k)
	return keys


static func golpe_cue(creature: String) -> String:
	return str(GOLPE_CUES.get(creature, "golpe_steel"))


static func cast_cue(_skill_key: String) -> String:
	return "cast_steel"


static func slash_tint(creature: String) -> Color:
	return SLASH_TINTS.get(creature, Color(0.86, 0.72, 0.48))
