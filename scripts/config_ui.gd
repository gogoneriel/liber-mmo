class_name ConfigUI
extends Control
## Persistent Config (Settings) modal saved to user://settings.cfg via SettingsStore.
## Tabs: Audio, Video, Language (5 languages live), and Controls + Keybinds.

signal closed
signal replay_intro_requested

var _open := false
var _active_tab := "audio"
var _title_lbl: Label
var _saved_lbl: Label
var _tab_buttons := {}
var _body_box: VBoxContainer
var _reset_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.settings_changed.is_connected(refresh):
		Game.settings_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if Game.settings_changed.is_connected(refresh):
		Game.settings_changed.disconnect(refresh)


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _saved_lbl != null:
		_saved_lbl.text = ""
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
	panel.custom_minimum_size = Vector2(660, 530)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 16))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Configurações", 20, MenuTheme.GOLD_BRIGHT)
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
	tabs.add_theme_constant_override("separation", 6)
	col.add_child(tabs)
	for tid in ["audio", "video", "capture", "lang", "controls"]:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_active_tab = tid
			refresh()
		)
		tabs.add_child(btn)
		_tab_buttons[tid] = btn

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_body_box)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(foot)

	_saved_lbl = MenuTheme.make_label("", 12, Color(0.45, 0.92, 0.58))
	_saved_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_saved_lbl)

	_reset_btn = Button.new()
	_reset_btn.custom_minimum_size = Vector2(160, 34)
	_reset_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_reset_btn)
	_reset_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		Game.reset_settings()
		_saved_lbl.text = Locale.line(Game.lang, "cfg_saved")
	)
	foot.add_child(_reset_btn)


func refresh() -> void:
	if _body_box == null:
		return
	var lang := Game.lang
	_title_lbl.text = "%s  [O]" % Locale.line(lang, "cfg_title")
	_reset_btn.text = Locale.line(lang, "cfg_reset_defaults")
	var tkeys := {
		"audio": "cfg_tab_audio",
		"video": "cfg_tab_video",
		"capture": "cfg_tab_capture",
		"lang": "cfg_tab_lang",
		"controls": "cfg_tab_controls",
	}
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		btn.text = Locale.line(lang, str(tkeys[tid]))
		MenuTheme.apply_pill(btn, str(tid) == _active_tab, MenuTheme.GOLD)

	for c in _body_box.get_children():
		c.queue_free()

	if _active_tab == "audio":
		_build_audio_tab()
	elif _active_tab == "video":
		_build_video_tab()
	elif _active_tab == "capture":
		_build_capture_tab()
	elif _active_tab == "lang":
		_build_lang_tab()
	else:
		_build_controls_tab()


