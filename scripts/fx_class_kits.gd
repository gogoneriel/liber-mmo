class_name FxClassKits
extends RefCounted
## Bespoke multi-layer HDR VFX choreographies for all 36 class skills across
## Paladin, Warrior, Assassin, Archer, White Mage, and Black Mage, including
## evolution branch visual transformations and friend-or-foe hostile cues.

const SUPPORTED_SKILLS := [
	# Paladin
	"hook", "aegis", "blood_pact", "still_field", "sanctum", "blade_storm",
	# Warrior
	"charge", "war_stomp", "crushing_leap", "second_wind", "keen_edge", "unbreakable",
	# Assassin
	"shadow_blink", "vanish", "blinding_powder", "killer_instinct", "adrenaline", "shadow_clones",
	# Archer
	"pinning_shot", "arrow_rain", "backstep_volley", "fade", "explosive_trap", "predator",
	# White Mage
	"white_rain", "cure", "bastion", "zeal", "cleanse", "sanctuary",
	# Black Mage
	"mana_shield", "shrink", "slumber_mist", "dark_bolt", "black_rain", "meteor",
]


static func has_skill(key: String) -> bool:
	return SUPPORTED_SKILLS.has(key)


## ----------------------------------------------------------------- CAST -----
static func play_cast(tree: SceneTree, world: Node, key: String, at: Vector3, yaw: float, pal: Dictionary, ctx: Dictionary) -> void:
	var core: Color = pal["core"]
	var mid: Color = pal["mid"]
	var rim: Color = pal["rim"]
	var accent: Color = pal["accent"]
	var hostile := bool(ctx.get("hostile", false))
	var evo := str(ctx.get("evolution", ""))
	var origin: Vector3 = ctx.get("origin", at)
	var target_pos: Vector3 = ctx.get("target_pos", at + Vector3(sin(yaw), 0.0, cos(yaw)) * 5.0)
	var has_target := bool(ctx.get("has_target", false))

	match key:
		# ====================== PALADIN ======================
		"hook":
			var end_pt := target_pos if has_target else (at + Vector3(sin(yaw), 0.0, cos(yaw)) * 7.5)
			_cast_hook(world, at, end_pt, yaw, core, mid, rim, accent)
		"aegis":
			_cast_aegis(world, at, core, mid, rim, accent, evo == "reflect")
		"blood_pact":
			_cast_blood_pact(world, at, core, mid, rim, accent)
		"still_field":
			_cast_still_field(world, at, float(ctx.get("radius", 4.0)), core, mid, rim, hostile)
		"sanctum":
			_cast_sanctum(world, at, core, mid, rim, accent)
		"blade_storm":
			_cast_blade_storm(world, at, float(ctx.get("radius", 3.0)), core, mid, rim, accent, hostile)

		# ====================== WARRIOR ======================
		"charge":
			var from_pt := origin if origin.distance_to(at) > 0.4 else (at - Vector3(sin(yaw), 0.0, cos(yaw)) * 4.5)
			_cast_charge(world, from_pt, at, yaw, core, mid, rim, accent)
		"war_stomp":
			_cast_war_stomp(world, at, float(ctx.get("radius", 4.0)), core, mid, rim, accent, hostile)
		"crushing_leap":
			var leap_from := origin if origin.distance_to(at) > 0.4 else (at - Vector3(sin(yaw), 0.0, cos(yaw)) * 5.5)
			_cast_crushing_leap(world, leap_from, at, float(ctx.get("radius", 3.5)), core, mid, rim, accent, hostile)
		"second_wind":
			_cast_second_wind(world, at, core, mid, rim, accent)
		"keen_edge":
			_cast_keen_edge(world, at, yaw, core, mid, rim, accent)
		"unbreakable":
			_cast_unbreakable(world, at, float(ctx.get("radius", 6.0)), core, mid, rim, accent)

		# ====================== ASSASSIN ======================
		"shadow_blink":
			var blink_from := origin if origin.distance_to(at) > 0.4 else (at - Vector3(sin(yaw), 0.0, cos(yaw)) * 5.0)
			_cast_shadow_blink(world, blink_from, at, yaw, core, mid, rim, accent)
		"vanish":
			_cast_vanish(world, at, core, mid, rim, accent)
		"blinding_powder":
			var dust_at := origin if origin.distance_to(at) > 0.4 else at
			_cast_blinding_powder(world, dust_at, at, float(ctx.get("radius", 4.0)), core, mid, rim, hostile)
		"killer_instinct":
			_cast_killer_instinct(world, at, yaw, core, mid, rim, accent)
		"adrenaline":
			_cast_adrenaline(world, at, yaw, core, mid, rim, accent)
		"shadow_clones":
			_cast_shadow_clones(world, at, core, mid, rim, accent)

		# ====================== ARCHER ======================
		"pinning_shot":
			_cast_pinning_shot(world, at, yaw, core, mid, rim, accent)
		"arrow_rain":
			var rain_at := target_pos if has_target else (at + Vector3(sin(yaw), 0.0, cos(yaw)) * 8.0)
			_cast_arrow_rain(tree, world, at, rain_at, float(ctx.get("radius", 4.0)), core, mid, rim, accent, evo, hostile)
		"backstep_volley":
			var volley_from := origin if origin.distance_to(at) > 0.4 else at
			_cast_backstep_volley(world, volley_from, at, yaw, core, mid, rim, accent, evo)
		"fade":
			_cast_fade(world, at, core, mid, rim, accent)
		"explosive_trap":
			_cast_explosive_trap(world, at, float(ctx.get("radius", 3.0)), core, mid, rim, accent, hostile)
		"predator":
			_cast_predator(world, at, core, mid, rim, accent)

		# ====================== WHITE MAGE ======================
		"white_rain":
			var wr_at := target_pos if has_target else (at + Vector3(sin(yaw), 0.0, cos(yaw)) * 8.0)
			_cast_white_rain(tree, world, at, wr_at, float(ctx.get("radius", 3.0)), core, mid, rim, accent, evo == "stun", hostile)
		"cure":
			var ally_at := target_pos if has_target else at
			_cast_cure(world, at, ally_at, core, mid, rim, accent, evo == "area")
		"bastion":
			var bastion_at := target_pos if has_target else at
			_cast_bastion(world, at, bastion_at, core, mid, rim, accent, evo == "area")
		"zeal":
			_cast_zeal(world, at, yaw, core, mid, rim, accent)
		"cleanse":
			var clean_at := target_pos if has_target else at
			_cast_cleanse(world, at, clean_at, core, mid, rim, accent)
		"sanctuary":
			_cast_sanctuary(world, at, float(ctx.get("radius", 5.0)), core, mid, rim, accent, hostile)

		# ====================== BLACK MAGE ======================
		"mana_shield":
			_cast_mana_shield(world, at, core, mid, rim, accent)
		"shrink":
			var shrink_at := target_pos if has_target else (at + Vector3(sin(yaw), 0.0, cos(yaw)) * 8.0)
			_cast_shrink(world, at, shrink_at, core, mid, rim, accent, evo == "area")
		"slumber_mist":
			_cast_slumber_mist(world, at, float(ctx.get("radius", 4.0)), core, mid, rim, accent, hostile)
		"dark_bolt":
			_cast_dark_bolt(world, at, yaw, core, mid, rim, accent, evo)
		"black_rain":
			var br_at := target_pos if has_target else (at + Vector3(sin(yaw), 0.0, cos(yaw)) * 8.0)
			_cast_black_rain_cast(world, at, br_at, float(ctx.get("radius", 4.0)), core, mid, rim, accent, evo, hostile)
		"meteor":
			_cast_meteor_summon(world, at, core, mid, rim, accent)

		_:
			# Fallback for basic mage bolts or unknown keys.
			_muzzle_burst(world, at + Vector3(0.0, 1.2, 0.0), core, mid, 1.4, FxLibrary.PRIO_SPARK)


## ----------------------------------------------------------------- IMPACT ---
static func play_impact(tree: SceneTree, world: Node, key: String, at: Vector3, pal: Dictionary, ctx: Dictionary) -> void:
	var core: Color = pal["core"]
	var mid: Color = pal["mid"]
	var rim: Color = pal["rim"]
	var accent: Color = pal["accent"]
	var evo := str(ctx.get("evolution", ""))
	var is_ult := FxLibrary.is_ultimate(key)
	var prio := FxLibrary.PRIO_ULTIMATE if is_ult else FxLibrary.PRIO_SKILL

	match key:
		"crescent_cut":
			# Giant exploding twin-cross crimson slash on impact.
			var root := Node3D.new()
			root.position = at + Vector3(0.0, 1.0, 0.0)
			world.add_child(root)
			for i in 2:
				var slash := MeshInstance3D.new()
				slash.mesh = FxBuilders.crescent_mesh(0.8, 3.2, 2.8, 28)
				slash.rotation = Vector3(0.35 if i == 0 else -0.35, float(i) * PI * 0.5, 0.5 if i == 0 else -0.5)
				var smat := FxShaders.slash_material(core, mid, rim, 5.2, 0.0, 0.98)
				slash.material_override = smat
				root.add_child(slash)
				var st := world.create_tween()
				st.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				st.tween_property(slash, "scale", Vector3.ONE * 1.45, 0.34)
				st.parallel().tween_property(smat, "shader_parameter/progress", 1.2, 0.38)
				st.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.42)
			_spawn_shockwave(world, at, core, mid, rim, 3.8, 0.45, prio)
			_spawn_sparks(root, mid, 44, 4.0, 10.5, 0.52, -7.0, true, 5.0)
			FxLibrary.admit(world, root, 0.65, prio)
			FxLibrary.flash_light(world, at + Vector3(0.0, 1.3, 0.0), mid, 6.0, 14.0, 0.42, prio)
		"pinning_shot":
			# Emerald impaling spike + pinning shockwave ring.
			var root := Node3D.new()
			root.position = at
			world.add_child(root)
			var pin := MeshInstance3D.new()
			pin.mesh = FxBuilders.blade_shard_mesh(2.0, 0.24)
			pin.position = Vector3(0.0, 0.9, 0.0)
			pin.rotation = Vector3(0.25, 0.0, 0.12)
			pin.material_override = FxShaders.beam_material(core, mid, rim, 4.5, 0.95, 4.0, 2.0)
			root.add_child(pin)
			_spawn_shockwave(world, at, core, mid, rim, 3.2 if evo == "area" else 1.8, 0.4, prio)
			_spawn_sparks(root, accent, 26, 2.5, 7.0, 0.42, -5.0, true, 4.4)
			var tw := world.create_tween()
			tw.tween_property(pin, "scale", Vector3(0.1, 1.3, 0.1), 0.45)
			FxLibrary.admit(world, root, 0.55, prio)
			FxLibrary.flash_light(world, at + Vector3(0.0, 1.0, 0.0), mid, 3.8, 9.5, 0.3, prio)
		"dark_bolt":
			# Void plasma detonation (+ fire burst or frost crystal shatter on evolution).
			var root := Node3D.new()
			root.position = at + Vector3(0.0, 1.0, 0.0)
			world.add_child(root)
			var orb := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.55
			sph.height = 1.1
			orb.mesh = sph
			var dmat := FxShaders.dissolve_material(core, mid, rim, 4.6, 0.95, true, 0.18, 3.2)
			orb.material_override = dmat
			root.add_child(orb)
			var tw := world.create_tween()
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(orb, "scale", Vector3.ONE * 2.5, 0.32)
			tw.parallel().tween_property(dmat, "shader_parameter/alpha", 0.0, 0.36)
			_spawn_shockwave(world, at, core, mid, rim, 2.4, 0.36, prio)
			_spawn_sparks(root, accent, 28, 2.5, 7.2, 0.45, -3.5 if evo != "ice" else -7.5, evo != "fire", 4.5)
			FxLibrary.admit(world, root, 0.55, prio)
			FxLibrary.flash_light(world, at + Vector3(0.0, 1.1, 0.0), mid, 4.0, 10.0, 0.3, prio)
		"explosive_trap":
			_impact_explosive_trap(world, at, float(ctx.get("radius", 3.2)), core, mid, rim, accent, evo)
		"meteor":
			_impact_meteor_crater(world, at, float(ctx.get("radius", 4.5)), core, mid, rim, accent, bool(ctx.get("hostile", false)))
		_:
			var root := Node3D.new()
			root.position = at + Vector3(0.0, 0.9, 0.0)
			world.add_child(root)
			_spawn_sparks(root, mid, 24 if not is_ult else 40, 2.5, 6.8, 0.42, -5.0, true, 4.2)
			_spawn_shockwave(world, at, core, mid, rim, 2.2 if not is_ult else 4.5, 0.36, prio)
			FxLibrary.admit(world, root, 0.55, prio)
			FxLibrary.flash_light(world, at + Vector3(0.0, 1.0, 0.0), mid, 3.2, 8.5, 0.3, prio)


