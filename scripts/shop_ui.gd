extends Control
## The Alquimista's 3-tab dark-fantasy sanctuary modal:
##   1. Potions (all 6 HP/MP tiers, x1/x5/x10 bundles, hotkeys 8 · 9 · 0 · 7)
##   2. Ethereum Knowledge Quest (repeatable 10 ETH Shards -> +0 ETH Relic,
##      SLETH Safeguard Seal stand-in, Equipped & Spare Relics bag)
##   3. Refine & Element (+0..+20 high-stakes refining with SLETH Safeguard
##      toggle on +13..+20, and +7 elemental awakening for Fire/Ice/Lightning/Ether)

const REACH := 2.6
const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT
const KEYS := ["8", "9", "0", "7"]

var _backdrop: ColorRect
var _panel: PanelContainer
var _prompt_pill: PanelContainer
var _prompt: Label
var _gold: Label
var _shards_lbl: Label
var _safeguard_lbl: Label
var _sync_btn: Button
var _hint: Label
var _clear_btn: Button
var _tab_buttons := {}
var _tab_scroll: ScrollContainer
var _tab_body: VBoxContainer
var _hotbar_wrap: VBoxContainer
var _slots: Array = []

var _open := false
var _active_tab := "potions"
var _selected := 0
var _hint_color := MenuTheme.TEXT_MUTED


class _PotionIcon extends Control:
	var kind := "hp"
	var tier := 1
	var mini_icon := false

	func _init(p_kind: String = "hp", p_mini: bool = false, p_tier: int = 1) -> void:
		kind = p_kind
		mini_icon = p_mini
		tier = clampi(p_tier, 1, 3)
		custom_minimum_size = Vector2(28, 28) if mini_icon else Vector2(48, 48)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var is_hp := kind == "hp"
		var liquid := Color(0.92, 0.16, 0.24, 0.96) if is_hp else Color(0.18, 0.52, 0.98, 0.96)
		var liquid_hi := Color(1.0, 0.55, 0.52, 0.9) if is_hp else Color(0.58, 0.85, 1.0, 0.9)
		var glow := Color(liquid.r, liquid.g, liquid.b, 0.22 + 0.08 * float(tier - 1))
		var bulb_y := h * 0.63
		var bulb_r := minf(w, h) * 0.31
		draw_circle(Vector2(cx, bulb_y), bulb_r * 1.38, glow)
		var cork_w := bulb_r * 0.56
		var cork_h := bulb_r * 0.34
		draw_rect(Rect2(cx - cork_w * 0.5, h * 0.11, cork_w, cork_h), Color(0.62, 0.44, 0.24, 1.0), true)
		var neck_w := bulb_r * 0.68
		draw_rect(Rect2(cx - neck_w * 0.5, h * 0.21, neck_w, h * 0.18), Color(0.75, 0.85, 0.95, 0.28), true)
		draw_rect(Rect2(cx - neck_w * 0.72, h * 0.21, neck_w * 1.44, maxf(2.0, h * 0.05)), Color(0.95, 0.84, 0.52, 0.88), true)
		draw_circle(Vector2(cx, bulb_y), bulb_r, Color(0.12, 0.16, 0.24, 0.82))
		draw_circle(Vector2(cx, bulb_y + bulb_r * 0.1), bulb_r * 0.82, liquid)
		draw_circle(Vector2(cx - bulb_r * 0.22, bulb_y - bulb_r * 0.12), bulb_r * 0.32, liquid_hi)
		draw_arc(Vector2(cx, bulb_y), bulb_r, 0.0, TAU, 28, Color(0.88, 0.93, 1.0, 0.68), maxf(1.2, w * 0.032), true)
		draw_arc(Vector2(cx, bulb_y), bulb_r * 0.76, PI * 1.08, PI * 1.52, 12, Color(1.0, 1.0, 1.0, 0.72), maxf(1.2, w * 0.032), true)
		if not mini_icon:
			for i in tier:
				draw_circle(Vector2(w - 7.0, 8.0 + float(i) * 7.0), 2.3, GOLD_BRIGHT)


class _CoinIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		draw_circle(c, r, Color(0.96, 0.76, 0.24, 1.0))
		draw_arc(c, r, 0.0, TAU, 24, Color(1.0, 0.93, 0.58, 1.0), 1.6, true)
		draw_arc(c, r * 0.62, 0.0, TAU, 18, Color(0.68, 0.48, 0.12, 0.85), 1.1, true)


