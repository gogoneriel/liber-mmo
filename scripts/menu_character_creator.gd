class_name MenuCharacterCreator
extends PanelContainer
## Interactive Character Creator panel inside the Hero Hub:
## lets players choose Male / Female, toggle Helmet / Bare Face preview,
## customize Face sculpt, Hairstyle, Facial Hair, Skin / Hair / Eye palettes,
## and cosmetic Height & Weight sliders with instant 3D turntable updates.

signal appearance_changed(appearance: Dictionary)
signal camera_focus_requested(mode: String)

var _lang := "pt-BR"
var _appearance: Dictionary = CharacterAppearance.defaults()
var _accent := MenuTheme.GOLD
var _updating_ui := false

var _lbl_title: Label
var _cam_face_btn: Button
var _cam_body_btn: Button
var _random_btn: Button
var _reset_btn: Button

var _lbl_gender: Label
var _btn_male: Button
var _btn_female: Button

var _lbl_headgear: Label
var _btn_helmet_on: Button
var _btn_helmet_off: Button

var _lbl_face: Label
var _face_buttons: Array[Button] = []

var _hair_section: VBoxContainer
var _lbl_hair: Label
var _hair_buttons: Array[Button] = []

var _beard_section: VBoxContainer
var _lbl_beard: Label
var _beard_buttons: Array[Button] = []

var _palette_section: VBoxContainer
var _lbl_skin: Label
var _skin_buttons: Array[Button] = []

var _lbl_hair_color: Label
var _hair_color_buttons: Array[Button] = []

var _lbl_eye_color: Label
var _eye_color_buttons: Array[Button] = []

var _lbl_height: Label
var _lbl_height_val: Label
var _slider_height: HSlider

var _lbl_weight: Label
var _lbl_weight_val: Label
var _slider_weight: HSlider


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 14, 1, 14, 12))
	_build_ui()