## ----------------------------------------------------------------- ZONE -----
static func play_zone(tree: SceneTree, world: Node, key: String, at: Vector3, radius: float, pal: Dictionary, ctx: Dictionary) -> void:
	var core: Color = pal["core"]
	var mid: Color = pal["mid"]
	var rim: Color = pal["rim"]
	var accent: Color = pal["accent"]
	var hostile := bool(ctx.get("hostile", false))
	var evo := str(ctx.get("evolution", ""))
	var dur := float(ctx.get("duration", 0.0))

	match key:
		"meteor":
			_zone_meteor(tree, world, at, radius, core, mid, rim, accent, hostile)
		"black_rain":
			_zone_black_rain(world, at, radius, maxf(dur, 4.5), core, mid, rim, accent, evo, hostile)
		"arrow_rain":
			_zone_arrow_rain(tree, world, at, radius, core, mid, rim, accent, evo, hostile)
		"white_rain":
			_zone_white_rain(tree, world, at, radius, core, mid, rim, accent, evo == "stun", hostile)
		"slumber_mist":
			_zone_slumber_mist(world, at, radius, maxf(dur, 3.5), core, mid, rim, accent, hostile)
		"still_field":
			_zone_still_field(world, at, radius, maxf(dur, 2.5), core, mid, rim, hostile)
		"blinding_powder":
			_zone_blinding_powder(world, at, radius, core, mid, rim, hostile)
		"explosive_trap":
			_zone_armed_trap(world, at, radius, maxf(dur, 8.0), core, mid, rim, accent, hostile, str(ctx.get("tag", "")))
		"sanctuary":
			_cast_sanctuary(world, at, radius, core, mid, rim, accent, hostile)
		"war_stomp", "crushing_leap":
			_spawn_fissure_crater(world, at, radius, core, mid, rim, hostile, 2.2, FxLibrary.PRIO_ZONE)
		_:
			_spawn_ground_rune(world, at, radius, core, mid, pal["hostile_rim"], hostile, maxf(dur, 1.5), FxLibrary.PRIO_ZONE)


## ===========================================================================
## PALADIN SKILLS
## ===========================================================================

static func _cast_hook(world: Node, from_pos: Vector3, to_pos: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	world.add_child(root)
	var p0 := from_pos + Vector3(0.0, 1.15, 0.0)
	var p1 := to_pos + Vector3(0.0, 1.05, 0.0)
	# Golden chain tether core + scrolling outer energy links.
	var beam_mat := FxShaders.beam_material(core, mid, rim, 4.8, 0.98, 9.0, 8.0)
	var chain := FxBuilders.make_tether(p0, p1, 0.14, beam_mat)
	root.add_child(chain)
	# Glowing golden chain rings spaced along the tether for crisp chain silhouette.
	var link_count := clampi(int(p0.distance_to(p1) * 1.4), 4, 14)
	var dir := (p1 - p0).normalized()
	for i in link_count:
		var t := float(i + 1) / float(link_count + 1)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.11
		torus.outer_radius = 0.17
		torus.rings = 6
		torus.ring_segments = 12
		ring.mesh = torus
		ring.position = p0.lerp(p1, t)
		ring.rotation = Vector3(PI * 0.5 if i % 2 == 0 else 0.0, yaw, PI * 0.25 if i % 2 == 1 else 0.0)
		ring.material_override = FxBuilders.hdr_mat(accent, 0.95, 4.2)
		root.add_child(ring)
	# Golden anchor burst & root snare rune at target end.
	var snare := MeshInstance3D.new()
	snare.mesh = FxBuilders.ground_quad(2.8)
	snare.position = Vector3(to_pos.x, 0.07, to_pos.z)
	var smat := FxShaders.rune_ring_material(core, mid, rim, 4.0, 0.95, false, 2.2)
	snare.material_override = smat
	root.add_child(snare)
	var burst := FxBuilders.make_burst_particles(mid, 28, 2.0, 6.5, 0.45, -4.0, 80.0, 0.08, 0.16, true, true, 4.4)
	burst.position = p1
	root.add_child(burst)
	burst.emitting = true
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(chain, "scale", Vector3(0.05, 0.15, 0.05), 0.48)
	tw.parallel().tween_property(beam_mat, "shader_parameter/alpha", 0.0, 0.52)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.85)
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, p1, mid, 4.2, 10.0, 0.4, FxLibrary.PRIO_SKILL)


static func _cast_aegis(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color, is_reflect: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Hexagonal Fresnel shield dome burst.
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.45
	sph.height = 2.9
	dome.mesh = sph
	dome.position = Vector3(0.0, 1.15, 0.0)
	dome.scale = Vector3.ONE * 0.4
	var dmat := FxShaders.energy_dome_material(core, mid, accent if is_reflect else rim, 4.2 if is_reflect else 3.4, 0.9, 10.0 if is_reflect else 7.0)
	dome.material_override = dmat
	root.add_child(dome)
	# Ground kite-rune flash.
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(3.8)
	ring.position = Vector3(0.0, 0.07, 0.0)
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 3.8, 0.92, false, 1.6)
	ring.material_override = rmat
	root.add_child(ring)
	if is_reflect:
		# Mirror-gold reflective crystal spikes around the barrier.
		for i in 6:
			var a := TAU * float(i) / 6.0
			var shard := MeshInstance3D.new()
			shard.mesh = FxBuilders.blade_shard_mesh(1.1, 0.2)
			shard.position = Vector3(sin(a) * 1.4, 1.2, cos(a) * 1.4)
			shard.rotation = Vector3(0.0, a, PI * 0.5)
			shard.material_override = FxBuilders.hdr_mat(core, 0.95, 4.8)
			root.add_child(shard)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(dome, "scale", Vector3.ONE * 1.15, 0.28)
	tw.tween_property(dmat, "shader_parameter/alpha", 0.0, 0.55)
	tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.65)
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.3, 0.0), mid, 3.8, 9.0, 0.45, FxLibrary.PRIO_SKILL)


static func _cast_blood_pact(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Twin swirling crimson-and-gold siphon rings rising up the body.
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(3.2 - float(i) * 0.7)
		ring.position = Vector3(0.0, 0.1 + float(i) * 0.35, 0.0)
		var rmat := FxShaders.rune_ring_material(core, mid if i == 0 else accent, rim, 4.0, 0.92, false, 2.4 if i == 0 else -2.8)
		ring.material_override = rmat
		root.add_child(ring)
		var tw := world.create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring, "position:y", 2.2 - float(i) * 0.4, 0.75)
		tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.85)
	var tendrils := FxBuilders.make_burst_particles(mid, 34, 1.6, 5.0, 0.7, 2.8, 35.0, 0.07, 0.16, true, true, 4.2)
	tendrils.position = Vector3(0.0, 0.5, 0.0)
	root.add_child(tendrils)
	tendrils.emitting = true
	FxLibrary.admit(world, root, 1.0, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.3, 0.0), mid, 4.0, 10.0, 0.5, FxLibrary.PRIO_SKILL)


static func _cast_still_field(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Expanding gilded bell-wave shock dome.
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = maxf(2.0, radius)
	sph.height = sph.radius * 1.4
	dome.mesh = sph
	dome.position = Vector3(0.0, 0.5, 0.0)
	dome.scale = Vector3(0.18, 0.12, 0.18)
	var dmat := FxShaders.energy_dome_material(core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, 3.8, 0.82, 12.0)
	dome.material_override = dmat
	root.add_child(dome)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(dome, "scale", Vector3(1.0, 0.62, 1.0), 0.36)
	tw.parallel().tween_property(dmat, "shader_parameter/alpha", 0.0, 0.65)
	_spawn_shockwave(world, at, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, radius * 1.1, 0.45, FxLibrary.PRIO_SKILL)
	FxLibrary.admit(world, root, 0.8, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.4, 0.0), mid, 4.5, 12.0, 0.45, FxLibrary.PRIO_SKILL)


static func _zone_still_field(world: Node, at: Vector3, radius: float, dur: float, core: Color, mid: Color, rim: Color, hostile: bool) -> void:
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, minf(dur, 3.0), FxLibrary.PRIO_ZONE)


