class_name SocialUI
extends Control
## Friends and party modal. Hotkey F.
## Friends: any nation, mutual request, search, zone pills, whisper, party invite, block list.
## Party: mixed nations, up to six, leader promote/kick/disband, shared tower room reservation.

signal closed

const ONLINE_COL := Color(0.42, 0.92, 0.56, 1.0)
const DANGER_COL := Color(0.95, 0.45, 0.42, 1.0)

var _open := false
var _tab := "friends"
var _search_query := ""
var _blocked_expanded := false
var _confirm_disband := false
var _title_lbl: Label
var _feedback_lbl: Label
var _body_box: VBoxContainer
var _tab_friends: Button
var _tab_party: Button
var _add_edit: LineEdit
var _search_edit: LineEdit
var _invite_edit: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.social_changed.is_connected(refresh):
		Game.social_changed.connect(refresh)
	if not Game.social_feedback.is_connected(_on_feedback):
		Game.social_feedback.connect(_on_feedback)
	refresh()


func _exit_tree() -> void:
	if Game.social_changed.is_connected(refresh):
		Game.social_changed.disconnect(refresh)
	if Game.social_feedback.is_connected(_on_feedback):
		Game.social_feedback.disconnect(_on_feedback)


func _on_feedback(code: String) -> void:
	if _feedback_lbl == null:
		return
	var line := Locale.line(Game.lang, code)
	_feedback_lbl.text = line if not line.is_empty() else code


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	_confirm_disband = false
	_search_query = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	if _feedback_lbl != null:
		_feedback_lbl.text = ""
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_confirm_disband = false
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
	panel.custom_minimum_size = Vector2(760, 560)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 16))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)
	_title_lbl = MenuTheme.make_label("Social", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(34, 32)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_tab_friends = Button.new()
	_tab_friends.focus_mode = Control.FOCUS_NONE
	_tab_friends.custom_minimum_size = Vector2(156, 32)
	_tab_friends.pressed.connect(func() -> void:
		_tab = "friends"
		_confirm_disband = false
		refresh()
	)
	_tab_party = Button.new()
	_tab_party.focus_mode = Control.FOCUS_NONE
	_tab_party.custom_minimum_size = Vector2(156, 32)
	_tab_party.pressed.connect(func() -> void:
		_tab = "party"
		_confirm_disband = false
		refresh()
	)
	tabs.add_child(_tab_friends)
	tabs.add_child(_tab_party)
	col.add_child(tabs)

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
	_title_lbl.text = "%s  [F]" % Locale.line(lang, "social_title")
	var fr_in := Game.my_friend_incoming.size()
	var pt_in := Game.my_party_invites.size()
	var fr_label := Locale.line(lang, "social_tab_friends")
	var pt_label := Locale.line(lang, "social_tab_party")
	_tab_friends.text = "%s (%d)" % [fr_label, fr_in] if fr_in > 0 else fr_label
	_tab_party.text = "%s (%d)" % [pt_label, pt_in] if pt_in > 0 else pt_label
	MenuTheme.apply_pill(_tab_friends, _tab == "friends", MenuTheme.GOLD)
	MenuTheme.apply_pill(_tab_party, _tab == "party", MenuTheme.GOLD)

	var refocus_search := _search_edit != null and is_instance_valid(_search_edit) and _search_edit.has_focus()
	var search_caret := _search_edit.caret_column if refocus_search else 0

	for c in _body_box.get_children():
		c.queue_free()
	_search_edit = null

	if _tab == "party":
		_populate_party()
	else:
		_populate_friends()
		if refocus_search and _search_edit != null:
			_search_edit.grab_focus()
			_search_edit.caret_column = mini(search_caret, _search_edit.text.length())


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 14, 12))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_body_box.add_child(panel)
	return box


