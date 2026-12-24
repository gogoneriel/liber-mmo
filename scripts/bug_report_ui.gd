class_name BugReportUI
extends Control
## Early-stage in-game Bug Report modal (accessible from HUD, ESC Menu, and
## Character Select). Captures the current screen, lets the player paint
## annotations directly over the screenshot (colors, brush sizes, undo, clear,
## retake), attaches a pure-Godot 6–7s short video clip (rolling auto-replay
## or live 6s manual record), and sends everything + auto-attached character
## snapshot over reliable ENet to the GM Panel triage queue.

signal closed

const BRUSH_COLORS := [
	Color(1.0, 0.23, 0.19, 1.0),  # Red
	Color(1.0, 0.84, 0.04, 1.0),  # Yellow
	Color(0.20, 0.82, 1.0, 1.0),  # Cyan
	Color(0.98, 0.98, 0.98, 1.0), # White
]
const BRUSH_WIDTHS := [3.5, 6.5, 11.0]
const BRUSH_LABELS := ["S", "M", "L"]
const MAX_CAPTURE_W := 800
const MAX_CAPTURE_H := 450

var _open := false
var _submitting := false
var _capturing := false
var _recording := false
var _host_override := ""
var _selected_cat := "level_progress"
var _brush_color_idx := 0
var _brush_size_idx := 1

var _modal_root: Control
var _rec_pill: PanelContainer
var _rec_lbl: Label
var _rec_stop_btn: Button

var _title_lbl: Label
var _snap_lbl: Label
var _shot_hint_lbl: Label
var _paint_canvas: _PaintCanvas
var _color_buttons: Array[Button] = []
var _size_btn: Button
var _undo_btn: Button
var _clear_btn: Button
var _retake_btn: Button
var _attach_chk: CheckBox

var _video_title_lbl: Label
var _video_preview: TextureRect
var _video_meta_lbl: Label
var _video_play_btn: Button
var _video_scrubber: HSlider
var _video_attach_chk: CheckBox
var _video_record_btn: Button

var _cat_buttons := {}
var _title_edit: LineEdit
var _body_edit: TextEdit
var _status_lbl: Label
var _submit_btn: Button
var _close_btn: Button

var _clip: Dictionary = {}
var _clip_textures: Array[ImageTexture] = []
var _clip_playing := true
var _clip_idx := 0
var _clip_accum := 0.0
var _scrubber_updating := false


