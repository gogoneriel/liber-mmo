extends Control
## The milestone-2/3 HUD: live portrait HP/MP from the local pawn, the war
## scoreboard with the synced round clock, the relic objective bar, minimap,
## chat, the ten-slot skill bar (Golpe plus the class kit), the end banner
## and the EXP bar. Everything is built in code so the scene stays trivial.
## Absolute layout for the 1280x720 window.

const PANEL := Color(0.07, 0.07, 0.09, 0.82)
const PANEL_LINE := Color(0.9, 0.9, 0.95, 0.25)
const GOLD := Color(1.0, 0.85, 0.4)
const READY_BORDER := Color(1.0, 0.85, 0.4, 0.4)
## The milestone-1 slot palette: Golpe brown, the five class slots colored,
## the inactive 7-0 dark.
const SLOT_TINTS := [
	Color(0.32, 0.26, 0.1), Color(0.18, 0.21, 0.35), Color(0.25, 0.14, 0.32),
	Color(0.33, 0.16, 0.1), Color(0.14, 0.28, 0.21), Color(0.12, 0.23, 0.35),
	Color(0.07, 0.07, 0.09), Color(0.07, 0.07, 0.09), Color(0.07, 0.07, 0.09),
	Color(0.07, 0.07, 0.09),
]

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
var hp_bar: ProgressBar
var hp_text: Label
var mp_bar: ProgressBar
var mp_text: Label
var portrait_name: Label
var banner_panel: PanelContainer
var banner_title: Label
var banner_reason: Label
var banner_score: Label
var banner_countdown: Label
var banner_title_text := ""

## Skill bar: per slot, the overlay rectangle and the remaining-seconds label.
var slot_overlays: Array = []
var slot_labels: Array = []
var slot_styleboxes: Array = []
var slot_cooldowns: Array = []
var local_pawn: CharacterBody3D
var crosshair: Control


func _ready() -> void:
	add_to_group("hud")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.chat_received.connect(_on_chat)
	_build_portrait()
	_build_scoreboard()
	_build_crosshair()
	_build_minimap()
	_build_chat()
	_build_skill_bar()
	_build_menu_icons()
	_build_exp_bar()
	_build_banner()


## A small plus above the character. The orbit camera looks at the body, so
## a reticle at screen center would sit on the player. It ignores the mouse.
func _build_crosshair() -> void:
	crosshair = Control.new()
	crosshair.name = "Crosshair"
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var horizontal := ColorRect.new()
	horizontal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal.color = Color(1, 1, 1, 0.9)
	horizontal.position = Vector2(0, 7)
	horizontal.size = Vector2(16, 2)
	var vertical := ColorRect.new()
	vertical.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vertical.color = Color(1, 1, 1, 0.9)
	vertical.position = Vector2(7, 0)
	vertical.size = Vector2(2, 16)
	crosshair.add_child(horizontal)
	crosshair.add_child(vertical)
	add_child(crosshair)


func _process(_delta: float) -> void:
	_track_local_pawn()
	_place_crosshair()
	_refresh_portrait()
	_refresh_clock_and_scores()
	_refresh_skill_bar()
	minimap.queue_redraw()


func _place_crosshair() -> void:
	if crosshair == null or local_pawn == null or not is_instance_valid(local_pawn):
		return
	if not local_pawn.has_method("aim_screen_point"):
		return
	var aim: Vector2 = local_pawn.call("aim_screen_point")
	crosshair.position = aim - Vector2(8, 8)


func _track_local_pawn() -> void:
	if local_pawn != null and is_instance_valid(local_pawn):
		return
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		var mine: bool = (Game.preview and not pawn.is_mob) \
				or (not Game.preview and pawn.owner_id == multiplayer.get_unique_id())
		if mine:
			local_pawn = pawn
			return
	local_pawn = null


## ------------------------------------------------------------------ panels --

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
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.15, 0.18, 0.9)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar


