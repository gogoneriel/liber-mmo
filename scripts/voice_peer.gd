class_name VoicePeer
extends Node
## Live voice and voice notes for one client. The mic is captured on a muted
## "Record" bus, cleaned (VoiceMicProcessor), encoded (VoiceCodec) and handed to
## `frame_ready`; Game sends it to the server, which relays it over ENet.
## Incoming frames go through one VoiceJitterBuffer per speaker into an
## AudioStreamGenerator. Nearby speakers are positioned in 3D on their pawn.
## No sockets, no files: the only network is the ENet peer owned by Game.

signal state_changed
signal speaking_changed(peer_id: int, speaking: bool)
signal transmit_changed(transmitting: bool)
signal note_recorded(blob: PackedByteArray, duration: float, wave: String)
signal note_cancelled

const SAMPLE_HZ := 16000
const FRAME := 320
const PTT_TAIL_FRAMES := 10  # keep sending 200 ms after the key is released
const MIC_IDLE_STOP_SEC := 3.0
const SPEAK_HOLD_MS := 220
const VOICE_IDLE_FREE_MS := 8000
const MAX_INBOX := 6
const GEN_BUFFER_SEC := 0.5
const GEN_CAPACITY := int(GEN_BUFFER_SEC * SAMPLE_HZ)
const TARGET_PLAYBACK_FRAMES := FRAME * 4  # 80 ms cushion to avoid 30-45 FPS underruns

## Hot mic: transmit by voice activity on the best channel, no key needed.
var open_mic := false
var muted := false
var deafened := false
var ptt_held := false
var radio_held := false
var master_volume := 1.0
var sensitivity := 1.0:
	set(v):
		sensitivity = clampf(v, 0.25, 4.0)
		_proc.sensitivity = sensitivity
## What the last transmitted frame was addressed to (VoiceCallRules.KIND_*).
var send_kind := VoiceCallRules.KIND_PROXIMITY
var transmitting := false
var mic_level := 0.0
var mic_ok := true
var party_voice := false
var recording_note := false

var _capture: AudioEffectCapture
var _bus := -1
var _mic_player: AudioStreamPlayer
var _mic_running := false
var _mic_idle := 0.0
var _down := VoiceMicProcessor.Downsampler.new(48000.0, SAMPLE_HZ)
var _proc := VoiceMicProcessor.new()
var _enc_state := VoiceCodec.new_state()
var _pcm_in := PackedFloat32Array()
var _seq := 0
var _tail := 0
var _voices := {}  # peer_id -> Dictionary
var _muted_names := {}
var _note_samples := PackedFloat32Array()
var _note_proc := VoiceMicProcessor.new()
var _note_player: AudioStreamPlayer
var _note_cache := {}  # note id -> blob
var _note_order: Array[String] = []

signal frame_ready(kind: int, seq: int, data: PackedByteArray)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_proc.sensitivity = sensitivity
	set_process(true)


func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


# ---------------------------------------------------------------- state ----

func set_open_mic(on: bool) -> void:
	open_mic = on
	state_changed.emit()


func set_muted(on: bool) -> void:
	muted = on
	state_changed.emit()


func set_deafened(on: bool) -> void:
	deafened = on
	if on:
		_free_all_voices()
	state_changed.emit()


func set_party_voice(on: bool) -> void:
	party_voice = on
	state_changed.emit()


func set_name_muted(who: String, on: bool) -> void:
	var key := who.strip_edges().to_lower()
	if key.is_empty():
		return
	if on:
		_muted_names[key] = true
	else:
		_muted_names.erase(key)
	state_changed.emit()


func is_name_muted(who: String) -> bool:
	return _muted_names.has(who.strip_edges().to_lower())


func input_devices() -> PackedStringArray:
	return AudioServer.get_input_device_list()


func set_input_device(device: String) -> void:
	AudioServer.input_device = device
	if _mic_running:
		_stop_mic()
	state_changed.emit()


func is_wanting_to_talk() -> bool:
	return not muted and not recording_note and (open_mic or ptt_held or radio_held)


func is_speaking(peer_id: int) -> bool:
	var v: Dictionary = _voices.get(peer_id, {})
	return bool(v.get("speaking", false))


