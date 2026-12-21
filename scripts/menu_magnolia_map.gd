class_name MenuMagnoliaMap
extends PanelContainer
## Interactive continent map of Magnolia: displays the floating sky-continent
## illustrated cartography (assets/ui/magnolia_map.png) with zoom-to-cursor
## up to 3x, smooth focus-pan, curved bridge & sea routes, 3-tier clickable
## pins (Playable Now, Nation Capitals, Future Open-World teasers), layer
## filter pills, ambient clouds & sea shimmer, weekly Sunday Castle War buffs card,
## and ornate compass rose.

signal nation_selected(faction_code: String)
signal mode_selected(mode_id: String, launch_now: bool)
## Emitted when the player confirms a paid fast trip on a pin card.
signal travel_requested(zone_id: String)

const MAP_TEXTURE_PATH := "res://assets/ui/magnolia_map.png"
const MIN_ZOOM := 1.0
const MAX_ZOOM := 3.0

const LANDMARKS := [
	# Playable Now (2 primary destinations)
	{
		"id": "war",
		"kind": "mode",
		"tier": "playable",
		"glyph": "castle",
		"pos": Vector2(0.465, 0.525),
		"radius": 0.095,
		"name_key": "map_relic_name",
		"lore_key": "map_lore_relic",
		"subtitle_key": "map_sub_relic",
		"badge_key": "map_castle_badge",
	},
	{
		"id": "tower",
		"kind": "mode",
		"tier": "playable",
		"glyph": "tower",
		"pos": Vector2(0.895, 0.345),
		"radius": 0.085,
		"name_key": "title",
		"lore_key": "map_lore_tower",
		"subtitle_key": "map_sub_tower",
	},
	# Hunting zones (paid fast-travel destinations on the unified server)
	{
		"id": "hunt_meadow",
		"kind": "zone",
		"tier": "playable",
		"glyph": "field",
		"pos": Vector2(0.315, 0.415),
		"radius": 0.075,
		"name_key": "map_zone_meadow_name",
		"subtitle_key": "map_zone_meadow_sub",
		"lore_key": "map_zone_meadow_lore",
	},
	{
		"id": "hunt_ruins",
		"kind": "zone",
		"tier": "playable",
		"glyph": "field",
		"pos": Vector2(0.720, 0.155),
		"radius": 0.075,
		"name_key": "map_zone_ruins_name",
		"subtitle_key": "map_zone_ruins_sub",
		"lore_key": "map_zone_ruins_lore",
	},
	{
		"id": "hunt_abyss",
		"kind": "zone",
		"tier": "playable",
		"glyph": "field",
		"pos": Vector2(0.860, 0.840),
		"radius": 0.075,
		"name_key": "map_zone_abyss_name",
		"subtitle_key": "map_zone_abyss_sub",
		"lore_key": "map_zone_abyss_lore",
	},
	# Three Faction Enclaves (North: Arbone, Central: Uni, South: Rocket)
	{
		"id": "aethor",
		"kind": "nation",
		"tier": "nation",
		"pos": Vector2(0.235, 0.275),
		"radius": 0.115,
		"lore_key": "map_lore_arbone",
		"subtitle_key": "map_sub_arbone",
	},
	{
		"id": "uni",
		"kind": "nation",
		"tier": "nation",
		"pos": Vector2(0.560, 0.265),
		"radius": 0.115,
		"lore_key": "map_lore_uni",
		"subtitle_key": "map_sub_uni",
	},
	{
		"id": "drakhar",
		"kind": "nation",
		"tier": "nation",
		"pos": Vector2(0.695, 0.675),
		"radius": 0.120,
		"lore_key": "map_lore_rocket",
		"subtitle_key": "map_sub_rocket",
	},
	# Future Open-World Regions (locked teaser landmarks painted on the floating continent)
	{
		"id": "future_north_harbor",
		"kind": "future",
		"tier": "future",
		"pos": Vector2(0.385, 0.165),
		"radius": 0.055,
		"name_key": "map_future_north_name",
		"subtitle_key": "map_future_north_sub",
		"lore_key": "map_future_north_lore",
	},
	{
		"id": "future_blossom_port",
		"kind": "future",
		"tier": "future",
		"pos": Vector2(0.665, 0.345),
		"radius": 0.055,
		"name_key": "map_future_east_name",
		"subtitle_key": "map_future_east_sub",
		"lore_key": "map_future_east_lore",
	},
	{
		"id": "future_west_keep",
		"kind": "future",
		"tier": "future",
		"pos": Vector2(0.245, 0.505),
		"radius": 0.055,
		"name_key": "map_future_west_name",
		"subtitle_key": "map_future_west_sub",
		"lore_key": "map_future_west_lore",
	},
	{
		"id": "future_south_port",
		"kind": "future",
		"tier": "future",
		"pos": Vector2(0.455, 0.755),
		"radius": 0.055,
		"name_key": "map_future_south_name",
		"subtitle_key": "map_future_south_sub",
		"lore_key": "map_future_south_lore",
	},
]

