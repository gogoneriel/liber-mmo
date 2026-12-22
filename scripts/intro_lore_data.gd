class_name IntroLoreData
extends RefCounted
## Pure data contract for the post-auth Chronicle of Netheriel (-1500) open
## grimoire shown after the "LIBERETHER presents" studio splash.
## Canon names come from docs/design/vision.md: three factions (Rocket, Arbone,
## Uni), Castle Magnolia, the Infinity Tower, and the six weapon-channeled
## classes (Paladin, Warrior, Assassin, Archer, White Mage, Black Mage).
## Bump CHRONICLE_REV when the opening story changes so returning players
## see "LIBERETHER presents" and the six-chapter book again.
const CHRONICLE_REV := "35"

const DISPLAY_FONT_PATHS := [
	"res://assets/fonts/cinzel_bold.ttf",
	"res://assets/fonts/display_serif.ttf",
	"res://assets/fonts/cinzel.otf",
]

const UI_LOCALE_KEYS := [
	"intro_presents",
	"intro_game_title",
	"intro_splash_sub",
	"intro_click_begin",
	"intro_skip",
	"intro_mute",
	"intro_unmute",
	"intro_prev",
	"intro_next",
	"intro_enter_magnolia",
	"intro_chronicle_btn",
	"intro_replay_btn",
	"intro_replay_section",
	"intro_replay_desc",
	"intro_page_counter",
	"intro_nav_hint",
]

const SPREADS := [
	{
		"id": "netheriel_floating_city",
		"roman": "I",
		"art_path": "res://assets/lore/spread_01_netheriel.jpg",
		"fallback_art": "res://assets/ui/magnolia_map.png",
		"fallback_kind": "map",
		"accent": Color(0.98, 0.83, 0.42, 1.0),
		"kb_pan": Vector2(0.016, -0.010),
		"title_key": "lore_s1_title",
		"subtitle_key": "lore_s1_sub",
		"body_key": "lore_s1_body",
		"caption_key": "lore_s1_cap",
		"badge_keys": ["lore_s1_b1", "lore_s1_b2", "lore_s1_b3"],
	},
	{
		"id": "three_factions",
		"roman": "II",
		"art_path": "res://assets/lore/spread_02_factions.jpg",
		"fallback_art": "",
		"fallback_kind": "nations",
		"accent": Color(0.45, 0.72, 1.0, 1.0),
		"kb_pan": Vector2(-0.014, -0.008),
		"title_key": "lore_s2_title",
		"subtitle_key": "lore_s2_sub",
		"body_key": "lore_s2_body",
		"caption_key": "lore_s2_cap",
		"badge_keys": ["lore_s2_b1", "lore_s2_b2", "lore_s2_b3"],
	},
	{
		"id": "castle_magnolia",
		"roman": "III",
		"art_path": "res://assets/lore/spread_03_magnolia.jpg",
		"fallback_art": "res://assets/ui/magnolia_map.png",
		"fallback_kind": "castle",
		"accent": Color(0.98, 0.62, 0.25, 1.0),
		"kb_pan": Vector2(0.012, -0.012),
		"title_key": "lore_s3_title",
		"subtitle_key": "lore_s3_sub",
		"body_key": "lore_s3_body",
		"caption_key": "lore_s3_cap",
		"badge_keys": ["lore_s3_b1", "lore_s3_b2", "lore_s3_b3"],
	},
	{
		"id": "infinity_tower",
		"roman": "IV",
		"art_path": "res://assets/lore/spread_04_tower.jpg",
		"fallback_art": "res://assets/ui/ether_tower.jpg",
		"fallback_kind": "tower",
		"accent": Color(0.76, 0.56, 1.0, 1.0),
		"kb_pan": Vector2(0.0, -0.018),
		"title_key": "lore_s4_title",
		"subtitle_key": "lore_s4_sub",
		"body_key": "lore_s4_body",
		"caption_key": "lore_s4_cap",
		"badge_keys": ["lore_s4_b1", "lore_s4_b2", "lore_s4_b3"],
	},
	{
		"id": "six_classes",
		"roman": "V",
		"art_path": "res://assets/lore/spread_05_classes.jpg",
		"fallback_art": "",
		"fallback_kind": "classes",
		"accent": Color(0.98, 0.83, 0.42, 1.0),
		"kb_pan": Vector2(-0.012, -0.008),
		"title_key": "lore_s5_title",
		"subtitle_key": "lore_s5_sub",
		"body_key": "lore_s5_body",
		"caption_key": "lore_s5_cap",
		"badge_keys": ["lore_s5_b1", "lore_s5_b2", "lore_s5_b3"],
	},
	{
		"id": "call_to_arms",
		"roman": "VI",
		"art_path": "res://assets/lore/spread_06_call.jpg",
		"fallback_art": "res://assets/ui/magnolia_map.png",
		"fallback_kind": "call",
		"accent": Color(1.0, 0.90, 0.56, 1.0),
		"kb_pan": Vector2(0.014, -0.010),
		"title_key": "lore_s6_title",
		"subtitle_key": "lore_s6_sub",
		"body_key": "lore_s6_body",
		"caption_key": "lore_s6_cap",
		"badge_keys": ["lore_s6_b1", "lore_s6_b2", "lore_s6_b3"],
	},
]


static func spreads() -> Array:
	return SPREADS


static func spread_count() -> int:
	return SPREADS.size()


static func get_spread(index: int) -> Dictionary:
	if SPREADS.is_empty():
		return {}
	return SPREADS[clampi(index, 0, SPREADS.size() - 1)]


static func all_locale_keys() -> Array[String]:
	var keys: Array[String] = []
	for k in UI_LOCALE_KEYS:
		keys.append(str(k))
	for s in SPREADS:
		keys.append(str(s["title_key"]))
		keys.append(str(s["subtitle_key"]))
		keys.append(str(s["body_key"]))
		keys.append(str(s["caption_key"]))
		for bk in s["badge_keys"]:
			keys.append(str(bk))
	return keys


static func preload_paths() -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for s in SPREADS:
		for field in ["art_path", "fallback_art"]:
			var p := str(s.get(field, ""))
			if p.is_empty() or seen.has(p):
				continue
			seen[p] = true
			out.append(p)
	return out


static func resolve_display_font() -> Font:
	for p in DISPLAY_FONT_PATHS:
		if ResourceLoader.exists(p):
			var loaded := load(p) as Font
			if loaded != null:
				return loaded
	return null


## Formats a spread narrative with an illuminated burnished-gold drop-cap on
## the opening character and subtle gold highlights on bulleted entries.
static func format_illuminated_bbcode(raw_text: String) -> String:
	if raw_text.is_empty():
		return ""
	var first_char := _escape_bbcode(raw_text.substr(0, 1))
	var rest := _escape_bbcode(raw_text.substr(1))
	# Highlight bullet markers in antique gold for clean visual rhythm.
	rest = rest.replace("• ", "[color=#f5d26b]✦[/color] ")
	return "[font_size=30][color=#ffed9e][b]%s[/b][/color][/font_size]%s" % [first_char, rest]


static func _escape_bbcode(text: String) -> String:
	var out := ""
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch == "[":
			out += "[lb]"
		elif ch == "]":
			out += "[rb]"
		else:
			out += ch
	return out
