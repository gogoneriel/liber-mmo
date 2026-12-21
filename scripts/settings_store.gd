class_name SettingsStore
extends RefCounted
## Persistent local user settings backed by Godot's ConfigFile (user://settings.cfg).
## Gate-1 compliant: uses ConfigFile only (no FileAccess/DirAccess).

const PATH := "user://settings.cfg"
const SHADOW_QUALITIES := ["low", "medium", "high"]
const RECORD_DURATIONS := [60, 180, 300, 600]
const WEBCAM_SHAPES := ["rect", "circle"]
const WEBCAM_SIZES := ["small", "medium", "large"]
const INTRO_WALLETS_CAP := 64


static func defaults() -> Dictionary:
	return {
		"master_volume": 0.85,
		"music_volume": 0.70,
		"sfx_volume": 0.85,
		"muted": false,
		"lang": "pt-BR",
		"fullscreen": false,
		"vsync": true,
		"shadow_quality": "medium",
		"fxaa": true,
		"show_perf": true,
		"cam_sensitivity": 1.0,
		"invert_y": false,
		"hud_hints": true,
		"show_capture_buttons": true,
		"hide_hud_in_captures": false,
		"record_max_sec": 300,
		"show_rec_indicator": true,
		"record_mic": false,
		"webcam_enabled": false,
		"webcam_device": "",
		"webcam_shape": "rect",
		"webcam_size": "medium",
		"webcam_mirror": true,
		"voice_volume": 0.9,
		"voice_sensitivity": 1.0,
		"voice_input": "",
		"voice_open_mic": true,
		"intro_seen": false,
		"intro_seen_wallets": [],
		"intro_seen_build": "",
		"server_region": ServerRegionRules.DEFAULT_REGION_ID,
		"server_region_confirmed": false,
	}


static func sanitize(raw: Variant) -> Dictionary:
	var out := defaults()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	out["master_volume"] = clampf(float(d.get("master_volume", out["master_volume"])), 0.0, 1.0)
	out["music_volume"] = clampf(float(d.get("music_volume", out["music_volume"])), 0.0, 1.0)
	out["sfx_volume"] = clampf(float(d.get("sfx_volume", out["sfx_volume"])), 0.0, 1.0)
	out["muted"] = bool(d.get("muted", out["muted"]))
	out["lang"] = Locale.normalize(str(d.get("lang", out["lang"])))
	out["fullscreen"] = bool(d.get("fullscreen", out["fullscreen"]))
	out["vsync"] = bool(d.get("vsync", out["vsync"]))
	var sq := str(d.get("shadow_quality", out["shadow_quality"])).to_lower()
	out["shadow_quality"] = sq if SHADOW_QUALITIES.has(sq) else "medium"
	out["fxaa"] = bool(d.get("fxaa", out["fxaa"]))
	out["show_perf"] = bool(d.get("show_perf", out["show_perf"]))
	out["cam_sensitivity"] = clampf(float(d.get("cam_sensitivity", out["cam_sensitivity"])), 0.25, 2.5)
	out["invert_y"] = bool(d.get("invert_y", out["invert_y"]))
	out["hud_hints"] = bool(d.get("hud_hints", out["hud_hints"]))
	out["show_capture_buttons"] = bool(d.get("show_capture_buttons", out["show_capture_buttons"]))
	out["hide_hud_in_captures"] = bool(d.get("hide_hud_in_captures", out["hide_hud_in_captures"]))
	var dur := int(d.get("record_max_sec", out["record_max_sec"]))
	out["record_max_sec"] = dur if RECORD_DURATIONS.has(dur) else 300
	out["show_rec_indicator"] = bool(d.get("show_rec_indicator", out["show_rec_indicator"]))
	out["record_mic"] = bool(d.get("record_mic", out["record_mic"]))
	out["webcam_enabled"] = bool(d.get("webcam_enabled", out["webcam_enabled"]))
	out["webcam_device"] = str(d.get("webcam_device", out["webcam_device"])).substr(0, 120)
	var ws := str(d.get("webcam_shape", out["webcam_shape"])).to_lower()
	out["webcam_shape"] = ws if WEBCAM_SHAPES.has(ws) else "rect"
	var wz := str(d.get("webcam_size", out["webcam_size"])).to_lower()
	out["webcam_size"] = wz if WEBCAM_SIZES.has(wz) else "medium"
	out["webcam_mirror"] = bool(d.get("webcam_mirror", out["webcam_mirror"]))
	out["voice_volume"] = clampf(float(d.get("voice_volume", out["voice_volume"])), 0.0, 2.0)
	out["voice_sensitivity"] = clampf(float(d.get("voice_sensitivity", out["voice_sensitivity"])), 0.25, 4.0)
	out["voice_input"] = str(d.get("voice_input", out["voice_input"])).substr(0, 120)
	out["voice_open_mic"] = bool(d.get("voice_open_mic", out["voice_open_mic"]))
	out["intro_seen"] = bool(d.get("intro_seen", out["intro_seen"]))
	out["intro_seen_wallets"] = _sanitize_wallets(d.get("intro_seen_wallets", []))
	out["intro_seen_build"] = str(d.get("intro_seen_build", out["intro_seen_build"])).strip_edges().substr(0, 32)
	out["server_region"] = ServerRegionRules.sanitize_region_id(d.get("server_region", out["server_region"]))
	out["server_region_confirmed"] = bool(d.get("server_region_confirmed", out["server_region_confirmed"]))
	return out