static func _cast_sanctum(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Consecration pillar + triple ascending open-center ward rings.
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 0.95, 8.0, 0.6)
	for i in 3:
		var ward := MeshInstance3D.new()
		ward.mesh = FxBuilders.ground_quad(2.5 + float(i) * 0.75)
		ward.position = Vector3(0.0, 0.25 + float(i) * 0.65, 0.0)
		var rmat := FxShaders.rune_ring_material(core, accent, rim, 2.3, 0.72, false, 1.8 if i % 2 == 0 else -2.2)
		rmat.set_shader_parameter("fill_strength", 0.03)
		rmat.set_shader_parameter("center_cutout", 0.54)
		ward.material_override = rmat
		root.add_child(ward)
		var tw := world.create_tween()
		tw.tween_property(ward, "rotation:y", PI * (1.2 if i % 2 == 0 else -1.2), 0.85)
		tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.9)
	FxLibrary.admit(world, root, 1.0, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), core, 2.8, 11.0, 0.5, FxLibrary.PRIO_SKILL)


static func _cast_blade_storm(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Crisp open-center consecration ground rune + shockwave (no blinding sky
	# pillar over the character) so Paladin stays heroically readable.
	_spawn_ground_rune(world, at, maxf(3.4, radius), core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 1.5, FxLibrary.PRIO_ULTIMATE)
	_spawn_shockwave(world, at, core, mid, rim, maxf(4.6, radius * 1.45), 0.48, FxLibrary.PRIO_ULTIMATE)
	# Ring of 6 orbiting ethereal golden greatswords slicing around the outer perimeter.
	var spinner := Node3D.new()
	spinner.position = Vector3(0.0, 1.15, 0.0)
	root.add_child(spinner)
	var blade_r := maxf(2.4, radius * 0.82)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var blade := MeshInstance3D.new()
		blade.mesh = FxBuilders.blade_shard_mesh(1.85, 0.28)
		blade.position = Vector3(sin(a) * blade_r, sin(float(i)) * 0.25, cos(a) * blade_r)
		blade.rotation = Vector3(PI * 0.42, a + PI * 0.5, 0.18)
		blade.material_override = FxShaders.beam_material(core, accent, rim, 1.9, 0.82, 5.0, 3.0)
		spinner.add_child(blade)
	# Double golden outer crescent slash arcs keeping the inner radius open.
	for j in 2:
		var arc := MeshInstance3D.new()
		arc.mesh = FxBuilders.crescent_mesh(blade_r * 0.72, blade_r * 1.14, 3.6, 30)
		arc.position = Vector3(0.0, 0.92 + float(j) * 0.45, 0.0)
		arc.rotation.y = float(j) * PI
		var smat := FxShaders.slash_material(core, mid, rim, 1.85, 0.0, 0.52)
		arc.material_override = smat
		root.add_child(arc)
		var atw := world.create_tween()
		atw.tween_property(arc, "rotation:y", arc.rotation.y + TAU * 1.25, 0.95)
		atw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 1.05)
	_spawn_sparks(root, accent, 36, 3.5, 8.8, 0.65, -3.5, true, 2.4)
	var stw := world.create_tween()
	stw.tween_property(spinner, "rotation:y", TAU * 2.5, 1.2)
	stw.parallel().tween_property(spinner, "scale", Vector3.ONE * 1.15, 1.2)
	FxLibrary.admit(world, root, 1.35, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.0, 0.0), mid, 1.8, 12.0, 0.48, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## WARRIOR SKILLS
## ===========================================================================

static func _cast_charge(world: Node, from_pos: Vector3, to_pos: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Crimson shock-cone surging forward + energy streak from origin to destination.
	var p0 := from_pos + Vector3(0.0, 1.0, 0.0)
	var p1 := to_pos + Vector3(0.0, 1.0, 0.0)
	if p0.distance_to(p1) > 0.5:
		var streak_mat := FxShaders.beam_material(core, mid, rim, 4.4, 0.9, 10.0, 4.0)
		var streak := FxBuilders.make_tether(p0, p1, 0.55, streak_mat)
		root.add_child(streak)
		var tw := world.create_tween()
		tw.tween_property(streak, "scale", Vector3(0.1, 1.0, 0.1), 0.38)
		tw.parallel().tween_property(streak_mat, "shader_parameter/alpha", 0.0, 0.42)
	# Forward ramming shock-cone at arrival.
	var cone := MeshInstance3D.new()
	cone.mesh = FxBuilders.open_cylinder(0.12, 1.65, 2.4, 18)
	cone.position = p1
	cone.rotation = Vector3(PI * 0.5, yaw, 0.0)
	var cmat := FxShaders.beam_material(core, accent, rim, 4.8, 0.95, 8.0, 3.0)
	cone.material_override = cmat
	root.add_child(cone)
	var ctw := world.create_tween()
	ctw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ctw.tween_property(cone, "scale", Vector3(1.5, 1.2, 1.5), 0.3)
	ctw.parallel().tween_property(cmat, "shader_parameter/alpha", 0.0, 0.36)
	_spawn_shockwave(world, to_pos, core, mid, rim, 2.8, 0.38, FxLibrary.PRIO_SKILL)
	_spawn_sparks(root, accent, 32, 3.0, 8.5, 0.45, -6.5, true, 4.5, to_pos + Vector3(0.0, 0.6, 0.0))
	FxLibrary.admit(world, root, 0.6, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, p1, mid, 4.6, 11.0, 0.35, FxLibrary.PRIO_SKILL)


static func _cast_war_stomp(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Heavy slam shockwave + flying jagged rocks & molten sparks (fissure crater arrives via spawn_zone).
	_spawn_shockwave(world, at, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, radius * 1.25, 0.5, FxLibrary.PRIO_SKILL)
	_spawn_debris_burst(root, Vector3(0.0, 0.3, 0.0), mid, 8, radius * 0.75)
	_spawn_sparks(root, accent, 42, 3.5, 9.5, 0.58, -9.5, true, 4.8)
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.2, 0.0), mid, 5.2, 13.0, 0.42, FxLibrary.PRIO_SKILL)


static func _cast_crushing_leap(world: Node, from_pos: Vector3, to_pos: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Parabolic comet arc from takeoff point to crash site.
	var apex := (from_pos + to_pos) * 0.5 + Vector3(0.0, 3.8, 0.0)
	var bmat1 := FxShaders.beam_material(core, accent, rim, 4.4, 0.92, 9.0, 4.0)
	var arc1 := FxBuilders.make_tether(from_pos + Vector3(0.0, 1.0, 0.0), apex, 0.32, bmat1)
	var arc2 := FxBuilders.make_tether(apex, to_pos + Vector3(0.0, 0.5, 0.0), 0.45, bmat1)
	root.add_child(arc1)
	root.add_child(arc2)
	var tw := world.create_tween()
	tw.tween_property(bmat1, "shader_parameter/alpha", 0.0, 0.48)
	# Shockwave + flying rock debris (fissure crater arrives via spawn_zone).
	_spawn_shockwave(world, to_pos, core, accent, FxPalettes.HOSTILE_RIM if hostile else rim, radius * 1.35, 0.5, FxLibrary.PRIO_SKILL)
	_spawn_debris_burst(root, to_pos + Vector3(0.0, 0.25, 0.0), accent, 10, radius * 0.85)
	_spawn_sparks(root, mid, 46, 4.0, 10.5, 0.6, -9.0, true, 5.0, to_pos + Vector3(0.0, 0.5, 0.0))
	FxLibrary.admit(world, root, 0.95, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, to_pos + Vector3(0.0, 1.4, 0.0), accent, 3.2, 12.0, 0.4, FxLibrary.PRIO_SKILL)


static func _cast_second_wind(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Surging emerald-and-crimson battle-spirit updraft pillar + ember swirl.
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 0.72, 6.2, 0.6)
	var motes := FxBuilders.make_burst_particles(mid, 32, 1.8, 5.2, 0.75, 3.2, 32.0, 0.08, 0.18, false, true, 4.2)
	motes.position = Vector3(0.0, 0.3, 0.0)
	root.add_child(motes)
	motes.emitting = true
	var embers := FxBuilders.make_burst_particles(accent, 20, 2.0, 5.6, 0.6, 2.4, 55.0, 0.06, 0.14, true, true, 4.5)
	embers.position = Vector3(0.0, 0.8, 0.0)
	root.add_child(embers)
	embers.emitting = true
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.3, 0.0), mid, 3.8, 9.5, 0.45, FxLibrary.PRIO_SKILL)


static func _cast_keen_edge(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.2, 0.0)
	root.rotation.y = yaw
	world.add_child(root)
	# Igniting weapon cross-flash + blazing crimson spiral.
	var arc := MeshInstance3D.new()
	arc.mesh = FxBuilders.crescent_mesh(0.45, 2.1, 3.1, 24)
	arc.rotation = Vector3(0.35, 0.0, 0.55)
	var smat := FxShaders.slash_material(core, accent, rim, 5.0, 0.0, 0.96)
	arc.material_override = smat
	root.add_child(arc)
	var tw := world.create_tween()
	tw.tween_property(arc, "rotation:y", TAU * 0.85, 0.42)
	tw.parallel().tween_property(smat, "shader_parameter/progress", 1.15, 0.42)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.48)
	_spawn_sparks(root, accent, 30, 2.5, 7.2, 0.45, 1.5, true, 4.8)
	FxLibrary.admit(world, root, 0.65, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.4, 0.0), accent, 4.4, 10.0, 0.38, FxLibrary.PRIO_SKILL)


static func _cast_unbreakable(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 0.9, 8.0, 0.7)
	_spawn_shockwave(world, at, core, accent, rim, maxf(radius, 2.0), 0.65, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.admit(world, root, 0.8, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), mid, 2.8, 12.0, 0.45, FxLibrary.PRIO_ULTIMATE)


static func _cast_crescent_cut(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Towering crimson wind-up pillar + massive ground cleave shockwave + giant release slash.
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 1.25, 14.5, 0.85)
	_spawn_shockwave(world, at, core, accent, rim, 5.8, 0.55, FxLibrary.PRIO_ULTIMATE)
	var slash := MeshInstance3D.new()
	slash.mesh = FxBuilders.crescent_mesh(1.15, 3.8, 2.8, 32)
	slash.position = Vector3(0.0, 1.35, 0.0)
	slash.rotation = Vector3(0.18, yaw, 0.32)
	var smat := FxShaders.slash_material(core, mid, rim, 3.2, 0.0, 0.88)
	slash.material_override = smat
	root.add_child(slash)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(slash, "scale", Vector3.ONE * 1.45, 0.38)
	tw.parallel().tween_property(smat, "shader_parameter/progress", 1.15, 0.45)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.52)
	_spawn_sparks(root, accent, 42, 3.8, 10.5, 0.62, -4.5, true, 3.2, Vector3(0.0, 1.2, 0.0))
	FxLibrary.admit(world, root, 1.0, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.8, 0.0), mid, 3.4, 14.0, 0.5, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## ASSASSIN SKILLS
