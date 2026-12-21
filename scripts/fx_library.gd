class_name FxLibrary
extends RefCounted
## Shared combat FX coordinator for LiberEther MMO.
## Preserves the 6-family taxonomy and test_fx_library.gd contract while
## routing all 36 class skills to bespoke multi-layer HDR shader choreographies
## in FxClassKits and distinct buff/debuff body visuals in FxAuras.
## Client-only: headless and the autotest spawn nothing.

const SCHOOL := {
	"paladin": Color(0.95, 0.82, 0.42),
	"warrior": Color(0.72, 0.1, 0.08),
	"assassin": Color(0.46, 0.14, 0.62),
	"archer": Color(0.4, 0.72, 0.28),
	"white_mage": Color(0.95, 0.92, 0.72),
	"black_mage": Color(0.4, 0.1, 0.68),
}

## family is one of slash, impact, projectile, glyph, aura, bolt.
## ultimate marks the six specials.
const SKILLS := {
	"hook": {"family": "slash", "school": "paladin"},
	"aegis": {"family": "aura", "school": "paladin"},
	"blood_pact": {"family": "aura", "school": "paladin"},
	"still_field": {"family": "glyph", "school": "paladin"},
	"sanctum": {"family": "aura", "school": "paladin"},
	"blade_storm": {"family": "slash", "school": "paladin", "ultimate": true},
	"charge": {"family": "impact", "school": "warrior"},
	"war_stomp": {"family": "impact", "school": "warrior"},
	"crushing_leap": {"family": "impact", "school": "warrior"},
	"second_wind": {"family": "aura", "school": "warrior"},
	"keen_edge": {"family": "aura", "school": "warrior"},
	"unbreakable": {"family": "aura", "school": "warrior", "ultimate": true},
	"shadow_blink": {"family": "bolt", "school": "assassin"},
	"vanish": {"family": "aura", "school": "assassin"},
	"blinding_powder": {"family": "glyph", "school": "assassin"},
	"killer_instinct": {"family": "aura", "school": "assassin"},
	"adrenaline": {"family": "aura", "school": "assassin"},
	"shadow_clones": {"family": "impact", "school": "assassin", "ultimate": true},
	"pinning_shot": {"family": "projectile", "school": "archer"},
	"arrow_rain": {"family": "glyph", "school": "archer"},
	"backstep_volley": {"family": "projectile", "school": "archer"},
	"fade": {"family": "aura", "school": "archer"},
	"explosive_trap": {"family": "glyph", "school": "archer"},
	"predator": {"family": "aura", "school": "archer", "ultimate": true},
	"white_rain": {"family": "bolt", "school": "white_mage"},
	"cure": {"family": "aura", "school": "white_mage"},
	"bastion": {"family": "aura", "school": "white_mage"},
	"zeal": {"family": "aura", "school": "white_mage"},
	"cleanse": {"family": "aura", "school": "white_mage"},
	"sanctuary": {"family": "glyph", "school": "white_mage", "ultimate": true},
	"mana_shield": {"family": "aura", "school": "black_mage"},
	"shrink": {"family": "bolt", "school": "black_mage"},
	"slumber_mist": {"family": "glyph", "school": "black_mage"},
	"dark_bolt": {"family": "bolt", "school": "black_mage"},
	"black_rain": {"family": "glyph", "school": "black_mage"},
	"meteor": {"family": "impact", "school": "black_mage", "ultimate": true},
	"golpe_bolt_white": {"family": "bolt", "school": "white_mage"},
	"golpe_bolt_black": {"family": "bolt", "school": "black_mage"},
}