func _small_button(text: String, gold: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(84, 28)
	if gold:
		MenuTheme.apply_cta(btn, MenuTheme.GOLD)
	else:
		MenuTheme.apply_button(btn)
	return btn


func _populate_friends() -> void:
	var lang := Game.lang
	var add_box := _card()
	var online_count := 0
	for e in Game.my_friends:
		if typeof(e) == TYPE_DICTIONARY and bool((e as Dictionary).get("online", false)):
			online_count += 1
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 10)
	var count_lbl := MenuTheme.make_label(Locale.line(lang, "social_friends_count") % [Game.my_friends.size(), FriendRules.MAX_FRIENDS], 15, MenuTheme.GOLD_BRIGHT)
	count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(count_lbl)
	hdr_row.add_child(MenuTheme.make_label("● %d %s" % [online_count, Locale.line(lang, "social_online")], 12, ONLINE_COL))
	add_box.add_child(hdr_row)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_add_edit = LineEdit.new()
	_add_edit.placeholder_text = Locale.line(lang, "social_add_placeholder")
	_add_edit.max_length = 16
	_add_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_edit.custom_minimum_size = Vector2(0, 34)
	MenuTheme.apply_input(_add_edit)
	row.add_child(_add_edit)
	var add_btn := _small_button(Locale.line(lang, "social_add"), true)
	add_btn.custom_minimum_size = Vector2(120, 34)
	add_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		var typed := _add_edit.text
		_add_edit.text = ""
		Game.request_friend(typed)
	)
	row.add_child(add_btn)
	add_box.add_child(row)

	if not Game.my_friend_incoming.is_empty():
		_request_block(Locale.line(lang, "social_incoming"), Game.my_friend_incoming, true)
	if not Game.my_friend_outgoing.is_empty():
		_request_block(Locale.line(lang, "social_outgoing"), Game.my_friend_outgoing, false)

	var list := _card()
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 8)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = Locale.line(lang, "social_search_placeholder")
	_search_edit.text = _search_query
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(0, 30)
	MenuTheme.apply_input(_search_edit)
	_search_edit.text_changed.connect(func(val: String) -> void:
		_search_query = val
		refresh()
	)
	search_row.add_child(_search_edit)
	if not _search_query.is_empty():
		var clr := _small_button("✕", false)
		clr.custom_minimum_size = Vector2(32, 30)
		clr.pressed.connect(func() -> void:
			_search_query = ""
			refresh()
		)
		search_row.add_child(clr)
	list.add_child(search_row)

	var needle := _search_query.strip_edges().to_lower()
	var shown := 0
	for entry in Game.my_friends:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var friend_key := str(d.get("key", ""))
		var friend_name := str(d.get("name", "?"))
		if not needle.is_empty() and not friend_name.to_lower().contains(needle):
			continue
		shown += 1
		var line := _person_row(list, d)
		if FriendRules.is_wallet_origin(d):
			var badge := MenuTheme.make_label(Locale.line(lang, "social_wallet_badge"), 10, MenuTheme.GOLD)
			line.add_child(badge)
		var whisper := _small_button(Locale.line(lang, "social_whisper"), false)
		whisper.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.compose_whisper(friend_name)
			close_panel()
		)
		line.add_child(whisper)
		var call_btn := _small_button(Locale.line(lang, "voice_call"), true)
		call_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.start_direct_voice(friend_key)
		)
		line.add_child(call_btn)
		var invite := _small_button(Locale.line(lang, "social_invite"), true)
		invite.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.request_party_invite(friend_name)
		)
		line.add_child(invite)
		var remove := _small_button(Locale.line(lang, "social_remove"), false)
		if FriendRules.can_remove(d):
			remove.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.request_friend_remove(friend_key)
			)
		else:
			remove.disabled = true
			remove.tooltip_text = Locale.line(lang, "friend_wallet_managed")
		line.add_child(remove)
	if Game.my_friends.is_empty():
		list.add_child(MenuTheme.make_label(Locale.line(lang, "social_no_friends"), 12, MenuTheme.TEXT_MUTED))
	elif shown == 0:
		list.add_child(MenuTheme.make_label(Locale.line(lang, "social_no_matches"), 12, MenuTheme.TEXT_MUTED))

	# Collapsible Blocked list
	var blk_card := _card()
	var blk_hdr := HBoxContainer.new()
	blk_hdr.add_theme_constant_override("separation", 8)
	var arrow := "▾" if _blocked_expanded else "▸"
	var blk_toggle := Button.new()
	blk_toggle.focus_mode = Control.FOCUS_NONE
	blk_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	blk_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blk_toggle.custom_minimum_size = Vector2(0, 28)
	blk_toggle.text = "%s  %s (%d)" % [arrow, Locale.line(lang, "social_blocked_title"), Game.my_blocked.size()]
	MenuTheme.apply_button(blk_toggle)
	blk_toggle.pressed.connect(func() -> void:
		_blocked_expanded = not _blocked_expanded
		refresh()
	)
	blk_hdr.add_child(blk_toggle)
	blk_card.add_child(blk_hdr)
	if _blocked_expanded:
		if Game.my_blocked.is_empty():
			blk_card.add_child(MenuTheme.make_label(Locale.line(lang, "social_no_blocked"), 12, MenuTheme.TEXT_MUTED))
		else:
			for entry in Game.my_blocked:
				if typeof(entry) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = entry
				var bkey := str(d.get("key", ""))
				var line := _person_row(blk_card, d, false)
				var unblk := _small_button(Locale.line(lang, "menu_action_unblock"), false)
				unblk.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					Game.request_unblock(bkey)
				)
				line.add_child(unblk)


