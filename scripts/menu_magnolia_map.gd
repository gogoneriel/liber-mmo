class_name MenuMagnoliaMap
extends PanelContainer
## Interactive continent map of Magnolia: displays the illustrated map art
## (assets/ui/magnolia_map.png) with smooth pan/zoom, animated war routes,
## compass rose, territory halos, clickable nation/mode pins, and a floating
## lore & quick-action card.

signal nation_selected(faction_code: String)
signal mode_selected(mode_id: String, launch_now: bool)

const MAP_TEXTURE_PATH := "res://assets/ui/magnolia_map.png"

const LANDMARKS := [
	{
		"id": "drakhar",
		"kind": "nation",
		"pos": Vector2(0.315, 0.255),
		"radius": 0.13,
		"lore_key": "map_lore_rocket",
		"subtitle_key": "map_sub_rocket",
	},
	{
		"id": "aethor",
		"kind": "nation",
		"pos": Vector2(0.315, 0.725),
		"radius": 0.13,
		"lore_key": "map_lore_arbone",
		"subtitle_key": "map_sub_arbone",
	},
	{
		"id": "uni",
		"kind": "nation",
		"pos": Vector2(0.655, 0.235),
		"radius": 0.13,
		"lore_key": "map_lore_uni",
		"subtitle_key": "map_sub_uni",
	},
	{
		"id": "war",
		"kind": "mode",
		"pos": Vector2(0.498, 0.435),
		"radius": 0.10,
		"name_key": "map_relic_name",
		"lore_key": "map_lore_relic",
		"subtitle_key": "map_sub_relic",
	},
	{
		"id": "tower",
		"kind": "mode",
		"pos": Vector2(0.765, 0.655),
		"radius": 0.10,
		"name_key": "title",
		"lore_key": "map_lore_tower",
		"subtitle_key": "map_sub_tower",
	},
]

const ROUTES := [
	[Vector2(0.315, 0.255), Vector2(0.498, 0.435)],
	[Vector2(0.315, 0.725), Vector2(0.498, 0.435)],
	[Vector2(0.655, 0.235), Vector2(0.498, 0.435)],
	[Vector2(0.498, 0.435), Vector2(0.765, 0.655)],
]

var _canvas: _MapCanvas
var _lang := "pt-BR"
var _selected_faction := "aethor"
var _focused_id := "war"

var _title_lbl: Label
var _sub_lbl: Label
var _zoom_reset_btn: Button
var _card_panel: PanelContainer
var _card_crest_slot: Control
var _card_name_lbl: Label
var _card_sub_lbl: Label
var _card_lore_lbl: Label
var _card_action_btn: Button
var _card_secondary_btn: Button


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.032, 0.04, 0.068, 0.98), MenuTheme.GOLD_DIM, 14, 1, 2, 2))
	_build_ui()