const AURA_STATUSES := {
	"aegis": "paladin",
	"leech": "paladin",
	"skill_ward": "paladin",
	"blade_storm": "paladin",
	"crit_buff": "warrior",
	"unbreakable": "warrior",
	"regen": "warrior",
	"hot": "warrior",
	"absorb": "white_mage",
	"bless": "white_mage",
	"damage_buff": "white_mage",
	"haste": "white_mage",
	"sanctuary": "white_mage",
	"mana_shield": "black_mage",
	"stealth": "assassin",
	"stun": "warrior",
	"root": "paladin",
	"silence": "paladin",
	"blind": "assassin",
	"sleep": "black_mage",
	"slow": "black_mage",
	"shrink": "black_mage",
	"dot": "black_mage",
	"vulnerability": "warrior",
	"provoke": "paladin",
}

## Priority tiers so minor sparks never evict active ground zones or ultimates.
const PRIO_SPARK := 0
const PRIO_SKILL := 1
const PRIO_ZONE := 2
const PRIO_ULTIMATE := 3

## Effect & light budgets. Raised with priority eviction to keep 6v6 fights smooth.
const MAX_FX := 96
const MAX_LIGHTS := 8
## The six signature keys, also asserted by the unit test.
const ULTIMATES := ["blade_storm", "unbreakable", "shadow_clones", "predator", "sanctuary", "meteor"]

## Each entry: {"node": Node, "prio": int}
static var _live_fx: Array = []
static var _live_lights: Array = []


## Pure FIFO budget rule, split from node work so the unit test can run it
## headless: evict the oldest entries until one more fits. Returns them.
static func budget_evict(list: Array, cap: int) -> Array:
	var evicted: Array = []
	while list.size() >= cap and not list.is_empty():
		evicted.append(list.pop_front())
	return evicted


## Priority-aware eviction for live FX/light queues: evicts the oldest entry
## of the lowest priority strictly <= incoming_prio (or overall lowest if full).
static func priority_evict(entries: Array, cap: int, incoming_prio: int) -> Array:
	var evicted: Array = []
	while entries.size() >= cap and not entries.is_empty():
		var victim_idx := -1
		var lowest_prio := 999
		for i in entries.size():
			var item: Variant = entries[i]
			var p := int(item.get("prio", 0)) if item is Dictionary else 0
			if p < lowest_prio:
				lowest_prio = p
				victim_idx = i
				if p == 0:
					break
		# Never let a low-priority spark evict an ultimate or active zone.
		if lowest_prio > incoming_prio:
			break
		if victim_idx < 0:
			victim_idx = 0
		evicted.append(entries.pop_at(victim_idx))
	return evicted


static func family_for(key: String) -> String:
	var row: Dictionary = SKILLS.get(key, {})
	return str(row.get("family", ""))


static func school_for(key: String) -> String:
	var row: Dictionary = SKILLS.get(key, {})
	return str(row.get("school", ""))


static func is_ultimate(key: String) -> bool:
	return bool(SKILLS.get(key, {}).get("ultimate", false))


static func color_for_key(key: String) -> Color:
	var row: Dictionary = SKILLS.get(key, {})
	return SCHOOL.get(str(row.get("school", "")), Color(0.8, 0.8, 0.8))


static func color_for_class(class_code: String) -> Color:
	return SCHOOL.get(class_code, Color(0.8, 0.8, 0.8))


static func palette_for(key: String, evolution := "", hostile := false) -> Dictionary:
	var school := school_for(key)
	if school.is_empty():
		school = "paladin"
	return FxPalettes.for_skill(key, school, evolution, hostile)


static func spawn_cast(tree: SceneTree, key: String, at: Vector3, yaw: float, ctx: Dictionary = {}) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	if FxMobKits.has_skill(key):
		FxMobKits.play_cast(tree, world, key, at, yaw, ctx)
		var heavy := key in ["ogre_greatclub_smash", "warchief_leap", "orc_battle_cry", "warchief_sundering_cleave"]
		punch(tree, 0.14 if heavy else 0.055)
		return
	if family_for(key) == "":
		return
	var evo := str(ctx.get("evolution", ""))
	var hostile := bool(ctx.get("hostile", false))
	var pal := palette_for(key, evo, hostile)
	FxClassKits.play_cast(tree, world, key, at, yaw, pal, ctx)
	if is_ultimate(key):
		punch(tree, 0.36)
	else:
		punch(tree, 0.045)


