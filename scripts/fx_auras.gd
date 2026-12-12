class_name FxAuras
extends RefCounted
## Distinct 3D persistent status visuals attached to pawns for every active
## buff and debuff in FxLibrary.AURA_STATUSES. Designed to keep pawn models,
## silhouettes, and overhead HP bars clearly readable in busy PvP fights.

const SUPPORTED_STATUSES := [
	"aegis", "leech", "skill_ward", "blade_storm", "crit_buff", "unbreakable", "regen", "hot",
	"absorb", "bless", "damage_buff", "haste", "sanctuary", "mana_shield",
	"stealth", "stun", "root", "silence", "blind", "sleep", "slow", "shrink",
	"dot", "vulnerability", "provoke",
]


static func has_status(key: String) -> bool:
	return SUPPORTED_STATUSES.has(key)


static func sync(pawn: Node3D, active: Dictionary) -> void:
	var have: Dictionary = pawn.get("_aura_nodes")
	if have == null:
		return
	for key in FxLibrary.AURA_STATUSES:
		var k := str(key)
		var want := active.has(k)
		var node: Node = have.get(k)
		if want and (node == null or not is_instance_valid(node)):
			var aura := _build_status(k)
			if aura != null:
				pawn.add_child(aura)
				have[k] = aura
		elif not want and node != null:
			if is_instance_valid(node):
				node.queue_free()
			have.erase(k)


static func _build_status(key: String) -> Node3D:
	match key:
		# ====================== BUFFS ======================
		"aegis":
			return _orbit_plates(Color(1.0, 0.96, 0.8), Color(0.98, 0.82, 0.34), Color(0.7, 0.42, 0.08), 3, 1.05, 1.15, 1.8)
		"skill_ward":
			return _orbit_plates(Color(1.0, 0.98, 0.86), Color(0.85, 0.94, 1.0), Color(0.96, 0.82, 0.35), 4, 1.2, 1.35, -2.1)
		"blade_storm":
			return _blade_storm_aura()
		"leech":
			return _foot_ring_and_motes(Color(1.0, 0.78, 0.74), Color(0.92, 0.14, 0.24), Color(0.45, 0.02, 0.08), 2.3, 14, true)
		"mana_shield":
			return _shell_aura(Color(0.85, 0.94, 1.0), Color(0.36, 0.5, 1.0), Color(0.45, 0.14, 0.88), 1.15, 0.42, 9.0)
		"absorb":
			return _shell_aura(Color(0.96, 1.0, 1.0), Color(0.68, 0.9, 1.0), Color(0.96, 0.88, 0.52), 1.08, 0.36, 7.0)
		"crit_buff":
			return _mote_aura(Color(1.0, 0.48, 0.16), 18, 0.75, 0.75, Vector3.UP, 0.8, 2.2, true, 4.2)
		"unbreakable":
			return _shell_aura(Color(1.0, 0.86, 0.72), Color(0.92, 0.28, 0.16), Color(0.45, 0.08, 0.06), 1.2, 0.4, 8.0)
		"damage_buff", "bless":
			return _halo_and_motes(Color(1.0, 0.98, 0.85), Color(1.0, 0.84, 0.35), Color(0.95, 0.62, 0.18), 2.15, 12)
		"haste":
			return _haste_aura()
		"regen", "hot":
			return _foot_ring_and_motes(Color(0.88, 1.0, 0.82), Color(0.36, 0.95, 0.46), Color(0.12, 0.48, 0.2), 2.1, 14, false)
		"sanctuary":
			return _halo_and_motes(Color(1.0, 1.0, 0.92), Color(0.96, 0.9, 0.55), Color(0.55, 0.88, 1.0), 2.25, 16)
		"stealth":
			return _mote_aura(Color(0.68, 0.56, 0.92), 10, 0.85, 0.65, Vector3.UP, 0.2, 0.7, false, 1.8)

		# ====================== DEBUFFS ======================
		"stun":
			return _stun_stars()
		"root":
			return _root_snare()
		"silence":
			return _silence_sigil()
		"blind":
			return _blind_haze()
		"sleep":
			return _sleep_motes()
		"slow":
			return _slow_frost()
		"shrink":
			return _shrink_rings()
		"dot":
			return _mote_aura(Color(0.88, 0.26, 0.96), 16, 0.7, 0.6, Vector3.UP, 0.9, 2.2, false, 3.8)
		"vulnerability", "provoke":
			return _foot_ring_and_motes(Color(1.0, 0.8, 0.72), Color(1.0, 0.28, 0.2), Color(0.55, 0.05, 0.05), 2.3, 10, true)
		_:
			return _mote_aura(Color(0.85, 0.85, 0.95), 10, 0.9, 0.6, Vector3.UP, 0.3, 0.8, false, 2.2)


