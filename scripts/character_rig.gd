class_name CharacterRig
extends Node
## Shared character appearance controller attached to any class GLB instance
## (both MenuCharacterStage and live battlefield Player pawns).
##
## Responsibilities:
##   1. Mounts CharacterHead onto `mixamorig:Head` and locates the split
##      `Helmet` MeshInstance3D inside the class GLB.
##   2. Attaches a post-animation SkeletonModifier3D that applies axis-accurate
##      per-class Male/Female, Height, and Weight anatomical bone morphing while
##      counter-scaling Neck/Head and Hands so Tripo faces and ClassGear weapons
##      keep their exact sculpted proportions.
##   3. Exposes instant 1-click `set_helmet_hidden(bool)` and combat shader sync.

var _body: Node3D
var _mesh_code := ""
var _appearance: Dictionary = CharacterAppearance.defaults()
var _helmet_node: MeshInstance3D
var _head_node: CharacterHead
var _morph: AppearanceSkeletonModifier


class AppearanceSkeletonModifier extends SkeletonModifier3D:
	## Height/Weight cosmetic morph only. True male/female silhouettes come from
	## dedicated class body GLBs via ClassBodies — no cross-gender bone stretch.

	var mesh_code := ""
	var gender := "male"
	var height := 1.0
	var weight := 1.0
	var _bones := {}
	var _cached := false

	func _cache_bones(skel: Skeleton3D) -> void:
		if _cached:
			return
		_cached = true
		for short_name in [
			"Hips", "Spine", "Spine1", "Spine2",
			"Neck", "Head",
			"LeftShoulder", "RightShoulder",
			"LeftArm", "RightArm",
			"LeftForeArm", "RightForeArm",
			"LeftHand", "RightHand",
			"LeftUpLeg", "RightUpLeg",
			"LeftLeg", "RightLeg",
		]:
			var idx := skel.find_bone("mixamorig:" + short_name)
			if idx < 0:
				idx = skel.find_bone("mixamorig_" + short_name)
			if idx >= 0:
				_bones[short_name] = idx

	func _process_modification_with_delta(_delta: float) -> void:
		var skel := get_skeleton()
		if skel == null:
			return
		_cache_bones(skel)

		var h := clampf(height, CharacterAppearance.HEIGHT_MIN, CharacterAppearance.HEIGHT_MAX)
		var w := clampf(weight, CharacterAppearance.WEIGHT_MIN, CharacterAppearance.WEIGHT_MAX)
		var w_delta := w - 1.0 # [-0.22 .. +0.30]
		var h_delta := h - 1.0 # [-0.20 .. +0.22]

		# Verified Mixamo bone local axes on shipped Tripo GLBs:
		#   Hips/Spine/Spine1/Spine2: X = front-back depth, Y = height, Z = left-right breadth
		#   Shoulder: Y = clavicle span
		#   Arm/ForeArm/UpLeg/Leg: Y = length, X/Z = girth
		var hips_d := clampf(1.0 + w_delta * 0.42, 0.78, 1.32)
		var hips_w := clampf(1.0 + w_delta * 0.36, 0.80, 1.32)

		var waist_d := clampf(1.0 + w_delta * 0.56, 0.72, 1.40)
		var waist_w := clampf(1.0 + w_delta * 0.48, 0.70, 1.38)

		var mid_d := clampf(1.0 + w_delta * 0.44, 0.76, 1.34)
		var mid_w := clampf(1.0 + w_delta * 0.38, 0.76, 1.32)

		var chest_d := clampf(1.0 + w_delta * 0.42, 0.78, 1.34)
		var chest_w := clampf(1.0 + w_delta * 0.34, 0.76, 1.32)

		var torso_y := clampf(1.0 - h_delta * 0.08, 0.94, 1.06)
		var leg_y := clampf(1.0 + h_delta * 0.06, 0.95, 1.06)

		_mul_bone_scale(skel, "Hips", Vector3(hips_d, 1.0, hips_w))
		_mul_bone_scale(skel, "Spine", Vector3(waist_d / hips_d, torso_y, waist_w / hips_w))
		_mul_bone_scale(skel, "Spine1", Vector3(mid_d / waist_d, 1.0, mid_w / waist_w))
		_mul_bone_scale(skel, "Spine2", Vector3(chest_d / mid_d, 1.0, chest_w / mid_w))

		# Counter-scale Neck so torso breadth/depth never warps the head/helmet
		_mul_bone_scale(skel, "Neck", Vector3(1.0 / chest_d, 1.0 / torso_y, 1.0 / chest_w))

		# Keep Head & Helmet isotropic vs non-uniform root scale
		var root_xz := 1.0 + w_delta * 0.28
		var target_head_world := clampf(pow(h, 0.52), 0.88, 1.12)
		var head_y := clampf(target_head_world / maxf(0.55, h), 0.80, 1.20)
		var head_xz := clampf(target_head_world / maxf(0.60, root_xz), 0.78, 1.35)
		_mul_bone_scale(skel, "Head", Vector3(head_xz, head_y, head_xz))

		var shld_span := clampf(1.0 + w_delta * 0.14, 0.82, 1.22)
		var arm_girth := clampf(1.0 + w_delta * 0.36, 0.76, 1.32)
		var leg_girth := clampf(1.0 + w_delta * 0.34, 0.78, 1.30)

		var shld_x := 1.0 / chest_d
		var shld_y := shld_span
		var shld_z := 1.0 / chest_w
		var arm_x := arm_girth
		var arm_z := arm_girth
		var hand_comp_x := clampf(1.0 / maxf(0.55, arm_girth * root_xz), 0.65, 1.45)
		var hand_comp_y := clampf(1.0 / maxf(0.55, shld_span * h), 0.72, 1.35)
		var hand_comp_z := hand_comp_x

		for side in ["Left", "Right"]:
			_mul_bone_scale(skel, side + "Shoulder", Vector3(shld_x, shld_y, shld_z))
			_mul_bone_scale(skel, side + "Arm", Vector3(arm_x, 1.0 / maxf(0.75, shld_span), arm_z))
			_mul_bone_scale(skel, side + "ForeArm", Vector3(1.0, 1.0, 1.0))
			_mul_bone_scale(skel, side + "Hand", Vector3(hand_comp_x, hand_comp_y, hand_comp_z))
			_mul_bone_scale(skel, side + "UpLeg", Vector3(leg_girth / hips_d, leg_y, leg_girth / hips_w))
			_mul_bone_scale(skel, side + "Leg", Vector3(1.0, 1.0, 1.0))

	func _mul_bone_scale(skel: Skeleton3D, short_name: String, factor: Vector3) -> void:
		if not _bones.has(short_name):
			return
		var idx: int = _bones[short_name]
		var cur := skel.get_bone_pose_scale(idx)
		skel.set_bone_pose_scale(idx, Vector3(cur.x * factor.x, cur.y * factor.y, cur.z * factor.z))


