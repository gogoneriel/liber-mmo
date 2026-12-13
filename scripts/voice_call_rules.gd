class_name VoiceCallRules
extends RefCounted
## Pure rules for live voice: party, 1:1 friend calls, nearby (proximity) and
## the War nation radio. Audio rides the existing ENet connection, relayed by
## the server on its own transfer channel. No scene tree, no disk, no network.

const PTT_KEY := KEY_V
const RADIO_KEY := KEY_Z
const MAX_PARTY := 6
const CALL_KIND_PARTY := "party"
const CALL_KIND_DIRECT := "direct"

## Frame kinds on the wire.
const KIND_PARTY := 0
const KIND_DIRECT := 1
const KIND_PROXIMITY := 2
const KIND_NATION := 3

## How far a player is heard in the field. Full volume inside the near radius.
const PROX_RADIUS := 25.0
const PROX_NEAR := 6.0
const RING_SECONDS := 30.0
const MAX_FRAME_BYTES := 200
## Token bucket: 50 frames per second is normal; allow a short burst above it.
const FRAME_BURST := 80.0
const FRAME_RATE := 60.0
## A map change keeps the 1:1 call up this long. Hangup, block, decline,
## ring timeout, or this hold running out with no return ends it.
const HOLD_SECONDS := 20
const TOMB_SECONDS := 30
## Playback ids for a partner who is on another server. ENet peers stay small.
const REMOTE_SPEAKER_BASE := 100000
const BUS_KEEP_FRAMES := 6


static func can_join_party_voice(in_party: bool) -> Dictionary:
	if not in_party:
		return {"ok": false, "error": "voice_need_party"}
	return {"ok": true, "error": ""}


static func can_direct_call(are_friends: bool, both_online: bool, blocked: bool) -> Dictionary:
	if blocked:
		return {"ok": false, "error": "friend_blocked"}
	if not are_friends:
		return {"ok": false, "error": "voice_need_friend"}
	if not both_online:
		return {"ok": false, "error": "friend_offline"}
	return {"ok": true, "error": ""}


## Server: can this caller ring this target right now?
static func can_ring(are_friends: bool, blocked: bool, target_online: bool, caller_busy: bool, target_busy: bool) -> Dictionary:
	var base := can_direct_call(are_friends, target_online, blocked)
	if not bool(base.get("ok", false)):
		return base
	if caller_busy:
		return {"ok": false, "error": "voice_self_busy"}
	if target_busy:
		return {"ok": false, "error": "voice_target_busy"}
	return {"ok": true, "error": ""}


static func same_party_call_enabled(my_party: Dictionary, their_key: String) -> bool:
	if my_party.is_empty() or their_key.strip_edges().is_empty():
		return false
	var members: Variant = my_party.get("members", [])
	if typeof(members) != TYPE_ARRAY:
		return false
	for row in members:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		if str((row as Dictionary).get("key", "")) == their_key:
			return true
	return false


static func room_id_for_party(party_id: String) -> String:
	var pid := party_id.strip_edges()
	if pid.is_empty():
		return ""
	return "party:%s" % pid


## Stable playback id for someone who is not an ENet peer on this server.
static func remote_speaker_id(social_key: String) -> int:
	var key := social_key.strip_edges()
	if key.is_empty():
		return 0
	return REMOTE_SPEAKER_BASE + absi(key.hash()) % 800000


## Port of a partner who is online on a different server. 0 when this server
## already has them, or their presence row is missing or older than `ttl_sec`.
static func relay_port(presence: Dictionary, local_port: int, now_sec: int, ttl_sec: int) -> int:
	if presence.is_empty():
		return 0
	if now_sec - int(presence.get("seen_at", 0)) > ttl_sec:
		return 0
	var port := int(presence.get("port", 0))
	if port <= 0 or port == local_port:
		return 0
	return port


static func make_call(key_a: String, name_a: String, key_b: String, name_b: String) -> Dictionary:
	var a := key_a.strip_edges()
	var b := key_b.strip_edges()
	var na := name_a.substr(0, 16)
	var nb := name_b.substr(0, 16)
	if b < a:
		var swap_key := a
		a = b
		b = swap_key
		var swap_name := na
		na = nb
		nb = swap_name
	return {
		"a": a,
		"b": b,
		"a_name": na,
		"b_name": nb,
		"hold_key": "",
		"hold_until": 0,
		"dead": false,
		"tomb_until": 0,
		"rev": 1,
	}