static func _blade_storm_aura() -> Node3D:
	var root := AuraSpinner.new(5.4)
	root.position = Vector3(0.0, 1.05, 0.0)
	var bmat := FxShaders.beam_material(Color(1.0, 0.92, 0.64), Color(0.95, 0.68, 0.16), Color(0.58, 0.28, 0.04), 1.85, 0.82, 6.0, 2.0)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var blade := MeshInstance3D.new()
		blade.mesh = FxBuilders.blade_shard_mesh(1.5, 0.24)
		blade.position = Vector3(sin(a) * 2.05, 0.0, cos(a) * 2.05)
		blade.rotation = Vector3(PI * 0.45, a + PI * 0.5, 0.15)
		blade.material_override = bmat
		root.add_child(blade)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(4.8)
	ring.position = Vector3(0.0, -0.96, 0.0)
	var rmat := FxShaders.rune_ring_material(Color(1.0, 0.92, 0.68), Color(0.92, 0.68, 0.18), Color(0.58, 0.30, 0.04), 1.35, 0.48, false, 2.8)
	rmat.set_shader_parameter("fill_strength", 0.02)
	rmat.set_shader_parameter("center_cutout", 0.56)
	ring.material_override = rmat
	root.add_child(ring)
	return root


static func _orbit_plates(core: Color, mid: Color, rim: Color, count: int, radius: float, height: float, speed: float) -> Node3D:
	var root := AuraSpinner.new(speed)
	root.position = Vector3(0.0, height, 0.0)
	var mat := FxShaders.energy_dome_material(core, mid, rim, 2.5, 0.74, 8.0)
	for i in count:
		var a := TAU * float(i) / float(count)
		var plate := MeshInstance3D.new()
		plate.mesh = FxBuilders.blade_shard_mesh(0.72, 0.28)
		plate.position = Vector3(sin(a) * radius, 0.0, cos(a) * radius)
		plate.rotation = Vector3(0.0, a, 0.0)
		plate.material_override = mat
		root.add_child(plate)
	return root


static func _shell_aura(core: Color, mid: Color, rim: Color, radius: float, alpha: float, hex_scale: float) -> Node3D:
	var root := Node3D.new()
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.1
	dome.mesh = sph
	dome.position = Vector3(0.0, 1.1, 0.0)
	dome.material_override = FxShaders.energy_dome_material(core, mid, rim, 2.0, alpha * 0.78, hex_scale)
	root.add_child(dome)
	return root


static func _foot_ring_and_motes(core: Color, mid: Color, rim: Color, diameter: float, mote_count: int, streak: bool) -> Node3D:
	var root := Node3D.new()
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(diameter)
	ring.position = Vector3(0.0, 0.08, 0.0)
	var rmat := FxShaders.rune_ring_material(core, mid, rim, 2.1, 0.62, false, 1.4)
	rmat.set_shader_parameter("fill_strength", 0.035)
	rmat.set_shader_parameter("center_cutout", 0.50)
	ring.material_override = rmat
	root.add_child(ring)
	var p := FxBuilders.make_loop_particles(mid, mote_count, 0.95, diameter * 0.35, Vector3.UP, 0.6, 1.7, Vector3(0.0, 0.5, 0.0), 0.05, 0.11, streak, true, 2.5)
	p.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(p)
	return root


