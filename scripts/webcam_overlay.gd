class_name WebcamOverlay
extends Control
## Live draggable Picture-in-Picture player facecam powered by Godot 4.6's
## native CameraServer. Renders rounded 16:9 or circle with gold/REC border,
## mirror toggle, RGB + YCbCr_SEP support, and zero external binaries.

signal notice(key: String)
signal close_requested
signal mirror_requested

const RECT_SIZES := {
	"small": Vector2(208.0, 117.0),
	"medium": Vector2(272.0, 153.0),
	"large": Vector2(352.0, 198.0),
}
const CIRCLE_SIZES := {
	"small": Vector2(140.0, 140.0),
	"medium": Vector2(184.0, 184.0),
	"large": Vector2(236.0, 236.0),
}
const GOLD_BORDER := Color(0.98, 0.83, 0.42, 0.96)
const REC_BORDER := Color(0.96, 0.30, 0.26, 0.98)

const SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D cbcr_tex : filter_linear;
uniform bool use_ycbcr = false;
uniform bool has_frame = false;
uniform bool mirror_x = true;
uniform bool is_circle = false;
uniform vec2 box_size = vec2(272.0, 153.0);
uniform float src_aspect = 1.7777;
uniform vec4 border_color : source_color = vec4(0.98, 0.83, 0.42, 0.96);
uniform float border_px = 2.5;
uniform float corner_px = 14.0;

