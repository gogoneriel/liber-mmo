extends RefCounted
## The tower speaks five languages. Class names and nation names are not in
## this table. The word Ether stays Ether in every language.


const KEYS := ["title", "floor", "level", "fell", "bonus", "enter", "stair", "leave"]

const ETHER_LINES := ["enter", "leave"]

const EXPECTED := {
	"pt-BR": {
		"title": "Torre Infinita",
		"floor": "Andar",
		"level": "Nível",
		"fell": "Você caiu",
		"bonus": "Mais HP, MP, ATK e crítico",
		"enter": "Entrando na Torre Ether",
		"stair": "A escada do próximo andar",
		"leave": "Você deixou a Torre Ether",
	},
	"en": {
		"title": "Infinity Tower",
		"floor": "Floor",
		"level": "Level",
		"fell": "You fell",
		"bonus": "More HP, MP, ATK, and crit",
		"enter": "Entering the Ether Tower",
		"stair": "The stair to the next floor",
		"leave": "You left the Ether Tower",
	},
	"es-AR": {
		"title": "Torre infinita",
		"floor": "Piso",
		"level": "Nivel",
		"fell": "Te caiste",
		"bonus": "Más HP, MP, ATK y crítico",
		"enter": "Entrando a la Torre Ether",
		"stair": "La escalera del próximo piso",
		"leave": "Dejaste la Torre Ether",
	},
	"fr": {
		"title": "Tour infinie",
		"floor": "Étage",
		"level": "Niveau",
		"fell": "Vous êtes tombé",
		"bonus": "Plus de PV, PM, ATK et de critique",
		"enter": "Entrée dans la Tour Ether",
		"stair": "L'escalier du prochain étage",
		"leave": "Vous avez quitté la Tour Ether",
	},
	"de": {
		"title": "Endloser Turm",
		"floor": "Stock",
		"level": "Stufe",
		"fell": "Du bist gefallen",
		"bonus": "Mehr LP, MP, ATK und Krit",
		"enter": "Eintritt in den Ether-Turm",
		"stair": "Die Treppe zum nächsten Stock",
		"leave": "Du hast den Ether-Turm verlassen",
	},
}


static func run() -> Dictionary:
	var failures: Array[String] = []
	if Locale.CODES.size() != 5:
		failures.append("there are not five languages")
	if Locale.normalize("nope") != "pt-BR" or Locale.normalize("") != "pt-BR":
		failures.append("an unknown language does not fall back to pt-BR")
	for code in Locale.CODES:
		if not EXPECTED.has(code):
			failures.append("missing expected copy for %s" % code)
			continue
		var want: Dictionary = EXPECTED[code]
		if Locale.name(code).is_empty():
			failures.append("%s has no button name" % code)
		for key in KEYS:
			var got := Locale.line(code, key)
			if got != str(want[key]):
				failures.append("%s %s is %s" % [code, key, got])
		for moment in ETHER_LINES:
			var spoken := Locale.line(code, moment)
			if not spoken.contains("Ether"):
				failures.append("%s %s does not keep the word Ether" % [code, moment])
			if spoken.contains("éter") or spoken.contains("éther") or spoken.contains("Äther"):
				failures.append("%s %s translates Ether" % [code, moment])
		for mp_key in ["tower_host", "tower_join", "tower_full", "update_required", "tower_wrong_mode", "war_wrong_mode",
				"perfect_party", "perfect_party_bonus", "party_title", "downed", "rank_title", "rank_empty", "rank_floor_short",
				"tab_hero", "tab_map", "tab_rank", "mode_war", "mode_field", "btn_join_war", "btn_view_field",
				"skills_title", "stage_hint", "map_subtitle", "map_relic_name", "map_lore_rocket", "map_lore_arbone", "map_lore_uni", "map_lore_relic", "map_lore_tower",
				"map_castle_badge", "map_castle_cycle", "map_castle_disputed", "map_castle_buffs",
				"map_filter_playable", "map_filter_nations", "map_filter_future", "map_future_locked",
				"map_future_north_name", "map_future_east_name", "map_future_west_name", "map_future_south_name",
				"auth_required", "auth_invalid", "auth_expired", "pass_expired", "already_online", "all_towers_full",
				"tower_room_label", "tower_room_auto", "tower_room_num", "auth_badge_active", "auth_gate_notice", "btn_update",
				"loading_connecting", "loading_world", "loading_tower", "loading_reconnecting", "status_connection_lost",
				"tower_mode_pve", "tower_mode_pvp", "tower_badge_pve", "tower_badge_pvp", "rank_pvp_badge", "tower_safe_zone",
				"tower_guardian_title", "tower_guardian_sub", "tower_guardian_intro", "tower_pve_rules", "tower_pvp_rules",
				"tower_enter_pve", "tower_enter_pvp", "tower_enter_solo", "tower_back_menu", "tower_pvp_xp_lost", "tower_pvp_xp_gain",
				"party_pvp_same_nation", "tower_pvp_mixed_party", "party_enter_tower_pvp",
				"tower_mob_xp_lost", "trade_pvp_nation", "trade_closed", "trade_pair_cancel"]:
			if Locale.line(code, mp_key).is_empty():
				failures.append("%s is missing %s" % [code, mp_key])
		# The XP lines take (amount, other player name) in that order.
		for xp_key in ["tower_pvp_xp_lost", "tower_pvp_xp_gain"]:
			var xp_line := Locale.line(code, xp_key)
			if not xp_line.contains("%d") or not xp_line.contains("%s") or xp_line.find("%d") > xp_line.find("%s"):
				failures.append("%s %s does not format as amount then name" % [code, xp_key])
		for pvp_key in ["tower_pvp_rules", "tower_pve_rules", "tower_pvp_xp_lost"]:
			var pvp_line := Locale.line(code, pvp_key)
			if pvp_key == "tower_pvp_rules" and (not pvp_line.contains("2x") or not pvp_line.contains("1 %") and not pvp_line.contains("1%")):
				failures.append("%s PvP rules text drops the 2x or the 1%% rule" % code)
		if Locale.short_name(code).is_empty():
			failures.append("%s has no short button name" % code)
	if Locale.line("es-AR", "fell") != "Te caiste":
		failures.append("Argentine Spanish does not use voseo")
	if Locale.line("es-AR", "leave") != "Dejaste la Torre Ether":
		failures.append("Argentine Spanish leave line does not use voseo")
	return {"pass": failures.is_empty(), "failures": failures}
