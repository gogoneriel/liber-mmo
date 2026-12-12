class_name VoiceNoteRules
extends RefCounted
## Pure rules for short async voice notes (session-only on the wire).
## Channels: dm and party (grupo) only. Max 15 seconds. The clip is IMA-ADPCM
## (see VoiceCodec), about 8 KB per second, relayed once and never stored.

const MAX_SECONDS := 15.0
const MIN_SECONDS := 0.35
## 15 s of 20 ms frames: 750 x (163 + 1 length byte) + 2 header bytes, plus slack.
const MAX_BLOB_BYTES := 128000
## Kept for older callers; same limit under the old name.
const MAX_PCM_BYTES := MAX_BLOB_BYTES
const CHANNELS := ["dm", "party"]
const MIN_GAP_SEC := 1.5
const KEEP_NOTES := 24
const WAVE_BARS := 16
const WAVE_CHARS := "▁▂▃▄▅▆▇█"


static func can_send(channel: String, duration_sec: float, blob_size: int) -> Dictionary:
	var ch := channel.strip_edges().to_lower()
	if not CHANNELS.has(ch):
		return {"ok": false, "error": "voice_note_channel"}
	if duration_sec < MIN_SECONDS:
		return {"ok": false, "error": "voice_note_short"}
	if duration_sec > MAX_SECONDS + 0.05:
		return {"ok": false, "error": "voice_note_long"}
	if blob_size <= 0 or blob_size > MAX_BLOB_BYTES:
		return {"ok": false, "error": "voice_note_payload"}
	return {"ok": true, "error": "", "channel": ch}


## Server: one note every MIN_GAP_SEC per sender.
static func gap_ok(last_sent: float, now: float) -> bool:
	return now - last_sent >= MIN_GAP_SEC


static func bubble(sender_name: String, channel: String, duration_sec: float, note_id: String) -> Dictionary:
	return {
		"kind": "voice_note",
		"id": note_id.strip_edges(),
		"name": CharacterRosterRules.sanitize_name(sender_name),
		"channel": channel.strip_edges().to_lower(),
		"duration": clampf(duration_sec, MIN_SECONDS, MAX_SECONDS),
	}


## Block-character waveform of a clip, WAVE_BARS wide, for the chat bubble.
static func waveform(samples: PackedFloat32Array) -> String:
	if samples.is_empty():
		return "".lpad(WAVE_BARS, WAVE_CHARS[0])
	var per := maxi(1, samples.size() / WAVE_BARS)
	var peaks: Array[float] = []
	var top := 0.0001
	for b in WAVE_BARS:
		var peak := 0.0
		var from := b * per
		for i in range(from, mini(from + per, samples.size())):
			peak = maxf(peak, absf(samples[i]))
		peaks.append(peak)
		top = maxf(top, peak)
	var out := ""
	for p in peaks:
		var idx := clampi(int(round((p / top) * float(WAVE_CHARS.length() - 1))), 0, WAVE_CHARS.length() - 1)
		out += WAVE_CHARS[idx]
	return out


## Server: keep only the block characters a waveform may contain.
static func clean_wave(raw: String) -> String:
	var out := ""
	for i in mini(raw.length(), WAVE_BARS):
		var ch := raw[i]
		out += ch if WAVE_CHARS.contains(ch) else WAVE_CHARS[0]
	return out
