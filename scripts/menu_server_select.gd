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

	var game_title := MenuTheme.make_label("Dungeons and Wars", 22, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	var display_font := IntroLoreData.resolve_display_font()
	if display_font != null:
		game_title.add_theme_font_override("font", display_font)
	brand_col.add_child(game_title)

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

		var flag := RegionFlag.new()
		flag.region_id = rid
		flag.custom_minimum_size = Vector2(48, 32)
		flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(flag)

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


func open(current_region: String, _current_host: String, allow_back: bool) -> void:
	_selected_region = ServerRegionRules.sanitize_region_id(current_region)
	_allow_back = allow_back
	if _back_btn != null:
		_back_btn.visible = allow_back
	_select_region(_selected_region, false)
	visible = true


func set_language(lang: String) -> void:
	_lang = lang
	if _title_lbl != null:
		_title_lbl.text = Locale.line(_lang, "server_select_title")
	if _sub_lbl != null:
		_sub_lbl.text = Locale.line(_lang, "server_select_sub")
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
	region_confirmed.emit(_selected_region, "")


func _on_back_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	back_requested.emit()


class RegionFlag extends Control:
	## Painted flag for a server region. Brazil, the United States, and Europe.
	var region_id := "br"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		match region_id:
			"na":
				_draw_usa(rect)
			"eu":
				_draw_europe(rect)
			_:
				_draw_brazil(rect)
		draw_rect(rect, Color(0.02, 0.03, 0.05, 0.85), false, 1.0)

	func _draw_brazil(rect: Rect2) -> void:
		draw_rect(rect, Color(0.0, 0.55, 0.24))
		var mid := rect.size * 0.5
		var diamond := PackedVector2Array([
			Vector2(mid.x, rect.size.y * 0.14),
			Vector2(rect.size.x * 0.9, mid.y),
			Vector2(mid.x, rect.size.y * 0.86),
			Vector2(rect.size.x * 0.1, mid.y),
		])
		draw_colored_polygon(diamond, Color(1.0, 0.84, 0.08))
		draw_circle(mid, min(rect.size.x, rect.size.y) * 0.18, Color(0.04, 0.16, 0.52))

	func _draw_usa(rect: Rect2) -> void:
		var stripes := 13
		var stripe_h := rect.size.y / float(stripes)
		for i in stripes:
			var stripe_color := Color(0.73, 0.08, 0.16) if i % 2 == 0 else Color(0.96, 0.96, 0.96)
			draw_rect(Rect2(0.0, i * stripe_h, rect.size.x, stripe_h + 0.4), stripe_color)
		var canton := Rect2(0.0, 0.0, rect.size.x * 0.44, stripe_h * 7.0)
		draw_rect(canton, Color(0.12, 0.2, 0.46))
		for row in 3:
			for col in 4:
				var cx := canton.position.x + canton.size.x * (0.16 + col * 0.22)
				var cy := canton.position.y + canton.size.y * (0.22 + row * 0.28)
				draw_circle(Vector2(cx, cy), 0.9, Color(0.96, 0.96, 0.96))

	func _draw_europe(rect: Rect2) -> void:
		draw_rect(rect, Color(0.0, 0.2, 0.55))
		var center := rect.size * 0.5
		var orbit: float = minf(rect.size.x, rect.size.y) * 0.32
		for i in 12:
			var angle := -PI * 0.5 + float(i) * TAU / 12.0
			_draw_star(center + Vector2(cos(angle), sin(angle)) * orbit, 2.1, Color(1.0, 0.82, 0.1))

	func _draw_star(center: Vector2, outer: float, color: Color) -> void:
		var points := PackedVector2Array()
		var inner := outer * 0.42
		for i in 10:
			var angle := -PI * 0.5 + float(i) * PI / 5.0
			var radius := outer if i % 2 == 0 else inner
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, color)
