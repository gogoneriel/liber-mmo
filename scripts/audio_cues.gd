class_name AudioCues
extends RefCounted
## Cue names for the relic war. A missing per-skill file falls back to the
## class family, so every skill key still resolves. No playback here.

const CUES := {
	"menu": "res://assets/audio/menu.ogg",
	"field": "res://assets/audio/field.ogg",
	"relic": "res://assets/audio/relic.ogg",
	"ambience": "res://assets/audio/ambience.ogg",
	"footstep": "res://assets/audio/footstep.ogg",
	"golpe_steel": "res://assets/audio/golpe_steel.ogg",
	"golpe_light": "res://assets/audio/golpe_light.ogg",
	"golpe_holy": "res://assets/audio/golpe_holy.ogg",
	"golpe_void": "res://assets/audio/golpe_void.ogg",
	"cast_steel": "res://assets/audio/cast_steel.ogg",
	"cast_shadow": "res://assets/audio/cast_shadow.ogg",
	"cast_bow": "res://assets/audio/cast_bow.ogg",
	"cast_holy": "res://assets/audio/cast_holy.ogg",
	"cast_void": "res://assets/audio/cast_void.ogg",
	"hit": "res://assets/audio/hit.ogg",
	"death": "res://assets/audio/death.ogg",
	"respawn": "res://assets/audio/respawn.ogg",
	"relic_take": "res://assets/audio/relic_take.ogg",
	"match_end": "res://assets/audio/match_end.ogg",
	"ui_click": "res://assets/audio/ui_click.ogg",
	"ui_confirm": "res://assets/audio/ui_confirm.ogg",
	"ui_fail": "res://assets/audio/ui_fail.ogg",
	"floor_reward": "res://assets/audio/floor_reward.ogg",
	"coin_pickup": "res://assets/audio/coin_pickup.wav",
	"potion_drink": "res://assets/audio/potion_drink.wav",
	"shop_buy": "res://assets/audio/shop_buy.wav",
	"shop_open": "res://assets/audio/shop_open.wav",
}

const LOOP_CUES := ["menu", "field", "relic", "ambience"]

## Warrior and Paladin share steel. Assassin and Archer share the light
## Golpe. White Mage and Black Mage are split so one sample is not both.
const GOLPE_FAMILY := {
	"paladin": "golpe_steel",
	"warrior": "golpe_steel",
	"assassin": "golpe_light",
	"archer": "golpe_light",
	"white_mage": "golpe_holy",
	"black_mage": "golpe_void",
}

const CAST_FAMILY := {
	"paladin": "cast_steel",
	"warrior": "cast_steel",
	"assassin": "cast_shadow",
	"archer": "cast_bow",
	"white_mage": "cast_holy",
	"black_mage": "cast_void",
}

const FAMILIES := [
	"golpe_steel", "golpe_light", "golpe_holy", "golpe_void",
	"cast_steel", "cast_shadow", "cast_bow", "cast_holy", "cast_void",
]


static func path_for(cue: String) -> String:
	if cue.begins_with("res://"):
		return cue
	return str(CUES.get(cue, ""))


static func golpe_cue(class_code: String, _variant: int = 0) -> String:
	return str(GOLPE_FAMILY.get(SkillData.normalize_class(class_code), "golpe_steel"))


## A shipped `assets/audio/skills/<key>.ogg` replaces the family cast.
static func cast_cue(class_code: String, skill_key: String) -> String:
	if skill_key != "":
		var unique := "res://assets/audio/skills/%s.ogg" % skill_key
		if ResourceLoader.exists(unique):
			return unique
	return str(CAST_FAMILY.get(SkillData.normalize_class(class_code), "cast_steel"))


static func loops(cue: String) -> bool:
	return cue in LOOP_CUES