class _EthIcon extends Control:
	var core_color := Color(0.42, 0.92, 1.0)
	var rim_color := Color(1.0, 0.86, 0.44)
	var icon_px := 20.0

	func _init(p_px: float = 20.0, p_core: Color = Color(0.42, 0.92, 1.0), p_rim: Color = Color(1.0, 0.86, 0.44)) -> void:
		icon_px = p_px
		core_color = p_core
		rim_color = p_rim
		custom_minimum_size = Vector2(p_px, p_px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var rx := size.x * 0.32
		var ry := size.y * 0.44
		draw_circle(c, minf(size.x, size.y) * 0.46, Color(core_color.r, core_color.g, core_color.b, 0.2))
		var top_poly := PackedVector2Array([
			c + Vector2(0.0, -ry),
			c + Vector2(rx, -ry * 0.08),
			c + Vector2(0.0, ry * 0.12),
			c + Vector2(-rx, -ry * 0.08),
		])
		draw_colored_polygon(top_poly, core_color.lerp(Color.WHITE, 0.28))
		var bot_poly := PackedVector2Array([
			c + Vector2(0.0, ry),
			c + Vector2(rx * 0.92, ry * 0.06),
			c + Vector2(0.0, ry * 0.24),
			c + Vector2(-rx * 0.92, ry * 0.06),
		])
		draw_colored_polygon(bot_poly, core_color.darkened(0.24))
		draw_polyline(top_poly + PackedVector2Array([top_poly[0]]), rim_color, maxf(1.2, icon_px * 0.04), true)
		draw_polyline(bot_poly + PackedVector2Array([bot_poly[0]]), rim_color, maxf(1.2, icon_px * 0.04), true)


func _ready() -> void:
	add_to_group("shop_ui")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_prompt()
	_build_backdrop()
	_build_panel()
	if not Game.wallet_changed.is_connected(_rebuild):
		Game.wallet_changed.connect(_rebuild)
	if not Game.eth_refine_feedback.is_connected(_on_refine_feedback):
		Game.eth_refine_feedback.connect(_on_refine_feedback)
	if not Game.wallet_nft_synced.is_connected(_on_wallet_nft_synced):
		Game.wallet_nft_synced.connect(_on_wallet_nft_synced)
	_rebuild()
	# Preview only: `-- --preview --shop-tab=quest` opens that tab for a screenshot.
	if Game.preview and not OS.has_feature("template"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--shop-tab="):
				open_shop.call_deferred(arg.substr(11))


func _exit_tree() -> void:
	if _open:
		Game.ui_modal_open = false
	if Game.wallet_changed.is_connected(_rebuild):
		Game.wallet_changed.disconnect(_rebuild)
	if Game.eth_refine_feedback.is_connected(_on_refine_feedback):
		Game.eth_refine_feedback.disconnect(_on_refine_feedback)
	if Game.wallet_nft_synced.is_connected(_on_wallet_nft_synced):
		Game.wallet_nft_synced.disconnect(_on_wallet_nft_synced)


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
	_backdrop.color = Color(0.02, 0.024, 0.042, 0.62)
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
	_panel.custom_minimum_size = Vector2(820, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.056, 0.066, 0.104, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.76),
		14, 2, 20, 16
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	frame.shadow_size = 24
	frame.shadow_offset = Vector2(0, 8)
	_panel.add_theme_stylebox_override("panel", frame)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)

	# --- Header: emblem + title on left, Gold / ETH Shards / Safeguards + close on right ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.alignment = BoxContainer.ALIGNMENT_CENTER

	var crest := _EthIcon.new(34.0, Color(0.45, 0.94, 1.0), GOLD_BRIGHT)
	header.add_child(crest)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	var title := Label.new()
	title.text = "Alquimista"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD_BRIGHT)
	title_col.add_child(title)
	var sub := Label.new()
	sub.text = Locale.line(Game.lang, "shop_sub")
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	title_col.add_child(sub)
	header.add_child(title_col)

	header.add_child(_currency_pill(_CoinIcon.new(), GOLD, "_gold"))
	header.add_child(_currency_pill(_EthIcon.new(18.0, Color(0.42, 0.94, 1.0), GOLD_BRIGHT), Color(0.45, 0.94, 1.0), "_shards_lbl"))
	header.add_child(_currency_pill(_EthIcon.new(18.0, Color(0.95, 0.72, 1.0), Color(0.7, 0.95, 1.0)), Color(0.86, 0.72, 1.0), "_safeguard_lbl"))

	_sync_btn = Button.new()
	_sync_btn.text = "Sincronizar" if Game.lang == "pt-BR" else "Sync"
	_sync_btn.custom_minimum_size = Vector2(96, 34)
	_sync_btn.focus_mode = Control.FOCUS_NONE
	_sync_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_sync_btn, Color(0.55, 0.95, 0.78), 8, 8, 4)
	_sync_btn.pressed.connect(_request_wallet_sync)
	header.add_child(_sync_btn)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	x_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(x_btn, MenuTheme.TEXT_MUTED, 8, 6, 4)
	x_btn.pressed.connect(close_shop)
	header.add_child(x_btn)
	box.add_child(header)

	# --- 3-Tab Strip ---
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	for spec in [
		{"id": "potions", "key": "shop_tab_potions"},
		{"id": "quest", "key": "shop_tab_quest"},
		{"id": "refine", "key": "shop_tab_refine"},
	]:
		var btn := Button.new()
		btn.text = Locale.line(Game.lang, str(spec["key"]))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(_select_tab.bind(str(spec["id"])))
		tab_row.add_child(btn)
		_tab_buttons[str(spec["id"])] = btn
	box.add_child(tab_row)
	box.add_child(_divider())

	# --- Scrollable Active Tab Body ---
	_tab_scroll = ScrollContainer.new()
	_tab_scroll.custom_minimum_size = Vector2(0, 390)
	_tab_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_body = VBoxContainer.new()
	_tab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_body.add_theme_constant_override("separation", 10)
	_tab_scroll.add_child(_tab_body)
	box.add_child(_tab_scroll)

	# --- Potion Hotkey Shortcut Strip (shown on Potions tab) ---
	_hotbar_wrap = VBoxContainer.new()
	_hotbar_wrap.add_theme_constant_override("separation", 8)
	_hotbar_wrap.add_child(_divider())
	var shortcuts_hdr := HBoxContainer.new()
	shortcuts_hdr.add_theme_constant_override("separation", 8)
	var shortcuts := Label.new()
	shortcuts.text = Locale.line(Game.lang, "shop_shortcuts")
	shortcuts.add_theme_font_size_override("font_size", 13)
	shortcuts.add_theme_color_override("font_color", GOLD)
	shortcuts_hdr.add_child(shortcuts)
	var slots_note := Label.new()
	slots_note.text = "(8 · 9 · 0 · 7)"
	slots_note.add_theme_font_size_override("font_size", 12)
	slots_note.add_theme_color_override("font_color", MenuTheme.TEXT_SUBTLE)
	shortcuts_hdr.add_child(slots_note)
	_hotbar_wrap.add_child(shortcuts_hdr)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	for i in KEYS.size():
		var slot_btn := Button.new()
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.custom_minimum_size = Vector2(140, 50)
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(_select_slot.bind(i))
		strip.add_child(slot_btn)
		_slots.append(slot_btn)
	_hotbar_wrap.add_child(strip)
	box.add_child(_hotbar_wrap)

	box.add_child(_divider())

	# --- Footer: feedback toast + Clear / Close actions ---
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER

	_hint = Label.new()
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	footer.add_child(_hint)

	_clear_btn = Button.new()
	_clear_btn.text = Locale.line(Game.lang, "shop_clear")
	_clear_btn.custom_minimum_size = Vector2(92, 34)
	_clear_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_clear_btn, MenuTheme.DANGER, 8, 10, 5)
	_clear_btn.pressed.connect(_clear_selected)
	footer.add_child(_clear_btn)

	var close := Button.new()
	close.text = Locale.line(Game.lang, "shop_close") + " (Esc)"
	close.custom_minimum_size = Vector2(118, 34)
	close.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close, GOLD, 8, 12, 5)
	close.pressed.connect(close_shop)
	footer.add_child(close)
	box.add_child(footer)

	_panel.add_child(box)
	add_child(_panel)


func _currency_pill(icon: Control, accent: Color, field_name: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.085, 0.092, 0.132, 0.95),
		Color(accent.r, accent.g, accent.b, 0.55),
		10, 1, 10, 5
	))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(icon)
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.25))
	row.add_child(lbl)
	pill.add_child(row)
	match field_name:
		"_gold":
			_gold = lbl
		"_shards_lbl":
			_shards_lbl = lbl
		"_safeguard_lbl":
			_safeguard_lbl = lbl
	return pill


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.24)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _process(_delta: float) -> void:
	var in_castle := Game.is_peacetime_castle()
	var in_dungeon := Game.is_in_dungeon_zone()
	var active := (Game.tower and not Game.tower_hold) or in_castle or in_dungeon
	if not active:
		_prompt_pill.visible = false
		if _open:
			close_shop()
		return
	var near := _near_shop()
	# In Castle Main Square, CastleNpcUI owns the unified E-key prompt pill.
	_prompt_pill.visible = near and not _open and not in_castle
	_prompt.text = Locale.line(Game.lang, "shop_prompt")
	if not near and _open and not in_castle:
		close_shop()
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	var psize := _prompt_pill.get_combined_minimum_size()
	_prompt_pill.size = Vector2(maxf(220.0, psize.x), psize.y)
	_prompt_pill.position = Vector2((view.x - _prompt_pill.size.x) * 0.5, view.y - 156.0)
	var panel_w := minf(840.0, view.x - 40.0)
	var max_h := minf(700.0, view.y - 80.0)
	var scroll_h := clampf(max_h - (265.0 if _active_tab == "potions" else 185.0), 220.0, 440.0)
	if _tab_scroll != null:
		_tab_scroll.custom_minimum_size = Vector2(0, scroll_h)
	var panel_size := _panel.get_combined_minimum_size()
	panel_size.x = maxf(panel_w, minf(panel_size.x, view.x - 40.0))
	panel_size.y = minf(panel_size.y, max_h)
	_panel.size = panel_size
	_panel.position = (view - panel_size) * 0.5


