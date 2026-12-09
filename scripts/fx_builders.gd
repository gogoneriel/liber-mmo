class_name FxBuilders
extends RefCounted
## Cached procedural 3D meshes and composable VFX emitters used across all
## 36 skill choreographies, projectiles, and status auras.

static var _meshes: Dictionary = {}


## Curved flat crescent blade arc in XZ plane, UV.x along arc (0..1), UV.y radial (0..1).
static func crescent_mesh(inner_r := 0.7, outer_r := 1.9, sweep_rad := 2.35, segments := 28) -> ArrayMesh:
	var cache_key := "crescent_%.2f_%.2f_%.2f_%d" % [inner_r, outer_r, sweep_rad, segments]
	if _meshes.has(cache_key):
		return _meshes[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := sweep_rad * 0.5
	for i in segments:
		var t0 := float(i) / float(segments)
		var t1 := float(i + 1) / float(segments)
		var a0 := -half + t0 * sweep_rad
		var a1 := -half + t1 * sweep_rad
		# Taper inner radius toward tips for a sharp blade silhouette.
		var w0 := sin(t0 * PI)
		var w1 := sin(t1 * PI)
		var r_in0 := lerpf(outer_r * 0.92, inner_r, w0)
		var r_in1 := lerpf(outer_r * 0.92, inner_r, w1)
		var r_out0 := outer_r * (0.86 + 0.14 * w0)
		var r_out1 := outer_r * (0.86 + 0.14 * w1)
		var p_in0 := Vector3(sin(a0) * r_in0, 0.0, cos(a0) * r_in0)
		var p_out0 := Vector3(sin(a0) * r_out0, 0.0, cos(a0) * r_out0)
		var p_in1 := Vector3(sin(a1) * r_in1, 0.0, cos(a1) * r_in1)
		var p_out1 := Vector3(sin(a1) * r_out1, 0.0, cos(a1) * r_out1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(t0, 0.0))
		st.add_vertex(p_in0)
		st.set_uv(Vector2(t0, 1.0))
		st.add_vertex(p_out0)
		st.set_uv(Vector2(t1, 1.0))
		st.add_vertex(p_out1)
		st.set_uv(Vector2(t0, 0.0))
		st.add_vertex(p_in0)
		st.set_uv(Vector2(t1, 1.0))
		st.add_vertex(p_out1)
		st.set_uv(Vector2(t1, 0.0))
		st.add_vertex(p_in1)
	var mesh := st.commit()
	_meshes[cache_key] = mesh
	return mesh


## Horizontal plane centered at origin for arcane ground runes and pools.
static func ground_quad(diameter := 2.0) -> PlaneMesh:
	var cache_key := "gquad_%.2f" % diameter
	if _meshes.has(cache_key):
		return _meshes[cache_key] as PlaneMesh
	var plane := PlaneMesh.new()
	plane.size = Vector2(diameter, diameter)
	_meshes[cache_key] = plane
	return plane


## Sculpted 3D arrow (pointed broadhead + tapered shaft + twin fletching vanes) facing +Z.
static func arrow_mesh(length := 1.15, width := 0.14) -> ArrayMesh:
	var cache_key := "arrow_%.2f_%.2f" % [length, width]
	if _meshes.has(cache_key):
		return _meshes[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.0, length * 0.55)
	var head_back := length * 0.22
	var tail := -length * 0.45
	var hw := width * 0.55
	var sw := width * 0.16
	# Crossed arrowhead fins (horizontal + vertical) for crisp 3D read from any camera angle.
	for axis in 2:
		var side := Vector3(hw, 0.0, 0.0) if axis == 0 else Vector3(0.0, hw, 0.0)
		var shaft_side := Vector3(sw, 0.0, 0.0) if axis == 0 else Vector3(0.0, sw, 0.0)
		var fletch_side := Vector3(hw * 1.15, 0.0, 0.0) if axis == 0 else Vector3(0.0, hw * 1.15, 0.0)
		var norm := Vector3.UP if axis == 0 else Vector3.RIGHT
		st.set_normal(norm)
		# Broadhead triangle.
		st.set_uv(Vector2(1.0, 0.5))
		st.add_vertex(tip)
		st.set_uv(Vector2(0.7, 0.0))
		st.add_vertex(Vector3(0.0, 0.0, head_back) + side)
		st.set_uv(Vector2(0.7, 1.0))
		st.add_vertex(Vector3(0.0, 0.0, head_back) - side)
		# Shaft strip.
		var s0 := Vector3(0.0, 0.0, head_back + 0.06) + shaft_side
		var s1 := Vector3(0.0, 0.0, head_back + 0.06) - shaft_side
		var s2 := Vector3(0.0, 0.0, tail) - shaft_side
		var s3 := Vector3(0.0, 0.0, tail) + shaft_side
		st.set_uv(Vector2(0.7, 0.2)); st.add_vertex(s0)
		st.set_uv(Vector2(0.7, 0.8)); st.add_vertex(s1)
		st.set_uv(Vector2(0.0, 0.8)); st.add_vertex(s2)
		st.set_uv(Vector2(0.7, 0.2)); st.add_vertex(s0)
		st.set_uv(Vector2(0.0, 0.8)); st.add_vertex(s2)
		st.set_uv(Vector2(0.0, 0.2)); st.add_vertex(s3)
		# Fletching fins at rear.
		var f_front := tail + length * 0.24
		st.set_uv(Vector2(0.3, 0.5)); st.add_vertex(Vector3(0.0, 0.0, f_front))
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(Vector3(0.0, 0.0, tail - 0.05) + fletch_side)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(0.0, 0.0, tail - 0.05) - fletch_side)
	var mesh := st.commit()
	_meshes[cache_key] = mesh
	return mesh


