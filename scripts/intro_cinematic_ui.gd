class_name IntroCinematicUI
extends Control
## Post-auth cinematic introduction for LiberEther MMO:
##   Phase 1 — "LIBERETHER presents" Dark Arcane Gold studio splash (~4.5 s)
##   Phase 2 — Interactive 6-spread illustrated Chronicle of Netheriel (-1500)
## Plays the real menu soundtrack seamlessly via AudioDirector, with Ken Burns
## slow art animation, illuminated golden drop-caps, floating gold dust motes,
## clear mute indicator synced to SettingsStore, Skip (Esc), and 2D fold turns.

signal finished(completed: bool)

const SPLASH_FADE_IN := 0.8
const SPLASH_HOLD := 2.5
const SPLASH_DISSOLVE := 1.2
const PAGE_TURN_HALF := 0.19
const EXIT_FADE := 0.40
const KEN_BURNS_SEC := 9.5
const WHEEL_DEBOUNCE_MS := 220

var _active := false
var _closing := false
var _phase := "idle" # "idle" | "web_gate" | "splash" | "book"
var _restore_menu_music := true
var _spread_index := 0
var _last_wheel_ms := 0
var _display_font: Font = null
var _tex_cache := {}

var _splash_tween: Tween = null
var _turn_tween: Tween = null
var _exit_tween: Tween = null
var _kb_tween: Tween = null

var _backdrop: MenuTheme.EtherBackdrop
var _web_gate: Control
var _web_gate_lbl: Label
var _splash_root: Control
var _splash_card: Control
var _splash_title_lbl: Label
var _splash_presents_lbl: Label
var _splash_game_lbl: Label
var _splash_sub_lbl: Label

var _book_root: Control
var _tome_panel: PanelContainer
var _pages_shell: Control
var _spine_sweep: ColorRect
var _art_frame: PanelContainer
var _art_clip: Control
var _art_tex_rect: TextureRect
var _art_proc_host: Control
var _art_caption_lbl: Label
var _page_counter_lbl: Label
var _chapter_pill_lbl: Label
var _spread_title_lbl: Label
var _spread_sub_lbl: Label
var _spread_body_rtl: RichTextLabel
var _body_scroll: ScrollContainer
var _badges_row: HBoxContainer
var _prev_btn: Button
var _next_btn: Button
var _dot_buttons: Array[Button] = []
var _nav_hint_lbl: Label

var _mute_btn: Button
var _skip_btn: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_display_font = IntroLoreData.resolve_display_font()
	_build_ui()
	if not Game.settings_changed.is_connected(_sync_mute_button):
		Game.settings_changed.connect(_sync_mute_button)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.connect(_update_responsive_layout)
	_sync_mute_button()
	_update_responsive_layout()


func _exit_tree() -> void:
	if Game.settings_changed.is_connected(_sync_mute_button):
		Game.settings_changed.disconnect(_sync_mute_button)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.disconnect(_update_responsive_layout)
	_kill_tweens()


func is_active() -> bool:
	return _active


func play_intro(restore_menu_music: bool = true) -> void:
	_kill_tweens()
	_restore_menu_music = restore_menu_music
	_active = true
	_closing = false
	_spread_index = 0
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_preload_assets()
	_refresh_language()
	_sync_mute_button()
	_update_responsive_layout()
	_render_spread(0)

	if OS.has_feature("web"):
		_phase = "web_gate"
		_web_gate.visible = true
		_splash_root.visible = false
		_book_root.visible = false
		return

	_web_gate.visible = false
	_begin_splash_phase()


func _preload_assets() -> void:
	for path in IntroLoreData.preload_paths():
		if _tex_cache.has(path):
			continue
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				_tex_cache[path] = tex


