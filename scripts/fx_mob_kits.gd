class_name FxMobKits
extends RefCounted
## Earthy, physical martial VFX for -1500 Netheril Lower Mines creature kits
## (Floors 1-5): iron slash arcs, ochre cavern dust, flying slate stone chunks,
## black-powder soot and fuse sparks, and warm bronze-crimson war-cry rings.
## Zero arcane purple or holy light; completely separate from FxLibrary.SKILLS
## so the 36-class-skill player contract stays untouched.

const SKILLS := [
	"goblin_lunge",
	"goblin_hamstring",
	"goblin_powder_toss",
	"orc_aggressive_rush",
	"orc_reckless_cleave",
	"ogre_greatclub_smash",
	"ogre_boulder_hurl",
	"orc_battle_cry",
	"warchief_sundering_cleave",
	"warchief_leap",
]

# Earthy Lower Mines material palette (no arcane purple / cyan / holy gold).
const IRON_CORE := Color(0.96, 0.90, 0.78)
const IRON_MID := Color(0.82, 0.68, 0.46)
const IRON_RIM := Color(0.42, 0.30, 0.18)
const DUST_LIGHT := Color(0.76, 0.62, 0.42)
const DUST_DARK := Color(0.46, 0.35, 0.22)
const STONE_COL := Color(0.44, 0.41, 0.38)
const SOOT_COL := Color(0.16, 0.14, 0.13)
const EMBER_CORE := Color(1.0, 0.82, 0.42)
const EMBER_MID := Color(0.95, 0.44, 0.14)
const WARCRY_CORE := Color(1.0, 0.78, 0.46)
const WARCRY_MID := Color(0.86, 0.30, 0.14)
const WARCRY_RIM := Color(0.44, 0.12, 0.06)


static func has_skill(key: String) -> bool:
	return SKILLS.has(key)


static func play_cast(_tree: SceneTree, world: Node, key: String, at: Vector3, yaw: float, ctx: Dictionary) -> void:
	var origin: Vector3 = ctx.get("origin", at)
	var target_pos: Vector3 = ctx.get("target_pos", at + Vector3(sin(yaw), 0.0, cos(yaw)) * 4.0)
	var radius := float(ctx.get("radius", 3.5))
	match key:
		"goblin_lunge":
			_cast_dash_strike(world, origin, target_pos, yaw, IRON_CORE, IRON_MID, IRON_RIM, 1.8, false)
		"goblin_hamstring":
			_cast_iron_sweep(world, at, yaw, maxf(radius, 2.8), IRON_CORE, IRON_MID, IRON_RIM, 0.42, false)
		"goblin_powder_toss":
			_cast_powder_toss(world, origin, target_pos, maxf(radius, 3.0))
		"orc_aggressive_rush":
			_cast_dash_strike(world, origin, target_pos, yaw, WARCRY_CORE, WARCRY_MID, IRON_RIM, 2.4, true)
		"orc_reckless_cleave":
			_cast_iron_sweep(world, at, yaw, maxf(radius, 3.4), WARCRY_CORE, IRON_MID, WARCRY_RIM, 1.05, true)
		"ogre_greatclub_smash":
			_cast_earth_slam(world, at, maxf(radius, 4.0), 10)
		"ogre_boulder_hurl":
			_cast_boulder_hurl(world, origin, target_pos, maxf(radius, 2.6))
		"orc_battle_cry":
			_cast_battle_cry(world, at, clampf(radius * 0.45, 4.2, 6.8))
		"warchief_sundering_cleave":
			_cast_iron_sweep(world, at, yaw, maxf(radius, 4.4), WARCRY_CORE, WARCRY_MID, WARCRY_RIM, 1.15, true)
		"warchief_leap":
			var land_pos: Vector3 = target_pos if bool(ctx.get("has_target", false)) else at
			_cast_earth_slam(world, land_pos, maxf(radius, 4.2), 14)


static func play_zone(_tree: SceneTree, world: Node, key: String, at: Vector3, radius: float, ctx: Dictionary) -> void:
	var dur := clampf(float(ctx.get("duration", 1.8)), 0.9, 3.5)
	match key:
		"goblin_powder_toss":
			_zone_soot_cloud(world, at, maxf(radius, 2.6), dur)
		"ogre_greatclub_smash", "warchief_leap", "ogre_boulder_hurl":
			_zone_cracked_earth(world, at, maxf(radius, 2.6), dur)
		_:
			_zone_dust_scuff(world, at, maxf(radius, 2.4), minf(dur, 1.6))