func speaking_peers() -> Array[int]:
	var out: Array[int] = []
	for k in _voices.keys():
		if bool((_voices[k] as Dictionary).get("speaking", false)):
			out.append(int(k))
	return out


## Everything stops: leaving the match, the call ending, going back to the menu.
func reset() -> void:
	_stop_mic()
	_free_all_voices()
	open_mic = false
	ptt_held = false
	radio_held = false
	party_voice = false
	recording_note = false
	transmitting = false
	_tail = 0
	_proc.reset()
	_pcm_in = PackedFloat32Array()
	state_changed.emit()


# ----------------------------------------------------------------- loop ----

func _process(delta: float) -> void:
	_poll_keys()
	_pump_mic(delta)
	_pump_playback()


func _poll_keys() -> void:
	var typing := false
	var vp := get_viewport()
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		typing = focus is LineEdit or focus is TextEdit
	var window_ok := is_headless() or DisplayServer.window_is_focused()
	var v := window_ok and not typing and Input.is_key_pressed(VoiceCallRules.PTT_KEY)
	var z := window_ok and not typing and Input.is_key_pressed(VoiceCallRules.RADIO_KEY)
	if v != ptt_held or z != radio_held:
		ptt_held = v
		radio_held = z
		state_changed.emit()


func _pump_mic(delta: float) -> void:
	var want := is_wanting_to_talk() or recording_note
	var keep_warm := want or (not muted and (party_voice or open_mic))
	if keep_warm:
		_mic_idle = 0.0
		if not _mic_running:
			_start_mic()
		elif _mic_player != null and not _mic_player.playing:
			_mic_player.play()
	elif _mic_running:
		_mic_idle += delta
		if _mic_idle >= MIC_IDLE_STOP_SEC:
			_stop_mic()
	if _capture == null or not _mic_running:
		_set_transmitting(false)
		mic_level = 0.0
		return
	var avail := _capture.get_frames_available()
	if avail <= 0:
		return
	var raw := _capture.get_buffer(avail)
	if not want and _tail <= 0:
		_pcm_in = PackedFloat32Array()
		mic_level = 0.0
		_set_transmitting(false)
		return
	_pcm_in.append_array(_down.push(raw))
	if _pcm_in.size() > FRAME * 8:
		_pcm_in = _pcm_in.slice(_pcm_in.size() - FRAME * 4)
	while _pcm_in.size() >= FRAME:
		var chunk := _pcm_in.slice(0, FRAME)
		_pcm_in = _pcm_in.slice(FRAME)
		if recording_note:
			_take_note_chunk(chunk)
		else:
			_send_chunk(chunk, want)


func _send_chunk(chunk: PackedFloat32Array, want: bool) -> void:
	if want:
		_tail = PTT_TAIL_FRAMES
	else:
		_tail -= 1
	var manual_key := ptt_held or radio_held
	var frames := _proc.process(chunk, manual_key)
	mic_level = _proc.level
	_set_transmitting(not frames.is_empty())
	if frames.is_empty():
		return
	send_kind = VoiceCallRules.pick_kind(radio_held, Game.voice_in_war(), Game.voice_call_peer != 0, party_voice)
	for f in frames:
		var data := VoiceCodec.encode(f, _enc_state)
		_seq = (_seq + 1) & 0xFFFF
		frame_ready.emit(send_kind, _seq, data)


func _set_transmitting(on: bool) -> void:
	if transmitting != on:
		transmitting = on
		transmit_changed.emit(on)


func _start_mic() -> void:
	if is_headless():
		mic_ok = false
		return
	_ensure_capture()
	if _mic_player == null:
		_mic_player = AudioStreamPlayer.new()
		_mic_player.stream = AudioStreamMicrophone.new()
		_mic_player.bus = "Record"
		add_child(_mic_player)
	_down = VoiceMicProcessor.Downsampler.new(float(AudioServer.get_mix_rate()), SAMPLE_HZ)
	_pcm_in = PackedFloat32Array()
	_proc.reset()
	_proc.sensitivity = sensitivity
	_mic_player.play()
	_mic_running = true
	mic_ok = AudioServer.get_input_device_list().size() > 0


