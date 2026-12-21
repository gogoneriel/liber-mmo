class_name HeroUI
extends Control
## Herói (Hero Sheet) modal: Identity (Name, Nation Rocket/Arbone/Uni, Class,
## Guild [TAG], Level/EXP, Duel W/L, Best Tower Floor), computed combat stats,
## equipped ETH Relic, live Hide Helmet toggle, skill unlock levels, the
## pick-once evolution choice, and the paid respec in the peacetime Castle.

signal closed

var _open := false
var _active_tab := "skills" # "skills" | "activity"
var _activity_loading := false
var _title_lbl: Label
var _identity_box: VBoxContainer
var _stats_box: VBoxContainer
var _skills_box: VBoxContainer
var _activity_box: VBoxContainer
var _skills_scroll: ScrollContainer
var _activity_scroll: ScrollContainer
var _tab_skills_btn: Button
var _tab_activity_btn: Button
var _helmet_check: CheckButton
var _evo_hint_lbl: Label
var _respec_btn: Button
## "skill=branch" waiting for the second click that makes the pick final.
var _confirm_pick := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	for sig in [Game.wallet_changed, Game.players_changed, Game.guild_changed, Game.quests_changed, Game.progression_changed]:
		if not sig.is_connected(refresh):
			sig.connect(refresh)
	if not Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.connect(_on_appearance_changed)
	if not Game.activity_log_received.is_connected(_on_activity_log_received):
		Game.activity_log_received.connect(_on_activity_log_received)
	refresh()


func _exit_tree() -> void:
	for sig in [Game.wallet_changed, Game.players_changed, Game.guild_changed, Game.quests_changed, Game.progression_changed]:
		if sig.is_connected(refresh):
			sig.disconnect(refresh)
	if Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.disconnect(_on_appearance_changed)
	if Game.activity_log_received.is_connected(_on_activity_log_received):
		Game.activity_log_received.disconnect(_on_activity_log_received)


func _on_appearance_changed(_peer_id: int) -> void:
	if _open:
		refresh()


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _active_tab == "activity":
		_request_activity()
	refresh()


func _request_activity() -> void:
	_activity_loading = true
	Game.request_my_activity_log()


