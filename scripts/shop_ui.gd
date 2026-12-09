extends Control
## The Alquimista's dark-fantasy counter. E opens it within reach. Buying
## spends session Ouro and drops the first bottle of a new kind onto keys
## 8, 9, 0, then 7.


const REACH := 2.5
const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT
const KEYS := ["8", "9", "0", "7"]

var _backdrop: ColorRect
var _panel: PanelContainer
var _prompt_pill: PanelContainer
var _prompt: Label
var _rows: VBoxContainer
var _gold: Label
var _hint: Label
var _slots: Array = []
var _open := false
var _selected := -1
var _hint_color := MenuTheme.TEXT_MUTED


class _PotionIcon extends Control:
	var kind := "hp"
	var mini_icon := false

	func _init(p_kind: String = "hp", p_mini: bool = false) -> void:
		kind = p_kind
		mini_icon = p_mini
		custom_minimum_size = Vector2(28, 28) if mini_icon else Vector2(54, 54)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var is_hp := kind == "hp"
		var liquid := Color(0.92, 0.16, 0.24, 0.96) if is_hp else Color(0.18, 0.52, 0.98, 0.96)
		var liquid_hi := Color(1.0, 0.55, 0.52, 0.9) if is_hp else Color(0.58, 0.85, 1.0, 0.9)
		var glow := Color(liquid.r, liquid.g, liquid.b, 0.22)
		var bulb_y := h * 0.63
		var bulb_r := minf(w, h) * 0.31
		# Soft arcane aura behind the vial.
		draw_circle(Vector2(cx, bulb_y), bulb_r * 1.38, glow)
		# Cork stopper.
		var cork_w := bulb_r * 0.56
		var cork_h := bulb_r * 0.34
		draw_rect(Rect2(cx - cork_w * 0.5, h * 0.11, cork_w, cork_h), Color(0.62, 0.44, 0.24, 1.0), true)
		# Glass neck & collar rim.
		var neck_w := bulb_r * 0.68
		draw_rect(Rect2(cx - neck_w * 0.5, h * 0.21, neck_w, h * 0.18), Color(0.75, 0.85, 0.95, 0.28), true)
		draw_rect(Rect2(cx - neck_w * 0.72, h * 0.21, neck_w * 1.44, maxf(2.0, h * 0.05)), Color(0.95, 0.84, 0.52, 0.88), true)
		# Glass flask body.
		draw_circle(Vector2(cx, bulb_y), bulb_r, Color(0.12, 0.16, 0.24, 0.82))
		# Glowing elixir fill.
		draw_circle(Vector2(cx, bulb_y + bulb_r * 0.1), bulb_r * 0.82, liquid)
		draw_circle(Vector2(cx - bulb_r * 0.22, bulb_y - bulb_r * 0.12), bulb_r * 0.32, liquid_hi)
		# Glass outline & bright specular highlight.
		draw_arc(Vector2(cx, bulb_y), bulb_r, 0.0, TAU, 28, Color(0.88, 0.93, 1.0, 0.68), maxf(1.2, w * 0.032), true)
		draw_arc(Vector2(cx, bulb_y), bulb_r * 0.76, PI * 1.08, PI * 1.52, 12, Color(1.0, 1.0, 1.0, 0.72), maxf(1.2, w * 0.032), true)


class _CoinIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(20, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		draw_circle(c, r, Color(0.96, 0.76, 0.24, 1.0))
		draw_arc(c, r, 0.0, TAU, 24, Color(1.0, 0.93, 0.58, 1.0), 1.8, true)
		draw_arc(c, r * 0.62, 0.0, TAU, 18, Color(0.68, 0.48, 0.12, 0.85), 1.2, true)
		draw_circle(c + Vector2(-r * 0.24, -r * 0.24), r * 0.18, Color(1.0, 0.98, 0.85, 0.85))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_prompt()
	_build_backdrop()
	_build_panel()
	if not Game.wallet_changed.is_connected(_rebuild):
		Game.wallet_changed.connect(_rebuild)
	_rebuild()


func _exit_tree() -> void:
	if _open:
		Game.ui_modal_open = false


func _build_prompt() -> void:
	_prompt_pill = PanelContainer.new()
	_prompt_pill.visible = false
	_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.07, 0.11, 0.92),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.75),
		10, 1, 14, 6
	))
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 15)
	_prompt.add_theme_color_override("font_color", GOLD_BRIGHT)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.add_child(_prompt)
	add_child(_prompt_pill)


