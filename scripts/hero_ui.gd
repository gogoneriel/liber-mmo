class_name HeroUI
extends Control
## Herói (Hero Sheet) modal: Identity (Name, Nation Rocket/Arbone/Uni, Class,
## Guild [TAG], Level/EXP, Duel W/L, Best Tower Floor), computed combat stats,
## equipped ETH Relic, live Hide Helmet toggle, and peacetime Praça Skill
## Evolution switching.

signal closed

var _open := false
var _title_lbl: Label
var _identity_box: VBoxContainer
var _stats_box: VBoxContainer
var _skills_box: VBoxContainer
var _helmet_check: CheckButton
var _evo_hint_lbl: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	for sig in [Game.wallet_changed, Game.players_changed, Game.guild_changed, Game.quests_changed]:
		if not sig.is_connected(refresh):
			sig.connect(refresh)
	if not Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.connect(_on_appearance_changed)
	refresh()


func _exit_tree() -> void:
	for sig in [Game.wallet_changed, Game.players_changed, Game.guild_changed, Game.quests_changed]:
		if sig.is_connected(refresh):
			sig.disconnect(refresh)
	if Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.disconnect(_on_appearance_changed)


func _on_appearance_changed(_peer_id: int) -> void:
	if _open:
		refresh()


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.045, 0.68)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(700, 540)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 16))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Herói", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(34, 32)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)

	var top_split := HBoxContainer.new()
	top_split.add_theme_constant_override("separation", 12)
	col.add_child(top_split)

	var id_card := PanelContainer.new()
	id_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 14, 10))
	top_split.add_child(id_card)
	_identity_box = VBoxContainer.new()
	_identity_box.add_theme_constant_override("separation", 5)
	id_card.add_child(_identity_box)

	var st_card := PanelContainer.new()
	st_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 14, 10))
	top_split.add_child(st_card)
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 5)
	st_card.add_child(_stats_box)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 12)
	ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(ctrl_row)

	_helmet_check = CheckButton.new()
	_helmet_check.focus_mode = Control.FOCUS_NONE
	_helmet_check.toggled.connect(_on_helmet_toggled)
	ctrl_row.add_child(_helmet_check)

	_evo_hint_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	_evo_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_evo_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ctrl_row.add_child(_evo_hint_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_skills_box = VBoxContainer.new()
	_skills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_skills_box)


func _on_helmet_toggled(pressed: bool) -> void:
	var cur := bool(CharacterAppearance.sanitize(Game.my_appearance).get("hide_helmet", false))
	if cur != pressed:
		AudioDirector.play_ui("ui_click")
		Game.toggle_local_helmet()