static func spawn_impact(tree: SceneTree, key: String, at: Vector3, ctx: Dictionary = {}) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var evo := str(ctx.get("evolution", ""))
	var hostile := bool(ctx.get("hostile", false))
	var pal := palette_for(key, evo, hostile)
	FxClassKits.play_impact(tree, world, key, at, pal, ctx)
	if key == "meteor" or is_ultimate(key):
		punch(tree, 0.32)


## One landed melee hit: directional spark fan + crisp impact flash (enhanced on crit/kill).
static func spawn_hit(tree: SceneTree, at: Vector3, crit: bool, killed: bool) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var core := Color(1.0, 0.98, 0.85) if crit else Color(1.0, 0.9, 0.65)
	var mid := Color(1.0, 0.72, 0.22) if crit else Color(0.98, 0.65, 0.25)
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.05, 0.0)
	world.add_child(root)
	# Bright central hit flash core.
	var flash := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24 if crit else 0.15
	sph.height = sph.radius * 2.0
	flash.mesh = sph
	flash.material_override = FxBuilders.hdr_mat(core, 0.95, 5.2 if crit else 3.5)
	root.add_child(flash)
	# Directional hot sparks.
	var sparks := FxBuilders.make_burst_particles(
		mid,
		26 if crit else 14,
		3.2 if crit else 2.0,
		7.8 if crit else 4.8,
		0.36 if crit else 0.24,
		-6.5,
		85.0,
		0.08,
		0.19 if crit else 0.13,
		true,
		true,
		4.8 if crit else 3.4
	)
	root.add_child(sparks)
	sparks.emitting = true
	if crit or killed:
		# Crisp horizontal impact ring on crits and killing blows.
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(1.6 if killed else 1.2)
		ring.position = Vector3(0.0, -0.1, 0.0)
		var rmat := FxShaders.rune_ring_material(core, mid, Color(1.0, 0.32, 0.12), 4.5, 0.9, false, 3.0)
		ring.material_override = rmat
		root.add_child(ring)
		var rt := world.create_tween()
		rt.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		rt.tween_property(ring, "scale", Vector3.ONE * (2.6 if killed else 1.9), 0.28)
		rt.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.28)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(flash, "scale", Vector3.ONE * (2.4 if crit else 1.6), 0.14)
	tw.parallel().tween_property(flash, ^"material_override:albedo_color:a", 0.0, 0.16)
	admit(world, root, 0.45, PRIO_SKILL if (crit or killed) else PRIO_SPARK)
	flash_light(world, at + Vector3(0.0, 1.2, 0.0), mid, 4.2 if killed else (3.4 if crit else 2.2), 9.0 if killed else 6.5, 0.24, PRIO_SKILL if crit else PRIO_SPARK)