## ---------------------------------------------------------------- portrait --

func _build_portrait() -> void:
	var panel := _panel()
	panel.position = Vector2(12, 12)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	portrait_name = _label(Game.my_name + "  ·  Lv. 1", 16, Color(1.0, 0.92, 0.6))
	box.add_child(portrait_name)
	hp_bar = _bar(Color(0.85, 0.2, 0.2), 240)
	box.add_child(hp_bar)
	hp_text = _label("HP  100 / 100", 10, Color(0.85, 0.6, 0.6))
	box.add_child(hp_text)
	mp_bar = _bar(Color(0.3, 0.55, 1.0), 240)
	box.add_child(mp_bar)
	mp_text = _label("MP  —", 10, Color(0.6, 0.7, 1.0))
	box.add_child(mp_text)
	panel.add_child(box)
	add_child(panel)


func _refresh_portrait() -> void:
	portrait_name.text = "%s  ·  Lv. 1  ·  %s" % [Game.my_name, SkillData.display_name(Game.my_class)]
	if local_pawn == null:
		return
	var max_hp := maxf(1.0, float(local_pawn.state.get("max_hp", 100)))
	var max_mp := maxf(1.0, float(local_pawn.state.get("max_mp", 1)))
	var hp := float(local_pawn.state.get("hp", 0.0))
	var mp := float(local_pawn.state.get("mp", 0.0))
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_text.text = "HP  %d / %d" % [int(hp), int(max_hp)]
	mp_bar.max_value = max_mp
	mp_bar.value = mp
	mp_text.text = "MP  %d / %d" % [int(mp), int(max_mp)]


## --------------------------------------------------------------- scoreboard --

