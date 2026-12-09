extends Node
## Entry scene: name + nation + class + address, then "Entrar" (client) or
## "Criar servidor". Headless modes:
##   godot --headless -- --server            -> server, no window
##   godot --headless -- --client --autotest -> selftest client
##   godot -- --tower                        -> solo Torre Infinita
## Client args: --address=, --faction=, --name= (16-char cut), --class=,
## --scenario=, --expect-players=. Server args: --match-seconds=N (5..480,
## only with --server and --autotest together).

const BLUE := Color(0.25, 0.5, 1.0)
const RED := Color(0.9, 0.25, 0.2)
const PANEL := Color(0.07, 0.07, 0.09, 0.9)

var name_edit: LineEdit
var address_edit: LineEdit
var faction_button: Button
var class_button: Button
var status_label: Label
var selected_faction := "aethor"
var selected_class := "paladin"
var join_waiting := false
var tower_button: Button
var tower_host_button: Button
var tower_join_button: Button
var rank_title_label: Label
var rank_rows: VBoxContainer
var lang_buttons := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Game.autotest = "--autotest" in args
	for arg in args:
		if arg.begins_with("--faction="):
			var faction := arg.substr(10)
			if Game.FACTIONS.has(faction):
				Game.my_faction = faction
				selected_faction = faction
		elif arg.begins_with("--name="):
			Game.my_name = arg.substr(7).strip_edges().substr(0, 16)
		elif arg.begins_with("--class="):
			Game.my_class = SkillData.normalize_class(arg.substr(8))
			selected_class = Game.my_class
		elif arg.begins_with("--lang="):
			Game.lang = Locale.normalize(arg.substr(7))
	if "--server" in args:
		_start_server("--tower" in args)
		return
	if "--preview" in args:
		_start_preview()
		return
	# A finished visit or rejected join returns here; CLI auto-start must not loop.
	var returning := Game._tower_closing or not Game.tower_join_error.is_empty()
	if Game._tower_closing:
		Game._tower_closing = false
	if "--client" in args and not returning:
		var address := "127.0.0.1"
		for arg in args:
			if arg.begins_with("--address="):
				address = arg.substr(10)
		_join(address, "--tower" in args)
		return
	if "--tower" in args and not returning:
		_start_tower()
		return
	_build_menu()