static func partner_of(entry: Dictionary, key: String) -> String:
	var want := key.strip_edges()
	var a := str(entry.get("a", ""))
	var b := str(entry.get("b", ""))
	if want == a:
		return b
	if want == b:
		return a
	return ""


static func name_of(entry: Dictionary, key: String) -> String:
	var want := key.strip_edges()
	if want == str(entry.get("a", "")):
		return str(entry.get("a_name", ""))
	if want == str(entry.get("b", "")):
		return str(entry.get("b_name", ""))
	return ""


static func find_call(calls: Dictionary, key: String) -> Dictionary:
	var want := key.strip_edges()
	if want.is_empty():
		return {}
	for room in calls.keys():
		var entry: Variant = calls[room]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		if str(row.get("a", "")) == want or str(row.get("b", "")) == want:
			return {"room": str(room), "entry": row}
	return {}


## True while the pair is in a call. A hold keeps it up until `hold_until`.
static func call_open(entry: Dictionary, now_sec: int) -> bool:
	if bool(entry.get("dead", false)):
		return false
	if str(entry.get("a", "")).is_empty() or str(entry.get("b", "")).is_empty():
		return false
	var hold_key := str(entry.get("hold_key", ""))
	if hold_key.is_empty():
		return true
	return int(entry.get("hold_until", 0)) > now_sec


static func begin_hold(entry: Dictionary, leaver_key: String, now_sec: int) -> Dictionary:
	var copy := entry.duplicate(true)
	copy["hold_key"] = leaver_key.strip_edges()
	copy["hold_until"] = now_sec + HOLD_SECONDS
	copy["dead"] = false
	copy["rev"] = int(entry.get("rev", 0)) + 1
	return copy


static func clear_hold(entry: Dictionary) -> Dictionary:
	var copy := entry.duplicate(true)
	copy["hold_key"] = ""
	copy["hold_until"] = 0
	copy["rev"] = int(entry.get("rev", 0)) + 1
	return copy


## Keep a replacement ahead of a tombstone so a new call is not merged away.
static func with_rev(entry: Dictionary, floor_rev: int) -> Dictionary:
	var copy := entry.duplicate(true)
	copy["rev"] = maxi(int(entry.get("rev", 1)), floor_rev)
	return copy


static func kill_entry(entry: Dictionary, now_sec: int) -> Dictionary:
	var copy := entry.duplicate(true)
	copy["dead"] = true
	copy["tomb_until"] = now_sec + TOMB_SECONDS
	copy["rev"] = int(entry.get("rev", 0)) + 1
	return copy


static func make_ring(from_key: String, from_name: String, to_name: String, now_ms: int) -> Dictionary:
	return {
		"from": from_key.strip_edges(),
		"from_name": from_name.substr(0, 16),
		"to_name": to_name.substr(0, 16),
		"until": now_ms + int(RING_SECONDS * 1000.0),
		"dead": false,
		"tomb_until": 0,
		"rev": 1,
	}


static func ring_open(ring: Dictionary, now_ms: int) -> bool:
	if bool(ring.get("dead", false)):
		return false
	if str(ring.get("from", "")).is_empty():
		return false
	return int(ring.get("until", 0)) > now_ms


static func key_busy(calls: Dictionary, rings: Dictionary, key: String, now_sec: int, now_ms: int) -> bool:
	var want := key.strip_edges()
	if want.is_empty():
		return false
	var found := find_call(calls, want)
	if not found.is_empty() and call_open(found["entry"], now_sec):
		return true
	for callee in rings.keys():
		var ring: Variant = rings[callee]
		if typeof(ring) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = ring
		if not ring_open(row, now_ms):
			continue
		if str(callee) == want or str(row.get("from", "")) == want:
			return true
	return false


## Merge two processes' books. The higher rev wins. A dead row wins a tie
## so a hangup is not undone by a stale hold. Tombstones drop once they expire.
static func merge_books(disk: Dictionary, local: Dictionary, now_sec: int) -> Dictionary:
	return {
		"calls": _merge_rows(disk.get("calls", {}), local.get("calls", {}), now_sec),
		"rings": _merge_rows(disk.get("rings", {}), local.get("rings", {}), now_sec),
	}


