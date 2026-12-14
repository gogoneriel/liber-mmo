class_name EscMenuUI
extends Control
## Layered ESC Pause Menu: Resume, Settings, Back to Main Menu, and Exit Game.
## Instant leave in peacetime Praça / preview; asks confirmation during active
## War combat, active Duels, or Infinity Tower runs.

signal closed
signal open_config_requested
signal open_bug_report_requested

var _open := false
var _pending_action := "" # "" | "menu" | "exit"

var _backdrop: ColorRect
var _panel: PanelContainer
var _title_lbl: Label
var _main_box: VBoxContainer
var _btn_resume: Button
var _btn_config: Button
var _btn_bug_report: Button
var _btn_menu: Button
var _btn_exit: Button

var _confirm_box: VBoxContainer
var _confirm_lbl: Label
var _btn_confirm_yes: Button
var _btn_confirm_cancel: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	refresh()


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	_pending_action = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_pending_action = ""
	visible = false
	closed.emit()


func refresh() -> void:
	if _title_lbl == null:
		return
	var lang := Game.lang
	_title_lbl.text = Locale.line(lang, "esc_title")
	_btn_resume.text = Locale.line(lang, "esc_resume")
	_btn_config.text = Locale.line(lang, "esc_config")
	if _btn_bug_report != null:
		_btn_bug_report.text = Locale.line(lang, "esc_report_bug")
	_btn_menu.text = Locale.line(lang, "esc_main_menu")
	_btn_exit.text = Locale.line(lang, "esc_exit")
	_btn_confirm_yes.text = Locale.line(lang, "esc_confirm_yes")
	_btn_confirm_cancel.text = Locale.line(lang, "esc_confirm_cancel")
	var confirming := not _pending_action.is_empty()
	_main_box.visible = not confirming
	_confirm_box.visible = confirming
	if confirming:
		_confirm_lbl.text = Locale.line(lang, "esc_confirm_menu" if _pending_action == "menu" else "esc_confirm_exit")


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.045, 0.72)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(360, 0)
	_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 24, 20))
	center.add_child(_panel)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 14)
	_panel.add_child(root_col)

	_title_lbl = MenuTheme.make_label("Menu do Jogo", 20, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	root_col.add_child(_title_lbl)

	var sep := ColorRect.new()
	sep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.30)
	sep.custom_minimum_size = Vector2(0, 1)
	root_col.add_child(sep)

	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 10)
	root_col.add_child(_main_box)

	_btn_resume = _make_btn(true)
	_btn_resume.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_panel()
	)
	_main_box.add_child(_btn_resume)

	_btn_config = _make_btn(false)
	_btn_config.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_panel()
		open_config_requested.emit()
	)
	_main_box.add_child(_btn_config)

	_btn_bug_report = _make_btn(false)
	_btn_bug_report.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_panel()
		open_bug_report_requested.emit()
	)
	_main_box.add_child(_btn_bug_report)

	_btn_menu = _make_btn(false)
	_btn_menu.pressed.connect(_on_menu_pressed)
	_main_box.add_child(_btn_menu)

	_btn_exit = _make_btn(false, true)
	_btn_exit.pressed.connect(_on_exit_pressed)
	_main_box.add_child(_btn_exit)

	_confirm_box = VBoxContainer.new()
	_confirm_box.add_theme_constant_override("separation", 12)
	_confirm_box.visible = false
	root_col.add_child(_confirm_box)

	_confirm_lbl = MenuTheme.make_label("", 14, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_box.add_child(_confirm_lbl)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_box.add_child(crow)

	_btn_confirm_yes = Button.new()
	_btn_confirm_yes.custom_minimum_size = Vector2(130, 38)
	_btn_confirm_yes.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_btn_confirm_yes, MenuTheme.DANGER, 8, 12, 6)
	_btn_confirm_yes.pressed.connect(_execute_pending_action)
	crow.add_child(_btn_confirm_yes)

	_btn_confirm_cancel = Button.new()
	_btn_confirm_cancel.custom_minimum_size = Vector2(120, 38)
	_btn_confirm_cancel.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_btn_confirm_cancel)
	_btn_confirm_cancel.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_pending_action = ""
		refresh()
	)
	crow.add_child(_btn_confirm_cancel)


func _make_btn(primary: bool, danger: bool = false) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 42)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 14)
	btn.focus_mode = Control.FOCUS_NONE
	if primary:
		MenuTheme.apply_cta(btn, MenuTheme.GOLD)
	elif danger:
		MenuTheme.apply_button(btn, MenuTheme.DANGER, 8, 12, 7)
	else:
		MenuTheme.apply_button(btn, MenuTheme.GOLD, 8, 12, 7)
	return btn


func _on_menu_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if Game.is_in_active_activity():
		_pending_action = "menu"
		refresh()
		return
	_pending_action = "menu"
	_execute_pending_action()


func _on_exit_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if Game.is_in_active_activity():
		_pending_action = "exit"
		refresh()
		return
	_pending_action = "exit"
	_execute_pending_action()


func _execute_pending_action() -> void:
	var act := _pending_action
	_pending_action = ""
	_open = false
	visible = false
	if act == "menu":
		Game.leave_to_menu()
	elif act == "exit":
		if Game.preview:
			Game._save_active_to_local_roster()
		Game.close_peer()
		get_tree().quit()