## ===========================================================================

static func _cast_shadow_blink(world: Node, from_pos: Vector3, to_pos: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Spectral lingering afterimage silhouette at departure point.
	var ghost := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.36
	cap.height = 1.75
	ghost.mesh = cap
	ghost.position = from_pos + Vector3(0.0, 0.95, 0.0)
	var gmat := FxShaders.spectral_clone_material(core, mid, rim, 3.2, 0.85)
	ghost.material_override = gmat
	root.add_child(ghost)
	# Razor-sharp shadow ribbon streak connecting origin -> behind target.
	var p0 := from_pos + Vector3(0.0, 1.1, 0.0)
	var p1 := to_pos + Vector3(0.0, 1.1, 0.0)
	var bmat := FxShaders.beam_material(core, mid, rim, 5.0, 0.96, 12.0, 4.0)
	if p0.distance_to(p1) > 0.35:
		var streak := FxBuilders.make_tether(p0, p1, 0.24, bmat)
		root.add_child(streak)
		var stw := world.create_tween()
		stw.tween_property(streak, "scale", Vector3(0.05, 1.0, 0.05), 0.32)
	# Cross-slash stun burst at arrival.
	for i in 2:
		var x_arc := MeshInstance3D.new()
		x_arc.mesh = FxBuilders.crescent_mesh(0.45, 1.9, 2.2, 20)
		x_arc.position = p1
		x_arc.rotation = Vector3(0.45 if i == 0 else -0.45, yaw, 0.65 if i == 0 else -0.65)
		var smat := FxShaders.slash_material(core, accent, rim, 4.8, 0.0, 0.95)
		x_arc.material_override = smat
		root.add_child(x_arc)
		var xtw := world.create_tween()
		xtw.tween_property(smat, "shader_parameter/progress", 1.15, 0.28)
		xtw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.34)
	_spawn_sparks(root, accent, 28, 2.8, 7.5, 0.38, -2.0, true, 4.6, p1)
	var gtw := world.create_tween()
	gtw.tween_property(gmat, "shader_parameter/alpha", 0.0, 0.55)
	gtw.parallel().tween_property(bmat, "shader_parameter/alpha", 0.0, 0.36)
	FxLibrary.admit(world, root, 0.68, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, p1, mid, 4.2, 10.0, 0.32, FxLibrary.PRIO_SKILL)


static func _cast_vanish(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 0.95, 0.0)
	world.add_child(root)
	# Billowing violet-black smoke bomb sphere + dark ink particles.
	var smoke := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.45
	sph.height = 2.6
	smoke.mesh = sph
	smoke.scale = Vector3.ONE * 0.35
	var smat := FxShaders.dissolve_material(accent, mid, rim, 1.9, 0.92, false, 0.18, 2.5)
	smoke.material_override = smat
	root.add_child(smoke)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(smoke, "scale", Vector3.ONE * 1.45, 0.42)
	tw.parallel().tween_property(smat, "shader_parameter/threshold", 0.78, 0.72)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.75)
	_spawn_sparks(root, mid, 32, 1.8, 5.2, 0.65, 1.2, false, 3.0)
	FxLibrary.admit(world, root, 0.85, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.1, 0.0), mid, 3.2, 8.0, 0.32, FxLibrary.PRIO_SKILL)


static func _cast_blinding_powder(world: Node, dust_at: Vector3, landed_at: Vector3, _radius: float, core: Color, mid: Color, rim: Color, _hostile: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# High-contrast white-violet flashbang pop (ash cloud arrives via spawn_zone).
	var flash := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.6
	sph.height = 3.2
	flash.mesh = sph
	flash.position = dust_at + Vector3(0.0, 1.1, 0.0)
	flash.scale = Vector3.ONE * 0.25
	flash.material_override = FxBuilders.hdr_mat(core, 0.72, 2.8)
	root.add_child(flash)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.45, 0.2)
	tw.parallel().tween_property(flash, ^"material_override:albedo_color:a", 0.0, 0.32)
	# Crisp wind streak along backstep if caster stepped back.
	if dust_at.distance_to(landed_at) > 0.6:
		var bmat := FxShaders.beam_material(core, mid, rim, 2.4, 0.68, 10.0, 3.0)
		var back := FxBuilders.make_tether(dust_at + Vector3(0.0, 0.9, 0.0), landed_at + Vector3(0.0, 0.9, 0.0), 0.18, bmat)
		root.add_child(back)
		var btw := world.create_tween()
		btw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.35)
	FxLibrary.admit(world, root, 0.6, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, dust_at + Vector3(0.0, 1.3, 0.0), core, 2.2, 9.0, 0.3, FxLibrary.PRIO_SKILL)


static func _zone_blinding_powder(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var cloud := MeshInstance3D.new()
	cloud.mesh = FxBuilders.ground_quad(radius * 2.0)
	cloud.position = Vector3(0.0, 0.32, 0.0)
	var cmat := FxShaders.dissolve_material(core, mid, rim, 1.5, 0.52, false, 0.26, 2.2)
	cloud.material_override = cmat
	root.add_child(cloud)
	var tw := world.create_tween()
	tw.tween_property(cmat, "shader_parameter/threshold", 0.75, 1.45)
	tw.parallel().tween_property(cmat, "shader_parameter/alpha", 0.0, 1.5)
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 1.5, FxLibrary.PRIO_ZONE)
	_spawn_sparks(root, core, 36, 2.5, 6.8, 0.7, 0.5, false, 4.0, Vector3(0.0, 0.8, 0.0))
	FxLibrary.admit(world, root, 1.6, FxLibrary.PRIO_ZONE)


static func _cast_killer_instinct(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.62, 0.0)
	root.rotation.y = yaw
	world.add_child(root)
	# Twin piercing crimson-magenta eye glints + lethal radial flash.
	for sx in [-0.14, 0.14]:
		var glint := MeshInstance3D.new()
		glint.mesh = FxBuilders.blade_shard_mesh(0.9, 0.12)
		glint.position = Vector3(sx, 0.0, 0.34)
		glint.rotation.z = PI * 0.5
		glint.material_override = FxBuilders.hdr_mat(accent, 0.98, 5.8)
		root.add_child(glint)
		var tw := world.create_tween()
		tw.tween_property(glint, "scale", Vector3(1.8, 0.1, 1.8), 0.38)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(2.8)
	ring.position = Vector3(0.0, -1.52, 0.0)
	var rmat := FxShaders.rune_ring_material(core, accent, rim, 4.0, 0.9, false, 3.0)
	ring.material_override = rmat
	root.add_child(ring)
	var rtw := world.create_tween()
	rtw.tween_property(rmat, "shader_parameter/alpha", 0.0, 0.65)
	_spawn_sparks(root, accent, 24, 2.0, 5.5, 0.45, 1.5, true, 4.8)
	FxLibrary.admit(world, root, 0.72, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.5, 0.0), accent, 4.2, 9.5, 0.38, FxLibrary.PRIO_SKILL)


static func _cast_adrenaline(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	world.add_child(root)
	# Violet-cyan vertical speed lines surging upward around the Assassin.
	for i in 6:
		var a := TAU * float(i) / 6.0
		var line := MeshInstance3D.new()
		line.mesh = FxBuilders.open_cylinder(0.03, 0.07, 2.6, 8)
		line.position = Vector3(sin(a) * 0.85, 0.6, cos(a) * 0.85)
		var lmat := FxShaders.beam_material(core, rim, mid, 4.6, 0.95, 11.0, 3.0)
		line.material_override = lmat
		root.add_child(line)
		var tw := world.create_tween()
		tw.tween_property(line, "position:y", 2.8, 0.36)
		tw.parallel().tween_property(lmat, "shader_parameter/alpha", 0.0, 0.4)
	_spawn_sparks(root, rim, 28, 2.2, 6.2, 0.48, 3.0, true, 4.8, Vector3(0.0, 0.8, 0.0))
	FxLibrary.admit(world, root, 0.58, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.2, 0.0), rim, 3.8, 9.0, 0.35, FxLibrary.PRIO_SKILL)


static func _cast_shadow_clones(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Dramatic violet ink sky pillar + dark rune circle + triple clone spawn bursts.
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 1.15, 13.5, 0.85)
	_spawn_ground_rune(world, at, 3.6, core, mid, rim, false, 1.5, FxLibrary.PRIO_ULTIMATE)
	_spawn_shockwave(world, at, core, accent, rim, 5.2, 0.52, FxLibrary.PRIO_ULTIMATE)
	var offsets := [Vector3(0.0, 0.8, 0.0), Vector3(1.2, 0.8, 0.4), Vector3(-1.2, 0.8, 0.4), Vector3(0.0, 0.8, -1.3)]
	for off in offsets:
		var poof := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.95
		sph.height = 1.9
		poof.mesh = sph
		poof.position = off
		poof.scale = Vector3.ONE * 0.3
		var smat := FxShaders.dissolve_material(core, mid, rim, 2.6, 0.9, false, 0.15, 3.0)
		poof.material_override = smat
		root.add_child(poof)
		var ptw := world.create_tween()
		ptw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ptw.tween_property(poof, "scale", Vector3.ONE * 1.35, 0.38)
		ptw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.55)
	_spawn_sparks(root, accent, 48, 3.2, 8.8, 0.65, 0.8, true, 4.8, Vector3(0.0, 0.9, 0.0))
	FxLibrary.admit(world, root, 1.05, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), mid, 3.2, 13.0, 0.5, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## ARCHER SKILLS
## ===========================================================================

static func _cast_pinning_shot(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip := at + Vector3(0.0, 1.25, 0.0) + forward * 0.55
	var root := Node3D.new()
	root.position = tip
	root.rotation.y = yaw
	world.add_child(root)
	# Twin emerald muzzle shock rings + energy lance snap.
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(1.1 + float(i) * 0.55)
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0.0, 0.0, float(i) * 0.5)
		var rmat := FxShaders.rune_ring_material(core, mid, rim, 4.6, 0.95, false, 4.0)
		ring.material_override = rmat
		root.add_child(ring)
		var tw := world.create_tween()
		tw.tween_property(ring, "scale", Vector3.ONE * 1.8, 0.26)
		tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.28)
	_spawn_sparks(root, accent, 22, 3.0, 8.5, 0.34, -2.0, true, 4.6)
	FxLibrary.admit(world, root, 0.42, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, tip, mid, 4.0, 9.5, 0.26, FxLibrary.PRIO_SKILL)