func _build_ui() -> void:
	var stack := Control.new()
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.clip_contents = true
	add_child(stack)

	_canvas = _MapCanvas.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(MAP_TEXTURE_PATH):
		_canvas.map_texture = load(MAP_TEXTURE_PATH) as Texture2D
	_canvas.landmark_clicked.connect(_on_landmark_clicked)
	stack.add_child(_canvas)

	# Top-left Magnolia Cartouche
	var cartouche := PanelContainer.new()
	cartouche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cartouche.position = Vector2(16, 14)
	cartouche.add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.045, 0.052, 0.088, 0.86), MenuTheme.GOLD_DIM, 10, 1, 14, 8))
	var cbox := VBoxContainer.new()
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cbox.add_theme_constant_override("separation", 2)
	_title_lbl = MenuTheme.make_label("MAGNOLIA", 20, MenuTheme.GOLD_BRIGHT)
	_sub_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	cbox.add_child(_title_lbl)
	cbox.add_child(_sub_lbl)
	cartouche.add_child(cbox)
	stack.add_child(cartouche)

	# Top-right Zoom controls
	var zoom_row := HBoxContainer.new()
	zoom_row.anchor_left = 1.0
	zoom_row.anchor_right = 1.0
	zoom_row.anchor_top = 0.0
	zoom_row.offset_left = -156
	zoom_row.offset_right = -16
	zoom_row.offset_top = 14
	zoom_row.offset_bottom = 46
	zoom_row.add_theme_constant_override("separation", 6)
	stack.add_child(zoom_row)

	var zin := Button.new()
	zin.text = "+"
	zin.custom_minimum_size = Vector2(32, 30)
	MenuTheme.apply_button(zin, MenuTheme.GOLD, 6, 6, 2)
	zin.pressed.connect(func() -> void: _canvas.step_zoom(0.28))
	zoom_row.add_child(zin)

	var zout := Button.new()
	zout.text = "−"
	zout.custom_minimum_size = Vector2(32, 30)
	MenuTheme.apply_button(zout, MenuTheme.GOLD, 6, 6, 2)
	zout.pressed.connect(func() -> void: _canvas.step_zoom(-0.28))
	zoom_row.add_child(zout)

	_zoom_reset_btn = Button.new()
	_zoom_reset_btn.text = "1:1"
	_zoom_reset_btn.custom_minimum_size = Vector2(58, 30)
	MenuTheme.apply_button(_zoom_reset_btn, MenuTheme.GOLD, 6, 8, 2)
	_zoom_reset_btn.pressed.connect(func() -> void: _canvas.reset_view())
	zoom_row.add_child(_zoom_reset_btn)

	# Bottom-left floating Lore & Quick-Action Card (sits over open western ocean)
	_card_panel = PanelContainer.new()
	_card_panel.anchor_left = 0.0
	_card_panel.anchor_right = 0.0
	_card_panel.anchor_top = 1.0
	_card_panel.anchor_bottom = 1.0
	_card_panel.offset_left = 16
	_card_panel.offset_right = 346
	_card_panel.offset_top = -224
	_card_panel.offset_bottom = -16
	_card_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.052, 0.060, 0.098, 0.94), MenuTheme.GOLD, 12, 1, 14, 12))
	stack.add_child(_card_panel)

	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 8)
	_card_panel.add_child(card_box)

	var card_head := HBoxContainer.new()
	card_head.add_theme_constant_override("separation", 10)
	_card_crest_slot = Control.new()
	_card_crest_slot.custom_minimum_size = Vector2(34, 34)
	_card_crest_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_head.add_child(_card_crest_slot)

	var head_txt := VBoxContainer.new()
	head_txt.add_theme_constant_override("separation", 1)
	head_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_name_lbl = MenuTheme.make_label("", 17, MenuTheme.GOLD_BRIGHT)
	_card_sub_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	head_txt.add_child(_card_name_lbl)
	head_txt.add_child(_card_sub_lbl)
	card_head.add_child(head_txt)
	card_box.add_child(card_head)

	var div := ColorRect.new()
	div.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25)
	div.custom_minimum_size = Vector2(0, 1)
	card_box.add_child(div)

	_card_lore_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_PRIMARY)
	_card_lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_lore_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_box.add_child(_card_lore_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_card_action_btn = Button.new()
	_card_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_action_btn.custom_minimum_size = Vector2(0, 34)
	_card_action_btn.pressed.connect(_on_card_action)
	btn_row.add_child(_card_action_btn)

	_card_secondary_btn = Button.new()
	_card_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_secondary_btn.custom_minimum_size = Vector2(0, 34)
	_card_secondary_btn.visible = false
	_card_secondary_btn.pressed.connect(_on_card_secondary)
	btn_row.add_child(_card_secondary_btn)
	card_box.add_child(btn_row)

	var filigree := MenuTheme.FiligreeFrame.new()
	stack.add_child(filigree)
	_refresh_card()


func set_language(lang: String) -> void:
	_lang = lang
	if _canvas != null:
		_canvas.lang = lang
		_canvas.queue_redraw()
	if _sub_lbl != null:
		_sub_lbl.text = Locale.line(_lang, "map_subtitle")
	if _zoom_reset_btn != null:
		_zoom_reset_btn.text = Locale.line(_lang, "map_reset")
	_refresh_card()


func set_selected_nation(faction_code: String) -> void:
	_selected_faction = faction_code
	if _canvas != null:
		_canvas.selected_faction = faction_code
		_canvas.queue_redraw()
	_refresh_card()


func _on_landmark_clicked(id: String) -> void:
	AudioDirector.play_ui("ui_click")
	_focused_id = id
	if _canvas != null:
		_canvas.focused_id = id
		_canvas.queue_redraw()
	var lm := _find_landmark(id)
	if str(lm.get("kind", "")) == "nation":
		_selected_faction = id
		if _canvas != null:
			_canvas.selected_faction = id
		nation_selected.emit(id)
	elif id == "war" or id == "tower":
		mode_selected.emit(id, false)
	_refresh_card()


func _on_card_action() -> void:
	var lm := _find_landmark(_focused_id)
	var kind := str(lm.get("kind", ""))
	if kind == "nation":
		AudioDirector.play_ui("ui_confirm")
		_selected_faction = _focused_id
		if _canvas != null:
			_canvas.selected_faction = _focused_id
		nation_selected.emit(_focused_id)
		_refresh_card()
	elif _focused_id == "war":
		mode_selected.emit("war", true)
	elif _focused_id == "tower":
		mode_selected.emit("tower", true)


func _on_card_secondary() -> void:
	if _focused_id == "war":
		mode_selected.emit("field", true)


func _refresh_card() -> void:
	if _card_name_lbl == null:
		return
	var lm := _find_landmark(_focused_id)
	var id := str(lm.get("id", "war"))
	var kind := str(lm.get("kind", "mode"))

	for c in _card_crest_slot.get_children():
		c.queue_free()

	if kind == "nation":
		var col := Game.nation_color(id)
		_card_crest_slot.add_child(MenuIcons.NationCrest.new(id, col, 34.0))
		_card_name_lbl.text = Game.nation_name(id)
		_card_name_lbl.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.35))
		_card_sub_lbl.text = Locale.line(_lang, str(lm.get("subtitle_key", "")))
		_card_lore_lbl.text = Locale.line(_lang, str(lm.get("lore_key", "")))
		var is_mine := id == _selected_faction
		_card_action_btn.text = Locale.line(_lang, "map_nation_active") if is_mine else Locale.line(_lang, "map_nation_pledge")
		if is_mine:
			MenuTheme.apply_button(_card_action_btn, col, 8, 12, 6)
		else:
			MenuTheme.apply_cta(_card_action_btn, col)
		_card_secondary_btn.visible = false
	else:
		var accent := MenuTheme.GOLD if id == "war" else Color(0.76, 0.56, 1.0)
		_card_crest_slot.add_child(MenuIcons.ModeEmblem.new(id, accent, 34.0))
		_card_name_lbl.text = Locale.line(_lang, str(lm.get("name_key", "title")))
		_card_name_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT)
		_card_sub_lbl.text = Locale.line(_lang, str(lm.get("subtitle_key", "")))
		_card_lore_lbl.text = Locale.line(_lang, str(lm.get("lore_key", "")))
		if id == "war":
			_card_action_btn.text = Locale.line(_lang, "btn_join_war")
			MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
			_card_secondary_btn.text = Locale.line(_lang, "btn_view_field")
			MenuTheme.apply_button(_card_secondary_btn, MenuTheme.GOLD, 8, 10, 6)
			_card_secondary_btn.visible = true
		else:
			_card_action_btn.text = Locale.line(_lang, "map_enter_tower")
			MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
			_card_secondary_btn.visible = false