func set_embedded(embedded: bool) -> void:
	if embedded:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		if _lbl_title != null:
			_lbl_title.visible = false
	else:
		add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 14, 1, 14, 12))
		if _lbl_title != null:
			_lbl_title.visible = true


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(root)

	# Header: title + camera focus quick buttons
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	_lbl_title = MenuTheme.make_label("Criar Personagem", 16, MenuTheme.GOLD_BRIGHT)
	_lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_lbl_title)

	_cam_face_btn = Button.new()
	_cam_face_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cam_face_btn, MenuTheme.GOLD, 6, 8, 4)
	_cam_face_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		camera_focus_requested.emit("face")
	)
	hdr.add_child(_cam_face_btn)

	_cam_body_btn = Button.new()
	_cam_body_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cam_body_btn, MenuTheme.GOLD, 6, 8, 4)
	_cam_body_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		camera_focus_requested.emit("full")
	)
	hdr.add_child(_cam_body_btn)
	root.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# 1. Gender + Helmet Preview stacked cleanly (fits narrow floating cards with zero clipping)
	var helm_box := _section_box(body, false)
	_lbl_gender = MenuTheme.make_label("Gênero", 11, MenuTheme.GOLD)
	helm_box.add_child(_lbl_gender)
	var gender_row := HBoxContainer.new()
	gender_row.add_theme_constant_override("separation", 6)
	_btn_male = _pill_button()
	_btn_male.pressed.connect(_set_gender.bind("male"))
	_btn_female = _pill_button()
	_btn_female.pressed.connect(_set_gender.bind("female"))
	gender_row.add_child(_btn_male)
	gender_row.add_child(_btn_female)
	helm_box.add_child(gender_row)

	_lbl_headgear = MenuTheme.make_label("Elmo / Capuz", 11, MenuTheme.GOLD)
	helm_box.add_child(_lbl_headgear)
	var helm_row := HBoxContainer.new()
	helm_row.add_theme_constant_override("separation", 6)
	_btn_helmet_off = _pill_button()
	_btn_helmet_off.pressed.connect(_set_hide_helmet.bind(true))
	_btn_helmet_on = _pill_button()
	_btn_helmet_on.pressed.connect(_set_hide_helmet.bind(false))
	helm_row.add_child(_btn_helmet_off)
	helm_row.add_child(_btn_helmet_on)
	helm_box.add_child(helm_row)

	# 2. Face Presets (3-column grid; Madara is male-only and toggled in _sync_ui)
	var face_box := _section_box(body, false)
	_lbl_face = MenuTheme.make_label("Rosto", 11, MenuTheme.GOLD)
	face_box.add_child(_lbl_face)
	var face_grid := GridContainer.new()
	face_grid.columns = 3
	face_grid.add_theme_constant_override("h_separation", 6)
	face_grid.add_theme_constant_override("v_separation", 6)
	for i in range(CharacterAppearance.FACE_KEYS.size()):
		var b := _pill_button()
		b.pressed.connect(_set_face.bind(i))
		face_grid.add_child(b)
		_face_buttons.append(b)
	face_box.add_child(face_grid)

	# 3. Hairstyles (legacy procedural fallback — auto-hidden when AAA Tripo Head+Hair GLBs are active)
	_hair_section = _section_box(body, false)
	_lbl_hair = MenuTheme.make_label("Cabelo", 11, MenuTheme.GOLD)
	_hair_section.add_child(_lbl_hair)
	var hair_grid := GridContainer.new()
	hair_grid.columns = 3
	hair_grid.add_theme_constant_override("h_separation", 6)
	hair_grid.add_theme_constant_override("v_separation", 6)
	for i in range(CharacterAppearance.HAIR_COUNT):
		var b := _pill_button()
		b.pressed.connect(_set_hair.bind(i))
		hair_grid.add_child(b)
		_hair_buttons.append(b)
	_hair_section.add_child(hair_grid)

	# 4. Facial Hair (Male only, 4 buttons)
	_beard_section = _section_box(body, false)
	_lbl_beard = MenuTheme.make_label("Barba", 11, MenuTheme.GOLD)
	_beard_section.add_child(_lbl_beard)
	var beard_row := HBoxContainer.new()
	beard_row.add_theme_constant_override("separation", 6)
	for i in range(CharacterAppearance.FACIAL_HAIR_COUNT):
		var b := _pill_button()
		b.pressed.connect(_set_facial_hair.bind(i))
		beard_row.add_child(b)
		_beard_buttons.append(b)
	_beard_section.add_child(beard_row)

	# 5. Color Palettes (Skin, Hair, Eyes) — hidden for true-likeness faces (Madara)
	_palette_section = _section_box(body, false)
	_lbl_skin = MenuTheme.make_label("Pele", 11, MenuTheme.GOLD)
	_palette_section.add_child(_lbl_skin)
	_skin_buttons = _build_swatch_row(_palette_section, CharacterAppearance.SKIN_PALETTE, _set_skin)

	_lbl_hair_color = MenuTheme.make_label("Cor do cabelo", 11, MenuTheme.GOLD)
	_palette_section.add_child(_lbl_hair_color)
	_hair_color_buttons = _build_swatch_row(_palette_section, CharacterAppearance.HAIR_PALETTE, _set_hair_color)

	_lbl_eye_color = MenuTheme.make_label("Olhos", 11, MenuTheme.GOLD)
	_palette_section.add_child(_lbl_eye_color)
	_eye_color_buttons = _build_swatch_row(_palette_section, CharacterAppearance.EYE_PALETTE, _set_eye_color)

	# 6. Height & Weight Sliders
	var body_box := _section_box(body, false)
	var h_row := HBoxContainer.new()
	_lbl_height = MenuTheme.make_label("Altura", 11, MenuTheme.GOLD)
	_lbl_height.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_height_val = MenuTheme.make_label("100%", 11, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_RIGHT)
	h_row.add_child(_lbl_height)
	h_row.add_child(_lbl_height_val)
	body_box.add_child(h_row)

	_slider_height = HSlider.new()
	_slider_height.min_value = CharacterAppearance.HEIGHT_MIN
	_slider_height.max_value = CharacterAppearance.HEIGHT_MAX
	_slider_height.step = 0.01
	_slider_height.value = CharacterAppearance.HEIGHT_DEFAULT
	_slider_height.value_changed.connect(_on_height_changed)
	body_box.add_child(_slider_height)

	var w_row := HBoxContainer.new()
	_lbl_weight = MenuTheme.make_label("Peso / Porte", 11, MenuTheme.GOLD)
	_lbl_weight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_weight_val = MenuTheme.make_label("100%", 11, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_RIGHT)
	w_row.add_child(_lbl_weight)
	w_row.add_child(_lbl_weight_val)
	body_box.add_child(w_row)

	_slider_weight = HSlider.new()
	_slider_weight.min_value = CharacterAppearance.WEIGHT_MIN
	_slider_weight.max_value = CharacterAppearance.WEIGHT_MAX
	_slider_weight.step = 0.01
	_slider_weight.value = CharacterAppearance.WEIGHT_DEFAULT
	_slider_weight.value_changed.connect(_on_weight_changed)
	body_box.add_child(_slider_weight)

	# Footer: Randomize + Reset buttons
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	_random_btn = Button.new()
	_random_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_random_btn.custom_minimum_size = Vector2(0, 34)
	_random_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_random_btn, MenuTheme.GOLD, 8, 10, 6)
	_random_btn.pressed.connect(_on_randomize_pressed)
	footer.add_child(_random_btn)

	_reset_btn = Button.new()
	_reset_btn.custom_minimum_size = Vector2(104, 34)
	_reset_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_reset_btn, Color(0.68, 0.72, 0.84), 8, 10, 6)
	_reset_btn.pressed.connect(_on_reset_pressed)
	footer.add_child(_reset_btn)
	root.add_child(footer)


