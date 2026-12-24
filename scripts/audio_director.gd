extends Node
## Local playback for the relic war. Streams are imported resources. Nothing
## here touches the disk, the shell, or the network. Headless and autotest
## runs never start a player. Cue names live in AudioCues.

const REMOTE_PLAYER_STEP_DIST := 14.0
const REMOTE_MOB_STEP_DIST := 10.0
const REMOTE_STEP_DEBOUNCE_MS := 180

var _streams := {}
var _music_on: AudioStreamPlayer
var _music_off: AudioStreamPlayer
var _intro_active := false
var _ambience: AudioStreamPlayer
var _ambience_cue := ""
var _hum: AudioStreamPlayer
var _ui: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_i := 0
var _world: Array[AudioStreamPlayer3D] = []
var _world_i := 0
var _bed := ""
var _menu_open := false
var _holder_was := ""
var _match_announced := false
var _dipped := false
var _music_vol := 0.7
var _sfx_vol := 0.8
var _duck := 0.0
var _built := false
var _last_remote_step_ms := 0


static func golpe_cue(class_code: String, variant: int = 0) -> String:
	return AudioCues.golpe_cue(class_code, variant)


static func cast_cue(class_code: String, skill_key: String) -> String:
	return AudioCues.cast_cue(class_code, skill_key)


func audible() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if Game.autotest:
		return false
	return true


func open_menu() -> void:
	_menu_open = true


func start_intro_music() -> void:
	if not audible() or not _built:
		return
	_intro_active = true
	# Play dedicated intro_epic.ogg if shipped, otherwise our real menu.ogg score
	# at normal menu loudness so it flows seamlessly into MainMenu with zero restart.
	if _stream("intro_epic") != null:
		_set_bed("intro_epic")
	else:
		_set_bed("menu")


func end_intro_music(crossfade_to_menu: bool = true) -> void:
	_intro_active = false
	if crossfade_to_menu and audible() and _built:
		_menu_open = true
		_set_bed("menu")
	elif not _in_world() and _bed == "intro_epic":
		_fade_out_current_bed()


func play_page_turn() -> void:
	if not audible() or not _built:
		return
	if _stream("page_turn") != null:
		play_ui("page_turn")
		return
	_play("ui_click", true, Vector3.ZERO, true, 0.84, -4.0)


func play_ui(cue: String) -> void:
	_play(cue, true, Vector3.ZERO, true)


