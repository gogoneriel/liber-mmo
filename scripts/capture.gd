class_name Capture
extends Node
## Local photo and Full HD clip. ffmpeg is started only from this script.
## A headless display never grabs a frame and never starts a process.

signal notice(key: String, filename: String)
signal state_changed

const FPS := CaptureRules.FPS
const MIN_SEC := 60.0
const MAX_LIMIT_SEC := 600.0
const WIDTH := CaptureRules.WIDTH
const HEIGHT := CaptureRules.HEIGHT
const CAPTURE_MIC_BUS := "CaptureMic"

## Called with true while the shot or the clip must leave the buttons out.
var chrome: Callable

var _recording := false
var _starting := false
var _stopping := false
var _shot_busy := false
var _hit_cap := false
var _audio_ok := false
var _mic_on := false
var _elapsed := 0.0
var _max_sec := 300.0
var _frames_written := 0
var _sample_rate := 48000
var _silence_wait := 0.0
var _ffmpeg_pid := 0
var _audio_pid := 0
var _mux_pid := 0
var _muxing := false
var _final_path := ""
var _tmp_video := ""
var _tmp_audio := ""
var _stop_at_msec := 0
var _out_path := ""
var _video_pipe: Object
var _video_err: Object
var _audio_pipe: Object
var _audio_err: Object
var _effect: AudioEffectCapture
var _mic_effect: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _mic_pending := PackedVector2Array()
var _seq := 0


func is_recording() -> bool:
	return _recording or _starting


func is_stopping() -> bool:
	return _stopping


func get_elapsed() -> float:
	return _elapsed


func get_max_sec() -> float:
	return _max_sec


func request_shot() -> void:
	if _headless() or _shot_busy or _recording or _starting or _stopping:
		return
	_shot_busy = true
	_take_shot()


func toggle_record() -> void:
	if _headless() or _starting:
		return
	if _recording:
		_stop_record(false)
		return
	if _stopping or _shot_busy:
		return
	_begin_record()


func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_on_frame_post_draw)


func _exit_tree() -> void:
	_video_pipe = _close_pipe(_video_pipe)
	_video_err = _close_pipe(_video_err)
	_audio_pipe = _close_pipe(_audio_pipe)
	_audio_err = _close_pipe(_audio_err)
	_kill(_ffmpeg_pid)
	_kill(_audio_pid)
	_kill(_mux_pid)
	_teardown_mic()
	_remove_audio_effect()


func _process(delta: float) -> void:
	if _recording:
		_elapsed += delta
		_pull_audio(delta)
		if _elapsed >= _max_sec:
			_stop_record(true)
	elif _stopping:
		_pump_stop()


func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _set_chrome(hidden: bool) -> void:
	if chrome.is_valid():
		chrome.call(hidden)


func _take_shot() -> void:
	_set_chrome(true)
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := _grab(false)
	_set_chrome(false)
	_shot_busy = false
	if img == null:
		notice.emit("cap_failed", "")
		return
	var name := "liber-shot-%s.png" % _stamp()
	if img.save_png("user://%s" % name) != OK:
		notice.emit("cap_failed", "")
		return
	notice.emit("cap_saved", name)


func _begin_record() -> void:
	_starting = true
	_max_sec = clampf(float(Game.settings.get("record_max_sec", 300)), MIN_SEC, MAX_LIMIT_SEC)
	if not _ffmpeg_ready():
		_starting = false
		notice.emit("cap_no_ffmpeg", "")
		return
	_set_chrome(true)
	state_changed.emit()
	_audio_ok = await _prepare_audio()
	if not is_inside_tree():
		return
	if _audio_ok and bool(Game.settings.get("record_mic", false)):
		_prepare_mic()
	_final_path = OS.get_user_data_dir().path_join("liber-clip-%s.mp4" % _stamp())
	_tmp_video = OS.get_user_data_dir().path_join(CaptureRules.TMP_VIDEO)
	_tmp_audio = OS.get_user_data_dir().path_join(CaptureRules.TMP_AUDIO)
	# With sound the video goes to a temporary file first and a last ffmpeg joins the two.
	_out_path = _tmp_video if _audio_ok else _final_path
	if not _start_ffmpeg():
		_teardown_audio()
		_set_chrome(false)
		_starting = false
		state_changed.emit()
		notice.emit("cap_failed", "")
		return
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	_elapsed = 0.0
	_frames_written = 0
	_hit_cap = false
	_silence_wait = 0.0
	_recording = true
	_starting = false
	state_changed.emit()
	notice.emit("cap_recording", "")


