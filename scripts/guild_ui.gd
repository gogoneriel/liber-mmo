class_name GuildUI
extends Control
## Single-Nation Guilda (Guild) modal:
## - No Guild: Create Guild (Name + [TAG] + 100 Ouro, locked to player's Nation)
##   and accept/decline pending Guild invites.
## - In Guild: Header with [TAG], Name, Nation crest, online/offline member
##   roster, Invite by player name, Officer promote/demote, Kick, Leave, Disband.

signal closed

var _open := false
var _disband_armed := false
var _title_lbl: Label
var _feedback_lbl: Label
var _body_box: VBoxContainer

var _create_name_edit: LineEdit
var _create_tag_edit: LineEdit
var _invite_edit: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.guild_changed.is_connected(refresh):
		Game.guild_changed.connect(refresh)
	if not Game.guild_feedback.is_connected(_on_feedback):
		Game.guild_feedback.connect(_on_feedback)
	refresh()


func _exit_tree() -> void:
	if Game.guild_changed.is_connected(refresh):
		Game.guild_changed.disconnect(refresh)
	if Game.guild_feedback.is_connected(_on_feedback):
		Game.guild_feedback.disconnect(_on_feedback)


func _on_feedback(msg: String) -> void:
	if _feedback_lbl != null:
		_feedback_lbl.text = msg


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	_disband_armed = false
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _feedback_lbl != null:
		_feedback_lbl.text = ""
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_disband_armed = false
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
	panel.custom_minimum_size = Vector2(660, 510)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 16))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Guilda", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(34, 32)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)

	_feedback_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD_BRIGHT)
	col.add_child(_feedback_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_body_box)


func refresh() -> void:
	if _body_box == null:
		return
	var lang := Game.lang
	_title_lbl.text = "%s  [G]" % Locale.line(lang, "guild_title")
	for c in _body_box.get_children():
		c.queue_free()
	if Game.my_guild.is_empty():
		_populate_no_guild()
	else:
		_populate_in_guild()


func _populate_no_guild() -> void:
	var lang := Game.lang
	var create_card := PanelContainer.new()
	create_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 14, 12))
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 8)
	create_card.add_child(cbox)

	cbox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_create_title"), 15, MenuTheme.GOLD_BRIGHT))
	var ncol := Game.nation_color(Game.my_faction)
	cbox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_nation_note") % Game.nation_name(Game.my_faction), 12, ncol.lerp(Color.WHITE, 0.35)))
	cbox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_fee_note"), 11, MenuTheme.TEXT_MUTED))

	var form := HBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	_create_name_edit = LineEdit.new()
	_create_name_edit.placeholder_text = Locale.line(lang, "guild_name_label")
	_create_name_edit.max_length = GuildRules.MAX_NAME_LEN
	_create_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_name_edit.custom_minimum_size = Vector2(0, 34)
	MenuTheme.apply_input(_create_name_edit)
	form.add_child(_create_name_edit)

	_create_tag_edit = LineEdit.new()
	_create_tag_edit.placeholder_text = Locale.line(lang, "guild_tag_label")
	_create_tag_edit.max_length = GuildRules.MAX_TAG_LEN
	_create_tag_edit.custom_minimum_size = Vector2(130, 34)
	MenuTheme.apply_input(_create_tag_edit)
	form.add_child(_create_tag_edit)
	cbox.add_child(form)

	var create_btn := Button.new()
	create_btn.text = Locale.line(lang, "guild_create_btn")
	create_btn.custom_minimum_size = Vector2(0, 36)
	create_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(create_btn, MenuTheme.GOLD)
	create_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		Game.request_guild_create(_create_name_edit.text, _create_tag_edit.text)
	)
	cbox.add_child(create_btn)
	_body_box.add_child(create_card)

	var inv_card := PanelContainer.new()
	inv_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 14, 12))
	var ibox := VBoxContainer.new()
	ibox.add_theme_constant_override("separation", 8)
	inv_card.add_child(ibox)
	ibox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_invites_title"), 14, MenuTheme.GOLD))
	if Game.my_guild_invites.is_empty():
		ibox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_no_invites"), 12, MenuTheme.TEXT_MUTED))
	else:
		for inv in Game.my_guild_invites:
			var d: Dictionary = inv
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			var lbl := MenuTheme.make_label("[%s] %s  (%s)" % [str(d.get("guild_tag", "")), str(d.get("guild_name", "")), str(d.get("from_name", ""))], 12, MenuTheme.TEXT_PRIMARY)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var gid := str(d.get("guild_id", ""))
			var acc := Button.new()
			acc.text = Locale.line(lang, "guild_accept")
			acc.custom_minimum_size = Vector2(82, 28)
			acc.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_cta(acc, Color(0.32, 0.85, 0.50))
			acc.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.request_guild_respond(gid, true)
			)
			row.add_child(acc)
			var dec := Button.new()
			dec.text = Locale.line(lang, "guild_decline")
			dec.custom_minimum_size = Vector2(82, 28)
			dec.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(dec)
			dec.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.request_guild_respond(gid, false)
			)
			row.add_child(dec)
			ibox.add_child(row)
	_body_box.add_child(inv_card)


