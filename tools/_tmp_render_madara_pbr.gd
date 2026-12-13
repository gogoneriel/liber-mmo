extends SceneTree
func _initialize() -> void:
	RenderingServer.set_default_clear_color(Color(0.08, 0.08, 0.10))
	var root := get_root()
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.08, 0.10)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.6)
	e.ambient_light_energy = 0.9
	env.environment = e
	world.add_child(env)
	var light := DirectionalLight3D.new()
	light.light_energy = 1.6
	light.rotation_degrees = Vector3(-40, 25, 0)
	world.add_child(light)
	var packed := load("res://assets/characters/heads/male_6.glb") as PackedScene
	var inst := packed.instantiate()
	world.add_child(inst)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null: continue
		for si in range(mesh.get_surface_count()):
			var mat := mesh.surface_get_material(si)
			var std := StandardMaterial3D.new()
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				std.albedo_texture = bm.albedo_texture
				std.normal_enabled = bm.normal_texture != null
				std.normal_texture = bm.normal_texture
			std.vertex_color_use_as_albedo = false
			std.cull_mode = BaseMaterial3D.CULL_DISABLED  # show cavity walls too
			(mi as MeshInstance3D).set_surface_override_material(si, std)
	var cam := Camera3D.new()
	cam.fov = 28.0
	cam.near = 0.01
	world.add_child(cam)
	# High front camera looking slightly DOWN at the face so chin is visible if present
	cam.look_at_from_position(Vector3(0.015, 0.05, 0.38), Vector3(0.015, -0.02, 0.02), Vector3.UP)
	cam.current = true
	await process_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("build/audit/madara_pbr_front.png")
	# lower 3/4 looking at chin
	cam.look_at_from_position(Vector3(0.18, 0.04, 0.34), Vector3(0.015, -0.025, 0.02), Vector3.UP)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("build/audit/madara_pbr_34.png")
	print("saved looking-down views")
	quit()