class _PaintCanvas:
	extends Control

	signal strokes_changed

	var base_image: Image = null
	var base_texture: ImageTexture = null
	var strokes: Array[Dictionary] = []
	var brush_color: Color = Color(1.0, 0.23, 0.19, 1.0)
	var brush_width: float = 6.5
	var empty_text: String = "No screenshot captured."
	var dimmed: bool = false

	var _drawing := false
	var _active_points := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func has_image() -> bool:
		return base_image != null and not base_image.is_empty()

	func set_screenshot(img: Image) -> void:
		strokes.clear()
		_drawing = false
		_active_points = PackedVector2Array()
		if img == null or img.is_empty():
			base_image = null
			base_texture = null
			queue_redraw()
			strokes_changed.emit()
			return
		var work := img.duplicate() as Image
		if work.get_format() != Image.FORMAT_RGB8:
			work.convert(Image.FORMAT_RGB8)
		var w := work.get_width()
		var h := work.get_height()
		if w > MAX_CAPTURE_W or h > MAX_CAPTURE_H:
			var scale := minf(float(MAX_CAPTURE_W) / float(maxi(1, w)), float(MAX_CAPTURE_H) / float(maxi(1, h)))
			work.resize(maxi(1, int(round(float(w) * scale))), maxi(1, int(round(float(h) * scale))), Image.INTERPOLATE_BILINEAR)
		base_image = work
		base_texture = ImageTexture.create_from_image(base_image)
		queue_redraw()
		strokes_changed.emit()

	func undo() -> void:
		if not strokes.is_empty():
			strokes.pop_back()
			queue_redraw()
			strokes_changed.emit()

	func clear_strokes() -> void:
		if not strokes.is_empty() or _drawing:
			strokes.clear()
			_drawing = false
			_active_points = PackedVector2Array()
			queue_redraw()
			strokes_changed.emit()

	func _image_rect() -> Rect2:
		if not has_image() or size.x <= 4.0 or size.y <= 4.0:
			return Rect2(Vector2.ZERO, size)
		var iw := float(base_image.get_width())
		var ih := float(base_image.get_height())
		var scale := minf((size.x - 4.0) / iw, (size.y - 4.0) / ih)
		var dw := iw * scale
		var dh := ih * scale
		return Rect2(Vector2((size.x - dw) * 0.5, (size.y - dh) * 0.5), Vector2(dw, dh))

	func _pos_to_uv(pos: Vector2) -> Vector2:
		var r := _image_rect()
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			return Vector2.ZERO
		return Vector2(
			clampf((pos.x - r.position.x) / r.size.x, 0.0, 1.0),
			clampf((pos.y - r.position.y) / r.size.y, 0.0, 1.0)
		)

	func _gui_input(event: InputEvent) -> void:
		if not has_image() or dimmed:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if _image_rect().has_point(mb.position):
						_drawing = true
						_active_points = PackedVector2Array([_pos_to_uv(mb.position)])
						queue_redraw()
						accept_event()
				elif _drawing:
					_finish_stroke()
					accept_event()
		elif event is InputEventMouseMotion and _drawing:
			var mm := event as InputEventMouseMotion
			var uv := _pos_to_uv(mm.position)
			if _active_points.is_empty() or _active_points[_active_points.size() - 1].distance_to(uv) >= 0.0025:
				_active_points.append(uv)
				queue_redraw()
			accept_event()

	func _finish_stroke() -> void:
		_drawing = false
		if not _active_points.is_empty():
			strokes.append({
				"color": brush_color,
				"width": brush_width,
				"points": _active_points.duplicate(),
			})
			_active_points = PackedVector2Array()
			queue_redraw()
			strokes_changed.emit()

	func _draw_stroke(rect: Rect2, col: Color, img_width: float, pts: PackedVector2Array) -> void:
		if pts.is_empty() or not has_image():
			return
		var scale := rect.size.x / float(maxi(1, base_image.get_width()))
		var px_w := maxf(1.5, img_width * scale)
		var screen_pts := PackedVector2Array()
		screen_pts.resize(pts.size())
		for i in pts.size():
			screen_pts[i] = rect.position + Vector2(pts[i].x * rect.size.x, pts[i].y * rect.size.y)
		if screen_pts.size() == 1:
			draw_circle(screen_pts[0], px_w * 0.5, col)
		else:
			draw_polyline(screen_pts, col, px_w, true)
			draw_circle(screen_pts[0], px_w * 0.45, col)
			draw_circle(screen_pts[screen_pts.size() - 1], px_w * 0.45, col)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.09, 1.0), true)
		if not has_image():
			var font := ThemeDB.fallback_font
			if font != null:
				draw_string(font, Vector2(16, size.y * 0.5 + 4), empty_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32, 13, MenuTheme.TEXT_MUTED)
			draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), MenuTheme.GOLD_DIM, false, 1.5)
			return
		var rect := _image_rect()
		draw_texture_rect(base_texture, rect, false)
		for st in strokes:
			_draw_stroke(rect, st["color"], float(st["width"]), st["points"])
		if _drawing and not _active_points.is_empty():
			_draw_stroke(rect, brush_color, brush_width, _active_points)
		if dimmed:
			draw_rect(rect, Color(0.02, 0.025, 0.04, 0.62), true)
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), MenuTheme.GOLD if not dimmed else MenuTheme.GOLD_DIM, false, 1.5)

	static func _paint_disc(img: Image, cx: int, cy: int, radius: int, col: Color) -> void:
		var w := img.get_width()
		var h := img.get_height()
		var r2 := radius * radius
		var y0 := maxi(0, cy - radius)
		var y1 := mini(h - 1, cy + radius)
		var x0 := maxi(0, cx - radius)
		var x1 := mini(w - 1, cx + radius)
		for y in range(y0, y1 + 1):
			var dy := y - cy
			var dy2 := dy * dy
			for x in range(x0, x1 + 1):
				var dx := x - cx
				if dx * dx + dy2 <= r2:
					img.set_pixel(x, y, col)

	func bake_jpeg_b64() -> String:
		if not has_image():
			return ""
		var out_img := base_image.duplicate() as Image
		var w := float(out_img.get_width())
		var h := float(out_img.get_height())
		for st in strokes:
			var col: Color = st["color"]
			var radius := maxi(1, int(round(float(st["width"]) * 0.5)))
			var pts: PackedVector2Array = st["points"]
			if pts.is_empty():
				continue
			if pts.size() == 1:
				_paint_disc(out_img, int(round(pts[0].x * (w - 1.0))), int(round(pts[0].y * (h - 1.0))), radius, col)
				continue
			for i in range(pts.size() - 1):
				var a := Vector2(pts[i].x * (w - 1.0), pts[i].y * (h - 1.0))
				var b := Vector2(pts[i + 1].x * (w - 1.0), pts[i + 1].y * (h - 1.0))
				var dist := a.distance_to(b)
				var step_px := maxf(1.0, float(radius) * 0.45)
				var steps := maxi(1, int(ceil(dist / step_px)))
				for s in range(steps + 1):
					var p := a.lerp(b, float(s) / float(steps))
					_paint_disc(out_img, int(round(p.x)), int(round(p.y)), radius, col)
		for q in [0.74, 0.58, 0.44]:
			var buf: PackedByteArray = out_img.save_jpg_to_buffer(q)
			if not buf.is_empty() and buf.size() <= BugReportRules.MAX_SCREENSHOT_BYTES:
				return Marshalls.raw_to_base64(buf)
		out_img.resize(maxi(1, int(out_img.get_width() * 0.75)), maxi(1, int(out_img.get_height() * 0.75)), Image.INTERPOLATE_BILINEAR)
		var fallback_buf: PackedByteArray = out_img.save_jpg_to_buffer(0.50)
		if not fallback_buf.is_empty() and fallback_buf.size() <= BugReportRules.MAX_SCREENSHOT_BYTES:
			return Marshalls.raw_to_base64(fallback_buf)
		return ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.bug_report_result.is_connected(_on_bug_report_result):
		Game.bug_report_result.connect(_on_bug_report_result)
	if Game.has_signal("bug_report_progress") and not Game.bug_report_progress.is_connected(_on_bug_report_progress):
		Game.bug_report_progress.connect(_on_bug_report_progress)
	refresh()