func _section_box(parent: Control, expand: bool) -> VBoxContainer:
	var panel := PanelContainer.new()
	if expand:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 10, 8))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	return col


func _pill_button() -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_size_override("font_size", 11)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


func _build_swatch_row(parent: VBoxContainer, palette: Array[Color], handler: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var out: Array[Button] = []
	for i in range(palette.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(18, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(handler.bind(i))
		row.add_child(btn)
		out.append(btn)
	return out


func set_language(lang: String) -> void:
	_lang = lang
	_lbl_title.text = Locale.line(_lang, "panel_creator")
	_cam_face_btn.text = Locale.line(_lang, "creator_cam_face")
	_cam_body_btn.text = Locale.line(_lang, "creator_cam_body")
	_lbl_gender.text = Locale.line(_lang, "creator_gender")
	_btn_male.text = Locale.line(_lang, "gender_male")
	_btn_female.text = Locale.line(_lang, "gender_female")
	_lbl_headgear.text = Locale.line(_lang, "creator_headgear")
	_btn_helmet_on.text = Locale.line(_lang, "helmet_shown")
	_btn_helmet_off.text = Locale.line(_lang, "helmet_hidden")
	_lbl_face.text = Locale.line(_lang, "creator_face")
	for i in range(_face_buttons.size()):
		_face_buttons[i].text = Locale.line(_lang, CharacterAppearance.FACE_KEYS[i])
	_lbl_hair.text = Locale.line(_lang, "creator_hair")
	for i in range(_hair_buttons.size()):
		_hair_buttons[i].text = Locale.line(_lang, CharacterAppearance.HAIR_KEYS[i])
	_lbl_beard.text = Locale.line(_lang, "creator_beard")
	for i in range(_beard_buttons.size()):
		_beard_buttons[i].text = Locale.line(_lang, CharacterAppearance.FACIAL_HAIR_KEYS[i])
	_lbl_skin.text = Locale.line(_lang, "creator_skin")
	_lbl_hair_color.text = Locale.line(_lang, "creator_hair_color")
	_lbl_eye_color.text = Locale.line(_lang, "creator_eye_color")
	_lbl_height.text = Locale.line(_lang, "creator_height")
	_lbl_weight.text = Locale.line(_lang, "creator_weight")
	_random_btn.text = Locale.line(_lang, "creator_random")
	_reset_btn.text = Locale.line(_lang, "creator_reset")


func set_accent(color: Color) -> void:
	_accent = color
	_sync_ui()


func set_appearance(raw: Dictionary) -> void:
	_appearance = CharacterAppearance.sanitize(raw)
	_sync_ui()


func _sync_ui() -> void:
	_updating_ui = true
	var is_male := str(_appearance["gender"]) == "male"
	var hidden := bool(_appearance["hide_helmet"])
	MenuTheme.apply_pill(_btn_male, is_male, _accent)
	MenuTheme.apply_pill(_btn_female, not is_male, _accent)
	MenuTheme.apply_pill(_btn_helmet_off, hidden, MenuTheme.SUCCESS)
	MenuTheme.apply_pill(_btn_helmet_on, not hidden, _accent)

	var gender := str(_appearance["gender"])
	var face_i := int(_appearance["face"])
	var face_limit := CharacterAppearance.face_count_for_gender(gender)
	for i in range(_face_buttons.size()):
		_face_buttons[i].visible = i < face_limit
		if _face_buttons[i].visible:
			MenuTheme.apply_pill(_face_buttons[i], i == face_i, _accent)

	var using_tripo := CharacterHead.has_tripo_head(gender, face_i)
	var keep_albedo := CharacterHead.preserves_albedo(gender, face_i)
	_hair_section.get_parent().visible = not using_tripo
	var hair_i := int(_appearance["hair"])
	for i in range(_hair_buttons.size()):
		MenuTheme.apply_pill(_hair_buttons[i], i == hair_i, _accent)

	_beard_section.get_parent().visible = is_male and not using_tripo
	var beard_i := int(_appearance["facial_hair"])
	for i in range(_beard_buttons.size()):
		MenuTheme.apply_pill(_beard_buttons[i], i == beard_i, _accent)

	_palette_section.get_parent().visible = not keep_albedo
	_paint_swatches(_skin_buttons, CharacterAppearance.SKIN_PALETTE, int(_appearance["skin"]))
	_paint_swatches(_hair_color_buttons, CharacterAppearance.HAIR_PALETTE, int(_appearance["hair_color"]))
	_paint_swatches(_eye_color_buttons, CharacterAppearance.EYE_PALETTE, int(_appearance["eye_color"]))

	var h := float(_appearance["height"])
	var w := float(_appearance["weight"])
	_slider_height.value = h
	_slider_weight.value = w
	_lbl_height_val.text = "%d%%" % int(round(h * 100.0))
	_lbl_weight_val.text = "%d%%" % int(round(w * 100.0))
	_updating_ui = false


func _paint_swatches(buttons: Array[Button], palette: Array[Color], selected: int) -> void:
	for i in range(buttons.size()):
		var col := palette[i]
		var active := i == selected
		var border := MenuTheme.GOLD_BRIGHT if active else Color(0.85, 0.88, 0.96, 0.25)
		var bw := 2 if active else 1
		var st := MenuTheme.flat_box(col, border, 6, bw, 2, 2)
		var hover := MenuTheme.flat_box(col.lightened(0.12), MenuTheme.GOLD, 6, 2, 2, 2)
		buttons[i].add_theme_stylebox_override("normal", st)
		buttons[i].add_theme_stylebox_override("pressed", st)
		buttons[i].add_theme_stylebox_override("hover", hover)
		buttons[i].add_theme_stylebox_override("focus", hover)


func _commit(auto_reveal_face: bool = false, focus_face: bool = false) -> void:
	if auto_reveal_face and not bool(_appearance["hide_helmet"]):
		_appearance["hide_helmet"] = true
	_appearance = CharacterAppearance.sanitize(_appearance)
	_sync_ui()
	appearance_changed.emit(_appearance.duplicate(true))
	if focus_face:
		camera_focus_requested.emit("face")


func _set_gender(gender: String) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["gender"] = gender
	if gender == "female":
		_appearance["facial_hair"] = 0
	_commit(false, false)


func _set_hide_helmet(hidden: bool) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["hide_helmet"] = hidden
	_commit(false, false)


func _set_face(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["face"] = idx
	_commit(true, true)


func _set_hair(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["hair"] = idx
	_commit(true, true)


func _set_facial_hair(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["facial_hair"] = idx
	_commit(true, true)


func _set_skin(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["skin"] = idx
	_commit(true, true)


func _set_hair_color(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["hair_color"] = idx
	_commit(true, true)


func _set_eye_color(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	_appearance["eye_color"] = idx
	_commit(true, true)


func _on_height_changed(val: float) -> void:
	if _updating_ui:
		return
	_appearance["height"] = snappedf(val, 0.01)
	_lbl_height_val.text = "%d%%" % int(round(val * 100.0))
	appearance_changed.emit(CharacterAppearance.sanitize(_appearance))


func _on_weight_changed(val: float) -> void:
	if _updating_ui:
		return
	_appearance["weight"] = snappedf(val, 0.01)
	_lbl_weight_val.text = "%d%%" % int(round(val * 100.0))
	appearance_changed.emit(CharacterAppearance.sanitize(_appearance))


func _on_randomize_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	_appearance = CharacterAppearance.randomize_appearance(null, true)
	_sync_ui()
	appearance_changed.emit(_appearance.duplicate(true))


func _on_reset_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	var keep_hidden := bool(_appearance["hide_helmet"])
	_appearance = CharacterAppearance.defaults("male")
	_appearance["hide_helmet"] = keep_hidden
	_sync_ui()
	appearance_changed.emit(_appearance.duplicate(true))
