class_name WeaponTrail
extends MeshInstance3D
## A short ribbon behind the held weapon while an action clip is playing.
## Client-only. Headless runs never build it.

const WIDTH := 0.045
const POINTS := 7
const SCHOOL := {
	"paladin": Color(0.95, 0.82, 0.42, 0.8),
	"warrior": Color(0.72, 0.1, 0.08, 0.85),
	"assassin": Color(0.48, 0.16, 0.62, 0.8),
	"archer": Color(0.55, 0.72, 0.32, 0.55),
	"white_mage": Color(0.95, 0.9, 0.7, 0.7),
	"black_mage": Color(0.42, 0.12, 0.7, 0.75),
}

var _pawn: CharacterBody3D
var _immediate := ImmediateMesh.new()
var _points: Array[Vector3] = []
var _tip_len := 0.4


func setup(pawn: CharacterBody3D) -> void:
	_pawn = pawn
	mesh = _immediate
	# Ribbon points are world-space. top_level keeps the pawn transform
	# from moving them a second time.
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	var tint: Color = SCHOOL.get(str(pawn.get("class_code")), Color(0.8, 0.8, 0.8, 0.7))
	mat.albedo_color = tint
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(tint.r, tint.g, tint.b)
	mat.emission_energy_multiplier = 1.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	var mesh_code := str(pawn.get("mesh_code"))
	for entry in ClassGear.entries(mesh_code):
		if str(entry.get("hold", "grip")) == "grip":
			_tip_len = float(entry.get("tip", _tip_len))
			break


func _process(_delta: float) -> void:
	if _pawn == null or not is_instance_valid(_pawn):
		return
	var acting := float(_pawn.get("_action_anim_left")) > 0.0
	if not acting:
		_points.clear()
		_immediate.clear_surfaces()
		return
	var tip := _tip_global()
	if _points.is_empty() or _points[0].distance_to(tip) > 0.02:
		_points.push_front(tip)
		if _points.size() > POINTS:
			_points.pop_back()
	_draw()


func _tip_global() -> Vector3:
	var body := _pawn.get("knight") as Node3D
	if body == null:
		return _pawn.global_position + Vector3(0.0, 1.2, 0.0)
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return body.global_position + Vector3(0.0, 1.2, 0.0)
	for child in skel.get_children():
		if child is BoneAttachment3D and str(child.name).begins_with("Gear_") and not str(child.name).contains("shield"):
			var weapon := (child as Node).get_child(0) as Node3D
			if weapon != null:
				return weapon.global_transform * Vector3(0.0, _tip_len, 0.0)
	var hand := skel.find_bone("mixamorig_RightHand")
	if hand < 0:
		hand = skel.find_bone("mixamorig:RightHand")
	if hand >= 0:
		return skel.global_transform * skel.get_bone_global_pose(hand).origin
	return body.global_position + Vector3(0.0, 1.2, 0.0)


func _draw() -> void:
	_immediate.clear_surfaces()
	if _points.size() < 2:
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _points.size():
		var fade := 1.0 - float(i) / float(_points.size())
		var side := Vector3.RIGHT
		if i + 1 < _points.size():
			var along: Vector3 = _points[i] - _points[i + 1]
			if along.length_squared() > 0.0001:
				side = along.normalized().cross(Vector3.UP)
				if side.length_squared() < 0.01:
					side = Vector3.RIGHT
				else:
					side = side.normalized()
		var half := side * WIDTH * fade
		_immediate.surface_set_color(Color(1, 1, 1, fade))
		_immediate.surface_add_vertex(_points[i] + half)
		_immediate.surface_add_vertex(_points[i] - half)
	_immediate.surface_end()