## Dash-stab / Orc Aggressive Rush: kicked-up ochre dust trail + heavy steel impact slash.
static func _cast_dash_strike(world: Node, from_pos: Vector3, to_pos: Vector3, yaw: float, core: Color, mid: Color, rim: Color, slash_r: float, heavy: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Dust puffs kicked up along the charge lane.
	var steps := 5 if heavy else 3
	for i in steps:
		var t := float(i) / float(maxi(1, steps - 1))
		var p := from_pos.lerp(to_pos, t)
		var puff := FxBuilders.make_burst_particles(
			DUST_LIGHT, 10 if heavy else 6, 1.2, 3.6, 0.45, -1.8, 70.0,
			0.14, 0.34 if heavy else 0.24, false, false, 1.1
		)
		puff.position = Vector3(p.x, 0.25, p.z)
		root.add_child(puff)
		puff.emitting = true
	# Steel crescent strike at destination.
	var blade_root := Node3D.new()
	blade_root.position = to_pos + Vector3(0.0, 1.05, 0.0)
	blade_root.rotation = Vector3(0.18 if heavy else -0.14, yaw, 0.36 if heavy else -0.25)
	root.add_child(blade_root)
	var blade := MeshInstance3D.new()
	blade.mesh = FxBuilders.crescent_mesh(0.55, slash_r, 2.6 if heavy else 2.2, 24)
	var smat := FxShaders.slash_material(core, mid, rim, 3.8 if heavy else 3.0, 0.0, 0.94)
	blade.material_override = smat
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_root.add_child(blade)
	var sparks := FxBuilders.make_burst_particles(
		EMBER_CORE, 18 if heavy else 12, 2.4, 6.2, 0.32, -5.5, 75.0,
		0.05, 0.13, true, true, 3.6
	)
	sparks.position = to_pos + Vector3(0.0, 1.0, 0.0)
	root.add_child(sparks)
	sparks.emitting = true
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(smat, "shader_parameter/progress", 1.0, 0.26)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.30)
	FxLibrary.admit(world, root, 0.65, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, to_pos + Vector3(0.0, 1.1, 0.0), mid, 2.4 if heavy else 1.8, 6.5, 0.22, FxLibrary.PRIO_SPARK)


## Wide iron weapon sweep (Hamstring low pickaxe hack, Reckless Cleave, Sundering Cleave).
static func _cast_iron_sweep(world: Node, at: Vector3, yaw: float, radius: float, core: Color, mid: Color, rim: Color, height_y: float, double_arc: bool) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0.0, height_y, 0.0)
	root.rotation = Vector3(0.08, yaw, 0.16)
	world.add_child(root)
	var arc := MeshInstance3D.new()
	arc.mesh = FxBuilders.crescent_mesh(radius * 0.30, radius * 0.98, 4.4 if double_arc else 3.2, 32)
	var smat := FxShaders.slash_material(core, mid, rim, 3.8 if double_arc else 3.1, 0.0, 0.95)
	arc.material_override = smat
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(smat, "shader_parameter/progress", 1.0, 0.32)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.36)
	tw.parallel().tween_property(root, "rotation:y", yaw + (1.4 if double_arc else 0.95), 0.30)
	if double_arc:
		var arc2 := MeshInstance3D.new()
		arc2.mesh = FxBuilders.crescent_mesh(radius * 0.42, radius * 0.86, 3.8, 28)
		arc2.rotation = Vector3(-0.18, 0.45, -0.22)
		var smat2 := FxShaders.slash_material(IRON_CORE, core, mid, 3.2, 0.0, 0.82)
		arc2.material_override = smat2
		arc2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(arc2)
		tw.parallel().tween_property(smat2, "shader_parameter/progress", 1.0, 0.34)
		tw.parallel().tween_property(smat2, "shader_parameter/alpha", 0.0, 0.38)
	var dust := FxBuilders.make_burst_particles(
		DUST_LIGHT, 20 if double_arc else 14, 2.0, 5.2, 0.48, -3.5, 85.0,
		0.12, 0.32, false, false, 1.1
	)
	dust.position = Vector3(0.0, -height_y + 0.2, 0.0)
	root.add_child(dust)
	dust.emitting = true
	var sparks := FxBuilders.make_burst_particles(
		EMBER_CORE, 20 if double_arc else 12, 2.6, 6.4, 0.34, -5.0, 85.0,
		0.05, 0.13, true, true, 3.8
	)
	root.add_child(sparks)
	sparks.emitting = true
	FxLibrary.admit(world, root, 0.65, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.1, 0.0), mid, 2.8 if double_arc else 1.8, 7.5, 0.24, FxLibrary.PRIO_SKILL)


