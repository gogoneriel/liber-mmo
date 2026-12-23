class_name VoiceHudUI
extends Control
## Compact voice card on the HUD: what the mic is doing (transmitting, which
## channel, a live level meter), who is speaking, the 1:1 call state and the
## mute / deafen / open-mic / hang-up controls. Presentation only; Game owns
## the state and the RPCs.

const CARD_W := 232.0
const LIVE := Color(0.36, 0.9, 0.5, 1.0)
const WARN := Color(0.95, 0.55, 0.35, 1.0)
const BG := Color(0.055, 0.064, 0.10, 0.9)

var _panel: PanelContainer
var _status: Label
var _meter: ProgressBar
var _speakers: VBoxContainer
var _call_label: Label
var _btn_mute: Button
var _btn_deaf: Button
var _btn_open: Button
var _btn_hang: Button
var _dirty := true
var _speaker_sig := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	Game.voice_call_changed.connect(_mark)
	Game.voice_speaking_changed.connect(func(_p: int, _on: bool) -> void: _mark())
	Game.voice_peer.state_changed.connect(_mark)
	Game.settings_changed.connect(_mark)
	Game.social_changed.connect(_mark)
	resized.connect(_layout)
	call_deferred("_layout")


func _exit_tree() -> void:
	if Game.voice_call_changed.is_connected(_mark):
		Game.voice_call_changed.disconnect(_mark)
	if Game.voice_peer != null and Game.voice_peer.state_changed.is_connected(_mark):
		Game.voice_peer.state_changed.disconnect(_mark)
	if Game.settings_changed.is_connected(_mark):
		Game.settings_changed.disconnect(_mark)
	if Game.social_changed.is_connected(_mark):
		Game.social_changed.disconnect(_mark)


func _mark() -> void:
	_dirty = true


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.custom_minimum_size = Vector2(CARD_W, 0)
	_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(BG, Color(0.92, 0.78, 0.42, 0.45), 10, 1, 10, 8))
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_panel.add_child(box)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 12)
	_status.custom_minimum_size = Vector2(CARD_W - 22.0, 0.0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	_meter = ProgressBar.new()
	_meter.min_value = 0.0
	_meter.max_value = 1.0
	_meter.show_percentage = false
	_meter.custom_minimum_size = Vector2(0, 6)
	box.add_child(_meter)

	_call_label = Label.new()
	_call_label.add_theme_font_size_override("font_size", 12)
	_call_label.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT)
	_call_label.custom_minimum_size = Vector2(CARD_W - 22.0, 0.0)
	_call_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_call_label)

	_speakers = VBoxContainer.new()
	_speakers.add_theme_constant_override("separation", 1)
	box.add_child(_speakers)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_btn_mute = _small(func() -> void: Game.voice_toggle_mute())
	_btn_deaf = _small(func() -> void: Game.voice_toggle_deafen())
	_btn_open = _small(func() -> void: Game.toggle_voice_open_mic())
	_btn_hang = _small(func() -> void:
		if Game.voice_call_state != "":
			Game.voice_hangup()
		elif Game.voice_peer != null and Game.voice_peer.party_voice:
			Game.leave_voice()
		elif not Game.my_party.is_empty():
			Game.join_party_voice()
	)
	row.add_child(_btn_mute)
	row.add_child(_btn_deaf)
	row.add_child(_btn_open)
	row.add_child(_btn_hang)
	box.add_child(row)


func _small(on_press: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = false
	b.add_theme_font_size_override("font_size", 10)
	b.custom_minimum_size = Vector2(52, 22)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuTheme.apply_button(b)
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		on_press.call()
	)
	return b


func _process(_delta: float) -> void:
	var vp := Game.voice_peer
	if vp == null:
		return
	var rec := vp.recording_note
	_meter.value = clampf(vp.mic_level * 6.0, 0.0, 1.0) if (vp.transmitting or rec or vp.is_wanting_to_talk()) else 0.0
	var sig := ",".join(PackedStringArray(vp.speaking_peers().map(func(p: int) -> String: return str(p))))
	if sig != _speaker_sig:
		_speaker_sig = sig
		_dirty = true
	if rec:
		_dirty = true
	if _dirty:
		_dirty = false
		_refresh()


