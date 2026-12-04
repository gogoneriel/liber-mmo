extends SceneTree
## Headless exporter for the per-mesh `*_clips.tres` sidecar
## (docs/design/classes.md): loads an imported GLB scene, takes the
## AnimationPlayer's default library and saves a duplicate as a
## AnimationLibrary resource. The pawn attaches that library when the
## imported player has no clips (scripts/player.gd _attach_clips).
##
## Usage (from the project root, after --import):
##   godot --headless -s tools/export_clips.gd <scene.glb> <out_clips.tres>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("usage: export_clips.gd <scene.glb> <out_clips.tres>")
		quit(1)
		return
	var scene_path := String(args[0])
	var out_path := String(args[1])
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("cannot load scene %s" % scene_path)
		quit(1)
		return
	var instance := packed.instantiate()
	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		push_error("no AnimationPlayer in %s" % scene_path)
		quit(1)
		return
	if player.get_animation_library("").get_animation_list().is_empty():
		push_error("imported player has no clips in %s" % scene_path)
		quit(1)
		return
	var lib := player.get_animation_library("").duplicate(true) as AnimationLibrary
	var err := ResourceSaver.save(lib, out_path)
	if err != OK:
		push_error("cannot save %s (err %d)" % [out_path, err])
		quit(1)
		return
	var names: Array = []
	for clip in lib.get_animation_list():
		names.append(str(clip))
	print("export_clips: saved %d clips %s -> %s" % [names.size(), str(names), out_path])
	quit(0)