func _near_shop() -> bool:
	var pawn := _local_pawn()
	if pawn == null:
		return false
	for keeper in get_tree().get_nodes_in_group("shopkeeper"):
		if keeper == null or not is_instance_valid(keeper):
			continue
		if absf(pawn.position.y - keeper.position.y) > 25.0:
			continue
		if Vector2(pawn.position.x - keeper.position.x, pawn.position.z - keeper.position.z).length() <= REACH:
			return true
	return false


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
	if key.keycode == KEY_E and _near_shop() and not Game.tower_hold and not Game.is_peacetime_castle():
		if _open:
			close_shop()
		else:
			open_shop()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and _open:
		close_shop()
		get_viewport().set_input_as_handled()


func open_shop(tab_name: String = "") -> void:
	_open = true
	if not tab_name.is_empty():
		_active_tab = tab_name
	Game.ui_modal_open = true
	_backdrop.visible = true
	_panel.visible = true
	_selected = 0 if _selected < 0 else _selected
	_hint_color = MenuTheme.TEXT_MUTED
	_hint.text = Locale.line(Game.lang, "shop_pick")
	AudioDirector.play_ui("shop_open")
	Game.request_wallet_sync(false)
	_rebuild()


func close_shop() -> void:
	_open = false
	Game.ui_modal_open = false
	_backdrop.visible = false
	_panel.visible = false


func _select_tab(tab_id: String) -> void:
	if _active_tab == tab_id:
		return
	_active_tab = tab_id
	AudioDirector.play_ui("ui_click")
	_rebuild()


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


func _forge_eth() -> void:
	var err := Game.forge_eth_relic()
	if err == "":
		AudioDirector.play_ui("floor_reward")
		_hint_color = MenuTheme.SUCCESS
		_hint.text = Locale.line(Game.lang, "eth_forge_ok")
	else:
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		match err:
			"shards":
				_hint.text = Locale.line(Game.lang, "eth_forge_need_shards")
			"bag_full":
				_hint.text = Locale.line(Game.lang, "eth_forge_bag_full")
			_:
				_hint.text = Locale.line(Game.lang, "shop_poor")
	_rebuild()


func _claim_daily() -> void:
	var err := Game.claim_daily_quest()
	if err == "":
		AudioDirector.play_ui("floor_reward")
		_hint_color = MenuTheme.SUCCESS
		_hint.text = Locale.line(Game.lang, "daily_ok")
	else:
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		match err:
			"shards":
				_hint.text = Locale.line(Game.lang, "eth_forge_need_shards")
			"bag_full":
				_hint.text = Locale.line(Game.lang, "eth_forge_bag_full")
			"claimed":
				_hint.text = Locale.line(Game.lang, "daily_claimed")
			_:
				_hint.text = Locale.line(Game.lang, "shop_poor")
	_rebuild()


func _equip_spare(index: int) -> void:
	Game.equip_eth_relic(index)
	AudioDirector.play_ui("ui_confirm")
	_hint_color = MenuTheme.SUCCESS
	_hint.text = Locale.line(Game.lang, "eth_equipped_tag")
	_rebuild()


func _open_wallet_forge(token_id: String = "") -> void:
	AudioDirector.play_ui("ui_confirm")
	var opened := WalletLink.open_forge(token_id, Game.auth_wallet)
	var url := str(opened.get("url", Game.WALLET_FORGE_URL))
	DisplayServer.clipboard_set(url)
	if bool(opened.get("ok", false)):
		_hint_color = Color(0.76, 0.94, 0.80)
		_hint.text = (
			"Abrindo LiberWallet no navegador… (link também copiado)" if Game.lang == "pt-BR"
			else "Opening LiberWallet in your browser… (link also copied)"
		)
	else:
		_hint_color = Color(0.86, 0.72, 1.0)
		_hint.text = (
			"Link copiado! Abra no navegador: %s" if Game.lang == "pt-BR"
			else "Link copied! Open in browser: %s"
		) % url
	_rebuild()


func _do_refine() -> void:
	var err := Game.refine_eth_relic(false)
	if err != "":
		if err == "wallet_only":
			_open_wallet_forge(str(Game.eth_equipped.get("token_id", "")))
			return
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		match err:
			"shards":
				_hint.text = Locale.line(Game.lang, "eth_forge_need_shards")
			"poor", "gold":
				_hint.text = Locale.line(Game.lang, "shop_poor")
			_:
				_hint.text = Locale.line(Game.lang, "eth_none_equipped")
		_rebuild()


func _on_refine_feedback(outcome: String, from_refine: int, to_refine: int) -> void:
	match outcome:
		"awakened":
			AudioDirector.play_ui("floor_reward")
			_hint_color = MenuTheme.SUCCESS
			_hint.text = Locale.line(Game.lang, "eth_refine_awakened") % to_refine
		"success":
			AudioDirector.play_ui("floor_reward")
			_hint_color = MenuTheme.SUCCESS
			if from_refine < EthRelicRules.ELEMENTAL_MIN_REFINE and to_refine >= EthRelicRules.ELEMENTAL_MIN_REFINE:
				_hint.text = Locale.line(Game.lang, "eth_refine_awakened") % to_refine
			else:
				_hint.text = Locale.line(Game.lang, "eth_refine_ok") % to_refine
		"protected":
			AudioDirector.play_ui("ui_confirm")
			_hint_color = Color(0.75, 0.85, 1.0)
			_hint.text = Locale.line(Game.lang, "eth_refine_protected") % to_refine
		"broken":
			AudioDirector.play_ui("ui_fail")
			_hint_color = MenuTheme.DANGER
			_hint.text = Locale.line(Game.lang, "eth_refine_broken")
	_rebuild()


func _choose_element(elem: String) -> void:
	var err := Game.set_eth_element(elem)
	if err == "":
		AudioDirector.play_ui("floor_reward")
		_hint_color = Color(0.55, 0.95, 1.0)
		_hint.text = Locale.line(Game.lang, "eth_elem_set_ok") % Locale.line(Game.lang, "eth_elem_" + elem)
	else:
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		if err == "onchain_fixed":
			_hint.text = (
				"O elemento de uma NFT onchain é fixado permanentemente na Arbitrum ao atingir +7." if Game.lang == "pt-BR"
				else "An onchain NFT's element is permanently sealed on Arbitrum upon reaching +7."
			)
		else:
			_hint.text = Locale.line(Game.lang, "eth_forge_need_shards" if err == "shards" else "shop_poor")
	_rebuild()


func _request_wallet_sync() -> void:
	AudioDirector.play_ui("ui_click")
	var is_pt := Game.lang == "pt-BR"
	if Game.request_wallet_sync(true):
		_hint_color = Color(0.58, 0.96, 0.80)
		_hint.text = "Sincronizando saldo sLETH e NFTs com a LiberWallet…" if is_pt else "Syncing sLETH balance & NFTs with LiberWallet…"
	else:
		_hint_color = MenuTheme.TEXT_MUTED
		_hint.text = _sync_status_line()
	_rebuild()


