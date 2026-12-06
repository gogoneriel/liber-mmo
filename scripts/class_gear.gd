class_name ClassGear
extends RefCounted
## Weapons that hang on a class body instead of living inside its skin.
##
## A weapon fused into the skinned mesh bends and shrinks with the arm,
## because the rig spreads it over several bones. A body listed here was
## made empty-handed. Its weapon is a rigid model of its own
## (tools/prep_weapon.py puts it in grip space) that rides one bone, so it
## keeps its shape and sits in the fist in every clip.
##
## The hold is measured from the rig's rest pose, not typed in by hand. A
## "grip" hold runs the hilt through the tunnel the curled fingers make; its
## blade leaves the thumb side, or the pinky side when `reverse` is set. A
## "strap" hold lays a shield on the outside of the forearm, its face
## pointing where the back of the hand points and its top toward the thumb.
## `lean_deg` tips the weapon toward the knuckles, `roll_deg` turns it
## around its own length and `shift` moves it in its own frame, for the
## last fit by eye.
##
## The pawn (scripts/player.gd), the clip tool (tools/polish_clips.gd) and
## the audit (tools/pose_audit.gd) all read this one table, so the weapon
## the tools pose and measure is the weapon the game draws.

const GEAR := {
	"tripo_warrior": [
		{
			"id": "crystal_greatsword",
			"scene": "res://assets/characters/warrior/Warrior_greatsword.glb",
			"hold": "grip",
			"side": "Right",
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			# In grip space, along the hilt: where the blade starts, where
			# the tip is, and where the second hand closes.
			"blade_from": 0.135,
			"tip": 0.623,
			"other_hand": -0.05,
		},
	],
	"tripo_paladin": [
		{
			"id": "crystal_longsword",
			"scene": "res://assets/characters/paladin/Paladin_longsword.glb",
			"hold": "grip",
			"side": "Right",
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			"blade_from": 0.075,
			"tip": 0.439,
		},
		{
			"id": "kite_shield",
			"scene": "res://assets/characters/paladin/Paladin_kite_shield.glb",
			"hold": "strap",
			"side": "Left",
			# Where the middle of the straps sits on the forearm, from the
			# elbow (0) to the wrist (1).
			"along": 0.6,
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			# The forearm runs through the two strap loops: they sit above
			# the middle of the shield, inside its hollow back.
			"shift": Vector3(-0.008, -0.06, -0.042),
		},
	],
	"tripo_assassin": [
		{
			"id": "crystal_daggers",
			"scene": "res://assets/characters/assassin/Assassin_dagger.glb",
			"hold": "grip",
			"side": "Right",
			"reverse": true,
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			"blade_from": 0.0,
			"tip": 0.243,
		},
		{
			"id": "crystal_daggers",
			"scene": "res://assets/characters/assassin/Assassin_dagger.glb",
			"hold": "grip",
			"side": "Left",
			"reverse": true,
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			"blade_from": 0.0,
			"tip": 0.243,
		},
	],
	"tripo_archer": [
		{
			"id": "crystal_bow",
			"scene": "res://assets/characters/archer/Archer_bow.glb",
			"hold": "grip",
			"side": "Left",
			"lean_deg": 0.0,
			# The bow's plane rides along the forearm, so the string runs in
			# front of the gauntlet instead of through it.
			"roll_deg": 90.0,
			"shift": Vector3.ZERO,
			# In the bow's grip space the "blade" line is the arrow: from
			# the handle out along the arrow's flight.
			"blade_from": 0.0,
			"tip": 0.3,
		},
	],
	"tripo_white_mage": [
		{
			"id": "radiant_staff",
			"scene": "res://assets/characters/white_mage/WhiteMage_radiant_staff.glb",
			"hold": "grip",
			"side": "Right",
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			"blade_from": 0.0,
			"tip": 0.286,
		},
	],
	"tripo_black_mage": [
		{
			"id": "shadow_staff",
			"scene": "res://assets/characters/black_mage/BlackMage_shadow_staff.glb",
			"hold": "grip",
			"side": "Right",
			"lean_deg": 0.0,
			"roll_deg": 0.0,
			"shift": Vector3.ZERO,
			"blade_from": 0.0,
			"tip": 0.286,
		},
	],
}

const FINGERS := ["Index", "Middle", "Ring", "Pinky"]


static func has_gear(mesh_code: String) -> bool:
	return GEAR.has(mesh_code)


static func entries(mesh_code: String) -> Array:
	return GEAR.get(mesh_code, [])