func _start_server(tower_mode: bool = false) -> void:
	Game.match_seconds = MatchRules.MATCH_SECONDS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--match-seconds=") and Game.autotest:
			var parsed := int(arg.substr(16))
			if parsed >= 5 and parsed <= 480:
				Game.match_seconds = float(parsed)
	Game.seconds_left = Game.match_seconds
	var err := Game.start_tower_server() if tower_mode else Game.start_server()
	if err != OK:
		print("[menu] could not start server: %s" % err)
		get_tree().quit(1)
		return
	# Deferred: changing scenes from inside _ready makes the tree busy.
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _join(address: String, tower_mode: bool = false) -> void:
	Game.my_name = "Ralph" if Game.my_name.is_empty() else Game.my_name
	var err := Game.start_tower_client(address) if tower_mode else Game.start_client(address)
	if err != OK:
		print("[menu] could not start client: %s" % err)
		if Game.autotest:
			get_tree().quit(1)
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _build_menu() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var background := ColorRect.new()
	background.color = Color(0.05, 0.07, 0.12)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(layout)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(16)
	style.set_border_width_all(1)
	style.border_color = Color(0.9, 0.9, 0.95, 0.2)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	layout.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "LiberEther MMO"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Guerra de Nações — marco 2"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	box.add_child(_field_label("Seu nome"))
	name_edit = LineEdit.new()
	name_edit.text = Game.my_name if not Game.my_name.is_empty() else "Ralph"
	name_edit.custom_minimum_size = Vector2(0, 34)
	box.add_child(name_edit)

	box.add_child(_field_label("Nação"))
	var factions := HBoxContainer.new()
	factions.alignment = BoxContainer.ALIGNMENT_CENTER
	factions.add_theme_constant_override("separation", 10)
	for code in ["drakhar", "aethor", "uni"]:
		var button := Button.new()
		button.text = Game.nation_name(code)
		button.toggle_mode = true
		button.button_pressed = code == selected_faction
		button.modulate = Game.nation_color(code).lerp(Color.WHITE, 0.45)
		button.set_meta("faction", code)
		button.pressed.connect(_select_faction.bind(code))
		factions.add_child(button)
		if code == selected_faction:
			faction_button = button
	box.add_child(factions)

	box.add_child(_field_label("Classe"))
	var classes := HBoxContainer.new()
	classes.alignment = BoxContainer.ALIGNMENT_CENTER
	classes.add_theme_constant_override("separation", 6)
	for code in SkillData.CLASSES:
		var class_btn := Button.new()
		class_btn.text = SkillData.display_name(code)
		class_btn.toggle_mode = true
		class_btn.button_pressed = code == selected_class
		class_btn.custom_minimum_size = Vector2(0, 30)
		class_btn.set_meta("class", code)
		class_btn.pressed.connect(_select_class.bind(code))
		classes.add_child(class_btn)
		if code == selected_class:
			class_button = class_btn
	box.add_child(classes)
	_build_evolutions(box)

	box.add_child(_field_label("Endereço do servidor"))
	address_edit = LineEdit.new()
	address_edit.text = "2.24.123.145"
	address_edit.custom_minimum_size = Vector2(0, 34)
	box.add_child(address_edit)

	var join := Button.new()
	join.text = "Entrar na guerra"
	join.custom_minimum_size = Vector2(0, 44)
	join.pressed.connect(_on_join_pressed)
	box.add_child(join)

	var serve := Button.new()
	serve.text = "Criar servidor (janela)"
	serve.custom_minimum_size = Vector2(0, 40)
	serve.pressed.connect(_on_serve_pressed)
	box.add_child(serve)

	var preview := Button.new()
	preview.text = "Ver o campo"
	preview.custom_minimum_size = Vector2(0, 40)
	preview.pressed.connect(_on_preview_pressed)
	box.add_child(preview)

	_build_languages(box)

	tower_button = Button.new()
	tower_button.text = Locale.line(Game.lang, "title")
	tower_button.custom_minimum_size = Vector2(0, 38)
	tower_button.pressed.connect(_on_tower_pressed)
	box.add_child(tower_button)

	var tower_mp_row := HBoxContainer.new()
	tower_mp_row.add_theme_constant_override("separation", 8)
	tower_join_button = Button.new()
	tower_join_button.text = Locale.line(Game.lang, "tower_join")
	tower_join_button.custom_minimum_size = Vector2(0, 36)
	tower_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tower_join_button.pressed.connect(_on_tower_join_pressed)
	tower_mp_row.add_child(tower_join_button)

	tower_host_button = Button.new()
	tower_host_button.text = Locale.line(Game.lang, "tower_host")
	tower_host_button.custom_minimum_size = Vector2(0, 36)
	tower_host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tower_host_button.pressed.connect(_on_tower_host_pressed)
	tower_mp_row.add_child(tower_host_button)
	box.add_child(tower_mp_row)

	var hint := Label.new()
	hint.text = "Servidor: --server (guerra) | --server --tower (torre até 6)"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.55, 0.6, 0.7))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	box.add_child(status_label)
	if not Game.tower_join_error.is_empty():
		_set_status(Locale.line(Game.lang, Game.tower_join_error))
		Game.tower_join_error = ""

	panel.add_child(box)
	_build_rank_panel(layout, style)
	if not Game.tower_rank_changed.is_connected(_refresh_rank):
		Game.tower_rank_changed.connect(_refresh_rank)
	if not Game.join_rejected.is_connected(_on_join_rejected):
		Game.join_rejected.connect(_on_join_rejected)
	AudioDirector.open_menu()


func _build_rank_panel(parent: HBoxContainer, base_style: StyleBoxFlat) -> void:
	var rank_panel := PanelContainer.new()
	rank_panel.custom_minimum_size = Vector2(360, 560)
	rank_panel.add_theme_stylebox_override("panel", base_style)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 8)
	rank_title_label = Label.new()
	rank_title_label.text = Locale.line(Game.lang, "rank_title")
	rank_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_title_label.add_theme_font_size_override("font_size", 18)
	rank_title_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	rbox.add_child(rank_title_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(320, 480)
	rank_rows = VBoxContainer.new()
	rank_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rank_rows)
	rbox.add_child(scroll)
	rank_panel.add_child(rbox)
	parent.add_child(rank_panel)
	_refresh_rank()


