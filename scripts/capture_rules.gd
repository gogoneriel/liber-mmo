class_name CaptureRules
extends RefCounted
## Pure ffmpeg command lines for the local screen recorder. The same lines run
## on Windows and Linux: audio and video each go to their own ffmpeg through a
## stdin pipe (no named pipes, no dd, no shell), then one more ffmpeg joins
## them. No scene tree, no disk, no process.

const FPS := 30
const WIDTH := 1920
const HEIGHT := 1080
const TMP_VIDEO := "liber-capture-video.tmp.mp4"
const TMP_AUDIO := "liber-capture-audio.tmp.wav"


## Video from raw RGB frames on stdin. With sound the result is a temporary
## video-only file that `mux_args` joins with the audio.
static func video_args(out_path: String) -> PackedStringArray:
	return PackedStringArray([
		"-y", "-loglevel", "quiet",
		"-thread_queue_size", "8",
		"-f", "rawvideo", "-pix_fmt", "rgb24",
		"-s", "%dx%d" % [WIDTH, HEIGHT],
		"-r", str(FPS),
		"-i", "pipe:0",
		"-c:v", "libx264", "-preset", "ultrafast", "-tune", "zerolatency",
		"-pix_fmt", "yuv420p", "-movflags", "+faststart",
		out_path,
	])


## Interleaved s16le stereo from stdin into a WAV file.
static func audio_args(sample_rate: int, out_path: String) -> PackedStringArray:
	return PackedStringArray([
		"-y", "-loglevel", "quiet",
		"-f", "s16le", "-ar", str(sample_rate), "-ac", "2",
		"-i", "pipe:0",
		"-c:a", "pcm_s16le",
		out_path,
	])


## Copy the video, encode the audio, stop at the shorter one.
static func mux_args(video_path: String, audio_path: String, out_path: String) -> PackedStringArray:
	return PackedStringArray([
		"-y", "-loglevel", "quiet",
		"-i", video_path,
		"-i", audio_path,
		"-map", "0:v:0", "-map", "1:a:0",
		"-c:v", "copy", "-c:a", "aac", "-b:a", "160k",
		"-shortest", "-movflags", "+faststart",
		out_path,
	])


## Overwrite a temporary file with a few silent milliseconds so a long clip
## does not keep its disk space. The extension picks the container.
static func shrink_args(path: String) -> PackedStringArray:
	return PackedStringArray([
		"-y", "-loglevel", "quiet",
		"-f", "lavfi", "-i", "anullsrc=r=8000:cl=mono",
		"-t", "0.05",
		path,
	])


## Reads the file back: exits 0 only for a readable, non-empty media file.
static func probe_args(path: String) -> PackedStringArray:
	return PackedStringArray(["-v", "error", "-i", path, "-t", "0.1", "-f", "null", "-"])


## Commands that exist only on one OS must never appear in a capture line.
const POSIX_ONLY := ["mkfifo", "dd", "rm", "test", "/usr/bin/test", "/bin/sh", "cmd", "del"]


static func uses_posix_only(args: PackedStringArray) -> bool:
	for a in args:
		if POSIX_ONLY.has(a):
			return true
	return false
