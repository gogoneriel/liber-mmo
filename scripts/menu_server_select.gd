class_name MenuServerSelect
extends Control
## Focused Server Location selection stage shown after the opening Chronicle
## (first run) or when the player clicks Change Server on Character Select.
## Brazil (South America) is online; North America and Europe show Coming Soon.

signal region_confirmed(region_id: String, custom_host: String)
signal back_requested()

var _lang := "pt-BR"
var _selected_region := ServerRegionRules.DEFAULT_REGION_ID
var _allow_back := false

var _title_lbl: Label
var _sub_lbl: Label
var _region_cards := {}
var _custom_host_box: HBoxContainer
var _custom_host_lbl: Label
var _custom_host_edit: LineEdit
var _continue_btn: Button
var _back_btn: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	# Soft translucent veil over the live atmospheric stage so focus stays on the region card.
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.022, 0.028, 0.056, 0.62)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(
		Color(0.045, 0.058, 0.108, 0.94),
		Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.82),
		12,
		26,
		22
	))
	center.add_child(card)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)

	# Brand crest + title
	var brand_col := VBoxContainer.new()
	brand_col.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_col.add_theme_constant_override("separation", 6)
	col.add_child(brand_col)

	var logo := MenuTheme.make_logo(52)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	brand_col.add_child(logo)

	var hdr := MenuTheme.make_ornate_header("SERVER LOCATION", 18, MenuTheme.GOLD_BRIGHT)
	_title_lbl = hdr.get_node("HeaderLabel") as Label
	brand_col.add_child(hdr)

	_sub_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brand_col.add_child(_sub_lbl)

	# Region cards list
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	col.add_child(list)

	for entry in ServerRegionRules.regions():
		var rid := str(entry["id"])
		var online := bool(entry.get("online", false))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 68)
		btn.toggle_mode = true
		btn.disabled = not online
		btn.focus_mode = Control.FOCUS_NONE
		if online:
			btn.pressed.connect(_select_region.bind(rid, true))
		list.add_child(btn)

		var pad := MarginContainer.new()
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override("margin_left", 14)
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_top", 10)
		pad.add_theme_constant_override("margin_bottom", 10)
		btn.add_child(pad)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		pad.add_child(row)

		var code_pill := PanelContainer.new()
		code_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		code_pill.custom_minimum_size = Vector2(66, 36)
		code_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.11, 0.14, 0.22, 0.95) if online else Color(0.06, 0.07, 0.11, 0.8),
			MenuTheme.GOLD if online else Color(0.55, 0.60, 0.72, 0.22),
			8,
			1,
			8,
			4
		))
		var code_lbl := MenuTheme.make_label(
			str(entry.get("code_tag", rid.to_upper())),
			12,
			MenuTheme.GOLD_BRIGHT if online else MenuTheme.TEXT_SUBTLE,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		code_pill.add_child(code_lbl)
		row.add_child(code_pill)

		var txt_col := VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.add_theme_constant_override("separation", 2)
		var name_lbl := MenuTheme.make_label("", 15, MenuTheme.TEXT_PRIMARY if online else MenuTheme.TEXT_SUBTLE)
		var sub_lbl := MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED if online else MenuTheme.TEXT_SUBTLE)
		txt_col.add_child(name_lbl)
		txt_col.add_child(sub_lbl)
		row.add_child(txt_col)

		var status_pill := PanelContainer.new()
		status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var st_col := MenuTheme.SUCCESS if online else MenuTheme.TEXT_SUBTLE
		status_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(st_col.r * 0.16, st_col.g * 0.18, st_col.b * 0.16, 0.92),
			Color(st_col.r, st_col.g, st_col.b, 0.55 if online else 0.24),
			12,
			1,
			10,
			4
		))
		var badge_lbl := MenuTheme.make_label("", 11, st_col, HORIZONTAL_ALIGNMENT_CENTER)
		status_pill.add_child(badge_lbl)
		row.add_child(status_pill)

		_region_cards[rid] = {
			"btn": btn,
			"name_lbl": name_lbl,
			"sub_lbl": sub_lbl,
			"badge_lbl": badge_lbl,
			"online": online,
			"entry": entry,
		}

	# Dev-only custom host override (hidden in strict online builds)
	_custom_host_box = HBoxContainer.new()
	_custom_host_box.add_theme_constant_override("separation", 8)
	_custom_host_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_custom_host_box.visible = not Game.is_strict_online_build()
	_custom_host_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	_custom_host_box.add_child(_custom_host_lbl)
	_custom_host_edit = LineEdit.new()
	_custom_host_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_host_edit.custom_minimum_size = Vector2(0, 32)
	_custom_host_edit.placeholder_text = ServerRegionRules.DEFAULT_HOST
	MenuTheme.apply_input(_custom_host_edit)
	_custom_host_box.add_child(_custom_host_edit)
	col.add_child(_custom_host_box)

	# Action row
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	col.add_child(actions)

	_back_btn = Button.new()
	_back_btn.custom_minimum_size = Vector2(124, 44)
	_back_btn.focus_mode = Control.FOCUS_NONE
	_back_btn.add_theme_font_size_override("font_size", 13)
	MenuTheme.apply_button(_back_btn, MenuTheme.GOLD_DIM, 8, 14, 8)
	_back_btn.pressed.connect(_on_back_pressed)
	_back_btn.visible = false
	actions.add_child(_back_btn)

	_continue_btn = Button.new()
	_continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_continue_btn.custom_minimum_size = Vector2(240, 46)
	_continue_btn.focus_mode = Control.FOCUS_NONE
	_continue_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_continue_btn, MenuTheme.GOLD)
	_continue_btn.pressed.connect(_on_continue_pressed)
	actions.add_child(_continue_btn)

	var filigree := MenuTheme.FiligreeFrame.new()
	filigree.corner_size = 14.0
	card.add_child(filigree)

	_select_region(_selected_region, false)


