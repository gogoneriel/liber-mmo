class_name VoiceMicProcessor
extends RefCounted
## Cleans one mic stream before it is encoded: rumble filter, adaptive noise
## gate with a hold time and one frame of pre-roll, slow auto gain control and
## a soft limiter. The gate is also the voice activity detector, so silence is
## never sent (about 0 kbps while nobody speaks). Pure math, no engine nodes.

const MIN_OPEN_LEVEL := 0.006
const NOISE_MARGIN := 2.2
const CLOSE_RATIO := 0.6
const HOLD_FRAMES := 18  # 360 ms of tail so word endings are not clipped
const MAX_NOISE_FLOOR := 0.018
const TARGET_RMS := 0.18
const MIN_GAIN := 0.5
const MAX_GAIN := 12.0
const HPF_ALPHA := 0.985
## Gentle presence lift so speech sits forward of the music (peaking EQ).
const PRESENCE_HZ := 3000.0
const PRESENCE_DB := 3.0
const PRESENCE_Q := 0.8
const PRESENCE_RATE := 16000.0

## 1.0 is the default. Lower hears less background, higher opens for quiet voices.
var sensitivity := 1.0
var gate_open := false
var noise_floor := 0.004
var gain := 1.0
var level := 0.0

var _hold := 0
var _hp_prev_in := 0.0
var _hp_prev_out := 0.0
var _pb := PackedFloat64Array([1.0, 0.0, 0.0, 0.0, 0.0])  # b0 b1 b2 a1 a2, normalised
var _pz1 := 0.0
var _pz2 := 0.0
var _preroll := PackedFloat32Array()
var _had_preroll := false


func _init() -> void:
	_pb = presence_coeffs(PRESENCE_RATE, PRESENCE_HZ, PRESENCE_DB, PRESENCE_Q)


## RBJ peaking EQ, normalised to a0 = 1: [b0, b1, b2, a1, a2].
static func presence_coeffs(rate: float, hz: float, gain_db: float, q: float) -> PackedFloat64Array:
	var a := pow(10.0, gain_db / 40.0)
	var w0 := TAU * hz / rate
	var alpha := sin(w0) / (2.0 * q)
	var cw := cos(w0)
	var a0 := 1.0 + alpha / a
	return PackedFloat64Array([(1.0 + alpha * a) / a0, -2.0 * cw / a0, (1.0 - alpha * a) / a0, -2.0 * cw / a0, (1.0 - alpha / a) / a0])


func reset() -> void:
	gate_open = false
	noise_floor = 0.004
	gain = 1.0
	level = 0.0
	_hold = 0
	_hp_prev_in = 0.0
	_hp_prev_out = 0.0
	_pz1 = 0.0
	_pz2 = 0.0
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
		# Direct form II transposed peaking filter on the high-passed sample.
		var z := _pb[0] * y + _pz1
		_pz1 = _pb[1] * y - _pb[3] * z + _pz2
		_pz2 = _pb[2] * y - _pb[4] * z
		out[i] = z
		energy += z * z
	level = sqrt(energy / float(maxi(1, n)))
	return out


## Returns the frames to transmit for this input frame: [] while the gate is
## shut, [frame] while open, [pre-roll, frame] on the frame the gate opens.
## When `bypass_gate` is true (e.g. holding Push-to-Talk or Radio), audio always
## transmits without the noise gate dropping quiet speech.
func process(input: PackedFloat32Array, bypass_gate: bool = false) -> Array:
	var n := input.size()
	var out := condition(input)
	var was_open := gate_open
	if bypass_gate:
		gate_open = true
		_hold = HOLD_FRAMES
	else:
		var open_level := maxf(MIN_OPEN_LEVEL, noise_floor * NOISE_MARGIN) / maxf(0.25, sensitivity)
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
				noise_floor = minf(MAX_NOISE_FLOOR, lerpf(noise_floor, level, 0.02))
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


## Streaming windowed-sinc resampler from the mixer rate down to 16 kHz mono.
## The old box filter rolled the top of the voice off and let high tones fold
## back as hiss; this keeps the voice band flat and removes what 16 kHz cannot
## carry. Costs about 30 multiplies per output sample.
class Downsampler:
	extends RefCounted
	const CUTOFF := 0.46  # of the output rate, a little under its Nyquist
	const LOBES := 4.0
	var step := 3.0
	var _fc := 0.15
	var _half := 13.0
	var _buf := PackedFloat32Array()
	var _next := 0.0

	func _init(in_hz: float = 48000.0, out_hz: float = 16000.0) -> void:
		step = maxf(1.0, in_hz / out_hz)
		_fc = CUTOFF / step
		_half = LOBES / (2.0 * _fc)

	func push(frames: PackedVector2Array) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for f in frames:
			_buf.append((f.x + f.y) * 0.5)
		while _next + _half < float(_buf.size()):
			out.append(_sample_at(_next))
			_next += step
		# Drop what no later output can reach.
		var drop := int(floor(_next - _half)) - 1
		if drop > 0:
			_buf = _buf.slice(drop)
			_next -= float(drop)
		return out

	func _sample_at(t: float) -> float:
		var lo := int(ceil(t - _half))
		var hi := int(floor(t + _half))
		var acc := 0.0
		var wsum := 0.0
		for n in range(lo, hi + 1):
			var x := float(n) - t
			var w := _kernel(x)
			wsum += w
			if n >= 0 and n < _buf.size():
				acc += _buf[n] * w
		return acc / wsum if wsum > 0.0 else 0.0

	func _kernel(x: float) -> float:
		var arg := 2.0 * _fc * x
		var sinc := 1.0 if absf(arg) < 0.000001 else sin(PI * arg) / (PI * arg)
		var window := 0.42 + 0.5 * cos(PI * x / _half) + 0.08 * cos(2.0 * PI * x / _half)
		return sinc * window
