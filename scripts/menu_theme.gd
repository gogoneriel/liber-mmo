class_name MenuTheme
extends RefCounted
## Dark Arcane Fantasy styling, gold filigree overlays, and ambient ether
## particle backdrop shared across the LiberEther MMO menu hub.

## Official LiberEther mark (red Ethereum diamond), from the Liberview brand kit.
const LOGO_PATH := "res://assets/ui/liberether_logo.png"
const LOGO_RED := Color(0.93, 0.13, 0.15, 1.0)

const BG_DEEP := Color(0.035, 0.042, 0.072, 1.0)
const BG_MID := Color(0.062, 0.074, 0.118, 1.0)
const PANEL_BG := Color(0.065, 0.075, 0.115, 0.92)
const PANEL_ELEVATED := Color(0.095, 0.108, 0.162, 0.95)
const PANEL_INNER := Color(0.048, 0.056, 0.088, 0.90)
const GOLD := Color(0.98, 0.83, 0.42, 1.0)
const GOLD_BRIGHT := Color(1.0, 0.93, 0.65, 1.0)
const GOLD_DIM := Color(0.76, 0.62, 0.30, 0.55)
const BORDER_SUBTLE := Color(0.75, 0.80, 0.94, 0.16)
const TEXT_PRIMARY := Color(0.95, 0.95, 0.98, 1.0)
const TEXT_MUTED := Color(0.72, 0.76, 0.86, 1.0)
const TEXT_SUBTLE := Color(0.52, 0.57, 0.68, 1.0)
const HP_RED := Color(0.88, 0.24, 0.28, 1.0)
const MP_BLUE := Color(0.28, 0.58, 0.98, 1.0)
const DANGER := Color(1.0, 0.48, 0.42, 1.0)
const SUCCESS := Color(0.45, 0.92, 0.66, 1.0)


static func panel_box(
	bg: Color = PANEL_BG,
	border: Color = GOLD_DIM,
	radius: int = 12,
	border_w: int = 1,
	pad_x: int = 14,
	pad_y: int = 12
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 3)
	return s


## Translucent navy-obsidian floating card with burnished gold framing for
## full-bleed 3D menu stages (Character Select / New Hero / Server Location).
static func floating_card_box(
	bg: Color = Color(0.048, 0.062, 0.112, 0.88),
	border: Color = Color(0.86, 0.72, 0.36, 0.78),
	radius: int = 10,
	pad_x: int = 16,
	pad_y: int = 14
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 6)
	return s


## Centered ornate gold title flanked by subtle hairlines & diamond tips.
static func make_ornate_header(title: String, font_size: int = 15, color: Color = GOLD_BRIGHT) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left_line := _HeaderRule.new()
	left_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_line.custom_minimum_size = Vector2(24, 12)
	row.add_child(left_line)
	var lbl := make_label(title, font_size, color, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.name = "HeaderLabel"
	var display_font := IntroLoreData.resolve_display_font()
	if display_font != null:
		lbl.add_theme_font_override("font", display_font)
	row.add_child(lbl)
	var right_line := _HeaderRule.new()
	right_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_line.custom_minimum_size = Vector2(24, 12)
	row.add_child(right_line)
	return row


## Shared Netheriel obsidian-and-gold modal chrome used by Character (HeroUI),
## Bag (BagUI), Quests (QuestUI), Guild (GuildUI), and Settings (ConfigUI).
static func make_modal_frame(
	parent: Control,
	title: String,
	min_size: Vector2,
	on_close: Callable,
	accent: Color = GOLD
) -> Dictionary:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.018, 0.022, 0.042, 0.72)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			on_close.call()
	)
	parent.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	panel.add_theme_stylebox_override("panel", panel_box(
		Color(0.048, 0.056, 0.094, 0.96), accent, 14, 2, 22, 16
	))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	col.add_child(hdr)

	var crest := make_label("✦", 16, accent)
	hdr.add_child(crest)

	var title_lbl := make_label(title, 21, GOLD_BRIGHT)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var display_font := IntroLoreData.resolve_display_font()
	if display_font != null:
		title_lbl.add_theme_font_override("font", display_font)
	hdr.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(34, 30)
	close_btn.focus_mode = Control.FOCUS_NONE
	apply_button(close_btn, accent, 8, 8, 4)
	close_btn.pressed.connect(on_close)
	hdr.add_child(close_btn)

	var divider := _HeaderRule.new()
	divider.custom_minimum_size = Vector2(0, 8)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(divider)

	panel.add_child(FiligreeFrame.new())
	return {
		"backdrop": backdrop,
		"panel": panel,
		"col": col,
		"header": hdr,
		"title": title_lbl,
		"close": close_btn,
	}


class _HeaderRule:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5
		if size.x < 8.0:
			return
		var line_col := Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.45)
		draw_line(Vector2(2.0, y), Vector2(size.x - 2.0, y), line_col, 1.0, true)
		draw_circle(Vector2(size.x * 0.5, y), 1.8, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.65))