func _stop_mic() -> void:
	if _mic_player != null and _mic_running:
		_mic_player.stop()
	_mic_running = false
	_mic_idle = 0.0
	if _capture != null:
		_capture.clear_buffer()
	_set_transmitting(false)


func _ensure_capture() -> void:
	_bus = AudioServer.get_bus_index("Record")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "Record")
		AudioServer.set_bus_send(_bus, "Master")
		AudioServer.set_bus_mute(_bus, true)
	for i in AudioServer.get_bus_effect_count(_bus):
		var fx := AudioServer.get_bus_effect(_bus, i)
		if fx is AudioEffectCapture:
			_capture = fx
			return
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.5
	AudioServer.add_bus_effect(_bus, _capture)


# ---------------------------------------------------------- voice notes ----

func start_note() -> bool:
	if recording_note or muted:
		return false
	recording_note = true
	_note_samples = PackedFloat32Array()
	_note_proc.reset()
	_pcm_in = PackedFloat32Array()
	state_changed.emit()
	return true


func stop_note(send: bool = true) -> void:
	if not recording_note:
		return
	recording_note = false
	var samples := _note_samples
	_note_samples = PackedFloat32Array()
	var duration := float(samples.size()) / float(SAMPLE_HZ)
	state_changed.emit()
	if not send or duration < VoiceNoteRules.MIN_SECONDS:
		note_cancelled.emit()
		return
	if samples.size() > int(VoiceNoteRules.MAX_SECONDS * SAMPLE_HZ):
		samples = samples.slice(0, int(VoiceNoteRules.MAX_SECONDS * SAMPLE_HZ))
		duration = VoiceNoteRules.MAX_SECONDS
	note_recorded.emit(VoiceCodec.encode_clip(samples), duration, VoiceNoteRules.waveform(samples))


func _take_note_chunk(chunk: PackedFloat32Array) -> void:
	var clean := _note_proc.condition(chunk)
	_note_proc.apply_gain(clean)
	mic_level = _note_proc.level
	_note_samples.append_array(clean)
	if float(_note_samples.size()) / float(SAMPLE_HZ) >= VoiceNoteRules.MAX_SECONDS:
		stop_note(true)


func note_seconds() -> float:
	return float(_note_samples.size()) / float(SAMPLE_HZ)


func remember_note(note_id: String, blob: PackedByteArray) -> void:
	if note_id.is_empty():
		return
	_note_cache[note_id] = blob
	_note_order.append(note_id)
	while _note_order.size() > VoiceNoteRules.KEEP_NOTES:
		_note_cache.erase(_note_order.pop_front())


func has_note(note_id: String) -> bool:
	return _note_cache.has(note_id)