static func _halo_and_motes(core: Color, mid: Color, rim: Color, height: float, count: int) -> Node3D:
	var root := Node3D.new()
	var halo := MeshInstance3D.new()
	halo.mesh = FxBuilders.ground_quad(1.45)
	halo.position = Vector3(0.0, height, 0.0)
	var hmat := FxShaders.rune_ring_material(core, mid, rim, 2.2, 0.64, false, 1.6)
	hmat.set_shader_parameter("fill_strength", 0.03)
	hmat.set_shader_parameter("center_cutout", 0.50)
	halo.material_override = hmat
	root.add_child(halo)
	var p := FxBuilders.make_loop_particles(mid, count, 1.0, 0.65, Vector3.UP, 0.4, 1.2, Vector3(0.0, 0.4, 0.0), 0.05, 0.1, false, true, 2.4)
	p.position = Vector3(0.0, 0.9, 0.0)
	root.add_child(p)
	return root


static func _haste_aura() -> Node3D:
	var root := AuraSpinner.new(6.2)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.crescent_mesh(0.65, 1.05, 3.4, 20)
	ring.position = Vector3(0.0, 0.95, 0.0)
	ring.material_override = FxShaders.slash_material(Color(0.86, 1.0, 1.0), Color(0.32, 0.92, 1.0), Color(0.28, 0.25, 0.92), 3.4, 0.0, 0.72)
	root.add_child(ring)
	var p := FxBuilders.make_loop_particles(Color(0.45, 0.96, 1.0), 14, 0.6, 0.65, Vector3.UP, 1.2, 2.8, Vector3(0.0, 0.8, 0.0), 0.05, 0.1, true, true, 3.8)
	p.position = Vector3(0.0, 0.5, 0.0)
	root.add_child(p)
	return root


static func _stun_stars() -> Node3D:
	var root := AuraSpinner.new(4.2)
	root.position = Vector3(0.0, 2.38, 0.0)
	var star_mat := FxBuilders.hdr_mat(Color(1.0, 0.92, 0.35), 0.96, 4.4)
	for i in 3:
		var a := TAU * float(i) / 3.0
		var star := MeshInstance3D.new()
		star.mesh = FxBuilders.blade_shard_mesh(0.34, 0.16)
		star.position = Vector3(sin(a) * 0.55, 0.0, cos(a) * 0.55)
		star.rotation.z = PI * 0.25
		star.material_override = star_mat
		root.add_child(star)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(1.25)
	ring.material_override = FxShaders.rune_ring_material(Color(1.0, 0.98, 0.82), Color(1.0, 0.84, 0.25), Color(0.8, 0.42, 0.08), 3.2, 0.75, false, 3.5)
	root.add_child(ring)
	return root


static func _root_snare() -> Node3D:
	var root := Node3D.new()
	var snare := MeshInstance3D.new()
	snare.mesh = FxBuilders.ground_quad(2.05)
	snare.position = Vector3(0.0, 0.09, 0.0)
	snare.material_override = FxShaders.rune_ring_material(Color(1.0, 0.92, 0.68), Color(0.95, 0.64, 0.2), Color(0.55, 0.24, 0.05), 3.6, 0.88, false, -1.2)
	root.add_child(snare)
	# Vertical amber binding bars gripping ankles.
	var bar_mat := FxBuilders.hdr_mat(Color(0.98, 0.74, 0.26), 0.9, 3.6)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var bar := MeshInstance3D.new()
		bar.mesh = FxBuilders.blade_shard_mesh(0.75, 0.1)
		bar.position = Vector3(sin(a) * 0.58, 0.35, cos(a) * 0.58)
		bar.rotation = Vector3(-0.22 * cos(a), a, 0.22 * sin(a))
		bar.material_override = bar_mat
		root.add_child(bar)
	return root