func _find_landmark(id: String) -> Dictionary:
	for lm in LANDMARKS:
		if str(lm["id"]) == id:
			return lm
	return LANDMARKS[3]


## Custom interactive canvas drawing the Magnolia map texture, glowing halos,
## war routes, compass rose, and clickable pins.
class _MapCanvas:
	extends Control

	signal landmark_clicked(id: String)

	var map_texture: Texture2D
	var lang := "pt-BR"
	var selected_faction := "aethor"
	var focused_id := "war"
	var hovered_id := ""

	var _zoom := 1.0
	var _target_zoom := 1.0
	var _pan := Vector2.ZERO
	var _dragging := false
	var _drag_moved := false
	var _drag_start := Vector2.ZERO
	var _last_mouse := Vector2.ZERO
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func step_zoom(delta_z: float) -> void:
		_target_zoom = clampf(_target_zoom + delta_z, 1.0, 2.2)

	func reset_view() -> void:
		_target_zoom = 1.0
		_pan = Vector2.ZERO

	func _process(delta: float) -> void:
		if DisplayServer.get_name() == "headless":
			return
		_t += delta
		_zoom = lerpf(_zoom, _target_zoom, clampf(delta * 10.0, 0.0, 1.0))
		_clamp_pan()
		queue_redraw()

	func _map_rect() -> Rect2:
		var vw := size.x
		var vh := size.y
		if vw <= 1.0 or vh <= 1.0:
			return Rect2(0, 0, 1, 1)
		var aspect := 16.0 / 9.0
		if map_texture != null and map_texture.get_height() > 0:
			aspect = float(map_texture.get_width()) / float(map_texture.get_height())
		var base_w := vw
		var base_h := base_w / aspect
		if base_h < vh:
			base_h = vh
			base_w = base_h * aspect
		var w := base_w * _zoom
		var h := base_h * _zoom
		var origin := (size - Vector2(w, h)) * 0.5 + _pan
		return Rect2(origin, Vector2(w, h))

	func _clamp_pan() -> void:
		var vw := size.x
		var vh := size.y
		if vw <= 1.0 or vh <= 1.0:
			return
		var rect := _map_rect()
		var max_x := maxf(0.0, (rect.size.x - vw) * 0.5)
		var max_y := maxf(0.0, (rect.size.y - vh) * 0.5)
		_pan.x = clampf(_pan.x, -max_x, max_x)
		_pan.y = clampf(_pan.y, -max_y, max_y)

	func _pin_screen_pos(norm_pos: Vector2, rect: Rect2) -> Vector2:
		return rect.position + Vector2(norm_pos.x * rect.size.x, norm_pos.y * rect.size.y)

	func _hit_test(mouse_pos: Vector2) -> String:
		var rect := _map_rect()
		var best_id := ""
		var best_dist := 44.0
		for lm in MenuMagnoliaMap.LANDMARKS:
			var p := _pin_screen_pos(lm["pos"] as Vector2, rect)
			var d := mouse_pos.distance_to(p)
			if d < best_dist:
				best_dist = d
				best_id = str(lm["id"])
		return best_id

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_moved = false
					_drag_start = mb.position
					_last_mouse = mb.position
				else:
					var was_click := not _drag_moved
					_dragging = false
					if was_click:
						var hit := _hit_test(mb.position)
						if not hit.is_empty():
							landmark_clicked.emit(hit)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				step_zoom(0.22)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				step_zoom(-0.22)
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _dragging:
				var delta := mm.position - _last_mouse
				_last_mouse = mm.position
				if mm.position.distance_to(_drag_start) > 6.0:
					_drag_moved = true
				_pan += delta
				_clamp_pan()
			else:
				hovered_id = _hit_test(mm.position)
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hovered_id.is_empty() else Control.CURSOR_DRAG

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.035, 0.062))
		var rect := _map_rect()
		if map_texture != null:
			draw_texture_rect(map_texture, rect, false)

		# Subtle dark vignette edges so overlays stay ultra-legible
		draw_rect(Rect2(0, 0, size.x, 42), Color(0.02, 0.025, 0.05, 0.35))
		draw_rect(Rect2(0, size.y - 42, size.x, 42), Color(0.02, 0.025, 0.05, 0.35))

		# Dashed golden war & expedition routes
		for route in MenuMagnoliaMap.ROUTES:
			var a := _pin_screen_pos(route[0] as Vector2, rect)
			var b := _pin_screen_pos(route[1] as Vector2, rect)
			_draw_dashed_route(a, b, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.38))

		# Territory glow halos + landmark pins
		var font := ThemeDB.fallback_font
		for lm in MenuMagnoliaMap.LANDMARKS:
			var id := str(lm["id"])
			var kind := str(lm["kind"])
			var p := _pin_screen_pos(lm["pos"] as Vector2, rect)
			var is_nation_sel := (kind == "nation" and id == selected_faction)
			var is_focused := (id == focused_id)
			var is_hover := (id == hovered_id)
			var col := Game.nation_color(id) if kind == "nation" else (MenuTheme.GOLD if id == "war" else Color(0.84, 0.68, 1.0))

			# Territory halo glow
			if is_nation_sel or is_focused or is_hover:
				var halo_r := rect.size.x * float(lm["radius"]) * (0.95 + 0.06 * sin(_t * 2.8))
				draw_circle(p, halo_r, Color(col.r, col.g, col.b, 0.14 if is_nation_sel else 0.10))
				draw_arc(p, halo_r, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.42), 1.6, true)

			# Pulsing sonar beacon
			var pulse_phase := fmod(_t * 0.65 + float(id.hash() % 10) * 0.1, 1.0)
			var pulse_r := lerpf(12.0, 34.0, pulse_phase)
			var pulse_a := (1.0 - pulse_phase) * (0.72 if (is_nation_sel or is_focused) else 0.40)
			draw_arc(p, pulse_r, 0.0, TAU, 28, Color(col.r, col.g, col.b, pulse_a), 1.8, true)

			# Pin medallion
			var pin_r := 15.0 if (is_hover or is_focused) else 12.5
			draw_circle(p + Vector2(0, 2), pin_r, Color(0.0, 0.0, 0.0, 0.62))
			draw_circle(p, pin_r, Color(0.06, 0.07, 0.11, 0.96))
			draw_circle(p, pin_r - 3.5, col)
			draw_arc(p, pin_r, 0.0, TAU, 28, MenuTheme.GOLD_BRIGHT if (is_focused or is_nation_sel) else Color(1.0, 1.0, 1.0, 0.72), 2.2, true)
			draw_circle(p, 3.8, Color(1.0, 0.98, 0.90, 0.95))

			# Crisp obsidian nameplate pill beneath pin
			var label_text := Game.nation_name(id) if kind == "nation" else Locale.line(lang, str(lm.get("name_key", "title")))
			if is_nation_sel:
				label_text = "★ " + label_text
			var fsize := 13 if (is_focused or is_hover or is_nation_sel) else 12
			var text_sz := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
			var pill_w := text_sz.x + 18.0
			var pill_h := 22.0
			var pill_rect := Rect2(p.x - pill_w * 0.5, p.y + pin_r + 6.0, pill_w, pill_h)
			draw_rect(pill_rect, Color(0.04, 0.048, 0.082, 0.90))
			draw_rect(pill_rect, col if (is_nation_sel or is_focused) else Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.45), false, 1.4)
			var text_pos := Vector2(pill_rect.position.x + 9.0, pill_rect.position.y + 15.5)
			draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, MenuTheme.GOLD_BRIGHT if (is_focused or is_nation_sel) else MenuTheme.TEXT_PRIMARY)

		# Ornate Golden Compass Rose (bottom-right ocean)
		_draw_compass_rose(Vector2(size.x - 58.0, size.y - 58.0), 30.0)

	func _draw_dashed_route(a: Vector2, b: Vector2, col: Color) -> void:
		var dist := a.distance_to(b)
		if dist < 24.0:
			return
		var dir := (b - a) / dist
		var step := 14.0
		var offset := fmod(_t * 14.0, step)
		var d := 18.0 + offset
		while d < dist - 18.0:
			var p0 := a + dir * d
			var p1 := a + dir * minf(d + 6.5, dist - 18.0)
			draw_line(p0, p1, col, 1.5, true)
			d += step

	func _draw_compass_rose(c: Vector2, r: float) -> void:
		draw_circle(c, r + 5.0, Color(0.035, 0.042, 0.072, 0.78))
		draw_arc(c, r + 5.0, 0.0, TAU, 36, MenuTheme.GOLD_DIM, 1.2, true)
		draw_arc(c, r * 0.65, 0.0, TAU, 28, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25), 1.0, true)
		for k in 8:
			var ang := float(k) * PI * 0.25 - PI * 0.5
			var len_r := r if k % 2 == 0 else r * 0.58
			var tip := c + Vector2(cos(ang), sin(ang)) * len_r
			var left := c + Vector2(cos(ang - 0.35), sin(ang - 0.35)) * (r * 0.18)
			var right := c + Vector2(cos(ang + 0.35), sin(ang + 0.35)) * (r * 0.18)
			var col := MenuTheme.GOLD_BRIGHT if k == 0 else (MenuTheme.GOLD if k % 2 == 0 else MenuTheme.GOLD_DIM)
			draw_colored_polygon(PackedVector2Array([c, left, tip, right]), col)
		draw_circle(c, 3.5, MenuTheme.GOLD_BRIGHT)
		var font := ThemeDB.fallback_font
		draw_string(font, c + Vector2(-4.5, -r - 8.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MenuTheme.GOLD_BRIGHT)