func _refresh() -> void:
	var lang := Game.lang
	var vp := Game.voice_peer
	var in_war := Game.voice_in_war()
	var kind := VoiceCallRules.pick_kind(vp.radio_held, in_war, Game.voice_call_peer != 0, vp.party_voice)
	var channel := Locale.line(lang, VoiceCallRules.kind_label_key(kind))
	var in_voice := vp.party_voice or Game.voice_call_state != ""
	var wants := vp.is_wanting_to_talk()
	var color := MenuTheme.TEXT_MUTED
	var text := ""
	if vp.recording_note:
		text = Locale.line(lang, "voice_note_recording") % vp.note_seconds()
		color = WARN
	elif vp.muted:
		text = Locale.line(lang, "voice_muted")
		color = WARN
	elif wants and not vp.mic_ok:
		text = Locale.line(lang, "voice_no_mic")
		color = WARN
	elif vp.transmitting:
		text = Locale.line(lang, "voice_transmitting") % channel
		color = LIVE
	elif wants:
		text = Locale.line(lang, "voice_listening_mic") % channel
		color = MenuTheme.GOLD_BRIGHT
	else:
		text = Locale.line(lang, "voice_hint_radio") if in_war else Locale.line(lang, "voice_hint")
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_meter.modulate = LIVE if vp.transmitting else WARN

	match Game.voice_call_state:
		"out":
			_call_label.text = Locale.line(lang, "voice_calling") % Game.voice_call_name
		"in":
			_call_label.text = Locale.line(lang, "voice_incoming_body") % Game.voice_call_name
		"active":
			_call_label.text = Locale.line(lang, "voice_in_call") % Game.voice_call_name
		_:
			if vp.party_voice and not Game.my_party.is_empty():
				var members_n := (Game.my_party.get("members", []) as Array).size()
				_call_label.text = "%s (%d/%d)" % [Locale.line(lang, "voice_ch_party"), members_n, PartyRules.MAX_MEMBERS]
			else:
				_call_label.text = ""
	_call_label.visible = not _call_label.text.is_empty()

	for c in _speakers.get_children():
		_speakers.remove_child(c)
		c.queue_free()
	for pid in vp.speaking_peers():
		var info: Dictionary = Game.players.get(pid, {})
		var lbl := Label.new()
		lbl.text = "▸ %s" % str(info.get("name", "?"))
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Game.nation_color(str(info.get("faction", "aethor"))))
		_speakers.add_child(lbl)
	_speakers.visible = _speakers.get_child_count() > 0

	_btn_mute.text = Locale.line(lang, "voice_unmute") if vp.muted else Locale.line(lang, "voice_mute")
	_btn_deaf.text = Locale.line(lang, "voice_undeafen") if vp.deafened else Locale.line(lang, "voice_deafen")
	_btn_open.text = Locale.line(lang, "voice_open_on") if vp.open_mic else Locale.line(lang, "voice_open_off")
	if Game.voice_call_state != "":
		_btn_hang.visible = true
		_btn_hang.text = Locale.line(lang, "voice_hangup")
	elif vp.party_voice:
		_btn_hang.visible = true
		_btn_hang.text = Locale.line(lang, "voice_leave")
	elif not Game.my_party.is_empty():
		_btn_hang.visible = true
		_btn_hang.text = Locale.line(lang, "voice_ch_party")
	else:
		_btn_hang.visible = false
	# Hide the whole card in the solo preview and when the hint is switched off
	# and nothing voice-related is going on.
	var show_hints := bool(Game.settings.get("hud_hints", true))
	visible = (in_voice or vp.transmitting or vp.muted or vp.deafened or vp.open_mic or vp.recording_note or show_hints or not vp.speaking_peers().is_empty())
	call_deferred("_layout")


func _layout() -> void:
	if _panel == null:
		return
	var view := get_viewport_rect().size
	_panel.size = Vector2(CARD_W, 0.0)
	var sz := _panel.get_combined_minimum_size()
	var w := maxf(CARD_W, sz.x)
	var h := clampf(sz.y, 48.0, minf(260.0, view.y * 0.42))
	_panel.size = Vector2(w, h)
	_panel.position = Vector2(14.0, maxf(12.0, view.y * 0.48 - h * 0.5))