func _build_audio_tab() -> void:
	var lang := Game.lang
	var s := Game.settings
	_add_slider(Locale.line(lang, "cfg_master"), float(s["master_volume"]), 0.0, 1.0, 0.05, func(v: float) -> void:
		_patch({"master_volume": v})
	, "%d%%")
	_add_slider(Locale.line(lang, "cfg_music"), float(s["music_volume"]), 0.0, 1.0, 0.05, func(v: float) -> void:
		_patch({"music_volume": v})
	, "%d%%")
	_add_slider(Locale.line(lang, "cfg_sfx"), float(s["sfx_volume"]), 0.0, 1.0, 0.05, func(v: float) -> void:
		_patch({"sfx_volume": v})
	, "%d%%")
	_add_toggle(Locale.line(lang, "cfg_mute"), bool(s["muted"]), func(on: bool) -> void:
		_patch({"muted": on})
	)
	_body_box.add_child(MenuTheme.make_label(Locale.line(lang, "cfg_voice"), 14, MenuTheme.GOLD))
	_add_slider(Locale.line(lang, "cfg_voice_volume"), float(s["voice_volume"]), 0.0, 2.0, 0.05, func(v: float) -> void:
		_patch({"voice_volume": v})
	, "%d%%")
	_add_slider(Locale.line(lang, "cfg_voice_sens"), float(s["voice_sensitivity"]), 0.25, 4.0, 0.05, func(v: float) -> void:
		_patch({"voice_sensitivity": v})
	, "%.2fx")
	var dev_card := PanelContainer.new()
	dev_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 10)
	var dev_lbl := MenuTheme.make_label(Locale.line(lang, "cfg_voice_input"), 13, MenuTheme.TEXT_PRIMARY)
	dev_lbl.custom_minimum_size = Vector2(210, 0)
	dev_row.add_child(dev_lbl)
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.focus_mode = Control.FOCUS_NONE
	var devices := AudioServer.get_input_device_list()
	var chosen := str(s.get("voice_input", ""))
	if chosen.is_empty():
		chosen = AudioServer.input_device
	for i in devices.size():
		picker.add_item(devices[i], i)
		if devices[i] == chosen:
			picker.select(i)
	picker.disabled = devices.is_empty()
	picker.item_selected.connect(func(idx: int) -> void:
		AudioDirector.play_ui("ui_click")
		_patch({"voice_input": devices[idx]})
	)
	dev_row.add_child(picker)
	dev_card.add_child(dev_row)
	_body_box.add_child(dev_card)

	_body_box.add_child(MenuTheme.make_label(Locale.line(lang, "intro_replay_section"), 14, MenuTheme.GOLD))
	var intro_card := PanelContainer.new()
	intro_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 10))
	var intro_row := HBoxContainer.new()
	intro_row.alignment = BoxContainer.ALIGNMENT_CENTER
	intro_row.add_theme_constant_override("separation", 12)
	var intro_desc := MenuTheme.make_label(Locale.line(lang, "intro_replay_desc"), 12, MenuTheme.TEXT_MUTED)
	intro_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_row.add_child(intro_desc)
	var replay_btn := Button.new()
	replay_btn.text = Locale.line(lang, "intro_replay_btn")
	replay_btn.custom_minimum_size = Vector2(180, 34)
	replay_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(replay_btn, MenuTheme.GOLD, 8, 12, 6)
	replay_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_panel()
		replay_intro_requested.emit()
	)
	intro_row.add_child(replay_btn)
	intro_card.add_child(intro_row)
	_body_box.add_child(intro_card)


func _build_video_tab() -> void:
	var lang := Game.lang
	var s := Game.settings
	_add_toggle(Locale.line(lang, "cfg_fullscreen"), bool(s["fullscreen"]), func(on: bool) -> void:
		_patch({"fullscreen": on})
	)
	_add_toggle(Locale.line(lang, "cfg_vsync"), bool(s["vsync"]), func(on: bool) -> void:
		_patch({"vsync": on})
	)
	_add_toggle(Locale.line(lang, "cfg_fxaa"), bool(s["fxaa"]), func(on: bool) -> void:
		_patch({"fxaa": on})
	)
	_add_toggle(Locale.line(lang, "cfg_show_perf"), bool(s["show_perf"]), func(on: bool) -> void:
		_patch({"show_perf": on})
	)
	var sq_card := PanelContainer.new()
	sq_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var lbl := MenuTheme.make_label(Locale.line(lang, "cfg_shadows"), 13, MenuTheme.TEXT_PRIMARY)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var qkeys := {"low": "cfg_shadow_low", "medium": "cfg_shadow_med", "high": "cfg_shadow_high"}
	for q in SettingsStore.SHADOW_QUALITIES:
		var qbtn := Button.new()
		qbtn.text = Locale.line(lang, str(qkeys[q]))
		qbtn.custom_minimum_size = Vector2(78, 30)
		qbtn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_pill(qbtn, str(s["shadow_quality"]) == q, MenuTheme.GOLD)
		qbtn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_patch({"shadow_quality": q})
		)
		row.add_child(qbtn)
	sq_card.add_child(row)
	_body_box.add_child(sq_card)


