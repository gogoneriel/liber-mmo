class_name BugClipRules
extends RefCounted
## Pure static rules for in-game short bug-report video clips.
## Clips are deterministic JSON manifests of downscaled JPEG frames captured
## purely in RAM (no ffmpeg, no disk I/O, Gate-1 compliant) and uploaded over
## chunked reliable ENet RPCs to a rolling ConfigFile store on the server.

const CLIP_WIDTH := 426
const CLIP_HEIGHT := 240
const CLIP_FPS := 4
const MAX_CLIP_FRAMES := 28        # 7.0 s @ 4 FPS
const MAX_CLIP_BYTES := 460000     # ~450 KB decoded JPEG total
const MAX_CLIP_JSON_LEN := 660000  # serialized JSON cap
const MAX_FRAME_B64_LEN := 36000   # ~27 KB decoded JPEG per frame
const CHUNK_SIZE := 24000          # ~24 KB per reliable ENet chunk
const MAX_CHUNKS := 32             # 32 * 24 KB = 768 KB hard ceiling
const MAX_STORED_CLIPS := 50       # rolling server clip cap
const UPLOAD_TTL_SECONDS := 45
const MAX_PENDING_UPLOADS := 24


static func sanitize_frame_b64(raw: Variant) -> String:
	var s := str(raw).replace("\r", "").replace("\n", "").replace(" ", "").strip_edges()
	if s.is_empty() or s.length() > MAX_FRAME_B64_LEN:
		return ""
	# Require standard JPEG base64 header (/9j/) so only real JPEG frames are accepted.
	if not s.begins_with("/9j/"):
		return ""
	for i in s.length():
		var c := s.unicode_at(i)
		var ok := (
			(c >= 65 and c <= 90)
			or (c >= 97 and c <= 122)
			or (c >= 48 and c <= 57)
			or c == 43
			or c == 47
			or c == 61
		)
		if not ok:
			return ""
	return s


static func approx_decoded_bytes(b64_len: int) -> int:
	if b64_len <= 0:
		return 0
	return int((b64_len * 3) / 4)


static func sanitize_clip(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var raw_frames: Variant = d.get("frames", [])
	if typeof(raw_frames) != TYPE_ARRAY:
		return {}
	var clean_frames: Array = []
	var total_bytes := 0
	for item in raw_frames:
		if clean_frames.size() >= MAX_CLIP_FRAMES:
			break
		var f := sanitize_frame_b64(item)
		if f.is_empty():
			continue
		var est := approx_decoded_bytes(f.length())
		if total_bytes + est > MAX_CLIP_BYTES:
			break
		total_bytes += est
		clean_frames.append(f)
	if clean_frames.is_empty():
		return {}
	var fps := clampi(int(d.get("fps", CLIP_FPS)), 1, 10)
	var w := clampi(int(d.get("w", CLIP_WIDTH)), 64, 640)
	var h := clampi(int(d.get("h", CLIP_HEIGHT)), 36, 360)
	return {
		"fps": fps,
		"w": w,
		"h": h,
		"frames": clean_frames,
	}


static func encode_clip_json(clip: Dictionary) -> String:
	var clean := sanitize_clip(clip)
	if clean.is_empty():
		return ""
	var out := JSON.stringify(clean)
	if out.length() > MAX_CLIP_JSON_LEN:
		# Trim oldest frames until within JSON cap.
		var frames: Array = (clean["frames"] as Array).duplicate()
		while frames.size() > 1:
			frames.pop_front()
			clean["frames"] = frames
			out = JSON.stringify(clean)
			if out.length() <= MAX_CLIP_JSON_LEN:
				return out
		return ""
	return out


static func decode_clip_json(raw: String) -> Dictionary:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_CLIP_JSON_LEN:
		return {}
	var parsed: Variant = JSON.parse_string(trimmed)
	return sanitize_clip(parsed)


static func split_chunks(payload: String, chunk_size: int = CHUNK_SIZE) -> Array[String]:
	var chunks: Array[String] = []
	if payload.is_empty() or payload.length() > MAX_CLIP_JSON_LEN:
		return chunks
	var step := maxi(16, mini(CHUNK_SIZE, chunk_size))
	var pos := 0
	var total := payload.length()
	while pos < total:
		var take := mini(step, total - pos)
		chunks.append(payload.substr(pos, take))
		pos += take
		if chunks.size() > MAX_CHUNKS:
			return []
	return chunks


static func reassemble_chunks(chunks_by_idx: Dictionary, total_chunks: int) -> String:
	if total_chunks <= 0 or total_chunks > MAX_CHUNKS:
		return ""
	if chunks_by_idx.size() != total_chunks:
		return ""
	var parts := PackedStringArray()
	parts.resize(total_chunks)
	var total_len := 0
	for i in range(total_chunks):
		if not chunks_by_idx.has(i):
			return ""
		var piece := str(chunks_by_idx[i])
		if piece.length() > CHUNK_SIZE:
			return ""
		total_len += piece.length()
		if total_len > MAX_CLIP_JSON_LEN:
			return ""
		parts[i] = piece
	return "".join(parts)


static func clip_summary(clip: Dictionary) -> Dictionary:
	var clean := sanitize_clip(clip)
	if clean.is_empty():
		return {
			"has_video": false,
			"frames": 0,
			"fps": CLIP_FPS,
			"duration_s": 0.0,
			"approx_kb": 0,
		}
	var frames: Array = clean["frames"]
	var fps := int(clean["fps"])
	var total_b := 0
	for f in frames:
		total_b += approx_decoded_bytes(str(f).length())
	return {
		"has_video": true,
		"frames": frames.size(),
		"fps": fps,
		"duration_s": float(frames.size()) / float(maxi(1, fps)),
		"approx_kb": maxi(1, int(round(float(total_b) / 1024.0))),
	}