static func _merge_rows(disk_rows: Variant, local_rows: Variant, now_sec: int) -> Dictionary:
	var disk: Dictionary = disk_rows if typeof(disk_rows) == TYPE_DICTIONARY else {}
	var local: Dictionary = local_rows if typeof(local_rows) == TYPE_DICTIONARY else {}
	var out := {}
	var seen := {}
	for key in disk.keys():
		seen[str(key)] = true
	for key in local.keys():
		seen[str(key)] = true
	for key in seen.keys():
		var from_disk: Dictionary = disk.get(key, {}) if typeof(disk.get(key, {})) == TYPE_DICTIONARY else {}
		var from_local: Dictionary = local.get(key, {}) if typeof(local.get(key, {})) == TYPE_DICTIONARY else {}
		var chosen := _prefer_row(from_disk, from_local)
		if chosen.is_empty():
			continue
		if bool(chosen.get("dead", false)) and int(chosen.get("tomb_until", 0)) <= now_sec:
			continue
		out[str(key)] = chosen
	return out


static func _prefer_row(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	var ra := int(a.get("rev", 0))
	var rb := int(b.get("rev", 0))
	if ra != rb:
		return a if ra > rb else b
	if bool(a.get("dead", false)) != bool(b.get("dead", false)):
		return a if bool(a.get("dead", false)) else b
	return a


static func empty_book() -> Dictionary:
	return {"calls": {}, "rings": {}}


static func sanitize_book(raw: Variant) -> Dictionary:
	var calls := {}
	var rings := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return {"calls": calls, "rings": rings}
	var src: Dictionary = raw
	var raw_calls: Variant = src.get("calls", {})
	if typeof(raw_calls) == TYPE_DICTIONARY:
		for raw_room in (raw_calls as Dictionary).keys():
			var entry: Variant = (raw_calls as Dictionary)[raw_room]
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = entry
			var made := make_call(str(row.get("a", "")), str(row.get("a_name", "")), str(row.get("b", "")), str(row.get("b_name", "")))
			if str(made.get("a", "")).is_empty():
				continue
			made["hold_key"] = str(row.get("hold_key", ""))
			made["hold_until"] = int(row.get("hold_until", 0))
			made["dead"] = bool(row.get("dead", false))
			made["tomb_until"] = int(row.get("tomb_until", 0))
			made["rev"] = maxi(1, int(row.get("rev", 1)))
			var room := room_id_for_direct(str(made.get("a", "")), str(made.get("b", "")))
			if room.is_empty():
				continue
			calls[room] = made
	var raw_rings: Variant = src.get("rings", {})
	if typeof(raw_rings) == TYPE_DICTIONARY:
		for callee in (raw_rings as Dictionary).keys():
			var ring: Variant = (raw_rings as Dictionary)[callee]
			if typeof(ring) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = ring
			var from_key := str(row.get("from", "")).strip_edges()
			var to_key := str(callee).strip_edges()
			if from_key.is_empty() or to_key.is_empty() or from_key == to_key:
				continue
			rings[to_key] = {
				"from": from_key,
				"from_name": str(row.get("from_name", "")).substr(0, 16),
				"to_name": str(row.get("to_name", "")).substr(0, 16),
				"until": int(row.get("until", 0)),
				"dead": bool(row.get("dead", false)),
				"tomb_until": int(row.get("tomb_until", 0)),
				"rev": maxi(1, int(row.get("rev", 1))),
			}
	return {"calls": calls, "rings": rings}


## 16-bit sequence from the wire is strictly newer than `prev`. `prev` < 0
## means nothing has been played yet.
static func seq_newer(seq: int, prev: int) -> bool:
	if prev < 0:
		return true
	var delta := (seq - prev) & 0xFFFF
	return delta > 0 and delta < 0x8000


static func fresh_bus_frames(frames: Array, last_seq: Dictionary) -> Array:
	var out: Array = []
	for row in frames:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = row
		var from_key := str(item.get("from", "")).strip_edges()
		if from_key.is_empty():
			continue
		var seq := int(item.get("seq", 0)) & 0xFFFF
		if seq_newer(seq, int(last_seq.get(from_key, -1))):
			out.append(item)
	return out


static func trim_bus(frames: Array, keep: int = BUS_KEEP_FRAMES) -> Array:
	if frames.size() <= keep:
		return frames
	return frames.slice(frames.size() - keep, frames.size())


static func room_id_for_direct(key_a: String, key_b: String) -> String:
	var a := key_a.strip_edges()
	var b := key_b.strip_edges()
	if a.is_empty() or b.is_empty() or a == b:
		return ""
	if a < b:
		return "dm:%s|%s" % [a, b]
	return "dm:%s|%s" % [b, a]


static func mic_state(open_mic: bool, ptt_held: bool) -> bool:
	## True when the local mic should transmit.
	return open_mic or ptt_held


## Which channel the mic feeds. Most specific wins: radio key in War, then an
## active 1:1 call, then joined party voice, then people standing nearby.
static func pick_kind(radio_held: bool, in_war: bool, in_call: bool, in_party_voice: bool) -> int:
	if radio_held and in_war:
		return KIND_NATION
	if in_call:
		return KIND_DIRECT
	if in_party_voice:
		return KIND_PARTY
	return KIND_PROXIMITY


static func kind_label_key(kind: int) -> String:
	match kind:
		KIND_PARTY:
			return "voice_ch_party"
		KIND_DIRECT:
			return "voice_ch_direct"
		KIND_NATION:
			return "voice_ch_nation"
	return "voice_ch_nearby"


## Voice is mastered quiet next to music and effects, so it plays with ~+4 dB
## of makeup on top of the Config slider.
const PLAYBACK_MAKEUP := 1.6
const MAX_PLAYBACK_GAIN := 4.0


## Slider/proximity gain (1.0 = unity) to a player volume in dB, with makeup.
static func playback_db(gain: float) -> float:
	return linear_to_db(clampf(gain * PLAYBACK_MAKEUP, 0.0001, MAX_PLAYBACK_GAIN))


## Proximity falls off linearly from PROX_NEAR to PROX_RADIUS.
static func proximity_gain(distance: float) -> float:
	if distance <= PROX_NEAR:
		return 1.0
	if distance >= PROX_RADIUS:
		return 0.0
	return 1.0 - (distance - PROX_NEAR) / (PROX_RADIUS - PROX_NEAR)


## Server: who hears a frame. `sender` and each candidate are dictionaries with
## id:int, nation:String, party_id:String, voice_party:bool, call_peer:int,
## deaf:bool, blocked:bool (a block in either direction with the sender),
## pos:Vector3. `in_war` is true while a War round is running.
static func recipients(kind: int, sender: Dictionary, candidates: Array, in_war: bool) -> Array[int]:
	var out: Array[int] = []
	var sid := int(sender.get("id", 0))
	for c in candidates:
		var cand: Dictionary = c
		var cid := int(cand.get("id", 0))
		if cid == sid or cid <= 0:
			continue
		if bool(cand.get("deaf", false)) or bool(cand.get("blocked", false)):
			continue
		var ok := false
		match kind:
			KIND_PARTY:
				var pid := str(sender.get("party_id", ""))
				ok = bool(sender.get("voice_party", false)) and bool(cand.get("voice_party", false)) \
					and not pid.is_empty() and str(cand.get("party_id", "")) == pid
			KIND_DIRECT:
				ok = int(sender.get("call_peer", 0)) == cid and int(cand.get("call_peer", 0)) == sid
			KIND_PROXIMITY:
				var near := (sender.get("pos", Vector3.ZERO) as Vector3).distance_to(cand.get("pos", Vector3.ZERO) as Vector3) <= PROX_RADIUS
				var nation_ok := (not in_war) or str(sender.get("nation", "")) == str(cand.get("nation", "x"))
				ok = near and nation_ok
			KIND_NATION:
				ok = in_war and not str(sender.get("nation", "")).is_empty() \
					and str(sender.get("nation", "")) == str(cand.get("nation", "x"))
		if ok:
			out.append(cid)
	return out


static func ui_flags(in_party_voice: bool, in_direct: bool, open_mic: bool, muted: bool) -> Dictionary:
	return {
		"party_voice": in_party_voice,
		"direct_voice": in_direct,
		"open_mic": open_mic,
		"muted": muted,
		"ptt_key": PTT_KEY,
		"radio_key": RADIO_KEY,
		"voice_ui": true,
		"voice_notes": true,
	}


## Token bucket per sender so a modified client cannot flood the relay.
class RateLimiter:
	extends RefCounted
	var burst := 80.0
	var rate := 60.0
	var _tokens := {}
	var _stamp := {}

	func _init(p_burst: float = 80.0, p_rate: float = 60.0) -> void:
		burst = p_burst
		rate = p_rate

	func allow(key: Variant, now: float, cost: float = 1.0) -> bool:
		var t := float(_tokens.get(key, burst))
		var last := float(_stamp.get(key, now))
		t = minf(burst, t + maxf(0.0, now - last) * rate)
		_stamp[key] = now
		if t < cost:
			_tokens[key] = t
			return false
		_tokens[key] = t - cost
		return true

	func forget(key: Variant) -> void:
		_tokens.erase(key)
		_stamp.erase(key)
