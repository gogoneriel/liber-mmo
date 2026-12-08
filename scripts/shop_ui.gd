extends Control
## The Alquimista's counter. E opens it within reach. Buying spends session
## Ouro and drops the first bottle of a new kind onto keys 8, 9, 0, then 7.


const REACH := 2.5
const PANEL := Color(0.07, 0.07, 0.09, 0.94)
const PANEL_LINE := Color(0.9, 0.9, 0.95, 0.28)
const GOLD := Color(1.0, 0.85, 0.4)
const KEYS := ["8", "9", "0", "7"]

var _panel: PanelContainer
var _prompt: Label
var _rows: VBoxContainer
var _gold: Label
var _hint: Label
var _slots: Array = []
var _open := false
var _selected := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 18)
	_prompt.add_theme_color_override("font_color", GOLD)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt)
	_build_panel()
	if not Game.wallet_changed.is_connected(_rebuild):
		Game.wallet_changed.connect(_rebuild)
	_rebuild()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.custom_minimum_size = Vector2(640, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = PANEL_LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "Alquimista"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	box.add_child(title)
	_gold = Label.new()
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gold.add_theme_font_size_override("font_size", 16)
	box.add_child(_gold)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	box.add_child(_rows)
	var shortcuts := Label.new()
	shortcuts.text = Locale.line(Game.lang, "shop_shortcuts")
	shortcuts.add_theme_color_override("font_color", GOLD)
	box.add_child(shortcuts)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	for i in KEYS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(120, 42)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select_slot.bind(i))
		strip.add_child(button)
		_slots.append(button)
	box.add_child(strip)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	var clear := Button.new()
	clear.text = Locale.line(Game.lang, "shop_clear")
	clear.focus_mode = Control.FOCUS_NONE
	clear.pressed.connect(_clear_selected)
	tools.add_child(clear)
	var close := Button.new()
	close.text = Locale.line(Game.lang, "shop_close")
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_shop)
	tools.add_child(close)
	box.add_child(tools)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.86))
	box.add_child(_hint)
	_panel.add_child(box)
	add_child(_panel)


func _process(_delta: float) -> void:
	if not Game.tower or Game.tower_hold:
		_prompt.visible = false
		if _open:
			close_shop()
		return
	var near := _near_shop()
	_prompt.visible = near and not _open
	_prompt.text = Locale.line(Game.lang, "shop_prompt")
	if not near and _open:
		close_shop()
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	_prompt.position = Vector2((view.x - 280.0) * 0.5, view.y - 150.0)
	_prompt.size = Vector2(280, 28)
	var panel_size := _panel.get_combined_minimum_size()
	var max_h := view.y - 120.0
	if panel_size.y > max_h:
		panel_size.y = max_h
	_panel.size = panel_size
	_panel.position = (view - panel_size) * 0.5


func _near_shop() -> bool:
	var keeper := get_tree().get_first_node_in_group("shopkeeper")
	var pawn := _local_pawn()
	if keeper == null or pawn == null:
		return false
	return Vector2(pawn.position.x - keeper.position.x, pawn.position.z - keeper.position.z).length() <= REACH


func _local_pawn() -> Node:
	for node in get_tree().get_nodes_in_group("players"):
		if node.get("arm") != null:
			return node
	return null


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or (event as InputEventKey).echo:
		return
	var key := event as InputEventKey
	if not key.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		return
	if key.keycode == KEY_E and _near_shop() and not Game.tower_hold:
		if _open:
			close_shop()
		else:
			open_shop()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and _open:
		close_shop()
		get_viewport().set_input_as_handled()


func open_shop() -> void:
	_open = true
	_panel.visible = true
	_selected = 0 if _selected < 0 else _selected
	AudioDirector.play_ui("shop_open")
	_rebuild()


func close_shop() -> void:
	_open = false
	_panel.visible = false


func _select_slot(index: int) -> void:
	_selected = index
	_rebuild()


func _clear_selected() -> void:
	if _selected < 0:
		return
	Game.assign_potion(_selected, "")
	_rebuild()


func _put(sku: String) -> void:
	if _selected < 0:
		_hint.text = Locale.line(Game.lang, "shop_pick")
		return
	Game.assign_potion(_selected, sku)
	_rebuild()


func _buy(sku: String, count: int) -> void:
	var result := Game.buy_potion(sku, count)
	if result == "":
		AudioDirector.play_ui("shop_buy")
		_hint.text = ""
	else:
		AudioDirector.play_ui("ui_fail")
		_hint.text = Locale.line(Game.lang, "shop_poor")
	_rebuild()


func _rebuild() -> void:
	if _gold == null:
		return
	_gold.text = "%s  %d" % [Locale.line(Game.lang, "gold_name"), Game.gold]
	for child in _rows.get_children():
		child.queue_free()
	for id in PotionRules.ORDER:
		_rows.add_child(_sku_row(str(id)))
	for i in _slots.size():
		var button := _slots[i] as Button
		var sku := str(Game.potion_slots[i]) if i < Game.potion_slots.size() else ""
		var name := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", ""))) if PotionRules.known(sku) else "—"
		button.text = "%s   %s" % [KEYS[i], name]
		button.modulate = Color(1.0, 0.92, 0.55) if i == _selected else Color.WHITE
	if _hint.text.is_empty():
		_hint.text = Locale.line(Game.lang, "shop_pick")


func _sku_row(id: String) -> HBoxContainer:
	var row := PotionRules.sku(id)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := Label.new()
	name.text = Locale.line(Game.lang, str(row.get("name_key", "")))
	name.add_theme_font_size_override("font_size", 15)
	info.add_child(name)
	var effect := Label.new()
	var fmt := Locale.line(Game.lang, "effect_hp" if str(row["kind"]) == "hp" else "effect_mp")
	effect.text = fmt % int(row["pct"])
	effect.add_theme_font_size_override("font_size", 12)
	effect.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9))
	info.add_child(effect)
	var owned := Label.new()
	owned.text = "%s  %d" % [Locale.line(Game.lang, "shop_owned"), int(Game.potions.get(id, 0))]
	owned.add_theme_font_size_override("font_size", 11)
	owned.add_theme_color_override("font_color", GOLD)
	info.add_child(owned)
	line.add_child(info)
	var put := Button.new()
	put.text = Locale.line(Game.lang, "shop_put")
	put.focus_mode = Control.FOCUS_NONE
	put.pressed.connect(_put.bind(id))
	line.add_child(put)
	for count in GoldRules.BUNDLE_COUNTS:
		var price := GoldRules.bundle_price(int(row["price"]), int(count))
		var button := Button.new()
		button.text = "x%d  %d" % [int(count), price]
		button.custom_minimum_size = Vector2(78, 32)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_buy.bind(id, int(count)))
		line.add_child(button)
	return line