static func _cast_arrow_rain(_tree: SceneTree, world: Node, at: Vector3, _target_pos: Vector3, _radius: float, core: Color, mid: Color, rim: Color, accent: Color, _evo: String, _hostile: bool) -> void:
	# Skyward release shot from the Archer's bow (rain portal & volley arrive via spawn_zone).
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.35, 0.0)
	world.add_child(root)
	var up_beam := MeshInstance3D.new()
	up_beam.mesh = FxBuilders.open_cylinder(0.04, 0.22, 8.5, 10)
	up_beam.position = Vector3(0.0, 4.25, 0.0)
	var bmat := FxShaders.beam_material(core, mid, rim, 4.4, 0.94, 10.0, 3.0)
	up_beam.material_override = bmat
	root.add_child(up_beam)
	_spawn_sparks(root, accent, 20, 2.5, 7.0, 0.38, 3.5, true, 4.4)
	var tw := world.create_tween()
	tw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.38)
	FxLibrary.admit(world, root, 0.5, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.8, 0.0), mid, 3.8, 9.5, 0.3, FxLibrary.PRIO_SKILL)


static func _zone_arrow_rain(tree: SceneTree, world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, evo: String, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Glowing sky volley portal hovering above the zone.
	var portal := MeshInstance3D.new()
	portal.mesh = FxBuilders.ground_quad(radius * 1.9)
	portal.position = Vector3(0.0, 8.8, 0.0)
	var pmat := FxShaders.rune_ring_material(core, mid, rim, 4.0, 0.92, false, 2.6)
	portal.material_override = pmat
	root.add_child(portal)
	# Ground rune ring with optional hostile rim.
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 1.45, FxLibrary.PRIO_ZONE)
	# 26 whistling sculpted arrows plunging from the portal into the ground!
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(at.x * 97.0 + at.z * 53.0)) + 17
	var arrow_mat := FxBuilders.hdr_mat(core.lerp(mid, 0.5), 0.96, 4.0)
	for i in 26:
		var ang := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * maxf(0.6, radius * 0.92)
		var land := Vector3(sin(ang) * dist, 0.15, cos(ang) * dist)
		var arr := MeshInstance3D.new()
		arr.mesh = FxBuilders.arrow_mesh(1.35, 0.16)
		arr.position = Vector3(land.x + rng.randf_range(-0.6, 0.6), 8.6 + rng.randf_range(0.0, 2.5), land.z + rng.randf_range(-0.6, 0.6))
		arr.rotation = Vector3(PI * 0.48 + rng.randf_range(-0.08, 0.08), rng.randf() * TAU, 0.0)
		arr.material_override = arrow_mat
		root.add_child(arr)
		var delay := rng.randf_range(0.0, 0.36)
		var fall := rng.randf_range(0.2, 0.32)
		var atw := world.create_tween()
		atw.tween_interval(delay)
		atw.tween_property(arr, "position", land, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		atw.tween_interval(0.35)
		atw.tween_property(arr, "scale", Vector3.ZERO, 0.2)
	# Evolution rider cloud on ground (poison venom mist or icy slow frost).
	if evo == "poison" or evo == "slow":
		var mist := MeshInstance3D.new()
		mist.mesh = FxBuilders.ground_quad(radius * 2.1)
		mist.position = Vector3(0.0, 0.18, 0.0)
		var mmat := FxShaders.dissolve_material(core, mid, rim, 2.8, 0.72, true, 0.24, 1.8)
		mist.material_override = mmat
		root.add_child(mist)
		var mtw := world.create_tween()
		mtw.tween_interval(0.5)
		mtw.tween_property(mmat, "shader_parameter/alpha", 0.0, 1.0)
	_spawn_sparks(root, accent, 40, 2.5, 7.0, 0.65, -7.0, true, 4.2, Vector3(0.0, 0.4, 0.0))
	var ptw := world.create_tween()
	ptw.tween_interval(0.55)
	ptw.tween_property(pmat, "shader_parameter/alpha", 0.0, 0.45)
	FxLibrary.admit(world, root, 1.65, FxLibrary.PRIO_ZONE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.2, 0.0), mid, 4.4, 12.0, 0.55, FxLibrary.PRIO_ZONE)


static func _cast_backstep_volley(world: Node, from_pos: Vector3, landed_pos: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color, _evo: String) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Fan of 5 rapid arrow-streak beams sprayed forward from takeoff point.
	var origin := from_pos + Vector3(0.0, 1.2, 0.0)
	for i in range(-2, 3):
		var a := yaw + float(i) * 0.22
		var dir := Vector3(sin(a), -0.08, cos(a)).normalized()
		var end_pt := origin + dir * 4.4
		var bmat := FxShaders.beam_material(core, mid, rim, 4.4, 0.94, 11.0, 3.0)
		var ray := FxBuilders.make_tether(origin, end_pt, 0.08, bmat)
		root.add_child(ray)
		var rtw := world.create_tween()
		rtw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.36)
	# Crisp wind-gust arc under the backstep leap.
	var gust := MeshInstance3D.new()
	gust.mesh = FxBuilders.crescent_mesh(0.55, 2.4, 2.6, 22)
	gust.position = from_pos + Vector3(0.0, 0.35, 0.0)
	gust.rotation.y = yaw
	var gmat := FxShaders.slash_material(core, accent, rim, 4.2, 0.0, 0.9)
	gust.material_override = gmat
	root.add_child(gust)
	var gtw := world.create_tween()
	gtw.tween_property(gust, "scale", Vector3.ONE * 1.4, 0.32)
	gtw.parallel().tween_property(gmat, "shader_parameter/progress", 1.15, 0.32)
	gtw.parallel().tween_property(gmat, "shader_parameter/alpha", 0.0, 0.38)
	if from_pos.distance_to(landed_pos) > 0.6:
		var trail_mat := FxShaders.beam_material(core, mid, rim, 3.0, 0.72, 9.0, 2.0)
		var trail := FxBuilders.make_tether(from_pos + Vector3(0.0, 0.75, 0.0), landed_pos + Vector3(0.0, 0.75, 0.0), 0.18, trail_mat)
		root.add_child(trail)
		var ttw := world.create_tween()
		ttw.tween_property(trail_mat, "shader_parameter/alpha", 0.0, 0.38)
	_spawn_sparks(root, accent, 28, 2.5, 7.0, 0.42, -3.5, true, 4.4, origin)
	FxLibrary.admit(world, root, 0.55, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, origin, mid, 3.8, 9.5, 0.3, FxLibrary.PRIO_SKILL)


static func _cast_fade(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Swirling emerald wind ribbons + dissolving leaf-motes wrapping upward.
	for i in 2:
		var swirl := MeshInstance3D.new()
		swirl.mesh = FxBuilders.crescent_mesh(0.55, 1.35, 3.8, 24)
		swirl.position = Vector3(0.0, 0.35 + float(i) * 0.5, 0.0)
		swirl.rotation = Vector3(0.2, float(i) * PI, 0.0)
		var smat := FxShaders.slash_material(core, mid, rim, 3.8, 0.0, 0.88)
		swirl.material_override = smat
		root.add_child(swirl)
		var tw := world.create_tween()
		tw.tween_property(swirl, "position:y", 2.1, 0.55)
		tw.parallel().tween_property(swirl, "rotation:y", swirl.rotation.y + TAU, 0.55)
		tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.62)
	_spawn_sparks(root, accent, 26, 1.5, 4.4, 0.65, 1.8, false, 3.6, Vector3(0.0, 0.9, 0.0))
	FxLibrary.admit(world, root, 0.78, FxLibrary.PRIO_SKILL)


static func _cast_explosive_trap(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	# Quick placement snap ring when the trap is dropped at the Archer's feet.
	_spawn_shockwave(world, at, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, maxf(1.8, radius * 0.65), 0.35, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 0.5, 0.0), mid, 3.2, 7.5, 0.28, FxLibrary.PRIO_SKILL)


static func _zone_armed_trap(world: Node, at: Vector3, radius: float, dur: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool, tag: String) -> void:
	var node_name := "fx_%s" % tag if not tag.is_empty() else ""
	if not node_name.is_empty():
		var old := world.get_node_or_null(NodePath(node_name))
		if old != null:
			old.queue_free()
	var root := Node3D.new()
	if not node_name.is_empty():
		root.name = node_name
	root.position = Vector3(at.x, 0.05, at.z)
	world.add_child(root)
	# Glowing 3D rune-mine core + subtle ground perimeter ring.
	var core_crystal := MeshInstance3D.new()
	core_crystal.mesh = FxBuilders.blade_shard_mesh(0.55, 0.26)
	core_crystal.position = Vector3(0.0, 0.22, 0.0)
	core_crystal.material_override = FxBuilders.hdr_mat(FxPalettes.HOSTILE_RIM if hostile else core, 0.92, 4.2)
	root.add_child(core_crystal)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(radius * 2.0)
	ring.position = Vector3(0.0, 0.02, 0.0)
	var rmat := FxShaders.rune_ring_material(core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, 2.6, 0.72, hostile, 0.9)
	ring.material_override = rmat
	root.add_child(ring)
	FxLibrary.admit(world, root, minf(dur, 120.0), FxLibrary.PRIO_ZONE)


static func _impact_explosive_trap(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, evo: String) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Fiery shrapnel fireball + scorch shockwave + debris.
	var fireball := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = maxf(1.2, radius * 0.65)
	sph.height = sph.radius * 2.0
	fireball.mesh = sph
	fireball.position = Vector3(0.0, 0.9, 0.0)
	fireball.scale = Vector3.ONE * 0.2
	var fmat := FxShaders.dissolve_material(core, mid, rim, 5.4, 0.98, true, 0.15, 3.5)
	fireball.material_override = fmat
	root.add_child(fireball)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(fireball, "scale", Vector3.ONE * 1.45, 0.28)
	tw.parallel().tween_property(fmat, "shader_parameter/threshold", 0.8, 0.58)
	tw.parallel().tween_property(fmat, "shader_parameter/alpha", 0.0, 0.62)
	_spawn_shockwave(world, at, core, mid, rim, radius * 1.45, 0.48, FxLibrary.PRIO_SKILL)
	_spawn_debris_burst(root, Vector3(0.0, 0.3, 0.0), mid, 8, radius * 0.8)
	_spawn_sparks(root, accent if evo != "" else mid, 46, 4.0, 10.5, 0.6, -8.5, true, 5.2, Vector3(0.0, 0.5, 0.0))
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.4, 0.0), mid, 3.4, 13.0, 0.42, FxLibrary.PRIO_SKILL)