func _build_capture_tab() -> void:
	var lang := Game.lang
	var s := Game.settings
	_body_box.add_child(MenuTheme.make_label(Locale.line(lang, "cfg_capture_rec_section"), 14, MenuTheme.GOLD))

	var dur_choices: Array = []
	for sec in SettingsStore.RECORD_DURATIONS:
		dur_choices.append({"value": int(sec), "label": "%d min" % int(sec / 60)})
	_add_pill_row(Locale.line(lang, "cfg_record_duration"), dur_choices, int(s["record_max_sec"]), func(v: Variant) -> void:
		_patch({"record_max_sec": int(v)})
	)
	_add_toggle(Locale.line(lang, "cfg_show_capture"), bool(s["show_capture_buttons"]), func(on: bool) -> void:
		_patch({"show_capture_buttons": on})
	)
	_add_toggle(Locale.line(lang, "cfg_show_rec_indicator"), bool(s["show_rec_indicator"]), func(on: bool) -> void:
		_patch({"show_rec_indicator": on})
	)
	_add_toggle(Locale.line(lang, "cfg_hide_hud_capture"), bool(s["hide_hud_in_captures"]), func(on: bool) -> void:
		_patch({"hide_hud_in_captures": on})
	)
	_add_toggle(Locale.line(lang, "cfg_record_mic"), bool(s["record_mic"]), func(on: bool) -> void:
		_patch({"record_mic": on})
	)

	_body_box.add_child(MenuTheme.make_label(Locale.line(lang, "cfg_capture_cam_section"), 14, MenuTheme.GOLD))
	_add_toggle(Locale.line(lang, "cfg_webcam_enabled"), bool(s["webcam_enabled"]), func(on: bool) -> void:
		_patch({"webcam_enabled": on})
	)

	var cam_card := PanelContainer.new()
	cam_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 8)
	cam_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var cam_lbl := MenuTheme.make_label(Locale.line(lang, "cfg_webcam_device"), 13, MenuTheme.TEXT_PRIMARY)
	cam_lbl.custom_minimum_size = Vector2(150, 0)
	cam_row.add_child(cam_lbl)
	var cam_picker := OptionButton.new()
	cam_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_picker.focus_mode = Control.FOCUS_NONE
	var cam_names := _list_camera_names()
	var chosen_cam := str(s.get("webcam_device", ""))
	if cam_names.is_empty():
		cam_picker.add_item(Locale.line(lang, "cfg_webcam_none"), 0)
		cam_picker.disabled = true
	else:
		var sel := 0
		for i in cam_names.size():
			cam_picker.add_item(cam_names[i], i)
			if cam_names[i] == chosen_cam:
				sel = i
		cam_picker.select(sel)
		cam_picker.item_selected.connect(func(idx: int) -> void:
			AudioDirector.play_ui("ui_click")
			_patch({"webcam_device": cam_names[idx]})
		)
	cam_row.add_child(cam_picker)
	var refresh_btn := Button.new()
	refresh_btn.text = Locale.line(lang, "cfg_webcam_refresh")
	refresh_btn.custom_minimum_size = Vector2(88, 30)
	refresh_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_pill(refresh_btn, false, MenuTheme.GOLD)
	refresh_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		refresh()
	)
	cam_row.add_child(refresh_btn)
	cam_card.add_child(cam_row)
	_body_box.add_child(cam_card)

	var shape_choices := [
		{"value": "rect", "label": Locale.line(lang, "cfg_webcam_rect")},
		{"value": "circle", "label": Locale.line(lang, "cfg_webcam_circle")},
	]
	_add_pill_row(Locale.line(lang, "cfg_webcam_shape"), shape_choices, str(s["webcam_shape"]), func(v: Variant) -> void:
		_patch({"webcam_shape": str(v)})
	)

	var size_choices := [
		{"value": "small", "label": Locale.line(lang, "cfg_webcam_small")},
		{"value": "medium", "label": Locale.line(lang, "cfg_webcam_medium")},
		{"value": "large", "label": Locale.line(lang, "cfg_webcam_large")},
	]
	_add_pill_row(Locale.line(lang, "cfg_webcam_size"), size_choices, str(s["webcam_size"]), func(v: Variant) -> void:
		_patch({"webcam_size": str(v)})
	)

	_add_toggle(Locale.line(lang, "cfg_webcam_mirror"), bool(s["webcam_mirror"]), func(on: bool) -> void:
		_patch({"webcam_mirror": on})
	)


func _list_camera_names() -> PackedStringArray:
	var out := PackedStringArray()
	if DisplayServer.get_name() == "headless":
		return out
	CameraServer.monitoring_feeds = true
	for feed in CameraServer.feeds():
		if feed != null:
			out.append(feed.get_name())
	return out


