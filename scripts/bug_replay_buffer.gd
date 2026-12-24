class_name BugReplayBuffer
extends Node
## Lightweight in-RAM rolling replay buffer (last 6–7 seconds @ 4 FPS, 426x240 JPEG)
## plus an on-demand 6-second manual clip recorder for the Bug Report modal.
## Pure Godot viewport capture: zero disk I/O, zero ffmpeg, works on Windows & Linux.

signal manual_record_tick(elapsed_s: float, max_s: float)
signal manual_record_finished(clip: Dictionary)

const CAPTURE_INTERVAL := 1.0 / float(BugClipRules.CLIP_FPS)
const DEFAULT_MANUAL_SECONDS := 6.0

var _ring: Array[String] = []
var _ring_bytes: Array[int] = []
var _ring_total_bytes := 0

var _manual_active := false
var _manual_elapsed := 0.0
var _manual_duration := DEFAULT_MANUAL_SECONDS
var _manual_frames: Array[String] = []
var _manual_total_bytes := 0

var _accum := 0.0
var _capturing_frame := false
var _paused := false


func _ready() -> void:
	add_to_group("bug_replay_buffer")


func set_paused(flag: bool) -> void:
	_paused = flag


func is_manual_recording() -> bool:
	return _manual_active


func start_manual_record(duration_s: float = DEFAULT_MANUAL_SECONDS) -> void:
	_manual_active = true
	_manual_elapsed = 0.0
	_manual_duration = clampf(duration_s, 1.5, float(BugClipRules.MAX_CLIP_FRAMES) / float(BugClipRules.CLIP_FPS))
	_manual_frames.clear()
	_manual_total_bytes = 0
	_accum = CAPTURE_INTERVAL  # capture first frame immediately
	manual_record_tick.emit(0.0, _manual_duration)


func stop_manual_record() -> void:
	if not _manual_active:
		return
	_manual_active = false
	var clip := {
		"fps": BugClipRules.CLIP_FPS,
		"w": BugClipRules.CLIP_WIDTH,
		"h": BugClipRules.CLIP_HEIGHT,
		"frames": _manual_frames.duplicate(),
	}
	manual_record_finished.emit(BugClipRules.sanitize_clip(clip))


func snapshot_clip() -> Dictionary:
	if _ring.is_empty():
		return {}
	return BugClipRules.sanitize_clip({
		"fps": BugClipRules.CLIP_FPS,
		"w": BugClipRules.CLIP_WIDTH,
		"h": BugClipRules.CLIP_HEIGHT,
		"frames": _ring.duplicate(),
	})


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	if _manual_active:
		_manual_elapsed += delta
		manual_record_tick.emit(minf(_manual_elapsed, _manual_duration), _manual_duration)
		_accum += delta
		if _accum >= CAPTURE_INTERVAL and not _capturing_frame:
			_accum = 0.0
			_capture_one_frame(true)
		if _manual_elapsed >= _manual_duration or _manual_frames.size() >= BugClipRules.MAX_CLIP_FRAMES:
			stop_manual_record()
		return
	if _paused or Game.ui_modal_open or Game.dialogue_active:
		return
	_accum += delta
	if _accum >= CAPTURE_INTERVAL and not _capturing_frame:
		_accum = 0.0
		_capture_one_frame(false)


func _capture_one_frame(for_manual: bool) -> void:
	var vp := get_viewport()
	if vp == null or vp.get_texture() == null:
		return
	_capturing_frame = true
	await RenderingServer.frame_post_draw
	_capturing_frame = false
	if not is_inside_tree():
		return
	vp = get_viewport()
	if vp == null or vp.get_texture() == null:
		return
	if not for_manual and (_paused or Game.ui_modal_open or Game.dialogue_active):
		return
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	img.resize(BugClipRules.CLIP_WIDTH, BugClipRules.CLIP_HEIGHT, Image.INTERPOLATE_BILINEAR)
	var b64 := ""
	var raw_len := 0
	for q in [0.48, 0.40, 0.34]:
		var buf: PackedByteArray = img.save_jpg_to_buffer(q)
		if buf.is_empty():
			continue
		var candidate := Marshalls.raw_to_base64(buf)
		if candidate.length() <= BugClipRules.MAX_FRAME_B64_LEN:
			b64 = candidate
			raw_len = buf.size()
			break
	if b64.is_empty():
		return
	if for_manual:
		if not _manual_active:
			return
		if _manual_frames.size() < BugClipRules.MAX_CLIP_FRAMES and (_manual_total_bytes + raw_len) <= BugClipRules.MAX_CLIP_BYTES:
			_manual_frames.append(b64)
			_manual_total_bytes += raw_len
	else:
		_ring.append(b64)
		_ring_bytes.append(raw_len)
		_ring_total_bytes += raw_len
		while _ring.size() > BugClipRules.MAX_CLIP_FRAMES or _ring_total_bytes > BugClipRules.MAX_CLIP_BYTES:
			_ring.pop_front()
			var dropped := int(_ring_bytes.pop_front())
			_ring_total_bytes = maxi(0, _ring_total_bytes - dropped)