func _build_scoreboard() -> void:
	var root := VBoxContainer.new()
	root.position = Vector2(640, 0)
	root.custom_minimum_size = Vector2(520, 0)
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	var title := _label("Guerra de Nações", 18, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	timer_label = _label("08:00", 22)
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
	relic_bar.show_percentage = false
	obj_box.add_child(relic_bar)
	relic_label = _label("Neutra", 11, Color(0.8, 0.85, 1.0))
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


func _refresh_clock_and_scores() -> void:
	var seconds := int(Game.c_seconds_left)
	var minutes := seconds / 60
	seconds = seconds % 60
	timer_label.text = "%02d:%02d" % [minutes, seconds]
	score_blue.text = str(Game.c_score["aethor"])
	score_red.text = str(Game.c_score["drakhar"])
	score_uni.text = "0"

	var control := Game.c_control
	relic_bar.value = absf(control)
	if Game.c_holder == "aethor":
		relic_bar.modulate = Game.nation_color("aethor")
		relic_label.text = "Arbone detém"
	elif Game.c_holder == "drakhar":
		relic_bar.modulate = Game.nation_color("drakhar")
		relic_label.text = "Rocket detém"
	elif Game.c_phase == "aguardando":
		relic_bar.modulate = GOLD
		relic_label.text = "Aguardando nações"
	elif Game.c_contested:
		relic_bar.modulate = Color(0.9, 0.9, 0.95)
		if is_zero_approx(control):
			relic_label.text = "Contestada · neutra"
		elif control > 0.0:
			relic_label.text = "Contestada · Arbone %d%%" % int(floor(absf(control) + 0.5))
		else:
			relic_label.text = "Contestada · Rocket %d%%" % int(floor(absf(control) + 0.5))
	elif is_zero_approx(control):
		relic_bar.modulate = GOLD
		relic_label.text = "Neutra"
	elif control > 0.0:
		relic_bar.modulate = Game.nation_color("aethor")
		relic_label.text = "Arbone %d%%" % int(floor(control + 0.5))
	else:
		relic_bar.modulate = Game.nation_color("drakhar")
		relic_label.text = "Rocket %d%%" % int(floor(-control + 0.5))
	_refresh_banner()


## ----------------------------------------------------------------- minimap --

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


## --------------------------------------------------------------------- chat --

func _build_chat() -> void:
	var panel := _panel()
	panel.position = Vector2(12, 380)
	panel.custom_minimum_size = Vector2(430, 240)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(420, 150)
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
	if sender_name.is_empty():
		chat_log.append_text("[color=#d8dce6]%s[/color]\n" % text.xml_escape())
		return
	var color := Game.nation_color(faction) if Game.NATIONS.has(faction) else Color(0.9, 0.9, 0.95)
	var channel := "[color=#ffdd88][Nação][/color] " if to_nation else ""
	chat_log.append_text(
		"%s[color=#%s]%s[/color]: %s\n" % [channel, color.to_html(false), sender_name, text.xml_escape()]
	)


## ---------------------------------------------------------------- skill bar --

func _build_skill_bar() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(352, 650)
	bar.add_theme_constant_override("separation", 8)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
	for i in keys.size():
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(50, 50)
		var style := StyleBoxFlat.new()
		style.bg_color = SLOT_TINTS[i]
		style.set_corner_radius_all(8)
		style.set_border_width_all(1)
		style.border_color = PANEL_LINE
		slot.add_theme_stylebox_override("panel", style)
		var stack := VBoxContainer.new()
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		var key_label := _label(keys[i], 13)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(key_label)
		var skill := SkillData.get_class_slot(Game.my_class, i)
		var name_label := _label(str(skill.get("name", "")), 8, Color(0.9, 0.9, 0.95))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.visible = bool(skill.get("active", false))
		stack.add_child(name_label)
		slot.add_child(stack)

		# Cooldown overlay: a black rectangle growing from the bottom up.
		# Default anchors (top-left): position and size are set per frame.
		var overlay := ColorRect.new()
		overlay.color = Color(0.0, 0.0, 0.0, 0.55)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.size = Vector2(50, 0)
		slot.add_child(overlay)
		var remain_label := _label("", 10, Color(1.0, 0.95, 0.7))
		remain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		remain_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(remain_label)

		bar.add_child(slot)
		slot.gui_input.connect(_on_slot_input.bind(i))
		slot_overlays.append(overlay)
		slot_labels.append(remain_label)
		slot_styleboxes.append(style)
		slot_cooldowns.append(float(skill.get("cooldown", 0.0)))
	# The bar is a plain Control child at an absolute position; without this
	# line the whole bar is built in memory and never shown (the bug this fixed).
	add_child(bar)


## Clicking a slot is exactly pressing its key: same target, same acceptance.
func _on_slot_input(event: InputEvent, slot_index: int) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			if local_pawn != null and is_instance_valid(local_pawn):
				local_pawn.request_cast(slot_index)


## A dim advisory line in the chat log (e.g. the no-target hint).
func hint(text: String) -> void:
	chat_log.append_text("[color=#9aa3b2]%s[/color]\n" % text.xml_escape())


func _refresh_skill_bar() -> void:
	var now := Game.clock()
	for i in slot_overlays.size():
		var style: StyleBoxFlat = slot_styleboxes[i]
		var overlay: ColorRect = slot_overlays[i]
		var remain_label: Label = slot_labels[i]
		style.border_color = PANEL_LINE
		overlay.size = Vector2(50, 0)
		remain_label.text = ""
		if local_pawn == null or not _slot_active(i):
			continue
		var cooldown := float(slot_cooldowns[i])
		if cooldown <= 0.0:
			style.border_color = READY_BORDER
			continue
		var ready_at := float((local_pawn.state["next_cast"] as Dictionary).get(i, 0.0))
		var remaining := maxf(0.0, ready_at - now)
		if remaining <= 0.0:
			style.border_color = READY_BORDER
			continue
		var fraction := clampf(remaining / cooldown, 0.0, 1.0)
		overlay.size = Vector2(50, 50.0 * fraction)
		overlay.position = Vector2(0, 50.0 * (1.0 - fraction))
		remain_label.text = "%.1f" % remaining


func _slot_active(index: int) -> bool:
	if index == 0:
		return true
	var skill := SkillData.get_class_slot(Game.my_class, index)
	return bool(skill.get("active", false))


## ------------------------------------------------------------- menu and exp --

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
	exp.value = 0.0
	add_child(exp)
	var caption := _label("EXP 0%", 11, Color(0.75, 0.85, 1.0))
	caption.position = Vector2(12, 686)
	add_child(caption)


## ------------------------------------------------------------------- banner --

func _build_banner() -> void:
	banner_panel = _panel()
	banner_panel.position = Vector2(380, 280)
	banner_panel.custom_minimum_size = Vector2(520, 160)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	banner_title = _label("", 26, GOLD)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_title)
	banner_reason = _label("", 14, Color(0.85, 0.85, 0.9))
	banner_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_reason)
	banner_score = _label("", 18, Color(1.0, 1.0, 1.0))
	banner_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_score)
	banner_countdown = _label("", 13, Color(0.7, 0.75, 0.85))
	banner_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_countdown)
	banner_panel.add_child(box)
	banner_panel.visible = false
	add_child(banner_panel)