# Curved quadratic Bezier routes: [start, control, end, route_kind]
const CURVED_ROUTES := [
	[Vector2(0.235, 0.275), Vector2(0.365, 0.420), Vector2(0.465, 0.525), "bridge_north"],
	[Vector2(0.560, 0.265), Vector2(0.530, 0.400), Vector2(0.465, 0.525), "bridge_central"],
	[Vector2(0.695, 0.675), Vector2(0.580, 0.605), Vector2(0.465, 0.525), "bridge_south"],
	[Vector2(0.465, 0.525), Vector2(0.730, 0.465), Vector2(0.895, 0.345), "sea"],
]

var _canvas: _MapCanvas
var _lang := "pt-BR"
var _selected_faction := "aethor"
var _focused_id := "war"
var _castle_ruler_faction := "" # empty = Disputed
## Online production mode: playable pin cards offer paid fast travel
## (TravelRules cost) instead of launching modes from the menu.
var fast_travel := false

var _layer_filters := {
	"playable": true,
	"nation": true,
	"future": true,
}

var _title_lbl: Label
var _sub_lbl: Label
var _zoom_reset_btn: Button
var _filter_buttons := {}

var _card_panel: PanelContainer
var _card_crest_slot: Control
var _card_name_lbl: Label
var _card_sub_lbl: Label
var _card_lore_lbl: Label
var _war_info_box: PanelContainer
var _war_cycle_lbl: Label
var _war_ruler_lbl: Label
var _war_buffs_lbl: Label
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
	cartouche.add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.045, 0.052, 0.088, 0.88), MenuTheme.GOLD_DIM, 10, 1, 14, 8))
	var cbox := VBoxContainer.new()
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cbox.add_theme_constant_override("separation", 2)
	_title_lbl = MenuTheme.make_label("NETHERIEL · -1500", 20, MenuTheme.GOLD_BRIGHT)
	_sub_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	cbox.add_child(_title_lbl)
	cbox.add_child(_sub_lbl)
	cartouche.add_child(cbox)
	stack.add_child(cartouche)

	# Top-right Legend Filter Pills + Zoom controls
	var top_right := HBoxContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.anchor_top = 0.0
	top_right.offset_left = -580
	top_right.offset_right = -16
	top_right.offset_top = 14
	top_right.offset_bottom = 46
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)
	stack.add_child(top_right)

	var filter_panel := PanelContainer.new()
	filter_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.042, 0.050, 0.086, 0.88), MenuTheme.GOLD_DIM, 8, 1, 6, 3))
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	filter_panel.add_child(filter_row)
	top_right.add_child(filter_panel)

	for tier in ["playable", "nation", "future"]:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_pressed = true
		btn.custom_minimum_size = Vector2(76, 24)
		btn.add_theme_font_size_override("font_size", 11)
		btn.toggled.connect(func(on: bool) -> void: _on_filter_toggled(tier, on))
		filter_row.add_child(btn)
		_filter_buttons[tier] = btn

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 5)
	top_right.add_child(zoom_row)

	var zin := Button.new()
	zin.text = "+"
	zin.custom_minimum_size = Vector2(30, 30)
	MenuTheme.apply_button(zin, MenuTheme.GOLD, 6, 6, 2)
	zin.pressed.connect(func() -> void: _canvas.step_zoom(0.35))
	zoom_row.add_child(zin)

	var zout := Button.new()
	zout.text = "−"
	zout.custom_minimum_size = Vector2(30, 30)
	MenuTheme.apply_button(zout, MenuTheme.GOLD, 6, 6, 2)
	zout.pressed.connect(func() -> void: _canvas.step_zoom(-0.35))
	zoom_row.add_child(zout)

	_zoom_reset_btn = Button.new()
	_zoom_reset_btn.text = "1:1"
	_zoom_reset_btn.custom_minimum_size = Vector2(62, 30)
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
	_card_panel.offset_right = 374
	_card_panel.offset_top = -278
	_card_panel.offset_bottom = -16
	_card_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.050, 0.058, 0.096, 0.94), MenuTheme.GOLD, 12, 1, 14, 12))
	stack.add_child(_card_panel)

	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 7)
	_card_panel.add_child(card_box)

	var card_head := HBoxContainer.new()
	card_head.add_theme_constant_override("separation", 10)
	_card_crest_slot = Control.new()
	_card_crest_slot.custom_minimum_size = Vector2(36, 36)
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

	# Weekly Sunday Castle War Cycle & Winner Buffs strip (shown when Castle Island is focused)
	_war_info_box = PanelContainer.new()
	_war_info_box.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.088, 0.075, 0.048, 0.88), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.45), 8, 1, 10, 6))
	var wbox := VBoxContainer.new()
	wbox.add_theme_constant_override("separation", 3)
	var wtop := HBoxContainer.new()
	wtop.add_theme_constant_override("separation", 8)
	_war_cycle_lbl = MenuTheme.make_label("", 11, MenuTheme.GOLD_BRIGHT)
	_war_cycle_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_war_ruler_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_PRIMARY)
	wtop.add_child(_war_cycle_lbl)
	wtop.add_child(_war_ruler_lbl)
	wbox.add_child(wtop)
	_war_buffs_lbl = MenuTheme.make_label("", 11, Color(0.84, 0.94, 0.78, 0.96))
	_war_buffs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wbox.add_child(_war_buffs_lbl)
	_war_info_box.add_child(wbox)
	card_box.add_child(_war_info_box)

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
	_refresh_filter_styles()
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
	_refresh_filter_labels()
	_refresh_card()