static func _cast_predator(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Emerald hunter-focus sky shaft + optical shimmer dome + predator eye glint.
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 0.9, 12.0, 0.85)
	_spawn_ground_rune(world, at, 3.8, core, mid, rim, false, 1.6, FxLibrary.PRIO_ULTIMATE)
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.8
	sph.height = 3.2
	dome.mesh = sph
	dome.position = Vector3(0.0, 1.2, 0.0)
	dome.scale = Vector3.ONE * 0.35
	var dmat := FxShaders.energy_dome_material(core, accent, rim, 4.2, 0.85, 11.0)
	dome.material_override = dmat
	root.add_child(dome)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(dome, "scale", Vector3.ONE * 1.25, 0.38)
	tw.parallel().tween_property(dmat, "shader_parameter/alpha", 0.0, 0.95)
	_spawn_sparks(root, accent, 38, 2.2, 7.0, 0.65, 1.5, true, 4.8, Vector3(0.0, 1.3, 0.0))
	FxLibrary.admit(world, root, 1.1, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), accent, 3.2, 13.0, 0.48, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## WHITE MAGE SKILLS
## ===========================================================================

static func _cast_white_rain(_tree: SceneTree, world: Node, at: Vector3, _target_pos: Vector3, _radius: float, core: Color, mid: Color, rim: Color, accent: Color, _has_stun: bool, _hostile: bool) -> void:
	# Staff light invocation burst (sky spears arrive via spawn_zone).
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_pillar(root, Vector3.ZERO, core, mid, accent, 0.45, 7.5, 0.45)
	_spawn_sparks(root, core, 22, 2.0, 6.0, 0.42, 2.5, true, 4.6, Vector3(0.0, 1.4, 0.0))
	FxLibrary.admit(world, root, 0.55, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), core, 4.2, 10.5, 0.35, FxLibrary.PRIO_SKILL)


static func _zone_white_rain(tree: SceneTree, world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, has_stun: bool, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 1.55, FxLibrary.PRIO_ZONE)
	# Cascading sky spears of blinding radiant light slamming down across the zone!
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(at.x * 41.0 + at.z * 83.0)) + 29
	for i in 9:
		var ang := TAU * float(i) / 9.0 + rng.randf_range(-0.2, 0.2)
		var dist := 0.0 if i == 0 else rng.randf_range(0.35, 0.92) * maxf(1.2, radius)
		var strike_pt := Vector3(sin(ang) * dist, 0.0, cos(ang) * dist)
		var spear := MeshInstance3D.new()
		spear.mesh = FxBuilders.open_cylinder(0.08, 0.34, 12.0, 12)
		spear.position = strike_pt + Vector3(0.0, 13.0, 0.0)
		var bmat := FxShaders.beam_material(core, mid, accent if has_stun else rim, 5.2, 0.96, 8.0, 3.0)
		spear.material_override = bmat
		root.add_child(spear)
		var delay := float(i) * 0.045
		var tw := world.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(spear, "position:y", 6.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.38)
	_spawn_shockwave(world, at, core, mid, FxPalettes.HOSTILE_RIM if hostile else accent, radius * 1.25, 0.52, FxLibrary.PRIO_ZONE)
	_spawn_sparks(root, core, 42, 3.0, 8.5, 0.6, -2.0, true, 5.0, Vector3(0.0, 0.5, 0.0))
	FxLibrary.admit(world, root, 1.35, FxLibrary.PRIO_ZONE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.0, 0.0), core, 3.2, 12.0, 0.45, FxLibrary.PRIO_ZONE)


static func _cast_cure(world: Node, caster_pos: Vector3, ally_pos: Vector3, core: Color, mid: Color, rim: Color, accent: Color, is_area: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Luminous healing tether ribbon if cast on an ally at distance.
	if caster_pos.distance_to(ally_pos) > 0.8:
		var bmat := FxShaders.beam_material(core, mid, accent, 4.0, 0.9, 6.0, 4.0)
		var tether := FxBuilders.make_tether(caster_pos + Vector3(0.0, 1.35, 0.0), ally_pos + Vector3(0.0, 1.15, 0.0), 0.16, bmat)
		root.add_child(tether)
		var ttw := world.create_tween()
		ttw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.52)
	# Ascending luminous lotus/heal beam + rising golden-emerald sparkles on target.
	_spawn_pillar(root, ally_pos, core, mid, accent, 0.85, 7.0, 0.72)
	var halo := MeshInstance3D.new()
	halo.mesh = FxBuilders.ground_quad(5.0 if is_area else 2.8)
	halo.position = Vector3(ally_pos.x, 0.08, ally_pos.z)
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 4.0, 0.94, false, 1.8)
	halo.material_override = rmat
	root.add_child(halo)
	var htw := world.create_tween()
	htw.tween_property(halo, "position:y", 1.8, 0.72)
	htw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.8)
	_spawn_sparks(root, mid, 34, 1.5, 4.8, 0.75, 2.6, false, 4.4, ally_pos + Vector3(0.0, 0.3, 0.0))
	FxLibrary.admit(world, root, 0.95, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, ally_pos + Vector3(0.0, 1.4, 0.0), mid, 4.6, 11.0, 0.48, FxLibrary.PRIO_SKILL)


static func _cast_bastion(world: Node, caster_pos: Vector3, ally_pos: Vector3, core: Color, mid: Color, rim: Color, accent: Color, is_area: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	if caster_pos.distance_to(ally_pos) > 0.8:
		var bmat := FxShaders.beam_material(core, mid, accent, 3.8, 0.88, 6.0, 3.0)
		var tether := FxBuilders.make_tether(caster_pos + Vector3(0.0, 1.35, 0.0), ally_pos + Vector3(0.0, 1.2, 0.0), 0.15, bmat)
		root.add_child(tether)
		var ttw := world.create_tween()
		ttw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.45)
	# Faceted crystalline radiant barrier dome.
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 2.6 if is_area else 1.55
	sph.height = sph.radius * 2.0
	dome.mesh = sph
	dome.position = ally_pos + Vector3(0.0, 1.15, 0.0)
	dome.scale = Vector3.ONE * 0.35
	var dmat := FxShaders.energy_dome_material(core, mid, rim, 4.0, 0.92, 8.0)
	dome.material_override = dmat
	root.add_child(dome)
	var dtw := world.create_tween()
	dtw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	dtw.tween_property(dome, "scale", Vector3.ONE * 1.1, 0.32)
	dtw.tween_property(dmat, "shader_parameter/alpha", 0.0, 0.65)
	FxLibrary.admit(world, root, 1.05, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, ally_pos + Vector3(0.0, 1.4, 0.0), mid, 4.6, 11.5, 0.48, FxLibrary.PRIO_SKILL)


static func _cast_zeal(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	world.add_child(root)
	# Ascending golden light wings fanning behind the White Mage + halo surge.
	for side in [-1.0, 1.0]:
		for feather in 3:
			var wing := MeshInstance3D.new()
			wing.mesh = FxBuilders.blade_shard_mesh(1.9 - float(feather) * 0.25, 0.28)
			wing.position = Vector3(side * (0.65 + float(feather) * 0.38), 1.45 - float(feather) * 0.16, -0.3)
			wing.rotation = Vector3(-0.2, 0.0, -side * (0.45 + float(feather) * 0.32))
			wing.material_override = FxShaders.beam_material(core, mid, accent, 4.8, 0.95, 5.0, 2.0)
			root.add_child(wing)
			var wtw := world.create_tween()
			wtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			wtw.tween_property(wing, "scale", Vector3(1.3, 1.35, 1.3), 0.35)
			wtw.tween_property(wing, "scale", Vector3(0.05, 0.4, 0.05), 0.4)
	var halo := MeshInstance3D.new()
	halo.mesh = FxBuilders.ground_quad(2.8)
	halo.position = Vector3(0.0, 2.3, 0.0)
	var hmat := FxShaders.rune_ring_material(core, mid, accent, 4.4, 0.94, false, 2.5)
	halo.material_override = hmat
	root.add_child(halo)
	var htw := world.create_tween()
	htw.tween_property(hmat, "shader_parameter/alpha", 0.0, 0.8)
	_spawn_sparks(root, mid, 30, 2.0, 6.0, 0.6, 2.4, true, 4.6, Vector3(0.0, 1.1, 0.0))
	FxLibrary.admit(world, root, 0.9, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.8, 0.0), core, 5.0, 12.0, 0.48, FxLibrary.PRIO_SKILL)


