extends Control
## The milestone-1 HUD: portrait + HP/MP, war scoreboard with the relic
## objective bar, minimap, chat, skill bar, menu icons and the EXP bar.
## Everything is built in code so the scene stays trivial. Absolute layout
## for the 1280x720 window (the design target is the milestone preview).

const PANEL := Color(0.07, 0.07, 0.09, 0.82)
const PANEL_LINE := Color(0.9, 0.9, 0.95, 0.25)
const WAR_SECONDS := 27 * 60 + 14

var war_time_left := float(WAR_SECONDS)
var chat_nation_tab := false
var minimap: Minimap
var score_blue: Label
var score_red: Label
var score_uni: Label
var timer_label: Label
var relic_bar: ProgressBar
var relic_label: Label
var coords_label: Label
var chat_log: RichTextLabel
var chat_input: LineEdit
var chat_tab_all: Button
var chat_tab_nation: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.chat_received.connect(_on_chat)
	_build_portrait()
	_build_scoreboard()
	_build_minimap()
	_build_chat()
	_build_skill_bar()
	_build_menu_icons()
	_build_exp_bar()


func _process(delta: float) -> void:
	war_time_left = maxf(0.0, war_time_left - delta)
	if is_zero_approx(war_time_left):
		war_time_left = float(WAR_SECONDS)
	var minutes := int(war_time_left) / 60
	var seconds := int(war_time_left) % 60
	timer_label.text = "%02d:%02d" % [minutes, seconds]
	_refresh_scores()
	minimap.queue_redraw()


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(10)
	style.set_border_width_all(1)
	style.border_color = PANEL_LINE
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(text: String, size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _bar(color: Color, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 10)
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.15, 0.18, 0.9)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar


func _build_portrait() -> void:
	var panel := _panel()
	panel.position = Vector2(12, 12)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var name_label := _label(Game.my_name + "  ·  Lv. 1", 16, Color(1.0, 0.92, 0.6))
	box.add_child(name_label)
	box.add_child(_bar(Color(0.85, 0.2, 0.2), 240))
	box.add_child(_label("HP  18.420 / 18.420", 10, Color(0.85, 0.6, 0.6)))
	box.add_child(_bar(Color(0.3, 0.55, 1.0), 240))
	box.add_child(_label("MP  7.920 / 7.920", 10, Color(0.6, 0.7, 1.0)))
	panel.add_child(box)
	add_child(panel)