func _begin_splash_phase() -> void:
	_phase = "splash"
	_web_gate.visible = false
	_splash_root.visible = true
	_splash_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_splash_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_splash_card.scale = Vector2(0.95, 0.95)
	_book_root.visible = false
	_book_root.modulate = Color(1.0, 1.0, 1.0, 0.0)

	AudioDirector.start_intro_music()

	call_deferred("_center_splash_pivot")
	_splash_tween = create_tween()
	_splash_tween.set_parallel(true)
	_splash_tween.tween_property(_splash_card, "modulate:a", 1.0, SPLASH_FADE_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_splash_tween.tween_property(_splash_card, "scale", Vector2(1.0, 1.0), SPLASH_FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_splash_tween.chain().tween_property(_splash_card, "scale", Vector2(1.035, 1.035), SPLASH_HOLD).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_splash_tween.chain().tween_callback(func() -> void:
		if not _active or _closing:
			return
		_phase = "book"
		_book_root.visible = true
		_book_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_start_ken_burns(IntroLoreData.get_spread(_spread_index))
	)
	_splash_tween.set_parallel(true)
	_splash_tween.tween_property(_splash_root, "modulate:a", 0.0, SPLASH_DISSOLVE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_splash_tween.tween_property(_book_root, "modulate:a", 1.0, SPLASH_DISSOLVE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_splash_tween.chain().tween_callback(func() -> void:
		_splash_root.visible = false
	)


func _center_splash_pivot() -> void:
	if _splash_card != null:
		_splash_card.pivot_offset = _splash_card.size * 0.5


func _jump_to_book_now() -> void:
	if _splash_tween != null and _splash_tween.is_valid():
		_splash_tween.kill()
	_splash_tween = null
	_phase = "book"
	_splash_root.visible = false
	_book_root.visible = true
	_book_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_start_ken_burns(IntroLoreData.get_spread(_spread_index))


func _input(event: InputEvent) -> void:
	if not _active or not visible:
		return

	if _phase == "web_gate":
		if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or (event is InputEventKey and (event as InputEventKey).pressed):
			get_viewport().set_input_as_handled()
			_begin_splash_phase()
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_TAB or key.keycode == KEY_BACKTAB or key.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			return
		if key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_finish(false)
			return
		if key.keycode == KEY_M:
			get_viewport().set_input_as_handled()
			_toggle_mute()
			return
		if _phase == "splash":
			if key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT]:
				get_viewport().set_input_as_handled()
				_jump_to_book_now()
			return
		if _phase == "book":
			if key.keycode in [KEY_RIGHT, KEY_D, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				get_viewport().set_input_as_handled()
				_on_next_pressed()
			elif key.keycode in [KEY_LEFT, KEY_A]:
				get_viewport().set_input_as_handled()
				_on_prev_pressed()
			return

	if _phase == "book" and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_UP):
			var now_ms := Time.get_ticks_msec()
			if now_ms - _last_wheel_ms >= WHEEL_DEBOUNCE_MS:
				_last_wheel_ms = now_ms
				if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					_turn_to_spread(_spread_index + 1)
				else:
					_turn_to_spread(_spread_index - 1)
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	# Solid opaque full-screen base so zero pixels of MainMenu or 3D world bleed through
	var solid_bg := ColorRect.new()
	solid_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	solid_bg.color = Color(0.022, 0.024, 0.044, 1.0)
	solid_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(solid_bg)

	_backdrop = MenuTheme.EtherBackdrop.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.set_nation_color(MenuTheme.GOLD)
	add_child(_backdrop)

	var vignette := _VignetteOverlay.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vignette)

	_build_splash_layer()
	_build_book_layer()
	_build_web_gate_layer()

	# Subtle floating golden dust motes drifting across the chronicle
	var dust := _GoldenDustOverlay.new()
	dust.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dust)

	_build_persistent_controls()


func _build_web_gate_layer() -> void:
	_web_gate = Control.new()
	_web_gate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_web_gate.visible = false
	add_child(_web_gate)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.024, 0.045, 0.88)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_web_gate.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_web_gate.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 36, 26))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var gate_logo := MenuTheme.make_logo(72)
	gate_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(gate_logo)

	var brand := MenuTheme.make_label("LIBERETHER", 32, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_apply_display_font(brand)
	box.add_child(brand)

	_web_gate_lbl = MenuTheme.make_label("", 14, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_web_gate_lbl)


func _build_splash_layer() -> void:
	_splash_root = Control.new()
	_splash_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_splash_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splash_root.visible = false
	add_child(_splash_root)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splash_root.add_child(center)

	_splash_card = VBoxContainer.new()
	(_splash_card as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_splash_card as VBoxContainer).add_theme_constant_override("separation", 12)
	_splash_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_splash_card)

	var crest := _SplashCrest.new()
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_splash_card.add_child(crest)

	_splash_title_lbl = MenuTheme.make_label("L I B E R E T H E R", 46, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_splash_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_splash_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_splash_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_apply_display_font(_splash_title_lbl)
	_splash_card.add_child(_splash_title_lbl)

	var rule := _OrnamentalRule.new()
	rule.custom_minimum_size = Vector2(320, 14)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_splash_card.add_child(rule)

	_splash_presents_lbl = MenuTheme.make_label("presents", 19, MenuTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_apply_display_font(_splash_presents_lbl)
	_splash_card.add_child(_splash_presents_lbl)

	_splash_game_lbl = MenuTheme.make_label("Dungeons and Wars", 28, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_apply_display_font(_splash_game_lbl)
	_splash_card.add_child(_splash_game_lbl)

	_splash_sub_lbl = MenuTheme.make_label("CHRONICLE OF NETHERIEL · -1500", 12, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_splash_card.add_child(_splash_sub_lbl)


func _build_book_layer() -> void:
	_book_root = Control.new()
	_book_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_book_root.visible = false
	add_child(_book_root)

	# Clickable left/right outer page-turn margin hotzones
	var left_hot := Button.new()
	left_hot.anchor_left = 0.0
	left_hot.anchor_right = 0.09
	left_hot.anchor_top = 0.10
	left_hot.anchor_bottom = 0.88
	left_hot.flat = true
	left_hot.focus_mode = Control.FOCUS_NONE
	left_hot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	left_hot.pressed.connect(_on_prev_pressed)
	_book_root.add_child(left_hot)

	var right_hot := Button.new()
	right_hot.anchor_left = 0.91
	right_hot.anchor_right = 1.0
	right_hot.anchor_top = 0.10
	right_hot.anchor_bottom = 0.88
	right_hot.flat = true
	right_hot.focus_mode = Control.FOCUS_NONE
	right_hot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	right_hot.pressed.connect(_on_next_pressed)
	_book_root.add_child(right_hot)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_book_root.add_child(center)

	var outer_col := VBoxContainer.new()
	outer_col.alignment = BoxContainer.ALIGNMENT_CENTER
	outer_col.add_theme_constant_override("separation", 10)
	center.add_child(outer_col)

	# Ornate open-tome outer frame
	_tome_panel = PanelContainer.new()
	_tome_panel.custom_minimum_size = Vector2(1060, 560)
	var tome_style := MenuTheme.panel_box(Color(0.055, 0.052, 0.080, 0.98), MenuTheme.GOLD_DIM, 16, 2, 18, 16)
	tome_style.shadow_size = 26
	tome_style.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	_tome_panel.add_theme_stylebox_override("panel", tome_style)
	outer_col.add_child(_tome_panel)

	var tome_stack := Control.new()
	tome_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tome_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tome_panel.add_child(tome_stack)

	var tome_vbox := VBoxContainer.new()
	tome_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tome_vbox.add_theme_constant_override("separation", 12)
	tome_stack.add_child(tome_vbox)

	# Two-page spread container (animated on page turns)
	_pages_shell = Control.new()
	_pages_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pages_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages_shell.clip_contents = true
	tome_vbox.add_child(_pages_shell)

	var pages_row := HBoxContainer.new()
	pages_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pages_row.add_theme_constant_override("separation", 0)
	_pages_shell.add_child(pages_row)

	# LEFT PAGE — Framed illustration with Ken Burns clip + caption
	var left_page := PanelContainer.new()
	left_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_page.size_flags_stretch_ratio = 1.08
	left_page.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.072, 0.067, 0.100, 0.97), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.28), 10, 1, 16, 14))
	pages_row.add_child(left_page)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 9)
	left_page.add_child(left_col)

	_art_frame = PanelContainer.new()
	_art_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_art_frame.clip_contents = true
	_art_frame.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.032, 0.036, 0.060, 1.0), MenuTheme.GOLD, 10, 1, 3, 3))
	left_col.add_child(_art_frame)

	_art_clip = Control.new()
	_art_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_art_clip.clip_contents = true
	_art_frame.add_child(_art_clip)

	_art_tex_rect = TextureRect.new()
	_art_tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_clip.add_child(_art_tex_rect)

	_art_proc_host = Control.new()
	_art_proc_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_proc_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_clip.add_child(_art_proc_host)

	var art_filigree := MenuTheme.FiligreeFrame.new()
	art_filigree.corner_size = 16.0
	_art_clip.add_child(art_filigree)

	var cap_row := HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 8)
	left_col.add_child(cap_row)

	_art_caption_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	_art_caption_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cap_row.add_child(_art_caption_lbl)

	_page_counter_lbl = MenuTheme.make_label("", 11, MenuTheme.GOLD)
	cap_row.add_child(_page_counter_lbl)

	# CENTER SPINE SHADOW
	var spine := _BookSpine.new()
	spine.custom_minimum_size = Vector2(22, 0)
	pages_row.add_child(spine)

	# RIGHT PAGE — Chapter numeral, gold title, illuminated drop-cap prose, badges
	var right_page := PanelContainer.new()
	right_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_page.size_flags_stretch_ratio = 0.96
	right_page.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.080, 0.074, 0.106, 0.97), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.28), 10, 1, 24, 18))
	pages_row.add_child(right_page)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right_page.add_child(right_col)

	var chap_hdr := HBoxContainer.new()
	chap_hdr.add_theme_constant_override("separation", 10)
	chap_hdr.alignment = BoxContainer.ALIGNMENT_BEGIN
	right_col.add_child(chap_hdr)

	var chap_badge := PanelContainer.new()
	chap_badge.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.20, 0.155, 0.072, 0.96), MenuTheme.GOLD, 8, 1, 12, 4))
	_chapter_pill_lbl = MenuTheme.make_label("I", 14, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_apply_display_font(_chapter_pill_lbl)
	chap_badge.add_child(_chapter_pill_lbl)
	chap_hdr.add_child(chap_badge)

	_spread_sub_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD)
	_spread_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spread_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chap_hdr.add_child(_spread_sub_lbl)

	_spread_title_lbl = MenuTheme.make_label("", 27, MenuTheme.GOLD_BRIGHT)
	_spread_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spread_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	_spread_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_apply_display_font(_spread_title_lbl)
	right_col.add_child(_spread_title_lbl)

	var right_rule := _OrnamentalRule.new()
	right_rule.custom_minimum_size = Vector2(0, 12)
	right_col.add_child(right_rule)

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(_body_scroll)

	_spread_body_rtl = RichTextLabel.new()
	_spread_body_rtl.bbcode_enabled = true
	_spread_body_rtl.fit_content = true
	_spread_body_rtl.scroll_active = false
	_spread_body_rtl.selection_enabled = false
	_spread_body_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spread_body_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spread_body_rtl.add_theme_font_size_override("normal_font_size", 15)
	_spread_body_rtl.add_theme_font_size_override("bold_font_size", 15)
	_spread_body_rtl.add_theme_color_override("default_color", Color(0.94, 0.91, 0.85, 0.97))
	_spread_body_rtl.add_theme_constant_override("line_separation", 6)
	_body_scroll.add_child(_spread_body_rtl)

	_badges_row = HBoxContainer.new()
	_badges_row.add_theme_constant_override("separation", 8)
	right_col.add_child(_badges_row)

	# Spine sweep shadow used during the 2D fold animation
	_spine_sweep = ColorRect.new()
	_spine_sweep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spine_sweep.color = Color(0.02, 0.02, 0.04, 0.0)
	_spine_sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages_shell.add_child(_spine_sweep)

	# Bottom navigation bar inside the tome
	var nav_bar := HBoxContainer.new()
	nav_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_bar.add_theme_constant_override("separation", 12)
	tome_vbox.add_child(nav_bar)

	_prev_btn = Button.new()
	_prev_btn.custom_minimum_size = Vector2(152, 38)
	_prev_btn.focus_mode = Control.FOCUS_NONE
	_prev_btn.add_theme_font_size_override("font_size", 13)
	MenuTheme.apply_button(_prev_btn, MenuTheme.GOLD, 8, 14, 6)
	_prev_btn.pressed.connect(_on_prev_pressed)
	nav_bar.add_child(_prev_btn)

	var dots_row := HBoxContainer.new()
	dots_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_row.add_theme_constant_override("separation", 8)
	nav_bar.add_child(dots_row)

	_dot_buttons.clear()
	for i in IntroLoreData.spread_count():
		var spread := IntroLoreData.get_spread(i)
		var dbtn := Button.new()
		dbtn.text = str(spread.get("roman", str(i + 1)))
		dbtn.custom_minimum_size = Vector2(38, 30)
		dbtn.focus_mode = Control.FOCUS_NONE
		dbtn.add_theme_font_size_override("font_size", 11)
		dbtn.pressed.connect(_turn_to_spread.bind(i))
		dots_row.add_child(dbtn)
		_dot_buttons.append(dbtn)

	_next_btn = Button.new()
	_next_btn.custom_minimum_size = Vector2(194, 38)
	_next_btn.focus_mode = Control.FOCUS_NONE
	_next_btn.add_theme_font_size_override("font_size", 13)
	_next_btn.pressed.connect(_on_next_pressed)
	nav_bar.add_child(_next_btn)

	var outer_filigree := MenuTheme.FiligreeFrame.new()
	outer_filigree.corner_size = 18.0
	tome_stack.add_child(outer_filigree)

	_nav_hint_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_SUBTLE, HORIZONTAL_ALIGNMENT_CENTER)
	outer_col.add_child(_nav_hint_lbl)


