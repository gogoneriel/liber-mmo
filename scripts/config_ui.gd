class_name ConfigUI
extends Control
## Persistent Config (Settings) modal saved to user://settings.cfg via SettingsStore.
## Tabs: Audio, Video, Language (5 languages live), and Controls + Keybinds.

signal closed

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
	panel.custom_minimum_size = Vector2(620, 490)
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
	for tid in ["audio", "video", "lang", "controls"]:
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
	_add_slider(Locale.line(lang, "cfg_voice_volume"), float(s["voice_volume"]), 0.0, 1.5, 0.05, func(v: float) -> void:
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
	]
	for line in lines:
		kbox.add_child(MenuTheme.make_label(line, 11, MenuTheme.TEXT_MUTED))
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