func _build_backdrop() -> void:
	_backdrop = ColorRect.new()
	_backdrop.visible = false
	_backdrop.color = Color(0.02, 0.024, 0.042, 0.56)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			close_shop()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.custom_minimum_size = Vector2(740, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.058, 0.068, 0.105, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.72),
		14, 2, 22, 18
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.62)
	frame.shadow_size = 20
	frame.shadow_offset = Vector2(0, 8)
	_panel.add_theme_stylebox_override("panel", frame)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)

	# --- Header: emblem + title on left, Gold purse + close on right ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER

	var crest := _PotionIcon.new("hp", true)
	crest.custom_minimum_size = Vector2(34, 34)
	header.add_child(crest)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	var title := Label.new()
	title.text = "Alquimista"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GOLD_BRIGHT)
	title_col.add_child(title)
	var sub := Label.new()
	sub.text = "Torre Infinita  ·  Elixires & Suprimentos"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	title_col.add_child(sub)
	header.add_child(title_col)

	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.11, 0.095, 0.05, 0.94),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.65),
		10, 1, 12, 6
	))
	var purse_row := HBoxContainer.new()
	purse_row.add_theme_constant_override("separation", 6)
	purse_row.alignment = BoxContainer.ALIGNMENT_CENTER
	purse_row.add_child(_CoinIcon.new())
	_gold = Label.new()
	_gold.add_theme_font_size_override("font_size", 16)
	_gold.add_theme_color_override("font_color", GOLD_BRIGHT)
	purse_row.add_child(_gold)
	purse.add_child(purse_row)
	header.add_child(purse)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	x_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(x_btn, MenuTheme.TEXT_MUTED, 8, 6, 4)
	x_btn.pressed.connect(close_shop)
	header.add_child(x_btn)
	box.add_child(header)

	box.add_child(_divider())

	# --- Potion catalog rows ---
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 10)
	box.add_child(_rows)

	box.add_child(_divider())

	# --- Hotkey shortcut strip ---
	var shortcuts_hdr := HBoxContainer.new()
	shortcuts_hdr.add_theme_constant_override("separation", 8)
	var shortcuts := Label.new()
	shortcuts.text = Locale.line(Game.lang, "shop_shortcuts")
	shortcuts.add_theme_font_size_override("font_size", 14)
	shortcuts.add_theme_color_override("font_color", GOLD)
	shortcuts_hdr.add_child(shortcuts)
	var slots_note := Label.new()
	slots_note.text = "(8 · 9 · 0 · 7)"
	slots_note.add_theme_font_size_override("font_size", 12)
	slots_note.add_theme_color_override("font_color", MenuTheme.TEXT_SUBTLE)
	shortcuts_hdr.add_child(slots_note)
	box.add_child(shortcuts_hdr)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	for i in KEYS.size():
		var slot_btn := Button.new()
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.custom_minimum_size = Vector2(150, 58)
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(_select_slot.bind(i))
		strip.add_child(slot_btn)
		_slots.append(slot_btn)
	box.add_child(strip)

	# --- Footer: feedback toast + Clear / Close actions ---
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER

	_hint = Label.new()
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	footer.add_child(_hint)

	var clear := Button.new()
	clear.text = Locale.line(Game.lang, "shop_clear")
	clear.custom_minimum_size = Vector2(96, 36)
	clear.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(clear, MenuTheme.DANGER, 8, 12, 6)
	clear.pressed.connect(_clear_selected)
	footer.add_child(clear)

	var close := Button.new()
	close.text = Locale.line(Game.lang, "shop_close") + " (Esc)"
	close.custom_minimum_size = Vector2(120, 36)
	close.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close, GOLD, 8, 14, 6)
	close.pressed.connect(close_shop)
	footer.add_child(close)
	box.add_child(footer)

	_panel.add_child(box)
	add_child(_panel)


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.24)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _process(_delta: float) -> void:
	if not Game.tower or Game.tower_hold:
		_prompt_pill.visible = false
		if _open:
			close_shop()
		return
	var near := _near_shop()
	_prompt_pill.visible = near and not _open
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
	var psize := _prompt_pill.get_combined_minimum_size()
	_prompt_pill.size = Vector2(maxf(200.0, psize.x), psize.y)
	_prompt_pill.position = Vector2((view.x - _prompt_pill.size.x) * 0.5, view.y - 156.0)
	var panel_size := _panel.get_combined_minimum_size()
	panel_size.x = minf(maxf(panel_size.x, 740.0), view.x - 40.0)
	var max_h := view.y - 100.0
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
	Game.ui_modal_open = true
	_backdrop.visible = true
	_panel.visible = true
	_selected = 0 if _selected < 0 else _selected
	_hint_color = MenuTheme.TEXT_MUTED
	_hint.text = Locale.line(Game.lang, "shop_pick")
	AudioDirector.play_ui("shop_open")
	_rebuild()


