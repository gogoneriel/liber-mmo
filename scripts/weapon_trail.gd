class_name WeaponTrail
extends MeshInstance3D
## Tapered HDR shader ribbon behind held weapon(s) while an action clip plays.
## Supports twin weapons (Assassin dual daggers) and widens subtly during skills.
## Client-only. Headless runs never build it.

const WIDTH := 0.18
const POINTS := 14

var _pawn: CharacterBody3D
var _immediate := ImmediateMesh.new()
var _tracks: Array = [] # Array of Array[Vector3], one per weapon grip
var _tip_lens: Array[float] = []


func setup(pawn: CharacterBody3D) -> void:
	_pawn = pawn
	mesh = _immediate
	# Ribbon points are world-space. top_level keeps the pawn transform
	# from moving them a second time.
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var class_code := str(pawn.get("class_code"))
	var pal := FxPalettes.for_class(class_code)
	material_override = FxShaders.ribbon_material(pal["core"], pal["mid"], 3.8, 0.92)
	_tip_lens.clear()
	var mesh_code := str(pawn.get("mesh_code"))
	for entry in ClassGear.entries(mesh_code):
		if str(entry.get("hold", "grip")) == "grip":
			_tip_lens.append(float(entry.get("tip", 0.45)))
	if _tip_lens.is_empty():
		_tip_lens.append(0.45)


func _process(_delta: float) -> void:
	if _pawn == null or not is_instance_valid(_pawn):
		return
	if not _pawn.visible:
		if not _tracks.is_empty():
			_tracks.clear()
			_immediate.clear_surfaces()
		return
	var action_kind := str(_pawn.get("_action_kind"))
	var travel: Variant = _pawn.get("_travel")
	var traveling := travel is Dictionary and bool((travel as Dictionary).get("active", false))
	var acting := (float(_pawn.get("_action_anim_left")) > 0.0 and (action_kind == "attack" or action_kind == "skill")) or traveling
	if not acting:
		_tracks.clear()
		_immediate.clear_surfaces()
		return
	var tips := _tips_global()
	while _tracks.size() < tips.size():
		_tracks.append([])
	for idx in tips.size():
		var pts: Array = _tracks[idx]
		var tip: Vector3 = tips[idx]
		if pts.is_empty() or (pts[0] as Vector3).distance_to(tip) > 0.02:
			pts.push_front(tip)
			if pts.size() > POINTS:
				pts.pop_back()
	var variant := int(_pawn.get("_swing_variant"))
	var width_mult := BattleMotion.combo_trail_width(variant, action_kind == "skill", traveling)
	_draw_all(tips.size(), width_mult)


func _tips_global() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var body := _pawn.get("knight") as Node3D
	if body == null:
		out.append(_pawn.global_position + Vector3(0.0, 1.2, 0.0))
		return out
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		out.append(body.global_position + Vector3(0.0, 1.2, 0.0))
		return out
	var gear_idx := 0
	for child in skel.get_children():
		if child is BoneAttachment3D and str(child.name).begins_with("Gear_") and not str(child.name).contains("shield"):
			var weapon := (child as Node).get_child(0) as Node3D
			if weapon != null:
				var tlen := _tip_lens[mini(gear_idx, _tip_lens.size() - 1)]
				out.append(weapon.global_transform * Vector3(0.0, tlen, 0.0))
				gear_idx += 1
	if not out.is_empty():
		return out
	var hand := skel.find_bone("mixamorig_RightHand")
	if hand < 0:
		hand = skel.find_bone("mixamorig:RightHand")
	if hand >= 0:
		out.append(skel.global_transform * skel.get_bone_global_pose(hand).origin)
		return out
	out.append(body.global_position + Vector3(0.0, 1.2, 0.0))
	return out


func _draw_all(track_count: int, width_mult: float = 1.0) -> void:
	_immediate.clear_surfaces()
	for t_idx in track_count:
		var pts: Array = _tracks[t_idx]
		if pts.size() < 2:
			continue
		_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var count := float(pts.size() - 1)
		for i in pts.size():
			var t := float(i) / maxf(1.0, count)
			var fade := 1.0 - t
			var side := Vector3.RIGHT
			if i + 1 < pts.size():
				var along: Vector3 = (pts[i] as Vector3) - (pts[i + 1] as Vector3)
				if along.length_squared() > 0.0001:
					side = along.normalized().cross(Vector3.UP)
					if side.length_squared() < 0.01:
						side = Vector3.RIGHT
					else:
						side = side.normalized()
			var half := side * WIDTH * width_mult * fade
			_immediate.surface_set_color(Color(1.0, 1.0, 1.0, fade))
			_immediate.surface_set_uv(Vector2(t, 0.0))
			_immediate.surface_add_vertex((pts[i] as Vector3) + half)
			_immediate.surface_set_uv(Vector2(t, 1.0))
			_immediate.surface_add_vertex((pts[i] as Vector3) - half)
		_immediate.surface_end()