static func _cast_cleanse(world: Node, caster_pos: Vector3, ally_pos: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Purifying sky pillar + shattering dark debuff rings bursting outward.
	_spawn_pillar(root, ally_pos, core, accent, mid, 0.95, 9.5, 0.7)
	_spawn_shockwave(world, ally_pos, core, accent, mid, 3.8, 0.48, FxLibrary.PRIO_SKILL)
	var dark_ring := MeshInstance3D.new()
	dark_ring.mesh = FxBuilders.ground_quad(2.2)
	dark_ring.position = Vector3(ally_pos.x, 1.1, ally_pos.z)
	var dmat := FxShaders.rune_ring_material(Color(0.75, 0.55, 1.0), Color(0.28, 0.08, 0.42), Color(0.08, 0.02, 0.14), 3.0, 0.9, false, -4.0)
	dark_ring.material_override = dmat
	root.add_child(dark_ring)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(dark_ring, "scale", Vector3.ONE * 2.8, 0.42)
	tw.parallel().tween_property(dmat, "shader_parameter/alpha", 0.0, 0.45)
	_spawn_sparks(root, core, 32, 3.0, 7.8, 0.5, 1.5, true, 5.0, ally_pos + Vector3(0.0, 1.0, 0.0))
	FxLibrary.admit(world, root, 0.85, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, ally_pos + Vector3(0.0, 1.6, 0.0), core, 5.4, 13.0, 0.45, FxLibrary.PRIO_SKILL)


static func _cast_sanctuary(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var r := maxf(4.5, radius)
	# Cathedral-grade animated golden rune circle + shimmering Fresnel translucent healing dome + sky light shafts!
	_spawn_ground_rune(world, at, r, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 4.6, FxLibrary.PRIO_ULTIMATE)
	_spawn_pillar(root, Vector3.ZERO, core, mid, accent, 1.65, 16.0, 1.1)
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = r
	sph.height = r * 1.45
	dome.mesh = sph
	dome.position = Vector3(0.0, 0.4, 0.0)
	dome.scale = Vector3(0.25, 0.15, 0.25)
	var dmat := FxShaders.energy_dome_material(core, mid, accent, 2.2, 0.48, 10.0)
	dome.material_override = dmat
	root.add_child(dome)
	var dtw := world.create_tween()
	dtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	dtw.tween_property(dome, "scale", Vector3(1.0, 0.72, 1.0), 0.55)
	dtw.tween_interval(3.2)
	dtw.tween_property(dmat, "shader_parameter/alpha", 0.0, 0.85)
	# Continuous rising HP/MP light motes inside the sanctuary dome.
	var motes := FxBuilders.make_loop_particles(mid, 34, 1.6, r * 0.85, Vector3.UP, 0.8, 2.2, Vector3(0.0, 0.8, 0.0), 0.07, 0.14, false, true, 2.6)
	motes.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(motes)
	FxLibrary.admit(world, root, 4.7, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.6, 0.0), mid, 3.4, 16.0, 0.65, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## BLACK MAGE SKILLS
## ===========================================================================

static func _cast_mana_shield(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Faceted arcane violet-blue hex-barrier sphere + orbiting mana rune ring.
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.5
	sph.height = 3.0
	dome.mesh = sph
	dome.position = Vector3(0.0, 1.15, 0.0)
	dome.scale = Vector3.ONE * 0.35
	var dmat := FxShaders.energy_dome_material(core, mid, rim, 4.2, 0.9, 10.0)
	dome.material_override = dmat
	root.add_child(dome)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(3.6)
	ring.position = Vector3(0.0, 1.15, 0.0)
	ring.rotation.x = 0.28
	var rmat := FxShaders.rune_ring_material(core, accent, rim, 4.0, 0.9, false, -2.5)
	ring.material_override = rmat
	root.add_child(ring)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(dome, "scale", Vector3.ONE * 1.12, 0.3)
	tw.tween_property(dmat, "shader_parameter/alpha", 0.0, 0.6)
	tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.65)
	FxLibrary.admit(world, root, 1.0, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.3, 0.0), mid, 4.2, 10.0, 0.45, FxLibrary.PRIO_SKILL)


static func _cast_shrink(world: Node, caster_pos: Vector3, target_pos: Vector3, core: Color, mid: Color, rim: Color, accent: Color, is_area: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	# Violet curse tether from caster to victim.
	if caster_pos.distance_to(target_pos) > 0.8:
		var bmat := FxShaders.beam_material(core, mid, rim, 4.2, 0.92, -8.0, 5.0)
		var beam := FxBuilders.make_tether(caster_pos + Vector3(0.0, 1.3, 0.0), target_pos + Vector3(0.0, 1.0, 0.0), 0.14, bmat)
		root.add_child(beam)
		var btw := world.create_tween()
		btw.tween_property(bmat, "shader_parameter/alpha", 0.0, 0.42)
	# Imploding purple gravity spiral + contracting hex sigil rings around victim!
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(7.0 if is_area else 4.2)
		ring.position = Vector3(target_pos.x, 0.25 + float(i) * 0.9, target_pos.z)
		var rmat := FxShaders.rune_ring_material(core, accent, rim, 4.4, 0.95, false, 3.8 if i == 0 else -4.2)
		ring.material_override = rmat
		root.add_child(ring)
		var rtw := world.create_tween()
		rtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		rtw.tween_property(ring, "scale", Vector3.ONE * 0.22, 0.55)
		rtw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.65)
	_spawn_sparks(root, accent, 28, 1.2, 4.5, 0.55, -2.0, false, 4.4, target_pos + Vector3(0.0, 1.0, 0.0))
	FxLibrary.admit(world, root, 0.85, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, target_pos + Vector3(0.0, 1.2, 0.0), mid, 4.2, 10.0, 0.4, FxLibrary.PRIO_SKILL)


static func _cast_slumber_mist(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, _hostile: bool) -> void:
	# Expanding dreamy exhale wave from the Black Mage (persistent mist cloud arrives via spawn_zone).
	_spawn_shockwave(world, at, core, mid, rim, radius * 1.05, 0.55, FxLibrary.PRIO_SKILL)
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.0, 0.0)
	world.add_child(root)
	_spawn_sparks(root, accent, 24, 1.6, 4.8, 0.6, 0.6, false, 3.8)
	FxLibrary.admit(world, root, 0.72, FxLibrary.PRIO_SKILL)


static func _zone_slumber_mist(world: Node, at: Vector3, radius: float, dur: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var life := clampf(dur, 2.2, 5.0)
	# Billowing low-lying lavender-indigo Voronoi fog cloud + drifting sleep motes.
	var fog := MeshInstance3D.new()
	fog.mesh = FxBuilders.ground_quad(radius * 2.15)
	fog.position = Vector3(0.0, 0.28, 0.0)
	var fmat := FxShaders.dissolve_material(core, mid, rim, 2.4, 0.72, false, 0.2, 0.9)
	fog.material_override = fmat
	root.add_child(fog)
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, life, FxLibrary.PRIO_ZONE)
	var motes := FxBuilders.make_loop_particles(accent, 28, 1.8, radius * 0.85, Vector3.UP, 0.35, 1.1, Vector3(0.0, 0.25, 0.0), 0.08, 0.16, false, true, 3.8)
	motes.position = Vector3(0.0, 0.2, 0.0)
	root.add_child(motes)
	var tw := world.create_tween()
	tw.tween_interval(maxf(0.5, life - 0.8))
	tw.tween_property(fmat, "shader_parameter/alpha", 0.0, 0.8)
	FxLibrary.admit(world, root, life + 0.1, FxLibrary.PRIO_ZONE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.2, 0.0), mid, 3.6, 10.0, 0.5, FxLibrary.PRIO_ZONE)


static func _cast_dark_bolt(world: Node, at: Vector3, yaw: float, core: Color, mid: Color, rim: Color, accent: Color, _evo: String) -> void:
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip := at + Vector3(0.0, 1.32, 0.0) + forward * 0.55
	var root := Node3D.new()
	root.position = tip
	root.rotation.y = yaw
	world.add_child(root)
	# Vertical arcane cast ring + crackling energy snap at staff tip.
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(1.55)
	ring.rotation.x = PI * 0.5
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 4.8, 0.96, false, -4.5)
	ring.material_override = rmat
	root.add_child(ring)
	var tw := world.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * 1.65, 0.28)
	tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.32)
	_spawn_sparks(root, accent, 22, 2.5, 6.8, 0.34, -1.0, true, 4.8)
	FxLibrary.admit(world, root, 0.42, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, tip, mid, 4.0, 9.5, 0.26, FxLibrary.PRIO_SKILL)


static func _cast_black_rain_cast(world: Node, at: Vector3, _target_pos: Vector3, _radius: float, core: Color, mid: Color, rim: Color, accent: Color, _evo: String, _hostile: bool) -> void:
	# Dark sky-conjuring staff surge (storm cloud & falling rain arrive via spawn_zone).
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 0.5, 8.0, 0.48)
	_spawn_sparks(root, accent, 24, 2.0, 6.2, 0.45, 2.2, true, 4.4, Vector3(0.0, 1.4, 0.0))
	FxLibrary.admit(world, root, 0.58, FxLibrary.PRIO_SKILL)
	FxLibrary.flash_light(world, at + Vector3(0.0, 1.6, 0.0), mid, 4.2, 10.5, 0.35, FxLibrary.PRIO_SKILL)


static func _zone_black_rain(world: Node, at: Vector3, radius: float, dur: float, core: Color, mid: Color, rim: Color, accent: Color, evo: String, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	var life := clampf(dur, 3.5, 10.5)
	# Ominous hovering dark storm cloud canopy overhead.
	var cloud := MeshInstance3D.new()
	cloud.mesh = FxBuilders.ground_quad(radius * 2.25)
	cloud.position = Vector3(0.0, 7.2, 0.0)
	var cmat := FxShaders.dissolve_material(accent, mid, rim, 2.2, 0.88, false, 0.16, 1.6)
	cloud.material_override = cmat
	root.add_child(cloud)
	# Bubbling cursed ground pool shader (+ hostile danger rim if enemy).
	var pool := MeshInstance3D.new()
	pool.mesh = FxBuilders.ground_quad(radius * 2.05)
	pool.position = Vector3(0.0, 0.09, 0.0)
	var pmat := FxShaders.dissolve_material(core, mid, rim, 2.8, 0.78, true, 0.22, 1.8)
	pool.material_override = pmat
	root.add_child(pool)
	_spawn_ground_rune(world, at, radius, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, life, FxLibrary.PRIO_ZONE)
	# Continuous falling dark rain needles (or fire embers / frost sleet on evolution!).
	var rain := FxBuilders.make_loop_particles(
		accent if evo != "" else mid,
		56,
		0.72,
		radius * 0.92,
		Vector3(0.0, -1.0, 0.0),
		9.5,
		13.5,
		Vector3(0.0, -4.0, 0.0),
		0.7,
		1.25,
		true,
		true,
		4.2
	)
	rain.position = Vector3(0.0, 7.0, 0.0)
	root.add_child(rain)
	# Ground splash sparks rising off the cursed pool.
	var splash := FxBuilders.make_loop_particles(core, 24, 0.65, radius * 0.85, Vector3.UP, 1.2, 3.0, Vector3(0.0, -5.0, 0.0), 0.06, 0.13, false, true, 3.8)
	splash.position = Vector3(0.0, 0.2, 0.0)
	root.add_child(splash)
	var tw := world.create_tween()
	tw.tween_interval(maxf(0.6, life - 0.9))
	tw.tween_property(cmat, "shader_parameter/alpha", 0.0, 0.85)
	tw.parallel().tween_property(pmat, "shader_parameter/alpha", 0.0, 0.85)
	FxLibrary.admit(world, root, life + 0.1, FxLibrary.PRIO_ZONE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.4, 0.0), mid, 4.2, 13.0, 0.75, FxLibrary.PRIO_ZONE)


static func _cast_meteor_summon(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, accent: Color) -> void:
	# Dramatic void-fire summoning surge around the Black Mage as the sky tears open.
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_pillar(root, Vector3.ZERO, core, mid, rim, 1.35, 16.0, 0.9)
	_spawn_shockwave(world, at, core, mid, rim, 4.6, 0.5, FxLibrary.PRIO_ULTIMATE)
	_spawn_sparks(root, accent, 40, 2.8, 8.2, 0.65, 2.2, true, 5.2, Vector3(0.0, 1.1, 0.0))
	FxLibrary.admit(world, root, 1.0, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.0, 0.0), mid, 3.4, 14.0, 0.55, FxLibrary.PRIO_ULTIMATE)