## The Golpe's own arc: shader-driven HDR crescent sweep escalating 1 -> 2 -> 3.
## Variant 0 = diagonal cleave, 1 = wider reverse backhand, 2 = epic dual-arc finisher.
static func slash_arc(tree: SceneTree, at: Vector3, yaw: float, tint: Color, variant: int) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var step := posmod(variant, 3)
	var core := tint.lightened(0.72 if step == 2 else 0.65)
	var rim := tint.darkened(0.45)
	var root := Node3D.new()
	root.position = at + Vector3(0.0, 1.15 if step == 2 else 1.12, 0.0)
	match step:
		0:
			root.rotation = Vector3(0.24, yaw, 0.42)
		1:
			root.rotation = Vector3(-0.18, yaw, -0.40)
		_:
			root.rotation = Vector3(0.10, yaw, PI * 0.48)
	world.add_child(root)
	var inner_r := 0.62 if step == 0 else (0.66 if step == 1 else 0.72)
	var outer_r := 2.15 if step == 0 else (2.38 if step == 1 else 2.75)
	var arc_rad := 2.55 if step == 0 else (2.75 if step == 1 else 3.05)
	var energy := 4.4 if step == 0 else (5.0 if step == 1 else 5.8)
	var blade := MeshInstance3D.new()
	blade.mesh = FxBuilders.crescent_mesh(inner_r, outer_r, arc_rad, 28)
	var smat := FxShaders.slash_material(core, tint, rim, energy, 0.0, 0.96)
	blade.material_override = smat
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(blade)
	var smat2: ShaderMaterial = null
	if step == 2:
		# Secondary cross-flash crescent + crisp shock ring on Hit 3 finisher.
		var blade2 := MeshInstance3D.new()
		blade2.mesh = FxBuilders.crescent_mesh(0.85, 2.35, 2.6, 24)
		blade2.rotation = Vector3(0.0, 0.0, -PI * 0.42)
		smat2 = FxShaders.slash_material(Color.WHITE, core, tint, 5.2, 0.0, 0.88)
		blade2.material_override = smat2
		blade2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blade2)
		flash_light(world, at + Vector3(0.0, 1.2, 0.0) + Vector3(sin(yaw), 0.0, cos(yaw)) * 1.1, tint, 3.6, 7.5, 0.22, PRIO_SPARK)
	var spark_count := 14 if step == 0 else (18 if step == 1 else 28)
	var sparks := FxBuilders.make_burst_particles(tint, spark_count, 2.0, 5.2 if step == 2 else 4.4, 0.28 if step == 2 else 0.24, -2.5, 70.0, 0.06, 0.14 if step == 2 else 0.12, true, true, 4.2)
	sparks.position = Vector3(0.0, 0.0, 1.25 if step == 2 else 1.15)
	root.add_child(sparks)
	sparks.emitting = true
	admit(world, root, 0.42 if step == 2 else 0.36, PRIO_SPARK)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var end_scale := 1.38 if step == 2 else (1.28 if step == 1 else 1.22)
	tw.tween_property(root, "scale", Vector3.ONE * end_scale, 0.18 if step == 2 else 0.16)
	tw.parallel().tween_property(smat, "shader_parameter/progress", 1.18, 0.26 if step == 2 else 0.24)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.32 if step == 2 else 0.28)
	if smat2 != null:
		tw.parallel().tween_property(smat2, "shader_parameter/progress", 1.18, 0.24)
		tw.parallel().tween_property(smat2, "shader_parameter/alpha", 0.0, 0.28)


## The archer's snap: crisp emerald wind-snap ring + string flash escalating 1 -> 2 -> 3.
static func bow_flash(tree: SceneTree, at: Vector3, yaw: float, tint: Color, variant: int = 0) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var step := posmod(variant, 3)
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip := at + Vector3(0.0, 1.22, 0.0) + forward * 0.45
	var root := Node3D.new()
	root.position = tip
	root.rotation = Vector3(0.0, yaw, 0.0)
	world.add_child(root)
	# Vertical muzzle shock ring facing along +Z.
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(1.30 if step == 2 else (1.08 if step == 1 else 0.95))
	ring.rotation.x = PI * 0.5
	var rmat := FxShaders.rune_ring_material(tint.lightened(0.65), tint, tint.darkened(0.4), 4.6 if step == 2 else 3.6, 0.92, false, 4.5)
	ring.material_override = rmat
	root.add_child(ring)
	# Sharp forward wind streak.
	var streak := MeshInstance3D.new()
	streak.mesh = FxBuilders.open_cylinder(0.01, 0.16 if step == 2 else 0.12, 1.85 if step == 2 else 1.35, 10)
	streak.rotation.x = PI * 0.5
	streak.position = Vector3(0.0, 0.0, 0.72 if step == 2 else 0.55)
	streak.material_override = FxShaders.beam_material(tint.lightened(0.7), tint, tint.darkened(0.4), 4.8 if step == 2 else 4.0, 0.92, 6.5, 2.0)
	root.add_child(streak)
	if step == 2:
		var sparks := FxBuilders.make_burst_particles(tint, 18, 2.0, 5.0, 0.26, -1.0, 55.0, 0.05, 0.12, true, true, 4.2)
		root.add_child(sparks)
		sparks.emitting = true
		flash_light(world, tip, tint, 3.0, 6.5, 0.18, PRIO_SPARK)
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "scale", Vector3.ONE * (1.95 if step == 2 else 1.65), 0.22)
	tw.parallel().tween_property(rmat, "shader_parameter/alpha", 0.0, 0.24)
	tw.parallel().tween_property(streak, "scale", Vector3(0.35, 1.6 if step == 2 else 1.4, 0.35), 0.20)
	admit(world, root, 0.30, PRIO_SPARK)