func _build_persistent_controls() -> void:
	# Top-right Mute/Unmute toggle (prominently highlights muted state)
	_mute_btn = Button.new()
	_mute_btn.anchor_left = 1.0
	_mute_btn.anchor_right = 1.0
	_mute_btn.anchor_top = 0.0
	_mute_btn.anchor_bottom = 0.0
	_mute_btn.offset_left = -196
	_mute_btn.offset_right = -20
	_mute_btn.offset_top = 18
	_mute_btn.offset_bottom = 52
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_mute_btn, MenuTheme.GOLD, 8, 12, 6)
	_mute_btn.pressed.connect(_toggle_mute)
	add_child(_mute_btn)

	# Bottom-right Skip Intro button
	_skip_btn = Button.new()
	_skip_btn.anchor_left = 1.0
	_skip_btn.anchor_right = 1.0
	_skip_btn.anchor_top = 1.0
	_skip_btn.anchor_bottom = 1.0
	_skip_btn.offset_left = -182
	_skip_btn.offset_right = -20
	_skip_btn.offset_top = -54
	_skip_btn.offset_bottom = -18
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_skip_btn, MenuTheme.GOLD_DIM, 8, 14, 6)
	_skip_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_finish(false)
	)
	add_child(_skip_btn)


func _update_responsive_layout() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _tome_panel == null:
		return
	var vp_size := get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)
	var target_w := clampf(vp_size.x * 0.88, 860.0, 1480.0)
	var target_h := clampf(vp_size.y * 0.82, 500.0, 860.0)
	_tome_panel.custom_minimum_size = Vector2(target_w, target_h)