func _exit_tree() -> void:
	if Game.bug_report_result.is_connected(_on_bug_report_result):
		Game.bug_report_result.disconnect(_on_bug_report_result)
	if Game.has_signal("bug_report_progress") and Game.bug_report_progress.is_connected(_on_bug_report_progress):
		Game.bug_report_progress.disconnect(_on_bug_report_progress)
	_disconnect_replay_buffer()


func is_open() -> bool:
	return _open or _recording


func _find_or_create_replay_buffer() -> BugReplayBuffer:
	var buf := get_tree().get_first_node_in_group("bug_replay_buffer") as BugReplayBuffer
	if buf != null:
		return buf
	buf = BugReplayBuffer.new()
	buf.name = "BugReplayBuffer"
	add_child(buf)
	return buf


func _connect_replay_buffer(buf: BugReplayBuffer) -> void:
	if buf == null:
		return
	if not buf.manual_record_tick.is_connected(_on_manual_record_tick):
		buf.manual_record_tick.connect(_on_manual_record_tick)
	if not buf.manual_record_finished.is_connected(_on_manual_record_finished):
		buf.manual_record_finished.connect(_on_manual_record_finished)


func _disconnect_replay_buffer() -> void:
	if not is_inside_tree():
		return
	var buf := get_tree().get_first_node_in_group("bug_replay_buffer") as BugReplayBuffer
	if buf == null:
		return
	if buf.manual_record_tick.is_connected(_on_manual_record_tick):
		buf.manual_record_tick.disconnect(_on_manual_record_tick)
	if buf.manual_record_finished.is_connected(_on_manual_record_finished):
		buf.manual_record_finished.disconnect(_on_manual_record_finished)


func open_panel(host_override: String = "") -> void:
	_open = true
	_recording = false
	_submitting = false
	_host_override = host_override.strip_edges()
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _rec_pill != null:
		_rec_pill.visible = false
	if _status_lbl != null:
		_status_lbl.text = ""
	if _attach_chk != null:
		_attach_chk.button_pressed = true
	var buf := _find_or_create_replay_buffer()
	_connect_replay_buffer(buf)
	if buf != null:
		buf.set_paused(true)
		_load_clip(buf.snapshot_clip())
	_capture_and_show(false)