static func _sanitize_wallets(raw: Variant) -> Array:
	var clean: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return clean
	var seen := {}
	for entry in raw:
		var addr := str(entry).strip_edges().to_lower()
		if not AuthTicket.is_valid_wallet(addr):
			continue
		if seen.has(addr):
			continue
		seen[addr] = true
		clean.append(addr)
		if clean.size() >= INTRO_WALLETS_CAP:
			break
	return clean


static func has_seen_intro(data: Dictionary, wallet: String = "", chronicle_rev: String = "") -> bool:
	var clean := sanitize(data)
	var rev := chronicle_rev.strip_edges()
	if not rev.is_empty() and str(clean["intro_seen_build"]) != rev:
		return false
	var addr := wallet.strip_edges().to_lower()
	if AuthTicket.is_valid_wallet(addr):
		var wallets: Array = clean["intro_seen_wallets"]
		return wallets.has(addr)
	return bool(clean["intro_seen"])


static func mark_intro_seen_patch(data: Dictionary, wallet: String = "", chronicle_rev: String = "") -> Dictionary:
	var clean := sanitize(data)
	var wallets: Array = (clean["intro_seen_wallets"] as Array).duplicate()
	var addr := wallet.strip_edges().to_lower()
	if AuthTicket.is_valid_wallet(addr) and not wallets.has(addr):
		wallets.append(addr)
		while wallets.size() > INTRO_WALLETS_CAP:
			wallets.remove_at(0)
	var rev := chronicle_rev.strip_edges()
	if rev.is_empty():
		rev = str(clean["intro_seen_build"])
	return {
		"intro_seen": true,
		"intro_seen_wallets": wallets,
		"intro_seen_build": rev,
	}


static func load_settings(path: String = PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return defaults()
	var raw := {}
	for key in defaults().keys():
		if cfg.has_section_key("settings", key):
			raw[key] = cfg.get_value("settings", key)
	return sanitize(raw)


static func save_settings(data: Dictionary, path: String = PATH) -> Error:
	var clean := sanitize(data)
	var cfg := ConfigFile.new()
	for key in clean.keys():
		cfg.set_value("settings", key, clean[key])
	return cfg.save(path)


static func apply_video_to_engine(data: Dictionary, viewport: Viewport = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var clean := sanitize(data)
	var want_fs := bool(clean["fullscreen"])
	var mode := DisplayServer.window_get_mode()
	if want_fs and mode != DisplayServer.WINDOW_MODE_FULLSCREEN and mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not want_fs and (mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if bool(clean["vsync"]) else DisplayServer.VSYNC_DISABLED
	)
	if viewport != null:
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(clean["fxaa"]) else Viewport.SCREEN_SPACE_AA_DISABLED


static func apply_audio_to_engine(data: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var clean := sanitize(data)
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, bool(clean["muted"]))
		var vol := float(clean["master_volume"])
		AudioServer.set_bus_volume_db(master_idx, -80.0 if vol <= 0.001 else linear_to_db(vol))