func open(current_region: String, current_host: String, allow_back: bool) -> void:
	_selected_region = ServerRegionRules.sanitize_region_id(current_region)
	_allow_back = allow_back
	if _back_btn != null:
		_back_btn.visible = allow_back
	if _custom_host_edit != null:
		var region_host := ServerRegionRules.host_for_region(_selected_region)
		_custom_host_edit.text = current_host if (not current_host.is_empty() and current_host != region_host) else ""
	if _custom_host_box != null:
		_custom_host_box.visible = not Game.is_strict_online_build()
	_select_region(_selected_region, false)
	visible = true


func set_language(lang: String) -> void:
	_lang = lang
	if _title_lbl != null:
		_title_lbl.text = Locale.line(_lang, "server_select_title")
	if _sub_lbl != null:
		_sub_lbl.text = Locale.line(_lang, "server_select_sub")
	if _custom_host_lbl != null:
		_custom_host_lbl.text = Locale.line(_lang, "server_select_custom_host")
	if _continue_btn != null:
		_continue_btn.text = Locale.line(_lang, "server_select_continue")
	if _back_btn != null:
		_back_btn.text = Locale.line(_lang, "btn_back")
	for rid in _region_cards:
		var info: Dictionary = _region_cards[rid]
		var entry: Dictionary = info["entry"]
		(info["name_lbl"] as Label).text = Locale.line(_lang, str(entry["name_key"]))
		(info["sub_lbl"] as Label).text = Locale.line(_lang, str(entry["sub_key"]))
		var prefix := "● " if bool(info["online"]) else ""
		(info["badge_lbl"] as Label).text = prefix + Locale.line(_lang, str(entry["badge_key"]))


func _select_region(region_id: String, with_sound: bool) -> void:
	if not ServerRegionRules.is_online(region_id):
		return
	if with_sound:
		AudioDirector.play_ui("ui_click")
	_selected_region = region_id
	for rid in _region_cards:
		var info: Dictionary = _region_cards[rid]
		var btn := info["btn"] as Button
		var online := bool(info["online"])
		var is_sel := online and str(rid) == _selected_region
		btn.button_pressed = is_sel
		if online:
			var bg := Color(0.14, 0.13, 0.08, 0.96) if is_sel else Color(0.068, 0.082, 0.135, 0.92)
			var border := MenuTheme.GOLD if is_sel else Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.26)
			var st := MenuTheme.flat_box(bg, border, 10, 2 if is_sel else 1, 0, 0)
			var hover := MenuTheme.flat_box(Color(0.16, 0.15, 0.11, 0.96), MenuTheme.GOLD_BRIGHT, 10, 2, 0, 0)
			btn.add_theme_stylebox_override("normal", st)
			btn.add_theme_stylebox_override("pressed", st)
			btn.add_theme_stylebox_override("hover_pressed", hover)
			btn.add_theme_stylebox_override("hover", hover)
			btn.add_theme_stylebox_override("focus", hover)
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			(info["name_lbl"] as Label).add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT if is_sel else MenuTheme.TEXT_PRIMARY)
		else:
			var off := MenuTheme.flat_box(Color(0.048, 0.056, 0.092, 0.72), Color(0.55, 0.60, 0.72, 0.14), 10, 1, 0, 0)
			btn.add_theme_stylebox_override("normal", off)
			btn.add_theme_stylebox_override("disabled", off)
			btn.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _on_continue_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	var custom := ""
	if _custom_host_edit != null and not Game.is_strict_online_build():
		custom = _custom_host_edit.text.strip_edges()
	region_confirmed.emit(_selected_region, custom)


func _on_back_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	back_requested.emit()