func close_panel() -> void:
	if not _open and not _recording:
		return
	var buf := get_tree().get_first_node_in_group("bug_replay_buffer") as BugReplayBuffer if is_inside_tree() else null
	if buf != null:
		if buf.is_manual_recording():
			buf.stop_manual_record()
		buf.set_paused(false)
	_open = false
	_recording = false
	_submitting = false
	_capturing = false
	visible = false
	if _modal_root != null:
		_modal_root.visible = true
	if _rec_pill != null:
		_rec_pill.visible = false
	closed.emit()


func _process(delta: float) -> void:
	if not _open or not visible or _recording or not _clip_playing or _clip_textures.size() <= 1:
		return
	var fps := maxi(1, int(_clip.get("fps", BugClipRules.CLIP_FPS)))
	_clip_accum += delta
	var step := 1.0 / float(fps)
	if _clip_accum >= step:
		_clip_accum -= step
		_clip_idx = (_clip_idx + 1) % _clip_textures.size()
		_apply_clip_frame()


func _load_clip(clip: Dictionary) -> void:
	_clip = BugClipRules.sanitize_clip(clip)
	_clip_textures.clear()
	_clip_idx = 0
	_clip_accum = 0.0
	_clip_playing = true
	var frames: Array = _clip.get("frames", [])
	for f in frames:
		var raw := Marshalls.base64_to_raw(str(f))
		if raw.is_empty():
			continue
		var img := Image.new()
		if img.load_jpg_from_buffer(raw) == OK:
			_clip_textures.append(ImageTexture.create_from_image(img))
	if _video_attach_chk != null:
		_video_attach_chk.button_pressed = not _clip_textures.is_empty()
		_video_attach_chk.disabled = _clip_textures.is_empty()
	_apply_clip_frame()
	_refresh_video_controls()


func _apply_clip_frame() -> void:
	if _video_preview == null:
		return
	if _clip_textures.is_empty():
		_video_preview.texture = null
		if _video_scrubber != null:
			_scrubber_updating = true
			_video_scrubber.max_value = 1.0
			_video_scrubber.value = 0.0
			_video_scrubber.editable = false
			_scrubber_updating = false
		return
	_clip_idx = clampi(_clip_idx, 0, _clip_textures.size() - 1)
	_video_preview.texture = _clip_textures[_clip_idx]
	if _video_scrubber != null:
		_scrubber_updating = true
		_video_scrubber.max_value = float(maxi(1, _clip_textures.size() - 1))
		_video_scrubber.value = float(_clip_idx)
		_video_scrubber.editable = _clip_textures.size() > 1
		_scrubber_updating = false


func _start_manual_record() -> void:
	if _submitting or _recording:
		return
	var buf := _find_or_create_replay_buffer()
	_connect_replay_buffer(buf)
	_recording = true
	_open = false
	Game.ui_modal_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _modal_root != null:
		_modal_root.visible = false
	if _rec_pill != null:
		_rec_pill.visible = true
	visible = true
	buf.set_paused(false)
	buf.start_manual_record(BugReplayBuffer.DEFAULT_MANUAL_SECONDS)


func _on_manual_record_tick(elapsed_s: float, max_s: float) -> void:
	if not _recording or _rec_lbl == null:
		return
	var left := maxf(0.0, max_s - elapsed_s)
	var fmt := Locale.line(Game.lang, "bug_video_recording")
	_rec_lbl.text = "● " + ((fmt % left) if not fmt.is_empty() else ("REC %.1fs" % left))


func _on_manual_record_finished(clip: Dictionary) -> void:
	if not _recording:
		return
	_recording = false
	_open = true
	Game.ui_modal_open = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _rec_pill != null:
		_rec_pill.visible = false
	var buf := get_tree().get_first_node_in_group("bug_replay_buffer") as BugReplayBuffer if is_inside_tree() else null
	if buf != null:
		buf.set_paused(true)
	_load_clip(clip)
	if _status_lbl != null:
		_status_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
		_status_lbl.text = Locale.line(Game.lang, "bug_video_recorded_ok")
	_capture_and_show(false)