func _request_block(title: String, rows: Array, incoming: bool) -> void:
	var lang := Game.lang
	var box := _card()
	box.add_child(MenuTheme.make_label("%s (%d)" % [title, rows.size()], 14, MenuTheme.GOLD))
	for entry in rows:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var other_key := str(d.get("key", ""))
		var line := _person_row(box, d)
		if incoming:
			var acc := _small_button(Locale.line(lang, "social_accept"), true)
			acc.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.request_friend_accept(other_key)
			)
			line.add_child(acc)
			var dec := _small_button(Locale.line(lang, "social_decline"), false)
			dec.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.request_friend_decline(other_key)
			)
			line.add_child(dec)
		else:
			var cancel := _small_button(Locale.line(lang, "social_cancel"), false)
			cancel.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.request_friend_cancel(other_key)
			)
			line.add_child(cancel)


func _populate_party() -> void:
	var lang := Game.lang
	var box := _card()
	box.add_child(MenuTheme.make_label(Locale.line(lang, "party_chat_hint"), 11, MenuTheme.TEXT_MUTED))
	if not Game.my_party.is_empty():
		var voice_row := HBoxContainer.new()
		voice_row.add_theme_constant_override("separation", 8)
		var joined: bool = Game.voice_peer != null and Game.voice_peer.party_voice
		var join_voice := _small_button(
			Locale.line(lang, "voice_leave") if joined else Locale.line(lang, "voice_join_party"),
			true
		)
		join_voice.custom_minimum_size = Vector2(160, 32)
		join_voice.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			if joined:
				Game.leave_voice()
			else:
				Game.join_party_voice()
			refresh()
		)
		voice_row.add_child(join_voice)
		var mic := _small_button(
			Locale.line(lang, "voice_mic_on") if (joined and Game.voice_peer.open_mic) else Locale.line(lang, "voice_mic_off"),
			false
		)
		mic.disabled = not joined
		mic.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.toggle_voice_open_mic()
			refresh()
		)
		voice_row.add_child(mic)
		voice_row.add_child(MenuTheme.make_label(Locale.line(lang, "voice_ptt_hint"), 11, MenuTheme.TEXT_MUTED))
		box.add_child(voice_row)
	if not Game.my_party_invites.is_empty():
		box.add_child(MenuTheme.make_label("%s (%d)" % [Locale.line(lang, "social_incoming"), Game.my_party_invites.size()], 14, MenuTheme.GOLD))
		for entry in Game.my_party_invites:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = entry
			var party_id := str(d.get("party_id", ""))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var lbl := MenuTheme.make_label(str(d.get("from_name", "?")), 12, MenuTheme.TEXT_PRIMARY)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var acc := _small_button(Locale.line(lang, "social_accept"), true)
			acc.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.request_party_accept(party_id)
			)
			row.add_child(acc)
			var dec := _small_button(Locale.line(lang, "social_decline"), false)
			dec.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.request_party_decline(party_id)
			)
			row.add_child(dec)
			box.add_child(row)

	var members: Array = Game.my_party.get("members", []) if typeof(Game.my_party.get("members", [])) == TYPE_ARRAY else []
	if Game.my_party.is_empty():
		box.add_child(MenuTheme.make_label(Locale.line(lang, "party_none"), 13, MenuTheme.TEXT_PRIMARY))
	else:
		var leader_key := str(Game.my_party.get("leader_key", ""))
		var my_key := str(Game.my_party.get("my_key", ""))
		var am_leader := my_key == leader_key
		box.add_child(MenuTheme.make_label(Locale.line(lang, "party_members") % [members.size(), PartyRules.MAX_MEMBERS], 15, MenuTheme.GOLD_BRIGHT))
		for entry in members:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = entry
			var member_key := str(d.get("key", ""))
			var line := _person_row(box, d)
			if member_key == leader_key:
				line.add_child(MenuTheme.make_label("★ %s" % Locale.line(lang, "party_leader"), 11, MenuTheme.GOLD))
			elif am_leader:
				var promote := _small_button(Locale.line(lang, "party_promote"), true)
				promote.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_confirm")
					Game.request_party_promote(member_key)
				)
				line.add_child(promote)
				var kick := _small_button(Locale.line(lang, "party_kick"), false)
				kick.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					Game.request_party_kick(member_key)
				)
				line.add_child(kick)

		var footer := HBoxContainer.new()
		footer.add_theme_constant_override("separation", 8)
		var leave := _small_button(Locale.line(lang, "party_leave"), false)
		leave.custom_minimum_size = Vector2(150, 34)
		leave.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.request_party_leave()
		)
		footer.add_child(leave)
		if am_leader:
			var disband := _small_button(
				Locale.line(lang, "party_disband_confirm") if _confirm_disband else Locale.line(lang, "party_disband"),
				false
			)
			disband.custom_minimum_size = Vector2(170, 34)
			disband.add_theme_color_override("font_color", DANGER_COL)
			disband.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				if not _confirm_disband:
					_confirm_disband = true
					refresh()
					return
				_confirm_disband = false
				Game.request_party_disband()
			)
			footer.add_child(disband)
		box.add_child(footer)
		_tower_button(box, am_leader)

	if Game.my_party.is_empty() or str(Game.my_party.get("leader_key", "")) == str(Game.my_party.get("my_key", "")):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_invite_edit = LineEdit.new()
		_invite_edit.placeholder_text = Locale.line(lang, "party_invite_placeholder")
		_invite_edit.max_length = 16
		_invite_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_invite_edit.custom_minimum_size = Vector2(0, 34)
		MenuTheme.apply_input(_invite_edit)
		row.add_child(_invite_edit)
		var inv := _small_button(Locale.line(lang, "social_invite"), true)
		inv.custom_minimum_size = Vector2(120, 34)
		inv.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			var typed := _invite_edit.text
			_invite_edit.text = ""
			Game.request_party_invite(typed)
		)
		row.add_child(inv)
		box.add_child(row)