func close_shop() -> void:
	_open = false
	Game.ui_modal_open = false
	_backdrop.visible = false
	_panel.visible = false


func _select_slot(index: int) -> void:
	_selected = index
	_hint_color = MenuTheme.TEXT_MUTED
	_hint.text = "%s [%s]" % [Locale.line(Game.lang, "shop_shortcuts"), KEYS[index]]
	_rebuild()


func _clear_selected() -> void:
	if _selected < 0:
		return
	Game.assign_potion(_selected, "")
	_hint_color = MenuTheme.TEXT_MUTED
	_hint.text = Locale.line(Game.lang, "shop_pick")
	_rebuild()


func _put(sku: String) -> void:
	if _selected < 0:
		_hint_color = GOLD
		_hint.text = Locale.line(Game.lang, "shop_pick")
		return
	Game.assign_potion(_selected, sku)
	var pname := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", "")))
	_hint_color = MenuTheme.SUCCESS
	_hint.text = "%s  →  [%s]" % [pname, KEYS[_selected]]
	_rebuild()


func _buy(sku: String, count: int) -> void:
	var result := Game.buy_potion(sku, count)
	if result == "":
		AudioDirector.play_ui("shop_buy")
		var pname := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", "")))
		_hint_color = MenuTheme.SUCCESS
		_hint.text = "+%d  %s" % [count, pname]
	else:
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		_hint.text = Locale.line(Game.lang, "shop_poor")
	_rebuild()


func _rebuild() -> void:
	if _gold == null:
		return
	_gold.text = "%s  %d" % [Locale.line(Game.lang, "gold_name"), Game.gold]
	for child in _rows.get_children():
		child.queue_free()
	for id in PotionRules.ORDER:
		_rows.add_child(_sku_card(str(id)))
	for i in _slots.size():
		var button := _slots[i] as Button
		var sku := str(Game.potion_slots[i]) if i < Game.potion_slots.size() else ""
		var has_sku := PotionRules.known(sku)
		var pname := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", ""))) if has_sku else "—"
		var qty := int(Game.potions.get(sku, 0)) if has_sku else 0
		var qty_suffix := "  ×%d" % qty if has_sku else ""
		button.text = "[%s]\n%s%s" % [KEYS[i], pname, qty_suffix]
		var selected := i == _selected
		var accent := GOLD_BRIGHT if selected else (MenuTheme.HP_RED if has_sku else MenuTheme.TEXT_SUBTLE)
		MenuTheme.apply_button(button, accent, 10, 10, 8)
		if selected:
			var sel_box := MenuTheme.flat_box(
				Color(0.18, 0.145, 0.06, 0.96),
				GOLD_BRIGHT,
				10, 2, 10, 8
			)
			button.add_theme_stylebox_override("normal", sel_box)
			button.add_theme_color_override("font_color", GOLD_BRIGHT)
	_hint.add_theme_color_override("font_color", _hint_color)
	if _hint.text.is_empty():
		_hint.text = Locale.line(Game.lang, "shop_pick")