func _capture_and_show(retake: bool) -> void:
	if _capturing:
		return
	var headless := DisplayServer.get_name() == "headless" or get_viewport() == null or get_viewport().get_texture() == null
	if headless:
		if _modal_root != null:
			_modal_root.visible = true
		visible = true
		refresh()
		return
	_capturing = true
	visible = false
	await RenderingServer.frame_post_draw
	if retake:
		await RenderingServer.frame_post_draw
	_capturing = false
	if not _open:
		return
	var vp := get_viewport()
	if vp != null and vp.get_texture() != null:
		var img := vp.get_texture().get_image()
		if _paint_canvas != null:
			_paint_canvas.set_screenshot(img)
	if _modal_root != null:
		_modal_root.visible = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func _build_ui() -> void:
	# Floating non-blocking recording pill shown while capturing a live 6s clip.
	_rec_pill = PanelContainer.new()
	_rec_pill.visible = false
	_rec_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_rec_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rec_pill.offset_left = -150
	_rec_pill.offset_right = 150
	_rec_pill.offset_top = 18
	_rec_pill.offset_bottom = 56
	_rec_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.18, 0.04, 0.05, 0.94),
		Color(1.0, 0.28, 0.24, 0.95),
		12, 2, 14, 6
	))
	var rec_row := HBoxContainer.new()
	rec_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rec_row.add_theme_constant_override("separation", 10)
	_rec_lbl = MenuTheme.make_label("● REC 6.0s", 13, Color(1.0, 0.85, 0.85))
	rec_row.add_child(_rec_lbl)
	_rec_stop_btn = Button.new()
	_rec_stop_btn.text = "Parar"
	_rec_stop_btn.custom_minimum_size = Vector2(72, 26)
	_rec_stop_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_rec_stop_btn, Color(1.0, 0.35, 0.30), 6, 8, 3)
	_rec_stop_btn.pressed.connect(func() -> void:
		var buf := get_tree().get_first_node_in_group("bug_replay_buffer") as BugReplayBuffer if is_inside_tree() else null
		if buf != null:
			buf.stop_manual_record()
	)
	rec_row.add_child(_rec_stop_btn)
	_rec_pill.add_child(rec_row)
	add_child(_rec_pill)

	# Full-screen modal container.
	_modal_root = Control.new()
	_modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.045, 0.78)
	_modal_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 588)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 14))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Reportar Bug", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(34, 32)
	_close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_close_btn)
	_close_btn.pressed.connect(close_panel)
	hdr.add_child(_close_btn)

	# Auto-attached snapshot preview card
	var snap_card := PanelContainer.new()
	snap_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 10, 1, 12, 6))
	col.add_child(snap_card)
	_snap_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	_snap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	snap_card.add_child(_snap_lbl)

	# Two-column workspace: left = paintable screenshot + short video clip, right = details form
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(columns)

	# --- Left column: Screenshot & Paint tools + Short Video Clip ---
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(490, 0)
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)

	_shot_hint_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD)
	left.add_child(_shot_hint_lbl)

	_paint_canvas = _PaintCanvas.new()
	_paint_canvas.custom_minimum_size = Vector2(490, 224)
	_paint_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paint_canvas.brush_color = BRUSH_COLORS[_brush_color_idx]
	_paint_canvas.brush_width = BRUSH_WIDTHS[_brush_size_idx]
	_paint_canvas.strokes_changed.connect(_refresh_paint_buttons)
	left.add_child(_paint_canvas)

	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 6)
	left.add_child(tool_row)

	for i in BRUSH_COLORS.size():
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(26, 26)
		swatch.focus_mode = Control.FOCUS_NONE
		var idx := i
		swatch.pressed.connect(func() -> void:
			_brush_color_idx = idx
			_paint_canvas.brush_color = BRUSH_COLORS[idx]
			_refresh_paint_buttons()
		)
		tool_row.add_child(swatch)
		_color_buttons.append(swatch)

	_size_btn = Button.new()
	_size_btn.custom_minimum_size = Vector2(40, 26)
	_size_btn.focus_mode = Control.FOCUS_NONE
	_size_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_size_btn)
	_size_btn.pressed.connect(func() -> void:
		_brush_size_idx = (_brush_size_idx + 1) % BRUSH_WIDTHS.size()
		_paint_canvas.brush_width = BRUSH_WIDTHS[_brush_size_idx]
		_refresh_paint_buttons()
	)
	tool_row.add_child(_size_btn)

	_undo_btn = Button.new()
	_undo_btn.custom_minimum_size = Vector2(70, 26)
	_undo_btn.focus_mode = Control.FOCUS_NONE
	_undo_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_undo_btn)
	_undo_btn.pressed.connect(func() -> void:
		_paint_canvas.undo()
	)
	tool_row.add_child(_undo_btn)

	_clear_btn = Button.new()
	_clear_btn.custom_minimum_size = Vector2(64, 26)
	_clear_btn.focus_mode = Control.FOCUS_NONE
	_clear_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_clear_btn)
	_clear_btn.pressed.connect(func() -> void:
		_paint_canvas.clear_strokes()
	)
	tool_row.add_child(_clear_btn)

	_retake_btn = Button.new()
	_retake_btn.custom_minimum_size = Vector2(84, 26)
	_retake_btn.focus_mode = Control.FOCUS_NONE
	_retake_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_retake_btn)
	_retake_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_capture_and_show(true)
	)
	tool_row.add_child(_retake_btn)

	_attach_chk = CheckBox.new()
	_attach_chk.button_pressed = true
	_attach_chk.focus_mode = Control.FOCUS_NONE
	_attach_chk.add_theme_font_size_override("font_size", 11)
	_attach_chk.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	_attach_chk.toggled.connect(func(pressed: bool) -> void:
		_paint_canvas.dimmed = not pressed
		_paint_canvas.queue_redraw()
	)
	left.add_child(_attach_chk)

	# --- Short Video Clip strip (rolling 6–7s replay + live 6s record) ---
	var vid_card := PanelContainer.new()
	vid_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, Color(0.45, 0.78, 1.0, 0.45), 8, 1, 10, 7))
	left.add_child(vid_card)
	var vid_hbox := HBoxContainer.new()
	vid_hbox.add_theme_constant_override("separation", 10)
	vid_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vid_card.add_child(vid_hbox)

	var prev_box := PanelContainer.new()
	prev_box.custom_minimum_size = Vector2(142, 80)
	prev_box.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.03, 0.04, 0.07, 1.0), MenuTheme.GOLD_DIM, 6, 1, 1, 1))
	_video_preview = TextureRect.new()
	_video_preview.custom_minimum_size = Vector2(140, 78)
	_video_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_video_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev_box.add_child(_video_preview)
	vid_hbox.add_child(prev_box)

	var vid_col := VBoxContainer.new()
	vid_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vid_col.add_theme_constant_override("separation", 4)
	vid_hbox.add_child(vid_col)

	var vid_hdr := HBoxContainer.new()
	vid_hdr.add_theme_constant_override("separation", 6)
	_video_title_lbl = MenuTheme.make_label("Vídeo curto", 12, Color(0.55, 0.88, 1.0))
	_video_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vid_hdr.add_child(_video_title_lbl)
	_video_meta_lbl = MenuTheme.make_label("", 10, MenuTheme.TEXT_MUTED)
	vid_hdr.add_child(_video_meta_lbl)
	vid_col.add_child(vid_hdr)

	var scrub_row := HBoxContainer.new()
	scrub_row.add_theme_constant_override("separation", 6)
	_video_play_btn = Button.new()
	_video_play_btn.custom_minimum_size = Vector2(58, 24)
	_video_play_btn.focus_mode = Control.FOCUS_NONE
	_video_play_btn.add_theme_font_size_override("font_size", 10)
	MenuTheme.apply_button(_video_play_btn)
	_video_play_btn.pressed.connect(func() -> void:
		_clip_playing = not _clip_playing
		_refresh_video_controls()
	)
	scrub_row.add_child(_video_play_btn)
	_video_scrubber = HSlider.new()
	_video_scrubber.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_video_scrubber.min_value = 0.0
	_video_scrubber.max_value = 1.0
	_video_scrubber.step = 1.0
	_video_scrubber.focus_mode = Control.FOCUS_NONE
	_video_scrubber.value_changed.connect(func(v: float) -> void:
		if _scrubber_updating:
			return
		_clip_playing = false
		_clip_idx = clampi(int(round(v)), 0, maxi(0, _clip_textures.size() - 1))
		_apply_clip_frame()
		_refresh_video_controls()
	)
	scrub_row.add_child(_video_scrubber)
	vid_col.add_child(scrub_row)

	var vid_act := HBoxContainer.new()
	vid_act.add_theme_constant_override("separation", 8)
	_video_attach_chk = CheckBox.new()
	_video_attach_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_video_attach_chk.focus_mode = Control.FOCUS_NONE
	_video_attach_chk.add_theme_font_size_override("font_size", 11)
	_video_attach_chk.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	vid_act.add_child(_video_attach_chk)

	_video_record_btn = Button.new()
	_video_record_btn.custom_minimum_size = Vector2(96, 26)
	_video_record_btn.focus_mode = Control.FOCUS_NONE
	_video_record_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_video_record_btn, Color(1.0, 0.36, 0.32), 6, 8, 3)
	_video_record_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_start_manual_record()
	)
	vid_act.add_child(_video_record_btn)
	vid_col.add_child(vid_act)

	# --- Right column: Bug details & submit ---
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)

	var cat_grid := GridContainer.new()
	cat_grid.columns = 3
	cat_grid.add_theme_constant_override("h_separation", 5)
	cat_grid.add_theme_constant_override("v_separation", 5)
	right.add_child(cat_grid)
	for cat in BugReportRules.CATEGORIES:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_selected_cat = cat
			_refresh_category_pills()
		)
		cat_grid.add_child(b)
		_cat_buttons[cat] = b

	_title_edit = LineEdit.new()
	_title_edit.max_length = BugReportRules.MAX_TITLE_LEN
	_title_edit.custom_minimum_size = Vector2(0, 36)
	MenuTheme.apply_input(_title_edit)
	right.add_child(_title_edit)

	_body_edit = TextEdit.new()
	_body_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_edit.custom_minimum_size = Vector2(0, 170)
	_body_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body_edit.add_theme_stylebox_override("normal", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.GOLD_DIM, 8, 1, 10, 8))
	_body_edit.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	right.add_child(_body_edit)

	_status_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status_lbl)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	footer.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(footer)

	_submit_btn = Button.new()
	_submit_btn.custom_minimum_size = Vector2(180, 38)
	_submit_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(_submit_btn, MenuTheme.GOLD)
	_submit_btn.pressed.connect(_on_submit_pressed)
	footer.add_child(_submit_btn)