func set_selected_nation(faction_code: String) -> void:
	_selected_faction = faction_code
	if _canvas != null:
		_canvas.selected_faction = faction_code
		_canvas.queue_redraw()
	_refresh_card()


func set_castle_ruler(faction_code: String) -> void:
	_castle_ruler_faction = faction_code
	if _canvas != null:
		_canvas.castle_ruler_faction = faction_code
		_canvas.queue_redraw()
	_refresh_card()


func _on_filter_toggled(tier: String, enabled: bool) -> void:
	AudioDirector.play_ui("ui_click")
	_layer_filters[tier] = enabled
	if _canvas != null:
		_canvas.layer_filters = _layer_filters.duplicate()
		_canvas.queue_redraw()
	_refresh_filter_styles()


func _refresh_filter_labels() -> void:
	var key_map := {
		"playable": "map_filter_playable",
		"nation": "map_filter_nations",
		"future": "map_filter_future",
	}
	for tier in key_map:
		if _filter_buttons.has(tier):
			var btn: Button = _filter_buttons[tier]
			btn.text = Locale.line(_lang, str(key_map[tier]))


func _refresh_filter_styles() -> void:
	var accent_map := {
		"playable": MenuTheme.GOLD,
		"nation": Color(0.45, 0.78, 1.0),
		"future": Color(0.72, 0.66, 0.56),
	}
	for tier in _filter_buttons:
		var btn: Button = _filter_buttons[tier]
		var on := bool(_layer_filters.get(tier, true))
		var col: Color = accent_map.get(tier, MenuTheme.GOLD)
		if on:
			MenuTheme.apply_button(btn, col, 6, 8, 2)
			btn.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.45))
		else:
			MenuTheme.apply_button(btn, Color(0.45, 0.50, 0.60, 0.5), 6, 8, 2)
			btn.add_theme_color_override("font_color", MenuTheme.TEXT_SUBTLE)


func _on_landmark_clicked(id: String) -> void:
	AudioDirector.play_ui("ui_click")
	_focused_id = id
	var lm := _find_landmark(id)
	if _canvas != null:
		_canvas.focused_id = id
		_canvas.focus_on_norm(lm["pos"] as Vector2)
		_canvas.queue_redraw()
	var kind := str(lm.get("kind", ""))
	if kind == "nation":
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
	elif fast_travel and (kind == "zone" or _focused_id == "war"):
		# Paid fast travel (TravelRules cost, charged server-side on arrival).
		AudioDirector.play_ui("ui_confirm")
		travel_requested.emit(_travel_zone_for(_focused_id))
	elif _focused_id == "war":
		mode_selected.emit("war", true)
	elif _focused_id == "tower":
		mode_selected.emit("tower", true)


