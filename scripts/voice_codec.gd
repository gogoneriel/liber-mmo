class_name VoiceCodec
extends RefCounted
## Pure GDScript IMA-ADPCM for speech: 16 kHz mono, 4 bits per sample.
## A 20 ms frame (320 samples) is 3 header bytes + 160 data bytes = 163 bytes,
## about 65 kbps, a 4x cut over raw 16-bit PCM. Every frame carries its own
## predictor and step index, so a lost UDP packet never corrupts the next one.
## No scene tree, no disk, no network.

const SAMPLE_HZ := 16000
const FRAME_SAMPLES := 320
const HEADER_BYTES := 3
const FRAME_BYTES := HEADER_BYTES + FRAME_SAMPLES / 2
const MAX_FRAME_BYTES := 200

const INDEX_TABLE := [-1, -1, -1, -1, 2, 4, 6, 8]
const STEP_TABLE := [
	7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
	50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230,
	253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
	1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
	3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442,
	11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794,
	32767,
]


## Encoder state that rides across frames so quantisation stays smooth.
static func new_state() -> Dictionary:
	return {"pred": 0, "index": 0}


static func encode(samples: PackedFloat32Array, state: Dictionary) -> PackedByteArray:
	var n := samples.size() - (samples.size() % 2)
	var out := PackedByteArray()
	out.resize(HEADER_BYTES + n / 2)
	var pred := int(state.get("pred", 0))
	var index := int(state.get("index", 0))
	out.encode_s16(0, pred)
	out[2] = index
	var high := false
	var cur := 0
	var at := HEADER_BYTES
	for i in n:
		var s := clampi(int(roundf(samples[i] * 32767.0)), -32768, 32767)
		var step: int = STEP_TABLE[index]
		var diff := s - pred
		var code := 0
		if diff < 0:
			code = 8
			diff = -diff
		var vpdiff := step >> 3
		if diff >= step:
			code |= 4
			diff -= step
			vpdiff += step
		step >>= 1
		if diff >= step:
			code |= 2
			diff -= step
			vpdiff += step
		step >>= 1
		if diff >= step:
			code |= 1
			vpdiff += step
		pred = clampi(pred - vpdiff if (code & 8) != 0 else pred + vpdiff, -32768, 32767)
		index = clampi(index + int(INDEX_TABLE[code & 7]), 0, 88)
		if high:
			out[at] = cur | (code << 4)
			at += 1
		else:
			cur = code
		high = not high
	state["pred"] = pred
	state["index"] = index
	return out


static func decode(data: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if data.size() <= HEADER_BYTES or data.size() > MAX_FRAME_BYTES:
		return out
	var pred := clampi(data.decode_s16(0), -32768, 32767)
	var index := clampi(int(data[2]), 0, 88)
	var count := (data.size() - HEADER_BYTES) * 2
	out.resize(count)
	var at := 0
	for b in range(HEADER_BYTES, data.size()):
		var byte := int(data[b])
		for nib in 2:
			var code := (byte >> (4 * nib)) & 15
			var step: int = STEP_TABLE[index]
			var vpdiff := step >> 3
			if (code & 4) != 0:
				vpdiff += step
			if (code & 2) != 0:
				vpdiff += step >> 1
			if (code & 1) != 0:
				vpdiff += step >> 2
			pred = clampi(pred - vpdiff if (code & 8) != 0 else pred + vpdiff, -32768, 32767)
			index = clampi(index + int(INDEX_TABLE[code & 7]), 0, 88)
			out[at] = float(pred) / 32768.0
			at += 1
	return out


## Bits per second for a frame size and frame length.
static func bitrate_bps(frame_bytes: int, frame_samples: int) -> int:
	if frame_samples <= 0:
		return 0
	return int(round(float(frame_bytes * 8) * float(SAMPLE_HZ) / float(frame_samples)))


## Chunk a whole clip (voice note) into independent frames, one blob.
## Layout: u16 frame count, then per frame u8 length + bytes.
static func encode_clip(samples: PackedFloat32Array) -> PackedByteArray:
	var state := new_state()
	var blob := PackedByteArray()
	var frames := ceili(float(samples.size()) / float(FRAME_SAMPLES))
	blob.resize(2)
	blob.encode_u16(0, frames)
	for f in frames:
		var chunk := samples.slice(f * FRAME_SAMPLES, mini((f + 1) * FRAME_SAMPLES, samples.size()))
		if chunk.size() % 2 != 0:
			chunk.append(0.0)
		var enc := encode(chunk, state)
		blob.append(enc.size())
		blob.append_array(enc)
	return blob


static func decode_clip(blob: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if blob.size() < 2:
		return out
	var frames := blob.decode_u16(0)
	var at := 2
	for _f in frames:
		if at >= blob.size():
			break
		var length := int(blob[at])
		at += 1
		if length <= HEADER_BYTES or at + length > blob.size():
			break
		out.append_array(decode(blob.slice(at, at + length)))
		at += length
	return out
