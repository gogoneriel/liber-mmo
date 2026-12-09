class_name FxPalettes
extends RefCounted
## Rich 3-tone HDR color palettes for all 6 classes plus elemental skill
## evolutions and friend-or-foe hostile cues. Keeps each class's core SCHOOL
## identity while giving shaders a white-hot core, signature midtone, deep rim,
## and complementary accent.

const HOSTILE_RIM := Color(1.0, 0.22, 0.16)
const ALLY_ACCENT := Color(0.55, 0.98, 0.72)

const CLASS_PALETTES := {
	"paladin": {
		"core": Color(1.0, 0.97, 0.86),
		"mid": Color(0.98, 0.82, 0.34),
		"rim": Color(0.72, 0.42, 0.08),
		"accent": Color(1.0, 0.92, 0.58),
	},
	"warrior": {
		"core": Color(1.0, 0.86, 0.62),
		"mid": Color(0.95, 0.24, 0.12),
		"rim": Color(0.45, 0.04, 0.04),
		"accent": Color(1.0, 0.52, 0.14),
	},
	"assassin": {
		"core": Color(0.95, 0.72, 1.0),
		"mid": Color(0.56, 0.18, 0.78),
		"rim": Color(0.14, 0.03, 0.26),
		"accent": Color(0.98, 0.24, 0.62),
	},
	"archer": {
		"core": Color(0.88, 1.0, 0.78),
		"mid": Color(0.36, 0.86, 0.34),
		"rim": Color(0.08, 0.34, 0.14),
		"accent": Color(0.95, 0.88, 0.32),
	},
	"white_mage": {
		"core": Color(1.0, 1.0, 0.96),
		"mid": Color(0.98, 0.91, 0.62),
		"rim": Color(0.52, 0.78, 0.96),
		"accent": Color(0.75, 0.98, 1.0),
	},
	"black_mage": {
		"core": Color(0.94, 0.74, 1.0),
		"mid": Color(0.48, 0.14, 0.88),
		"rim": Color(0.12, 0.02, 0.24),
		"accent": Color(0.88, 0.22, 0.98),
	},
}

## Bespoke skill palette overrides where the skill fantasy has a distinct signature.
const SKILL_OVERRIDES := {
	"blood_pact": {
		"core": Color(1.0, 0.78, 0.72),
		"mid": Color(0.92, 0.14, 0.22),
		"rim": Color(0.42, 0.02, 0.08),
		"accent": Color(1.0, 0.84, 0.36),
	},
	"second_wind": {
		"core": Color(0.92, 1.0, 0.84),
		"mid": Color(0.36, 0.92, 0.48),
		"rim": Color(0.78, 0.22, 0.12),
		"accent": Color(1.0, 0.62, 0.28),
	},
	"adrenaline": {
		"core": Color(0.84, 0.98, 1.0),
		"mid": Color(0.45, 0.28, 0.95),
		"rim": Color(0.18, 0.78, 0.95),
		"accent": Color(0.98, 0.32, 0.72),
	},
	"explosive_trap": {
		"core": Color(1.0, 0.94, 0.72),
		"mid": Color(1.0, 0.48, 0.14),
		"rim": Color(0.68, 0.12, 0.05),
		"accent": Color(0.45, 0.92, 0.38),
	},
	"cure": {
		"core": Color(1.0, 1.0, 0.92),
		"mid": Color(0.68, 0.98, 0.72),
		"rim": Color(0.96, 0.88, 0.42),
		"accent": Color(0.48, 0.98, 0.78),
	},
	"bastion": {
		"core": Color(0.96, 1.0, 1.0),
		"mid": Color(0.68, 0.9, 1.0),
		"rim": Color(0.96, 0.88, 0.52),
		"accent": Color(0.45, 0.82, 1.0),
	},
	"mana_shield": {
		"core": Color(0.84, 0.92, 1.0),
		"mid": Color(0.36, 0.48, 1.0),
		"rim": Color(0.42, 0.12, 0.85),
		"accent": Color(0.55, 0.85, 1.0),
	},
	"slumber_mist": {
		"core": Color(0.92, 0.86, 1.0),
		"mid": Color(0.56, 0.42, 0.96),
		"rim": Color(0.2, 0.12, 0.46),
		"accent": Color(0.68, 0.78, 1.0),
	},
	"meteor": {
		"core": Color(1.0, 0.94, 0.72),
		"mid": Color(1.0, 0.38, 0.1),
		"rim": Color(0.48, 0.08, 0.56),
		"accent": Color(1.0, 0.64, 0.16),
	},
}

## Elemental & branch evolution palette transformations.
const EVOLUTION_OVERRIDES := {
	"fire": {
		"core": Color(1.0, 0.95, 0.72),
		"mid": Color(1.0, 0.38, 0.08),
		"rim": Color(0.58, 0.06, 0.04),
		"accent": Color(1.0, 0.68, 0.16),
	},
	"ice": {
		"core": Color(0.92, 0.99, 1.0),
		"mid": Color(0.34, 0.82, 1.0),
		"rim": Color(0.1, 0.28, 0.72),
		"accent": Color(0.72, 0.96, 1.0),
	},
	"poison": {
		"core": Color(0.88, 1.0, 0.65),
		"mid": Color(0.36, 0.92, 0.22),
		"rim": Color(0.14, 0.36, 0.08),
		"accent": Color(0.72, 1.0, 0.24),
	},
	"slow": {
		"core": Color(0.9, 0.98, 1.0),
		"mid": Color(0.36, 0.78, 0.98),
		"rim": Color(0.14, 0.32, 0.68),
		"accent": Color(0.68, 0.92, 1.0),
	},
	"reflect": {
		"core": Color(1.0, 1.0, 0.96),
		"mid": Color(1.0, 0.88, 0.45),
		"rim": Color(0.92, 0.96, 1.0),
		"accent": Color(0.82, 0.96, 1.0),
	},
}


static func for_class(class_code: String) -> Dictionary:
	return CLASS_PALETTES.get(class_code, CLASS_PALETTES["paladin"]).duplicate()


static func for_skill(skill_key: String, school: String, evolution: String = "", hostile := false) -> Dictionary:
	var pal: Dictionary = for_class(school)
	if SKILL_OVERRIDES.has(skill_key):
		pal = (SKILL_OVERRIDES[skill_key] as Dictionary).duplicate()
	if not evolution.is_empty() and EVOLUTION_OVERRIDES.has(evolution):
		var evo: Dictionary = EVOLUTION_OVERRIDES[evolution]
		# Blend strongly toward elemental evolution while preserving signature read.
		if evolution == "fire" or evolution == "ice" or evolution == "poison":
			pal = evo.duplicate()
		else:
			pal["accent"] = evo["accent"]
			pal["mid"] = (pal["mid"] as Color).lerp(evo["mid"] as Color, 0.55)
			pal["core"] = (pal["core"] as Color).lerp(evo["core"] as Color, 0.45)
	if hostile:
		pal["hostile_rim"] = HOSTILE_RIM
	else:
		pal["hostile_rim"] = pal["rim"]
	return pal