## Hang every weapon of `mesh_code` on the body's skeleton. Returns the
## weapon nodes in table order; a missing scene is reported and skipped.
static func attach(body: Node3D, mesh_code: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if body == null or not GEAR.has(mesh_code):
		return out
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		push_error("class gear: %s has no skeleton" % mesh_code)
		return out
	for entry in GEAR[mesh_code]:
		var path := str(entry["scene"])
		var scene: PackedScene = load(path) if ResourceLoader.exists(path) else null
		if scene == null:
			push_error("class gear: missing weapon scene %s" % path)
			continue
		var holder := scene.instantiate() as Node3D
		if holder == null:
			continue
		out.append(hang(skel, entry, holder))
	return out


## Put one weapon node on its bone. Split from attach() so a tool can hang a
## model it loaded by file path.
static func hang(skel: Skeleton3D, entry: Dictionary, holder: Node3D) -> Node3D:
	var bone := hold_bone(skel, entry)
	var slot := BoneAttachment3D.new()
	slot.name = "Gear_%s" % str(entry["id"])
	skel.add_child(slot)
	slot.bone_name = skel.get_bone_name(bone)
	slot.bone_idx = bone
	holder.name = str(entry["id"])
	holder.transform = hold_frame(skel, entry)
	slot.add_child(holder)
	return holder


static func bone(skel: Skeleton3D, short_name: String) -> int:
	var index := skel.find_bone("mixamorig_" + short_name)
	if index < 0:
		index = skel.find_bone("mixamorig:" + short_name)
	return index


static func hold_bone(skel: Skeleton3D, entry: Dictionary) -> int:
	if str(entry.get("hold", "grip")) == "strap":
		return bone(skel, str(entry["side"]) + "ForeArm")
	return bone(skel, str(entry["side"]) + "Hand")


## The weapon's frame in the space of the bone that carries it.
static func hold_frame(skel: Skeleton3D, entry: Dictionary) -> Transform3D:
	var strapped := str(entry.get("hold", "grip")) == "strap"
	var frame := strap_frame(skel, entry) if strapped else grip_frame(skel, str(entry["side"]))
	var basis := frame.basis
	if bool(entry.get("reverse", false)):
		basis = basis.rotated(basis.x.normalized(), PI)
	basis = basis.rotated(basis.z.normalized(), deg_to_rad(float(entry.get("lean_deg", 0.0))))
	basis = basis.rotated(basis.y.normalized(), deg_to_rad(float(entry.get("roll_deg", 0.0))))
	return Transform3D(basis, frame.origin + basis * (entry.get("shift", Vector3.ZERO) as Vector3))


## A shield's frame in forearm-bone space, from the rest pose: the origin
## lies on the outside of the forearm, +Z points where the back of the
## hand points, +Y points toward the thumb, so +X runs along the forearm.
static func strap_frame(skel: Skeleton3D, entry: Dictionary) -> Transform3D:
	var side := str(entry["side"])
	var forearm := bone(skel, side + "ForeArm")
	var hand := bone(skel, side + "Hand")
	if forearm < 0 or hand < 0:
		return Transform3D.IDENTITY
	var elbow := skel.get_bone_global_rest(forearm)
	var wrist := skel.get_bone_global_rest(hand)
	var along := (wrist.origin - elbow.origin).normalized()
	var fist := grip_frame(skel, side)
	# The fist frame's third axis leaves the back of a right hand and the
	# palm of a left one.
	var back := wrist.basis * fist.basis.z * (1.0 if side == "Right" else -1.0)
	var thumb := wrist.basis * fist.basis.y
	var z := (back - along * back.dot(along)).normalized()
	var x := along if z.cross(along).dot(thumb) > 0.0 else -along
	var basis := Basis(x, z.cross(x), z)
	var origin := elbow.origin.lerp(wrist.origin, float(entry.get("along", 0.5))) + z * float(entry.get("out", 0.0))
	return elbow.affine_inverse() * Transform3D(basis, origin)


## The fist's own frame in hand-bone space, from the rest pose: the origin
## is the middle of the finger tunnel, +Y runs out of the thumb side (where
## a blade leaves the fist), +X points the way the knuckles do.
static func grip_frame(skel: Skeleton3D, side: String) -> Transform3D:
	var hand := bone(skel, side + "Hand")
	if hand < 0:
		return Transform3D.IDENTITY
	var to_hand := skel.get_bone_global_rest(hand).affine_inverse()
	var mids: Array[Vector3] = []
	var knuckles := Vector3.ZERO
	for finger in FINGERS:
		var first := bone(skel, "%sHand%s1" % [side, finger])
		var last := bone(skel, "%sHand%s4" % [side, finger])
		if first < 0 or last < 0:
			return Transform3D.IDENTITY
		var knuckle := to_hand * skel.get_bone_global_rest(first).origin
		var fingertip := to_hand * skel.get_bone_global_rest(last).origin
		mids.append((knuckle + fingertip) * 0.5)
		knuckles += knuckle * 0.25
	var center := (mids[0] + mids[1] + mids[2] + mids[3]) * 0.25
	var axis := (mids[0] - mids[3]).normalized()
	var edge := (knuckles - axis * knuckles.dot(axis)).normalized()
	return Transform3D(Basis(edge, axis, edge.cross(axis)), center)
