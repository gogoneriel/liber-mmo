extends SceneTree
## Windowed 3D showcase for all 12 Elemental Ethereum VFX GLBs.
## Lives under tools/ so gameplay code stays untouched.
##
## Usage:
##   "$GODOT" --display-driver x11 --resolution 1600x900 --position 40,40 \
##     --path /home/lendario/liber-mmo --script tools/preview_eth_vfx.gd -- --shot=/tmp/eth_vfx_gallery.png

const ROWS := [
	[
		{"name": "attack_fire", "label": "ATK: Fireball", "size": 2.0, "color": Color(1.0, 0.35, 0.08)},
		{"name": "attack_water", "label": "ATK: Water Wave", "size": 2.3, "color": Color(0.15, 0.65, 1.0)},
		{"name": "attack_earth", "label": "ATK: Earth Wave", "size": 1.9, "color": Color(0.75, 0.50, 0.18)},
		{"name": "attack_air", "label": "ATK: Air Tornado", "size": 3.0, "color": Color(0.45, 0.96, 0.85)},
	],
	[
		{"name": "combo_ice", "label": "COMBO: Ice (Air+Water)", "size": 2.4, "color": Color(0.55, 0.92, 1.0)},
		{"name": "combo_ooze", "label": "COMBO: Ooze (Water+Earth)", "size": 2.8, "color": Color(0.48, 0.72, 0.16)},
		{"name": "combo_magma", "label": "COMBO: Magma (Earth+Fire)", "size": 2.8, "color": Color(1.0, 0.32, 0.05)},
		{"name": "combo_ash", "label": "COMBO: Ash (Fire+Air)", "size": 2.3, "color": Color(0.65, 0.60, 0.56), "flat_ash": true},
	],
	[
		{"name": "buff_fire", "label": "BUFF: Fire (+DMG)", "size": 2.2, "color": Color(1.0, 0.38, 0.10)},
		{"name": "buff_water", "label": "BUFF: Water (+HP)", "size": 2.2, "color": Color(0.20, 0.72, 1.0)},
		{"name": "buff_earth", "label": "BUFF: Earth (+DEF)", "size": 2.2, "color": Color(0.80, 0.56, 0.22)},
		{"name": "buff_air", "label": "BUFF: Air (+CD/SPD)", "size": 2.2, "color": Color(0.52, 0.98, 0.88)},
	],
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var shot_path := "/tmp/eth_vfx_gallery.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.substr(7)

	DisplayServer.window_set_title("LiberEther MMO — 12 Elemental ETH VFX Gallery")
	var root := Node3D.new()
	root.name = "EthVfxShowcase"
	get_root().add_child(root)

	# Sky + sun + grass solo-field ground.
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.18, 0.30, 0.52)
	smat.sky_horizon_color = Color(0.52, 0.62, 0.76)
	sky.sky_material = smat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.glow_enabled = true
	env.glow_intensity = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.45
	sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(46.0, 34.0)
	ground.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.20, 0.30, 0.17)
	gmat.roughness = 0.92
	ground.material_override = gmat
	root.add_child(ground)

	# Warrior scale reference on far left.
	if ResourceLoader.exists("res://assets/characters/warrior/Warrior.glb"):
		var wscene := load("res://assets/characters/warrior/Warrior.glb") as PackedScene
		if wscene != null:
			var w := wscene.instantiate() as Node3D
			var b := _merged_aabb(w)
			if b.size.y > 0.01:
				var sc := 2.2 / b.size.y
				w.scale = Vector3.ONE * sc
				w.position = Vector3(-9.5, -b.position.y * sc, 0.0)
			root.add_child(w)

	var loaded := 0
	for r_idx in ROWS.size():
		var row: Array = ROWS[r_idx]
		var z := -4.8 + float(r_idx) * 4.8
		for c_idx in row.size():
			var item: Dictionary = row[c_idx]
			var x := -5.4 + float(c_idx) * 3.8
			var path := "res://assets/vfx/eth/%s.glb" % str(item["name"])
			if not ResourceLoader.exists(path):
				printerr("MISSING: " + path)
				continue
			var packed := load(path) as PackedScene
			if packed == null:
				printerr("FAILED LOAD: " + path)
				continue
			var inst := packed.instantiate() as Node3D
			var holder := Node3D.new()
			holder.position = Vector3(x, 0.0, z)
			holder.add_child(inst)
			var box := _merged_aabb(inst)
			if box.size.length() > 0.001:
				var max_dim := maxf(box.size.y, maxf(box.size.x, box.size.z))
				var sc := float(item["size"]) / maxf(0.01, max_dim)
				inst.scale = Vector3.ONE * sc
				var ctr := box.get_center() * sc
				inst.position = Vector3(-ctr.x, -box.position.y * sc, -ctr.z)
				if bool(item.get("flat_ash", false)):
					inst.rotation.z = PI * 0.5
					inst.position = Vector3(0.0, 1.35, 0.0)
			_apply_glow(inst, item["color"] as Color)
			root.add_child(holder)

			var lbl := Label3D.new()
			lbl.text = str(item["label"])
			lbl.position = Vector3(x, 0.08, z + 1.65)
			lbl.rotation_degrees = Vector3(-65.0, 0.0, 0.0)
			lbl.font_size = 44
			lbl.outline_size = 10
			lbl.modulate = Color(0.98, 0.96, 0.90)
			root.add_child(lbl)
			loaded += 1

	var cam := Camera3D.new()
	cam.fov = 44.0
	cam.position = Vector3(-0.6, 11.2, 14.5)
	root.add_child(cam)
	cam.look_at(Vector3(-0.3, 0.8, 0.2), Vector3.UP)
	cam.current = true

	for _i in 12:
		await process_frame
	var img := get_root().get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(shot_path)
		print("gallery: ok loaded=%d path=%s" % [loaded, shot_path])
	else:
		printerr("gallery: FAIL empty viewport image")
	quit(0 if loaded == 12 else 1)


static func _merged_aabb(node: Node3D) -> AABB:
	var found := false
	var box := AABB()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var a := mi.mesh.get_aabb()
				box = a if not found else box.merge(a)
				found = true
		for c in cur.get_children():
			stack.append(c)
	return box


static func _apply_glow(node: Node, tint: Color) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					if dup.albedo_texture != null:
						dup.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						dup.emission_texture = dup.albedo_texture
						dup.emission = Color.WHITE.lerp(tint, 0.25)
						dup.emission_energy_multiplier = 0.35
					else:
						dup.emission = tint
						dup.emission_energy_multiplier = 0.30
					mi.set_surface_override_material(s, dup)
		for c in cur.get_children():
			stack.append(c)
