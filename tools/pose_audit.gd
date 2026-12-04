extends SceneTree
## Pose audit for one class mesh: close-up contact sheets of every clip from
## four fixed cameras, plus posture and weapon numbers measured on the same
## frames. Run it windowed (the shots need a real renderer):
##
##   godot --path <project> -s tools/pose_audit.gd -- <class> [--out=<dir>] [--no-shots]
##
## Output, under build/audit/<class>/ by default:
##   <clip>.png      contact sheet: rows = cameras, columns = sample times
##   weights.png     the body colored by the bone that moves each vertex
##   numbers.json    every number below, per clip and per sampled frame
##
## The body stands the way the pawn builds it: scale 2.2, yaw -90 degrees,
## feet on y = 0. Strike and jump list the game time next to the clip time,
## because the pawn stretches strike to 1.1 s and jump to the airtime.

const CLASSES := {
	"paladin": {
		"scene": "res://assets/characters/paladin/Paladin.glb",
		"clips": "res://assets/characters/paladin/Paladin_clips.tres",
		"two_handed": false,
	},
	"warrior": {
		"scene": "res://assets/characters/warrior/Warrior.glb",
		"clips": "res://assets/characters/warrior/Warrior_clips.tres",
		"two_handed": true,
	},
}

const BODY_SCALE := 2.2
const BODY_YAW := -PI / 2.0
const STRIKE_SPAN := 1.1
const JUMP_SPAN := 2.0 * 4.5 / 9.8
const CELL := Vector2i(360, 480)
const LOOP_CLIPS := ["idle", "walk", "run"]
const CLIP_ORDER := ["idle", "walk", "run", "strike", "hit", "death", "jump"]
const SHEET_SAMPLES_LOOP := 6
const SHEET_SAMPLES_ACTION := 8
const NUMBER_SAMPLES := 24
## Bind-space units (the body is 1 unit tall): how far from a line a vertex
## may sit and still count as part of the weapon, and the slice length.
const BLADE_SEARCH_RADIUS := 0.045
const BLADE_SLICE := 0.02

## Camera direction from the body, looking back at it. The body faces +Z
## and its right hand is on -X.
const VIEWS := [
	{"name": "front", "dir": Vector3(0.0, 0.05, 1.0), "dist": 5.6},
	{"name": "right side", "dir": Vector3(-1.0, 0.05, 0.0), "dist": 5.6},
	{"name": "three-quarter", "dir": Vector3(-0.75, 0.2, 0.75), "dist": 5.6},
	{"name": "game camera (behind)", "dir": Vector3(0.3, 0.36, -1.0), "dist": 6.2},
]

## Weight map colors: which bone group moves a vertex.
const GROUP_COLORS := {
	"right hand": Color(1.0, 0.1, 0.1),
	"right forearm": Color(1.0, 0.55, 0.0),
	"right upper arm": Color(1.0, 0.95, 0.2),
	"left hand": Color(1.0, 0.2, 1.0),
	"left forearm": Color(0.6, 0.3, 1.0),
	"left upper arm": Color(1.0, 0.7, 0.85),
	"torso": Color(0.2, 0.8, 0.25),
	"head": Color(1.0, 1.0, 1.0),
	"right leg": Color(0.15, 0.35, 1.0),
	"left leg": Color(0.2, 0.9, 1.0),
}