static func attach(body: Node3D, mesh_code: String, appearance: Dictionary) -> CharacterRig:
	if body == null:
		return null
	var existing := body.get_node_or_null("CharacterRig") as CharacterRig
	if existing != null:
		existing.apply_appearance(appearance)
		return existing
	var rig := CharacterRig.new()
	rig.name = "CharacterRig"
	rig._body = body
	rig._mesh_code = mesh_code
	body.add_child(rig)
	rig._setup(appearance)
	return rig


func _setup(appearance: Dictionary) -> void:
	_helmet_node = _find_helmet_mesh(_body)
	var skel := _body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		_morph = skel.get_node_or_null("AppearanceSkeletonModifier") as AppearanceSkeletonModifier
		if _morph == null:
			_morph = AppearanceSkeletonModifier.new()
			_morph.name = "AppearanceSkeletonModifier"
			skel.add_child(_morph)
		_morph.mesh_code = _mesh_code
	_head_node = CharacterHead.attach(_body, _mesh_code, appearance)
	apply_appearance(appearance)


func apply_appearance(raw: Dictionary) -> void:
	_appearance = CharacterAppearance.sanitize(raw)
	if _morph != null:
		_morph.mesh_code = _mesh_code
		_morph.gender = str(_appearance["gender"])
		_morph.height = float(_appearance["height"])
		_morph.weight = float(_appearance["weight"])
	if _head_node != null:
		_head_node.apply_appearance(_appearance)
	set_helmet_hidden(bool(_appearance["hide_helmet"]))


## Instant 1-click toggle: hides the class helmet/hood/mask and reveals
## the custom CharacterHead, or restores the helmet.
func set_helmet_hidden(hidden: bool) -> void:
	_appearance["hide_helmet"] = hidden
	if _helmet_node != null and is_instance_valid(_helmet_node):
		_helmet_node.visible = not hidden
	if _head_node != null and is_instance_valid(_head_node):
		_head_node.visible = hidden


func is_helmet_hidden() -> bool:
	return bool(_appearance.get("hide_helmet", false))


## Sync battlefield visual state (stealth alpha, low-HP damage stain, death
## darkening, ally clone rim) onto custom ShaderMaterial Tripo heads.
func set_combat_visual(alive: bool, ghost: bool, invuln: bool, damage_lost: float, ally_clone_rim: bool) -> void:
	if _head_node != null and is_instance_valid(_head_node):
		_head_node.set_combat_visual(alive, ghost, invuln, damage_lost, ally_clone_rim)


## Temporarily show both Helmet and CharacterHead during Player._apply_gear()
## material caching so hit flash, stealth, and death tint cover both states.
func set_all_head_parts_visible_for_cache() -> void:
	if _helmet_node != null and is_instance_valid(_helmet_node):
		_helmet_node.visible = true
	if _head_node != null and is_instance_valid(_head_node):
		_head_node.visible = true


static func _find_helmet_mesh(body: Node3D) -> MeshInstance3D:
	if body == null:
		return null
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if str(mi.name) == "Helmet":
			return mi
	return null
