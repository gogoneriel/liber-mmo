extends RefCounted
## Voice: codec round trip, mic cleanup, jitter buffer, who-hears-whom routing,
## flood limits, voice-note rules, and copy in all five languages.

const LOCALE_KEYS := [
	"voice_call", "voice_need_party", "voice_need_friend", "voice_self_busy", "voice_target_busy",
	"voice_call_declined", "voice_call_ended", "voice_call_timeout", "voice_call_missed",
	"voice_join_party", "voice_leave", "voice_mic_on", "voice_mic_off", "voice_ptt_hint",
	"voice_ch_party", "voice_ch_direct", "voice_ch_nearby", "voice_ch_nation",
	"voice_transmitting", "voice_listening_mic", "voice_muted", "voice_no_mic", "voice_hint",
	"voice_hint_radio", "voice_incoming_title", "voice_incoming_body", "voice_calling",
	"voice_in_call", "voice_answer", "voice_hangup", "voice_mute", "voice_unmute", "voice_deafen",
	"voice_undeafen", "voice_open_on", "voice_open_off", "voice_btn", "voice_note_hold",
	"voice_note_recording", "voice_note_gone", "voice_note_no_target", "voice_note_short",
	"voice_note_long", "voice_note_channel", "voice_note_payload", "voice_note_rate",
	"cfg_voice", "cfg_voice_volume", "cfg_voice_sens", "cfg_voice_input",
]
## Copy that Game or a rule returns as a feedback code must exist too.
const FORMAT_KEYS := ["voice_transmitting", "voice_listening_mic", "voice_incoming_body", "voice_calling", "voice_in_call", "voice_note_recording"]