static func _silence_sigil() -> Node3D:
	var root := AuraSpinner.new(-2.4)
	root.position = Vector3(0.0, 2.08, 0.0)
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(1.3)
	ring.material_override = FxShaders.rune_ring_material(Color(0.95, 0.96, 1.0), Color(0.76, 0.82, 0.95), Color(0.4, 0.46, 0.68), 3.6, 0.88, false, -2.5)
	root.add_child(ring)
	# Crossed glowing lock bar.
	var bar := MeshInstance3D.new()
	bar.mesh = FxBuilders.open_cylinder(0.04, 0.04, 1.05, 8)
	bar.rotation.z = PI * 0.5
	bar.material_override = FxBuilders.hdr_mat(Color(0.92, 0.95, 1.0), 0.95, 4.2)
	root.add_child(bar)
	return root


static func _blind_haze() -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0.0, 1.85, 0.0)
	var p := FxBuilders.make_loop_particles(Color(0.45, 0.2, 0.65), 14, 0.75, 0.42, Vector3.UP, 0.2, 0.65, Vector3(0.0, 0.1, 0.0), 0.09, 0.18, false, false, 1.8)
	root.add_child(p)
	return root


static func _sleep_motes() -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0.0, 1.95, 0.0)
	var p := FxBuilders.make_loop_particles(Color(0.72, 0.64, 1.0), 12, 1.4, 0.45, Vector3.UP, 0.35, 0.9, Vector3(0.0, 0.25, 0.0), 0.08, 0.16, false, true, 3.8)
	root.add_child(p)
	return root


static func _slow_frost() -> Node3D:
	var root := Node3D.new()
	var ring := MeshInstance3D.new()
	ring.mesh = FxBuilders.ground_quad(2.0)
	ring.position = Vector3(0.0, 0.09, 0.0)
	ring.material_override = FxShaders.rune_ring_material(Color(0.92, 0.99, 1.0), Color(0.38, 0.82, 1.0), Color(0.12, 0.32, 0.78), 3.4, 0.85, false, 0.75)
	root.add_child(ring)
	var p := FxBuilders.make_loop_particles(Color(0.6, 0.92, 1.0), 12, 0.85, 0.75, Vector3.DOWN, 0.3, 0.8, Vector3(0.0, -0.6, 0.0), 0.05, 0.1, false, true, 3.6)
	p.position = Vector3(0.0, 1.4, 0.0)
	root.add_child(p)
	return root


static func _shrink_rings() -> Node3D:
	var root := AuraSpinner.new(-3.6)
	root.position = Vector3(0.0, 0.85, 0.0)
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = FxBuilders.ground_quad(1.4 - float(i) * 0.35)
		ring.position = Vector3(0.0, float(i) * 0.45 - 0.2, 0.0)
		ring.material_override = FxShaders.rune_ring_material(Color(0.94, 0.78, 1.0), Color(0.64, 0.24, 0.96), Color(0.24, 0.05, 0.46), 3.6, 0.85, false, -3.5 if i == 0 else 3.5)
		root.add_child(ring)
	return root


static func _mote_aura(tint: Color, count: int, life: float, radius: float, dir: Vector3, smin: float, smax: float, streak: bool, energy: float) -> Node3D:
	var root := Node3D.new()
	var p := FxBuilders.make_loop_particles(tint, count, life, radius, dir, smin, smax, Vector3(0.0, 0.35, 0.0), 0.05, 0.12, streak, true, energy)
	p.position = Vector3(0.0, 0.85, 0.0)
	root.add_child(p)
	return root


## Lightweight spinner node for orbiting shields, stars, and ethereal blades.
class AuraSpinner:
	extends Node3D
	var _speed := 2.0

	func _init(speed := 2.0) -> void:
		_speed = speed

	func _process(delta: float) -> void:
		rotate_y(_speed * delta)