func _stop_record(hit_cap: bool) -> void:
	if not _recording:
		return
	_recording = false
	_stopping = true
	_hit_cap = hit_cap
	_pull_audio(0.0)
	_video_pipe = _close_pipe(_video_pipe)
	_video_err = _close_pipe(_video_err)
	_audio_pipe = _close_pipe(_audio_pipe)
	_audio_err = _close_pipe(_audio_err)
	_teardown_mic()
	_remove_audio_effect()
	_stop_at_msec = Time.get_ticks_msec() + 35000
	state_changed.emit()


func _pump_stop() -> void:
	if _muxing:
		_pump_mux()
		return
	var video_done := _ffmpeg_pid <= 0 or not OS.is_process_running(_ffmpeg_pid)
	var audio_done := _audio_pid <= 0 or not OS.is_process_running(_audio_pid)
	if not video_done or not audio_done:
		if Time.get_ticks_msec() <= _stop_at_msec:
			return
		_kill(_ffmpeg_pid)
		_kill(_audio_pid)
	_ffmpeg_pid = 0
	_audio_pid = 0
	if _audio_ok and _file_nonempty(_tmp_video) and _file_nonempty(_tmp_audio):
		var pipes: Dictionary = OS.execute_with_pipe("ffmpeg", CaptureRules.mux_args(_tmp_video, _tmp_audio, _final_path), false)
		_mux_pid = int(pipes.get("pid", 0))
		if _mux_pid > 0:
			_muxing = true
			_stop_at_msec = Time.get_ticks_msec() + 120000
			return
	_finish_stop()


func _pump_mux() -> void:
	if _mux_pid > 0 and OS.is_process_running(_mux_pid):
		if Time.get_ticks_msec() <= _stop_at_msec:
			return
		_kill(_mux_pid)
	_mux_pid = 0
	_muxing = false
	_finish_stop()


func _finish_stop() -> void:
	_stopping = false
	if _audio_ok:
		_shrink_temp(_tmp_video)
		_shrink_temp(_tmp_audio)
	var name := _final_path.get_file()
	_set_chrome(false)
	state_changed.emit()
	if not _file_nonempty(_final_path):
		notice.emit("cap_failed", name)
	elif not _audio_ok:
		notice.emit("cap_no_audio", name)
	elif _hit_cap:
		notice.emit("cap_saved_limit", name)
	else:
		notice.emit("cap_saved", name)
	_out_path = ""
	_final_path = ""


func _on_frame_post_draw() -> void:
	if not _recording or _video_pipe == null:
		return
	var owed := int(_elapsed * float(FPS)) - _frames_written
	if owed < 1:
		return
	var img := _grab(true)
	if img == null:
		return
	var data := img.get_data()
	if data.size() != WIDTH * HEIGHT * 3:
		return
	var count := mini(owed, 2)
	for _i in count:
		if not _video_pipe.store_buffer(data):
			_stop_record(false)
			return
		_frames_written += 1


func _grab(scale_hd: bool) -> Image:
	var vp := get_viewport()
	if vp == null:
		return null
	var tex := vp.get_texture()
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGB8)
	if scale_hd and (img.get_width() != WIDTH or img.get_height() != HEIGHT):
		img.resize(WIDTH, HEIGHT, Image.INTERPOLATE_BILINEAR)
	return img


func _ffmpeg_ready() -> bool:
	var output: Array = []
	return OS.execute("ffmpeg", PackedStringArray(["-version"]), output, true) == 0


func _prepare_audio() -> bool:
	var rate := int(AudioServer.get_mix_rate())
	_sample_rate = rate if rate > 0 else 48000
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return false
	var fx := AudioEffectCapture.new()
	fx.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, fx)
	_effect = fx
	var live := false
	for _i in 3:
		if not is_inside_tree():
			_remove_audio_effect()
			return false
		await get_tree().process_frame
		if _effect != null and _effect.get_frames_available() > 0:
			_effect.get_buffer(_effect.get_frames_available())
			live = true
			break
	if not live:
		_remove_audio_effect()
		return false
	# Audio goes to its own ffmpeg through stdin: no named pipe, no dd, works on Windows and Linux.
	var tmp := OS.get_user_data_dir().path_join(CaptureRules.TMP_AUDIO)
	var proc: Dictionary = OS.execute_with_pipe("ffmpeg", CaptureRules.audio_args(_sample_rate, tmp), false)
	_audio_pid = int(proc.get("pid", 0))
	_audio_pipe = proc.get("stdio", null)
	_audio_err = proc.get("stderr", null)
	if _audio_pid <= 0 or _audio_pipe == null:
		_teardown_audio()
		return false
	return true