void fragment() {
	vec2 p = (UV - 0.5) * box_size;
	float d;
	if (is_circle) {
		float r = min(box_size.x, box_size.y) * 0.5 - 1.0;
		d = length(p) - r;
	} else {
		vec2 half_b = box_size * 0.5 - vec2(corner_px + 1.0);
		vec2 q = abs(p) - half_b;
		d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner_px;
	}
	float alpha = 1.0 - smoothstep(-1.0, 0.6, d);
	if (alpha <= 0.001) {
		discard;
	}

	vec3 rgb = vec3(0.07, 0.08, 0.12);
	if (has_frame) {
		float box_aspect = box_size.x / max(box_size.y, 1.0);
		vec2 uv = UV;
		if (box_aspect > src_aspect) {
			float scale_y = src_aspect / box_aspect;
			uv.y = (uv.y - 0.5) * scale_y + 0.5;
		} else {
			float scale_x = box_aspect / max(src_aspect, 0.01);
			uv.x = (uv.x - 0.5) * scale_x + 0.5;
		}
		if (mirror_x) {
			uv.x = 1.0 - uv.x;
		}
		uv = clamp(uv, vec2(0.002), vec2(0.998));
		if (use_ycbcr) {
			float y = texture(TEXTURE, uv).r;
			vec2 cbcr = texture(cbcr_tex, uv).rg - vec2(0.5);
			rgb = vec3(
				y + 1.402 * cbcr.y,
				y - 0.344136 * cbcr.x - 0.714136 * cbcr.y,
				y + 1.772 * cbcr.x
			);
			rgb = clamp(rgb, vec3(0.0), vec3(1.0));
		} else {
			rgb = texture(TEXTURE, uv).rgb;
		}
	}

	float ring = smoothstep(-border_px - 0.9, -border_px + 0.5, d);
	vec3 col = mix(rgb, border_color.rgb, ring * border_color.a);
	COLOR = vec4(col, alpha);
}
"""

var _video_rect: TextureRect
var _mat: ShaderMaterial
var _tex_primary: CameraTexture
var _tex_secondary: CameraTexture
var _hover_bar: HBoxContainer
var _feed: CameraFeed
var _enabled := false
var _recording := false
var _shape := "rect"
var _size_key := "medium"
var _mirror := true
var _device_name := ""
var _custom_pos := false
var _dragging := false
var _drag_offset := Vector2.ZERO
var _hovered := false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	_tex_primary = CameraTexture.new()
	_tex_secondary = CameraTexture.new()

	var shader := Shader.new()
	shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("cbcr_tex", _tex_secondary)

	_video_rect = TextureRect.new()
	_video_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_video_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_video_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_rect.texture = _tex_primary
	_video_rect.material = _mat
	add_child(_video_rect)

	_hover_bar = HBoxContainer.new()
	_hover_bar.add_theme_constant_override("separation", 4)
	_hover_bar.visible = false
	_hover_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_hover_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hover_bar.offset_left = -58
	_hover_bar.offset_top = 8
	_hover_bar.offset_right = -8
	_hover_bar.offset_bottom = 30

	var mirror_btn := Button.new()
	mirror_btn.text = "⇄"
	mirror_btn.custom_minimum_size = Vector2(22, 22)
	mirror_btn.focus_mode = Control.FOCUS_NONE
	mirror_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_pill(mirror_btn, false, MenuTheme.GOLD)
	mirror_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		mirror_requested.emit()
	)
	_hover_bar.add_child(mirror_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(22, 22)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_pill(close_btn, false, Color(0.95, 0.32, 0.28))
	close_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_requested.emit()
	)
	_hover_bar.add_child(close_btn)
	add_child(_hover_bar)

	mouse_entered.connect(func() -> void:
		_hovered = true
		_update_hover_bar()
	)
	mouse_exited.connect(func() -> void:
		if not get_global_rect().has_point(get_global_mouse_position()):
			_hovered = false
			_update_hover_bar()
	)
	_apply_visual_geometry()


func _exit_tree() -> void:
	_deactivate()


func is_active() -> bool:
	return _enabled and _feed != null and _feed.feed_is_active


func set_recording_state(recording: bool) -> void:
	_recording = recording
	if _mat != null:
		_mat.set_shader_parameter("border_color", REC_BORDER if recording else GOLD_BORDER)
	_update_hover_bar()


func apply_settings(cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	var want_on := bool(cfg.get("webcam_enabled", false))
	_shape = str(cfg.get("webcam_shape", "rect"))
	_size_key = str(cfg.get("webcam_size", "medium"))
	_mirror = bool(cfg.get("webcam_mirror", true))
	var wanted_device := str(cfg.get("webcam_device", ""))

	_apply_visual_geometry()
	if not want_on:
		_enabled = false
		_deactivate()
		visible = false
		return

	var need_rebind := (not _enabled) or _feed == null or (not _feed.feed_is_active) or (wanted_device != _device_name)
	_device_name = wanted_device
	_enabled = true
	if need_rebind:
		if not _activate_feed(wanted_device):
			_enabled = false
			visible = false
			notice.emit("cap_no_camera")
			return
	visible = true
	_sync_feed_format()
	clamp_to_parent()


func place_default(parent_size: Vector2, bottom_margin: float = 112.0) -> void:
	if _custom_pos:
		clamp_to_parent()
		return
	var sz := _target_size()
	size = sz
	position = Vector2(
		maxf(12.0, parent_size.x - 16.0 - sz.x),
		maxf(12.0, parent_size.y - bottom_margin - sz.y)
	)
	_apply_shader_box()


func clamp_to_parent() -> void:
	var p := get_parent() as Control
	if p == null or p.size.x < 64.0 or p.size.y < 64.0:
		return
	position.x = clampf(position.x, 8.0, maxf(8.0, p.size.x - size.x - 8.0))
	position.y = clampf(position.y, 8.0, maxf(8.0, p.size.y - size.y - 8.0))


func _process(_delta: float) -> void:
	if not visible or _feed == null:
		return
	_sync_feed_format()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var btn := event as InputEventMouseButton
		if btn.button_index == MOUSE_BUTTON_RIGHT and btn.pressed:
			_custom_pos = false
			var p := get_parent() as Control
			if p != null:
				place_default(p.size)
			accept_event()
			return
		if btn.button_index == MOUSE_BUTTON_LEFT:
			if btn.pressed:
				_dragging = true
				_custom_pos = true
				_drag_offset = get_global_mouse_position() - global_position
				accept_event()
			elif _dragging:
				_dragging = false
				clamp_to_parent()
				accept_event()
	elif event is InputEventMouseMotion and _dragging:
		global_position = get_global_mouse_position() - _drag_offset
		clamp_to_parent()
		accept_event()


func _target_size() -> Vector2:
	if _shape == "circle":
		return CIRCLE_SIZES.get(_size_key, CIRCLE_SIZES["medium"])
	return RECT_SIZES.get(_size_key, RECT_SIZES["medium"])


func _apply_visual_geometry() -> void:
	var sz := _target_size()
	custom_minimum_size = sz
	size = sz
	_apply_shader_box()
	if _mat != null:
		_mat.set_shader_parameter("is_circle", _shape == "circle")
		_mat.set_shader_parameter("mirror_x", _mirror)
		_mat.set_shader_parameter("border_color", REC_BORDER if _recording else GOLD_BORDER)
	if _hover_bar != null:
		var inset := 18.0 if _shape == "circle" else 8.0
		_hover_bar.offset_left = -54.0 - inset
		_hover_bar.offset_right = -inset
		_hover_bar.offset_top = inset
		_hover_bar.offset_bottom = inset + 22.0


func _apply_shader_box() -> void:
	if _mat != null:
		_mat.set_shader_parameter("box_size", size)


func _update_hover_bar() -> void:
	if _hover_bar != null:
		_hover_bar.visible = _hovered and not _recording


func _activate_feed(wanted_name: String) -> bool:
	_deactivate()
	CameraServer.monitoring_feeds = true
	var feeds := CameraServer.feeds()
	if feeds.is_empty():
		return false
	var chosen: CameraFeed = null
	if not wanted_name.is_empty():
		for f in feeds:
			if f != null and f.get_name() == wanted_name:
				chosen = f
				break
	if chosen == null:
		chosen = feeds[0]
	if chosen == null:
		return false
	_pick_best_format(chosen)
	chosen.feed_is_active = true
	_feed = chosen
	var fid := _feed.get_id()
	_tex_primary.camera_feed_id = fid
	_tex_secondary.camera_feed_id = fid
	_sync_feed_format()
	return true


func _pick_best_format(feed: CameraFeed) -> void:
	var formats: Array = feed.get_formats()
	if formats.is_empty():
		return
	var best_idx := -1
	var best_score := -1e9
	for i in formats.size():
		if typeof(formats[i]) != TYPE_DICTIONARY:
			continue
		var f: Dictionary = formats[i]
		var w := int(f.get("width", 0))
		var h := int(f.get("height", 0))
		if w < 160 or h < 120:
			continue
		var num := float(f.get("framerate_numerator", 30))
		var den := maxf(1.0, float(f.get("framerate_denominator", 1)))
		var fps := (den / num) if (num > 0.0 and num < den) else (num / den)
		var fmt := str(f.get("format", "")).to_upper()
		var score := 0.0
		# Prefer 640..1280 width (~720p/480p) at >= 24 fps so webcam is smooth and crisp.
		score -= absf(float(w) - 640.0) * 0.25
		if w >= 640 and w <= 1280:
			score += 200.0
		if fps >= 24.0:
			score += 180.0
		else:
			score += fps * 4.0
		if fmt.contains("RGB") or fmt.contains("BGR"):
			score += 100.0
		elif fmt.contains("YUYV") or fmt.contains("MJPG") or fmt.contains("MJPEG"):
			score += 60.0
		if score > best_score:
			best_score = score
			best_idx = i
	if best_idx >= 0:
		feed.set_format(best_idx, {})


func _sync_feed_format() -> void:
	if _feed == null or _mat == null:
		return
	var dtype := _feed.get_datatype()
	var is_sep := dtype == CameraFeed.FEED_YCBCR_SEP
	if is_sep:
		_tex_primary.which_feed = CameraServer.FEED_Y_IMAGE
		_tex_secondary.which_feed = CameraServer.FEED_CBCR_IMAGE
	else:
		_tex_primary.which_feed = CameraServer.FEED_RGBA_IMAGE
	_mat.set_shader_parameter("use_ycbcr", is_sep)
	var tw := _tex_primary.get_width()
	var th := _tex_primary.get_height()
	var ready := tw > 2 and th > 2
	_mat.set_shader_parameter("has_frame", ready)
	if ready:
		_mat.set_shader_parameter("src_aspect", float(tw) / float(th))


func _deactivate() -> void:
	if _feed != null:
		_feed.feed_is_active = false
		_feed = null
	if _tex_primary != null:
		_tex_primary.camera_feed_id = 0
	if _tex_secondary != null:
		_tex_secondary.camera_feed_id = 0
	if _mat != null:
		_mat.set_shader_parameter("has_frame", false)