func _tower_button(box: VBoxContainer, is_leader: bool) -> void:
	var port := int(Game.my_party.get("room_port", 0))
	var on_room := Game.tower and Game.server_port == port
	if PartyRules.valid_port(port) and not on_room:
		var join := _small_button(Locale.line(Game.lang, "party_enter_room"), true)
		join.custom_minimum_size = Vector2(200, 36)
		join.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			close_panel()
			Game.follow_reserved_tower()
		)
		box.add_child(join)
		return
	if is_leader and not PartyRules.valid_port(port) and not Game.tower and Game.match_phase == "aguardando":
		var go := _small_button(Locale.line(Game.lang, "party_enter_tower"), true)
		go.custom_minimum_size = Vector2(200, 36)
		go.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.request_party_enter_tower()
		)
		box.add_child(go)
		var go_pvp := _small_button(Locale.line(Game.lang, "party_enter_tower_pvp"), true)
		go_pvp.custom_minimum_size = Vector2(200, 36)
		go_pvp.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.request_party_enter_tower(true)
		)
		box.add_child(go_pvp)


func _zone_label(zone: String, room: int) -> String:
	match zone:
		"castle":
			return Locale.line(Game.lang, "zone_castle")
		"war":
			return Locale.line(Game.lang, "zone_war")
		"tower":
			if room == PartyRules.room_number(PartyRules.PVP_PORT):
				return "%s · %s" % [Locale.line(Game.lang, "zone_tower"), Locale.line(Game.lang, "tower_badge_pvp")]
			if room > 0:
				return Locale.line(Game.lang, "zone_tower_room") % room
			return Locale.line(Game.lang, "zone_tower")
		_:
			return Locale.line(Game.lang, "social_online")


func _person_row(container: VBoxContainer, d: Dictionary, show_presence: bool = true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var ncol := Game.nation_color(str(d.get("nation", "aethor")))
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(8, 16)
	dot.color = ncol
	row.add_child(dot)
	var online := bool(d.get("online", false))
	var p_name := str(d.get("name", "?"))
	var cls := SkillData.display_name(str(d.get("class", "paladin")))
	var main_lbl := MenuTheme.make_label("%s · %s" % [p_name, cls], 12, MenuTheme.TEXT_PRIMARY if (online or not show_presence) else MenuTheme.TEXT_MUTED)
	main_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(main_lbl)
	if show_presence:
		var badge_txt := ("● %s" % _zone_label(str(d.get("zone", "")), int(d.get("room", 0)))) if online else ("○ %s" % Locale.line(Game.lang, "social_offline"))
		var badge := MenuTheme.make_label(badge_txt, 11, ONLINE_COL if online else MenuTheme.TEXT_MUTED)
		row.add_child(badge)
	container.add_child(row)
	return row