func _refresh_language() -> void:
	var lang := Game.lang
	if _splash_presents_lbl != null:
		_splash_presents_lbl.text = Locale.line(lang, "intro_presents")
	if _splash_game_lbl != null:
		_splash_game_lbl.text = Locale.line(lang, "intro_game_title")
	if _splash_sub_lbl != null:
		_splash_sub_lbl.text = Locale.line(lang, "intro_splash_sub")
	if _web_gate_lbl != null:
		_web_gate_lbl.text = Locale.line(lang, "intro_click_begin")
	if _skip_btn != null:
		_skip_btn.text = Locale.line(lang, "intro_skip")
	if _prev_btn != null:
		_prev_btn.text = Locale.line(lang, "intro_prev")
	if _nav_hint_lbl != null:
		_nav_hint_lbl.text = Locale.line(lang, "intro_nav_hint")
	_sync_mute_button()


func _sync_mute_button() -> void:
	if _mute_btn == null:
		return
	var muted := bool(Game.settings.get("muted", false))
	var lang := Game.lang
	if muted:
		_mute_btn.text = "🔇  " + Locale.line(lang, "intro_unmute")
		MenuTheme.apply_button(_mute_btn, MenuTheme.DANGER, 8, 12, 6)
	else:
		_mute_btn.text = "🔊  " + Locale.line(lang, "intro_mute")
		MenuTheme.apply_button(_mute_btn, MenuTheme.GOLD, 8, 12, 6)