## Faceted diamond / spearhead crystal for ethereal blades, light spears, and shards.
static func blade_shard_mesh(length := 1.4, width := 0.22) -> ArrayMesh:
	var cache_key := "shard_%.2f_%.2f" % [length, width]
	if _meshes.has(cache_key):
		return _meshes[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, length * 0.65, 0.0)
	var base := Vector3(0.0, -length * 0.35, 0.0)
	var ring := [
		Vector3(width, 0.0, 0.0),
		Vector3(0.0, 0.0, width * 0.55),
		Vector3(-width, 0.0, 0.0),
		Vector3(0.0, 0.0, -width * 0.55),
	]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var n_top := (a - tip).cross(b - tip).normalized()
		st.set_normal(n_top)
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tip)
		st.set_uv(Vector2(0.0, 0.4)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.4)); st.add_vertex(b)
		var n_bot := (b - base).cross(a - base).normalized()
		st.set_normal(n_bot)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(base)
		st.set_uv(Vector2(1.0, 0.4)); st.add_vertex(b)
		st.set_uv(Vector2(0.0, 0.4)); st.add_vertex(a)
	var mesh := st.commit()
	_meshes[cache_key] = mesh
	return mesh


## Jagged rocky boulder for Meteor and War Stomp debris chunks.
static func jagged_rock_mesh(radius := 1.0) -> ArrayMesh:
	var cache_key := "rock_%.2f" % radius
	if _meshes.has(cache_key):
		return _meshes[cache_key] as ArrayMesh
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var n := v.normalized()
		var bump := 0.78 + 0.34 * absf(sin(n.x * 5.7 + n.y * 4.3) * cos(n.z * 6.1 - n.y * 3.1))
		verts[i] = v * bump
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[cache_key] = mesh
	return mesh


## Star-shaped glowing ground fissures for War Stomp, Crushing Leap, and Meteor craters.
static func fissure_star_mesh(radius := 3.5, rays := 7) -> ArrayMesh:
	var cache_key := "fissure_%.2f_%d" % [radius, rays]
	if _meshes.has(cache_key):
		return _meshes[cache_key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rays:
		var angle := TAU * float(i) / float(rays) + sin(float(i) * 2.3) * 0.16
		var ray_len := radius * (0.72 + 0.28 * absf(cos(float(i) * 1.9)))
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var side := Vector3(cos(angle), 0.0, -sin(angle))
		var p0 := dir * 0.25
		var p1 := dir * (ray_len * 0.45) + side * (0.18 * sin(float(i) * 3.1))
		var p2 := dir * ray_len
		var w0 := 0.16
		var w1 := 0.1
		st.set_normal(Vector3.UP)
		# Segment 1
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0 - side * w0)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0 + side * w0)
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p1 + side * w1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0 - side * w0)
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p1 + side * w1)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p1 - side * w1)
		# Segment 2 tapered to sharp tip
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p1 - side * w1)
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p1 + side * w1)
		st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(p2)
	var mesh := st.commit()
	_meshes[cache_key] = mesh
	return mesh