var _class := ""
var _out_dir := ""
var _shots := true
var _body: Node3D
var _skel: Skeleton3D
var _mesh_instance: MeshInstance3D
var _skin: Skin
var _anim: AnimationPlayer
var _viewports: Array[SubViewport] = []
var _labels: Array[RichTextLabel] = []
var _verts := PackedVector3Array()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _per_vertex := 4
var _bind_bone := PackedInt32Array()
var _bind_group: Array[String] = []
var _plain_mesh: Mesh
var _weight_mesh: ArrayMesh
var _weight_material: StandardMaterial3D
var _found_mesh: ArrayMesh
var _found_arrays := []
var _found_flags := 0
var _blade := PackedInt32Array()
var _blade_base := PackedInt32Array()
var _blade_mid := PackedInt32Array()
var _blade_tip := PackedInt32Array()
var _blade_info := {}
var _hand := "Right"
var _grip_back_m := 0.0
var _rest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
		elif arg == "--no-shots":
			_shots = false
		elif not arg.begins_with("--"):
			_class = arg
	if not CLASSES.has(_class):
		printerr("usage: -s tools/pose_audit.gd -- <%s> [--out=<dir>] [--no-shots]" % "|".join(CLASSES.keys()))
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		_shots = false
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://build/audit/%s" % _class)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	# Keep the importer away from the shots.
	var ignore := FileAccess.open(_out_dir.path_join(".gdignore"), FileAccess.WRITE)
	if ignore:
		ignore.close()

	if not _build_stage():
		quit(1)
		return
	_read_mesh()
	_find_blade()
	_paint_found()
	await _settle()

	var report := {
		"class": _class,
		"scale": BODY_SCALE,
		"blade": _blade_info,
		# Which bones move the blade: all of it, then its base, middle, tip.
		"blade_weights": _blade_weights(_blade),
		"blade_weights_base": _blade_weights(_blade_base),
		"blade_weights_mid": _blade_weights(_blade_mid),
		"blade_weights_tip": _blade_weights(_blade_tip),
		"clips": {},
	}
	# The rig's own bind pose, before any clip moves it.
	_rest = _measure()
	report["rest"] = _rest
	report["skin_check_m"] = _skin_check()
	if _shots:
		await _bind_sheet()
		await _weight_sheet()

	var names: Array[String] = []
	for clip in CLIP_ORDER:
		if _anim.has_animation(clip):
			names.append(clip)
	for clip in _anim.get_animation_list():
		if not names.has(str(clip)) and str(clip) != "RESET":
			names.append(str(clip))
	report["missing_clips"] = []
	for clip in CLIP_ORDER:
		if not names.has(clip):
			(report["missing_clips"] as Array).append(clip)

	for clip in names:
		report["clips"][clip] = await _audit_clip(clip)

	var json := FileAccess.open(_out_dir.path_join("numbers.json"), FileAccess.WRITE)
	json.store_string(JSON.stringify(report, "  "))
	json.close()
	_print_summary(report)
	print("pose_audit: wrote %s" % _out_dir)
	quit(0)


## ------------------------------------------------------------------ stage --