func _toggle_mute() -> void:
	var muted := bool(Game.settings.get("muted", false))
	Game.update_settings({"muted": not muted}, true)
	if not bool(Game.settings.get("muted", false)):
		AudioDirector.play_ui("ui_click")


func _on_prev_pressed() -> void:
	if _spread_index <= 0:
		return
	_turn_to_spread(_spread_index - 1)


func _on_next_pressed() -> void:
	if _spread_index >= IntroLoreData.spread_count() - 1:
		AudioDirector.play_ui("ui_confirm")
		_finish(true)
		return
	_turn_to_spread(_spread_index + 1)


func _turn_to_spread(target_index: int) -> void:
	var clamped := clampi(target_index, 0, IntroLoreData.spread_count() - 1)
	if clamped == _spread_index or _closing:
		return
	AudioDirector.play_page_turn()
	if _turn_tween != null and _turn_tween.is_valid():
		_turn_tween.kill()
		_pages_shell.scale = Vector2.ONE
		_spine_sweep.color.a = 0.0

	_pages_shell.pivot_offset = _pages_shell.size * 0.5
	_turn_tween = create_tween()
	_turn_tween.set_parallel(true)
	_turn_tween.tween_property(_pages_shell, "scale:x", 0.04, PAGE_TURN_HALF).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_turn_tween.tween_property(_spine_sweep, "color:a", 0.42, PAGE_TURN_HALF).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_turn_tween.chain().tween_callback(func() -> void:
		_spread_index = clamped
		_render_spread(_spread_index)
	)
	_turn_tween.set_parallel(true)
	_turn_tween.tween_property(_pages_shell, "scale:x", 1.0, PAGE_TURN_HALF).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_turn_tween.tween_property(_spine_sweep, "color:a", 0.0, PAGE_TURN_HALF).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_turn_tween.chain().tween_callback(func() -> void:
		_start_ken_burns(IntroLoreData.get_spread(_spread_index))
	)


