class_name AudioCues
extends RefCounted
## Cue names for the relic war. A missing per-skill file falls back to the
## class family, so every skill key still resolves. No playback here.

const CUES := {
	"menu": "res://assets/audio/menu.ogg",
	"intro_epic": "res://assets/audio/intro_epic.ogg",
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
	"page_turn": "res://assets/audio/page_turn.ogg",
	"floor_reward": "res://assets/audio/floor_reward.ogg",
	"quest_accept": "res://assets/audio/quest_accept.mp3",
	"quest_update": "res://assets/audio/quest_update.mp3",
	"quest_complete": "res://assets/audio/quest_complete.mp3",
	"mythallar_hum": "res://assets/audio/mythallar_hum.mp3",
	"ambience_castle": "res://assets/audio/ambience_castle.mp3",
	"coin_pickup": "res://assets/audio/coin_pickup.wav",
	"potion_drink": "res://assets/audio/potion_drink.wav",
	"shop_buy": "res://assets/audio/shop_buy.wav",
	"shop_open": "res://assets/audio/shop_open.wav",
}

const LOOP_CUES := ["menu", "intro_epic", "field", "relic", "ambience", "ambience_castle", "mythallar_hum"]

## Pre-generated PT-BR NPC voice line: assets/audio/voices/<npc>/<line>.ogg
## (or .mp3/.wav). Returns "" when none ships; the dialogue UI then falls
## back to a plain typewriter pace. No HTTP at runtime — every line is an
## imported asset (check-gates rule).
static func voice_path(npc_code: String, line_key: String) -> String:
	if npc_code.is_empty() or line_key.is_empty():
		return ""
	for ext in ["ogg", "mp3", "wav"]:
		var p := "res://assets/audio/voices/%s/%s.%s" % [npc_code, line_key, ext]
		if ResourceLoader.exists(p):
			return p
	return ""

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


## While a voice is on the air the game steps back by these many dB.
const VOICE_DUCK_MUSIC_DB := 8.0
const VOICE_DUCK_SFX_DB := 4.0


## Music bus level. The Config slider is the base; the relic, a dip and voice
## ducking only subtract from it. `duck` is 0 (no voice) to 1 (full duck).
static func music_bus_db(music_volume: float, relic: bool, dipped: bool, duck: float = 0.0) -> float:
	if music_volume <= 0.001:
		return -80.0
	var db := linear_to_db(clampf(music_volume, 0.0, 1.0)) - 2.0
	if relic:
		db -= 8.0
	if dipped:
		db -= 12.0
	return db - VOICE_DUCK_MUSIC_DB * clampf(duck, 0.0, 1.0)


static func sfx_bus_db(sfx_volume: float, duck: float = 0.0) -> float:
	if sfx_volume <= 0.001:
		return -80.0
	return linear_to_db(clampf(sfx_volume, 0.0, 1.0)) - 2.0 - VOICE_DUCK_SFX_DB * clampf(duck, 0.0, 1.0)


static func path_for(cue: String) -> String:
	if cue.begins_with("res://"):
		return cue
	return str(CUES.get(cue, ""))


static func golpe_cue(class_code: String, _variant: int = 0) -> String:
	if MobKits.has_kit(class_code):
		return MobKits.golpe_cue(class_code)
	return str(GOLPE_FAMILY.get(SkillData.normalize_class(class_code), "golpe_steel"))


## A shipped `assets/audio/skills/<key>.ogg` replaces the family cast.
static func cast_cue(class_code: String, skill_key: String) -> String:
	if skill_key != "":
		var unique := "res://assets/audio/skills/%s.ogg" % skill_key
		if ResourceLoader.exists(unique):
			return unique
		if MobKits.has_skill_key(skill_key):
			return MobKits.cast_cue(skill_key)
	return str(CAST_FAMILY.get(SkillData.normalize_class(class_code), "cast_steel"))


static func loops(cue: String) -> bool:
	return cue in LOOP_CUES