func _refresh_rank() -> void:
	if rank_rows == null:
		return
	for child in rank_rows.get_children():
		child.queue_free()
	var entries := TowerRank.sorted_entries(Game.tower_records)
	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = Locale.line(Game.lang, "rank_empty")
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
		rank_rows.add_child(empty_lbl)
		return
	var floor_short := Locale.line(Game.lang, "rank_floor_short")
	for idx in entries.size():
		var entry: Dictionary = entries[idx]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var pos_lbl := Label.new()
		pos_lbl.text = "#%d" % (idx + 1)
		pos_lbl.custom_minimum_size = Vector2(30, 0)
		pos_lbl.add_theme_font_size_override("font_size", 13)
		pos_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4) if idx == 0 else Color(0.75, 0.78, 0.86))
		row.add_child(pos_lbl)
		var name_lbl := Label.new()
		name_lbl.text = "%s · %s" % [str(entry.get("name", "?")), SkillData.display_name(str(entry.get("class", "paladin")))]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.93, 0.97))
		row.add_child(name_lbl)
		var badge := "★ " if bool(entry.get("perfect_party", false)) else ""
		var stat_lbl := Label.new()
		stat_lbl.text = "%s%s %d (%d/%d)" % [badge, floor_short, int(entry.get("floor", 1)), int(entry.get("party_size", 1)), TowerData.MAX_PLAYERS]
		stat_lbl.add_theme_font_size_override("font_size", 12)
		stat_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4) if bool(entry.get("perfect_party", false)) else Color(0.72, 0.82, 0.95))
		row.add_child(stat_lbl)
		rank_rows.add_child(row)