func _render_spread(index: int) -> void:
	var spread := IntroLoreData.get_spread(index)
	if spread.is_empty():
		return
	var lang := Game.lang
	var roman := str(spread.get("roman", str(index + 1)))
	var accent: Color = spread.get("accent", MenuTheme.GOLD)
	_backdrop.set_nation_color(accent)

	_chapter_pill_lbl.text = roman
	_spread_title_lbl.text = Locale.line(lang, str(spread["title_key"]))
	_spread_sub_lbl.text = Locale.line(lang, str(spread["subtitle_key"]))
	_spread_body_rtl.text = IntroLoreData.format_illuminated_bbcode(Locale.line(lang, str(spread["body_key"])))
	_art_caption_lbl.text = Locale.line(lang, str(spread["caption_key"]))
	_page_counter_lbl.text = Locale.line(lang, "intro_page_counter") % [roman, index + 1, IntroLoreData.spread_count()]
	if _body_scroll != null:
		_body_scroll.scroll_vertical = 0

	# Lore badge pills
	for child in _badges_row.get_children():
		child.queue_free()
	var badge_keys: Array = spread.get("badge_keys", [])
	for bk in badge_keys:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(accent.r * 0.14, accent.g * 0.13, accent.b * 0.16, 0.92), Color(accent.r, accent.g, accent.b, 0.48), 6, 1, 10, 4))
		var blbl := MenuTheme.make_label(Locale.line(lang, str(bk)), 11, MenuTheme.GOLD_BRIGHT)
		pill.add_child(blbl)
		_badges_row.add_child(pill)

	# Illustration or procedural fallback composition
	_render_spread_art(spread, lang)

	# Navigation button states
	var is_first := index <= 0
	var is_last := index >= IntroLoreData.spread_count() - 1
	_prev_btn.disabled = is_first
	if is_last:
		_next_btn.text = Locale.line(lang, "intro_enter_magnolia")
		MenuTheme.apply_cta(_next_btn, MenuTheme.GOLD)
	else:
		_next_btn.text = Locale.line(lang, "intro_next")
		MenuTheme.apply_button(_next_btn, MenuTheme.GOLD, 8, 16, 6)

	for i in _dot_buttons.size():
		MenuTheme.apply_pill(_dot_buttons[i], i == index, MenuTheme.GOLD)


func _render_spread_art(spread: Dictionary, lang: String) -> void:
	_stop_ken_burns()
	for child in _art_proc_host.get_children():
		child.queue_free()

	var primary_path := str(spread.get("art_path", ""))
	var fallback_path := str(spread.get("fallback_art", ""))
	var kind := str(spread.get("fallback_kind", "map"))

	var primary_tex: Texture2D = _tex_cache.get(primary_path, null)
	if primary_tex != null:
		_art_tex_rect.texture = primary_tex
		_art_tex_rect.visible = true
		return

	var fallback_tex: Texture2D = _tex_cache.get(fallback_path, null)
	if fallback_tex != null:
		_art_tex_rect.texture = fallback_tex
		_art_tex_rect.visible = true
		if kind == "castle" or kind == "call":
			_add_art_overlay_badge(kind, lang)
		return

	# Pure procedural dark-arcane composition when no texture exists for this spread
	_art_tex_rect.texture = null
	_art_tex_rect.visible = false
	if kind == "nations":
		_build_nations_showcase(lang)
	elif kind == "classes":
		_build_classes_showcase(lang)
	else:
		_build_emblem_placeholder(spread)


func _stop_ken_burns() -> void:
	if _kb_tween != null and _kb_tween.is_valid():
		_kb_tween.kill()
	_kb_tween = null
	if _art_tex_rect != null:
		_art_tex_rect.scale = Vector2.ONE
		_art_tex_rect.position = Vector2.ZERO