func _on_wallet_nft_synced(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", ""))
	if kind.is_empty():
		return
	var is_pt := Game.lang == "pt-BR"
	var new_r := int(ev.get("new_refine", 0))
	var tid := str(ev.get("token_id", ""))
	var el := str(ev.get("element", ""))
	var el_suffix := (" · " + Locale.line(Game.lang, "eth_elem_" + el)) if not el.is_empty() else ""
	_hint_color = MenuTheme.SUCCESS if kind != "removed" else Color(0.95, 0.80, 0.55)
	if kind == "removed":
		_hint.text = "NFT desbloqueada para sua LiberWallet." if is_pt else "NFT unlocked to your LiberWallet."
	else:
		_hint.text = (
			"LiberWallet sincronizada! Relíquia ETH +%d%s · NFT #%s ativa." if is_pt
			else "LiberWallet synced! ETH Relic +%d%s · NFT #%s active."
		) % [new_r, el_suffix, tid]
	_rebuild()


func _sync_status_line() -> String:
	var is_pt := Game.lang == "pt-BR"
	if Game.preview or Game.auth_wallet.is_empty():
		return "Modo offline — conecte via LiberPass para sincronizar NFTs da Arbitrum." if is_pt else "Offline mode — sign in with LiberPass to sync Arbitrum NFTs."
	if Game.wallet_sync_pending:
		return "Sincronizando com a LiberWallet (Arbitrum One)…" if is_pt else "Syncing with LiberWallet (Arbitrum One)…"
	if Game.wallet_nfts_synced_at <= 0:
		return "Auto-sync ativo · clique em Sincronizar ou volte da LiberWallet (Alt+Tab)." if is_pt else "Auto-sync active · click Sync or return from LiberWallet (Alt+Tab)."
	var age := maxi(0, Game.unix_now() - Game.wallet_nfts_synced_at)
	if age <= 5:
		return "Sincronizado agora · Arbitrum One ao vivo" if is_pt else "Synced just now · Arbitrum One live"
	if age < 60:
		return ("Sincronizado há %ds · auto-sync ao vivo" if is_pt else "Synced %ds ago · live auto-sync") % age
	return ("Sincronizado há %dm · auto-sync ao vivo" if is_pt else "Synced %dm ago · live auto-sync") % (age / 60)


func _build_unlocked_nfts_callout() -> PanelContainer:
	var unlocked := Game.wallet_unlocked_nfts()
	if unlocked.is_empty():
		return null
	var is_pt := Game.lang == "pt-BR"
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.068, 0.118, 0.104, 0.96), Color(0.38, 0.94, 0.72, 0.65), 12, 1, 16, 10
	))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	var t := Label.new()
	t.text = (
		"%d Relíquia(s) NFT na sua LiberWallet aguardando 'Equip in Game'" if is_pt
		else "%d NFT Relic(s) in your LiberWallet waiting for 'Equip in Game'"
	) % unlocked.size()
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", Color(0.58, 0.98, 0.78))
	info.add_child(t)
	var d := Label.new()
	d.text = (
		"Ative 'Equip in Game' na LiberWallet e volte ao jogo (Alt+Tab) para equipar automaticamente." if is_pt
		else "Click 'Equip in Game' in LiberWallet and return to the game (Alt+Tab) to equip live."
	)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 12)
	d.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	info.add_child(d)
	row.add_child(info)
	var first_tid := str((unlocked[0] as Dictionary).get("id", ""))
	var btn := Button.new()
	btn.text = "Equipar na LiberWallet" if is_pt else "Equip in LiberWallet"
	btn.custom_minimum_size = Vector2(180, 40)
	btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(btn, Color(0.45, 0.96, 0.74), 9, 10, 6)
	btn.pressed.connect(_open_wallet_forge.bind(first_tid))
	row.add_child(btn)
	card.add_child(row)
	return card


func _rebuild() -> void:
	if _gold == null:
		return
	_gold.text = "%s %d" % [Locale.line(Game.lang, "gold_name"), Game.gold]
	_shards_lbl.text = "ETH %d" % Game.eth_shards
	_safeguard_lbl.text = EthRelicRules.format_sleth_usd(Game.wallet_sleth_cents, Game.wallet_sleth_price_cents)
	if _sync_btn != null:
		var can_sync := not Game.preview and not Game.auth_wallet.is_empty()
		_sync_btn.visible = can_sync
		_sync_btn.disabled = Game.wallet_sync_pending
		_sync_btn.text = ("Sincronizando…" if Game.lang == "pt-BR" else "Syncing…") if Game.wallet_sync_pending else ("Sincronizar" if Game.lang == "pt-BR" else "Sync")

	for tid in _tab_buttons:
		var btn := _tab_buttons[tid] as Button
		var active := str(tid) == _active_tab
		MenuTheme.apply_button(btn, GOLD_BRIGHT if active else MenuTheme.TEXT_SUBTLE, 9, 10, 6)
		if active:
			btn.add_theme_stylebox_override("normal", MenuTheme.flat_box(
				Color(0.18, 0.145, 0.06, 0.96), GOLD_BRIGHT, 9, 2, 10, 6
			))
			btn.add_theme_color_override("font_color", GOLD_BRIGHT)

	for child in _tab_body.get_children():
		child.queue_free()

	_hotbar_wrap.visible = _active_tab == "potions"
	_clear_btn.visible = _active_tab == "potions"

	match _active_tab:
		"potions":
			_build_potions_tab()
		"quest":
			_build_quest_tab()
		"refine":
			_build_refine_tab()

	_hint.add_theme_color_override("font_color", _hint_color)
	if _hint.text.is_empty():
		_hint.text = Locale.line(Game.lang, "shop_pick")


func _build_potions_tab() -> void:
	for id in PotionRules.ORDER:
		_tab_body.add_child(_sku_card(str(id)))
	if not Game.my_materials.is_empty():
		var has_mat := false
		for mid in Game.my_materials.keys():
			if int(Game.my_materials.get(mid, 0)) > 0:
				has_mat = true
				break
		if has_mat:
			_tab_body.add_child(_divider())
			_tab_body.add_child(MenuTheme.make_label("VENDER MATERIAIS", 13, GOLD_BRIGHT))
			for mid in Game.my_materials.keys():
				var qty := int(Game.my_materials.get(mid, 0))
				if qty <= 0:
					continue
				var unit := ItemRules.material_sell_price(str(mid))
				var mcard := PanelContainer.new()
				mcard.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, Color(0.42, 0.78, 0.62, 0.45), 10, 1, 12, 8))
				var mrow := HBoxContainer.new()
				mrow.add_theme_constant_override("separation", 10)
				var mlbl := MenuTheme.make_label("%s x%d (%dg cada)" % [ItemRules.material_name(str(mid)), qty, unit], 12, MenuTheme.TEXT_PRIMARY)
				mlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				mrow.add_child(mlbl)
				var mbtn := Button.new()
				mbtn.text = "Vender tudo (+%dg)" % (unit * qty)
				mbtn.custom_minimum_size = Vector2(138, 30)
				mbtn.focus_mode = Control.FOCUS_NONE
				MenuTheme.apply_button(mbtn)
				mbtn.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					Game.sell_material(str(mid), qty)
				)
				mrow.add_child(mbtn)
				mcard.add_child(mrow)
				_tab_body.add_child(mcard)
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
		MenuTheme.apply_button(button, accent, 9, 8, 6)
		if selected:
			button.add_theme_stylebox_override("normal", MenuTheme.flat_box(
				Color(0.18, 0.145, 0.06, 0.96), GOLD_BRIGHT, 9, 2, 8, 6
			))
			button.add_theme_color_override("font_color", GOLD_BRIGHT)


