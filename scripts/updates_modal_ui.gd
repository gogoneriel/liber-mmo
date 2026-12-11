class_name UpdatesModalUI
extends ColorRect
## Dark Arcane Fantasy "Novidades & Atualizações" overlay modal for the main
## menu. Displays community patch notes (what we built together) and provides
## a 1-click "Verificar atualizações" button wired to the Launcher.

signal check_updates_requested
signal closed

var _title_lbl: Label
var _sub_lbl: Label
var _build_badge_lbl: Label
var _status_pill: PanelContainer
var _status_pill_lbl: Label
var _check_btn: Button
var _close_btn: Button
var _feedback_lbl: Label
var _cards_list: VBoxContainer
var _lang := "pt-BR"


func _ready() -> void:
	color = Color(0.015, 0.02, 0.038, 0.82)
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 540)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 16, 2, 22, 18))
	center.add_child(panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	panel.add_child(root_box)

	# Header row
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_child(hdr)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	_title_lbl = MenuTheme.make_label("", 22, MenuTheme.GOLD_BRIGHT)
	_sub_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED)
	title_col.add_child(_title_lbl)
	title_col.add_child(_sub_lbl)
	hdr.add_child(title_col)

	var build_pill := PanelContainer.new()
	build_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 8, 1, 10, 5))
	_build_badge_lbl = MenuTheme.make_label("Build %s" % Game.BUILD_ID, 12, MenuTheme.GOLD_BRIGHT)
	build_pill.add_child(_build_badge_lbl)
	hdr.add_child(build_pill)

	_status_pill = PanelContainer.new()
	_status_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.08, 0.22, 0.14, 0.9), MenuTheme.SUCCESS, 8, 1, 10, 5))
	_status_pill_lbl = MenuTheme.make_label("", 12, MenuTheme.SUCCESS)
	_status_pill.add_child(_status_pill_lbl)
	hdr.add_child(_status_pill)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(34, 34)
	_close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_close_btn, MenuTheme.TEXT_MUTED, 8, 6, 4)
	_close_btn.pressed.connect(close_modal)
	hdr.add_child(_close_btn)

	var div := ColorRect.new()
	div.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25)
	div.custom_minimum_size = Vector2(0, 1)
	root_box.add_child(div)

	# Action strip: Check updates button + live feedback
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_child(action_row)

	_check_btn = Button.new()
	_check_btn.custom_minimum_size = Vector2(215, 38)
	_check_btn.add_theme_font_size_override("font_size", 14)
	_check_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(_check_btn, MenuTheme.GOLD)
	_check_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		check_updates_requested.emit()
	)
	action_row.add_child(_check_btn)

	_feedback_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED)
	_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_row.add_child(_feedback_lbl)

	# Scrollable release cards
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(scroll)

	_cards_list = VBoxContainer.new()
	_cards_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_cards_list)

	set_language(_lang)


func open_modal() -> void:
	_feedback_lbl.text = ""
	set_language(Game.lang)
	visible = true


func close_modal() -> void:
	if not visible:
		return
	AudioDirector.play_ui("ui_click")
	visible = false
	closed.emit()


func set_feedback(text: String, is_warn: bool = false) -> void:
	if _feedback_lbl != null:
		_feedback_lbl.text = text
		_feedback_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT if is_warn else MenuTheme.TEXT_MUTED)


func set_language(lang: String) -> void:
	_lang = Locale.normalize(lang)
	if _title_lbl == null:
		return
	_title_lbl.text = Locale.line(_lang, "updates_modal_title")
	_sub_lbl.text = Locale.line(_lang, "updates_modal_sub")
	_build_badge_lbl.text = Locale.line(_lang, "updates_build_label") % Game.BUILD_ID
	_check_btn.text = Locale.line(_lang, "updates_check_btn")
	_close_btn.tooltip_text = Locale.line(_lang, "updates_close")
	var has_new := Game.remote_update_available or ChangelogData.is_newer_build(Game.BUILD_ID, Game.remote_build_id)
	if has_new and not Game.remote_build_id.is_empty():
		_status_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.24, 0.19, 0.06, 0.94), MenuTheme.GOLD, 8, 1, 10, 5))
		_status_pill_lbl.text = Locale.line(_lang, "updates_available") % Game.remote_build_id
		_status_pill_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT)
	else:
		_status_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.06, 0.20, 0.13, 0.92), MenuTheme.SUCCESS, 8, 1, 10, 5))
		_status_pill_lbl.text = Locale.line(_lang, "updates_up_to_date")
		_status_pill_lbl.add_theme_color_override("font_color", MenuTheme.SUCCESS)
	_rebuild_cards()


func _rebuild_cards() -> void:
	if _cards_list == null:
		return
	for child in _cards_list.get_children():
		child.queue_free()
	var releases := ChangelogData.merged_releases(Game.remote_releases, _lang)
	for raw in releases:
		var rel: Dictionary = raw
		var b := str(rel.get("build", ""))
		var is_current := b == Game.BUILD_ID
		var is_newer := ChangelogData.is_newer_build(Game.BUILD_ID, b)
		var card := PanelContainer.new()
		var border := MenuTheme.GOLD if (is_newer or is_current) else MenuTheme.BORDER_SUBTLE
		var bg := Color(0.105, 0.115, 0.165, 0.96) if is_newer else (Color(0.085, 0.098, 0.145, 0.94) if is_current else MenuTheme.PANEL_INNER)
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(bg, border, 12, 2 if is_newer else 1, 16, 12))

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		card.add_child(col)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(top)

		var b_pill := PanelContainer.new()
		b_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.14, 0.12, 0.06, 0.95), MenuTheme.GOLD_DIM, 6, 1, 8, 2))
		b_pill.add_child(MenuTheme.make_label(Locale.line(_lang, "updates_build_label") % b, 11, MenuTheme.GOLD_BRIGHT))
		top.add_child(b_pill)

		if is_newer:
			var n_pill := PanelContainer.new()
			n_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.28, 0.20, 0.04, 0.98), MenuTheme.GOLD, 6, 1, 8, 2))
			n_pill.add_child(MenuTheme.make_label(Locale.line(_lang, "updates_new_badge"), 10, MenuTheme.GOLD_BRIGHT))
			top.add_child(n_pill)
		elif is_current:
			var c_pill := PanelContainer.new()
			c_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.06, 0.22, 0.14, 0.95), MenuTheme.SUCCESS, 6, 1, 8, 2))
			c_pill.add_child(MenuTheme.make_label(Locale.line(_lang, "updates_current_badge"), 10, MenuTheme.SUCCESS))
			top.add_child(c_pill)

		var title_lbl := MenuTheme.make_label(str(rel.get("title", "")), 15, MenuTheme.TEXT_PRIMARY)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title_lbl)

		var date_str := str(rel.get("date", ""))
		if not date_str.is_empty():
			top.add_child(MenuTheme.make_label(date_str, 11, MenuTheme.TEXT_SUBTLE))

		var summary := str(rel.get("summary", ""))
		if not summary.is_empty():
			var sum_lbl := MenuTheme.make_label(summary, 12, MenuTheme.TEXT_MUTED)
			sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(sum_lbl)

		var highlights: Array = rel.get("highlights", []) as Array
		for bullet in highlights:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var dot := MenuTheme.make_label("◆", 10, MenuTheme.GOLD)
			dot.custom_minimum_size = Vector2(12, 0)
			row.add_child(dot)
			var b_lbl := MenuTheme.make_label(str(bullet), 12, MenuTheme.TEXT_PRIMARY)
			b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(b_lbl)
			col.add_child(row)

		_cards_list.add_child(card)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()