func _populate_in_guild() -> void:
	var lang := Game.lang
	var g: Dictionary = Game.my_guild
	var members: Dictionary = g.get("members", {})
	var my_key := str(g.get("my_key", ""))
	var my_role := str((members.get(my_key, {}) as Dictionary).get("role", "member"))
	var nation := str(g.get("nation", "aethor"))
	var ncol := Game.nation_color(nation)

	var head_card := PanelContainer.new()
	head_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, ncol, 10, 1, 14, 10))
	var hbox := VBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	head_card.add_child(hbox)
	hbox.add_child(MenuTheme.make_label("[%s]  %s" % [str(g.get("tag", "")), str(g.get("name", ""))], 17, MenuTheme.GOLD_BRIGHT))
	hbox.add_child(MenuTheme.make_label(
		"%s  ·  %s" % [
			Locale.line(lang, "guild_nation_note") % Game.nation_name(nation),
			Locale.line(lang, "guild_members_title") % [members.size(), GuildRules.MAX_MEMBERS],
		],
		12,
		ncol.lerp(Color.WHITE, 0.4)
	))
	hbox.add_child(MenuTheme.make_label(Locale.line(lang, "guild_chat_hint"), 11, MenuTheme.TEXT_MUTED))
	_body_box.add_child(head_card)

	_add_motd_and_treasury(g, my_role)

	if my_role == "leader" or my_role == "officer":
		var inv_row := HBoxContainer.new()
		inv_row.add_theme_constant_override("separation", 8)
		_invite_edit = LineEdit.new()
		_invite_edit.placeholder_text = Locale.line(lang, "guild_invite_placeholder")
		_invite_edit.max_length = 16
		_invite_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_invite_edit.custom_minimum_size = Vector2(0, 34)
		MenuTheme.apply_input(_invite_edit)
		inv_row.add_child(_invite_edit)

		var inv_btn := Button.new()
		inv_btn.text = Locale.line(lang, "guild_invite_btn")
		inv_btn.custom_minimum_size = Vector2(110, 34)
		inv_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(inv_btn, MenuTheme.GOLD)
		inv_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			if not _invite_edit.text.strip_edges().is_empty():
				Game.request_guild_invite(_invite_edit.text)
				_invite_edit.text = ""
		)
		inv_row.add_child(inv_btn)
		_body_box.add_child(inv_row)

	for mk in members.keys():
		var m: Dictionary = members[mk]
		var mrole := str(m.get("role", "member"))
		var online := bool(m.get("online", false))
		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 10, 6))
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		row_card.add_child(r)

		var dot := MenuTheme.make_label("●", 12, Color(0.35, 0.92, 0.52) if online else MenuTheme.TEXT_MUTED)
		r.add_child(dot)

		var info := MenuTheme.make_label(
			"%s  ·  %s  ·  %s" % [
				str(m.get("name", "Hero")),
				SkillData.display_name(str(m.get("class", "paladin"))),
				Locale.line(lang, "guild_role_" + mrole),
			],
			12,
			MenuTheme.TEXT_PRIMARY if online else MenuTheme.TEXT_MUTED
		)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(info)

		var target_key := str(mk)
		if target_key != my_key:
			if my_role == "leader":
				var role_btn := Button.new()
				var promote := mrole == "member"
				role_btn.text = Locale.line(lang, "guild_promote" if promote else "guild_demote")
				role_btn.custom_minimum_size = Vector2(74, 26)
				role_btn.focus_mode = Control.FOCUS_NONE
				MenuTheme.apply_button(role_btn)
				role_btn.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					Game.request_guild_set_role(target_key, "officer" if promote else "member")
				)
				r.add_child(role_btn)
			if my_role == "leader" or (my_role == "officer" and mrole == "member"):
				var kick_btn := Button.new()
				kick_btn.text = Locale.line(lang, "guild_kick")
				kick_btn.custom_minimum_size = Vector2(74, 26)
				kick_btn.focus_mode = Control.FOCUS_NONE
				MenuTheme.apply_button(kick_btn, MenuTheme.DANGER, 7, 8, 4)
				kick_btn.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					Game.request_guild_kick(target_key)
				)
				r.add_child(kick_btn)
		_body_box.add_child(row_card)

	_add_leaderboard(g)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	foot.alignment = BoxContainer.ALIGNMENT_END
	var leave_btn := Button.new()
	leave_btn.text = Locale.line(lang, "guild_leave")
	leave_btn.custom_minimum_size = Vector2(130, 34)
	leave_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(leave_btn)
	leave_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		Game.request_guild_leave()
	)
	foot.add_child(leave_btn)

	if my_role == "leader":
		var dis_btn := Button.new()
		dis_btn.text = Locale.line(lang, "guild_disband_confirm" if _disband_armed else "guild_disband")
		dis_btn.custom_minimum_size = Vector2(150, 34)
		dis_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(dis_btn, MenuTheme.DANGER, 8, 12, 6)
		dis_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			if not _disband_armed:
				_disband_armed = true
				refresh()
				return
			_disband_armed = false
			Game.request_guild_disband()
		)
		foot.add_child(dis_btn)
	_body_box.add_child(foot)