func _build_quest_tab() -> void:
	# --- Ethereum Knowledge Quest Card ---
	var quest_card := PanelContainer.new()
	quest_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.075, 0.088, 0.142, 0.96), Color(0.42, 0.92, 1.0, 0.55), 12, 1, 16, 14
	))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 14)
	qrow.alignment = BoxContainer.ALIGNMENT_CENTER

	var icon_box := PanelContainer.new()
	icon_box.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.045, 0.056, 0.095, 0.96), Color(0.45, 0.94, 1.0, 0.7), 10, 1, 6, 6
	))
	icon_box.add_child(_EthIcon.new(56.0, Color(0.45, 0.94, 1.0), GOLD_BRIGHT))
	qrow.add_child(icon_box)

	var qinfo := VBoxContainer.new()
	qinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qinfo.add_theme_constant_override("separation", 5)
	var qtitle := Label.new()
	qtitle.text = Locale.line(Game.lang, "eth_quest_title")
	qtitle.add_theme_font_size_override("font_size", 18)
	qtitle.add_theme_color_override("font_color", Color(0.68, 0.96, 1.0))
	qinfo.add_child(qtitle)

	var qdesc := Label.new()
	qdesc.text = Locale.line(Game.lang, "eth_quest_desc") % [EthRelicRules.SHARDS_TO_FORGE, EthRelicRules.FORGE_GOLD]
	qdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qdesc.add_theme_font_size_override("font_size", 13)
	qdesc.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	qinfo.add_child(qdesc)

	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 14)
	progress.min_value = 0.0
	progress.max_value = float(EthRelicRules.SHARDS_TO_FORGE)
	progress.value = float(mini(Game.eth_shards, EthRelicRules.SHARDS_TO_FORGE))
	progress.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.32, 0.88, 1.0, 0.95)
	fill.set_corner_radius_all(5)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.14, 0.2, 0.92)
	bg.set_corner_radius_all(5)
	progress.add_theme_stylebox_override("fill", fill)
	progress.add_theme_stylebox_override("background", bg)
	qinfo.add_child(progress)

	var prog_lbl := Label.new()
	prog_lbl.text = "%s: %d / %d  ·  %s: %d" % [
		Locale.line(Game.lang, "eth_shards_owned"), Game.eth_shards, EthRelicRules.SHARDS_TO_FORGE,
		Locale.line(Game.lang, "gold_name"), EthRelicRules.FORGE_GOLD,
	]
	prog_lbl.add_theme_font_size_override("font_size", 12)
	prog_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	qinfo.add_child(prog_lbl)
	qrow.add_child(qinfo)

	var forge_btn := Button.new()
	forge_btn.text = Locale.line(Game.lang, "eth_forge_btn") % [EthRelicRules.SHARDS_TO_FORGE, EthRelicRules.FORGE_GOLD]
	forge_btn.custom_minimum_size = Vector2(180, 54)
	forge_btn.focus_mode = Control.FOCUS_NONE
	forge_btn.disabled = Game.eth_shards < EthRelicRules.SHARDS_TO_FORGE or Game.gold < EthRelicRules.FORGE_GOLD
	MenuTheme.apply_button(forge_btn, Color(0.45, 0.94, 1.0), 10, 10, 8)
	forge_btn.pressed.connect(_forge_eth)
	qrow.add_child(forge_btn)
	quest_card.add_child(qrow)
	_tab_body.add_child(quest_card)

	# --- Daily Ethereum quest card ---
	var daily_card := PanelContainer.new()
	daily_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.075, 0.108, 0.112, 0.96), Color(0.55, 0.96, 0.72, 0.55), 12, 1, 16, 12
	))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 14)
	var dinfo := VBoxContainer.new()
	dinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dinfo.add_theme_constant_override("separation", 4)
	var dtitle := Label.new()
	dtitle.text = Locale.line(Game.lang, "daily_title")
	dtitle.add_theme_font_size_override("font_size", 17)
	dtitle.add_theme_color_override("font_color", Color(0.70, 1.0, 0.82))
	dinfo.add_child(dtitle)
	var ddesc := Label.new()
	ddesc.text = Locale.line(Game.lang, "daily_desc") % DailyRules.PIECES_COST
	ddesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ddesc.add_theme_font_size_override("font_size", 13)
	ddesc.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	dinfo.add_child(ddesc)
	var dbuff := Label.new()
	var now_s := Game.unix_now()
	if DailyRules.buff_active(Game.xp_buff_until, now_s):
		var left := DailyRules.buff_seconds_left(Game.xp_buff_until, now_s)
		dbuff.text = Locale.line(Game.lang, "daily_buff_on") % ("%d:%02d" % [left / 3600, (left % 3600) / 60])
		dbuff.add_theme_color_override("font_color", MenuTheme.SUCCESS)
	else:
		dbuff.text = Locale.line(Game.lang, "daily_buff_off")
		dbuff.add_theme_color_override("font_color", MenuTheme.TEXT_SUBTLE)
	dbuff.add_theme_font_size_override("font_size", 12)
	dinfo.add_child(dbuff)
	drow.add_child(dinfo)
	var daily_btn := Button.new()
	daily_btn.text = Locale.line(Game.lang, "daily_btn") % DailyRules.PIECES_COST
	daily_btn.custom_minimum_size = Vector2(180, 54)
	daily_btn.focus_mode = Control.FOCUS_NONE
	daily_btn.disabled = Game.daily_claimed_today() or Game.eth_shards < DailyRules.PIECES_COST
	MenuTheme.apply_button(daily_btn, Color(0.55, 0.96, 0.72), 10, 10, 8)
	daily_btn.pressed.connect(_claim_daily)
	drow.add_child(daily_btn)
	daily_card.add_child(drow)
	_tab_body.add_child(daily_card)

	# --- SLETH Safeguard Seal Card ---
	var sg_card := PanelContainer.new()
	sg_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.085, 0.072, 0.132, 0.96), Color(0.78, 0.56, 1.0, 0.52), 12, 1, 16, 12
	))
	var sgrow := HBoxContainer.new()
	sgrow.add_theme_constant_override("separation", 12)
	sgrow.alignment = BoxContainer.ALIGNMENT_CENTER
	sgrow.add_child(_EthIcon.new(40.0, Color(0.84, 0.64, 1.0), Color(0.75, 0.95, 1.0)))
	var sginfo := VBoxContainer.new()
	sginfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sginfo.add_theme_constant_override("separation", 3)
	var sgtitle := Label.new()
	sgtitle.text = "sLETH Arbitrum  (%s)" % EthRelicRules.format_sleth_usd(Game.wallet_sleth_cents, Game.wallet_sleth_price_cents)
	sgtitle.add_theme_font_size_override("font_size", 15)
	sgtitle.add_theme_color_override("font_color", Color(0.90, 0.78, 1.0))
	sginfo.add_child(sgtitle)
	var sgdesc := Label.new()
	sgdesc.text = "No +5 o Ethereum vira NFT na Arbitrum. Refino protegido custa 1 sLETH real (80% stakers / 20% NFT no sucesso; 80% NFT / 20% stakers na falha)." if Game.lang == "pt-BR" else "At +5 your Ethereum becomes an Arbitrum NFT. Protected refine costs 1 real sLETH (80% stakers / 20% NFT on win; 80% NFT / 20% stakers on fail)."
	sgdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sgdesc.add_theme_font_size_override("font_size", 12)
	sgdesc.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	sginfo.add_child(sgdesc)
	var sgsync := Label.new()
	sgsync.text = _sync_status_line()
	sgsync.add_theme_font_size_override("font_size", 11)
	sgsync.add_theme_color_override("font_color", MenuTheme.SUCCESS if Game.wallet_nfts_synced_at > 0 and not Game.wallet_sync_pending else Color(0.75, 0.84, 0.98))
	sginfo.add_child(sgsync)
	sgrow.add_child(sginfo)

	var sg_btn := Button.new()
	sg_btn.text = "Forja NFT · LiberWallet" if Game.lang == "pt-BR" else "NFT Forge · LiberWallet"
	sg_btn.custom_minimum_size = Vector2(195, 48)
	sg_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(sg_btn, Color(0.84, 0.64, 1.0), 9, 10, 6)
	sg_btn.pressed.connect(_open_wallet_forge.bind(str(Game.eth_equipped.get("token_id", ""))))
	sgrow.add_child(sg_btn)
	sg_card.add_child(sgrow)
	_tab_body.add_child(sg_card)

	var unlocked_callout := _build_unlocked_nfts_callout()
	if unlocked_callout != null:
		_tab_body.add_child(unlocked_callout)

	# --- Equipped & Spare Relics Bag ---
	var inv_hdr := Label.new()
	inv_hdr.text = Locale.line(Game.lang, "eth_spares_title")
	inv_hdr.add_theme_font_size_override("font_size", 15)
	inv_hdr.add_theme_color_override("font_color", GOLD)
	_tab_body.add_child(inv_hdr)

	if EthRelicRules.has_relic(Game.eth_equipped):
		_tab_body.add_child(_relic_bag_row(Game.eth_equipped, -1, true))
	else:
		var none_lbl := Label.new()
		none_lbl.text = Locale.line(Game.lang, "eth_none_equipped")
		none_lbl.add_theme_font_size_override("font_size", 13)
		none_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_tab_body.add_child(none_lbl)

	for i in Game.eth_spares.size():
		_tab_body.add_child(_relic_bag_row(Game.eth_spares[i], i, false))