func refresh() -> void:
	if _identity_box == null:
		return
	var lang := Game.lang
	_title_lbl.text = "%s  [C]" % Locale.line(lang, "hero_title")
	_helmet_check.set_block_signals(true)
	_helmet_check.text = Locale.line(lang, "hero_hide_helmet")
	_helmet_check.button_pressed = bool(CharacterAppearance.sanitize(Game.my_appearance).get("hide_helmet", false))
	_helmet_check.set_block_signals(false)

	var can_evo := Game.can_switch_evolutions_live()
	_evo_hint_lbl.text = Locale.line(lang, "hero_evo_peacetime" if can_evo else "hero_evo_locked")
	_evo_hint_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62) if can_evo else MenuTheme.TEXT_MUTED)

	for c in _identity_box.get_children():
		c.queue_free()
	var guild_tag := GuildRules.format_tag(Game.my_guild_tag)
	var full_name := "%s %s" % [guild_tag, Game.my_name] if not guild_tag.is_empty() else Game.my_name
	_identity_box.add_child(MenuTheme.make_label(full_name, 16, MenuTheme.GOLD_BRIGHT))
	var ncol := Game.nation_color(Game.my_faction)
	_identity_box.add_child(MenuTheme.make_label(
		"%s  ·  %s" % [SkillData.display_name(Game.my_class), Game.nation_name(Game.my_faction)],
		13,
		ncol.lerp(Color.WHITE, 0.35)
	))
	var gname := str(Game.my_guild.get("name", ""))
	_identity_box.add_child(MenuTheme.make_label(
		"%s: %s" % [Locale.line(lang, "guild_title"), gname if not gname.is_empty() else Locale.line(lang, "hero_no_guild")],
		12,
		MenuTheme.TEXT_MUTED
	))
	var cur_lvl := Game.my_level if Game.is_mmorpg_active() else Game.tower_level
	var cur_xp := Game.my_exp if Game.is_mmorpg_active() else Game.tower_exp
	var need_xp := ProgressionRules.exp_for_next(cur_lvl) if Game.is_mmorpg_active() else TowerData.xp_to_next(cur_lvl)
	_identity_box.add_child(MenuTheme.make_label(
		"%s %d  ·  EXP %d/%d" % [Locale.line(lang, "level"), cur_lvl, cur_xp, need_xp],
		12,
		Color(0.70, 0.86, 1.0)
	))
	_identity_box.add_child(MenuTheme.make_label(
		Locale.line(lang, "hero_duel_record") % [Game.my_duel_wins, Game.my_duel_losses],
		12,
		MenuTheme.TEXT_PRIMARY
	))
	_identity_box.add_child(MenuTheme.make_label(
		Locale.line(lang, "hero_best_floor") % maxi(Game.my_best_floor, Game.tower_floor if Game.tower else 0),
		12,
		MenuTheme.TEXT_PRIMARY
	))

	# 6-slot paperdoll equipment summary (5 RPG slots + ETH Relic)
	_identity_box.add_child(MenuTheme.make_label("EQUIPAMENTO (6 SLOTS)", 11, MenuTheme.GOLD))
	var slot_labels := {
		"weapon": "Arma", "armor": "Armadura", "helm": "Elmo",
		"boots": "Botas", "accessory": "Acessório",
	}
	for slot_key in ItemRules.EQUIP_SLOTS:
		var eq_item: Dictionary = Game.my_equipment.get(slot_key, {})
		var eq_row := HBoxContainer.new()
		eq_row.add_theme_constant_override("separation", 6)
		var txt := "%s: %s" % [str(slot_labels.get(slot_key, slot_key)), ItemRules.item_name(eq_item) if not eq_item.is_empty() else "—"]
		var col_c := ItemRules.rarity_color(str(eq_item.get("rarity", "common"))) if not eq_item.is_empty() else MenuTheme.TEXT_MUTED
		var elbl := MenuTheme.make_label(txt, 11, col_c)
		elbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eq_row.add_child(elbl)
		if not eq_item.is_empty():
			var ubtn := Button.new()
			ubtn.text = "Remover"
			ubtn.custom_minimum_size = Vector2(68, 22)
			ubtn.add_theme_font_size_override("font_size", 10)
			ubtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(ubtn, MenuTheme.TEXT_MUTED, 5, 6, 2)
			ubtn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.unequip_gear(slot_key)
			)
			eq_row.add_child(ubtn)
		_identity_box.add_child(eq_row)

	for c in _stats_box.get_children():
		c.queue_free()
	_stats_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_stats"), 14, MenuTheme.GOLD))
	var refine := EthRelicRules.refine_level(Game.eth_equipped) if EthRelicRules.has_relic(Game.eth_equipped) else 0
	if Game.is_mmorpg_active():
		var derived := ProgressionRules.compute_derived_stats(Game.my_class, cur_lvl, Game.my_stats, Game.my_equipment)
		var hp_mult := 1.0 + float(refine) * EthRelicRules.HP_PER_REFINE
		var mp_mult := 1.0 + float(refine) * EthRelicRules.MP_PER_REFINE
		var base_hp := int(derived["max_hp"]) if Game.is_mmorpg_active() else ClassData.max_hp(Game.my_class)
		var base_mp := int(derived["max_mp"]) if Game.is_mmorpg_active() else ClassData.max_mp(Game.my_class)
		var eff_hp := int(round(float(base_hp) * hp_mult))
		var eff_mp := int(round(float(base_mp) * mp_mult))
		var dmg_pct := int(round((float(derived["damage_mult"]) * (1.0 + float(refine) * EthRelicRules.DMG_PER_REFINE) - 1.0) * 100.0)) if Game.is_mmorpg_active() else int(round(float(refine) * EthRelicRules.DMG_PER_REFINE * 100.0))
		var crit_pct: float = float(derived["crit_bonus"]) * 100.0
		_stats_box.add_child(MenuTheme.make_label("HP: %d   ·   MP: %d   ·   DEF: %d" % [eff_hp, eff_mp, int(derived["def"])], 13, MenuTheme.TEXT_PRIMARY))
		_stats_box.add_child(MenuTheme.make_label("ATK: %d (+%d%%)   ·   CRIT: +%.1f%%" % [int(derived["atk_bonus"]), dmg_pct, crit_pct], 12, Color(1.0, 0.78, 0.45)))
	else:
		var hero_level := Game.tower_level
		var hp_mult := 1.0 + float(refine) * EthRelicRules.HP_PER_REFINE
		var mp_mult := 1.0 + float(refine) * EthRelicRules.MP_PER_REFINE
		var eff_hp := int(round(float(LevelRules.max_hp(Game.my_class, hero_level)) * hp_mult))
		var eff_mp := int(round(float(LevelRules.max_mp(Game.my_class, hero_level)) * mp_mult))
		var eff_atk := int(round(float(LevelRules.atk(hero_level)) * EthRelicRules.damage_multiplier(Game.eth_equipped)))
		var crit_pct := LevelRules.crit_chance(hero_level) * 100.0
		var crit_dmg_pct := (1.5 + LevelRules.crit_damage_bonus(hero_level)) * 100.0
		_stats_box.add_child(MenuTheme.make_label("HP: %d   ·   MP: %d" % [eff_hp, eff_mp], 13, MenuTheme.TEXT_PRIMARY))
		_stats_box.add_child(MenuTheme.make_label("%s: %d" % [Locale.line(lang, "hero_atk"), eff_atk], 12, Color(1.0, 0.78, 0.45)))
		_stats_box.add_child(MenuTheme.make_label("%s: %.1f%%" % [Locale.line(lang, "hero_crit"), crit_pct], 12, Color(1.0, 0.65, 0.50)))
		_stats_box.add_child(MenuTheme.make_label("%s: %d%%" % [Locale.line(lang, "hero_crit_dmg"), int(round(crit_dmg_pct))], 12, Color(1.0, 0.65, 0.50)))
		_stats_box.add_child(MenuTheme.make_label("%s: 6.5 m/s" % Locale.line(lang, "hero_speed"), 12, MenuTheme.TEXT_MUTED))
	if EthRelicRules.has_relic(Game.eth_equipped):
		var elem := str(Game.eth_equipped.get("element", ""))
		_stats_box.add_child(MenuTheme.make_label(
			"%s: ETH +%d%s" % [Locale.line(lang, "hero_relic"), refine, (" (" + elem.to_upper() + ")") if not elem.is_empty() else ""],
			12,
			MenuTheme.GOLD_BRIGHT
		))
	else:
		_stats_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_no_relic"), 12, MenuTheme.TEXT_MUTED))

	# Allocatable RPG Stat Points (VIT / STR / INT / AGI)
	var sp_hdr := HBoxContainer.new()
	sp_hdr.add_theme_constant_override("separation", 8)
	var sp_lbl := MenuTheme.make_label("ATRIBUTOS  (Pontos livres: %d)" % Game.my_stat_points, 12, Color(0.50, 0.95, 0.68) if Game.my_stat_points > 0 else MenuTheme.GOLD)
	sp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_hdr.add_child(sp_lbl)
	var reset_btn := Button.new()
	reset_btn.text = "Resetar"
	reset_btn.custom_minimum_size = Vector2(68, 22)
	reset_btn.add_theme_font_size_override("font_size", 10)
	reset_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(reset_btn, MenuTheme.TEXT_MUTED, 5, 6, 2)
	reset_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		Game.reset_stat_points()
	)
	sp_hdr.add_child(reset_btn)
	_stats_box.add_child(sp_hdr)
	var stat_meta := [
		["vit", "VIT", "HP Máx"],
		["str", "STR", "ATK Físico"],
		["int", "INT", "ATK Mágico / MP"],
		["agi", "AGI", "CRIT / DEF"],
	]
	for entry in stat_meta:
		var skey := str(entry[0])
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 8)
		var sval := int(Game.my_stats.get(skey, 0))
		var slbl := MenuTheme.make_label("%s: %d  (%s)" % [str(entry[1]), sval, str(entry[2])], 12, MenuTheme.TEXT_PRIMARY)
		slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(slbl)
		var pbtn := Button.new()
		pbtn.text = "+1"
		pbtn.custom_minimum_size = Vector2(42, 24)
		pbtn.add_theme_font_size_override("font_size", 11)
		pbtn.focus_mode = Control.FOCUS_NONE
		pbtn.disabled = Game.my_stat_points <= 0
		MenuTheme.apply_cta(pbtn, MenuTheme.GOLD)
		pbtn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.allocate_stat_point(skey, 1)
		)
		srow.add_child(pbtn)
		_stats_box.add_child(srow)

	var max_evo_slots := ProgressionRules.unlocked_evolution_slots(cur_lvl)
	if Game.is_mmorpg_active():
		_evo_hint_lbl.text = "Evoluções desbloqueadas: %d/6 (Nv.%d — próxima no Nv.%d)" % [
			max_evo_slots, cur_lvl,
			ProgressionRules.EVOLUTION_UNLOCK_LEVELS[mini(max_evo_slots, 5)] if max_evo_slots < 6 else 30,
		]

	for c in _skills_box.get_children():
		c.queue_free()
	var parsed_evos := SkillData.parse_evolutions(Game.my_evolutions)
	for slot in range(1, 7):
		var sk := SkillData.get_class_slot(Game.my_class, slot, Game.my_evolutions)
		if sk.is_empty():
			continue
		var sk_key := str(sk.get("key", ""))
		var evo_unlocked := (not Game.is_mmorpg_active()) or (slot <= max_evo_slots)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 10, 6))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var sk_info := VBoxContainer.new()
		sk_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sk_name := str(sk.get("name", sk_key))
		var cd := float(sk.get("cooldown", 0.0))
		var mp_cost := int(sk.get("mp", 0))
		var lock_txt := "" if evo_unlocked else " · Evo Nv.%d" % ProgressionRules.EVOLUTION_UNLOCK_LEVELS[slot - 1]
		sk_info.add_child(MenuTheme.make_label("[%d] %s  (MP %d · %.0fs%s)" % [slot + 1, sk_name, mp_cost, cd, lock_txt], 13, MenuTheme.TEXT_PRIMARY))
		var desc := str(sk.get("desc", ""))
		if not desc.is_empty():
			sk_info.add_child(MenuTheme.make_label(desc, 11, MenuTheme.TEXT_MUTED))
		row.add_child(sk_info)

		var evos: Variant = sk.get("evolutions", {})
		if typeof(evos) == TYPE_DICTIONARY and not (evos as Dictionary).is_empty():
			var cur_branch := str(parsed_evos.get(sk_key, ""))
			for bkey in (evos as Dictionary).keys():
				var bcode := str(bkey)
				var patch: Variant = (evos as Dictionary)[bkey]
				var blabel := bcode.to_upper()
				if typeof(patch) == TYPE_DICTIONARY and not str((patch as Dictionary).get("label", "")).is_empty():
					blabel = str((patch as Dictionary).get("label", bcode))
				var bbtn := Button.new()
				bbtn.text = blabel
				bbtn.custom_minimum_size = Vector2(118, 28)
				bbtn.add_theme_font_size_override("font_size", 11)
				bbtn.focus_mode = Control.FOCUS_NONE
				bbtn.disabled = (not can_evo) or (not evo_unlocked)
				MenuTheme.apply_pill(bbtn, cur_branch == bcode, MenuTheme.GOLD)
				bbtn.pressed.connect(_toggle_evo.bind(sk_key, bcode))
				row.add_child(bbtn)
		_skills_box.add_child(card)


func _toggle_evo(skill_key: String, branch: String) -> void:
	if not Game.can_switch_evolutions_live():
		return
	AudioDirector.play_ui("ui_click")
	var parsed := SkillData.parse_evolutions(Game.my_evolutions)
	if str(parsed.get(skill_key, "")) == branch:
		parsed.erase(skill_key)
	else:
		parsed[skill_key] = branch
	var parts: Array[String] = []
	for k in parsed.keys():
		parts.append("%s=%s" % [str(k), str(parsed[k])])
	Game.set_my_evolutions(",".join(parts))
	refresh()