## The unified-server zone a map landmark travels to.
func _travel_zone_for(landmark_id: String) -> String:
	return landmark_id # "war" and hunt-zone ids are zone ids themselves.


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

	_war_info_box.visible = (id == "war")
	_card_action_btn.disabled = false

	if kind == "nation":
		var col := Game.nation_color(id)
		_card_crest_slot.add_child(MenuIcons.NationCrest.new(id, col, 36.0))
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
		_card_panel.offset_top = -236
	elif kind == "future":
		var bronze := Color(0.76, 0.68, 0.54, 0.92)
		_card_crest_slot.add_child(MenuIcons.ModeEmblem.new("locked", bronze, 36.0))
		_card_name_lbl.text = Locale.line(_lang, str(lm.get("name_key", "")))
		_card_name_lbl.add_theme_color_override("font_color", Color(0.90, 0.85, 0.74))
		_card_sub_lbl.text = Locale.line(_lang, str(lm.get("subtitle_key", "")))
		_card_lore_lbl.text = Locale.line(_lang, str(lm.get("lore_key", "")))
		_card_action_btn.text = Locale.line(_lang, "map_future_locked")
		_card_action_btn.disabled = true
		MenuTheme.apply_button(_card_action_btn, Color(0.55, 0.55, 0.62), 8, 12, 6)
		_card_secondary_btn.visible = false
		_card_panel.offset_top = -232
	else:
		var glyph := str(lm.get("glyph", id))
		var accent := MenuTheme.GOLD if id == "war" else (Color(0.45, 0.85, 0.65) if kind == "zone" else Color(0.76, 0.56, 1.0))
		_card_crest_slot.add_child(MenuIcons.ModeEmblem.new(glyph, accent, 36.0))
		_card_name_lbl.text = Locale.line(_lang, str(lm.get("name_key", "title")))
		_card_name_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT)
		_card_sub_lbl.text = Locale.line(_lang, str(lm.get("subtitle_key", "")))
		_card_lore_lbl.text = Locale.line(_lang, str(lm.get("lore_key", "")))
		if id == "war":
			_war_cycle_lbl.text = Locale.line(_lang, "map_castle_cycle")
			if Game.FACTIONS.has(_castle_ruler_faction):
				_war_ruler_lbl.text = Game.nation_name(_castle_ruler_faction)
				_war_ruler_lbl.add_theme_color_override("font_color", Game.nation_color(_castle_ruler_faction).lerp(Color.WHITE, 0.35))
			else:
				_war_ruler_lbl.text = Locale.line(_lang, "map_castle_disputed")
				_war_ruler_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT)
			_war_buffs_lbl.text = Locale.line(_lang, "map_castle_buffs")
			if fast_travel:
				_card_action_btn.text = Locale.line(_lang, "map_travel_cta")
				MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
				_card_secondary_btn.visible = false
			else:
				_card_action_btn.text = Locale.line(_lang, "btn_join_war")
				MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
				_card_secondary_btn.text = Locale.line(_lang, "btn_view_field")
				MenuTheme.apply_button(_card_secondary_btn, MenuTheme.GOLD, 8, 10, 6)
				_card_secondary_btn.visible = true
			_card_panel.offset_top = -312
		elif kind == "zone":
			# Hunting zones: paid fast travel in the online flow, locked teaser
			# outside it (they are reached in world on foot for free).
			if fast_travel:
				_card_action_btn.text = Locale.line(_lang, "map_travel_cta")
				MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
			else:
				_card_action_btn.text = Locale.line(_lang, "map_zone_walk_only")
				_card_action_btn.disabled = true
				MenuTheme.apply_button(_card_action_btn, Color(0.55, 0.55, 0.62), 8, 12, 6)
			_card_secondary_btn.visible = false
			_card_panel.offset_top = -236
		else:
			# The Infinity Tower is never a map destination: it opens through
			# the Guardião da Torre NPC on the Praça do Castelo.
			if fast_travel:
				_card_action_btn.text = Locale.line(_lang, "map_tower_npc_hint")
				_card_action_btn.disabled = true
				MenuTheme.apply_button(_card_action_btn, Color(0.55, 0.55, 0.62), 8, 12, 6)
			else:
				_card_action_btn.text = Locale.line(_lang, "map_enter_tower")
				MenuTheme.apply_cta(_card_action_btn, MenuTheme.GOLD)
			_card_secondary_btn.visible = false
			_card_panel.offset_top = -236


func _find_landmark(id: String) -> Dictionary:
	for lm in LANDMARKS:
		if str(lm["id"]) == id:
			return lm
	return LANDMARKS[0]