func _refresh_banner() -> void:
	if Game.c_phase != "encerrada":
		banner_panel.visible = false
		banner_title_text = ""
		return
	banner_panel.visible = true
	var winner := Game.c_end_winner
	var reason := Game.c_end_reason
	if winner == "draw" or reason == "draw":
		banner_title.text = "Empate"
		banner_title_text = "Empate"
		banner_reason.text = "placar igual, relíquia neutra"
	elif reason == "points":
		banner_title.text = "Vitória — %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "limite de pontos"
	elif reason == "relic":
		banner_title.text = "Vitória — Reino de %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "relíquia na mão"
	else:
		banner_title.text = "Vitória — Reino de %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "tempo esgotado"
	banner_score.text = "Arbone %d × %d Rocket" % [Game.c_score["aethor"], Game.c_score["drakhar"]]
	banner_countdown.text = "Nova rodada em %d s" % int(ceil(Game.c_banner_left))


## Round minimap: arena circle, the 8 m relic radius, the relic dot colored
## by possession, faction dots (dead dimmed, enemy stealth hidden).
class Minimap:
	extends Control

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(center.x, center.y) - 4.0
		draw_circle(center, radius, Color(0.08, 0.1, 0.14, 0.92))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.9, 0.9, 0.95, 0.4), 1.5, true)
		# The relic radius: 8 m of the 50 m half-field.
		var relic_radius := 8.0 / 50.0 * (radius - 6.0)
		draw_arc(center, relic_radius, 0.0, TAU, 40, Color(1.0, 0.85, 0.3, 0.35), 1.0, true)
		var relic_color := Color(1.0, 0.8, 0.25)
		if Game.c_holder == "aethor":
			relic_color = Game.nation_color("aethor")
		elif Game.c_holder == "drakhar":
			relic_color = Game.nation_color("drakhar")
		draw_circle(center, 4.0, relic_color)
		var my_faction := str(Game.my_faction)
		for pawn in get_tree().get_nodes_in_group("players"):
			var rel_x := clampf(pawn.position.x / 50.0, -1.0, 1.0)
			var rel_z := clampf(pawn.position.z / 50.0, -1.0, 1.0)
			var dot := center + Vector2(rel_x, rel_z) * (radius - 6.0)
			var color: Color = Game.nation_color(str(pawn.info.get("faction", "aethor")))
			var enemy := str(pawn.info.get("faction", "aethor")) != my_faction
			if enemy and bool(pawn._flag_mirror.get("stealth", false)):
				continue
			if not pawn.alive:
				color = Color(color, 0.4)
			draw_circle(dot, 3.5, color)
