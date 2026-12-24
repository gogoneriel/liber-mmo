class_name QuestUI
extends Control
## Missões (Quests) modal: Active & Completed tabs, server-tracked progress bars,
## reward previews (Ouro, ETH Shards, EXP), Claim Reward button, and Pin-to-HUD
## toggle (max 3 pinned quests).

signal closed

var _open := false
var _active_tab := "active"
var _title_lbl: Label
var _feedback_lbl: Label
var _tab_active: Button
var _tab_done: Button
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.quests_changed.is_connected(refresh):
		Game.quests_changed.connect(refresh)
	if not Game.wallet_changed.is_connected(refresh):
		Game.wallet_changed.connect(refresh)
	if not Game.quest_feedback.is_connected(_on_feedback):
		Game.quest_feedback.connect(_on_feedback)
	refresh()


func _exit_tree() -> void:
	if Game.quests_changed.is_connected(refresh):
		Game.quests_changed.disconnect(refresh)
	if Game.wallet_changed.is_connected(refresh):
		Game.wallet_changed.disconnect(refresh)
	if Game.quest_feedback.is_connected(_on_feedback):
		Game.quest_feedback.disconnect(_on_feedback)


func _on_feedback(msg: String) -> void:
	if _feedback_lbl != null:
		_feedback_lbl.text = msg


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _feedback_lbl != null:
		_feedback_lbl.text = ""
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func _build_ui() -> void:
	var frame := MenuTheme.make_modal_frame(self, "Missões", Vector2(684, 524), close_panel)
	var col: VBoxContainer = frame["col"]
	_title_lbl = frame["title"]

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)

	_tab_active = Button.new()
	_tab_active.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_active.custom_minimum_size = Vector2(0, 32)
	_tab_active.focus_mode = Control.FOCUS_NONE
	_tab_active.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_active_tab = "active"
		refresh()
	)
	tabs.add_child(_tab_active)

	_tab_done = Button.new()
	_tab_done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_done.custom_minimum_size = Vector2(0, 32)
	_tab_done.focus_mode = Control.FOCUS_NONE
	_tab_done.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_active_tab = "done"
		refresh()
	)
	tabs.add_child(_tab_done)

	_feedback_lbl = MenuTheme.make_label("", 12, Color(0.45, 0.94, 0.62))
	col.add_child(_feedback_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)