func _refresh_paint_buttons() -> void:
	for i in _color_buttons.size():
		var btn: Button = _color_buttons[i]
		var col: Color = BRUSH_COLORS[i]
		var active := (i == _brush_color_idx)
		var border := Color(1.0, 1.0, 1.0, 1.0) if active else Color(0.18, 0.20, 0.28, 1.0)
		var sb := MenuTheme.flat_box(col, border, 6, 3 if active else 1, 0, 0)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
	if _size_btn != null:
		_size_btn.text = "● " + str(BRUSH_LABELS[_brush_size_idx])
	if _undo_btn != null and _paint_canvas != null:
		_undo_btn.disabled = _paint_canvas.strokes.is_empty()
	if _clear_btn != null and _paint_canvas != null:
		_clear_btn.disabled = _paint_canvas.strokes.is_empty()


func _refresh_video_controls() -> void:
	if _video_title_lbl == null:
		return
	var lang := Game.lang
	_video_title_lbl.text = Locale.line(lang, "bug_video_title")
	_video_attach_chk.text = Locale.line(lang, "bug_video_attach")
	_video_record_btn.text = "● " + Locale.line(lang, "bug_video_record")
	_video_record_btn.disabled = _submitting
	if _rec_stop_btn != null:
		_rec_stop_btn.text = Locale.line(lang, "bug_video_stop")
	var has_vid := not _clip_textures.is_empty()
	_video_play_btn.disabled = not has_vid
	_video_play_btn.text = Locale.line(lang, "bug_video_pause" if _clip_playing else "bug_video_play")
	if has_vid:
		var sm := BugClipRules.clip_summary(_clip)
		var mfmt := Locale.line(lang, "bug_video_meta")
		_video_meta_lbl.text = (mfmt % [int(sm["frames"]), float(sm["duration_s"]), int(sm["approx_kb"])]) if not mfmt.is_empty() else ("%d frames" % int(sm["frames"]))
	else:
		_video_meta_lbl.text = Locale.line(lang, "bug_video_empty")