static func flat_box(
	bg: Color = PANEL_INNER,
	border: Color = BORDER_SUBTLE,
	radius: int = 8,
	border_w: int = 1,
	pad_x: int = 10,
	pad_y: int = 8
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func apply_button(
	btn: Button,
	accent: Color = GOLD,
	radius: int = 8,
	pad_x: int = 12,
	pad_y: int = 7
) -> void:
	var normal := flat_box(Color(0.095, 0.11, 0.165, 0.92), Color(accent.r, accent.g, accent.b, 0.32), radius, 1, pad_x, pad_y)
	var hover := flat_box(Color(0.145, 0.165, 0.24, 0.96), Color(accent.r, accent.g, accent.b, 0.78), radius, 1, pad_x, pad_y)
	var pressed := flat_box(Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.96), accent, radius, 2, pad_x, pad_y)
	var disabled := flat_box(Color(0.07, 0.08, 0.11, 0.6), Color(0.5, 0.55, 0.65, 0.15), radius, 1, pad_x, pad_y)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	btn.add_theme_color_override("font_hover_pressed_color", GOLD_BRIGHT)
	btn.add_theme_color_override("font_focus_color", GOLD_BRIGHT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_cta(btn: Button, accent: Color = GOLD) -> void:
	var normal := flat_box(
		Color(accent.r * 0.78, accent.g * 0.65, accent.b * 0.25, 0.96),
		GOLD_BRIGHT,
		10,
		2,
		18,
		10
	)
	normal.shadow_color = Color(accent.r, accent.g, accent.b, 0.28)
	normal.shadow_size = 10
	var hover := flat_box(
		Color(minf(accent.r * 0.95, 1.0), minf(accent.g * 0.82, 1.0), minf(accent.b * 0.42, 1.0), 1.0),
		Color(1.0, 0.97, 0.82, 1.0),
		10,
		2,
		18,
		10
	)
	hover.shadow_color = Color(accent.r, accent.g, accent.b, 0.42)
	hover.shadow_size = 12
	var pressed := flat_box(
		Color(accent.r * 0.58, accent.g * 0.48, accent.b * 0.18, 1.0),
		GOLD,
		10,
		2,
		18,
		10
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.03, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(0.05, 0.04, 0.02, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.08, 0.06, 0.03, 1.0))
	btn.add_theme_color_override("font_focus_color", Color(0.05, 0.04, 0.02, 1.0))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_tab(btn: Button, selected: bool) -> void:
	var normal := flat_box(
		Color(0.16, 0.135, 0.075, 0.96) if selected else Color(0.07, 0.082, 0.125, 0.72),
		GOLD if selected else Color(0.75, 0.80, 0.94, 0.18),
		8,
		2 if selected else 1,
		16,
		8
	)
	var hover := flat_box(
		Color(0.20, 0.17, 0.095, 0.98) if selected else Color(0.115, 0.13, 0.195, 0.92),
		GOLD_BRIGHT if selected else Color(GOLD.r, GOLD.g, GOLD.b, 0.55),
		8,
		2 if selected else 1,
		16,
		8
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_stylebox_override("hover_pressed", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", GOLD_BRIGHT if selected else TEXT_MUTED)
	btn.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_pill(btn: Button, selected: bool, accent: Color = GOLD) -> void:
	var normal := flat_box(
		Color(accent.r * 0.28, accent.g * 0.25, accent.b * 0.16, 0.96) if selected else Color(0.075, 0.088, 0.13, 0.88),
		accent if selected else Color(0.75, 0.80, 0.94, 0.22),
		6,
		1,
		9,
		4
	)
	var hover := flat_box(
		Color(accent.r * 0.36, accent.g * 0.32, accent.b * 0.20, 0.98) if selected else Color(0.125, 0.14, 0.21, 0.95),
		accent,
		6,
		1,
		9,
		4
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_stylebox_override("hover_pressed", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", GOLD_BRIGHT if selected else TEXT_MUTED)
	btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_input(edit: LineEdit) -> void:
	var normal := flat_box(Color(0.045, 0.055, 0.09, 0.96), Color(GOLD.r, GOLD.g, GOLD.b, 0.34), 8, 1, 10, 6)
	var focus := flat_box(Color(0.06, 0.072, 0.118, 0.98), GOLD, 8, 2, 10, 6)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", TEXT_PRIMARY)
	edit.add_theme_color_override("font_placeholder_color", TEXT_SUBTLE)
	edit.add_theme_color_override("caret_color", GOLD)


## Official logo texture, or null when the asset is missing.
static func logo_texture() -> Texture2D:
	if ResourceLoader.exists(LOGO_PATH):
		return load(LOGO_PATH) as Texture2D
	return null


## A square TextureRect showing the official logo at `px` pixels.
static func make_logo(px: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = logo_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.custom_minimum_size = Vector2(px, px)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func make_label(
	text: String,
	font_size: int = 13,
	color: Color = TEXT_PRIMARY,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


## Ornate burnished-gold corner filigree overlay for major menu frames.
class FiligreeFrame:
	extends Control

	var accent := MenuTheme.GOLD
	var corner_size := 14.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 32.0 or h < 32.0:
			return
		var col := Color(accent.r, accent.g, accent.b, 0.65)
		var dim := Color(accent.r, accent.g, accent.b, 0.22)
		var c := corner_size
		var pad := 4.0
		# Subtle inner hairline border
		draw_rect(Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0), dim, false, 1.0)
		# Top-left corner
		draw_line(Vector2(pad, pad + c), Vector2(pad, pad), col, 2.0, true)
		draw_line(Vector2(pad, pad), Vector2(pad + c, pad), col, 2.0, true)
		draw_circle(Vector2(pad + 3.0, pad + 3.0), 1.8, col)
		# Top-right corner
		draw_line(Vector2(w - pad - c, pad), Vector2(w - pad, pad), col, 2.0, true)
		draw_line(Vector2(w - pad, pad), Vector2(w - pad, pad + c), col, 2.0, true)
		draw_circle(Vector2(w - pad - 3.0, pad + 3.0), 1.8, col)
		# Bottom-left corner
		draw_line(Vector2(pad, h - pad - c), Vector2(pad, h - pad), col, 2.0, true)
		draw_line(Vector2(pad, h - pad), Vector2(pad + c, h - pad), col, 2.0, true)
		draw_circle(Vector2(pad + 3.0, h - pad - 3.0), 1.8, col)
		# Bottom-right corner
		draw_line(Vector2(w - pad - c, h - pad), Vector2(w - pad, h - pad), col, 2.0, true)
		draw_line(Vector2(w - pad, h - pad - c), Vector2(w - pad, h - pad), col, 2.0, true)
		draw_circle(Vector2(w - pad - 3.0, h - pad - 3.0), 1.8, col)


## Animated dark-arcane backdrop with nation aura wash, geometric compass arcs,
## and drifting golden ether motes.
class EtherBackdrop:
	extends Control

	var accent_color := Color(0.25, 0.5, 1.0)
	var _target_accent := Color(0.25, 0.5, 1.0)
	var _t := 0.0
	var _motes: Array[Dictionary] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var rng := RandomNumberGenerator.new()
		rng.seed = 42077
		for _i in 44:
			_motes.append({
				"x": rng.randf(),
				"y": rng.randf(),
				"r": rng.randf_range(1.2, 3.2),
				"speed": rng.randf_range(0.008, 0.024),
				"phase": rng.randf_range(0.0, TAU),
				"gold": rng.randf() < 0.65,
			})

	func set_nation_color(col: Color) -> void:
		_target_accent = col

	func _process(delta: float) -> void:
		if DisplayServer.get_name() == "headless":
			return
		_t += delta
		accent_color = accent_color.lerp(_target_accent, clampf(delta * 4.0, 0.0, 1.0))
		for m in _motes:
			var y := float(m["y"]) - float(m["speed"]) * delta
			if y < -0.04:
				y = 1.04
			m["y"] = y
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		# Deep obsidian vertical gradient (layered bands for fast software/GPU draw)
		draw_rect(Rect2(0, 0, w, h), MenuTheme.BG_DEEP)
		var bands := 14
		for i in bands:
			var frac := float(i) / float(bands)
			var y0 := h * frac
			var bh := h / float(bands) + 1.0
			var glow := sin(frac * PI)
			var band_col := MenuTheme.BG_DEEP.lerp(MenuTheme.BG_MID, glow * 0.72)
			draw_rect(Rect2(0, y0, w, bh), band_col)
		# Subtle nation-colored arcane aura behind center stage
		var center := Vector2(w * 0.5, h * 0.46)
		var max_r := maxf(w, h) * 0.42
		for ring in 6:
			var rf := 1.0 - float(ring) / 6.0
			var alpha := 0.028 * (1.0 - rf * 0.55)
			draw_circle(center, max_r * rf, Color(accent_color.r, accent_color.g, accent_color.b, alpha))
		# Subtle celestial arcane compass rings
		draw_arc(center, minf(w, h) * 0.36, 0.0, TAU, 72, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.06), 1.2, true)
		draw_arc(center, minf(w, h) * 0.46, 0.0, TAU, 84, Color(accent_color.r, accent_color.g, accent_color.b, 0.06), 1.0, true)
		# Floating ether motes
		for m in _motes:
			var mx := float(m["x"]) * w + sin(_t * 0.9 + float(m["phase"])) * 14.0
			var my := float(m["y"]) * h
			var twinkle := 0.45 + 0.55 * sin(_t * 2.2 + float(m["phase"]))
			var base_col := MenuTheme.GOLD_BRIGHT if bool(m["gold"]) else accent_color.lerp(Color.WHITE, 0.35)
			var r := float(m["r"])
			draw_circle(Vector2(mx, my), r * 2.1, Color(base_col.r, base_col.g, base_col.b, 0.10 * twinkle))
			draw_circle(Vector2(mx, my), r, Color(base_col.r, base_col.g, base_col.b, 0.48 * twinkle))