func refresh() -> void:
	if _list_box == null:
		return
	var lang := Game.lang
	_title_lbl.text = "%s  [L]" % Locale.line(lang, "quests_title")
	_tab_active.text = Locale.line(lang, "quests_active")
	_tab_done.text = Locale.line(lang, "quests_done")
	MenuTheme.apply_pill(_tab_active, _active_tab == "active", MenuTheme.GOLD)
	MenuTheme.apply_pill(_tab_done, _active_tab == "done", MenuTheme.GOLD)

	for c in _list_box.get_children():
		c.queue_free()

	var shown := 0
	# Campanha de Netheriel + Recompensas Repetíveis sections.
	var campaign: Array = []
	var repeatables: Array = []
	for nqid in QuestRules.open_npc_quest_order():
		var st := QuestRules.npc_quest_status(Game.my_npc_quests, nqid, Game.my_level, Game.my_materials)
		var show_in_tab := false
		if _active_tab == "active":
			show_in_tab = st == "active" or st == "ready_to_turn_in"
		else:
			show_in_tab = st == "completed"
		if not show_in_tab:
			continue
		if bool((QuestRules.NPC_CATALOG[nqid] as Dictionary).get("repeatable", false)):
			repeatables.append(nqid)
		else:
			campaign.append(nqid)
	if not campaign.is_empty():
		shown += campaign.size()
		var c_sec := Locale.line(lang, "quest_active_section")
		_list_box.add_child(_section_label(c_sec if not c_sec.is_empty() else "Campanha de Netheriel"))
		for nqid in campaign:
			_add_npc_quest_card(str(nqid))
	if not repeatables.is_empty():
		shown += repeatables.size()
		_list_box.add_child(_section_label("Recompensas Repetíveis"))
		for nqid in repeatables:
			_add_npc_quest_card(str(nqid))

	var legacy_count := 0
	for qid in QuestRules.ORDER:
		var claimed_l := QuestRules.is_claimed(Game.my_quests, qid)
		if _active_tab == "active" and claimed_l:
			continue
		if _active_tab == "done" and not claimed_l:
			continue
		legacy_count += 1
	if legacy_count > 0:
		shown += legacy_count
		_list_box.add_child(_section_label("Conquistas do Reino"))
	for qid in QuestRules.ORDER:
		var claimed := QuestRules.is_claimed(Game.my_quests, qid)
		if _active_tab == "active" and claimed:
			continue
		if _active_tab == "done" and not claimed:
			continue
		shown += 1
		var def: Dictionary = QuestRules.CATALOG[qid]
		var prog := QuestRules.progress_of(Game.my_quests, qid)
		var target := QuestRules.target_of(qid)
		var claimable := QuestRules.can_claim(Game.my_quests, qid)
		var pinned := Game.my_pinned_quests.has(qid)

		var card := PanelContainer.new()
		var border := Color(0.45, 0.92, 0.58, 0.9) if claimable else (MenuTheme.GOLD_DIM if pinned else MenuTheme.BORDER_SUBTLE)
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, border, 10, 1, 12, 8))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		var cat_key := "quests_cat_" + str(def["category"])
		info.add_child(MenuTheme.make_label(
			"[%s]  %s" % [Locale.line(lang, cat_key), Locale.line(lang, str(def["title_key"]))],
			13,
			MenuTheme.GOLD_BRIGHT if claimable else MenuTheme.TEXT_PRIMARY
		))
		info.add_child(MenuTheme.make_label(Locale.line(lang, str(def["desc_key"])), 11, MenuTheme.TEXT_MUTED))

		var bar_row := HBoxContainer.new()
		bar_row.add_theme_constant_override("separation", 8)
		bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var bar := ProgressBar.new()
		bar.max_value = float(target)
		bar.value = float(prog)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(180, 10)
		bar_row.add_child(bar)
		bar_row.add_child(MenuTheme.make_label("%d/%d" % [prog, target], 11, MenuTheme.TEXT_PRIMARY))

		var rw_parts: Array[String] = []
		if int(def["reward_gold"]) > 0:
			rw_parts.append("+%d Ouro" % int(def["reward_gold"]))
		if int(def["reward_shards"]) > 0:
			rw_parts.append("+%d ETH" % int(def["reward_shards"]))
		if int(def["reward_exp"]) > 0:
			rw_parts.append("+%d EXP" % int(def["reward_exp"]))
		bar_row.add_child(MenuTheme.make_label(" · ".join(rw_parts), 11, MenuTheme.GOLD))
		info.add_child(bar_row)
		row.add_child(info)

		var acts := VBoxContainer.new()
		acts.add_theme_constant_override("separation", 5)
		if not claimed:
			var pin_btn := Button.new()
			pin_btn.text = Locale.line(lang, "quests_unpin" if pinned else "quests_pin")
			pin_btn.custom_minimum_size = Vector2(90, 28)
			pin_btn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_pill(pin_btn, pinned, MenuTheme.GOLD)
			pin_btn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.toggle_pin_quest(qid)
			)
			acts.add_child(pin_btn)
		if claimable:
			var cl_btn := Button.new()
			cl_btn.text = Locale.line(lang, "quests_claim")
			cl_btn.custom_minimum_size = Vector2(90, 30)
			cl_btn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_cta(cl_btn, Color(0.32, 0.85, 0.50))
			cl_btn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.claim_quest(qid)
			)
			acts.add_child(cl_btn)
		elif claimed:
			acts.add_child(MenuTheme.make_label("✓ " + Locale.line(lang, "quests_claimed"), 11, Color(0.45, 0.90, 0.58)))
		row.add_child(acts)
		_list_box.add_child(card)

	if shown == 0:
		_list_box.add_child(MenuTheme.make_label(Locale.line(lang, "bag_empty"), 13, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER))


func _section_label(text: String) -> Label:
	var lbl := MenuTheme.make_label("—  %s  —" % text, 11, MenuTheme.GOLD_DIM)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return lbl


