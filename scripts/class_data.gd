class_name ClassData
extends RefCounted
## Per-class stats and silhouettes from docs/design/milestone-3.md. Paladin
## keeps 100 HP so every milestone-2 rule and scenario stays exact. All six
## classes ride their own meshes generated from single-character hero art
## (docs/design/classes.md has the ids and the pipeline). Every class is
## an empty-handed body whose weapon hangs on its bones as separate rigid
## models (scripts/class_gear.gd); no class has toggleable gear nodes and
## the WEAPONS values are identity strings.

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

## Passive HP: 1% of max HP every 3 s, on every living pawn, even in a fight.
## The bank is hundredths of one HP so the percent stays exact (100 → +1,
## 130 → +1 three times then +2, 95 → +0 then +1).
const HP_REGEN_INTERVAL := 3.0
const HP_REGEN_FRACTION := 0.01

## The weapon identity each class shows. Each string names the rigid model
## scripts/class_gear.gd hangs on a bone (documented in the class pass
## lines), not a toggleable gear node.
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


## One passive tick. `bank` is leftover hundredths of one HP. Returns the
## whole points to grant and the hundredths still waiting.
static func passive_hp_grant(max_hp: int, bank: int) -> Dictionary:
	var pooled := maxi(0, bank) + maxi(0, max_hp)
	var grant := int(pooled / 100)
	return {"grant": grant, "bank": pooled % 100}
