class_name VoiceJitterBuffer
extends RefCounted
## One buffer per remote speaker. Frames arrive over UDP: out of order, late,
## duplicated or missing. This reorders them, hides a lost frame by repeating
## the last one with a fade (packet loss concealment), and keeps latency low by
## growing the delay only when the network actually misbehaves.

const FRAME_SAMPLES := 320
const MIN_DEPTH := 2
const MAX_DEPTH := 6
const MAX_QUEUE := 10
const MAX_CONCEAL := 3
const CALM_FRAMES := 250  # 5 s without trouble shrinks the delay by one

var depth := MIN_DEPTH
var playing := false
var lost_frames := 0
var late_frames := 0
var underruns := 0

var _queue := {}  # seq -> PackedFloat32Array
var _next_seq := 0
var _have_seq := false
var _last := PackedFloat32Array()
var _conceal := 0
var _calm := 0


static func seq_after(a: int, b: int) -> bool:
	## True when a is newer than b on the 16-bit wrapping counter.
	return a != b and ((a - b) & 0xFFFF) < 0x8000


func push(seq: int, pcm: PackedFloat32Array) -> void:
	if pcm.is_empty():
		return
	seq &= 0xFFFF
	if _have_seq and playing and not seq_after(seq, (_next_seq - 1) & 0xFFFF):
		late_frames += 1
		return
	if not _have_seq:
		_next_seq = seq
		_have_seq = true
	_queue[seq] = pcm
	while _queue.size() > MAX_QUEUE:
		_drop_oldest()


func _drop_oldest() -> void:
	var oldest := -1
	for k in _queue.keys():
		if oldest < 0 or seq_after(oldest, int(k)):
			oldest = int(k)
	if oldest >= 0:
		_queue.erase(oldest)
		if oldest == _next_seq:
			_next_seq = (_next_seq + 1) & 0xFFFF


func queued() -> int:
	return _queue.size()


## Next 20 ms of audio, or an empty array when the speaker is silent or the
## buffer is still filling.
func pop() -> PackedFloat32Array:
	if not playing:
		if _queue.size() < depth:
			return PackedFloat32Array()
		playing = true
		_resync()
	var frame := PackedFloat32Array()
	if _queue.has(_next_seq):
		frame = _queue[_next_seq]
		_queue.erase(_next_seq)
		_last = frame
		_conceal = 0
		_calm += 1
		if _calm >= CALM_FRAMES and depth > MIN_DEPTH:
			depth -= 1
			_calm = 0
	elif _queue.is_empty():
		# Talker stopped (silence is not sent) or the link stalled.
		_end_talkspurt()
		return PackedFloat32Array()
	else:
		# A frame is missing but newer ones are waiting: it was lost or is late.
		lost_frames += 1
		_calm = 0
		depth = mini(MAX_DEPTH, depth + 1)
		frame = _conceal_frame()
	_next_seq = (_next_seq + 1) & 0xFFFF
	return frame


func _conceal_frame() -> PackedFloat32Array:
	_conceal += 1
	if _last.is_empty() or _conceal > MAX_CONCEAL:
		return PackedFloat32Array()
	var fade := pow(0.6, float(_conceal))
	var out := PackedFloat32Array()
	out.resize(_last.size())
	for i in _last.size():
		out[i] = _last[i] * fade
	return out


func _resync() -> void:
	# Start at the oldest queued frame.
	var oldest := -1
	for k in _queue.keys():
		if oldest < 0 or seq_after(oldest, int(k)):
			oldest = int(k)
	if oldest >= 0:
		_next_seq = oldest


func _end_talkspurt() -> void:
	if playing:
		underruns += 1
	playing = false
	_have_seq = false
	_last = PackedFloat32Array()
	_conceal = 0