func _melt_button(relic: Dictionary, spare_index: int) -> Button:
	var back := EthRelicRules.melt(relic)
	var btn := Button.new()
	btn.text = Locale.line(Game.lang, "eth_melt_btn") % str(int(back["sleth"]))
	btn.custom_minimum_size = Vector2(120, 36)
	btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(btn, Color(1.0, 0.55, 0.35), 8, 10, 5)
	btn.pressed.connect(_melt_relic.bind(spare_index))
	return btn


func _melt_relic(spare_index: int) -> void:
	var src: Dictionary = Game.eth_equipped if spare_index < 0 else Game.eth_spares[spare_index]
	var back := EthRelicRules.melt(src)
	var err := Game.melt_eth_relic(spare_index)
	if err == "wallet_only":
		_open_wallet_forge(str(src.get("token_id", "")))
		return
	if err == "":
		AudioDirector.play_ui("ui_confirm")
		_hint_color = MenuTheme.SUCCESS
		_hint.text = Locale.line(Game.lang, "eth_melt_ok") % str(int(back["sleth"]))
	else:
		AudioDirector.play_ui("ui_fail")
		_hint_color = MenuTheme.DANGER
		_hint.text = Locale.line(Game.lang, "shop_poor")
	_rebuild()


func _relic_bag_row(relic: Dictionary, spare_index: int, is_equipped: bool) -> PanelContainer:
	var r := EthRelicRules.refine_level(relic)
	var el := EthRelicRules.relic_element(relic)
	var pal := EthRelicRules.element_palette(el)
	var core: Color = pal["core"]
	var rim: Color = pal["rim"]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.08, 0.095, 0.145, 0.96) if is_equipped else Color(0.068, 0.075, 0.115, 0.92),
		Color(core.r, core.g, core.b, 0.72 if is_equipped else 0.35),
		10, 2 if is_equipped else 1, 12, 10
	))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_EthIcon.new(34.0, core, rim))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var el_tag := ("  ·  " + Locale.line(Game.lang, "eth_elem_" + el)) if not el.is_empty() else ""
	var title := Label.new()
	title.text = "%s +%d%s" % [Locale.line(Game.lang, "eth_relic_name"), r, el_tag]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", core.lerp(Color.WHITE, 0.35))
	info.add_child(title)

	var stats := Label.new()
	stats.text = _relic_stats_line(relic)
	stats.add_theme_font_size_override("font_size", 12)
	stats.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	info.add_child(stats)
	row.add_child(info)

	if is_equipped:
		var badge := Label.new()
		badge.text = Locale.line(Game.lang, "eth_equipped_tag")
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", GOLD_BRIGHT)
		row.add_child(badge)
		var go_ref := Button.new()
		go_ref.text = Locale.line(Game.lang, "shop_tab_refine")
		go_ref.custom_minimum_size = Vector2(126, 36)
		go_ref.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(go_ref, GOLD, 8, 10, 5)
		go_ref.pressed.connect(_select_tab.bind("refine"))
		row.add_child(go_ref)
		row.add_child(_melt_button(relic, -1))
	else:
		var eq_btn := Button.new()
		eq_btn.text = Locale.line(Game.lang, "eth_equip_btn")
		eq_btn.custom_minimum_size = Vector2(110, 36)
		eq_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(eq_btn, Color(0.45, 0.94, 1.0), 8, 10, 5)
		eq_btn.pressed.connect(_equip_spare.bind(spare_index))
		row.add_child(eq_btn)
		row.add_child(_melt_button(relic, spare_index))

	card.add_child(row)
	return card