static func _zone_meteor(tree: SceneTree, world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	var r := maxf(4.0, radius)
	# Fiery-violet sky rift portal tearing open high above the target zone.
	var rift := MeshInstance3D.new()
	rift.mesh = FxBuilders.ground_quad(r * 2.0)
	rift.position = Vector3(at.x, 16.5, at.z)
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 5.5, 0.98, false, -3.2)
	rift.material_override = rmat
	root.add_child(rift)
	# Warning target rune pulsing on the ground before impact.
	_spawn_ground_rune(world, at, r, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 1.8, FxLibrary.PRIO_ULTIMATE)
	# Jagged flaming meteor plunging at an epic diagonal trajectory!
	var meteor_root := Node3D.new()
	var start_pos := Vector3(at.x - 4.5, 16.5, at.z - 3.5)
	meteor_root.position = start_pos
	root.add_child(meteor_root)
	var rock := MeshInstance3D.new()
	rock.mesh = FxBuilders.jagged_rock_mesh(1.35)
	rock.material_override = FxShaders.dissolve_material(core, mid, rim, 5.2, 1.0, false, 0.02, 3.6)
	meteor_root.add_child(rock)
	var halo := MeshInstance3D.new()
	var hsph := SphereMesh.new()
	hsph.radius = 1.85
	hsph.height = 3.7
	halo.mesh = hsph
	halo.material_override = FxShaders.energy_dome_material(core, accent, rim, 4.8, 0.85, 6.0)
	meteor_root.add_child(halo)
	var trail := FxBuilders.make_loop_particles(mid, 48, 0.45, 0.8, Vector3(0.3, 1.0, 0.25).normalized(), 2.0, 5.5, Vector3(0.0, 1.5, 0.0), 0.18, 0.42, false, true, 5.0)
	meteor_root.add_child(trail)
	var fall_tw := world.create_tween()
	fall_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall_tw.tween_property(meteor_root, "position", Vector3(at.x, 0.8, at.z), 0.5)
	fall_tw.parallel().tween_property(rock, "rotation", Vector3(4.0, 5.0, 3.0), 0.5)
	fall_tw.tween_callback(func () -> void:
		if is_instance_valid(meteor_root):
			meteor_root.visible = false
		_impact_meteor_crater(world, at, r, core, mid, rim, accent, hostile)
		FxLibrary.punch(tree, 0.48))
	var rtw := world.create_tween()
	rtw.tween_interval(0.55)
	rtw.tween_property(rmat, "shader_parameter/alpha", 0.0, 0.45)
	FxLibrary.admit(world, root, 1.25, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, start_pos, accent, 5.5, 16.0, 0.5, FxLibrary.PRIO_ULTIMATE)


static func _impact_meteor_crater(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, accent: Color, hostile: bool) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	# Cataclysmic molten magma crater + glowing fissures + towering shockwave dome + rock debris!
	_spawn_fissure_crater(world, at, radius * 1.08, core, mid, FxPalettes.HOSTILE_RIM if hostile else rim, hostile, 3.2, FxLibrary.PRIO_ULTIMATE)
	var magma := MeshInstance3D.new()
	magma.mesh = FxBuilders.ground_quad(radius * 2.15)
	magma.position = Vector3(0.0, 0.11, 0.0)
	var mmat := FxShaders.dissolve_material(core, mid, rim, 4.4, 0.92, true, 0.16, 2.2)
	magma.material_override = mmat
	root.add_child(magma)
	var mtw := world.create_tween()
	mtw.tween_interval(1.2)
	mtw.tween_property(mmat, "shader_parameter/threshold", 0.82, 1.6)
	mtw.parallel().tween_property(mmat, "shader_parameter/alpha", 0.0, 1.6)
	# Expanding blast hemisphere dome.
	var blast := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius * 0.95
	sph.height = radius * 1.4
	blast.mesh = sph
	blast.position = Vector3(0.0, 0.5, 0.0)
	blast.scale = Vector3.ONE * 0.15
	var bmat := FxShaders.energy_dome_material(core, accent, rim, 3.0, 0.76, 7.0)
	blast.material_override = bmat
	root.add_child(blast)
	var btw := world.create_tween()
	btw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	btw.tween_property(blast, "scale", Vector3(1.25, 0.9, 1.25), 0.45)
	btw.parallel().tween_property(bmat, "shader_parameter/alpha", 0.0, 0.65)
	_spawn_shockwave(world, at, core, accent, rim, radius * 1.65, 0.62, FxLibrary.PRIO_ULTIMATE)
	_spawn_debris_burst(root, Vector3(0.0, 0.4, 0.0), mid, 12, radius * 0.95)
	_spawn_sparks(root, accent, 56, 5.0, 13.5, 0.85, -10.0, true, 3.4, Vector3(0.0, 0.6, 0.0))
	FxLibrary.admit(world, root, 3.0, FxLibrary.PRIO_ULTIMATE)
	FxLibrary.flash_light(world, at + Vector3(0.0, 2.2, 0.0), accent, 4.2, 18.0, 0.6, FxLibrary.PRIO_ULTIMATE)


## ===========================================================================
## SHARED HIGH-CRAFT COMPOSABLE HELPERS
## ===========================================================================

static func _muzzle_burst(world: Node, at: Vector3, core: Color, mid: Color, scale_f: float, prio: int) -> void:
	var root := Node3D.new()
	root.position = at
	world.add_child(root)
	_spawn_sparks(root, mid, int(16 * scale_f), 1.8, 4.8 * scale_f, 0.32, -2.0, true, 2.8)
	FxLibrary.admit(world, root, 0.42, prio)
	FxLibrary.flash_light(world, at, core, 2.2 * scale_f, 7.0, 0.22, prio)


static func _spawn_pillar(parent: Node, at: Vector3, core: Color, mid: Color, rim: Color, radius: float, height: float, life: float) -> void:
	var pillar := MeshInstance3D.new()
	pillar.mesh = FxBuilders.open_cylinder(radius * 0.72, radius, height, 20)
	pillar.position = Vector3(at.x, height * 0.5, at.z)
	pillar.scale = Vector3(0.45, 0.08, 0.45)
	var bmat := FxShaders.beam_material(core, mid, rim, 2.5, 0.62, 5.5, 3.0)
	pillar.material_override = bmat
	parent.add_child(pillar)
	var tw := parent.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pillar, "scale", Vector3(1.15, 1.0, 1.15), life * 0.35)
	tw.parallel().tween_property(bmat, "shader_parameter/alpha", 0.0, life)


static func _spawn_shockwave(world: Node, at: Vector3, core: Color, mid: Color, rim: Color, radius: float, life: float, prio: int) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(2.0)
	ring.position = Vector3(at.x, 0.09, at.z)
	ring.scale = Vector3.ONE * 0.35
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 2.8, 0.82, false, 3.2)
	rmat.set_shader_parameter("fill_strength", 0.03)
	rmat.set_shader_parameter("center_cutout", 0.52)
	ring.material_override = rmat
	world.add_child(ring)
	FxLibrary.admit(world, ring, life + 0.05, prio)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "scale", Vector3.ONE * maxf(1.2, radius), life)
	tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, life)


static func _spawn_ground_rune(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, hostile: bool, life: float, prio: int) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(maxf(1.4, radius * 2.0))
	ring.position = Vector3(at.x, 0.07, at.z)
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 2.2, 0.72, hostile, 1.05)
	rmat.set_shader_parameter("fill_strength", 0.035)
	rmat.set_shader_parameter("center_cutout", 0.52)
	ring.material_override = rmat
	world.add_child(ring)
	FxLibrary.admit(world, ring, life + 0.05, prio)
	var fade_wait := maxf(0.15, life - 0.55)
	var tw := world.create_tween()
	tw.tween_interval(fade_wait)
	tw.tween_property(rmat, "shader_parameter/alpha", 0.0, minf(0.55, life))


static func _spawn_fissure_crater(world: Node, at: Vector3, radius: float, core: Color, mid: Color, rim: Color, hostile: bool, life: float, prio: int) -> void:
	var root := Node3D.new()
	root.position = Vector3(at.x, 0.08, at.z)
	world.add_child(root)
	var fissures := MeshInstance3D.new()
	fissures.mesh = FxBuilders.fissure_star_mesh(maxf(2.0, radius), 8)
	var fmat := FxBuilders.hdr_mat(mid.lerp(core, 0.35), 0.95, 4.8)
	fissures.material_override = fmat
	root.add_child(fissures)
	_spawn_ground_rune(world, at, radius, core, mid, rim, hostile, life, prio)
	var tw := world.create_tween()
	tw.tween_interval(maxf(0.4, life - 0.8))
	tw.tween_property(fmat, "albedo_color:a", 0.0, 0.8)
	FxLibrary.admit(world, root, life + 0.05, prio)


static func _spawn_debris_burst(parent: Node, at: Vector3, tint: Color, count: int, spread_r: float) -> void:
	var rock_mesh := FxBuilders.jagged_rock_mesh(0.24)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.24, 0.22)
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 1.6
	for i in count:
		var a := TAU * float(i) / float(count) + sin(float(i) * 2.1) * 0.25
		var rock := MeshInstance3D.new()
		rock.mesh = rock_mesh
		rock.position = at + Vector3(sin(a) * 0.4, 0.1, cos(a) * 0.4)
		rock.scale = Vector3.ONE * (0.65 + 0.55 * absf(cos(float(i) * 1.7)))
		rock.material_override = mat
		parent.add_child(rock)
		var dist := spread_r * (0.55 + 0.45 * absf(sin(float(i) * 3.1)))
		var peak := Vector3(sin(a) * dist * 0.55, 1.8 + 1.4 * absf(cos(float(i) * 2.3)), cos(a) * dist * 0.55)
		var end_pt := Vector3(sin(a) * dist, 0.05, cos(a) * dist)
		var tw := parent.create_tween()
		tw.tween_property(rock, "position", at + peak, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(rock, "rotation", Vector3(4.0, 3.0, 2.5), 0.55)
		tw.tween_property(rock, "position", at + end_pt, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(rock, "scale", Vector3.ZERO, 0.22)


static func _spawn_sparks(parent: Node, tint: Color, count: int, speed_min: float, speed_max: float, lifetime: float, gravity_y: float, spark: bool, energy: float, offset := Vector3.ZERO) -> void:
	var p := FxBuilders.make_burst_particles(tint, count, speed_min, speed_max, lifetime, gravity_y, 80.0, 0.07, 0.18, spark, true, energy)
	p.position = offset
	parent.add_child(p)
	p.emitting = true