## A charge flash at the staff tip when a mage's Golpe leaves the hand.
## Variant 0 = dart (arcane ring + burst), 1 = orb (converging flare), 2 = lance (piercing beam snap).
static func staff_flash(tree: SceneTree, at: Vector3, yaw: float, tint: Color, variant: int = 0) -> void:
	if not _live(tree):
		return
	var world := _world(tree)
	if world == null:
		return
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip := at + Vector3(0.0, 1.28, 0.0) + forward * 0.45
	var shape := posmod(variant, 3)
	var core := tint.lightened(0.6)
	var rim := tint.darkened(0.45)
	var root := Node3D.new()
	root.position = tip
	root.rotation = Vector3(0.0, yaw, 0.0)
	world.add_child(root)
	# Mini vertical cast sigil ring at the staff tip.
	var sigil := MeshInstance3D.new()
	sigil.mesh = FxBuilders.ground_quad(1.48 if shape == 2 else (1.30 if shape == 1 else 0.98))
	sigil.rotation.x = PI * 0.5
	var smat := FxShaders.rune_ring_material(core, tint, rim, 5.2 if shape == 2 else 4.2, 0.96, false, 3.6)
	sigil.material_override = smat
	root.add_child(sigil)
	if shape == 2:
		var lance := MeshInstance3D.new()
		lance.mesh = FxBuilders.open_cylinder(0.02, 0.18, 2.25, 10)
		lance.rotation.x = PI * 0.5
		lance.position = Vector3(0.0, 0.0, 1.05)
		lance.material_override = FxShaders.beam_material(Color.WHITE, core, tint, 5.6, 0.96, 7.5, 2.2)
		root.add_child(lance)
	var sparks := FxBuilders.make_burst_particles(tint, 24 if shape == 2 else (18 if shape == 1 else 12), 1.8, 5.0 if shape == 2 else 4.4, 0.30, -1.0, 65.0, 0.06, 0.15 if shape == 2 else 0.14, shape != 1, true, 4.4)
	root.add_child(sparks)
	sparks.emitting = true
	var tw := world.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sigil, "scale", Vector3.ONE * (1.95 if shape == 2 else (1.72 if shape == 1 else 1.42)), 0.24)
	tw.parallel().tween_property(smat, "shader_parameter/alpha", 0.0, 0.26)
	admit(world, root, 0.36, PRIO_SPARK)
	flash_light(world, tip, tint, 4.0 if shape == 2 else (3.4 if shape == 1 else 2.4), 8.5 if shape == 2 else (7.5 if shape == 1 else 5.5), 0.22, PRIO_SPARK)
	punch(tree, 0.065 if shape == 2 else 0.035)


