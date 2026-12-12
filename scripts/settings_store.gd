class_name SettingsStore
extends RefCounted
## Persistent local user settings backed by Godot's ConfigFile (user://settings.cfg).
## Gate-1 compliant: uses ConfigFile only (no FileAccess/DirAccess).

const PATH := "user://settings.cfg"
const SHADOW_QUALITIES := ["low", "medium", "high"]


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
		"voice_volume": 0.9,
		"voice_sensitivity": 1.0,
		"voice_input": "",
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
	out["voice_volume"] = clampf(float(d.get("voice_volume", out["voice_volume"])), 0.0, 1.5)
	out["voice_sensitivity"] = clampf(float(d.get("voice_sensitivity", out["voice_sensitivity"])), 0.25, 4.0)
	out["voice_input"] = str(d.get("voice_input", out["voice_input"])).substr(0, 120)
	return out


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