func _build_stage() -> bool:
	var entry: Dictionary = CLASSES[_class]
	var scene := load(str(entry["scene"])) as PackedScene
	if scene == null:
		printerr("pose_audit: cannot load %s" % str(entry["scene"]))
		return false
	_body = scene.instantiate() as Node3D
	_body.rotation.y = BODY_YAW
	_body.scale = Vector3.ONE * BODY_SCALE
	root.add_child(_body)
	_skel = _body.find_child("Skeleton3D", true, false) as Skeleton3D
	_anim = _body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for node in _body.find_children("*", "MeshInstance3D", true, false):
		_mesh_instance = node as MeshInstance3D
		break
	if _skel == null or _anim == null or _mesh_instance == null or _mesh_instance.skin == null:
		printerr("pose_audit: %s has no skinned mesh with an AnimationPlayer" % _class)
		return false
	_skin = _mesh_instance.skin
	if _anim.get_animation_list().is_empty():
		var lib := load(str(entry["clips"])) as AnimationLibrary
		if lib != null:
			_anim.add_animation_library("", lib.duplicate(true))
	_anim.speed_scale = 0.0

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 150.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -60.0, 0.0)
	fill.light_energy = 0.5
	root.add_child(fill)
	var env := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.45, 0.55, 0.7)
	sky_material.sky_horizon_color = Color(0.7, 0.74, 0.78)
	sky_material.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky_material.ground_horizon_color = Color(0.7, 0.74, 0.78)
	sky.sky_material = sky_material
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.6, 0.64)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	root.add_child(world_env)

	# Floor at y = 0 with a line every half meter, so foot contact and
	# blade clipping read at a glance.
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12.0, 12.0)
	floor_mesh.mesh = plane
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 cell = abs(fract(world_pos.xz / 0.5 + 0.5) - 0.5) * 0.5;
	float line = 1.0 - smoothstep(0.004, 0.012, min(cell.x, cell.y));
	ALBEDO = mix(vec3(0.42, 0.44, 0.46), vec3(0.2, 0.21, 0.22), line);
}"""
	var floor_material := ShaderMaterial.new()
	floor_material.shader = shader
	floor_mesh.material_override = floor_material
	root.add_child(floor_mesh)

	if _shots:
		for view in VIEWS:
			var viewport := SubViewport.new()
			viewport.size = CELL
			viewport.msaa_3d = Viewport.MSAA_4X
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(viewport)
			var camera := Camera3D.new()
			camera.fov = 32.0
			viewport.add_child(camera)
			var target := Vector3(0.0, 1.15, 0.0)
			camera.position = target + (view["dir"] as Vector3).normalized() * float(view["dist"])
			camera.look_at(target, Vector3.UP)
			camera.current = true
			var label := RichTextLabel.new()
			label.bbcode_enabled = true
			label.scroll_active = false
			label.position = Vector2(6.0, 4.0)
			label.size = Vector2(CELL.x - 12.0, CELL.y - 8.0)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("normal_font_size", 15)
			label.add_theme_color_override("default_color", Color.WHITE)
			label.add_theme_color_override("font_outline_color", Color.BLACK)
			label.add_theme_constant_override("outline_size", 5)
			viewport.add_child(label)
			_viewports.append(viewport)
			_labels.append(label)
	return true


func _settle() -> void:
	for _i in 3:
		await process_frame
	if _shots:
		await RenderingServer.frame_post_draw


## ------------------------------------------------------------------- mesh --

func _read_mesh() -> void:
	_plain_mesh = _mesh_instance.mesh
	var arrays := _plain_mesh.surface_get_arrays(0)
	_verts = arrays[Mesh.ARRAY_VERTEX]
	_bones = arrays[Mesh.ARRAY_BONES]
	_weights = arrays[Mesh.ARRAY_WEIGHTS]
	_per_vertex = _bones.size() / _verts.size()
	_bind_bone.resize(_skin.get_bind_count())
	_bind_group.resize(_skin.get_bind_count())
	for i in _skin.get_bind_count():
		var bone := _skin.get_bind_bone(i)
		if bone < 0:
			bone = _skel.find_bone(_skin.get_bind_name(i))
		_bind_bone[i] = bone
		_bind_group[i] = _group_of(_skel.get_bone_name(bone))

	# Same mesh with one color per vertex: the weighted mix of its bone
	# group colors.
	var colors := PackedColorArray()
	colors.resize(_verts.size())
	for v in _verts.size():
		var color := Color(0.0, 0.0, 0.0)
		var total := 0.0
		for k in _per_vertex:
			var w := _weights[v * _per_vertex + k]
			if w <= 0.0:
				continue
			color += (GROUP_COLORS[_bind_group[_bones[v * _per_vertex + k]]] as Color) * w
			total += w
		colors[v] = color / maxf(total, 0.0001)
		colors[v].a = 1.0
	arrays[Mesh.ARRAY_COLOR] = colors
	_weight_mesh = ArrayMesh.new()
	var flags := 0
	if _per_vertex == 8:
		flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	_weight_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	_found_mesh = ArrayMesh.new()
	_found_arrays = arrays
	_found_flags = flags
	_weight_material = StandardMaterial3D.new()
	_weight_material.vertex_color_use_as_albedo = true
	_weight_material.roughness = 0.9


func _group_of(bone_name: String) -> String:
	var bone := bone_name.replace("mixamorig:", "").replace("mixamorig_", "")
	var side := "right" if bone.begins_with("Right") else "left"
	if bone.contains("Hand"):
		return side + " hand"
	if bone.contains("ForeArm"):
		return side + " forearm"
	if bone.contains("Arm") or bone.contains("Shoulder"):
		return side + " upper arm"
	if bone.contains("Leg") or bone.contains("Foot") or bone.contains("Toe"):
		return side + " leg"
	if bone.contains("Neck") or bone.contains("Head"):
		return "head"
	return "torso"


func _bone(short_name: String) -> int:
	var bone := _skel.find_bone("mixamorig:" + short_name)
	if bone < 0:
		bone = _skel.find_bone("mixamorig_" + short_name)
	return bone


## World position of a bone's origin in the current pose.
func _joint(short_name: String) -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_pose(_bone(short_name)).origin


## World positions of the given vertices in the current pose, skinned the
## way the renderer does it.
func _skinned(indices: PackedInt32Array) -> PackedVector3Array:
	var mats: Array[Transform3D] = []
	mats.resize(_bind_bone.size())
	for i in _bind_bone.size():
		mats[i] = _skel.get_bone_global_pose(_bind_bone[i]) * _skin.get_bind_pose(i)
	var to_world := _skel.global_transform
	var out := PackedVector3Array()
	out.resize(indices.size())
	for n in indices.size():
		var v := indices[n]
		var point := _verts[v]
		var sum := Vector3.ZERO
		var total := 0.0
		for k in _per_vertex:
			var w := _weights[v * _per_vertex + k]
			if w <= 0.0:
				continue
			sum += (mats[_bones[v * _per_vertex + k]] * point) * w
			total += w
		out[n] = to_world * (sum / maxf(total, 0.0001))
	return out


## Largest gap between the tool's own skinning and the raw mesh in the bind
## pose. Near zero proves the blade numbers follow what the renderer draws.
func _skin_check() -> float:
	var sample := PackedInt32Array()
	for v in range(0, _verts.size(), 37):
		sample.append(v)
	var skinned := _skinned(sample)
	var to_world := _skel.global_transform
	var worst := 0.0
	for n in sample.size():
		worst = maxf(worst, skinned[n].distance_to(to_world * _verts[sample[n]]))
	return snappedf(worst, 0.0001)


## ------------------------------------------------------------------ blade --

## The weapon is fused into the body, so it has no node of its own. It is
## found by shape in the bind pose: start at the vertices the right hand
## grips, fit a line through the long thin part that runs out of the fist,
## and keep every vertex close to that line.
func _find_blade() -> void:
	_blade = PackedInt32Array()
	_blade_info = {"found": false}
	var best := {}
	for side in ["Right", "Left"]:
		var run := _thin_run(side)
		if not run.is_empty() and (best.is_empty() or float(run["score"]) > float(best["score"])):
			best = run
	if best.is_empty():
		return
	var origin: Vector3 = best["origin"]
	var axis: Vector3 = best["axis"]
	# Refit the line through the vertices it caught, three times.
	var from := float(best["from"])
	var to := float(best["to"])
	for _pass in 3:
		var caught := PackedVector3Array()
		for v in _verts:
			var rel := v - origin
			var s := rel.dot(axis)
			if s < from or s > to:
				continue
			if (rel - axis * s).length() <= BLADE_SEARCH_RADIUS:
				caught.append(v)
		if caught.size() < 20:
			return
		var center := Vector3.ZERO
		for p in caught:
			center += p
		center /= caught.size()
		var fitted := axis
		for _iteration in 24:
			var next := Vector3.ZERO
			for p in caught:
				var rel := p - center
				next += rel * rel.dot(fitted)
			fitted = next.normalized()
		if fitted.dot(axis) < 0.0:
			fitted = -fitted
		var grip: Vector3 = best["grip"]
		axis = fitted
		origin = center + axis * (grip - center).dot(axis)

	# Walk the fitted line in 2 cm slices of bind space. A slice counts
	# as weapon when something sits on the line and little else is near.
	var slices := {}
	var wide := {}
	var reach := {}
	for v in _verts:
		var rel := v - origin
		var s := rel.dot(axis)
		if s < -0.3 or s > 1.2:
			continue
		var off := (rel - axis * s).length()
		var slice := int(floor(s / BLADE_SLICE))
		if off <= BLADE_SEARCH_RADIUS:
			slices[slice] = int(slices.get(slice, 0)) + 1
			reach[slice] = maxf(float(reach.get(slice, 0.0)), off)
		if off <= BLADE_SEARCH_RADIUS * 2.5:
			wide[slice] = int(wide.get(slice, 0)) + 1
	var first := int(floor(0.06 / BLADE_SLICE))
	var tip_slice := first
	while slices.has(tip_slice + 1) or slices.has(tip_slice + 2):
		tip_slice += 1
	var base_slice := -1
	for slice in range(first, tip_slice + 1):
		if slices.has(slice) and float(slices[slice]) >= 0.7 * float(wide[slice]):
			base_slice = slice
			break
	var pommel_slice := 0
	while slices.has(pommel_slice - 1) and pommel_slice > -6:
		pommel_slice -= 1
	if base_slice < 0 or tip_slice - base_slice < 5:
		return
	var radius := 0.0
	for slice in range(base_slice, tip_slice + 1):
		if slices.has(slice) and float(slices[slice]) >= 0.7 * float(wide[slice]):
			radius = maxf(radius, float(reach[slice]))
	radius = minf(radius * 1.1, BLADE_SEARCH_RADIUS)
	var s_base := base_slice * BLADE_SLICE
	var s_tip := (tip_slice + 1) * BLADE_SLICE
	var length := s_tip - s_base
	for v in _verts.size():
		var rel := _verts[v] - origin
		var s := rel.dot(axis)
		if s < s_base or s > s_tip or (rel - axis * s).length() > radius:
			continue
		_blade.append(v)
		if s <= s_base + length * 0.12:
			_blade_base.append(v)
		elif s >= s_tip - length * 0.12:
			_blade_tip.append(v)
		elif absf(s - (s_base + s_tip) * 0.5) <= length * 0.06:
			_blade_mid.append(v)
	if _blade_base.is_empty() or _blade_tip.is_empty() or _blade_mid.is_empty():
		_blade = PackedInt32Array()
		return
	_hand = str(best["side"])
	_grip_back_m = (s_base - pommel_slice * BLADE_SLICE) * BODY_SCALE
	_blade_info = {
		"found": true,
		"hand": _hand.to_lower(),
		"vertices": _blade.size(),
		"length_m": snappedf(length * BODY_SCALE, 0.001),
		"half_width_m": snappedf(radius * BODY_SCALE, 0.001),
		"hilt_behind_blade_m": snappedf(_grip_back_m, 0.001),
	}


## Bind-space position of a bone, read from the skin.
func _bind_joint(short_name: String) -> Vector3:
	var bone := _bone(short_name)
	for i in _bind_bone.size():
		if _bind_bone[i] == bone:
			return _skin.get_bind_pose(i).affine_inverse().origin
	return _skel.get_bone_global_rest(bone).origin


## The longest thin thing that leaves this hand in the bind pose: try many
## directions from the palm, and score each by how many 2 cm slices hold
## vertices on the line with almost nothing else around them.
func _thin_run(side: String) -> Dictionary:
	if _bone(side + "Hand") < 0 or _bone(side + "HandMiddle1") < 0:
		return {}
	var grip := (_bind_joint(side + "Hand") + _bind_joint(side + "HandMiddle1")) * 0.5
	var elbow := _bind_joint(side + "ForeArm")
	var to_elbow := (elbow - grip).normalized()
	var near := PackedVector3Array()
	for v in range(0, _verts.size(), 2):
		var rel := _verts[v] - grip
		if rel.length() > 0.05:
			near.append(rel)
	var best := {}
	var directions := 700
	for d in directions:
		# Even spread of directions over the sphere.
		var y := 1.0 - 2.0 * (float(d) + 0.5) / float(directions)
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var turn := float(d) * PI * (3.0 - sqrt(5.0))
		var axis := Vector3(cos(turn) * ring, y, sin(turn) * ring)
		if axis.dot(to_elbow) > 0.9:
			continue
		var tight := {}
		var wide := {}
		for rel in near:
			var s := rel.dot(axis)
			if s < 0.06:
				continue
			var off_sq := rel.length_squared() - s * s
			if off_sq > BLADE_SEARCH_RADIUS * BLADE_SEARCH_RADIUS * 6.25:
				continue
			var slice := int(s / BLADE_SLICE)
			wide[slice] = int(wide.get(slice, 0)) + 1
			if off_sq <= BLADE_SEARCH_RADIUS * BLADE_SEARCH_RADIUS:
				tight[slice] = int(tight.get(slice, 0)) + 1
		var slice := int(0.06 / BLADE_SLICE)
		var score := 0
		var last := slice
		while tight.has(slice) or tight.has(slice + 1):
			if tight.has(slice):
				last = slice
				if float(tight[slice]) >= 0.7 * float(wide[slice]):
					score += 1
			slice += 1
		if score > int(best.get("score", 0)):
			best = {
				"score": score, "axis": axis, "origin": grip, "grip": grip, "side": side,
				"from": 0.06, "to": (last + 1) * BLADE_SLICE,
			}
	if int(best.get("score", 0)) < 6:
		return {}
	return best


## The body in gray with the measured weapon vertices lit, so the pick can
## be checked by eye.
func _paint_found() -> void:
	var colors := PackedColorArray()
	colors.resize(_verts.size())
	colors.fill(Color(0.28, 0.3, 0.33))
	for v in _blade:
		colors[v] = Color(1.0, 0.9, 0.25)
	for v in _blade_base:
		colors[v] = Color(1.0, 0.31, 0.13)
	for v in _blade_tip:
		colors[v] = Color(0.25, 1.0, 0.38)
	_found_arrays[Mesh.ARRAY_COLOR] = colors
	_found_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _found_arrays, [], {}, _found_flags)
	_found_arrays = []


func _blade_weights(part: PackedInt32Array) -> Dictionary:
	var sums := {}
	var total := 0.0
	for v in part:
		for k in _per_vertex:
			var w := _weights[v * _per_vertex + k]
			if w <= 0.0:
				continue
			var bone_name := _skel.get_bone_name(_bind_bone[_bones[v * _per_vertex + k]]).replace("mixamorig:", "").replace("mixamorig_", "")
			sums[bone_name] = float(sums.get(bone_name, 0.0)) + w
			total += w
	var out := {}
	for bone_name in sums:
		var share := float(sums[bone_name]) / maxf(total, 0.0001)
		if share >= 0.005:
			out[bone_name] = snappedf(share * 100.0, 0.1)
	return out


## --------------------------------------------------------------- measures --

## Signed angle in degrees between `v` and straight up, measured in the
## plane that holds up and `forward`. Positive leans toward `forward`.
func _lean(v: Vector3, forward: Vector3) -> float:
	return rad_to_deg(atan2(v.dot(forward), v.y))


func _angle_at(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg((a - b).angle_to(c - b))


func _measure() -> Dictionary:
	var forward := (_body.global_transform.basis * Vector3(1.0, 0.0, 0.0)).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var hips := _joint("Hips")
	var neck := _joint("Neck")
	var head := _joint("Head")
	var head_top := _joint("HeadTop_End")
	var out := {
		# Forward lean of the spine (hips to neck). 0 is plumb.
		"spine_lean_deg": snappedf(_lean(neck - hips, forward), 0.1),
		"spine_side_lean_deg": snappedf(_lean(neck - hips, right), 0.1),
		# Forward tilt of the head (head to crown). 0 is level, + looks down.
		"head_pitch_deg": snappedf(_lean(head_top - head, forward), 0.1),
		# How far the head sits in front of the hips, meters.
		"head_forward_m": snappedf((head - hips).dot(forward), 0.001),
		"hips_height_m": snappedf(hips.y, 0.001),
		"head_top_height_m": snappedf(head_top.y, 0.001),
		"left_knee_deg": snappedf(_angle_at(_joint("LeftUpLeg"), _joint("LeftLeg"), _joint("LeftFoot")), 0.1),
		"right_knee_deg": snappedf(_angle_at(_joint("RightUpLeg"), _joint("RightLeg"), _joint("RightFoot")), 0.1),
		"right_elbow_deg": snappedf(_angle_at(_joint("RightArm"), _joint("RightForeArm"), _joint("RightHand")), 0.1),
		"left_elbow_deg": snappedf(_angle_at(_joint("LeftArm"), _joint("LeftForeArm"), _joint("LeftHand")), 0.1),
		"right_hand_height_m": snappedf(_joint("RightHand").y, 0.001),
		"left_hand_height_m": snappedf(_joint("LeftHand").y, 0.001),
		"feet_apart_m": snappedf((_joint("LeftFoot") - _joint("RightFoot")).length(), 0.001),
		# Height of the lower toe joint. Above its bind height means the
		# body floats, below means it sinks.
		"lowest_toe_m": snappedf(minf(_joint("LeftToeBase").y, _joint("RightToeBase").y), 0.001),
	}
	if not _rest.is_empty():
		out["head_pitch_vs_bind_deg"] = snappedf(float(out["head_pitch_deg"]) - float(_rest["head_pitch_deg"]), 0.1)
		out["spine_lean_vs_bind_deg"] = snappedf(float(out["spine_lean_deg"]) - float(_rest["spine_lean_deg"]), 0.1)
		out["toe_vs_bind_m"] = snappedf(float(out["lowest_toe_m"]) - float(_rest["lowest_toe_m"]), 0.001)
	if _blade.is_empty():
		return out

	var base := _mean(_skinned(_blade_base))
	var mid := _mean(_skinned(_blade_mid))
	var tip := _mean(_skinned(_blade_tip))
	var along := (tip - base).normalized()
	var lowest := INF
	for point in _skinned(_blade):
		lowest = minf(lowest, point.y)
	var wrist := _joint(_hand + "Hand")
	var forearm := (wrist - _joint(_hand + "ForeArm")).normalized()
	var flat := Vector3(along.x, 0.0, along.z)
	var other := "Left" if _hand == "Right" else "Right"
	# 0 points the blade straight ahead, 90 to the sword side, 180 behind.
	var side_sign := 1.0 if _hand == "Right" else -1.0
	out["blade_elevation_deg"] = snappedf(rad_to_deg(asin(clampf(along.y, -1.0, 1.0))), 0.1)
	out["blade_heading_deg"] = snappedf(rad_to_deg(atan2(flat.dot(right) * side_sign, flat.dot(forward))), 0.1)
	# 0 continues the forearm in a straight line, 90 is a hammer grip.
	out["blade_vs_forearm_deg"] = snappedf(rad_to_deg(forearm.angle_to(along)), 0.1)
	out["blade_tip_height_m"] = snappedf(tip.y, 0.001)
	out["blade_lowest_m"] = snappedf(lowest, 0.001)
	out["blade_length_m"] = snappedf((tip - base).length(), 0.001)
	# How far the middle of the blade sits off the straight line from
	# its base to its tip. A rigid blade keeps its bind value.
	out["blade_bend_m"] = snappedf(_off_line(mid, base, along), 0.001)
	# The palm of each hand against the hilt: the stretch of the blade's
	# line that runs back from the blade base to the pommel.
	var pommel := base - along * _grip_back_m
	out["sword_palm_to_hilt_m"] = snappedf(_off_segment(_palm(_hand), pommel, base), 0.001)
	out["other_palm_to_hilt_m"] = snappedf(_off_segment(_palm(other), pommel, base), 0.001)
	# Closest the blade's line comes to a leg bone and to the spine.
	var legs := INF
	for leg in ["Left", "Right"]:
		legs = minf(legs, _segments_apart(base, tip, _joint(leg + "UpLeg"), _joint(leg + "Leg")))
		legs = minf(legs, _segments_apart(base, tip, _joint(leg + "Leg"), _joint(leg + "Foot")))
	out["blade_to_leg_bone_m"] = snappedf(legs, 0.001)
	out["blade_to_spine_m"] = snappedf(_segments_apart(base, tip, _joint("Hips"), _joint("Neck")), 0.001)
	if not _rest.is_empty():
		out["blade_stretch_pct"] = snappedf((float(out["blade_length_m"]) / float(_rest["blade_length_m"]) - 1.0) * 100.0, 0.1)
		out["blade_bend_vs_bind_m"] = snappedf(float(out["blade_bend_m"]) - float(_rest["blade_bend_m"]), 0.001)
	return out


func _mean(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for point in points:
		sum += point
	return sum / maxf(points.size(), 1.0)


func _palm(side: String) -> Vector3:
	return (_joint(side + "Hand") + _joint(side + "HandMiddle1")) * 0.5


func _off_line(point: Vector3, origin: Vector3, direction: Vector3) -> float:
	var rel := point - origin
	return (rel - direction * rel.dot(direction)).length()


func _off_segment(point: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return point.distance_to(a + ab * t)


## Shortest distance between two segments, by sampling the first.
func _segments_apart(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3) -> float:
	var closest := INF
	for i in 25:
		closest = minf(closest, _off_segment(a0.lerp(a1, float(i) / 24.0), b0, b1))
	return closest


## ------------------------------------------------------------------ clips --

func _pose(clip: String, time: float) -> void:
	_anim.play(clip)
	_anim.seek(time, true)


func _game_span(clip: String, length: float) -> float:
	if clip == "strike":
		return STRIKE_SPAN
	if clip == "jump":
		return JUMP_SPAN
	return length


func _audit_clip(clip: String) -> Dictionary:
	var animation := _anim.get_animation(clip)
	var length := animation.length
	var looped := LOOP_CLIPS.has(clip)
	var span := _game_span(clip, length)
	var result := {"length_s": snappedf(length, 0.001), "game_span_s": snappedf(span, 0.001), "frames": []}

	# Numbers on a dense, even set of times.
	var keys := {}
	for i in NUMBER_SAMPLES:
		var t := length * float(i) / float(NUMBER_SAMPLES if looped else NUMBER_SAMPLES - 1)
		_pose(clip, t)
		var m := _measure()
		for key in m:
			if not keys.has(key):
				keys[key] = []
			(keys[key] as Array).append(float(m[key]))
	var stats := {}
	for key in keys:
		var values: Array = keys[key]
		var total := 0.0
		for value in values:
			total += float(value)
		stats[key] = {
			"min": values.min(),
			"mean": snappedf(total / values.size(), 0.001),
			"max": values.max(),
		}
	result["stats"] = stats

	# The sheet: fewer times, each one shot from every camera.
	var count := SHEET_SAMPLES_LOOP if looped else SHEET_SAMPLES_ACTION
	var sheet: Image = null
	if _shots:
		sheet = Image.create(CELL.x * count, CELL.y * VIEWS.size(), false, Image.FORMAT_RGBA8)
	for i in count:
		var t := length * float(i) / float(count if looped else count - 1)
		_pose(clip, t)
		var m := _measure()
		m["t_s"] = snappedf(t, 0.001)
		(result["frames"] as Array).append(m)
		if not _shots:
			continue
		for v in VIEWS.size():
			var text := "[b]%s[/b]  %s\nclip %.2f s" % [clip, VIEWS[v]["name"], t]
			if not is_equal_approx(span, length):
				text += "  (game %.2f s)" % (t / length * span)
			if v == 0:
				text += "\nspine %+.0f°  head %+.0f° vs bind" % [m["spine_lean_vs_bind_deg"], m["head_pitch_vs_bind_deg"]]
			elif v == 1 and m.has("blade_elevation_deg"):
				text += "\nblade %+.0f° up, %.0f° to forearm\nlowest %.2f m, off hand %.2f m" % [
					m["blade_elevation_deg"], m["blade_vs_forearm_deg"], m["blade_lowest_m"], m["sword_palm_to_hilt_m"]]
			_labels[v].text = text
		await _settle()
		for v in VIEWS.size():
			var shot := _viewports[v].get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * i, CELL.y * v))
	if sheet != null:
		sheet.save_png(_out_dir.path_join("%s.png" % clip))
	return result


## The bind pose from every camera: the pose the hero art was modeled in,
## so the weapon sits in the hand the way the art drew it.
func _bind_sheet() -> void:
	var sheet := Image.create(CELL.x * VIEWS.size(), CELL.y, false, Image.FORMAT_RGBA8)
	for v in VIEWS.size():
		var text := "[b]bind pose[/b]  %s" % VIEWS[v]["name"]
		if v == 1 and _rest.has("blade_elevation_deg"):
			text += "\nblade %+.0f° up, %.0f° to forearm\nlowest %.2f m" % [
				_rest["blade_elevation_deg"], _rest["blade_vs_forearm_deg"], _rest["blade_lowest_m"]]
		_labels[v].text = text
	await _settle()
	for v in VIEWS.size():
		var shot := _viewports[v].get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * v, 0))
	sheet.save_png(_out_dir.path_join("bind.png"))


## The body in its bind pose and in the middle of idle, colored by bone
## group, from every camera.
func _weight_sheet() -> void:
	var legend := ""
	for group in GROUP_COLORS:
		legend += "[color=#%s]■ %s[/color]\n" % [(GROUP_COLORS[group] as Color).to_html(false), group]
	_mesh_instance.mesh = _weight_mesh
	_mesh_instance.material_override = _weight_material
	var poses: Array = [["bind pose", "", 0.0, false], ["bind pose", "", 0.0, true]]
	if _anim.has_animation("idle"):
		poses.append(["idle", "idle", 0.0, false])
	if _anim.has_animation("strike"):
		poses.append(["strike, mid swing", "strike", _anim.get_animation("strike").length * 0.4, false])
	var sheet := Image.create(CELL.x * VIEWS.size(), CELL.y * poses.size(), false, Image.FORMAT_RGBA8)
	for p in poses.size():
		if str(poses[p][1]) != "":
			_pose(str(poses[p][1]), float(poses[p][2]))
		var found: bool = poses[p][3]
		_mesh_instance.mesh = _found_mesh if found else _weight_mesh
		for v in VIEWS.size():
			if found:
				_labels[v].text = "[b]weapon the tool measures[/b]  %s\n%s" % [VIEWS[v]["name"], "[color=#ffe640]■ blade[/color]  [color=#ff5020]■ base[/color]  [color=#40ff60]■ tip[/color]" if v == 0 else ""]
			else:
				_labels[v].text = "[b]weights[/b]  %s  %s\n%s" % [poses[p][0], VIEWS[v]["name"], legend if v == 0 else ""]
		await _settle()
		for v in VIEWS.size():
			var shot := _viewports[v].get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * v, CELL.y * p))
	sheet.save_png(_out_dir.path_join("weights.png"))
	_mesh_instance.mesh = _plain_mesh
	_mesh_instance.material_override = null
	_anim.stop()


## ---------------------------------------------------------------- summary --

func _print_summary(report: Dictionary) -> void:
	print("pose_audit: class=%s clips=%s missing=%s" % [_class, ",".join((report["clips"] as Dictionary).keys()), ",".join(report["missing_clips"])])
	print("  skin check %.4f m   blade %s" % [report["skin_check_m"], JSON.stringify(report["blade"])])
	print("  blade weights %%: all %s  base %s  mid %s  tip %s" % [
		JSON.stringify(report["blade_weights"]), JSON.stringify(report["blade_weights_base"]),
		JSON.stringify(report["blade_weights_mid"]), JSON.stringify(report["blade_weights_tip"])])
	if not _blade.is_empty():
		var rows: Array = [["rest", report["rest"], false]]
		for clip in report["clips"]:
			rows.append([clip, report["clips"][clip]["stats"], true])
		for row in rows:
			var line := "  %-7s blade" % row[0]
			for key in ["blade_elevation_deg", "blade_heading_deg", "blade_vs_forearm_deg", "blade_lowest_m", "blade_length_m", "blade_bend_m", "sword_palm_to_hilt_m", "other_palm_to_hilt_m", "blade_to_leg_bone_m"]:
				var short: String = key.trim_prefix("blade_").trim_suffix("_deg").trim_suffix("_m")
				if row[2]:
					line += "  %s %.2f..%.2f" % [short, row[1][key]["min"], row[1][key]["max"]]
				else:
					line += "  %s %.2f" % [short, row[1][key]]
			print(line)
	var rest: Dictionary = report["rest"]
	print("  %-7s spine %+6.1f  head %+6.1f  head_fwd %+.3f  knees %5.1f/%5.1f  elbows R %5.1f L %5.1f" % [
		"rest", rest["spine_lean_deg"], rest["head_pitch_deg"], rest["head_forward_m"],
		rest["left_knee_deg"], rest["right_knee_deg"], rest["right_elbow_deg"], rest["left_elbow_deg"]])
	for clip in report["clips"]:
		var stats: Dictionary = report["clips"][clip]["stats"]
		print("  %-7s spine %+6.1f  head %+6.1f  head_fwd %+.3f  knees %5.1f/%5.1f  elbows R %5.1f L %5.1f   (clip means)" % [
			clip, stats["spine_lean_deg"]["mean"], stats["head_pitch_deg"]["mean"], stats["head_forward_m"]["mean"],
			stats["left_knee_deg"]["mean"], stats["right_knee_deg"]["mean"],
			stats["right_elbow_deg"]["mean"], stats["left_elbow_deg"]["mean"]])