## Custom interactive canvas drawing the Magnolia cartography texture, subtle
## territory arcs, curved bridge & sea routes, drifting ambient clouds, sea
## shimmer, 3-tier vector pins, and ornate golden compass rose.
class _MapCanvas:
	extends Control

	signal landmark_clicked(id: String)

	# Ambient cloud seeds: [base_x, y, rx, ry, speed, alpha]
	const CLOUD_SEEDS := [
		[0.14, 0.18, 0.085, 0.022, 0.0045, 0.045],
		[0.58, 0.12, 0.105, 0.024, 0.0038, 0.040],
		[0.82, 0.58, 0.090, 0.022, 0.0050, 0.045],
		[0.22, 0.64, 0.095, 0.024, 0.0032, 0.042],
		[0.44, 0.86, 0.085, 0.020, 0.0042, 0.038],
	]

	# Ocean shimmer seeds: [norm_x, norm_y, phase]
	const SEA_GLINTS := [
		[0.09, 0.42, 0.2],
		[0.14, 0.60, 1.4],
		[0.24, 0.78, 2.7],
		[0.37, 0.88, 4.1],
		[0.84, 0.18, 0.9],
		[0.93, 0.58, 2.2],
		[0.86, 0.78, 3.6],
		[0.64, 0.52, 5.0],
	]

	var map_texture: Texture2D
	var lang := "pt-BR"
	var selected_faction := "aethor"
	var castle_ruler_faction := ""
	var focused_id := "war"
	var hovered_id := ""
	var layer_filters := {
		"playable": true,
		"nation": true,
		"future": true,
	}

	var _zoom := 1.0
	var _target_zoom := 1.0
	var _pan := Vector2.ZERO
	var _target_pan := Vector2.ZERO
	var _dragging := false
	var _drag_moved := false
	var _drag_start := Vector2.ZERO
	var _last_mouse := Vector2.ZERO
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func step_zoom(delta_z: float) -> void:
		step_zoom_at(delta_z, size * 0.5)

	func step_zoom_at(delta_z: float, anchor: Vector2) -> void:
		var prev_rect := _rect_for(_target_zoom, _target_pan)
		var norm := Vector2(0.5, 0.5)
		if prev_rect.size.x > 1.0 and prev_rect.size.y > 1.0:
			norm = (anchor - prev_rect.position) / prev_rect.size
		var new_zoom := clampf(_target_zoom + delta_z, MenuMagnoliaMap.MIN_ZOOM, MenuMagnoliaMap.MAX_ZOOM)
		_target_zoom = new_zoom
		var base := _base_size()
		var new_size := base * new_zoom
		var desired_origin := anchor - Vector2(norm.x * new_size.x, norm.y * new_size.y)
		_target_pan = desired_origin - (size - new_size) * 0.5
		_target_pan = _clamped_pan(_target_pan, new_zoom)

	func focus_on_norm(norm_pos: Vector2) -> void:
		# Smoothly bring clicked landmark closer to the clear viewport center
		var base := _base_size()
		var cur_size := base * _target_zoom
		var view_target := Vector2(size.x * 0.54, size.y * 0.48)
		var desired_origin := view_target - Vector2(norm_pos.x * cur_size.x, norm_pos.y * cur_size.y)
		_target_pan = _clamped_pan(desired_origin - (size - cur_size) * 0.5, _target_zoom)

	func reset_view() -> void:
		_target_zoom = 1.0
		_target_pan = Vector2.ZERO

	func _process(delta: float) -> void:
		if DisplayServer.get_name() == "headless":
			return
		_t += delta
		var k := clampf(delta * 9.5, 0.0, 1.0)
		_zoom = lerpf(_zoom, _target_zoom, k)
		if not _dragging:
			_target_pan = _clamped_pan(_target_pan, _target_zoom)
			_pan = _pan.lerp(_target_pan, k)
		_pan = _clamped_pan(_pan, _zoom)
		queue_redraw()

	func _base_size() -> Vector2:
		var vw := size.x
		var vh := size.y
		if vw <= 1.0 or vh <= 1.0:
			return Vector2(1.0, 1.0)
		var aspect := 16.0 / 9.0
		if map_texture != null and map_texture.get_height() > 0:
			aspect = float(map_texture.get_width()) / float(map_texture.get_height())
		var base_w := vw
		var base_h := base_w / aspect
		if base_h < vh:
			base_h = vh
			base_w = base_h * aspect
		return Vector2(base_w, base_h)

	func _rect_for(z: float, p: Vector2) -> Rect2:
		var sz := _base_size() * z
		var origin := (size - sz) * 0.5 + p
		return Rect2(origin, sz)

	func _map_rect() -> Rect2:
		return _rect_for(_zoom, _pan)

	func _clamped_pan(p: Vector2, z: float) -> Vector2:
		if size.x <= 1.0 or size.y <= 1.0:
			return Vector2.ZERO
		var sz := _base_size() * z
		var max_x := maxf(0.0, (sz.x - size.x) * 0.5)
		var max_y := maxf(0.0, (sz.y - size.y) * 0.5)
		return Vector2(clampf(p.x, -max_x, max_x), clampf(p.y, -max_y, max_y))

	func _pin_screen_pos(norm_pos: Vector2, rect: Rect2) -> Vector2:
		return rect.position + Vector2(norm_pos.x * rect.size.x, norm_pos.y * rect.size.y)

	func _is_tier_visible(tier: String) -> bool:
		return bool(layer_filters.get(tier, true))

	func _hit_test(mouse_pos: Vector2) -> String:
		var rect := _map_rect()
		var best_id := ""
		var best_dist := 44.0
		for lm in MenuMagnoliaMap.LANDMARKS:
			var tier := str(lm.get("tier", "playable"))
			if not _is_tier_visible(tier):
				continue
			var p := _pin_screen_pos(lm["pos"] as Vector2, rect)
			var hit_r := 44.0 if tier == "playable" else (38.0 if tier == "nation" else 28.0)
			var d := mouse_pos.distance_to(p)
			if d < hit_r and d < best_dist:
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
					_target_pan = _pan
				else:
					var was_click := not _drag_moved
					_dragging = false
					if was_click:
						var hit := _hit_test(mb.position)
						if not hit.is_empty():
							landmark_clicked.emit(hit)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				step_zoom_at(0.28, mb.position)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				step_zoom_at(-0.28, mb.position)
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _dragging:
				var delta := mm.position - _last_mouse
				_last_mouse = mm.position
				if mm.position.distance_to(_drag_start) > 6.0:
					_drag_moved = true
				_pan = _clamped_pan(_pan + delta, _zoom)
				_target_pan = _pan
			else:
				hovered_id = _hit_test(mm.position)
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hovered_id.is_empty() else Control.CURSOR_DRAG

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.022, 0.032, 0.058))
		var rect := _map_rect()
		if map_texture != null:
			draw_texture_rect(map_texture, rect, false)

		# Subtle ocean shimmer glints
		_draw_sea_glints(rect)

		# Subtle dark edge vignettes for HUD readability
		draw_rect(Rect2(0, 0, size.x, 48), Color(0.018, 0.024, 0.048, 0.42))
		draw_rect(Rect2(0, size.y - 44, size.x, 44), Color(0.018, 0.024, 0.048, 0.36))

		# Curved war bridge routes & expedition sea route
		if _is_tier_visible("playable"):
			for route in MenuMagnoliaMap.CURVED_ROUTES:
				var a := _pin_screen_pos(route[0] as Vector2, rect)
				var ctrl := _pin_screen_pos(route[1] as Vector2, rect)
				var b := _pin_screen_pos(route[2] as Vector2, rect)
				var rkind := str(route[3])
				var col := Color(0.76, 0.64, 1.0, 0.42) if rkind == "sea" else Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.44)
				_draw_curved_route(a, ctrl, b, col, rkind == "sea")

		# Draw 3 tiers in back-to-front order: future -> nation -> playable
		for tier in ["future", "nation", "playable"]:
			if not _is_tier_visible(tier):
				continue
			for lm in MenuMagnoliaMap.LANDMARKS:
				if str(lm.get("tier", "")) != tier:
					continue
				_draw_landmark(lm, rect)

		# Ambient drifting translucent cloud wisps
		_draw_ambient_clouds(rect)

		# Ornate Golden Compass Rose (bottom-right ocean)
		_draw_compass_rose(Vector2(size.x - 56.0, size.y - 56.0), 28.0)

	func _draw_sea_glints(rect: Rect2) -> void:
		for g in SEA_GLINTS:
			var p := _pin_screen_pos(Vector2(float(g[0]), float(g[1])), rect)
			var wave := 0.5 + 0.5 * sin(_t * 1.45 + float(g[2]))
			var a := 0.05 + 0.14 * wave * wave
			var len_x := 8.0 + 9.0 * wave
			draw_line(p + Vector2(-len_x, 0), p + Vector2(len_x, 0), Color(0.76, 0.88, 1.0, a), 1.3, true)
			draw_line(p + Vector2(-len_x * 0.45, 3.0), p + Vector2(len_x * 0.45, 3.0), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, a * 0.55), 1.0, true)

	func _draw_ambient_clouds(rect: Rect2) -> void:
		for c in CLOUD_SEEDS:
			var nx := fposmod(float(c[0]) + _t * float(c[4]), 1.24) - 0.12
			var ny := float(c[1])
			var center := _pin_screen_pos(Vector2(nx, ny), rect)
			var rx := rect.size.x * float(c[2])
			var ry := rect.size.y * float(c[3])
			var alpha := float(c[5])
			var col := Color(0.84, 0.90, 0.98, alpha)
			# Soft multi-puff wisp using stretched circles
			draw_set_transform(center, 0.0, Vector2(1.0, ry / maxf(rx, 1.0)))
			draw_circle(Vector2.ZERO, rx, col)
			draw_circle(Vector2(-rx * 0.42, rx * 0.08), rx * 0.65, Color(col.r, col.g, col.b, alpha * 0.85))
			draw_circle(Vector2(rx * 0.46, -rx * 0.05), rx * 0.58, Color(col.r, col.g, col.b, alpha * 0.78))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_landmark(lm: Dictionary, rect: Rect2) -> void:
		var font := ThemeDB.fallback_font
		var id := str(lm["id"])
		var kind := str(lm["kind"])
		var tier := str(lm.get("tier", "playable"))
		var p := _pin_screen_pos(lm["pos"] as Vector2, rect)
		var is_nation_sel := (kind == "nation" and id == selected_faction)
		var is_focused := (id == focused_id)
		var is_hover := (id == hovered_id)

		var col := MenuTheme.GOLD
		if kind == "nation":
			col = Game.nation_color(id)
		elif kind == "future":
			col = Color(0.74, 0.66, 0.54, 0.88)
		elif kind == "zone":
			col = Color(0.45, 0.85, 0.65)
		elif id == "tower":
			col = Color(0.80, 0.62, 1.0)
		elif id == "war" and Game.FACTIONS.has(castle_ruler_faction):
			col = Game.nation_color(castle_ruler_faction).lerp(MenuTheme.GOLD, 0.45)

		# Territory aura halo (subtle dashed outer ring for nations & castle)
		if is_nation_sel or is_focused or is_hover:
			var halo_r := rect.size.x * float(lm["radius"]) * (0.96 + 0.04 * sin(_t * 2.5))
			var fill_a := 0.13 if is_nation_sel else (0.09 if tier != "future" else 0.06)
			draw_circle(p, halo_r, Color(col.r, col.g, col.b, fill_a))
			draw_arc(p, halo_r, 0.0, TAU, 52, Color(col.r, col.g, col.b, 0.44 if tier != "future" else 0.28), 1.5, true)
			if kind == "nation":
				draw_arc(p, halo_r * 0.82, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.22), 1.0, true)

		# Active sonar beacon for playable & selected nation pins
		if tier == "playable" or is_nation_sel or is_focused:
			var pulse_phase := fmod(_t * 0.62 + float(abs(id.hash()) % 10) * 0.1, 1.0)
			var base_pulse := 18.0 if tier == "playable" else 13.0
			var max_pulse := 44.0 if tier == "playable" else 32.0
			var pulse_r := lerpf(base_pulse, max_pulse, pulse_phase)
			var pulse_a := (1.0 - pulse_phase) * (0.70 if (is_focused or is_nation_sel) else 0.36)
			draw_arc(p, pulse_r, 0.0, TAU, 30, Color(col.r, col.g, col.b, pulse_a), 1.8, true)

		# Pin medallion sized by tier hierarchy
		var pin_r := 18.5 if tier == "playable" else (14.5 if tier == "nation" else 10.8)
		if is_hover or is_focused:
			pin_r += 2.2

		draw_circle(p + Vector2(0, 2.5), pin_r, Color(0.0, 0.0, 0.0, 0.65))
		var inner_bg := Color(0.055, 0.065, 0.105, 0.96) if tier != "future" else Color(0.065, 0.068, 0.085, 0.90)
		draw_circle(p, pin_r, inner_bg)
		draw_circle(p, pin_r - 2.6, Color(col.r * 0.26, col.g * 0.24, col.b * 0.24, 0.92))

		var ring_col := MenuTheme.GOLD_BRIGHT if (is_focused or is_nation_sel) else (col if tier == "playable" else Color(col.r, col.g, col.b, 0.75))
		draw_arc(p, pin_r, 0.0, TAU, 32, ring_col, 2.4 if tier == "playable" else 1.9, true)
		if tier == "playable":
			draw_arc(p, pin_r + 3.2, 0.0, TAU, 32, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.42), 1.1, true)

		# Distinct custom vector emblem inside the medallion
		if kind == "nation":
			MenuIcons.draw_nation_glyph(self, id, p, pin_r * 0.72, col)
		elif kind == "future":
			MenuIcons.draw_lock_glyph(self, p, pin_r * 0.56, col)
		elif kind == "zone":
			# Hunting zone: compass-star glyph
			var zs := pin_r * 0.52
			draw_arc(p, zs, 0.0, TAU, 24, col, 1.4, true)
			for k in 4:
				var za := float(k) * PI * 0.5
				draw_line(p + Vector2(cos(za), sin(za)) * (zs * 0.25), p + Vector2(cos(za), sin(za)) * zs, Color(1.0, 0.97, 0.88, 0.95), 1.6, true)
		elif id == "war":
			MenuIcons.draw_castle_glyph(self, p, pin_r * 0.56, col)
		else:
			MenuIcons.draw_tower_glyph(self, p, pin_r * 0.58, col)

		# Compact weekly ("Domingos") badge perched on the War Castle medallion
		if lm.has("badge_key"):
			var badge_txt := Locale.line(lang, str(lm["badge_key"]))
			var bsz := font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			var bw := bsz.x + 10.0
			var bh := 16.0
			var brect := Rect2(p.x + pin_r * 0.45, p.y - pin_r - 5.0, bw, bh)
			draw_rect(brect, Color(0.14, 0.10, 0.03, 0.95))
			draw_rect(brect, MenuTheme.GOLD_BRIGHT, false, 1.2)
			draw_string(font, Vector2(brect.position.x + 5.0, brect.position.y + 11.8), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, MenuTheme.GOLD_BRIGHT)

		# Nameplate pill (future pins stay compact until hovered/focused or zoomed in)
		var show_label := (tier != "future") or is_hover or is_focused or _zoom >= 1.55
		if show_label:
			var label_text := Game.nation_name(id) if kind == "nation" else Locale.line(lang, str(lm.get("name_key", "title")))
			if is_nation_sel:
				label_text = "★ " + label_text
			var fsize := 13 if (tier == "playable" or is_focused or is_hover or is_nation_sel) else (12 if tier == "nation" else 11)
			var text_sz := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
			var pill_w := text_sz.x + 18.0
			var pill_h := 22.0 if tier != "future" else 19.0
			var pill_rect := Rect2(p.x - pill_w * 0.5, p.y + pin_r + 6.0, pill_w, pill_h)
			var bg_a := 0.92 if tier != "future" else 0.84
			draw_rect(pill_rect, Color(0.038, 0.046, 0.078, bg_a))
			var border_c := col if (is_nation_sel or is_focused or tier == "playable") else Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.42 if tier == "nation" else 0.28)
			draw_rect(pill_rect, border_c, false, 1.5 if tier == "playable" else 1.2)
			var text_col := MenuTheme.GOLD_BRIGHT if (is_focused or is_nation_sel or tier == "playable") else (MenuTheme.TEXT_PRIMARY if tier == "nation" else Color(0.82, 0.78, 0.70, 0.92))
			var text_pos := Vector2(pill_rect.position.x + 9.0, pill_rect.position.y + (15.5 if tier != "future" else 13.5))
			draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, text_col)

	func _draw_curved_route(a: Vector2, ctrl: Vector2, b: Vector2, col: Color, is_sea: bool) -> void:
		var steps := 26
		var pts := PackedVector2Array()
		for i in steps + 1:
			var u := float(i) / float(steps)
			var inv := 1.0 - u
			pts.append(inv * inv * a + 2.0 * inv * u * ctrl + u * u * b)
		var dash_len := 8.0 if is_sea else 10.0
		var gap_len := 9.0 if is_sea else 6.5
		var period := dash_len + gap_len
		var phase := fmod(_t * (12.0 if is_sea else 16.0), period)
		var total_len := _approx_curve_len(pts)
		var acc := 0.0
		for i in pts.size() - 1:
			var p0 := pts[i]
			var p1 := pts[i + 1]
			var seg_len := p0.distance_to(p1)
			if seg_len < 0.01:
				continue
			var dir := (p1 - p0) / seg_len
			var local := 0.0
			while local < seg_len:
				var cycle_pos := fposmod(acc + local - phase, period)
				if cycle_pos < dash_len:
					var draw_d := minf(dash_len - cycle_pos, seg_len - local)
					# Skip very ends inside medallions
					if acc + local > 20.0 and acc + local + draw_d < total_len - 20.0:
						draw_line(p0 + dir * local, p0 + dir * (local + draw_d), col, 1.8 if not is_sea else 1.5, true)
					local += maxf(draw_d, 0.5)
				else:
					local += maxf(period - cycle_pos, 0.5)
			acc += seg_len

	func _approx_curve_len(pts: PackedVector2Array) -> float:
		var total := 0.0
		for i in pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
		return total

	func _draw_compass_rose(c: Vector2, r: float) -> void:
		draw_circle(c, r + 5.0, Color(0.032, 0.040, 0.070, 0.80))
		draw_arc(c, r + 5.0, 0.0, TAU, 36, MenuTheme.GOLD_DIM, 1.2, true)
		draw_arc(c, r * 0.65, 0.0, TAU, 28, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.26), 1.0, true)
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