## Open-ended cylinder aligned along Y for beams, pillars, and shock cones.
static func open_cylinder(top_r: float, bottom_r: float, height: float, segments := 20) -> CylinderMesh:
	var cache_key := "cyl_%.2f_%.2f_%.2f_%d" % [top_r, bottom_r, height, segments]
	if _meshes.has(cache_key):
		return _meshes[cache_key] as CylinderMesh
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bottom_r
	cyl.height = height
	cyl.radial_segments = segments
	cyl.rings = 4
	cyl.cap_top = false
	cyl.cap_bottom = false
	_meshes[cache_key] = cyl
	return cyl


## Standard HDR additive unshaded material for lightweight sparks/particles.
static func hdr_mat(tint: Color, alpha := 0.92, energy := 3.4, additive := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat


## Build a particle emitter with a bright stretched spark or soft orb draw pass.
static func make_burst_particles(tint: Color, count: int, speed_min: float, speed_max: float, lifetime: float, gravity_y := -4.0, spread := 75.0, scale_min := 0.07, scale_max := 0.2, spark := false, additive := true, energy := 3.8) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(4, count)
	p.lifetime = lifetime
	p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 12, 16))
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = spread
	proc.initial_velocity_min = speed_min
	proc.initial_velocity_max = speed_max
	proc.gravity = Vector3(0.0, gravity_y, 0.0)
	proc.damping_min = 1.2
	proc.damping_max = 3.0
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.add_point(0.55, Color(tint.r, tint.g, tint.b, 0.85))
	grad.set_color(1, Color(tint.r * 0.4, tint.g * 0.4, tint.b * 0.4, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	proc.color_ramp = grad_tex
	p.process_material = proc
	if spark:
		var box := BoxMesh.new()
		box.size = Vector3(0.06, 0.34, 0.06)
		p.draw_pass_1 = box
		proc.particle_flag_align_y = true
	else:
		var sph := SphereMesh.new()
		sph.radius = 0.1
		sph.height = 0.2
		sph.radial_segments = 8
		sph.rings = 4
		p.draw_pass_1 = sph
	var mat := hdr_mat(tint, 0.95, energy, additive)
	mat.vertex_color_use_as_albedo = true
	p.material_override = mat
	return p


## Build a continuous ambient/zone particle emitter (rising motes, falling rain, swirling embers).
static func make_loop_particles(tint: Color, count: int, lifetime: float, radius: float, dir: Vector3, speed_min: float, speed_max: float, gravity: Vector3, scale_min: float, scale_max: float, streak := false, additive := true, energy := 3.2) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = false
	p.amount = maxi(4, count)
	p.lifetime = lifetime
	var ext := maxf(radius + 3.0, 4.0)
	p.visibility_aabb = AABB(Vector3(-ext, -4.0, -ext), Vector3(ext * 2.0, 14.0, ext * 2.0))
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING if radius > 1.2 else ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	if radius > 1.2:
		proc.emission_ring_radius = radius
		proc.emission_ring_inner_radius = 0.0
		proc.emission_ring_height = 0.4
		proc.emission_ring_axis = Vector3.UP
	else:
		proc.emission_sphere_radius = maxf(0.25, radius)
	proc.direction = dir
	proc.spread = 18.0 if streak else 45.0
	proc.initial_velocity_min = speed_min
	proc.initial_velocity_max = speed_max
	proc.gravity = gravity
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	if streak:
		proc.particle_flag_align_y = true
	p.process_material = proc
	if streak:
		var cyl := BoxMesh.new()
		cyl.size = Vector3(0.05, 0.65, 0.05)
		p.draw_pass_1 = cyl
	else:
		var sph := SphereMesh.new()
		sph.radius = 0.09
		sph.height = 0.18
		sph.radial_segments = 8
		sph.rings = 4
		p.draw_pass_1 = sph
	p.material_override = hdr_mat(tint, 0.88, energy, additive)
	p.emitting = true
	return p


## Build a tethered beam/chain cylinder stretching cleanly from `from_pos` to `to_pos`.
static func make_tether(from_pos: Vector3, to_pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var delta := to_pos - from_pos
	var dist := maxf(0.2, delta.length())
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = dist
	cyl.radial_segments = 12
	cyl.cap_top = false
	cyl.cap_bottom = false
	node.mesh = cyl
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (from_pos + to_pos) * 0.5
	var dir := delta / dist
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x_axis := up.cross(dir).normalized()
	var z_axis := x_axis.cross(dir).normalized()
	# CylinderMesh axis is +Y; align local +Y with `dir`.
	node.transform = Transform3D(Basis(x_axis, dir, z_axis), mid)
	return node