func _build_languages(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	for code in Locale.CODES:
		var button := Button.new()
		button.text = Locale.name(code)
		button.toggle_mode = true
		button.button_pressed = code == Game.lang
		button.pressed.connect(_select_lang.bind(code))
		row.add_child(button)
		lang_buttons[code] = button
	box.add_child(row)


func _select_lang(code: String) -> void:
	AudioDirector.play_ui("ui_click")
	Game.lang = Locale.normalize(code)
	for key in lang_buttons:
		var button: Button = lang_buttons[key]
		button.button_pressed = str(key) == Game.lang
	if tower_button != null:
		tower_button.text = Locale.line(Game.lang, "title")
	if tower_host_button != null:
		tower_host_button.text = Locale.line(Game.lang, "tower_host")
	if tower_join_button != null:
		tower_join_button.text = Locale.line(Game.lang, "tower_join")
	if rank_title_label != null:
		rank_title_label.text = Locale.line(Game.lang, "rank_title")
	_refresh_rank()


func _field_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	return label


func _remember_player() -> void:
	Game.my_name = name_edit.text.strip_edges()
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	Game.my_faction = selected_faction
	Game.my_class = selected_class
	Game.my_evolutions = SkillData.sanitize_evolutions(selected_class, _evolution_string())


func _on_preview_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_start_preview()


func _on_serve_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_start_server(false)


func _on_tower_host_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_start_server(true)


func _on_tower_join_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_begin_menu_join(true)


func _on_join_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_begin_menu_join(false)


func _begin_menu_join(tower_mode: bool) -> void:
	Game.preview = false
	var address := address_edit.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	var err := Game.start_tower_client(address) if tower_mode else Game.start_client(address)
	if err != OK:
		_set_status("Servidor não encontrado")
		return
	join_waiting = true
	_set_status("Conectando…")
	multiplayer.connected_to_server.connect(_on_menu_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_on_menu_failed, CONNECT_ONE_SHOT)
	get_tree().create_timer(5.0).timeout.connect(_on_menu_timeout)


func _on_join_rejected(reason: String) -> void:
	join_waiting = false
	_set_status(Locale.line(Game.lang, reason))
	Game.tower_join_error = ""


func _start_preview() -> void:
	join_waiting = false
	multiplayer.multiplayer_peer = null
	Game.tower = false
	Game.preview = true
	Game.is_server = false
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _on_tower_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_start_tower()


func _start_tower() -> void:
	join_waiting = false
	multiplayer.multiplayer_peer = null
	Game.begin_tower()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tower-level="):
			var parsed := int(arg.substr(14))
			if parsed >= 1:
				Game.tower_level = parsed
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _exit_tree() -> void:
	if Game.tower_rank_changed.is_connected(_refresh_rank):
		Game.tower_rank_changed.disconnect(_refresh_rank)
	if Game.join_rejected.is_connected(_on_join_rejected):
		Game.join_rejected.disconnect(_on_join_rejected)


func _on_menu_connected() -> void:
	if not join_waiting:
		return
	join_waiting = false
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _on_menu_failed() -> void:
	_stop_join("Servidor não encontrado")


func _on_menu_timeout() -> void:
	if not join_waiting:
		return
	var peer := multiplayer.multiplayer_peer
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_on_menu_connected()
		return
	_stop_join("Servidor não encontrado")


func _stop_join(message: String) -> void:
	join_waiting = false
	multiplayer.multiplayer_peer = null
	_set_status(message)


func _set_status(message: String) -> void:
	if message == "Servidor não encontrado":
		AudioDirector.play_ui("ui_fail")
	if status_label:
		status_label.text = message


func _select_faction(faction: String) -> void:
	AudioDirector.play_ui("ui_click")
	selected_faction = faction
	var parent := faction_button.get_parent()
	for child in parent.get_children():
		if child is Button:
			child.button_pressed = str(child.get_meta("faction")) == faction


func _select_class(class_code: String) -> void:
	AudioDirector.play_ui("ui_click")
	selected_class = class_code
	var parent := class_button.get_parent()
	for child in parent.get_children():
		if child is Button:
			child.button_pressed = str(child.get_meta("class")) == class_code
	evolution_picks.clear()
	if evolution_box != null:
		_fill_evolutions()


var evolution_box: VBoxContainer
var evolution_picks := {}
var evolution_buttons := {}


func _build_evolutions(box: VBoxContainer) -> void:
	evolution_box = VBoxContainer.new()
	evolution_box.add_theme_constant_override("separation", 4)
	box.add_child(evolution_box)
	_fill_evolutions()


func _fill_evolutions() -> void:
	if evolution_box == null:
		return
	for child in evolution_box.get_children():
		evolution_box.remove_child(child)
		child.free()
	evolution_buttons.clear()
	evolution_box.add_child(_field_label("Evolução"))
	var rows: Array = SkillData.evolution_rows(selected_class)
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var name := Label.new()
		name.text = str(row["name"])
		name.custom_minimum_size = Vector2(150, 0)
		name.add_theme_font_size_override("font_size", 13)
		name.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
		line.add_child(name)
		var buttons := {}
		for branch in row["branches"]:
			var button := Button.new()
			button.text = str(branch["label"])
			button.toggle_mode = true
			button.custom_minimum_size = Vector2(0, 28)
			button.pressed.connect(_pick_evolution.bind(str(row["key"]), str(branch["id"])))
			line.add_child(button)
			buttons[str(branch["id"])] = button
		evolution_buttons[str(row["key"])] = buttons
		evolution_box.add_child(line)
	evolution_box.visible = not rows.is_empty()


func _pick_evolution(skill_key: String, branch: String) -> void:
	if str(evolution_picks.get(skill_key, "")) == branch:
		evolution_picks.erase(skill_key)
	else:
		evolution_picks[skill_key] = branch
	_refresh_evolution_buttons()


func _refresh_evolution_buttons() -> void:
	for skill_key in evolution_buttons:
		var buttons: Dictionary = evolution_buttons[skill_key]
		var picked := str(evolution_picks.get(skill_key, ""))
		for branch_id in buttons:
			(buttons[branch_id] as Button).button_pressed = str(branch_id) == picked


func _evolution_string() -> String:
	var parts: PackedStringArray = []
	for skill_key in evolution_picks:
		var branch := str(evolution_picks[skill_key])
		if not branch.is_empty():
			parts.append("%s=%s" % [skill_key, branch])
	return ",".join(parts)
