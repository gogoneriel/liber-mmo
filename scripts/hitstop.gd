class_name Hitstop
extends RefCounted
## A brief slow-motion beat on crits, kills and ultimates. Local only: a
## dedicated server never runs it, and the server's simulation clock is
## untouched. Headless and autotest runs skip it so the locked scenario
## rows keep their timing.

const TIME_SCALE := 0.15

static var _active := false


static func trigger(seconds: float) -> void:
	if seconds <= 0.0 or _active:
		return
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var mp: MultiplayerAPI = tree.root.multiplayer
	if Game.is_server and mp != null and mp.has_multiplayer_peer() and mp.is_server():
		return
	_active = true
	Engine.time_scale = TIME_SCALE
	# The restore timer ignores the slowed scale, so the beat is real time.
	var timer := tree.create_timer(seconds, true, false, true)
	timer.timeout.connect(_restore)


static func _restore() -> void:
	_active = false
	Engine.time_scale = 1.0