func play_pawn(cue: String, pawn: Node3D, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if pawn == null or not is_instance_valid(pawn):
		return
	var local := pawn.get("arm") != null
	if cue == "footstep":
		if not local:
			var max_dist := REMOTE_MOB_STEP_DIST if bool(pawn.get("is_mob")) else REMOTE_PLAYER_STEP_DIST
			var listener := _listener_position()
			if listener.distance_to(pawn.global_position) > max_dist:
				return
			var now_ms := Time.get_ticks_msec()
			if now_ms - _last_remote_step_ms < REMOTE_STEP_DEBOUNCE_MS:
				return
			_last_remote_step_ms = now_ms
			volume_db = -11.0
		else:
			volume_db = -5.0
		pitch = randf_range(0.93, 1.07)
	_play(cue, local, pawn.global_position, false, pitch, volume_db)


func _listener_position() -> Vector3:
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("players"):
			if is_instance_valid(node) and node.get("arm") != null:
				return (node as Node3D).global_position
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			return cam.global_position
	return Vector3.ZERO


func play_at(cue: String, at: Vector3) -> void:
	_play(cue, false, at, false)


## Plays one pre-generated PT-BR NPC voice line on the UI bus and returns its
## duration in seconds (0.0 when the cue is empty, inaudible or missing), so
## the dialogue typewriter can sync to the speech.
func play_voice(cue: String) -> float:
	if cue == "" or not audible() or not _built:
		return 0.0
	var stream := _stream(cue)
	if stream == null:
		return 0.0
	_voice.stream = stream
	_voice.play()
	print("audio: cue=voice/%s" % cue.get_file().get_basename())
	return stream.get_length()


func voice_playing() -> bool:
	return _voice != null and _voice.playing


func stop_voice() -> void:
	if _voice != null and _voice.playing:
		_voice.stop()


func dip() -> void:
	_dipped = true


func restore() -> void:
	_dipped = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_buses()
	_build_players()
	_built = true


func _process(delta: float) -> void:
	if not audible() or not _built:
		return
	_apply_buses(delta)
	if _intro_active:
		if _ambience != null and _ambience.playing:
			_ambience.stop()
		return
	if _in_world():
		_menu_open = false
		_tick_field()
		return
	_match_announced = false
	_holder_was = ""
	_dipped = false
	if _ambience != null and _ambience.playing:
		_ambience.stop()
	if _menu_open:
		_set_bed("menu")


func _zone_ambience_cue() -> String:
	if Game.my_zone_id == ZoneRules.ZONE_CASTLE and _stream("ambience_castle") != null:
		return "ambience_castle"
	return "ambience"


## The low Mythallar drone under a first-person NPC talk in the Castle.
func play_hum(cue: String) -> void:
	if cue == "" or not audible() or not _built:
		return
	var stream := _stream(cue)
	if stream == null:
		return
	_hum.stream = stream
	_hum.play()
	print("audio: cue=%s" % cue)


func stop_hum() -> void:
	if _hum != null and _hum.playing:
		_hum.stop()


func _tick_field() -> void:
	if _ambience != null:
		# Zone-aware wind: the Castle Square hums with its own Netheriel bed.
		var want := _zone_ambience_cue()
		if want != _ambience_cue or not _ambience.playing:
			var stream := _stream(want)
			if stream != null:
				_ambience.stop()
				_ambience.stream = stream
				_ambience.play()
				_ambience_cue = want
				print("audio: cue=%s" % want)
	var holder := _holder()
	if holder != "" and _holder_was == "":
		play_at("relic_take", Vector3(0.0, 1.2, 0.0))
	_holder_was = holder
	_set_bed("relic" if holder != "" else "field")
	var phase := _phase()
	if phase == "encerrada":
		if not _match_announced:
			_match_announced = true
			play_ui("match_end")
	else:
		_match_announced = false


func _play(cue: String, local: bool, at: Vector3, ui: bool, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if cue == "" or not audible() or not _built:
		return
	var stream := _stream(cue)
	if stream == null:
		return
	var label := cue.get_file().get_basename() if cue.begins_with("res://") else cue
	print("audio: cue=%s" % label)
	if ui:
		_ui.stream = stream
		_ui.pitch_scale = pitch
		_ui.play()
		return
	if local:
		var voice := _sfx[_sfx_i]
		_sfx_i = (_sfx_i + 1) % _sfx.size()
		voice.stream = stream
		voice.pitch_scale = pitch
		voice.volume_db = volume_db
		voice.play()
		return
	var world_voice := _world[_world_i]
	_world_i = (_world_i + 1) % _world.size()
	world_voice.global_position = at
	world_voice.stream = stream
	world_voice.pitch_scale = pitch
	world_voice.volume_db = volume_db
	world_voice.play()


func _set_bed(cue: String) -> void:
	if _music_on == null:
		return
	if cue == _bed and _music_on.playing:
		return
	var stream := _stream(cue)
	if stream == null:
		return
	_bed = cue
	var nxt := _music_off
	var prev := _music_on
	nxt.stream = stream
	nxt.volume_db = -26.0
	nxt.play()
	_music_on = nxt
	_music_off = prev
	var tween := create_tween()
	tween.tween_property(nxt, "volume_db", -4.0, 0.7)
	if prev.playing:
		tween.parallel().tween_property(prev, "volume_db", -36.0, 0.7)
		tween.chain().tween_callback(prev.stop)
	print("audio: cue=%s" % cue)


## Music and SFX follow the Config sliders every frame. The relic, a dip and
## someone talking on voice only subtract from that base.
func _apply_buses(delta: float) -> void:
	var talking := (Game.voice_peer != null and (Game.voice_peer.transmitting or not Game.voice_peer.speaking_peers().is_empty())) or voice_playing()
	# Duck in quickly, release slowly so a pause between words does not pump.
	_duck = move_toward(_duck, 1.0 if talking else 0.0, delta * (8.0 if talking else 1.5))
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		var relic := _in_world() and _holder() != ""
		AudioServer.set_bus_volume_db(m_idx, AudioCues.music_bus_db(_music_vol, relic, _dipped, _duck))
	var s_idx := AudioServer.get_bus_index("SFX")
	if s_idx >= 0:
		AudioServer.set_bus_volume_db(s_idx, AudioCues.sfx_bus_db(_sfx_vol, _duck))


func _stream(cue: String) -> AudioStream:
	if _streams.has(cue):
		var cached: AudioStream = _streams[cue]
		return cached
	var path := AudioCues.path_for(cue)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var loaded: AudioStream = load(path)
	if loaded == null:
		return null
	if loaded is AudioStreamOggVorbis and AudioCues.loops(cue):
		(loaded as AudioStreamOggVorbis).loop = true
	elif loaded is AudioStreamMP3 and AudioCues.loops(cue):
		(loaded as AudioStreamMP3).loop = true
	elif loaded is AudioStreamWAV and AudioCues.loops(cue):
		(loaded as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_streams[cue] = loaded
	return loaded


func _in_world() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	return scene.scene_file_path.ends_with("world.tscn")


func _authority_view() -> bool:
	return Game.preview or Game.tower or Game.is_server


func _holder() -> String:
	if _authority_view():
		return Game.holder
	return Game.c_holder


func _phase() -> String:
	if _authority_view():
		return Game.match_phase
	return Game.c_phase


func _ensure_buses() -> void:
	_ensure_bus("Music", -2.0)
	_ensure_bus("SFX", -2.0)
	_ensure_bus("UI", -6.0)
	apply_settings(Game.settings)
	if not Game.settings_changed.is_connected(apply_settings):
		Game.settings_changed.connect(apply_settings)


func apply_settings(data: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Game.settings_changed carries no payload; fall back to the live settings.
	if data.is_empty():
		data = Game.settings
	var clean := SettingsStore.sanitize(data)
	SettingsStore.apply_audio_to_engine(clean)
	_music_vol = float(clean["music_volume"])
	_sfx_vol = float(clean["sfx_volume"])
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		AudioServer.set_bus_volume_db(m_idx, AudioCues.music_bus_db(_music_vol, false, false))
	var s_idx := AudioServer.get_bus_index("SFX")
	if s_idx >= 0:
		AudioServer.set_bus_volume_db(s_idx, AudioCues.sfx_bus_db(_sfx_vol))
	var u_idx := AudioServer.get_bus_index("UI")
	if u_idx >= 0:
		var uv := float(clean["sfx_volume"])
		AudioServer.set_bus_volume_db(u_idx, -80.0 if uv <= 0.001 else linear_to_db(uv) - 6.0)


func _ensure_bus(bus_name: String, volume_db: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, volume_db)


func _build_players() -> void:
	_music_on = _flat("Music")
	_music_off = _flat("Music")
	_ambience = _flat("SFX")
	_ambience.volume_db = -14.0
	for _i in 6:
		_sfx.append(_flat("SFX"))
	_hum = _flat("SFX")
	_hum.volume_db = -16.0
	_ui = _flat("UI")
	_ui.max_polyphony = 4
	_voice = _flat("UI")
	_voice.max_polyphony = 1
	for _i in 8:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "SFX"
		voice.unit_size = 6.0
		voice.max_distance = 36.0
		voice.max_polyphony = 2
		add_child(voice)
		_world.append(voice)


func _fade_out_current_bed() -> void:
	_bed = ""
	if _music_on != null and _music_on.playing:
		var target := _music_on
		var tween := create_tween()
		tween.tween_property(target, "volume_db", -36.0, 0.5)
		tween.chain().tween_callback(target.stop)


func _flat(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player
