extends SceneTree
## Windowed 3D showcase for -1500 Netheriel Tower mob tiers (liber-play visual gate).
## Lives strictly under tools/ so gameplay code (scripts/, scenes/) stays untouched.
##
## Usage:
##   "$GODOT" --display-driver x11 --resolution 1600x900 --position 40,40 \
##     --path /home/lendario/liber-mmo --script tools/preview_mob_tier.gd -- --tier=1
##
## Optional flags:
##   --tier=<1..6>        Load the predefined roster for that floor tier.
##   --glbs=a.glb,b.glb   Comma-separated res:// paths to inspect directly.
##   --clip=<name>        Play a clip (e.g. strike, idle) on every model that has it.
##   --seek=<float>       Pause the clip at this second (negative = live playback).
##   --seconds=<float>    Auto-quit after N seconds (default 0 = stay open until killed).

const TIERS := {
	"1": [
		{"code": "mine_warchief", "label": "Mine Warchief (Boss)", "path": "res://assets/tower/mobs/mine_warchief/MineWarchief.glb", "scale": 2.9},
		{"code": "mine_raider", "label": "Mine Raider", "path": "res://assets/tower/mobs/mine_raider/MineRaider.glb", "scale": 2.2},
		{"code": "mine_goblin", "label": "Mine Goblin", "path": "res://assets/tower/mobs/mine_goblin/MineGoblin.glb", "scale": 1.65},
		{"code": "mine_ogre", "label": "Mine Ogre", "path": "res://assets/tower/mobs/mine_ogre/MineOgre.glb", "scale": 2.6},
	],
	"2": [
		{"code": "ward_treant", "label": "Ward Treant (Boss)", "path": "res://assets/tower/mobs/ward_treant/WardTreant.glb", "scale": 3.1},
		{"code": "ward_blade", "label": "Ward Blade", "path": "res://assets/tower/mobs/ward_blade/WardBlade.glb", "scale": 2.25},
		{"code": "ward_sentinel", "label": "Ward Sentinel", "path": "res://assets/tower/mobs/ward_sentinel/WardSentinel.glb", "scale": 2.15},
		{"code": "ward_archer", "label": "Ward Archer", "path": "res://assets/tower/mobs/ward_archer/WardArcher.glb", "scale": 2.15},
		{"code": "ward_hound", "label": "Ward Hound (Quad)", "path": "res://assets/tower/mobs/ward_hound/WardHound.glb", "scale": 1.6},
	],
	"3": [
		{"code": "forge_colossus", "label": "Forge Colossus (Boss)", "path": "res://assets/tower/mobs/forge_colossus/ForgeColossus.glb", "scale": 3.1},
		{"code": "forge_stitched", "label": "Forge Stitched", "path": "res://assets/tower/mobs/forge_stitched/ForgeStitched.glb", "scale": 2.35},
		{"code": "forge_artificer", "label": "Forge Artificer", "path": "res://assets/tower/mobs/forge_artificer/ForgeArtificer.glb", "scale": 2.15},
		{"code": "forge_clay_golem", "label": "Forge Clay Golem", "path": "res://assets/tower/mobs/forge_clay_golem/ForgeClayGolem.glb", "scale": 2.45},
	],
	"4": [
		{"code": "breach_maw", "label": "Breach Maw (Boss)", "path": "res://assets/tower/mobs/breach_maw/BreachMaw.glb", "scale": 3.0},
		{"code": "breach_flayer", "label": "Breach Flayer", "path": "res://assets/tower/mobs/breach_flayer/BreachFlayer.glb", "scale": 2.2},
		{"code": "breach_hulk", "label": "Breach Hulk", "path": "res://assets/tower/mobs/breach_hulk/BreachHulk.glb", "scale": 2.5},
	],
	"5": [
		{"code": "vault_maw_colossus", "label": "Vault Maw Colossus (Boss)", "path": "res://assets/tower/mobs/vault_maw_colossus/VaultMawColossus.glb", "scale": 3.2},
		{"code": "vault_hammerer", "label": "Vault Hammerer", "path": "res://assets/tower/mobs/vault_hammerer/VaultHammerer.glb", "scale": 2.4},
		{"code": "vault_automaton", "label": "Vault Automaton", "path": "res://assets/tower/mobs/vault_automaton/VaultAutomaton.glb", "scale": 2.2},
	],
	"6": [
		{"code": "sanctum_horror", "label": "Sanctum Horror (Boss)", "path": "res://assets/tower/mobs/sanctum_horror/SanctumHorror.glb", "scale": 3.2},
		{"code": "sanctum_arcanist", "label": "Sanctum Arcanist", "path": "res://assets/tower/mobs/sanctum_arcanist/SanctumArcanist.glb", "scale": 2.25},
		{"code": "sanctum_fiend", "label": "Sanctum Fiend", "path": "res://assets/tower/mobs/sanctum_fiend/SanctumFiend.glb", "scale": 2.4},
		{"code": "sanctum_shade", "label": "Sanctum Shade", "path": "res://assets/tower/mobs/sanctum_shade/SanctumShade.glb", "scale": 2.2},
	],
}

