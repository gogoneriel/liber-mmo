extends RefCounted
## Unit tests for CaptureRules: the ffmpeg lines must be OS-neutral.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var v := CaptureRules.video_args("out.mp4")
	var a := CaptureRules.audio_args(48000, "a.wav")
	var m := CaptureRules.mux_args("v.mp4", "a.wav", "out.mp4")
	var s := CaptureRules.shrink_args("a.wav")
	var p := CaptureRules.probe_args("out.mp4")
	for pair in [["video", v], ["audio", a], ["mux", m], ["shrink", s], ["probe", p]]:
		if CaptureRules.uses_posix_only(pair[1]):
			failures.append("%s line uses a one-OS command" % pair[0])
		for arg in pair[1]:
			if str(arg).begins_with("/"):
				failures.append("%s line has an absolute POSIX path %s" % [pair[0], arg])
	if v.find("pipe:0") < 0 or a.find("pipe:0") < 0:
		failures.append("video and audio come from stdin")
	if v[v.size() - 1] != "out.mp4" or a[a.size() - 1] != "a.wav":
		failures.append("output path is last")
	if not "-shortest" in m or m.find("copy") < 0:
		failures.append("mux copies video and stops at the shorter stream")
	if not CaptureRules.uses_posix_only(PackedStringArray(["mkfifo", "x"])):
		failures.append("the guard must catch mkfifo")
	if "%dx%d" % [CaptureRules.WIDTH, CaptureRules.HEIGHT] != "1920x1080":
		failures.append("Full HD frame size")
	return {"pass": failures.is_empty(), "failures": failures}