func _start_ken_burns(spread: Dictionary) -> void:
	_stop_ken_burns()
	if _art_tex_rect == null or not _art_tex_rect.visible or _art_tex_rect.texture == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	var sz := _art_clip.size if _art_clip != null else _art_tex_rect.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		call_deferred("_start_ken_burns", spread)
		return
	_art_tex_rect.pivot_offset = sz * 0.5
	var pan_frac: Vector2 = spread.get("kb_pan", Vector2(0.012, -0.008))
	var target_pos := Vector2(sz.x * pan_frac.x, sz.y * pan_frac.y)
	_kb_tween = create_tween()
	_kb_tween.set_parallel(true)
	_kb_tween.tween_property(_art_tex_rect, "scale", Vector2(1.065, 1.065), KEN_BURNS_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_kb_tween.tween_property(_art_tex_rect, "position", target_pos, KEN_BURNS_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _add_art_overlay_badge(kind: String, _lang: String) -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.035, 0.06, 0.30)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(center)

	var ring := PanelContainer.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.045, 0.052, 0.088, 0.84), MenuTheme.GOLD, 16, 2, 20, 14))
	center.add_child(ring)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_child(row)

	if kind == "castle":
		for code in ["aethor", "uni", "drakhar"]:
			row.add_child(MenuIcons.NationCrest.new(code, Game.nation_color(code), 38.0))
	else:
		var crest := _SplashCrest.new()
		crest.custom_minimum_size = Vector2(56, 56)
		row.add_child(crest)
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := MenuTheme.make_label("NETHERIEL · -1500", 16, MenuTheme.GOLD_BRIGHT)
		_apply_display_font(lbl)
		col.add_child(lbl)
		row.add_child(col)


func _build_nations_showcase(lang: String) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.042, 0.048, 0.08, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	var entries := [
		{"code": "aethor", "badge_key": "lore_s2_b1"},
		{"code": "uni", "badge_key": "lore_s2_b2"},
		{"code": "drakhar", "badge_key": "lore_s2_b3"},
	]
	for e in entries:
		var code := str(e["code"])
		var col := Game.nation_color(code)
		var banner := PanelContainer.new()
		banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		banner.size_flags_vertical = Control.SIZE_EXPAND_FILL
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(col.r * 0.14 + 0.04, col.g * 0.14 + 0.04, col.b * 0.14 + 0.06, 0.94), col, 12, 2, 10, 14))
		row.add_child(banner)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 10)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(vbox)

		var crest := MenuIcons.NationCrest.new(code, col, 64.0)
		crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vbox.add_child(crest)

		var nlbl := MenuTheme.make_label(Game.nation_name(code), 16, col.lerp(Color.WHITE, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
		_apply_display_font(nlbl)
		vbox.add_child(nlbl)

		var dir_lbl := MenuTheme.make_label(Locale.line(lang, str(e["badge_key"])), 11, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		dir_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(dir_lbl)


func _build_classes_showcase(lang: String) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.042, 0.046, 0.078, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(margin)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(grid)

	for code in SkillData.CLASSES:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.075, 0.082, 0.125, 0.95), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.36), 10, 1, 10, 8))
		grid.add_child(card)

		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		hbox.add_theme_constant_override("separation", 10)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(hbox)

		var emb := MenuIcons.ClassEmblem.new(code, 44.0)
		emb.active = true
		hbox.add_child(emb)

		var text_col := VBoxContainer.new()
		text_col.alignment = BoxContainer.ALIGNMENT_CENTER
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 2)
		text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(text_col)

		var cname := MenuTheme.make_label(str(SkillData.CLASS_NAMES.get(code, code)), 14, MenuTheme.GOLD_BRIGHT)
		_apply_display_font(cname)
		text_col.add_child(cname)

		var crole := MenuTheme.make_label(Locale.line(lang, "class_role_" + str(code)), 11, MenuTheme.TEXT_MUTED)
		crole.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_col.add_child(crole)