const REF_WARRIOR := "res://assets/characters/warrior/Warrior.glb"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var tier := "1"
	var custom_glbs: Array = []
	var max_seconds := 0.0
	var clip_name := ""
	var seek_sec := -1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tier="):
			tier = arg.substr(7)
		elif arg.begins_with("--glbs="):
			for p in arg.substr(7).split(",", false):
				custom_glbs.append({"code": p.get_file().get_basename(), "label": p.get_file().get_basename(), "path": p, "scale": 2.2})
		elif arg.begins_with("--clip="):
			clip_name = arg.substr(7)
		elif arg.begins_with("--seek="):
			seek_sec = float(arg.substr(7))
		elif arg.begins_with("--seconds="):
			max_seconds = float(arg.substr(10))

	DisplayServer.window_set_title("LiberEther MMO — Tier %s Mob Preview" % tier)

	var entries: Array = custom_glbs if not custom_glbs.is_empty() else TIERS.get(tier, TIERS["1"])
	var root := Node3D.new()
	root.name = "TierShowcase"
	get_root().add_child(root)

	_build_stage(root, entries.size() + 1)

	# Far-left scale reference: shipped Warrior class body (2.2 m).
	var all_entries: Array = [
		{"code": "ref_warrior", "label": "Ref: Warrior (2.2m)", "path": REF_WARRIOR, "scale": 2.2}
	]
	all_entries.append_array(entries)

	var spacing := 2.65
	var total_width := float(all_entries.size() - 1) * spacing
	var start_x := -total_width * 0.5

	for i in range(all_entries.size()):
		var item: Dictionary = all_entries[i]
		var x_pos := start_x + float(i) * spacing
		_place_model(root, item, x_pos, clip_name, seek_sec)

	var cam := Camera3D.new()
	var dist := maxf(7.5, total_width * 0.78 + 3.2)
	cam.position = Vector3(0.0, 2.35, dist)
	cam.fov = 38.0
	root.add_child(cam)
	cam.look_at(Vector3(0.0, 1.35, 0.0), Vector3.UP)
	cam.make_current()

	_add_banner(tier, entries.size(), clip_name, seek_sec)

	print("PREVIEW_READY tier=%s count=%d" % [tier, entries.size()])
	if max_seconds > 0.0:
		await create_timer(max_seconds).timeout
		quit(0)


func _build_stage(parent: Node3D, count: int) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.12, 0.15, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.54, 0.62, 1.0)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.88)
	key.light_energy = 1.5
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-34.0, 26.0, 0.0)
	parent.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.72, 0.84, 1.0)
	fill.light_energy = 0.6
	fill.rotation_degrees = Vector3(-18.0, -48.0, 0.0)
	parent.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.95, 0.88, 0.72)
	rim.light_energy = 0.75
	rim.rotation_degrees = Vector3(-22.0, 160.0, 0.0)
	parent.add_child(rim)

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(maxf(18.0, float(count) * 3.5), 0.2, 10.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.20, 0.21, 0.24)
	floor_mat.roughness = 0.88
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	floor_node.position = Vector3(0.0, -0.1, 0.0)
	parent.add_child(floor_node)