static func _tone(hz: float, amp: float, n: int, phase_samples: int = 0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = amp * sin(TAU * hz * float(i + phase_samples) / float(VoiceCodec.SAMPLE_HZ))
	return out


static func _snr_db(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var sig := 0.0
	var err := 0.0
	for i in mini(a.size(), b.size()):
		sig += a[i] * a[i]
		err += (a[i] - b[i]) * (a[i] - b[i])
	return 10.0 * log(maxf(sig, 1e-9) / maxf(err, 1e-9)) / log(10.0)


static func _peer(id: int, nation: String, pos: Vector3, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "nation": nation, "pos": pos, "party_id": "", "voice_party": false, "call_peer": 0, "deaf": false, "blocked": false}
	for k in extra.keys():
		d[k] = extra[k]
	return d


static func run() -> Dictionary:
	var failures: Array[String] = []
	_codec(failures)
	_processor(failures)
	_loudness_and_clarity(failures)
	_jitter(failures)
	_routing(failures)
	_limits_and_notes(failures)
	_copy(failures)
	return {"pass": failures.is_empty(), "failures": failures}


static func _codec(failures: Array[String]) -> void:
	var tone := _tone(300.0, 0.4, 3200)
	var st := VoiceCodec.new_state()
	var decoded := PackedFloat32Array()
	var sizes_ok := true
	var frames: Array = []
	for f in range(0, tone.size(), VoiceCodec.FRAME_SAMPLES):
		var enc := VoiceCodec.encode(tone.slice(f, f + VoiceCodec.FRAME_SAMPLES), st)
		if enc.size() != VoiceCodec.FRAME_BYTES:
			sizes_ok = false
		frames.append(enc)
		decoded.append_array(VoiceCodec.decode(enc))
	if not sizes_ok:
		failures.append("a 20 ms frame must be %d bytes" % VoiceCodec.FRAME_BYTES)
	if decoded.size() != tone.size():
		failures.append("decoded length %d != %d" % [decoded.size(), tone.size()])
	elif _snr_db(tone, decoded) < 25.0:
		failures.append("codec SNR %.1f dB is under 25 dB" % _snr_db(tone, decoded))
	var kbps := VoiceCodec.bitrate_bps(VoiceCodec.FRAME_BYTES, VoiceCodec.FRAME_SAMPLES)
	if kbps > 70000:
		failures.append("codec bitrate %d bps should stay under 70 kbps" % kbps)
	# A lost frame must not corrupt the next one: decode frame 5 alone.
	var solo := VoiceCodec.decode(frames[5])
	var ref := tone.slice(5 * VoiceCodec.FRAME_SAMPLES, 6 * VoiceCodec.FRAME_SAMPLES)
	if _snr_db(ref, solo) < 15.0:
		failures.append("a frame decoded without its predecessors lost too much quality")
	if not VoiceCodec.decode(PackedByteArray([1, 2])).is_empty():
		failures.append("a truncated frame must decode to nothing")
	var junk := PackedByteArray()
	junk.resize(VoiceCodec.MAX_FRAME_BYTES + 10)
	if not VoiceCodec.decode(junk).is_empty():
		failures.append("an oversized frame must decode to nothing")
	var clip := _tone(200.0, 0.3, 16000)
	var blob := VoiceCodec.encode_clip(clip)
	var back := VoiceCodec.decode_clip(blob)
	if back.size() < clip.size() or _snr_db(clip, back) < 25.0:
		failures.append("a one second clip must round trip through encode_clip")
	if blob.size() > 9000:
		failures.append("a one second note should be about 8 KB, got %d" % blob.size())
	var bad_clip := blob.slice(0, 40)
	var partial := VoiceCodec.decode_clip(bad_clip)
	if partial.size() > clip.size():
		failures.append("a cut-off clip must not decode to more than was sent")


static func _processor(failures: Array[String]) -> void:
	var p := VoiceMicProcessor.new()
	var silent := PackedFloat32Array()
	silent.resize(320)
	for _i in 20:
		if not p.process(silent).is_empty():
			failures.append("silence must never be transmitted")
			break
	var first := p.process(_tone(300.0, 0.3, 320))
	if first.size() != 2:
		failures.append("the frame that opens the gate must also send one frame of pre-roll")
	var n := 0
	for i in 5:
		n += p.process(_tone(300.0, 0.3, 320, (i + 1) * 320)).size()
	if n != 5:
		failures.append("an open gate sends exactly one frame per input frame")
	var tail := 0
	for _j in 40:
		tail += p.process(silent).size()
	if tail < VoiceMicProcessor.HOLD_FRAMES - 2 or tail > VoiceMicProcessor.HOLD_FRAMES + 2:
		failures.append("the gate should hold about %d frames after speech, held %d" % [VoiceMicProcessor.HOLD_FRAMES, tail])
	# A quiet voice is lifted toward the target level and never clips.
	var q := VoiceMicProcessor.new()
	var last := PackedFloat32Array()
	for k in 80:
		var out := q.process(_tone(400.0, 0.08, 320, k * 320))
		if not out.is_empty():
			last = out[out.size() - 1]
	if last.is_empty() or VoiceMicProcessor.rms(last) < 0.04:
		failures.append("AGC should lift a quiet voice")
	var loud := VoiceMicProcessor.new()
	var peak := 0.0
	for k in 40:
		for fr in loud.process(_tone(400.0, 1.0, 320, k * 320)):
			for s in fr:
				peak = maxf(peak, absf(s))
	if peak > 1.0:
		failures.append("the limiter must keep samples inside +/-1.0 (peak %.2f)" % peak)
	# Steady hum raises the noise floor so it stops opening the gate.
	var hum := VoiceMicProcessor.new()
	var sent := 0
	for k in 200:
		sent += hum.process(_tone(60.0, 0.006, 320, k * 320)).size()
	if sent != 0:
		failures.append("a faint steady hum must not open the gate")
	# Quiet headset speech (0.015 amp) must still open the tuned gate at default sensitivity.
	var quiet_gate := VoiceMicProcessor.new()
	var quiet_frames := quiet_gate.process(_tone(350.0, 0.015, 320))
	if quiet_frames.is_empty():
		failures.append("a quiet voice (0.015 amp) should open the tuned gate at default sensitivity")
	# Holding PTT / Radio bypasses the noise gate so soft speech is never dropped.
	var ptt := VoiceMicProcessor.new()
	var ptt_frames := ptt.process(_tone(300.0, 0.003, 320), true)
	if ptt_frames.is_empty():
		failures.append("PTT bypass_gate=true must always transmit frames without gate drop")
	# voice_open_mic setting defaults to true and sanitizes cleanly.
	var s_def := SettingsStore.defaults()
	if not bool(s_def.get("voice_open_mic", false)):
		failures.append("SettingsStore voice_open_mic must default to true")
	if bool(SettingsStore.sanitize({"voice_open_mic": false}).get("voice_open_mic", true)):
		failures.append("SettingsStore.sanitize must preserve voice_open_mic=false")
	var ds := VoiceMicProcessor.Downsampler.new(48000.0, 16000.0)
	var block := PackedVector2Array()
	block.resize(4800)
	var got := ds.push(block)
	if absi(got.size() - 1600) > 8:
		failures.append("48 kHz to 16 kHz must give a third of the samples, got %d" % got.size())
	var ds441 := VoiceMicProcessor.Downsampler.new(44100.0, 16000.0)
	block.resize(44100)
	if absi(ds441.push(block).size() - 16000) > 8:
		failures.append("44.1 kHz to 16 kHz must give about 16000 samples per second")


static func _sine48(hz: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var v := sin(TAU * hz * float(i) / 48000.0)
		out[i] = Vector2(v, v)
	return out


static func _loudness_and_clarity(failures: Array[String]) -> void:
	# A quiet voice is brought up to the louder target level.
	var q := VoiceMicProcessor.new()
	var last := PackedFloat32Array()
	for k in 120:
		var out := q.process(_tone(400.0, 0.08, 320, k * 320))
		if not out.is_empty():
			last = out[out.size() - 1]
	if last.is_empty() or VoiceMicProcessor.rms(last) < 0.15:
		failures.append("AGC should bring a quiet voice to about %.2f RMS" % VoiceMicProcessor.TARGET_RMS)
	# The resampler keeps the voice band and removes what 16 kHz cannot carry.
	var keep := VoiceMicProcessor.Downsampler.new(48000.0, 16000.0).push(_sine48(3000.0, 9600))
	var cut := VoiceMicProcessor.Downsampler.new(48000.0, 16000.0).push(_sine48(10000.0, 9600))
	var keep_rms := VoiceMicProcessor.rms(keep.slice(100))
	var cut_rms := VoiceMicProcessor.rms(cut.slice(100))
	if keep_rms < 0.65:
		failures.append("a 3 kHz tone must survive the resampler (rms %.2f)" % keep_rms)
	if cut_rms > 0.08:
		failures.append("a 10 kHz tone must not fold back into the voice band (rms %.2f)" % cut_rms)
	# The presence lift is about +3 dB at 3 kHz and leaves 300 Hz alone.
	var c := VoiceMicProcessor.presence_coeffs(16000.0, 3000.0, 3.0, 0.8)
	var proc := VoiceMicProcessor.new()
	var hi := VoiceMicProcessor.rms(proc.condition(_tone(3000.0, 0.3, 1600)).slice(400)) / (0.3 * 0.7071)
	var proc2 := VoiceMicProcessor.new()
	var lo := VoiceMicProcessor.rms(proc2.condition(_tone(300.0, 0.3, 1600)).slice(400)) / (0.3 * 0.7071)
	if hi < 1.25 or hi > 1.55 or lo < 0.9 or lo > 1.1 or c.size() != 5:
		failures.append("presence EQ should be about +3 dB at 3 kHz and flat at 300 Hz (hi %.2f lo %.2f)" % [hi, lo])
	# Playback keeps unity on the slider at about +4 dB and never above the cap.
	if absf(VoiceCallRules.playback_db(1.0) - 4.08) > 0.2:
		failures.append("voice playback makeup should be about +4 dB at slider 1.0")
	if VoiceCallRules.playback_db(99.0) > linear_to_db(VoiceCallRules.MAX_PLAYBACK_GAIN) + 0.01:
		failures.append("voice playback gain is capped")
	# The Music slider is the base level; relic, dip and voice only subtract.
	if AudioCues.music_bus_db(0.0, false, false) > -79.0:
		failures.append("music slider at zero is silent")
	if AudioCues.music_bus_db(0.3, false, false) >= AudioCues.music_bus_db(0.7, false, false) - 3.0:
		failures.append("the music slider must change the bus level")
	var base := AudioCues.music_bus_db(0.5, false, false)
	if absf(AudioCues.music_bus_db(0.5, true, false) - (base - 8.0)) > 0.01 \
			or absf(AudioCues.music_bus_db(0.5, false, true) - (base - 12.0)) > 0.01 \
			or absf(AudioCues.music_bus_db(0.5, false, false, 1.0) - (base - AudioCues.VOICE_DUCK_MUSIC_DB)) > 0.01:
		failures.append("relic, dip and voice ducking subtract from the slider level")
	if AudioCues.sfx_bus_db(0.6, 1.0) >= AudioCues.sfx_bus_db(0.6, 0.0):
		failures.append("voice ducking lowers effects too")


static func _jitter(failures: Array[String]) -> void:
	var frame := _tone(250.0, 0.3, 320)
	var jb := VoiceJitterBuffer.new()
	if not jb.pop().is_empty():
		failures.append("an empty jitter buffer pops nothing")
	jb.push(10, frame)
	if not jb.pop().is_empty():
		failures.append("the buffer waits for its depth before playing")
	jb.push(11, frame)
	if jb.pop().size() != 320:
		failures.append("after the depth is reached frames flow")
	# Out of order arrives in order.
	var ord := VoiceJitterBuffer.new()
	var a := _tone(100.0, 0.2, 320)
	var b := _tone(200.0, 0.2, 320)
	var c := _tone(300.0, 0.2, 320)
	ord.push(2, b)
	ord.push(1, a)
	ord.push(3, c)
	var o1 := ord.pop()
	var o2 := ord.pop()
	if o1.is_empty() or o2.is_empty() or absf(o1[10] - a[10]) > 0.0001 or absf(o2[10] - b[10]) > 0.0001:
		failures.append("frames must come out in sequence order")
	# A lost frame is concealed, not skipped, and the next real frame still plays.
	var loss := VoiceJitterBuffer.new()
	loss.push(1, a)
	loss.push(2, b)
	loss.push(4, c)
	loss.pop()
	loss.pop()
	var hidden := loss.pop()
	if hidden.is_empty() or VoiceMicProcessor.rms(hidden) >= VoiceMicProcessor.rms(b):
		failures.append("a lost frame is replaced by a quieter copy of the last one")
	var after := loss.pop()
	if after.is_empty() or absf(after[10] - c[10]) > 0.0001:
		failures.append("the frame after a loss must play as sent")
	if loss.lost_frames != 1 or loss.depth <= VoiceJitterBuffer.MIN_DEPTH:
		failures.append("a loss must be counted and grow the delay")
	# Late frames are dropped.
	var late := VoiceJitterBuffer.new()
	late.push(5, a)
	late.push(6, b)
	late.pop()
	late.pop()
	late.push(5, a)
	if late.late_frames != 1:
		failures.append("a frame older than the play point is late")
	# Sequence wrap.
	var wrap := VoiceJitterBuffer.new()
	wrap.push(65535, a)
	wrap.push(0, b)
	var w1 := wrap.pop()
	var w2 := wrap.pop()
	if w1.is_empty() or w2.is_empty() or absf(w2[10] - b[10]) > 0.0001:
		failures.append("sequence numbers wrap at 65536")
	# Bounded memory.
	var flood := VoiceJitterBuffer.new()
	for i in 100:
		flood.push(i, a)
	if flood.queued() > VoiceJitterBuffer.MAX_QUEUE:
		failures.append("the jitter buffer must stay under %d frames" % VoiceJitterBuffer.MAX_QUEUE)
	# A silent talker ends the spurt and the next one starts clean.
	var spurt := VoiceJitterBuffer.new()
	spurt.push(1, a)
	spurt.push(2, a)
	spurt.pop()
	spurt.pop()
	if not spurt.pop().is_empty() or spurt.playing:
		failures.append("an empty buffer ends the talkspurt")
	spurt.push(900, b)
	spurt.push(901, b)
	if spurt.pop().is_empty():
		failures.append("a new talkspurt must resync to its own sequence")


static func _routing(failures: Array[String]) -> void:
	var near := Vector3(0, 0, 0)
	var close := Vector3(10, 0, 0)
	var far := Vector3(60, 0, 0)
	var me := _peer(2, "aethor", near, {"voice_party": true, "party_id": "p1"})
	var mate := _peer(3, "drakhar", far, {"voice_party": true, "party_id": "p1"})
	var other_party := _peer(4, "aethor", near, {"voice_party": true, "party_id": "p2"})
	var not_in_voice := _peer(5, "aethor", near, {"party_id": "p1"})
	var all := [me, mate, other_party, not_in_voice]
	var heard := VoiceCallRules.recipients(VoiceCallRules.KIND_PARTY, me, all, false)
	if heard != [3]:
		failures.append("party voice reaches only joined members of the same party, got %s" % str(heard))
	var deaf := _peer(3, "drakhar", far, {"voice_party": true, "party_id": "p1", "deaf": true})
	if not VoiceCallRules.recipients(VoiceCallRules.KIND_PARTY, me, [me, deaf], false).is_empty():
		failures.append("a deafened player hears nothing")
	var blocked := _peer(3, "drakhar", far, {"voice_party": true, "party_id": "p1", "blocked": true})
	if not VoiceCallRules.recipients(VoiceCallRules.KIND_PARTY, me, [me, blocked], false).is_empty():
		failures.append("a blocked pair hears nothing")
	var caller := _peer(2, "aethor", near, {"call_peer": 3})
	var callee := _peer(3, "uni", far, {"call_peer": 2})
	var stranger := _peer(4, "uni", near, {"call_peer": 0})
	var heard_direct := VoiceCallRules.recipients(VoiceCallRules.KIND_DIRECT, caller, [caller, callee, stranger], false)
	if heard_direct != [3]:
		failures.append("a 1:1 call reaches only the other end")
	var one_sided := _peer(3, "uni", far, {"call_peer": 9})
	if not VoiceCallRules.recipients(VoiceCallRules.KIND_DIRECT, caller, [caller, one_sided], false).is_empty():
		failures.append("a call must be mutual")
	var talker := _peer(2, "aethor", near)
	var neighbour := _peer(3, "drakhar", close)
	var distant := _peer(4, "aethor", far)
	var heard_near := VoiceCallRules.recipients(VoiceCallRules.KIND_PROXIMITY, talker, [talker, neighbour, distant], false)
	if heard_near != [3]:
		failures.append("proximity voice reaches only people within %.0f m in peacetime, got %s" % [VoiceCallRules.PROX_RADIUS, str(heard_near)])
	var heard_war := VoiceCallRules.recipients(VoiceCallRules.KIND_PROXIMITY, talker, [talker, neighbour, _peer(5, "aethor", close)], true)
	if heard_war != [5]:
		failures.append("in War, proximity voice stays inside the nation")
	# Unified server: proximity is strictly the same zone; party and direct stay global.
	var z_talk := _peer(2, "aethor", near, {"zone": "hunt_meadow"})
	var z_same := _peer(3, "drakhar", close, {"zone": "hunt_meadow"})
	var z_other := _peer(4, "aethor", close, {"zone": "castle"})
	if VoiceCallRules.recipients(VoiceCallRules.KIND_PROXIMITY, z_talk, [z_talk, z_same, z_other], false) != [3]:
		failures.append("proximity voice must never cross zones")
	var w_talk := _peer(2, "aethor", near, {"zone": "war"})
	var w_enemy := _peer(3, "drakhar", close, {"zone": "war"})
	var w_ally := _peer(5, "aethor", close, {"zone": "war"})
	if VoiceCallRules.recipients(VoiceCallRules.KIND_PROXIMITY, w_talk, [w_talk, w_enemy, w_ally], false) != [5]:
		failures.append("in the War zone proximity voice stays inside the nation")
	var p_a := _peer(2, "aethor", near, {"zone": "castle", "voice_party": true, "party_id": "p1"})
	var p_b := _peer(3, "aethor", far, {"zone": "hunt_abyss", "voice_party": true, "party_id": "p1"})
	if VoiceCallRules.recipients(VoiceCallRules.KIND_PARTY, p_a, [p_a, p_b], false) != [3]:
		failures.append("party voice is global across zones")
	var d_a := _peer(2, "aethor", near, {"zone": "castle", "call_peer": 3})
	var d_b := _peer(3, "drakhar", far, {"zone": "tower", "call_peer": 2})
	if VoiceCallRules.recipients(VoiceCallRules.KIND_DIRECT, d_a, [d_a, d_b], false) != [3]:
		failures.append("direct calls are global across zones")
	var radio := VoiceCallRules.recipients(VoiceCallRules.KIND_NATION, talker, [talker, neighbour, distant], true)
	if radio != [4]:
		failures.append("the nation radio reaches the whole nation anywhere, got %s" % str(radio))
	if not VoiceCallRules.recipients(VoiceCallRules.KIND_NATION, talker, [talker, distant], false).is_empty():
		failures.append("the nation radio is silent outside War")
	if VoiceCallRules.pick_kind(true, true, true, true) != VoiceCallRules.KIND_NATION:
		failures.append("the radio key wins in War")
	if VoiceCallRules.pick_kind(true, false, false, false) != VoiceCallRules.KIND_PROXIMITY:
		failures.append("the radio key does nothing outside War")
	if VoiceCallRules.pick_kind(false, true, true, true) != VoiceCallRules.KIND_DIRECT:
		failures.append("a call beats party voice")
	if VoiceCallRules.pick_kind(false, false, false, true) != VoiceCallRules.KIND_PARTY:
		failures.append("party voice beats nearby")
	if VoiceCallRules.proximity_gain(0.0) != 1.0 or VoiceCallRules.proximity_gain(VoiceCallRules.PROX_RADIUS) != 0.0:
		failures.append("proximity gain must run from 1 to 0")
	if not (VoiceCallRules.proximity_gain(15.0) > 0.0 and VoiceCallRules.proximity_gain(15.0) < 1.0):
		failures.append("proximity gain falls off between the near and far radius")
	if bool(VoiceCallRules.can_ring(true, false, true, true, false).get("ok", true)) or str(VoiceCallRules.can_ring(true, false, true, true, false).get("error", "")) != "voice_self_busy":
		failures.append("a caller already in a call is voice_self_busy")
	if str(VoiceCallRules.can_ring(true, false, true, false, true).get("error", "")) != "voice_target_busy":
		failures.append("a busy target is voice_target_busy")
	if str(VoiceCallRules.can_ring(false, false, true, false, false).get("error", "")) != "voice_need_friend":
		failures.append("strangers cannot ring")
	if str(VoiceCallRules.can_ring(true, true, true, false, false).get("error", "")) != "friend_blocked":
		failures.append("a blocked friend cannot ring")
	if not bool(VoiceCallRules.can_ring(true, false, true, false, false).get("ok", false)):
		failures.append("an online mutual friend can ring")
	if VoiceCallRules.room_id_for_direct("b", "a") != VoiceCallRules.room_id_for_direct("a", "b"):
		failures.append("direct room ids are order independent")


static func _limits_and_notes(failures: Array[String]) -> void:
	var lim := VoiceCallRules.RateLimiter.new(VoiceCallRules.FRAME_BURST, VoiceCallRules.FRAME_RATE)
	var passed := 0
	for _i in 500:
		if lim.allow(7, 10.0):
			passed += 1
	if passed != int(VoiceCallRules.FRAME_BURST):
		failures.append("a flood in one instant passes only the burst, passed %d" % passed)
	var steady := 0
	for i in 100:
		if lim.allow(7, 11.0 + float(i) * 0.02):
			steady += 1
	if steady < 95:
		failures.append("normal 50 fps speech must not be limited, passed %d/100" % steady)
	if not lim.allow(8, 10.0):
		failures.append("each sender has their own bucket")
	if not bool(VoiceNoteRules.can_send("dm", 2.0, 5000).get("ok", false)):
		failures.append("a 2 second dm note is fine")
	if str(VoiceNoteRules.can_send("all", 2.0, 5000).get("error", "")) != "voice_note_channel":
		failures.append("notes are dm and party only")
	if str(VoiceNoteRules.can_send("dm", 0.1, 5000).get("error", "")) != "voice_note_short":
		failures.append("a 0.1 s note is too short")
	if str(VoiceNoteRules.can_send("dm", 20.0, 5000).get("error", "")) != "voice_note_long":
		failures.append("a 20 s note is too long")
	if str(VoiceNoteRules.can_send("party", 5.0, VoiceNoteRules.MAX_BLOB_BYTES + 1).get("error", "")) != "voice_note_payload":
		failures.append("an oversized blob is voice_note_payload")
	var full := VoiceCodec.encode_clip(_tone(180.0, 0.3, 16000 * 15))
	if full.size() > VoiceNoteRules.MAX_BLOB_BYTES:
		failures.append("a 15 s note (%d bytes) must fit MAX_BLOB_BYTES" % full.size())
	if VoiceNoteRules.gap_ok(10.0, 10.5) or not VoiceNoteRules.gap_ok(10.0, 12.0):
		failures.append("notes are spaced by MIN_GAP_SEC")
	var wave := VoiceNoteRules.waveform(_tone(200.0, 0.5, 16000))
	if wave.length() != VoiceNoteRules.WAVE_BARS:
		failures.append("a waveform is %d bars wide" % VoiceNoteRules.WAVE_BARS)
	if VoiceNoteRules.clean_wave("abc<script>").length() != 11 or VoiceNoteRules.clean_wave("x").contains("x"):
		failures.append("a waveform from the wire only holds block characters")
	if VoiceNoteRules.clean_wave("".lpad(60, "▇")).length() != VoiceNoteRules.WAVE_BARS:
		failures.append("a waveform from the wire is capped")


static func _copy(failures: Array[String]) -> void:
	for code in Locale.CODES:
		for key in LOCALE_KEYS:
			if Locale.line(code, key).is_empty():
				failures.append("%s is missing %s" % [code, key])
		for key in FORMAT_KEYS:
			var text := Locale.line(code, key)
			if not text.is_empty() and not text.contains("%"):
				failures.append("%s %s must hold a placeholder" % [code, key])