func _refresh_category_pills() -> void:
	var lang := Game.lang
	for cat in _cat_buttons.keys():
		var b := _cat_buttons[cat] as Button
		b.text = Locale.line(lang, "bug_cat_" + str(cat))
		MenuTheme.apply_pill(b, str(cat) == _selected_cat, MenuTheme.GOLD)


func refresh() -> void:
	if _title_lbl == null:
		return
	var lang := Game.lang
	_title_lbl.text = Locale.line(lang, "bug_title")
	_title_edit.placeholder_text = Locale.line(lang, "bug_title_ph")
	_body_edit.placeholder_text = Locale.line(lang, "bug_body_ph")
	_submit_btn.text = Locale.line(lang, "bug_sending" if _submitting else "bug_submit")
	_submit_btn.disabled = _submitting
	_shot_hint_lbl.text = Locale.line(lang, "bug_shot_hint")
	_undo_btn.text = Locale.line(lang, "bug_shot_undo")
	_clear_btn.text = Locale.line(lang, "bug_shot_clear")
	_retake_btn.text = Locale.line(lang, "bug_shot_retake")
	_attach_chk.text = Locale.line(lang, "bug_shot_attach")
	_paint_canvas.empty_text = Locale.line(lang, "bug_shot_empty")
	_paint_canvas.dimmed = not _attach_chk.button_pressed
	_paint_canvas.queue_redraw()
	_refresh_paint_buttons()
	_refresh_video_controls()
	_refresh_category_pills()

	var cname := Game.my_name if not Game.my_name.is_empty() else "-"
	var cls := SkillData.display_name(Game.my_class)
	var nat := Game.nation_name(Game.my_faction)
	var lv := maxi(1, Game.my_level)
	var xp := maxi(0, Game.my_exp)
	var bag_n := Game.my_inventory.size()
	var sp_n := Game.eth_spares.size() + (1 if EthRelicRules.has_relic(Game.eth_equipped) else 0)
	var zname := str(ZoneRules.zone_spec(Game.my_zone_id).get("name", Game.my_zone_id))
	_snap_lbl.text = Locale.line(lang, "bug_snap_preview") % [
		cname, cls, nat, lv, xp, Game.gold, Game.eth_shards, Game.safeguards, bag_n, sp_n, zname, Game.BUILD_ID
	]


