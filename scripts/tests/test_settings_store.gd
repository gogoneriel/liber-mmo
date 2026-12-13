extends RefCounted
## Unit tests for SettingsStore capture, long-recording, mic-mix, and webcam
## fields plus five-language copy coverage.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var def := SettingsStore.defaults()
	if int(def["record_max_sec"]) != 300:
		failures.append("default record_max_sec is %s (expected 300)" % str(def["record_max_sec"]))
	if not bool(def["show_rec_indicator"]):
		failures.append("default show_rec_indicator should be true")
	if bool(def["record_mic"]):
		failures.append("default record_mic should be false")
	if bool(def["webcam_enabled"]):
		failures.append("default webcam_enabled should be false")
	if str(def["webcam_shape"]) != "rect":
		failures.append("default webcam_shape is %s" % str(def["webcam_shape"]))
	if str(def["webcam_size"]) != "medium":
		failures.append("default webcam_size is %s" % str(def["webcam_size"]))
	if not bool(def["webcam_mirror"]):
		failures.append("default webcam_mirror should be true")

	for dur in [60, 180, 300, 600]:
		var s := SettingsStore.sanitize({"record_max_sec": dur})
		if int(s["record_max_sec"]) != dur:
			failures.append("valid duration %d was rejected: %s" % [dur, str(s["record_max_sec"])])

	var bad := SettingsStore.sanitize({
		"record_max_sec": 9999,
		"webcam_shape": "triangle",
		"webcam_size": "huge",
		"webcam_device": "x".repeat(200),
		"record_mic": true,
		"show_rec_indicator": false,
		"webcam_enabled": true,
		"webcam_mirror": false,
	})
	if int(bad["record_max_sec"]) != 300:
		failures.append("invalid record_max_sec should fall back to 300, got %s" % str(bad["record_max_sec"]))
	if str(bad["webcam_shape"]) != "rect":
		failures.append("invalid webcam_shape should fall back to rect, got %s" % str(bad["webcam_shape"]))
	if str(bad["webcam_size"]) != "medium":
		failures.append("invalid webcam_size should fall back to medium, got %s" % str(bad["webcam_size"]))
	if str(bad["webcam_device"]).length() != 120:
		failures.append("webcam_device was not capped at 120 chars")
	if not bool(bad["record_mic"]) or bool(bad["show_rec_indicator"]) or not bool(bad["webcam_enabled"]) or bool(bad["webcam_mirror"]):
		failures.append("boolean capture/webcam fields did not round-trip")

	var valid := SettingsStore.sanitize({
		"record_max_sec": 600,
		"webcam_shape": "CIRCLE",
		"webcam_size": "Large",
	})
	if int(valid["record_max_sec"]) != 600 or str(valid["webcam_shape"]) != "circle" or str(valid["webcam_size"]) != "large":
		failures.append("valid capture/webcam fields failed normalization")

	var keys := [
		"cfg_tab_capture", "cfg_capture_rec_section", "cfg_capture_cam_section",
		"cfg_record_duration", "cfg_show_rec_indicator", "cfg_record_mic",
		"cfg_webcam_enabled", "cfg_webcam_device", "cfg_webcam_none", "cfg_webcam_refresh",
		"cfg_webcam_shape", "cfg_webcam_rect", "cfg_webcam_circle",
		"cfg_webcam_size", "cfg_webcam_small", "cfg_webcam_medium", "cfg_webcam_large",
		"cfg_webcam_mirror", "cfg_key_camera",
		"cap_cam", "cap_rec_badge", "cap_finalizing", "cap_saved_limit", "cap_no_camera",
	]
	for code in Locale.CODES:
		for key in keys:
			if Locale.line(code, key).is_empty():
				failures.append("%s missing locale key %s" % [code, key])
		var lim := Locale.line(code, "cap_saved_limit")
		if not lim.contains("%d") or not lim.contains("%s") or lim.find("%d") > lim.find("%s"):
			failures.append("%s cap_saved_limit must format minutes then filename" % code)

	return {"pass": failures.is_empty(), "failures": failures}
