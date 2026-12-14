class_name BugReportUI
extends Control
## Early-stage in-game Bug Report modal (accessible from HUD, ESC Menu, and
## Character Select). Displays the auto-attached character snapshot and sends
## the report over ENet so it lands directly in the GM Panel triage queue.

signal closed

var _open := false
var _submitting := false
var _host_override := ""
var _selected_cat := "level_progress"

var _title_lbl: Label
var _snap_lbl: Label
var _cat_buttons := {}
var _title_edit: LineEdit
var _body_edit: TextEdit
var _status_lbl: Label
var _submit_btn: Button
var _close_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.bug_report_result.is_connected(_on_bug_report_result):
		Game.bug_report_result.connect(_on_bug_report_result)
	refresh()


func _exit_tree() -> void:
	if Game.bug_report_result.is_connected(_on_bug_report_result):
		Game.bug_report_result.disconnect(_on_bug_report_result)


func is_open() -> bool:
	return _open


func open_panel(host_override: String = "") -> void:
	_open = true
	_submitting = false
	_host_override = host_override.strip_edges()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _status_lbl != null:
		_status_lbl.text = ""
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_submitting = false
	visible = false
	closed.emit()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.045, 0.74)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 480)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 22, 18))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Reportar Bug", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(34, 32)
	_close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_close_btn)
	_close_btn.pressed.connect(close_panel)
	hdr.add_child(_close_btn)

	# Auto-attached snapshot preview card
	var snap_card := PanelContainer.new()
	snap_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 12, 8))
	col.add_child(snap_card)
	_snap_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED)
	_snap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	snap_card.add_child(_snap_lbl)

	# Category pills
	var cat_row := HBoxContainer.new()
	cat_row.add_theme_constant_override("separation", 6)
	col.add_child(cat_row)
	for cat in BugReportRules.CATEGORIES:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 30)
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_selected_cat = cat
			_refresh_category_pills()
		)
		cat_row.add_child(b)
		_cat_buttons[cat] = b

	_title_edit = LineEdit.new()
	_title_edit.max_length = BugReportRules.MAX_TITLE_LEN
	_title_edit.custom_minimum_size = Vector2(0, 36)
	MenuTheme.apply_input(_title_edit)
	col.add_child(_title_edit)

	_body_edit = TextEdit.new()
	_body_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_edit.custom_minimum_size = Vector2(0, 150)
	_body_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body_edit.add_theme_stylebox_override("normal", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 8, 1, 10, 8))
	_body_edit.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	col.add_child(_body_edit)

	_status_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status_lbl)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	footer.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(footer)

	_submit_btn = Button.new()
	_submit_btn.custom_minimum_size = Vector2(180, 38)
	_submit_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(_submit_btn, MenuTheme.GOLD)
	_submit_btn.pressed.connect(_on_submit_pressed)
	footer.add_child(_submit_btn)


func _refresh_category_pills() -> void:
	var lang := Game.lang
	for cat in _cat_buttons.keys():
		var b := _cat_buttons[cat] as Button
		b.text = Locale.line(lang, "bug_cat_" + str(cat))
		MenuTheme.apply_pill(b, str(cat) == _selected_cat, MenuTheme.GOLD)


func refresh() -> void:
	if _title_lbl == null:
		return
	var lang := Game.lang
	_title_lbl.text = Locale.line(lang, "bug_title")
	_title_edit.placeholder_text = Locale.line(lang, "bug_title_ph")
	_body_edit.placeholder_text = Locale.line(lang, "bug_body_ph")
	_submit_btn.text = Locale.line(lang, "bug_sending" if _submitting else "bug_submit")
	_submit_btn.disabled = _submitting
	_refresh_category_pills()

	var cname := Game.my_name if not Game.my_name.is_empty() else "-"
	var cls := SkillData.display_name(Game.my_class)
	var nat := Game.nation_name(Game.my_faction)
	var lv := maxi(1, Game.my_level)
	var xp := maxi(0, Game.my_exp)
	var bag_n := Game.my_inventory.size()
	var sp_n := Game.eth_spares.size() + (1 if EthRelicRules.has_relic(Game.eth_equipped) else 0)
	var zname := str(ZoneRules.zone_spec(Game.my_zone_id).get("name", Game.my_zone_id))
	_snap_lbl.text = Locale.line(lang, "bug_snap_preview") % [
		cname, cls, nat, lv, xp, Game.gold, Game.eth_shards, Game.safeguards, bag_n, sp_n, zname, Game.BUILD_ID
	]


func _on_submit_pressed() -> void:
	if _submitting:
		return
	var body := _body_edit.text.strip_edges()
	var title := _title_edit.text.strip_edges()
	if body.length() < BugReportRules.MIN_BODY_LEN:
		_status_lbl.add_theme_color_override("font_color", MenuTheme.DANGER)
		_status_lbl.text = Locale.line(Game.lang, "bug_err_short")
		return
	_submitting = true
	_status_lbl.add_theme_color_override("font_color", MenuTheme.GOLD)
	_status_lbl.text = Locale.line(Game.lang, "bug_sending")
	refresh()
	AudioDirector.play_ui("ui_click")
	var host := _host_override if not _host_override.is_empty() else Game.DEFAULT_SERVER_HOST
	Game.request_submit_bug_report(host, _selected_cat, title, body)


func _on_bug_report_result(ok: bool, ticket_id: String, err_code: String) -> void:
	if not _open:
		return
	_submitting = false
	var lang := Game.lang
	if ok:
		_title_edit.text = ""
		_body_edit.text = ""
		_status_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
		_status_lbl.text = Locale.line(lang, "bug_ok") % ticket_id
		AudioDirector.play_ui("ui_confirm")
	else:
		_status_lbl.add_theme_color_override("font_color", MenuTheme.DANGER)
		if err_code == "bug_rate_limited":
			_status_lbl.text = Locale.line(lang, "bug_err_rate")
		elif err_code == "bug_body_too_short":
			_status_lbl.text = Locale.line(lang, "bug_err_short")
		else:
			_status_lbl.text = Locale.line(lang, "bug_err_offline")
	refresh()