func _on_activity_log_received(_entries: Array) -> void:
	_activity_loading = false
	if _open:
		refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_confirm_pick = ""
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

	_respec_btn = Button.new()
	_respec_btn.focus_mode = Control.FOCUS_NONE
	_respec_btn.custom_minimum_size = Vector2(0, 30)
	_respec_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_respec_btn)
	_respec_btn.pressed.connect(_on_respec_pressed)
	ctrl_row.add_child(_respec_btn)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	col.add_child(tab_row)
	_tab_skills_btn = Button.new()
	_tab_skills_btn.focus_mode = Control.FOCUS_NONE
	_tab_skills_btn.custom_minimum_size = Vector2(140, 30)
	_tab_skills_btn.add_theme_font_size_override("font_size", 12)
	_tab_skills_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_active_tab = "skills"
		refresh()
	)
	tab_row.add_child(_tab_skills_btn)

	_tab_activity_btn = Button.new()
	_tab_activity_btn.focus_mode = Control.FOCUS_NONE
	_tab_activity_btn.custom_minimum_size = Vector2(140, 30)
	_tab_activity_btn.add_theme_font_size_override("font_size", 12)
	_tab_activity_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_active_tab = "activity"
		_request_activity()
		refresh()
	)
	tab_row.add_child(_tab_activity_btn)

	_skills_scroll = ScrollContainer.new()
	_skills_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skills_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_skills_scroll)

	_skills_box = VBoxContainer.new()
	_skills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_box.add_theme_constant_override("separation", 6)
	_skills_scroll.add_child(_skills_box)

	_activity_scroll = ScrollContainer.new()
	_activity_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_activity_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_activity_scroll.visible = false
	col.add_child(_activity_scroll)

	_activity_box = VBoxContainer.new()
	_activity_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_box.add_theme_constant_override("separation", 5)
	_activity_scroll.add_child(_activity_box)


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

	var skill_lv := Game.my_skill_level()
	var pending := SkillProgressionRules.pending_evolution_count(Game.my_class, Game.my_evolutions, skill_lv)
	if pending > 0:
		_evo_hint_lbl.text = Locale.line(lang, "hero_evo_pick_hint") % pending
		_evo_hint_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
	else:
		_evo_hint_lbl.text = Locale.line(lang, "hero_evo_locked")
		_evo_hint_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	var respec_err := SkillProgressionRules.respec_error(Game.my_evolutions, Game.gold, Game.can_respec_evolutions())
	_respec_btn.text = Locale.line(lang, "hero_respec_confirm" if _confirm_pick == "respec" else "hero_respec_btn") % SkillProgressionRules.RESPEC_GOLD_COST
	_respec_btn.disabled = not respec_err.is_empty()
	_respec_btn.tooltip_text = Locale.line(lang, respec_err) if not respec_err.is_empty() else Locale.line(lang, "hero_respec_tip")
	if not respec_err.is_empty() and _confirm_pick == "respec":
		_confirm_pick = ""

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
	var need_xp := LevelRules.xp_to_next(cur_lvl)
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

	for c in _stats_box.get_children():
		c.queue_free()
	_stats_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_stats"), 14, MenuTheme.GOLD))
	var refine := EthRelicRules.refine_level(Game.eth_equipped) if EthRelicRules.has_relic(Game.eth_equipped) else 0
	var hp_mult := 1.0 + float(refine) * EthRelicRules.HP_PER_REFINE
	var mp_mult := 1.0 + float(refine) * EthRelicRules.MP_PER_REFINE
	var champ_mult := Game.champion_stat_multiplier(Game.my_faction)
	var eff_hp := CastleWarRules.scale_stat(int(round(float(LevelRules.max_hp(Game.my_class, cur_lvl)) * hp_mult)), champ_mult)
	var eff_mp := CastleWarRules.scale_stat(int(round(float(LevelRules.max_mp(Game.my_class, cur_lvl)) * mp_mult)), champ_mult)
	var eff_atk := CastleWarRules.scale_stat(int(round(float(LevelRules.atk(cur_lvl)) * EthRelicRules.damage_multiplier(Game.eth_equipped))), champ_mult)
	var crit_pct := LevelRules.crit_chance(cur_lvl) * 100.0
	var crit_dmg_pct := (1.5 + LevelRules.crit_damage_bonus(cur_lvl)) * 100.0
	_stats_box.add_child(MenuTheme.make_label("HP: %d   ·   MP: %d" % [eff_hp, eff_mp], 13, MenuTheme.TEXT_PRIMARY))
	_stats_box.add_child(MenuTheme.make_label("%s: %d" % [Locale.line(lang, "hero_atk"), eff_atk], 12, Color(1.0, 0.78, 0.45)))
	if champ_mult > 1.0:
		var secs := Game.champion_seconds_left()
		_stats_box.add_child(MenuTheme.make_label(
			"Campeão do Castelo: +20%% HP / MP / ATK (%dd %02dh)" % [secs / 86400, (secs % 86400) / 3600],
			12,
			MenuTheme.GOLD_BRIGHT
		))
	_stats_box.add_child(MenuTheme.make_label("%s: %.1f%%" % [Locale.line(lang, "hero_crit"), crit_pct], 12, Color(1.0, 0.65, 0.50)))
	_stats_box.add_child(MenuTheme.make_label("%s: %d%%" % [Locale.line(lang, "hero_crit_dmg"), int(round(crit_dmg_pct))], 12, Color(1.0, 0.65, 0.50)))
	_stats_box.add_child(MenuTheme.make_label("%s: 6.5 m/s" % Locale.line(lang, "hero_speed"), 12, MenuTheme.TEXT_MUTED))
	if EthRelicRules.has_relic(Game.eth_equipped):
		var elem := str(Game.eth_equipped.get("element", ""))
		var nft_tag := ("  ·  NFT #%s" % str(Game.eth_equipped.get("token_id", ""))) if EthRelicRules.is_onchain_nft(Game.eth_equipped) else ("  ·  NFT" if EthRelicRules.is_nft(Game.eth_equipped) else "")
		var stored := EthRelicRules.stored_sleth(Game.eth_equipped)
		var sleth_tag := ("  ·  " + EthRelicRules.format_sleth_usd(stored, Game.wallet_sleth_price_cents)) if stored > 0 else ""
		_stats_box.add_child(MenuTheme.make_label(
			"%s: ETH +%d%s%s%s" % [Locale.line(lang, "hero_relic"), refine, (" (" + elem.to_upper() + ")") if not elem.is_empty() else "", nft_tag, sleth_tag],
			12,
			MenuTheme.GOLD_BRIGHT
		))
	else:
		_stats_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_no_relic"), 12, MenuTheme.TEXT_MUTED))
	if Game.wallet_sleth_cents > 0 or Game.wallet_nfts_synced_at > 0:
		_stats_box.add_child(MenuTheme.make_label(
			"LiberWallet: %s" % EthRelicRules.format_sleth_usd(Game.wallet_sleth_cents, Game.wallet_sleth_price_cents),
			12,
			Color(0.68, 0.90, 1.0)
		))

	for c in _skills_box.get_children():
		c.queue_free()
	var live_evos := SkillProgressionRules.filter_evolutions_for_level(Game.my_class, Game.my_evolutions, skill_lv)
	var parsed_evos := SkillData.parse_evolutions(live_evos)
	for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
		var sk := SkillData.get_class_slot(Game.my_class, slot, live_evos)
		if sk.is_empty():
			continue
		var sk_key := str(sk.get("key", ""))
		var unlocked := SkillProgressionRules.is_skill_unlocked(slot, skill_lv)
		var evo_open := SkillProgressionRules.is_evolution_unlocked(slot, skill_lv)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 10, 6))
		card.modulate = Color(1, 1, 1, 1) if unlocked else Color(1, 1, 1, 0.55)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var sk_info := VBoxContainer.new()
		sk_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sk_name := str(sk.get("name", sk_key))
		var cd := float(sk.get("cooldown", 0.0))
		var mp_cost := int(sk.get("mp", 0))
		sk_info.add_child(MenuTheme.make_label("[%d] %s  (MP %d · %.0fs)" % [slot + 1, sk_name, mp_cost, cd], 13, MenuTheme.TEXT_PRIMARY))
		var desc := str(sk.get("desc", ""))
		if not desc.is_empty():
			sk_info.add_child(MenuTheme.make_label(desc, 11, MenuTheme.TEXT_MUTED))
		var evos: Variant = sk.get("evolutions", {})
		var has_evos := typeof(evos) == TYPE_DICTIONARY and not (evos as Dictionary).is_empty()
		var gate_text := ""
		if not unlocked:
			gate_text = Locale.line(lang, "skill_locked_hint") % SkillProgressionRules.skill_unlock_level(slot)
		elif has_evos and not evo_open:
			gate_text = Locale.line(lang, "hero_evo_at") % SkillProgressionRules.evolution_unlock_level(slot)
		if not gate_text.is_empty():
			sk_info.add_child(MenuTheme.make_label(gate_text, 11, Color(1.0, 0.70, 0.45)))
		row.add_child(sk_info)

		if has_evos:
			var cur_branch := str(parsed_evos.get(sk_key, ""))
			for bkey in (evos as Dictionary).keys():
				var bcode := str(bkey)
				var patch: Variant = (evos as Dictionary)[bkey]
				var blabel := bcode.to_upper()
				if typeof(patch) == TYPE_DICTIONARY and not str((patch as Dictionary).get("label", "")).is_empty():
					blabel = str((patch as Dictionary).get("label", bcode))
				var pick_id := "%s=%s" % [sk_key, bcode]
				var bbtn := Button.new()
				bbtn.text = blabel
				if cur_branch == bcode:
					bbtn.text = blabel + "  ✓"
				elif _confirm_pick == pick_id:
					bbtn.text = Locale.line(lang, "hero_evo_confirm")
				bbtn.custom_minimum_size = Vector2(118, 28)
				bbtn.add_theme_font_size_override("font_size", 11)
				bbtn.focus_mode = Control.FOCUS_NONE
				bbtn.disabled = not evo_open or not cur_branch.is_empty()
				bbtn.tooltip_text = Locale.line(lang, "hero_evo_pick_tip")
				MenuTheme.apply_pill(bbtn, cur_branch == bcode or _confirm_pick == pick_id, MenuTheme.GOLD)
				bbtn.pressed.connect(_on_evo_pressed.bind(sk_key, bcode))
				row.add_child(bbtn)
		_skills_box.add_child(card)

	if _tab_skills_btn != null and _tab_activity_btn != null:
		_tab_skills_btn.text = Locale.line(lang, "hero_tab_skills")
		_tab_activity_btn.text = Locale.line(lang, "hero_tab_activity")
		MenuTheme.apply_pill(_tab_skills_btn, _active_tab == "skills", MenuTheme.GOLD)
		MenuTheme.apply_pill(_tab_activity_btn, _active_tab == "activity", MenuTheme.GOLD)
	if _skills_scroll != null and _activity_scroll != null:
		_skills_scroll.visible = _active_tab == "skills"
		_activity_scroll.visible = _active_tab == "activity"
	if _activity_box != null and _active_tab == "activity":
		_refresh_activity_box(lang)


