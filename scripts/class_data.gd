class_name ClassData
extends RefCounted
## Per-class stats and silhouettes from docs/design/milestone-3.md. Paladin
## keeps 100 HP so every milestone-2 rule and scenario stays exact. All six
## classes ride their own meshes generated from single-character hero art
## (docs/design/classes.md has the ids and the pipeline). The paladin and
## the warrior are empty-handed bodies whose weapons hang on their bones
## as separate rigid models (scripts/class_gear.gd); the other four are
## fused bodies with the weapons inside the skinned mesh. No class has
## toggleable gear nodes; the WEAPONS values are identity strings.

const STATS := {
	"paladin": {"hp": 100, "mp": 60},
	"warrior": {"hp": 130, "mp": 50},
	"assassin": {"hp": 95, "mp": 70},
	"archer": {"hp": 90, "mp": 70},
	"white_mage": {"hp": 80, "mp": 130},
	"black_mage": {"hp": 80, "mp": 150},
}

const SILHOUETTES := {
	"paladin": "one-handed sword and shield",
	"warrior": "two-handed",
	"assassin": "dagger",
	"archer": "bow",
	"white_mage": "staff",
	"black_mage": "staff",
}

const MESH := {
	"paladin": "tripo_paladin",
	"warrior": "tripo_warrior",
	"assassin": "tripo_assassin",
	"archer": "tripo_archer",
	"white_mage": "tripo_white_mage",
	"black_mage": "tripo_black_mage",
}

## Flat MP regeneration for every class, always, on the simulation clock.
const MP_REGEN := 6.0

## The weapon identity each class shows. For the paladin and the warrior
## the string names the rigid model scripts/class_gear.gd hangs on a bone;
## for the fused meshes it is an identity string (documented in the class
## pass lines), not a toggleable gear node.
const WEAPONS := {
	"paladin": "crystal_longsword",
	"warrior": "crystal_greatsword",
	"assassin": "crystal_daggers",
	"archer": "crystal_bow",
	"white_mage": "radiant_staff",
	"black_mage": "shadow_staff",
}


static func normalize(code: String) -> String:
	return SkillData.normalize_class(code)


static func max_hp(code: String) -> int:
	return int(STATS[normalize(code)]["hp"])


static func max_mp(code: String) -> int:
	return int(STATS[normalize(code)]["mp"])


static func silhouette(code: String) -> String:
	return str(SILHOUETTES[normalize(code)])


static func mesh(code: String) -> String:
	return str(MESH[normalize(code)])


static func weapon(code: String) -> String:
	return str(WEAPONS[normalize(code)])