## One NPC quest card for the journal: giver, title, description, control tip,
## progress bar, class-resolved rewards, clickable Track focus, and abandon action.
func _add_npc_quest_card(nqid: String) -> void:
	var lang := Game.lang
	var def: Dictionary = QuestRules.NPC_CATALOG[nqid]
	var st := QuestRules.npc_quest_status(Game.my_npc_quests, nqid, Game.my_level, Game.my_materials)
	var prog := QuestRules.npc_quest_progress(Game.my_npc_quests, nqid, Game.my_materials)
	var target := int(def.get("target", 1))
	var ready := st == "ready_to_turn_in"
	var focused := Game.focused_npc_quest_id == nqid
	var card := PanelContainer.new()
	var border := MenuTheme.GOLD_BRIGHT if focused else (MenuTheme.GOLD if ready else Color(0.45, 0.78, 1.0, 0.55))
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, border, 10, 2 if focused else 1, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	var qtitle := QuestRules.quest_title(nqid, lang)
	var ready_tag := "  [? %s]" % Locale.line(lang, "quest_turnin_short") if ready else ""
	info.add_child(MenuTheme.make_label("%s%s" % [qtitle, ready_tag], 13, MenuTheme.GOLD_BRIGHT if (ready or focused) else MenuTheme.TEXT_PRIMARY))
	info.add_child(MenuTheme.make_label("De: %s" % QuestRules.giver_name(str(def.get("giver", ""))), 10, MenuTheme.TEXT_SUBTLE))
	var desc_lbl := MenuTheme.make_label(QuestRules.quest_desc(nqid, lang), 11, MenuTheme.TEXT_MUTED)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc_lbl)
	var qtip := QuestRules.quest_tip(nqid, lang)
	if not qtip.is_empty() and st == "active":
		var tip_fmt := Locale.line(lang, "quest_tip_prefix")
		var tip_lbl := MenuTheme.make_label((tip_fmt % qtip) if not tip_fmt.is_empty() else ("Dica: " + qtip), 10, Color(0.55, 0.88, 1.0))
		tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(tip_lbl)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	var bar := ProgressBar.new()
	bar.max_value = float(target)
	bar.value = float(prog)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(180, 10)
	bar_row.add_child(bar)
	var rw_parts: Array[String] = ["%d/%d" % [prog, target]]
	if int(def.get("reward_exp", 0)) > 0:
		rw_parts.append("+%d EXP" % int(def["reward_exp"]))
	if int(def.get("reward_gold", 0)) > 0:
		rw_parts.append("+%d Ouro" % int(def["reward_gold"]))
	if int(def.get("reward_shards", 0)) > 0:
		rw_parts.append("+%d ETH" % int(def["reward_shards"]))
	var reward_item := QuestRules.reward_gear_for_class(nqid, Game.my_class)
	if not reward_item.is_empty() and ItemRules.known_gear(reward_item):
		rw_parts.append(ItemRules.item_name(ItemRules.make_item(reward_item, str(def.get("reward_rarity", "uncommon")))))
	bar_row.add_child(MenuTheme.make_label("  ·  ".join(rw_parts), 11, MenuTheme.GOLD))
	info.add_child(bar_row)
	row.add_child(info)
	if st == "active" or st == "ready_to_turn_in":
		var acts := VBoxContainer.new()
		acts.add_theme_constant_override("separation", 5)
		var tr_btn := Button.new()
		var tr_lbl := Locale.line(lang, "quest_tracking" if focused else "quest_track")
		tr_btn.text = tr_lbl if not tr_lbl.is_empty() else ("Rastreando" if focused else "Rastrear")
		tr_btn.custom_minimum_size = Vector2(96, 28)
		tr_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_pill(tr_btn, focused, MenuTheme.GOLD)
		tr_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.set_focused_npc_quest("" if focused else nqid)
		)
		acts.add_child(tr_btn)
		if st == "active":
			var ab := Button.new()
			var ab_lbl := Locale.line(lang, "quest_abandon")
			ab.text = ab_lbl if not ab_lbl.is_empty() else "Abandonar"
			ab.custom_minimum_size = Vector2(96, 26)
			ab.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(ab, MenuTheme.DANGER, 6, 8, 4)
			ab.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.abandon_npc_quest(nqid)
			)
			acts.add_child(ab)
		row.add_child(acts)
	elif st == "completed":
		row.add_child(MenuTheme.make_label("✓ Concluída", 11, Color(0.45, 0.90, 0.58)))
	_list_box.add_child(card)
