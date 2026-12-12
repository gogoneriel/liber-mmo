class_name VoiceMicProcessor
extends RefCounted
## Cleans one mic stream before it is encoded: rumble filter, adaptive noise
## gate with a hold time and one frame of pre-roll, slow auto gain control and
## a soft limiter. The gate is also the voice activity detector, so silence is
## never sent (about 0 kbps while nobody speaks). Pure math, no engine nodes.

const MIN_OPEN_LEVEL := 0.010
const NOISE_MARGIN := 3.0
const CLOSE_RATIO := 0.6
const HOLD_FRAMES := 12  # 240 ms of tail so word endings are not clipped
const TARGET_RMS := 0.10
const MIN_GAIN := 0.5
const MAX_GAIN := 8.0
const HPF_ALPHA := 0.985

## 1.0 is the default. Lower hears less background, higher opens for quiet voices.
var sensitivity := 1.0
var gate_open := false
var noise_floor := 0.004
var gain := 1.0
var level := 0.0

var _hold := 0
var _hp_prev_in := 0.0
var _hp_prev_out := 0.0
var _preroll := PackedFloat32Array()
var _had_preroll := false


func reset() -> void:
	gate_open = false
	noise_floor = 0.004
	gain = 1.0
	level = 0.0
	_hold = 0
	_hp_prev_in = 0.0
	_hp_prev_out = 0.0
	_preroll = PackedFloat32Array()
	_had_preroll = false


## Rumble filter plus level measurement. Updates `level`; does not gate.
func condition(input: PackedFloat32Array) -> PackedFloat32Array:
	var n := input.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var energy := 0.0
	for i in n:
		var x := input[i]
		var y := x - _hp_prev_in + HPF_ALPHA * _hp_prev_out
		_hp_prev_in = x
		_hp_prev_out = y
		out[i] = y
		energy += y * y
	level = sqrt(energy / float(maxi(1, n)))
	return out


## Returns the frames to transmit for this input frame: [] while the gate is
## shut, [frame] while open, [pre-roll, frame] on the frame the gate opens.
func process(input: PackedFloat32Array) -> Array:
	var n := input.size()
	var out := condition(input)
	var open_level := maxf(MIN_OPEN_LEVEL, noise_floor * NOISE_MARGIN) / maxf(0.25, sensitivity)
	var was_open := gate_open
	if level >= open_level:
		gate_open = true
		_hold = HOLD_FRAMES
	elif gate_open and level >= open_level * CLOSE_RATIO:
		_hold = HOLD_FRAMES
	elif gate_open:
		_hold -= 1
		if _hold <= 0:
			gate_open = false
	if not gate_open:
		# Track the room noise only while the gate is shut.
		if level < noise_floor:
			noise_floor = lerpf(noise_floor, level, 0.2)
		else:
			noise_floor = minf(0.05, lerpf(noise_floor, level, 0.02))
		_preroll = out
		_had_preroll = true
		return []
	apply_gain(out)
	var frames: Array = []
	if not was_open and _had_preroll and _preroll.size() == n:
		apply_gain(_preroll)
		frames.append(_preroll)
	_had_preroll = false
	frames.append(out)
	return frames


func apply_gain(frame: PackedFloat32Array) -> void:
	if level > 0.002:
		var want := clampf(TARGET_RMS / level, MIN_GAIN, MAX_GAIN)
		# Fall fast when loud, rise slowly when quiet.
		gain = lerpf(gain, want, 0.25 if want < gain else 0.04)
	for i in frame.size():
		var v := frame[i] * gain
		# Soft limiter: linear to 0.6, then a smooth knee to the rails.
		var a := absf(v)
		if a > 0.6:
			a = 0.6 + 0.4 * tanh((a - 0.6) / 0.4)
		frame[i] = a if v >= 0.0 else -a


static func rms(frame: PackedFloat32Array) -> float:
	if frame.is_empty():
		return 0.0
	var e := 0.0
	for s in frame:
		e += s * s
	return sqrt(e / float(frame.size()))


## Streaming box-filter resampler from the mixer rate down to 16 kHz mono.
class Downsampler:
	extends RefCounted
	var step := 3.0
	var _acc := 0.0
	var _cnt := 0
	var _pos := 0.0

	func _init(in_hz: float = 48000.0, out_hz: float = 16000.0) -> void:
		step = maxf(1.0, in_hz / out_hz)

	func push(frames: PackedVector2Array) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for f in frames:
			_acc += (f.x + f.y) * 0.5
			_cnt += 1
			_pos += 1.0
			if _pos >= step:
				out.append(_acc / float(_cnt))
				_pos -= step
				_acc = 0.0
				_cnt = 0
		return out
