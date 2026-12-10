extends SceneTree
## Renders contact sheets of all 12 Tripo head GLBs (build/audit/heads_sheet.png)
## and all 6 class bodies with Helmet hidden (build/audit/bodies_neck_sheet.png)
## so we can inspect every head sculpt, neck taper, and Body/Helmet cut.

const CELL := Vector2i(320, 360)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("build/audit")
	call_deferred("_run")


func _run() -> void:
	await _render_heads_sheet()
	await _render_bodies_sheet()
	quit(0)


func _make_vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = CELL
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.12, 0.16, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.48, 0.55, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.90)
	key.light_energy = 1.35
	key.rotation_degrees = Vector3(-28.0, 34.0, 0.0)
	vp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.75, 0.84, 1.0)
	fill.light_energy = 0.55
	fill.rotation_degrees = Vector3(-15.0, -45.0, 0.0)
	vp.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.92, 0.80)
	rim.light_energy = 0.65
	rim.rotation_degrees = Vector3(-20.0, 155.0, 0.0)
	vp.add_child(rim)

	return vp


func _render_heads_sheet() -> void:
	var vp := _make_vp()
	var cam := Camera3D.new()
	cam.fov = 34.0
	vp.add_child(cam)

	var holder := Node3D.new()
	vp.add_child(holder)

	# 6 columns (faces 0..5), 4 rows: male front, male 3/4, female front, female 3/4
	var sheet := Image.create(CELL.x * 6, CELL.y * 4, false, Image.FORMAT_RGBA8)
	var rows := [
		{"gender": "male", "yaw": 0.0},
		{"gender": "male", "yaw": 0.52},
		{"gender": "female", "yaw": 0.0},
		{"gender": "female", "yaw": 0.52},
	]
	for r in range(rows.size()):
		var g: String = rows[r]["gender"]
		var yaw: float = rows[r]["yaw"]
		for f in range(6):
			for c in holder.get_children():
				holder.remove_child(c)
				c.queue_free()
			var path := "res://assets/characters/heads/%s_%d.glb" % [g, f]
			if ResourceLoader.exists(path):
				var packed := load(path) as PackedScene
				if packed != null:
					var inst := packed.instantiate()
					inst.rotation.y = yaw
					holder.add_child(inst)
			cam.look_at_from_position(Vector3(0.0, 0.002, 0.30), Vector3(0.0, 0.0, 0.0), Vector3.UP)
			await process_frame
			await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(f * CELL.x, r * CELL.y))
	sheet.save_png("build/audit/heads_sheet.png")
	vp.queue_free()
	print("saved build/audit/heads_sheet.png")


func _render_bodies_sheet() -> void:
	var vp := _make_vp()
	var cam := Camera3D.new()
	cam.fov = 34.0
	vp.add_child(cam)

	var holder := Node3D.new()
	vp.add_child(holder)

	var classes := [
		["paladin", "res://assets/characters/paladin/Paladin.glb", "male"],
		["warrior", "res://assets/characters/warrior/Warrior.glb", "male"],
		["assassin", "res://assets/characters/assassin/Assassin.glb", "female"],
		["archer", "res://assets/characters/archer/Archer.glb", "female"],
		["white_mage", "res://assets/characters/white_mage/WhiteMage.glb", "female"],
		["black_mage", "res://assets/characters/black_mage/BlackMage.glb", "male"],
	]
	# 6 columns = classes, 2 rows: row 0 = Helmet hidden (bare Body neck opening), row 1 = Helmet ON
	var sheet := Image.create(CELL.x * 6, CELL.y * 2, false, Image.FORMAT_RGBA8)
	for ci in range(classes.size()):
		var scene_path: String = classes[ci][1]
		for r in range(2):
			for c in holder.get_children():
				holder.remove_child(c)
				c.queue_free()
			var packed := load(scene_path) as PackedScene
			if packed != null:
				var inst := packed.instantiate()
				inst.rotation.y = -PI / 2.0
				inst.scale = Vector3(2.2, 2.2, 2.2)
				holder.add_child(inst)
				for mi in inst.find_children("*", "MeshInstance3D", true, false):
					if str(mi.name) == "Helmet":
						mi.visible = (r == 1)
			cam.look_at_from_position(Vector3(0.0, 1.92, 1.05), Vector3(0.0, 1.84, 0.0), Vector3.UP)
			await process_frame
			await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(ci * CELL.x, r * CELL.y))
	sheet.save_png("build/audit/bodies_neck_sheet.png")
	vp.queue_free()
	print("saved build/audit/bodies_neck_sheet.png")