func _add_motd_and_treasury(g: Dictionary, my_role: String) -> void:
	var motd := str(g.get("motd", ""))
	var motd_card := PanelContainer.new()
	motd_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 14, 10))
	var mbox := VBoxContainer.new()
	mbox.add_theme_constant_override("separation", 6)
	motd_card.add_child(mbox)
	mbox.add_child(MenuTheme.make_label("MENSAGEM DO DIA", 11, MenuTheme.GOLD))
	var motd_lbl := MenuTheme.make_label(motd if not motd.is_empty() else "(sem mensagem)", 12, MenuTheme.TEXT_PRIMARY if not motd.is_empty() else MenuTheme.TEXT_MUTED)
	motd_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mbox.add_child(motd_lbl)
	if my_role == "leader" or my_role == "officer":
		var edit_row := HBoxContainer.new()
		edit_row.add_theme_constant_override("separation", 8)
		var motd_edit := LineEdit.new()
		motd_edit.placeholder_text = "Nova mensagem do dia"
		motd_edit.max_length = GuildRules.MAX_MOTD_LEN
		motd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		motd_edit.custom_minimum_size = Vector2(0, 30)
		MenuTheme.apply_input(motd_edit)
		edit_row.add_child(motd_edit)
		var save_btn := Button.new()
		save_btn.text = "Salvar"
		save_btn.custom_minimum_size = Vector2(80, 30)
		save_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(save_btn)
		save_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.request_guild_motd(motd_edit.text)
		)
		edit_row.add_child(save_btn)
		mbox.add_child(edit_row)
	_body_box.add_child(motd_card)

	var tr_card := PanelContainer.new()
	tr_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 14, 10))
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 6)
	tr_card.add_child(tbox)
	tbox.add_child(MenuTheme.make_label("TESOURO DA GUILDA: %d Ouro" % int(g.get("treasury", 0)), 13, MenuTheme.GOLD_BRIGHT))
	var amt_row := HBoxContainer.new()
	amt_row.add_theme_constant_override("separation", 8)
	var amt_edit := LineEdit.new()
	amt_edit.placeholder_text = "Quantidade de Ouro"
	amt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	amt_edit.custom_minimum_size = Vector2(0, 30)
	MenuTheme.apply_input(amt_edit)
	amt_row.add_child(amt_edit)
	var dep_btn := Button.new()
	dep_btn.text = "Depositar"
	dep_btn.custom_minimum_size = Vector2(92, 30)
	dep_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(dep_btn, MenuTheme.GOLD)
	dep_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		var n := int(amt_edit.text.strip_edges())
		if n > 0:
			Game.request_guild_treasury(n, true)
	)
	amt_row.add_child(dep_btn)
	if my_role == "leader":
		var wd_btn := Button.new()
		wd_btn.text = "Retirar"
		wd_btn.custom_minimum_size = Vector2(80, 30)
		wd_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(wd_btn)
		wd_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			var n := int(amt_edit.text.strip_edges())
			if n > 0:
				Game.request_guild_treasury(n, false)
		)
		amt_row.add_child(wd_btn)
	tbox.add_child(amt_row)
	var log: Array = g.get("treasury_log", [])
	for i in range(log.size() - 1, maxi(-1, log.size() - 6), -1):
		var e: Dictionary = log[i]
		var delta := int(e.get("delta", 0))
		tbox.add_child(MenuTheme.make_label("%s  %s%d Ouro" % [str(e.get("who", "?")), "+" if delta > 0 else "", delta], 11, Color(0.5, 0.9, 0.6) if delta > 0 else Color(1.0, 0.6, 0.5)))
	_body_box.add_child(tr_card)


func _add_leaderboard(g: Dictionary) -> void:
	var rows: Array = g.get("leaderboard", [])
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 14, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	box.add_child(MenuTheme.make_label("RANKING DE GUILDAS (Guerra e Torre)", 13, MenuTheme.GOLD))
	if rows.is_empty():
		box.add_child(MenuTheme.make_label("Nenhuma guilda no ranking ainda.", 11, MenuTheme.TEXT_MUTED))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var mine := str(r.get("id", "")) == str(g.get("id", ""))
		box.add_child(MenuTheme.make_label(
			"%d. [%s] %s  ·  Abates na Guerra: %d  ·  Andar da Torre: %d" % [i + 1, str(r.get("tag", "")), str(r.get("name", "")), int(r.get("war_kills", 0)), int(r.get("tower_floor", 0))],
			11,
			MenuTheme.GOLD_BRIGHT if mine else MenuTheme.TEXT_PRIMARY
		))
	_body_box.add_child(card)