func _sku_card(id: String) -> PanelContainer:
	var row := PotionRules.sku(id)
	var is_hp := str(row.get("kind", "hp")) == "hp"
	var accent := MenuTheme.HP_RED if is_hp else MenuTheme.MP_BLUE

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.082, 0.094, 0.142, 0.96),
		Color(accent.r, accent.g, accent.b, 0.45),
		12, 1, 14, 12
	))

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.alignment = BoxContainer.ALIGNMENT_CENTER

	# Drawn glowing potion vial inside an icon frame.
	var icon_frame := PanelContainer.new()
	icon_frame.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.048, 0.055, 0.088, 0.96),
		Color(accent.r, accent.g, accent.b, 0.55),
		10, 1, 4, 4
	))
	icon_frame.add_child(_PotionIcon.new(str(row.get("kind", "hp")), false))
	line.add_child(icon_frame)

	# Clear, unclipped item info block.
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)

	var name_lbl := Label.new()
	name_lbl.text = Locale.line(Game.lang, str(row.get("name_key", "")))
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	info.add_child(name_lbl)

	var effect := Label.new()
	var fmt := Locale.line(Game.lang, "effect_hp" if is_hp else "effect_mp")
	effect.text = fmt % int(row["pct"])
	effect.add_theme_font_size_override("font_size", 13)
	effect.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	info.add_child(effect)

	var owned_row := HBoxContainer.new()
	owned_row.add_theme_constant_override("separation", 6)
	var owned_pill := PanelContainer.new()
	owned_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.11, 0.095, 0.05, 0.85),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.45),
		6, 1, 8, 2
	))
	var owned := Label.new()
	owned.text = "%s: %d" % [Locale.line(Game.lang, "shop_owned"), int(Game.potions.get(id, 0))]
	owned.add_theme_font_size_override("font_size", 12)
	owned.add_theme_color_override("font_color", GOLD_BRIGHT)
	owned_pill.add_child(owned)
	owned_row.add_child(owned_pill)
	info.add_child(owned_row)
	line.add_child(info)

	# Equip button.
	var put := Button.new()
	put.text = Locale.line(Game.lang, "shop_put")
	put.custom_minimum_size = Vector2(114, 48)
	put.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(put, Color(0.55, 0.78, 1.0), 9, 10, 8)
	put.pressed.connect(_put.bind(id))
	line.add_child(put)

	# Purchase bundle buttons (x1, x5, x10).
	for count in GoldRules.BUNDLE_COUNTS:
		var c := int(count)
		var price := GoldRules.bundle_price(int(row["price"]), c)
		var affordable := Game.gold >= price
		var button := Button.new()
		button.text = "×%d\n%d %s" % [c, price, Locale.line(Game.lang, "gold_name")]
		button.custom_minimum_size = Vector2(92, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = not affordable
		var b_accent := GOLD_BRIGHT if c >= 10 else (GOLD if c >= 5 else Color(0.85, 0.88, 0.96))
		MenuTheme.apply_button(button, b_accent, 9, 8, 6)
		if affordable and c >= 5:
			button.add_theme_color_override("font_color", GOLD_BRIGHT)
		button.pressed.connect(_buy.bind(id, c))
		line.add_child(button)

	card.add_child(line)
	return card
