extends Node
## Entry scene: name + faction + address, then "Entrar" (client) or
## "Criar servidor". Headless modes:
##   godot --headless -- --server            -> server, no window
##   godot --headless -- --client --autotest -> selftest client

const BLUE := Color(0.25, 0.5, 1.0)
const RED := Color(0.9, 0.25, 0.2)
const PANEL := Color(0.07, 0.07, 0.09, 0.9)

var name_edit: LineEdit
var address_edit: LineEdit
var faction_button: Button
var status_label: Label
var selected_faction := "aethor"
var join_waiting := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Game.autotest = "--autotest" in args
	if "--server" in args:
		_start_server()
		return
	if "--preview" in args:
		_start_preview()
		return
	if "--client" in args:
		var address := "127.0.0.1"
		for arg in args:
			if arg.begins_with("--address="):
				address = arg.substr(10)
		_join(address)
		return
	_build_menu()


func _start_server() -> void:
	var err := Game.start_server()
	if err != OK:
		print("[menu] could not start server: %s" % err)
		get_tree().quit(1)
		return
	# Deferred: changing scenes from inside _ready makes the tree busy.
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _join(address: String) -> void:
	Game.my_name = "Ralph" if Game.my_name.is_empty() else Game.my_name
	var err := Game.start_client(address)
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

	var panel := PanelContainer.new()
	panel.position = Vector2(440, 90)
	panel.custom_minimum_size = Vector2(400, 520)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(16)
	style.set_border_width_all(1)
	style.border_color = Color(0.9, 0.9, 0.95, 0.2)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)

	var title := Label.new()
	title.text = "LiberEther MMO"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Guerra de Nações — marco 1"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	box.add_child(_field_label("Seu nome"))
	name_edit = LineEdit.new()
	name_edit.text = "Ralph"
	name_edit.custom_minimum_size = Vector2(0, 34)
	box.add_child(name_edit)

	box.add_child(_field_label("Reino"))
	var factions := HBoxContainer.new()
	factions.alignment = BoxContainer.ALIGNMENT_CENTER
	factions.add_theme_constant_override("separation", 10)
	var aethor := Button.new()
	aethor.text = "Reino de Aethor"
	faction_button = aethor
	aethor.toggle_mode = true
	aethor.button_pressed = true
	aethor.modulate = Color(0.55, 0.75, 1.0)
	aethor.pressed.connect(func() -> void: _select_faction("aethor"))
	factions.add_child(aethor)
	var drakhar := Button.new()
	drakhar.text = "Reino de Drakhar"
	drakhar.toggle_mode = true
	drakhar.modulate = Color(0.75, 0.45, 0.42)
	drakhar.pressed.connect(func() -> void: _select_faction("drakhar"))
	factions.add_child(drakhar)
	box.add_child(factions)

	box.add_child(_field_label("Endereço do servidor"))
	address_edit = LineEdit.new()
	address_edit.text = "127.0.0.1"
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
	serve.pressed.connect(func() -> void: _start_server())
	box.add_child(serve)

	var preview := Button.new()
	preview.text = "Ver o campo"
	preview.custom_minimum_size = Vector2(0, 40)
	preview.pressed.connect(_on_preview_pressed)
	box.add_child(preview)

	var hint := Label.new()
	hint.text = "Servidor sem janela: godot --headless -- --server"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.55, 0.6, 0.7))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	box.add_child(status_label)

	panel.add_child(box)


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


func _on_preview_pressed() -> void:
	_remember_player()
	_start_preview()


func _start_preview() -> void:
	join_waiting = false
	multiplayer.multiplayer_peer = null
	Game.preview = true
	Game.is_server = false
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _on_join_pressed() -> void:
	_remember_player()
	Game.preview = false
	var address := address_edit.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	var err := Game.start_client(address)
	if err != OK:
		_set_status("Servidor não encontrado")
		return
	join_waiting = true
	_set_status("Conectando…")
	multiplayer.connected_to_server.connect(_on_menu_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_on_menu_failed, CONNECT_ONE_SHOT)
	get_tree().create_timer(5.0).timeout.connect(_on_menu_timeout)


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
	if status_label:
		status_label.text = message


func _select_faction(faction: String) -> void:
	selected_faction = faction
	var parent := faction_button.get_parent()
	for i in parent.get_child_count():
		var child := parent.get_child(i)
		if child is Button:
			child.button_pressed = (i == 0) == (faction == "aethor")