func _build_scoreboard() -> void:
	var root := VBoxContainer.new()
	root.position = Vector2(640, 0)
	root.custom_minimum_size = Vector2(520, 0)
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	var title := _label("Guerra de Nações", 18, Color(1.0, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	timer_label = _label("27:14", 22)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(timer_label)

	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_theme_constant_override("separation", 12)
	score_red = _nation_column(columns, "drakhar")
	score_blue = _nation_column(columns, "aethor")
	score_uni = _nation_column(columns, "uni")
	root.add_child(columns)

	var objective := _panel()
	var obj_box := VBoxContainer.new()
	var obj_title := _label("Relíquia Central", 12, Color(1.0, 0.85, 0.3))
	obj_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_box.add_child(obj_title)
	relic_bar = _bar(Color(0.25, 0.5, 1.0), 380)
	obj_box.add_child(relic_bar)
	relic_label = _label("50% (Arbone)", 11, Color(0.8, 0.85, 1.0))
	relic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_box.add_child(relic_label)
	objective.add_child(obj_box)
	root.add_child(objective)

	# Center the whole block on the window.
	var center := CenterContainer.new()
	center.position = Vector2(280, 8)
	center.size = Vector2(720, 180)
	center.add_child(root)
	add_child(center)


func _nation_column(columns: HBoxContainer, code: String) -> Label:
	var panel := _panel()
	var box := VBoxContainer.new()
	var color := Game.nation_color(code)
	box.add_child(_label(Game.nation_name(code), 13, color))
	var score := _label("0", 22, color)
	box.add_child(score)
	panel.add_child(box)
	columns.add_child(panel)
	return score


func _build_minimap() -> void:
	minimap = Minimap.new()
	minimap.position = Vector2(1100, 8)
	minimap.size = Vector2(164, 164)
	add_child(minimap)
	coords_label = _label("Campos de Varnor", 12, Color(0.85, 0.85, 0.9))
	coords_label.position = Vector2(1100, 176)
	coords_label.custom_minimum_size = Vector2(164, 0)
	coords_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(coords_label)


func _build_chat() -> void:
	var panel := _panel()
	panel.position = Vector2(12, 380)
	panel.custom_minimum_size = Vector2(430, 240)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(420, 150)
	chat_log.append_text("[color=#ffdd88]Kael[/color]: Relíquia é nossa, segurem!\n")
	chat_log.append_text("[color=#88aaff]Mira[/color]: Chegando pelo flanco leste.\n")
	box.add_child(chat_log)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	chat_tab_all = Button.new()
	chat_tab_all.text = "Geral"
	chat_tab_all.toggle_mode = true
	chat_tab_all.button_pressed = true
	chat_tab_all.pressed.connect(func() -> void: _set_chat_tab(true))
	chat_tab_nation = Button.new()
	chat_tab_nation.text = "Nação"
	chat_tab_nation.toggle_mode = true
	chat_tab_nation.pressed.connect(func() -> void: _set_chat_tab(false))
	tabs.add_child(chat_tab_all)
	tabs.add_child(chat_tab_nation)
	box.add_child(tabs)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Diga algo ao reino…"
	chat_input.custom_minimum_size = Vector2(330, 30)
	chat_input.text_submitted.connect(_on_chat_submit)
	row.add_child(chat_input)
	var send := Button.new()
	send.text = "Enviar"
	send.pressed.connect(func() -> void: _on_chat_submit(chat_input.text))
	row.add_child(send)
	box.add_child(row)
	panel.add_child(box)
	add_child(panel)


func _set_chat_tab(all_tab: bool) -> void:
	chat_nation_tab = not all_tab
	chat_tab_all.button_pressed = all_tab
	chat_tab_nation.button_pressed = not all_tab


func _on_chat_submit(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	Game.send_chat(text, chat_nation_tab)
	chat_input.clear()


func _on_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	var color := Game.nation_color(faction) if Game.NATIONS.has(faction) else Color(0.9, 0.9, 0.95)
	var channel := "[color=#ffdd88][Nação][/color] " if to_nation else ""
	chat_log.append_text(
		"%s[color=#%s]%s[/color]: %s\n" % [channel, color.to_html(false), sender_name, text.xml_escape()]
	)


func _build_skill_bar() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(352, 650)
	bar.add_theme_constant_override("separation", 8)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
	var tints := [
		Color(0.32, 0.26, 0.1), Color(0.18, 0.21, 0.35), Color(0.25, 0.14, 0.32),
		Color(0.33, 0.16, 0.1), Color(0.14, 0.28, 0.21), Color(0.12, 0.23, 0.35),
		Color(0.07, 0.07, 0.09), Color(0.07, 0.07, 0.09), Color(0.07, 0.07, 0.09),
		Color(0.07, 0.07, 0.09),
	]
	for i in keys.size():
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(50, 50)
		var style := StyleBoxFlat.new()
		style.bg_color = tints[i]
		style.set_corner_radius_all(8)
		style.set_border_width_all(1)
		style.border_color = PANEL_LINE
		slot.add_theme_stylebox_override("panel", style)
		var key := _label(keys[i], 13)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(key)
		bar.add_child(slot)
	add_child(bar)


func _build_menu_icons() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(1010, 652)
	row.add_theme_constant_override("separation", 8)
	for icon_text in ["Bolsa", "Herói", "Missões", "Guilda", "Config"]:
		var button := Button.new()
		button.text = icon_text
		button.disabled = true
		row.add_child(button)
	add_child(row)


func _build_exp_bar() -> void:
	var exp := _bar(Color(0.3, 0.6, 1.0), 1256)
	exp.position = Vector2(12, 700)
	exp.custom_minimum_size = Vector2(1256, 12)
	exp.value = 42.76
	add_child(exp)
	var caption := _label("EXP 42,76%", 11, Color(0.75, 0.85, 1.0))
	caption.position = Vector2(12, 686)
	add_child(caption)


func _refresh_scores() -> void:
	var share: Dictionary = Game.relic_share()
	score_blue.text = str(share["blue_count"])
	score_red.text = str(share["red_count"])
	var pct := int(round(share["blue"] * 100.0))
	relic_bar.value = share["blue"] * 100.0
	score_uni.text = str(share.get("uni_count", 0))
	var leader_code := "aethor"
	var best := int(share["blue_count"])
	if int(share["red_count"]) > best:
		leader_code = "drakhar"
		best = int(share["red_count"])
	if int(share.get("uni_count", 0)) > best:
		leader_code = "uni"
	var leader := Game.nation_name(leader_code)
	relic_label.text = "%d%% (%s)" % [pct, leader]
	var me = get_tree().get_first_node_in_group("players")
	var local := false
	if me:
		local = Game.preview or (multiplayer.multiplayer_peer != null and me.owner_id == multiplayer.get_unique_id())
	if local:
		coords_label.text = "Campos de Varnor  ·  X: %d  Y: %d" % [int(me.position.x), int(me.position.z)]


## Round minimap: arena circle, gold relic dot at the center, faction dots.
class Minimap:
	extends Control

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(center.x, center.y) - 4.0
		draw_circle(center, radius, Color(0.08, 0.1, 0.14, 0.92))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.9, 0.9, 0.95, 0.4), 1.5, true)
		draw_circle(center, 4.0, Color(1.0, 0.85, 0.3))
		for pawn in get_tree().get_nodes_in_group("players"):
			var rel_x := clampf(pawn.position.x / 50.0, -1.0, 1.0)
			var rel_z := clampf(pawn.position.z / 50.0, -1.0, 1.0)
			var dot := center + Vector2(rel_x, rel_z) * (radius - 6.0)
			var color: Color = Game.nation_color(str(pawn.info.get("faction", "aethor")))
			draw_circle(dot, 3.5, color)