## Goblin Blasting Powder: crude thrown black-powder pot -> dark soot cloud + orange fuse sparks.
static func _cast_powder_toss(world: Node, from_pos: Vector3, to_pos: Vector3, radius: float) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Thrown clay powder pot lobbed in a quick arc before detonating.
	var pot := MeshInstance3D.new()
	pot.mesh = FxBuilders.jagged_rock_mesh(0.24)
	pot.material_override = _opaque_earth_mat(Color(0.26, 0.22, 0.18), 0.92)
	pot.position = from_pos + Vector3(0.0, 1.25, 0.0)
	root.add_child(pot)
	var mid_pt := from_pos.lerp(to_pos, 0.5) + Vector3(0.0, 2.4, 0.0)
	var land_pt := to_pos + Vector3(0.0, 0.2, 0.0)
	var ptw := world.create_tween()
	ptw.tween_property(pot, "position", mid_pt, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ptw.tween_property(pot, "position", land_pt, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ptw.tween_callback(func () -> void:
		if is_instance_valid(pot):
			pot.visible = false)
	# Soot billow + ember burst at blast site.
	var soot := FxBuilders.make_burst_particles(
		SOOT_COL, 28, 1.4, 4.6, 0.95, 0.6, 90.0, 0.32, 0.72, false, false, 0.9
	)
	soot.position = to_pos + Vector3(0.0, 0.45, 0.0)
	root.add_child(soot)
	soot.emitting = true
	var embers := FxBuilders.make_burst_particles(
		EMBER_MID, 26, 3.2, 8.0, 0.52, -7.5, 85.0, 0.06, 0.16, true, true, 4.2
	)
	embers.position = to_pos + Vector3(0.0, 0.55, 0.0)
	root.add_child(embers)
	embers.emitting = true
	# Brief orange flash core (black powder pop, not magic glow).
	var flash := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius * 0.28
	sph.height = sph.radius * 2.0
	flash.mesh = sph
	flash.position = to_pos + Vector3(0.0, 0.55, 0.0)
	flash.material_override = FxBuilders.hdr_mat(EMBER_CORE, 0.88, 3.4)
	root.add_child(flash)
	var ftw := world.create_tween()
	ftw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ftw.tween_property(flash, "scale", Vector3.ONE * 2.2, 0.18)
	ftw.parallel().tween_property(flash, ^"material_override:albedo_color:a", 0.0, 0.22)
	FxLibrary.admit(world, root, 1.15, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, to_pos + Vector3(0.0, 0.9, 0.0), EMBER_MID, 3.6, 9.0, 0.28, FxLibrary.PRIO_SKILL)


## Ogre Greatclub Smash / Warchief Warlord's Leap: cracked cavern earth + flying rock chunks + dust wave.
static func _cast_earth_slam(world: Node, at: Vector3, radius: float, rock_count: int) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Cracked stone fissure star on the mine floor.
	var fissure := MeshInstance3D.new()
	fissure.mesh = FxBuilders.fissure_star_mesh(radius * 0.92, 7)
	fissure.position = Vector3(0.0, 0.05, 0.0)
	fissure.material_override = _opaque_earth_mat(Color(0.22, 0.17, 0.12), 0.96)
	fissure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fissure)
	# Expanding dusty ground shockwave ring.
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(radius * 0.55)
	ring.position = Vector3(0.0, 0.08, 0.0)
	var rmat := FxShaders.rune_ring_material(DUST_LIGHT, IRON_MID, DUST_DARK, 1.6, 0.85, false, 0.2)
	ring.material_override = rmat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var rtw := world.create_tween()
	rtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "scale", Vector3.ONE * 3.4, 0.42)
	rtw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.45)
	# Flying jagged cavern stone chunks tumbling outward.
	var rock_mat := _opaque_earth_mat(STONE_COL, 0.94)
	for i in rock_count:
		var ang := TAU * float(i) / float(rock_count) + float(i % 3) * 0.21
		var dist := radius * (0.45 + 0.45 * float((i * 7) % 5) / 4.0)
		var peak_h := 1.4 + 0.45 * float(i % 4)
		var chunk := MeshInstance3D.new()
		chunk.mesh = FxBuilders.jagged_rock_mesh(0.16 + 0.04 * float(i % 3))
		chunk.material_override = rock_mat
		chunk.position = Vector3(cos(ang) * 0.4, 0.25, sin(ang) * 0.4)
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(chunk)
		var mid_p := Vector3(cos(ang) * dist * 0.55, peak_h, sin(ang) * dist * 0.55)
		var end_p := Vector3(cos(ang) * dist, 0.12, sin(ang) * dist)
		var ctw := world.create_tween()
		ctw.tween_property(chunk, "position", mid_p, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ctw.parallel().tween_property(chunk, "rotation", Vector3(2.8, 3.4, 2.2), 0.52)
		ctw.tween_property(chunk, "position", end_p, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ctw.tween_property(chunk, "scale", Vector3.ONE * 0.02, 0.28)
	# Heavy ochre cavern dust billow.
	var dust := FxBuilders.make_burst_particles(
		DUST_LIGHT, 32, 2.6, 7.2, 0.72, -4.5, 85.0, 0.20, 0.54, false, false, 1.05
	)
	dust.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(dust)
	dust.emitting = true
	FxLibrary.admit(world, root, 1.25, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 0.9, 0.0), DUST_LIGHT, 2.2, 8.5, 0.26, FxLibrary.PRIO_SKILL)


## Cave Ogre Boulder Hurl: raw jagged cavern boulder flying in a heavy arc and shattering into rocks + dust.
static func _cast_boulder_hurl(world: Node, from_pos: Vector3, to_pos: Vector3, radius: float) -> void:
	var root := Node3D.new()
	world.add_child(root)
	var boulder := MeshInstance3D.new()
	boulder.mesh = FxBuilders.jagged_rock_mesh(0.56)
	boulder.material_override = _opaque_earth_mat(STONE_COL, 0.94)
	boulder.position = from_pos + Vector3(0.0, 1.9, 0.0)
	root.add_child(boulder)
	var mid_pt := from_pos.lerp(to_pos, 0.5) + Vector3(0.0, 3.1, 0.0)
	var land_pt := to_pos + Vector3(0.0, 0.35, 0.0)
	var btw := world.create_tween()
	btw.tween_property(boulder, "position", mid_pt, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	btw.parallel().tween_property(boulder, "rotation", Vector3(3.2, 2.4, 1.9), 0.32)
	btw.tween_property(boulder, "position", land_pt, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	btw.tween_property(boulder, "scale", Vector3.ONE * 0.05, 0.14)
	# Impact rock shards + dust cloud.
	var shard_mat := _opaque_earth_mat(Color(0.38, 0.35, 0.32), 0.95)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var shard := MeshInstance3D.new()
		shard.mesh = FxBuilders.jagged_rock_mesh(0.18)
		shard.material_override = shard_mat
		shard.position = to_pos + Vector3(0.0, 0.35, 0.0)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(shard)
		var out_p := to_pos + Vector3(cos(ang) * radius * 0.85, 0.12, sin(ang) * radius * 0.85)
		var peak_p := to_pos + Vector3(cos(ang) * radius * 0.45, 1.5, sin(ang) * radius * 0.45)
		var stw := world.create_tween()
		stw.tween_interval(0.24)
		stw.tween_property(shard, "position", peak_p, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.parallel().tween_property(shard, "rotation", Vector3(3.0, 2.0, 2.5), 0.40)
		stw.tween_property(shard, "position", out_p, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		stw.tween_property(shard, "scale", Vector3.ONE * 0.02, 0.22)
	var dust := FxBuilders.make_burst_particles(
		DUST_LIGHT, 26, 2.4, 6.4, 0.68, -4.0, 85.0, 0.18, 0.46, false, false, 1.05
	)
	dust.position = to_pos + Vector3(0.0, 0.3, 0.0)
	root.add_child(dust)
	dust.emitting = true
	FxLibrary.admit(world, root, 1.15, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, to_pos + Vector3(0.0, 0.8, 0.0), DUST_LIGHT, 2.0, 7.5, 0.24, FxLibrary.PRIO_SPARK)


## Orc Warchief Battle Cry: twin expanding warm bronze-crimson shockwaves + roaring dust ring.
static func _cast_battle_cry(world: Node, at: Vector3, radius: float) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	for wave in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(1.8)
		ring.position = Vector3(0.0, 0.14 + float(wave) * 0.55, 0.0)
		var rmat := FxShaders.rune_ring_material(WARCRY_CORE, WARCRY_MID, WARCRY_RIM, 2.8, 0.90, false, 0.35)
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		var wtw := world.create_tween()
		if wave > 0:
			wtw.tween_interval(0.16)
		wtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		wtw.tween_property(ring, "scale", Vector3.ONE * (radius * 1.15), 0.58)
		wtw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.62)
	var embers := FxBuilders.make_burst_particles(
		WARCRY_MID, 28, 2.8, 7.2, 0.65, 1.4, 85.0, 0.08, 0.20, true, true, 3.4
	)
	embers.position = Vector3(0.0, 1.5, 0.0)
	root.add_child(embers)
	embers.emitting = true
	var dust := FxBuilders.make_burst_particles(
		DUST_LIGHT, 22, 2.2, 5.8, 0.60, -2.0, 88.0, 0.18, 0.44, false, false, 1.05
	)
	dust.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(dust)
	dust.emitting = true
	FxLibrary.admit(world, root, 1.05, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), WARCRY_MID, 3.2, 10.0, 0.42, FxLibrary.PRIO_SKILL)


static func _zone_soot_cloud(world: Node, at: Vector3, radius: float, dur: float) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var cloud := FxBuilders.make_loop_particles(
		SOOT_COL, 26, 0.9, radius * 0.72, Vector3(0.0, 1.0, 0.0),
		0.4, 1.3, Vector3(0.0, 0.5, 0.0), 0.35, 0.78, false, false, 0.85
	)
	cloud.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(cloud)
	var sparks := FxBuilders.make_loop_particles(
		EMBER_MID, 10, 0.55, radius * 0.6, Vector3(0.0, 1.0, 0.0),
		0.6, 1.8, Vector3(0.0, -1.5, 0.0), 0.05, 0.12, true, true, 3.2
	)
	sparks.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(sparks)
	FxLibrary.admit(world, root, dur, FxLibrary.PRIO_ZONE)


static func _zone_cracked_earth(world: Node, at: Vector3, radius: float, dur: float) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var fissure := MeshInstance3D.new()
	fissure.mesh = FxBuilders.fissure_star_mesh(radius * 0.88, 6)
	fissure.position = Vector3(0.0, 0.04, 0.0)
	var fmat := _opaque_earth_mat(Color(0.24, 0.18, 0.13), 0.96)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fissure.material_override = fmat
	fissure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fissure)
	var tw := world.create_tween()
	tw.tween_interval(maxf(0.2, dur - 0.45))
	tw.tween_property(fmat, "albedo_color:a", 0.0, 0.45)
	FxLibrary.admit(world, root, dur, FxLibrary.PRIO_ZONE)


static func _zone_dust_scuff(world: Node, at: Vector3, radius: float, dur: float) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var scuff := MeshInstance3D.new()
	scuff.mesh = FxBuilders.ground_quad(radius * 1.4)
	scuff.position = Vector3(0.0, 0.05, 0.0)
	var smat := FxShaders.rune_ring_material(DUST_LIGHT, DUST_DARK, IRON_RIM, 1.1, 0.55, false, 0.1)
	scuff.material_override = smat
	scuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(scuff)
	var tw := world.create_tween()
	tw.tween_property(smat, "shader_parameter/alpha", 0.0, dur)
	FxLibrary.admit(world, root, dur + 0.1, FxLibrary.PRIO_ZONE)


static func _opaque_earth_mat(col: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = 0.05
	return m