func _start_ffmpeg() -> bool:
	var args := CaptureRules.video_args(_out_path)
	var pipes: Dictionary = OS.execute_with_pipe("ffmpeg", args, false)
	_ffmpeg_pid = int(pipes.get("pid", 0))
	_video_pipe = pipes.get("stdio", null)
	_video_err = pipes.get("stderr", null)
	if _ffmpeg_pid <= 0 or _video_pipe == null:
		_ffmpeg_pid = 0
		_video_pipe = null
		return false
	return true


func _pull_audio(delta: float) -> void:
	if not _audio_ok or _audio_pipe == null:
		return
	if _mic_on and _mic_effect != null:
		var m_avail := _mic_effect.get_frames_available()
		if m_avail > 0:
			_mic_pending.append_array(_mic_effect.get_buffer(m_avail))
			var cap_len := _sample_rate * 2
			if _mic_pending.size() > cap_len:
				_mic_pending = _mic_pending.slice(_mic_pending.size() - cap_len)
	var frames := PackedVector2Array()
	if _effect != null:
		var avail := _effect.get_frames_available()
		if avail > 0:
			frames = _effect.get_buffer(avail)
			_silence_wait = 0.0
	if frames.is_empty():
		_silence_wait += delta
		if _silence_wait < 0.05:
			return
		var count := maxi(1, int(float(_sample_rate) * _silence_wait))
		_silence_wait = 0.0
		frames.resize(mini(count, _sample_rate))
	var mic_count := mini(frames.size(), _mic_pending.size()) if _mic_on else 0
	var mic_gain := clampf(float(Game.settings.get("voice_sensitivity", 1.0)), 0.25, 2.5)
	var pcm := PackedByteArray()
	pcm.resize(frames.size() * 4)
	for i in frames.size():
		var sample: Vector2 = frames[i]
		if i < mic_count:
			sample += _mic_pending[i] * mic_gain
		pcm.encode_s16(i * 4, int(clampf(sample.x, -1.0, 1.0) * 32767.0))
		pcm.encode_s16(i * 4 + 2, int(clampf(sample.y, -1.0, 1.0) * 32767.0))
	if mic_count > 0:
		_mic_pending = _mic_pending.slice(mic_count)
	if not _audio_pipe.store_buffer(pcm):
		_stop_record(false)


func _prepare_mic() -> void:
	_teardown_mic()
	var inputs := AudioServer.get_input_device_list()
	if inputs.is_empty():
		return
	var wanted := str(Game.settings.get("voice_input", ""))
	if not wanted.is_empty() and inputs.has(wanted):
		AudioServer.input_device = wanted
	var bus := AudioServer.get_bus_index(CAPTURE_MIC_BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, CAPTURE_MIC_BUS)
		AudioServer.set_bus_send(bus, "Master")
		AudioServer.set_bus_mute(bus, true)
	var fx := AudioEffectCapture.new()
	fx.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, fx)
	_mic_effect = fx
	_mic_player = AudioStreamPlayer.new()
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = CAPTURE_MIC_BUS
	add_child(_mic_player)
	_mic_player.play()
	_mic_pending = PackedVector2Array()
	_mic_on = true


func _teardown_mic() -> void:
	_mic_on = false
	_mic_pending = PackedVector2Array()
	if _mic_player != null:
		_mic_player.stop()
		_mic_player.queue_free()
		_mic_player = null
	if _mic_effect != null:
		var bus := AudioServer.get_bus_index(CAPTURE_MIC_BUS)
		if bus >= 0:
			for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
				if AudioServer.get_bus_effect(bus, i) == _mic_effect:
					AudioServer.remove_bus_effect(bus, i)
					break
		_mic_effect = null


func _teardown_audio() -> void:
	_audio_pipe = _close_pipe(_audio_pipe)
	_audio_err = _close_pipe(_audio_err)
	_kill(_audio_pid)
	_audio_pid = 0
	_teardown_mic()
	_remove_audio_effect()


func _remove_audio_effect() -> void:
	if _effect == null:
		return
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == _effect:
				AudioServer.remove_bus_effect(bus, i)
				break
	_effect = null


## Overwrite a temporary clip part with a few silent milliseconds so it frees its disk space.
func _shrink_temp(path: String) -> void:
	if path.is_empty():
		return
	OS.execute("ffmpeg", CaptureRules.shrink_args(path), [], true)


func _close_pipe(pipe: Object) -> Object:
	if pipe != null:
		pipe.close()
	return null


func _kill(pid: int) -> void:
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)


func _file_nonempty(path: String) -> bool:
	if path.is_empty():
		return false
	return OS.execute("ffmpeg", CaptureRules.probe_args(path), [], true) == 0


func _stamp() -> String:
	_seq += 1
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d-%02d%02d%02d-%d" % [d.year, d.month, d.day, d.hour, d.minute, d.second, _seq]