## A long-lived glow light (a projectile), inside the priority light budget.
static func attach_light(holder: Node3D, tint: Color, energy: float, range_m: float, prio := PRIO_SKILL) -> void:
	if _quiet():
		return
	var evicted := priority_evict(_live_lights, MAX_LIGHTS, prio)
	for entry in evicted:
		var old_node: Variant = entry.get("node") if entry is Dictionary else entry
		if is_instance_valid(old_node):
			old_node.queue_free()
	if _live_lights.size() >= MAX_LIGHTS:
		return
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	holder.add_child(light)
	var rec := {"node": light, "prio": prio}
	_live_lights.append(rec)
	light.tree_exited.connect(func () -> void:
		_live_lights.erase(rec))


static func spawn_zone(tree: SceneTree, key: String, at: Vector3, radius: float, ctx: Dictionary = {}) -> void:
	if not _live(tree) or key == "":
		return
	var world := _world(tree)
	if world == null:
		return
	if FxMobKits.has_skill(key):
		FxMobKits.play_zone(tree, world, key, at, radius, ctx)
		return
	var evo := str(ctx.get("evolution", ""))
	var hostile := bool(ctx.get("hostile", false))
	var pal := palette_for(key, evo, hostile)
	FxClassKits.play_zone(tree, world, key, at, radius, pal, ctx)


static func sync_auras(pawn: Node3D, active: Dictionary) -> void:
	if pawn == null or _quiet():
		return
	FxAuras.sync(pawn, active)


static func punch(tree: SceneTree, amplitude: float) -> void:
	if not _live(tree) or amplitude <= 0.0:
		return
	for node in tree.get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and pawn.get("arm") != null and pawn.has_method("_trigger_shake"):
			pawn._trigger_shake(amplitude)
			return


## Admit one effect node into the priority budget, then free it when its life ends.
static func admit(parent: Node, node: Node, life: float, prio := PRIO_SKILL) -> void:
	var evicted := priority_evict(_live_fx, MAX_FX, prio)
	for entry in evicted:
		var old_node: Variant = entry.get("node") if entry is Dictionary else entry
		if is_instance_valid(old_node):
			old_node.queue_free()
	if _live_fx.size() >= MAX_FX:
		if is_instance_valid(node):
			node.queue_free()
		return
	var rec := {"node": node, "prio": prio}
	_live_fx.append(rec)
	node.tree_exited.connect(func () -> void:
		_live_fx.erase(rec))
	var timer := parent.get_tree().create_timer(maxf(0.05, life))
	timer.timeout.connect(func () -> void:
		_live_fx.erase(rec)
		if is_instance_valid(node):
			node.queue_free())


## One short OmniLight flash, inside the priority light budget.
static func flash_light(parent: Node, at: Vector3, tint: Color, energy: float, range_m: float, life: float, prio := PRIO_SKILL) -> void:
	var evicted := priority_evict(_live_lights, MAX_LIGHTS, prio)
	for entry in evicted:
		var old_node: Variant = entry.get("node") if entry is Dictionary else entry
		if is_instance_valid(old_node):
			old_node.queue_free()
	if _live_lights.size() >= MAX_LIGHTS:
		return
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	parent.add_child(light)
	var rec := {"node": light, "prio": prio}
	_live_lights.append(rec)
	light.tree_exited.connect(func () -> void:
		_live_lights.erase(rec))
	var tween := parent.create_tween()
	tween.tween_property(light, "light_energy", 0.0, maxf(0.05, life))
	tween.tween_callback(func () -> void:
		_live_lights.erase(rec)
		if is_instance_valid(light):
			light.queue_free())


static func _quiet() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	# The unit runner compiles this file before the Game autoload name is in
	# scope, so the autotest flag is read off the node.
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return true
	var game := loop.root.get_node_or_null("Game")
	return game != null and bool(game.get("autotest"))


static func _live(tree: SceneTree) -> bool:
	return tree != null and not _quiet()


static func _world(tree: SceneTree) -> Node:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		world = tree.current_scene
	return world