func play_note(note_id: String) -> bool:
	if deafened or not _note_cache.has(note_id):
		return false
	var pcm := VoiceCodec.decode_clip(_note_cache[note_id])
	if pcm.is_empty():
		return false
	var bytes := PackedByteArray()
	bytes.resize(pcm.size() * 2)
	for i in pcm.size():
		bytes.encode_s16(i * 2, clampi(int(roundf(pcm[i] * 32767.0)), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_HZ
	wav.stereo = false
	wav.data = bytes
	if _note_player == null:
		_note_player = AudioStreamPlayer.new()
		add_child(_note_player)
	_note_player.stop()
	_note_player.stream = wav
	_note_player.volume_db = VoiceCallRules.playback_db(master_volume)
	_note_player.play()
	return true


func stop_note_playback() -> void:
	if _note_player != null:
		_note_player.stop()


# ------------------------------------------------------------- playback ----

## A frame relayed by the server from `from_peer`.
func receive_frame(from_peer: int, kind: int, seq: int, data: PackedByteArray, speaker_name: String = "") -> void:
	if deafened or from_peer <= 0:
		return
	if not speaker_name.is_empty() and is_name_muted(speaker_name):
		return
	var pcm := VoiceCodec.decode(data)
	if pcm.is_empty():
		return
	var v: Dictionary = _voices.get(from_peer, {})
	if v.is_empty():
		v = {"jb": VoiceJitterBuffer.new(), "player": null, "playback": null, "kind": -1, "speaking": false, "heard_ms": 0, "seen_ms": 0, "gain": 1.0}
		_voices[from_peer] = v
	v["kind"] = kind
	v["seen_ms"] = Time.get_ticks_msec()
	(v["jb"] as VoiceJitterBuffer).push(seq, pcm)


func _pump_playback() -> void:
	if _voices.is_empty():
		return
	var now := Time.get_ticks_msec()
	var drop: Array = []
	for pid in _voices.keys():
		var v: Dictionary = _voices[pid]
		var jb: VoiceJitterBuffer = v["jb"]
		var playback: AudioStreamGeneratorPlayback = v.get("playback")
		if playback == null and jb.queued() >= jb.depth:
			if _ensure_player(int(pid), v):
				playback = v.get("playback")
		if playback != null:
			if not _ensure_player(int(pid), v):
				playback = null
			else:
				playback = v.get("playback")
		if playback != null:
			var avail := playback.get_frames_available()
			var queued := maxi(0, GEN_CAPACITY - avail)
			var guard := 0
			while queued < TARGET_PLAYBACK_FRAMES and guard < 6:
				guard += 1
				var f := jb.pop()
				if f.is_empty():
					break
				if not playback.can_push_buffer(f.size()):
					break
				var stereo := PackedVector2Array()
				stereo.resize(f.size())
				for i in f.size():
					var s := f[i]
					stereo[i] = Vector2(s, s)
				playback.push_buffer(stereo)
				queued += f.size()
				v["heard_ms"] = now
		var speaking := now - int(v.get("heard_ms", 0)) < SPEAK_HOLD_MS
		if speaking != bool(v.get("speaking", false)):
			v["speaking"] = speaking
			speaking_changed.emit(int(pid), speaking)
		if v.get("player") != null:
			_apply_volume(int(pid), v)
		if not speaking and now - int(v.get("seen_ms", now)) > VOICE_IDLE_FREE_MS:
			drop.append(pid)
	for pid in drop:
		_free_voice(int(pid))


func _ensure_player(pid: int, v: Dictionary) -> bool:
	var kind := int(v.get("kind", VoiceCallRules.KIND_PARTY))
	var want_3d := kind == VoiceCallRules.KIND_PROXIMITY
	var pawn: Node3D = Game.voice_pawn(pid) if want_3d else null
	var player: Node = v.get("player")
	var is_3d := player is AudioStreamPlayer3D
	if player != null and is_instance_valid(player) and is_3d == (pawn != null) and v.get("playback") != null:
		return true
	if player != null and is_instance_valid(player):
		player.queue_free()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_HZ
	gen.buffer_length = GEN_BUFFER_SEC
	if pawn != null:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = gen
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p3.max_distance = 0.0
		p3.bus = "Master"
		pawn.add_child(p3)
		p3.position = Vector3(0, 1.6, 0)
		p3.play()
		player = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.stream = gen
		p2.bus = "Master"
		add_child(p2)
		p2.play()
		player = p2
	v["player"] = player
	v["playback"] = player.get_stream_playback() as AudioStreamGeneratorPlayback
	return v["playback"] != null


func _apply_volume(pid: int, v: Dictionary) -> void:
	var player: Node = v.get("player")
	if player == null or not is_instance_valid(player):
		v["player"] = null
		v["playback"] = null
		return
	var kind := int(v.get("kind", 0))
	var gain := master_volume
	if kind == VoiceCallRules.KIND_PROXIMITY:
		gain *= VoiceCallRules.proximity_gain(Game.voice_distance_to(pid))
	var db := VoiceCallRules.playback_db(gain)
	if player is AudioStreamPlayer3D:
		(player as AudioStreamPlayer3D).volume_db = db
	else:
		(player as AudioStreamPlayer).volume_db = db


func _free_voice(pid: int) -> void:
	var v: Dictionary = _voices.get(pid, {})
	var player: Node = v.get("player")
	if player != null and is_instance_valid(player):
		player.queue_free()
	if bool(v.get("speaking", false)):
		speaking_changed.emit(pid, false)
	_voices.erase(pid)


func _free_all_voices() -> void:
	for pid in _voices.keys():
		_free_voice(int(pid))
	_voices.clear()


func drop_peer(pid: int) -> void:
	_free_voice(pid)
