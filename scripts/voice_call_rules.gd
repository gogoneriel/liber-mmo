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


## Which channel the mic feeds. Inside an active War zone, everyone in the
## same nation shares the Nation War Party voice room unless on a 1:1 call.
static func pick_kind(radio_held: bool, in_war: bool, in_call: bool, in_party_voice: bool) -> int:
	if radio_held and in_war:
		return KIND_NATION
	if in_call:
		return KIND_DIRECT
	if in_war:
		return KIND_NATION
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
	# On the unified server the War is a zone: whoever stands in it is at war.
	var sender_zone := str(sender.get("zone", ""))
	var war_here := in_war or sender_zone == "war"
	if war_here and bool(sender.get("war_muted", false)) and (kind == KIND_NATION or kind == KIND_PROXIMITY):
		return out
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
				# Proximity is strictly the same zone. Party and direct calls are global.
				var same_zone := sender_zone == str(cand.get("zone", ""))
				var near := (sender.get("pos", Vector3.ZERO) as Vector3).distance_to(cand.get("pos", Vector3.ZERO) as Vector3) <= PROX_RADIUS
				var nation_ok := (not war_here) or str(sender.get("nation", "")) == str(cand.get("nation", "x"))
				ok = same_zone and near and nation_ok
			KIND_NATION:
				ok = war_here and str(cand.get("zone", "")) == sender_zone and not str(sender.get("nation", "")).is_empty() \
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
