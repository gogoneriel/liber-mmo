class_name ClassData
extends RefCounted
## Per-class stats and silhouettes from docs/design/milestone-3.md. Paladin
## keeps 100 HP so every milestone-2 rule and scenario stays exact. The
## five classes without a chosen mesh stay mesh=pending (docs/design/
## classes.md); the knight placeholder does not change that.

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
	"paladin": "kaykit_knight",
	"warrior": "pending",
	"assassin": "pending",
	"archer": "pending",
	"white_mage": "pending",
	"black_mage": "pending",
}

## Flat MP regeneration for every class, always, on the simulation clock.
const MP_REGEN := 6.0

## The knight gear this class shows (mesh names on the KayKit Knight glb).
const WEAPONS := {
	"paladin": "1H_Sword",
	"warrior": "2H_Sword",
	"assassin": "1H_Sword",
	"archer": "1H_Sword",
	"white_mage": "1H_Sword",
	"black_mage": "1H_Sword",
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