func _add_pill_row(label_text: String, choices: Array, current: Variant, on_pick: Callable) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var lbl := MenuTheme.make_label(label_text, 13, MenuTheme.TEXT_PRIMARY)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	for choice in choices:
		var val: Variant = choice["value"]
		var btn := Button.new()
		btn.text = str(choice["label"])
		btn.custom_minimum_size = Vector2(72, 30)
		btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_pill(btn, val == current, MenuTheme.GOLD)
		btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			on_pick.call(val)
		)
		row.add_child(btn)
	card.add_child(row)
	_body_box.add_child(card)


func _build_lang_tab() -> void:
	var cur := Game.lang
	for code in Locale.CODES:
		var btn := Button.new()
		btn.text = "%s  (%s)" % [Locale.name(code), Locale.short_name(code)]
		btn.custom_minimum_size = Vector2(0, 40)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_pill(btn, code == cur, MenuTheme.GOLD)
		btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_patch({"lang": code})
		)
		_body_box.add_child(btn)


func _build_controls_tab() -> void:
	var lang := Game.lang
	var s := Game.settings
	_add_slider(Locale.line(lang, "cfg_cam_sens"), float(s["cam_sensitivity"]), 0.25, 2.5, 0.05, func(v: float) -> void:
		_patch({"cam_sensitivity": v})
	, "%.2fx")
	_add_toggle(Locale.line(lang, "cfg_invert_y"), bool(s["invert_y"]), func(on: bool) -> void:
		_patch({"invert_y": on})
	)
	_add_toggle(Locale.line(lang, "cfg_hud_hints"), bool(s["hud_hints"]), func(on: bool) -> void:
		_patch({"hud_hints": on})
	)

	var kb_card := PanelContainer.new()
	kb_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 10))
	var kbox := VBoxContainer.new()
	kbox.add_theme_constant_override("separation", 4)
	kbox.add_child(MenuTheme.make_label(Locale.line(lang, "cfg_keybinds_title"), 13, MenuTheme.GOLD))
	var lines := [
		"W A S D / Space  —  Move & Jump",
		"1 · 2 · 3 · 4 · 5 · 6  —  Attack & Class Skills",
		"8 · 9 · 0 · 7  —  Potion Belt Slots",
		"Tab / Shift+Tab  —  Target Enemy / Ally",
		"B · C · L · G · O  —  Bag · Hero · Quests · Guild · Settings",
		"ESC  —  Close Window -> Clear Target -> Game Menu",
		"/n <msg> · /g <msg>  —  Nation Chat · Guild Chat",
		"V (hold)  —  Voice · Z (hold)  —  Nation Radio in War",
		Locale.line(lang, "cfg_key_shot"),
		Locale.line(lang, "cfg_key_camera"),
		Locale.line(lang, "cfg_key_record"),
	]
	for line in lines:
		kbox.add_child(MenuTheme.make_label(str(line), 11, MenuTheme.TEXT_MUTED))
	kb_card.add_child(kbox)
	_body_box.add_child(kb_card)


func _add_slider(label_text: String, val: float, min_v: float, max_v: float, step_v: float, on_change: Callable, fmt: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var lbl := MenuTheme.make_label(label_text, 13, MenuTheme.TEXT_PRIMARY)
	lbl.custom_minimum_size = Vector2(210, 0)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var val_lbl := MenuTheme.make_label(_fmt_val(val, fmt), 12, MenuTheme.GOLD)
	val_lbl.custom_minimum_size = Vector2(56, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)

	slider.value_changed.connect(func(nv: float) -> void:
		val_lbl.text = _fmt_val(nv, fmt)
		on_change.call(nv)
	)
	card.add_child(row)
	_body_box.add_child(card)


func _fmt_val(v: float, fmt: String) -> String:
	if fmt == "%d%%":
		return "%d%%" % int(round(v * 100.0))
	return fmt % v


func _add_toggle(label_text: String, val: bool, on_change: Callable) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 8, 1, 12, 6))
	var chk := CheckButton.new()
	chk.text = label_text
	chk.button_pressed = val
	chk.focus_mode = Control.FOCUS_NONE
	chk.toggled.connect(func(on: bool) -> void:
		AudioDirector.play_ui("ui_click")
		on_change.call(on)
	)
	card.add_child(chk)
	_body_box.add_child(card)


func _patch(delta: Dictionary) -> void:
	Game.update_settings(delta, true)
	if _saved_lbl != null:
		_saved_lbl.text = Locale.line(Game.lang, "cfg_saved")