func _place_model(
	parent: Node3D, item: Dictionary, x_pos: float, clip_name: String, seek_sec: float
) -> void:
	var path: String = str(item.get("path", ""))
	var code: String = str(item.get("code", ""))
	var label_text: String = str(item.get("label", code))
	var target_scale: float = float(item.get("scale", 2.2))

	var holder := Node3D.new()
	holder.name = code
	holder.position = Vector3(x_pos, 0.0, 0.0)
	parent.add_child(holder)

	var res = ResourceLoader.load(path)
	if res == null or not (res is PackedScene):
		push_error("Missing or invalid GLB: %s" % path)
		_add_label(holder, "%s\n[MISSING]" % label_text, 1.5, Color(1.0, 0.4, 0.4))
		return

	var inst: Node3D = (res as PackedScene).instantiate()
	holder.add_child(inst)

	# Tripo rigs face +X; yaw -90 deg (same convention as scripts/player.gd) so they face +Z camera.
	var bounds_raw := _compute_aabb(inst)
	var raw_h := maxf(bounds_raw.size.y, 0.001)
	var norm_scale := target_scale / raw_h if raw_h > 0.01 else target_scale
	inst.scale = Vector3.ONE * norm_scale
	# Face camera (+Z): Tripo models face +X -> rotate -PI/2 around Y faces +Z.
	inst.rotation.y = -PI * 0.5
	# Ground feet at Y=0.
	inst.position.y = -bounds_raw.position.y * norm_scale

	var active_clip := ""
	if not clip_name.is_empty():
		active_clip = _apply_clip(inst, path, clip_name, seek_sec)

	var stats := _inspect_node(inst)
	print(
		"MOB code=%s raw_h=%.3f min_y=%.3f scaled_h=%.2f bones=%d meshes=%d clip=%s"
		% [
			code,
			raw_h,
			bounds_raw.position.y,
			raw_h * norm_scale,
			stats["bones"],
			stats["meshes"],
			active_clip if not active_clip.is_empty() else "rest",
		]
	)

	var caption := "%s\nbones:%d | raw:%.2fu" % [label_text, stats["bones"], raw_h]
	if not active_clip.is_empty():
		caption += " | %s" % active_clip
	_add_label(holder, caption, raw_h * norm_scale + 0.35, Color(0.95, 0.92, 0.82))


func _apply_clip(inst: Node3D, glb_path: String, clip_name: String, seek_sec: float) -> String:
	var player := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return ""
	var sidecar := "%s_clips.tres" % glb_path.get_basename()
	if ResourceLoader.exists(sidecar):
		var lib := ResourceLoader.load(sidecar) as AnimationLibrary
		if lib != null:
			if player.has_animation_library(""):
				player.remove_animation_library("")
			player.add_animation_library("", lib.duplicate(true))
	var chosen := ""
	for candidate in player.get_animation_list():
		var name_s := str(candidate)
		if name_s == clip_name or name_s.to_lower().ends_with(clip_name.to_lower()):
			chosen = name_s
			break
	if chosen.is_empty():
		return ""
	player.play(chosen)
	if seek_sec >= 0.0:
		var anim := player.get_animation(chosen)
		var t := clampf(seek_sec, 0.0, anim.length if anim != null else seek_sec)
		player.seek(t, true)
		player.pause()
	return chosen


func _add_label(parent: Node3D, text: String, y: float, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, y, 0.0)
	lbl.pixel_size = 0.0045
	lbl.font_size = 42
	lbl.modulate = color
	lbl.outline_size = 10
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(lbl)


func _add_banner(tier: String, mob_count: int, clip_name: String, seek_sec: float) -> void:
	var layer := CanvasLayer.new()
	get_root().add_child(layer)
	var lbl := Label.new()
	var suffix := ""
	if not clip_name.is_empty():
		suffix = " | clip=%s" % clip_name
		if seek_sec >= 0.0:
			suffix += " @%.2fs" % seek_sec
	lbl.text = (
		"LiberEther MMO — -1500 Netheriel Tower Mob Preview | Tier %s (%d meshes + Warrior 2.2m ref)%s"
		% [tier, mob_count, suffix]
	)
	lbl.position = Vector2(20, 16)
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.80))
	layer.add_child(lbl)


func _inspect_node(node: Node) -> Dictionary:
	var res := {"bones": 0, "meshes": 0}
	if node is Skeleton3D:
		res["bones"] += (node as Skeleton3D).get_bone_count()
	elif node is MeshInstance3D:
		res["meshes"] += 1
	for child in node.get_children():
		var sub := _inspect_node(child)
		res["bones"] += sub["bones"]
		res["meshes"] += sub["meshes"]
	return res


func _compute_aabb(root: Node3D) -> AABB:
	var first := true
	var acc := AABB()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local_aabb := mi.mesh.get_aabb()
				var xf := _relative_xf(mi, root)
				var transformed := xf * local_aabb
				if first:
					acc = transformed
					first = false
				else:
					acc = acc.merge(transformed)
		for c in n.get_children():
			stack.append(c)
	return acc


func _relative_xf(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