func _refresh_activity_box(lang: String) -> void:
	for c in _activity_box.get_children():
		c.queue_free()
	if _activity_loading and Game.my_activity_log.is_empty():
		_activity_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_activity_loading"), 12, MenuTheme.TEXT_MUTED))
		return
	if Game.my_activity_log.is_empty():
		_activity_box.add_child(MenuTheme.make_label(Locale.line(lang, "hero_activity_empty"), 12, MenuTheme.TEXT_MUTED))
		return
	for i in range(Game.my_activity_log.size() - 1, -1, -1):
		var raw: Variant = Game.my_activity_log[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var ts := int(entry.get("ts", 0))
		var dt := Time.get_datetime_dict_from_unix_time(ts) if ts > 0 else {}
		var stamp := "%02d/%02d %02d:%02d" % [int(dt.get("day", 0)), int(dt.get("month", 0)), int(dt.get("hour", 0)), int(dt.get("minute", 0))] if not dt.is_empty() else "--:--"
		var kind := str(entry.get("kind", ""))
		var summary := str(entry.get("summary", ""))
		var card := PanelContainer.new()
		var border := MenuTheme.GOLD if kind == "gm_action" else MenuTheme.BORDER_SUBTLE
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, border, 6, 1, 10, 6))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var ts_lbl := MenuTheme.make_label(stamp, 11, MenuTheme.TEXT_MUTED)
		ts_lbl.custom_minimum_size = Vector2(88, 0)
		row.add_child(ts_lbl)
		var col_c := MenuTheme.GOLD_BRIGHT if kind == "gm_action" else MenuTheme.TEXT_PRIMARY
		var msg_lbl := MenuTheme.make_label(summary, 12, col_c)
		msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(msg_lbl)
		_activity_box.add_child(card)


## First click arms the branch, the second click makes the pick final.
func _on_evo_pressed(skill_key: String, branch: String) -> void:
	AudioDirector.play_ui("ui_click")
	var pick_id := "%s=%s" % [skill_key, branch]
	if _confirm_pick != pick_id:
		_confirm_pick = pick_id
		refresh()
		return
	_confirm_pick = ""
	Game.pick_my_evolution(skill_key, branch)
	refresh()


func _on_respec_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if _confirm_pick != "respec":
		_confirm_pick = "respec"
		refresh()
		return
	_confirm_pick = ""
	Game.respec_my_evolutions()
	refresh()