func _build_refine_tab() -> void:
	if not EthRelicRules.has_relic(Game.eth_equipped):
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.075, 0.082, 0.125, 0.95), Color(GOLD.r, GOLD.g, GOLD.b, 0.4), 12, 1, 18, 18
		))
		var ebox := VBoxContainer.new()
		ebox.add_theme_constant_override("separation", 10)
		var emsg := Label.new()
		emsg.text = Locale.line(Game.lang, "eth_none_equipped")
		emsg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emsg.add_theme_font_size_override("font_size", 15)
		emsg.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
		ebox.add_child(emsg)
		var goto_q := Button.new()
		goto_q.text = Locale.line(Game.lang, "shop_tab_quest")
		goto_q.custom_minimum_size = Vector2(200, 40)
		goto_q.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(goto_q, Color(0.45, 0.94, 1.0), 9, 12, 6)
		goto_q.pressed.connect(_select_tab.bind("quest"))
		ebox.add_child(goto_q)
		empty_card.add_child(ebox)
		_tab_body.add_child(empty_card)
		return

	var relic := Game.eth_equipped
	var r := EthRelicRules.refine_level(relic)
	var el := EthRelicRules.relic_element(relic)
	var pal := EthRelicRules.element_palette(el)
	var core: Color = pal["core"]
	var rim: Color = pal["rim"]

	# --- Equipped Relic Overview + Refine Action Card ---
	var ref_card := PanelContainer.new()
	ref_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.075, 0.088, 0.142, 0.96), Color(core.r, core.g, core.b, 0.65), 12, 2, 16, 14
	))
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override("separation", 10)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var crest_box := PanelContainer.new()
	crest_box.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.045, 0.052, 0.088, 0.96), Color(core.r, core.g, core.b, 0.8), 10, 1, 6, 6
	))
	crest_box.add_child(_EthIcon.new(56.0, core, rim))
	top.add_child(crest_box)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	var el_suffix := ("  ·  " + Locale.line(Game.lang, "eth_elem_" + el)) if not el.is_empty() else ""
	var title := Label.new()
	title.text = "%s +%d%s" % [Locale.line(Game.lang, "eth_relic_name"), r, el_suffix]
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", core.lerp(Color.WHITE, 0.35))
	info.add_child(title)

	var cur_stats := Label.new()
	cur_stats.text = _relic_stats_line(relic)
	cur_stats.add_theme_font_size_override("font_size", 13)
	cur_stats.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	info.add_child(cur_stats)

	if r < EthRelicRules.MAX_REFINE:
		var next_relic := {"refine": r + 1, "element": el}
		var next_stats := Label.new()
		next_stats.text = "→ +%d:  %s" % [r + 1, _relic_stats_line(next_relic)]
		next_stats.add_theme_font_size_override("font_size", 12)
		next_stats.add_theme_color_override("font_color", Color(0.55, 0.98, 0.68))
		info.add_child(next_stats)
	else:
		var max_lbl := Label.new()
		max_lbl.text = Locale.line(Game.lang, "eth_refine_max")
		max_lbl.add_theme_font_size_override("font_size", 14)
		max_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
		info.add_child(max_lbl)
	top.add_child(info)
	rcol.add_child(top)

	if r < EthRelicRules.MAX_REFINE:
		var band := EthRelicRules.refine_band(r)
		var rate := int(round(EthRelicRules.refine_success_chance(r) * 100.0))
		var is_nft_tier := r >= EthRelicRules.NFT_MIN_REFINE or EthRelicRules.is_onchain_nft(relic)
		var band_color := Color(0.35, 0.92, 0.52) if band == "safe" else (Color(0.84, 0.64, 1.0) if is_nft_tier else Color(1.0, 0.34, 0.32))

		var risk_row := HBoxContainer.new()
		risk_row.add_theme_constant_override("separation", 12)
		risk_row.alignment = BoxContainer.ALIGNMENT_CENTER

		var band_lbl := Label.new()
		band_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_nft_tier:
			band_lbl.text = "%s\n%s · %s" % [
				("Refino Onchain NFT (+%d → +%d) · 1 sLETH protegido na LiberWallet" if Game.lang == "pt-BR" else "Onchain NFT Refine (+%d → +%d) · 1 sLETH protected in LiberWallet") % [r, r + 1],
				Locale.line(Game.lang, "eth_odds_line") % rate,
				_sync_status_line(),
			]
		else:
			band_lbl.text = "%s\n%s" % [
				Locale.line(Game.lang, "eth_band_" + band),
				Locale.line(Game.lang, "eth_odds_line") % rate,
			]
		band_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		band_lbl.add_theme_font_size_override("font_size", 13)
		band_lbl.add_theme_color_override("font_color", band_color)
		risk_row.add_child(band_lbl)

		var refine_btn := Button.new()
		refine_btn.custom_minimum_size = Vector2(225, 48)
		refine_btn.focus_mode = Control.FOCUS_NONE
		if is_nft_tier:
			refine_btn.text = "Refinar +%d na LiberWallet (sLETH)" % (r + 1) if Game.lang == "pt-BR" else "Refine +%d in LiberWallet (sLETH)" % (r + 1)
			MenuTheme.apply_button(refine_btn, Color(0.84, 0.64, 1.0), 10, 12, 8)
			refine_btn.pressed.connect(_open_wallet_forge.bind(str(relic.get("token_id", ""))))
		else:
			var gold_cost := EthRelicRules.refine_gold_cost(r)
			var shard_cost := EthRelicRules.refine_shard_cost(r)
			refine_btn.text = Locale.line(Game.lang, "eth_refine_btn") % [r + 1, shard_cost, gold_cost]
			var can_pay := Game.gold >= gold_cost and Game.eth_shards >= shard_cost
			refine_btn.disabled = not can_pay
			MenuTheme.apply_button(refine_btn, GOLD_BRIGHT if band != "break" else Color(1.0, 0.55, 0.35), 10, 12, 8)
			refine_btn.pressed.connect(_do_refine)
		risk_row.add_child(refine_btn)
		rcol.add_child(risk_row)
	ref_card.add_child(rcol)
	_tab_body.add_child(ref_card)

	# --- Elemental Awakening Card (+7+) ---
	var elem_card := PanelContainer.new()
	elem_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.072, 0.082, 0.132, 0.96), Color(GOLD.r, GOLD.g, GOLD.b, 0.45), 12, 1, 16, 14
	))
	var ecol := VBoxContainer.new()
	ecol.add_theme_constant_override("separation", 8)

	var etitle := Label.new()
	etitle.text = Locale.line(Game.lang, "eth_elem_title")
	etitle.add_theme_font_size_override("font_size", 16)
	etitle.add_theme_color_override("font_color", GOLD_BRIGHT)
	ecol.add_child(etitle)

	if not EthRelicRules.can_awaken_element(relic):
		var lock_lbl := Label.new()
		lock_lbl.text = "%s (%d / %d)" % [Locale.line(Game.lang, "eth_elem_locked"), r, EthRelicRules.ELEMENTAL_MIN_REFINE]
		lock_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lock_lbl.add_theme_font_size_override("font_size", 13)
		lock_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		ecol.add_child(lock_lbl)
	elif EthRelicRules.is_onchain_nft(relic):
		var is_pt := Game.lang == "pt-BR"
		var epal := EthRelicRules.element_palette(el)
		var ecore: Color = epal["core"]
		var tier := EthRelicRules.element_tier(r)
		var proc := EthRelicRules.element_proc_spec(relic)
		var chance_pct := int(round(float(proc.get("chance", 0.0)) * 100.0))
		var elem_name := Locale.line(Game.lang, "eth_elem_" + el) if not el.is_empty() else ("Despertado" if is_pt else "Awakened")
		var elem_desc := Locale.line(Game.lang, "eth_elem_" + el + "_desc") if not el.is_empty() else ""

		var badge_panel := PanelContainer.new()
		badge_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(ecore.r * 0.16, ecore.g * 0.16, ecore.b * 0.16, 0.94), ecore, 10, 2, 14, 10
		))
		var bcol := VBoxContainer.new()
		bcol.add_theme_constant_override("separation", 4)
		var hdr_lbl := Label.new()
		hdr_lbl.text = (
			"✦ Elemento Despertado Onchain: %s  ·  NFT #%s  ·  Tier %d" if is_pt
			else "✦ Onchain Awakened Element: %s  ·  NFT #%s  ·  Tier %d"
		) % [elem_name, str(relic.get("token_id", "")), tier]
		hdr_lbl.add_theme_font_size_override("font_size", 15)
		hdr_lbl.add_theme_color_override("font_color", ecore.lerp(Color.WHITE, 0.35))
		bcol.add_child(hdr_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = (
			"%s  ·  %d%% de chance (ataque +50%% ou buff +%d%% por 5 s)  ·  +25%% contra fraqueza" if is_pt
			else "%s  ·  %d%% proc chance (attack +50%% or +%d%% 5 s buff)  ·  +25%% vs weakness"
		) % [elem_desc, chance_pct, chance_pct]
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
		bcol.add_child(desc_lbl)

		var combo_lbl := Label.new()
		combo_lbl.text = Locale.line(Game.lang, "eth_combo_hint")
		combo_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		combo_lbl.add_theme_font_size_override("font_size", 11)
		combo_lbl.add_theme_color_override("font_color", Color(0.76, 0.88, 1.0))
		bcol.add_child(combo_lbl)

		var sealed_lbl := Label.new()
		sealed_lbl.text = (
			"Selado permanentemente na Arbitrum One ao alcançar +7." if is_pt
			else "Permanently sealed on Arbitrum One upon reaching +7."
		)
		sealed_lbl.add_theme_font_size_override("font_size", 11)
		sealed_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		bcol.add_child(sealed_lbl)
		badge_panel.add_child(bcol)
		ecol.add_child(badge_panel)
	else:
		var cost_lbl := Label.new()
		if el.is_empty():
			cost_lbl.text = Locale.line(Game.lang, "eth_elem_pick_free")
			cost_lbl.add_theme_color_override("font_color", Color(0.55, 0.98, 0.68))
		else:
			cost_lbl.text = Locale.line(Game.lang, "eth_elem_reroll_cost") % [
				EthRelicRules.REROLL_SHARDS,
				EthRelicRules.REROLL_GOLD,
			]
			cost_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		cost_lbl.add_theme_font_size_override("font_size", 12)
		ecol.add_child(cost_lbl)

		var erow := HBoxContainer.new()
		erow.add_theme_constant_override("separation", 8)
		for elem_code in EthRelicRules.ELEMENTS:
			var epal := EthRelicRules.element_palette(elem_code)
			var ecore: Color = epal["core"]
			var is_cur: bool = str(elem_code) == el
			var ebtn := Button.new()
			ebtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ebtn.custom_minimum_size = Vector2(0, 74)
			ebtn.focus_mode = Control.FOCUS_NONE
			ebtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ebtn.add_theme_font_size_override("font_size", 12)
			ebtn.text = "%s\n%s" % [
				Locale.line(Game.lang, "eth_elem_" + str(elem_code)),
				Locale.line(Game.lang, "eth_elem_" + str(elem_code) + "_desc"),
			]
			var can_pick: bool = not is_cur and (el.is_empty() or (Game.gold >= EthRelicRules.REROLL_GOLD and Game.eth_shards >= EthRelicRules.REROLL_SHARDS))
			ebtn.disabled = not can_pick
			MenuTheme.apply_button(ebtn, ecore, 9, 8, 6)
			if is_cur:
				ebtn.add_theme_stylebox_override("disabled", MenuTheme.flat_box(
					Color(ecore.r * 0.25, ecore.g * 0.25, ecore.b * 0.25, 0.95), ecore, 9, 2, 8, 6
				))
				ebtn.add_theme_color_override("font_disabled_color", ecore.lerp(Color.WHITE, 0.45))
			ebtn.pressed.connect(_choose_element.bind(elem_code))
			erow.add_child(ebtn)
		ecol.add_child(erow)
		var combo_info := Label.new()
		combo_info.text = Locale.line(Game.lang, "eth_combo_hint")
		combo_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		combo_info.add_theme_font_size_override("font_size", 11)
		combo_info.add_theme_color_override("font_color", Color(0.76, 0.88, 1.0))
		ecol.add_child(combo_info)
	elem_card.add_child(ecol)
	_tab_body.add_child(elem_card)

	var refine_unlocked := _build_unlocked_nfts_callout()
	if refine_unlocked != null:
		_tab_body.add_child(refine_unlocked)


func _relic_stats_line(relic: Dictionary) -> String:
	var dmg_pct := int(round((EthRelicRules.damage_multiplier(relic, "") - 1.0) * 100.0))
	var hp_pct := int(round((EthRelicRules.hp_multiplier(relic) - 1.0) * 100.0))
	var line := Locale.line(Game.lang, "eth_stat_summary") % [dmg_pct, hp_pct]
	if EthRelicRules.is_elemental(relic):
		line += "  ·  %d%% proc" % int(round(EthRelicRules.proc_chance(relic) * 100.0))
	if EthRelicRules.is_onchain_nft(relic):
		line += "  ·  NFT #%s" % str(relic.get("token_id", ""))
	elif EthRelicRules.is_nft(relic):
		line += "  ·  " + Locale.line(Game.lang, "eth_nft_tag")
	var stored := EthRelicRules.stored_sleth(relic)
	if stored > 0:
		line += "  ·  " + EthRelicRules.format_sleth_usd(stored, Game.wallet_sleth_price_cents)
	return line


## Hundredths of SLETH as text: 80 reads 0.8, 300 reads 3.
func _sleth_text(cents: int) -> String:
	return EthRelicRules.format_sleth(cents)


func _sku_card(id: String) -> PanelContainer:
	var row := PotionRules.sku(id)
	var is_hp := str(row.get("kind", "hp")) == "hp"
	var tier := int(row.get("tier", 1))
	var accent := MenuTheme.HP_RED if is_hp else MenuTheme.MP_BLUE

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.082, 0.094, 0.142, 0.96),
		Color(accent.r, accent.g, accent.b, 0.45),
		11, 1, 12, 9
	))

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.alignment = BoxContainer.ALIGNMENT_CENTER

	var icon_frame := PanelContainer.new()
	icon_frame.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.048, 0.055, 0.088, 0.96),
		Color(accent.r, accent.g, accent.b, 0.55),
		9, 1, 4, 4
	))
	icon_frame.add_child(_PotionIcon.new(str(row.get("kind", "hp")), false, tier))
	line.add_child(icon_frame)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)

	var name_lbl := Label.new()
	name_lbl.text = Locale.line(Game.lang, str(row.get("name_key", "")))
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	info.add_child(name_lbl)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 10)
	var effect := Label.new()
	var fmt := Locale.line(Game.lang, "effect_hp" if is_hp else "effect_mp")
	effect.text = fmt % int(row["pct"])
	effect.add_theme_font_size_override("font_size", 12)
	effect.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	meta_row.add_child(effect)

	var owned := Label.new()
	owned.text = "%s: %d" % [Locale.line(Game.lang, "shop_owned"), int(Game.potions.get(id, 0))]
	owned.add_theme_font_size_override("font_size", 12)
	owned.add_theme_color_override("font_color", GOLD_BRIGHT)
	meta_row.add_child(owned)
	info.add_child(meta_row)
	line.add_child(info)

	var put := Button.new()
	put.text = Locale.line(Game.lang, "shop_put")
	put.custom_minimum_size = Vector2(104, 44)
	put.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(put, Color(0.55, 0.78, 1.0), 8, 8, 6)
	put.pressed.connect(_put.bind(id))
	line.add_child(put)

	for count in GoldRules.BUNDLE_COUNTS:
		var c := int(count)
		var price := GoldRules.bundle_price(int(row["price"]), c)
		var affordable := Game.gold >= price
		var button := Button.new()
		button.text = "×%d\n%d %s" % [c, price, Locale.line(Game.lang, "gold_name")]
		button.custom_minimum_size = Vector2(86, 44)
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = not affordable
		var b_accent := GOLD_BRIGHT if c >= 10 else (GOLD if c >= 5 else Color(0.85, 0.88, 0.96))
		MenuTheme.apply_button(button, b_accent, 8, 6, 4)
		if affordable and c >= 5:
			button.add_theme_color_override("font_color", GOLD_BRIGHT)
		button.pressed.connect(_buy.bind(id, c))
		line.add_child(button)

	card.add_child(line)
	return card