func _build_emblem_placeholder(spread: Dictionary) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.045, 0.05, 0.085, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_proc_host.add_child(center)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)

	var crest := _SplashCrest.new()
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(crest)

	var roman := MenuTheme.make_label(str(spread.get("roman", "I")), 24, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_apply_display_font(roman)
	col.add_child(roman)


func _finish(completed: bool) -> void:
	if _closing:
		return
	_closing = true
	_kill_tweens()
	Game.mark_intro_seen()
	AudioDirector.end_intro_music(_restore_menu_music)

	_exit_tween = create_tween()
	_exit_tween.tween_property(self, "modulate:a", 0.0, EXIT_FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_exit_tween.tween_callback(func() -> void:
		_active = false
		_closing = false
		_phase = "idle"
		visible = false
		modulate = Color(1.0, 1.0, 1.0, 1.0)
		finished.emit(completed)
	)


func _kill_tweens() -> void:
	for tw in [_splash_tween, _turn_tween, _exit_tween, _kb_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	_splash_tween = null
	_turn_tween = null
	_exit_tween = null
	_kb_tween = null


func _apply_display_font(lbl: Label) -> void:
	if _display_font != null and lbl != null:
		lbl.add_theme_font_override("font", _display_font)


## Soft atmospheric radial vignette for dark-epic framing.
class _VignetteOverlay:
	extends Control

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		var border := minf(w, h) * 0.14
		var steps := 6
		for i in steps:
			var frac := 1.0 - float(i) / float(steps)
			var alpha := 0.16 * frac * frac
			var pad := border * (float(i) / float(steps))
			var col := Color(0.01, 0.012, 0.024, alpha)
			draw_rect(Rect2(0.0, pad, w, border / float(steps) + 1.0), col)
			draw_rect(Rect2(0.0, h - pad - border / float(steps), w, border / float(steps) + 1.0), col)
			draw_rect(Rect2(pad, 0.0, border / float(steps) + 1.0, h), col)
			draw_rect(Rect2(w - pad - border / float(steps), 0.0, border / float(steps) + 1.0, h), col)


## Subtle drifting golden ether dust motes floating above the tome.
class _GoldenDustOverlay:
	extends Control

	var _t := 0.0
	var _motes: Array[Dictionary] = []

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 15009
		for _i in 26:
			_motes.append({
				"x": rng.randf(),
				"y": rng.randf(),
				"r": rng.randf_range(1.0, 2.3),
				"speed": rng.randf_range(0.006, 0.018),
				"phase": rng.randf_range(0.0, TAU),
			})

	func _process(delta: float) -> void:
		if DisplayServer.get_name() == "headless" or not is_visible_in_tree():
			return
		_t += delta
		for m in _motes:
			var y := float(m["y"]) - float(m["speed"]) * delta
			if y < -0.03:
				y = 1.03
			m["y"] = y
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		for m in _motes:
			var mx := float(m["x"]) * w + sin(_t * 0.7 + float(m["phase"])) * 18.0
			var my := float(m["y"]) * h
			var twinkle := 0.35 + 0.65 * sin(_t * 1.9 + float(m["phase"]))
			var r := float(m["r"])
			draw_circle(Vector2(mx, my), r * 2.2, Color(MenuTheme.GOLD_BRIGHT.r, MenuTheme.GOLD_BRIGHT.g, MenuTheme.GOLD_BRIGHT.b, 0.07 * twinkle))
			draw_circle(Vector2(mx, my), r, Color(MenuTheme.GOLD_BRIGHT.r, MenuTheme.GOLD_BRIGHT.g, MenuTheme.GOLD_BRIGHT.b, 0.34 * twinkle))


## Procedural golden compass-star emblem used on the studio splash.
class _SplashCrest:
	extends Control
	## Official LiberEther mark (red Ethereum diamond) over a soft red Ether glow.

	var _tex: Texture2D = MenuTheme.logo_texture()
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(200, 200)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pulse := 0.5 + 0.5 * sin(_t * 1.6)
		for i in range(6):
			var f := float(i) / 5.0
			var a := (0.05 + 0.05 * pulse) * (1.0 - f)
			draw_circle(c, r * (1.0 - f * 0.6), Color(MenuTheme.LOGO_RED.r, MenuTheme.LOGO_RED.g, MenuTheme.LOGO_RED.b, a))
		draw_arc(c, r * 0.97, 0.0, TAU, 64, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.55), 1.6, true)
		if _tex != null:
			var side := r * 1.5
			draw_texture_rect(_tex, Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side)), false)


## Subtle gold ornamental hairline with central diamond.
class _OrnamentalRule:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var y := size.y * 0.5
		if w <= 24.0:
			return
		var mid := w * 0.5
		var dim := Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.35)
		draw_line(Vector2(0.0, y), Vector2(mid - 10.0, y), dim, 1.2, true)
		draw_line(Vector2(mid + 10.0, y), Vector2(w, y), dim, 1.2, true)
		var dia := PackedVector2Array([
			Vector2(mid, y - 4.5),
			Vector2(mid + 6.0, y),
			Vector2(mid, y + 4.5),
			Vector2(mid - 6.0, y),
		])
		draw_colored_polygon(dia, MenuTheme.GOLD)


## Center grimoire spine depth gradient between the two open pages.
class _BookSpine:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		var strips := 8
		for i in strips:
			var frac := float(i) / float(strips)
			var dist := absf(frac - 0.5) * 2.0
			var alpha := 0.58 * (1.0 - dist * dist)
			draw_rect(Rect2(w * frac, 0.0, w / float(strips) + 1.0, h), Color(0.015, 0.015, 0.025, alpha))
		draw_line(Vector2(w * 0.5, 4.0), Vector2(w * 0.5, h - 4.0), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25), 1.0, true)