func _on_bug_report_progress(sent: int, total: int) -> void:
	if not _open or not _submitting or _status_lbl == null:
		return
	var fmt := Locale.line(Game.lang, "bug_video_sending")
	_status_lbl.add_theme_color_override("font_color", MenuTheme.GOLD)
	_status_lbl.text = (fmt % [sent, total]) if not fmt.is_empty() else ("Sending video %d/%d..." % [sent, total])


func _on_submit_pressed() -> void:
	if _submitting:
		return
	var body := _body_edit.text.strip_edges()
	var title := _title_edit.text.strip_edges()
	if body.length() < BugReportRules.MIN_BODY_LEN:
		_status_lbl.add_theme_color_override("font_color", MenuTheme.DANGER)
		_status_lbl.text = Locale.line(Game.lang, "bug_err_short")
		return
	_submitting = true
	_status_lbl.add_theme_color_override("font_color", MenuTheme.GOLD)
	_status_lbl.text = Locale.line(Game.lang, "bug_sending")
	refresh()
	AudioDirector.play_ui("ui_click")
	var shot_b64 := ""
	if _attach_chk.button_pressed and _paint_canvas != null and _paint_canvas.has_image():
		shot_b64 = _paint_canvas.bake_jpeg_b64()
	var clip_json := ""
	if _video_attach_chk != null and _video_attach_chk.button_pressed and not _clip.is_empty():
		clip_json = BugClipRules.encode_clip_json(_clip)
	var host := _host_override if not _host_override.is_empty() else Game.DEFAULT_SERVER_HOST
	Game.request_submit_bug_report(host, _selected_cat, title, body, shot_b64, clip_json)


func _on_bug_report_result(ok: bool, ticket_id: String, err_code: String) -> void:
	if not _open:
		return
	_submitting = false
	var lang := Game.lang
	if ok:
		_title_edit.text = ""
		_body_edit.text = ""
		if _paint_canvas != null:
			_paint_canvas.clear_strokes()
		_status_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
		_status_lbl.text = Locale.line(lang, "bug_ok") % ticket_id
		AudioDirector.play_ui("ui_confirm")
	else:
		_status_lbl.add_theme_color_override("font_color", MenuTheme.DANGER)
		if err_code == "bug_rate_limited":
			_status_lbl.text = Locale.line(lang, "bug_err_rate")
		elif err_code == "bug_body_too_short":
			_status_lbl.text = Locale.line(lang, "bug_err_short")
		else:
			_status_lbl.text = Locale.line(lang, "bug_err_offline")
	refresh()
