extends SceneTree
## Build a class body's final clips from the vendor's raw retargets.
##
## Why this exists: the retarget presets are generic. They know nothing of
## the weapon in the hand, they bow the spine far past the hero pose, they
## run a 6.6 s sword swing the pawn must squeeze into 1.1 s, and their hips
## carry travel the pawn's physics already owns. This tool reads the raw
## clips (tools/graft_animations.py --keep-root) and writes the clips the
## game plays:
##
##   idle    built here: the hero stance with the weapon held the way the
##           hero art holds it, light breathing, feet planted
##   walk    the vendor's legs and torso; the hips keep their height so the
##   run     feet reach the ground; the sword arm carries the weapon
##   strike  cut to the real swing, 1.1 s long, less bow, both hands on the
##           hilt for a two-handed class, one hand for a class with a shield
##
## A class with a shield keeps its shield arm in guard in every clip: the
## forearm across the front of the body, the shield's face out.
##   hit     0.55 s, the weapon stays low instead of flying overhead
##   death   the hips keep their height, so the body lies on the ground
##   jump    takeoff to touchdown only, timed to the pawn's airtime
##
## Usage (headless is fine, nothing is drawn):
##   godot --headless --path . -s tools/polish_clips.gd -- <class> <raw.glb> <out.json>
##
## The JSON goes to tools/write_clips.py, which writes it into the body GLB.
## All positions are in skeleton space: the body is 1 unit tall, faces +X,
## its right hand is on +Z and the ground is y = 0.

const ClassGearScript := preload("res://scripts/class_gear.gd")

const FWD := Vector3(1.0, 0.0, 0.0)
const UP := Vector3(0.0, 1.0, 0.0)
const RIGHT := Vector3(0.0, 0.0, 1.0)
const STRIKE_SPAN := 1.1
const HIT_SPAN := 0.55
const JUMP_SPAN := 2.0 * 4.5 / 9.8

const RECIPES := {
	"warrior": {
		"mesh": "tripo_warrior",
		"two_handed": true,
		# Idle: sword hand at hip height with the elbow bent, blade forward
		# and down with the tip just off the ground, like the hero art.
		"idle_wrist": Vector3(0.05, 0.62, 0.205),
		"idle_tip_height": 0.022,
		"idle_heading_deg": 18.0,
		"idle_off_wrist": Vector3(0.012, 0.538, -0.168),
		# Walking and running: the hand rides higher and the tip clears
		# the ground through the whole stride.
		"move_wrist": Vector3(-0.005, 0.565, 0.2),
		"move_elevation_deg": -28.0,
		"move_heading_deg": 16.0,
		"move_follow": 0.3,
		# Strike: seconds of the raw swing, and where each lands in the
		# 1.1 s the pawn gives it.
		"strike_keys": [[0.0, 1.05], [0.24, 1.88], [0.38, 2.82], [0.62, 3.2], [1.1, 3.6]],
		# How much of the vendor's bow the hips, the spine and the head keep.
		"strike_hips": 0.6,
		"strike_spine": 0.45,
		"strike_head": 0.45,
		# The blow: from the first to the second clip second the hands
		# drop and the blade tips down past level, so the cut lands
		# instead of stopping in the air. It stays down until the return.
		"strike_blow": [0.3, 0.4],
		"strike_blow_drop": Vector3(0.03, -0.07, 0.0),
		"strike_blow_tip_deg": 62.0,
		# When the sword starts back to the stance.
		"strike_return": 0.7,
		# How much of the vendor's forward lean the run keeps, in the hips
		# and in the spine.
		"run_hips": 0.7,
		"run_lean": 0.7,
		# Jump: how far each foot tucks at the top, from where the vendor
		# clip leaves it. The off leg leads, the sword leg trails.
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		# The off wrist at the top of the jump: x forward, y up, z out
		# from the body. The arm swings wide for balance.
		"jump_off_wrist": Vector3(0.04, 0.67, 0.3),
		# The sword hand's rise at the top, and where the blade points
		# there: out to the side, so the wrist keeps a real angle.
		"jump_sword_lift": Vector3(0.04, 0.09, 0.06),
		"jump_sword_elevation_deg": -38.0,
		"jump_sword_heading_deg": 62.0,
	},
	"paladin": {
		"mesh": "tripo_paladin",
		"two_handed": false,
		# Idle: the sword hand low by the hip, the blade forward, down
		# and a little out. The longsword is too short to reach the
		# ground, so the angle is given, not solved.
		"idle_wrist": Vector3(0.012, 0.552, 0.205),
		"idle_elevation_deg": -16.0,
		"idle_heading_deg": 22.0,
		# Guard: the shield wrist from the chest (x forward, y up, z out
		# to the shield side), the way the shield's face points (degrees
		# from straight ahead toward the shield side, and up), where the
		# elbow goes, and how much of the chest's turn the guard follows.
		"guard_wrist": Vector3(0.15, -0.1, 0.02),
		"guard_facing_deg": 32.0,
		"guard_facing_up_deg": 4.0,
		"guard_pole": Vector3(-0.2, -0.8, 0.9),
		"guard_follow": 0.5,
		"move_wrist": Vector3(0.0, 0.58, 0.21),
		"move_elevation_deg": -24.0,
		"move_heading_deg": 20.0,
		"move_follow": 0.3,
		"strike_keys": [[0.0, 1.05], [0.24, 1.88], [0.38, 2.82], [0.62, 3.2], [1.1, 3.6]],
		"strike_hips": 0.6,
		"strike_spine": 0.45,
		"strike_head": 0.45,
		"strike_blow": [0.3, 0.4],
		"strike_blow_drop": Vector3(0.03, -0.09, 0.0),
		"strike_blow_tip_deg": 72.0,
		"strike_return": 0.7,
		# The shield swings out of the sword's way during the cut.
		"strike_guard_shift": Vector3(-0.03, 0.0, 0.05),
		"run_hips": 0.7,
		"run_lean": 0.7,
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		"jump_guard_shift": Vector3(0.0, 0.05, 0.06),
		"jump_sword_lift": Vector3(0.05, 0.13, 0.08),
		"jump_sword_elevation_deg": -22.0,
		"jump_sword_heading_deg": 70.0,
	},
}

var _class := ""
var _recipe := {}
var _skel: Skeleton3D
var _source := {}
var _rot_track := {}
var _pos_track := {}
var _hips := -1
var _rest_rot: Array[Quaternion] = []
var _rest_hips := Vector3.ZERO
var _rest_pose := {}
var _fingers: Array[int] = []
var _sword := {}
var _sword_side := "Right"
var _off_side := "Left"
var _hold := {}
var _shield := {}
var _shield_frame := Transform3D.IDENTITY
var _chest_rest := Basis.IDENTITY
var _foot_rest := {}
var _idle_pose := {}


func _initialize() -> void:
	# The skeleton only refreshes its bones once the tree is running.
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or not RECIPES.has(str(args[0])):
		printerr("usage: -s tools/polish_clips.gd -- <%s> <raw.glb> <out.json>" % "|".join(RECIPES.keys()))
		quit(2)
		return
	_class = str(args[0])
	_recipe = RECIPES[_class]
	if not _load(str(args[1])):
		quit(1)
		return
	var clips := {
		"idle": _make_idle(),
		"walk": _make_move("walk"),
		"run": _make_move("run"),
		"strike": _make_strike(),
		"hit": _make_hit(),
		"death": _make_death(),
		"jump": _make_jump(),
	}
	var out := {"class": _class, "clips": {}}
	for clip in clips:
		out["clips"][clip] = _pack(clips[clip])
		print("polish_clips: %-6s %.3f s  %d frames  %s" % [clip, clips[clip]["length"], (clips[clip]["frames"] as Array).size(), "loop" if clips[clip]["loop"] else "once"])
	var file := FileAccess.open(str(args[2]), FileAccess.WRITE)
	if file == null:
		printerr("polish_clips: cannot write %s" % str(args[2]))
		quit(1)
		return
	file.store_string(JSON.stringify(out))
	file.close()
	print("polish_clips: wrote %s" % str(args[2]))
	quit(0)


## ------------------------------------------------------------------- load --

func _load(path: String) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		printerr("polish_clips: cannot read %s" % path)
		return false
	var body := doc.generate_scene(state) as Node3D
	root.add_child(body)
	_skel = body.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skel == null or player == null:
		printerr("polish_clips: %s has no skeleton with clips" % path)
		return false
	_hips = _b("Hips")
	_skel.reset_bone_poses()
	for bone in _skel.get_bone_count():
		_rest_rot.append(_skel.get_bone_rest(bone).basis.get_rotation_quaternion())
		var bone_name := _skel.get_bone_name(bone)
		for finger in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
			if bone_name.contains("Hand" + finger):
				_fingers.append(bone)
	_rest_hips = _skel.get_bone_rest(_hips).origin
	if _gp(_b("RightHand")).z <= 0.0 or _gp(_b("HeadTop_End")).y < 0.9:
		printerr("polish_clips: the rig does not face +X with its right hand on +Z, 1 unit tall")
		return false
	# Idle is built from the rest pose, so the raw file needs no idle clip.
	for clip in ["walk", "run", "strike", "hit", "death", "jump"]:
		if not player.has_animation(clip):
			printerr("polish_clips: raw file has no %s clip" % clip)
			return false
		var anim := player.get_animation(clip)
		_source[clip] = anim
		_rot_track[clip] = {}
		_pos_track[clip] = -1
		for track in anim.get_track_count():
			var bone := _skel.find_bone(str(anim.track_get_path(track).get_subname(0)))
			if bone < 0:
				continue
			if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D:
				_rot_track[clip][bone] = track
			elif anim.track_get_type(track) == Animation.TYPE_POSITION_3D and bone == _hips:
				_pos_track[clip] = track
	_rest_pose = _grab()
	for side in ["Left", "Right"]:
		_hold[side] = ClassGearScript.grip_frame(_skel, side)
		_foot_rest[side] = {"pos": _gp(_b(side + "Foot")), "rot": _gq(_b(side + "Foot"))}
	for entry in ClassGearScript.entries(str(_recipe["mesh"])):
		if str(entry.get("hold", "")) == "grip":
			_sword = entry
			_sword_side = str(entry["side"])
			_off_side = "Left" if _sword_side == "Right" else "Right"
			_hold[_sword_side] = ClassGearScript.hold_frame(_skel, entry)
		elif str(entry.get("hold", "")) == "strap":
			_shield = entry
			_shield_frame = ClassGearScript.hold_frame(_skel, entry)
	_chest_rest = _skel.get_bone_global_rest(_b("Spine2")).basis.orthonormalized()
	if _sword.is_empty():
		printerr("polish_clips: %s has no sword in scripts/class_gear.gd" % _class)
		return false
	return true


func _pack(clip: Dictionary) -> Dictionary:
	var frames: Array = clip["frames"]
	var bones := {}
	for bone in _skel.get_bone_count():
		var keys := []
		for frame in frames:
			var q: Quaternion = (frame["rot"] as Array)[bone]
			keys.append([snappedf(q.x, 0.000001), snappedf(q.y, 0.000001), snappedf(q.z, 0.000001), snappedf(q.w, 0.000001)])
		bones[_skel.get_bone_name(bone)] = keys
	var hips := []
	for frame in frames:
		var p: Vector3 = frame["hips"]
		hips.append([snappedf(p.x, 0.000001), snappedf(p.y, 0.000001), snappedf(p.z, 0.000001)])
	return {"length": clip["length"], "loop": clip["loop"], "rotations": bones, "hips": hips, "hips_bone": _skel.get_bone_name(_hips)}


## ------------------------------------------------------------- pose tools --

func _b(short_name: String) -> int:
	return ClassGearScript.bone(_skel, short_name)


func _gp(bone: int) -> Vector3:
	return _skel.get_bone_global_pose(bone).origin


func _gq(bone: int) -> Quaternion:
	return _skel.get_bone_global_pose(bone).basis.get_rotation_quaternion()


func _set_gq(bone: int, q: Quaternion) -> void:
	var parent := _skel.get_bone_parent(bone)
	var above := _gq(parent) if parent >= 0 else Quaternion.IDENTITY
	_skel.set_bone_pose_rotation(bone, (above.inverse() * q).normalized())


## Turn a bone around an axis given in skeleton space.
func _turn(bone: int, axis: Vector3, angle: float) -> void:
	_set_gq(bone, Quaternion(axis.normalized(), angle) * _gq(bone))


## Turn a bone by the shortest arc that carries one direction onto another.
func _swing(bone: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.00001 or to.length() < 0.00001:
		return
	_set_gq(bone, Quaternion(from.normalized(), to.normalized()) * _gq(bone))


func _grab() -> Dictionary:
	var rot: Array[Quaternion] = []
	for bone in _skel.get_bone_count():
		rot.append(_skel.get_bone_pose_rotation(bone))
	return {"rot": rot, "hips": _skel.get_bone_pose_position(_hips)}


func _put(pose: Dictionary) -> void:
	var rot: Array = pose["rot"]
	for bone in _skel.get_bone_count():
		_skel.set_bone_pose_rotation(bone, rot[bone])
	_skel.set_bone_pose_position(_hips, pose["hips"])


## Blend the skeleton's current pose toward `pose` by `weight`, on the
## given bones (all of them and the hips when the list is empty).
func _toward(pose: Dictionary, weight: float, bones: Array = []) -> void:
	if weight <= 0.0:
		return
	var rot: Array = pose["rot"]
	var list: Array = bones if not bones.is_empty() else range(_skel.get_bone_count())
	for bone in list:
		_skel.set_bone_pose_rotation(bone, _skel.get_bone_pose_rotation(bone).slerp(rot[bone], weight))
	if bones.is_empty():
		_skel.set_bone_pose_position(_hips, _skel.get_bone_pose_position(_hips).lerp(pose["hips"], weight))


## Scale how far the given bones have turned away from their rest pose.
func _ease_from_rest(short_names: Array, amount: float) -> void:
	for short_name in short_names:
		var bone := _b(short_name)
		_skel.set_bone_pose_rotation(bone, _rest_rot[bone].slerp(_skel.get_bone_pose_rotation(bone), amount))


func _chain(side: String, part: String) -> Array:
	var names: Array = ["Shoulder", "Arm", "ForeArm", "Hand"] if part == "arm" else ["UpLeg", "Leg", "Foot", "ToeBase"]
	var out := []
	for short_name in names:
		out.append(_b(side + short_name))
	return out


## Two-bone reach: bend `upper` and `lower` so `tip` lands on `target`,
## with the middle joint pushed toward `pole`.
func _ik(upper: int, lower: int, tip: int, target: Vector3, pole: Vector3) -> void:
	var a := _gp(upper)
	var l1 := _gp(lower).distance_to(a)
	var l2 := _gp(tip).distance_to(_gp(lower))
	var to := target - a
	var d := clampf(to.length(), absf(l1 - l2) + 0.0005, l1 + l2 - 0.0005)
	var n := to.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var side := pole - n * pole.dot(n)
	side = side.normalized() if side.length() > 0.0001 else n.cross(UP).normalized()
	var middle := a + n * x + side * h
	_swing(upper, _gp(lower) - a, middle - a)
	_swing(lower, _gp(tip) - _gp(lower), a + n * d - middle)


## Where the elbow sits now, as a direction from the shoulder: the pole
## that keeps the elbow where the vendor's clip put it.
func _elbow_pole(side: String) -> Vector3:
	return _gp(_b(side + "ForeArm")) - _gp(_b(side + "Arm"))


## Take some of the tilt out of the hips and put the feet back where they
## stood, so a smaller bow does not slide the boots.
func _ease_hips(amount: float) -> void:
	var feet := {}
	for side in ["Left", "Right"]:
		feet[side] = {"pos": _gp(_b(side + "Foot")), "rot": _gq(_b(side + "Foot"))}
	_skel.set_bone_pose_rotation(_hips, _rest_rot[_hips].slerp(_skel.get_bone_pose_rotation(_hips), amount))
	for side in ["Left", "Right"]:
		_ik(_b(side + "UpLeg"), _b(side + "Leg"), _b(side + "Foot"), feet[side]["pos"], FWD)
		_set_gq(_b(side + "Foot"), feet[side]["rot"])


## The hand's rotation in skeleton space that points its weapon frame's
## length along `axis` with the knuckles toward `edge`.
func _hand_basis(side: String, axis: Vector3, edge: Vector3) -> Basis:
	var y := axis.normalized()
	var x := (edge - y * edge.dot(y)).normalized()
	return Basis(x, y, x.cross(y)) * (_hold[side] as Transform3D).basis.orthonormalized().inverse()


## Put a wrist somewhere and aim what the fist holds.
func _hold_wrist(side: String, wrist: Vector3, axis: Vector3, edge: Vector3, pole: Vector3) -> void:
	_ik(_b(side + "Arm"), _b(side + "ForeArm"), _b(side + "Hand"), wrist, pole)
	_set_gq(_b(side + "Hand"), _hand_basis(side, axis, edge).get_rotation_quaternion())


## Put the middle of a fist on a point and aim what it holds.
func _hold_grip(side: String, grip: Vector3, axis: Vector3, edge: Vector3, pole: Vector3) -> void:
	var basis := _hand_basis(side, axis, edge)
	_hold_wrist(side, grip - basis * (_hold[side] as Transform3D).origin, axis, edge, pole)


## The sword's frame in skeleton space for the current pose.
func _sword_now() -> Transform3D:
	return _skel.get_bone_global_pose(_b(_sword_side + "Hand")) * (_hold[_sword_side] as Transform3D)


func _sword_tip() -> Vector3:
	return _sword_now() * Vector3(0.0, float(_sword["tip"]), 0.0)


## Close the other fist on the hilt, below the sword hand.
func _second_hand(weight: float) -> void:
	if weight <= 0.0:
		return
	var before := _grab()
	var sword := _sword_now()
	var grip := sword * Vector3(0.0, float(_sword["other_hand"]), 0.0)
	var chest := _gp(_b("Spine2"))
	var pole := (_gp(_b(_off_side + "Arm")) - chest) + Vector3(-0.3, -0.5, 0.0)
	_hold_grip(_off_side, grip, sword.basis.y, sword.basis.x, pole)
	if weight < 1.0:
		var held := _grab()
		_put(before)
		_toward(held, weight, _chain(_off_side, "arm"))


## Which way the chest faces on the ground plane, following `follow` of its
## turn away from straight ahead.
func _chest_forward(follow: float) -> Vector3:
	var now := _skel.get_bone_global_pose(_b("Spine2")).basis.orthonormalized()
	var turned := now * _chest_rest.inverse() * FWD
	turned.y = 0.0
	if turned.length() < 0.2:
		return FWD
	return FWD.lerp(turned.normalized(), follow).normalized()


## Hold the shield arm in guard: the wrist rides in front of the chest and
## the forearm rolls until the shield's face points out. `shift` moves the
## wrist (x forward, y up, z out to the shield side). Returns how far the
## forearm had to roll, in degrees.
func _guard(weight: float = 1.0, shift: Vector3 = Vector3.ZERO) -> float:
	if _shield.is_empty() or weight <= 0.0:
		return 0.0
	var before := _grab()
	var side := str(_shield["side"])
	var forward := _chest_forward(float(_recipe["guard_follow"]))
	var out := forward.cross(UP) * (1.0 if side == "Right" else -1.0)
	var at: Vector3 = (_recipe["guard_wrist"] as Vector3) + shift
	var wrist := _gp(_b("Spine2")) + forward * at.x + UP * at.y + out * at.z
	var p: Vector3 = _recipe["guard_pole"]
	var arm := _b(side + "Arm")
	var forearm := _b(side + "ForeArm")
	var hand := _b(side + "Hand")
	_ik(arm, forearm, hand, wrist, forward * p.x + UP * p.y + out * p.z)
	var heading := deg_to_rad(float(_recipe["guard_facing_deg"]))
	var rise := deg_to_rad(float(_recipe["guard_facing_up_deg"]))
	var face := (forward * cos(heading) + out * sin(heading)) * cos(rise) + UP * sin(rise)
	var along := (_gp(hand) - _gp(forearm)).normalized()
	var want := (face - along * face.dot(along)).normalized()
	var have := (_skel.get_bone_global_pose(forearm).basis.orthonormalized() * _shield_frame.basis.z).normalized()
	var roll := atan2(along.dot(have.cross(want)), have.dot(want))
	_turn(forearm, along, roll)
	# The fist follows the forearm.
	_skel.set_bone_pose_rotation(hand, _rest_rot[hand])
	if weight < 1.0:
		var held := _grab()
		_put(before)
		_toward(held, weight, _chain(side, "arm"))
	return rad_to_deg(roll)


## How far the forearm is turned around its own length against the upper
## arm, in degrees, compared with the rest pose. A large number wrings the
## elbow, because the mesh has one forearm bone.
func _forearm_twist(side: String) -> float:
	var forearm := _b(side + "ForeArm")
	var axis := _skel.get_bone_rest(_b(side + "Hand")).origin.normalized()
	var q := (_rest_rot[forearm].inverse() * _skel.get_bone_pose_rotation(forearm)).normalized()
	var along := Vector3(q.x, q.y, q.z).dot(axis)
	return rad_to_deg(2.0 * atan2(along, q.w))


func _direction(elevation_deg: float, heading_deg: float) -> Vector3:
	var e := deg_to_rad(elevation_deg)
	var h := deg_to_rad(heading_deg)
	var out_side := RIGHT if _sword_side == "Right" else -RIGHT
	return (FWD * cos(h) + out_side * sin(h)) * cos(e) + UP * sin(e)


func _plant(side: String, offset: Vector3, yaw_deg: float) -> void:
	var rest: Dictionary = _foot_rest[side]
	_ik(_b(side + "UpLeg"), _b(side + "Leg"), _b(side + "Foot"), (rest["pos"] as Vector3) + offset, FWD)
	_set_gq(_b(side + "Foot"), Quaternion(UP, deg_to_rad(yaw_deg)) * (rest["rot"] as Quaternion))


func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## ---------------------------------------------------------------- sources --

## Pose the skeleton from a raw clip. The hips keep the clip's height and
## its side-to-side sway; the travel stays out.
func _src(clip: String, t: float, sway_center: Vector3 = Vector3.INF) -> void:
	var anim: Animation = _source[clip]
	t = clampf(t, 0.0, anim.length)
	var tracks: Dictionary = _rot_track[clip]
	for bone in _skel.get_bone_count():
		var track := int(tracks.get(bone, -1))
		_skel.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(track, t) if track >= 0 else _rest_rot[bone])
	for bone in _fingers:
		_skel.set_bone_pose_rotation(bone, _rest_rot[bone])
	var hips := _rest_hips
	var pos_track := int(_pos_track[clip])
	if pos_track >= 0:
		var raw := anim.position_track_interpolate(pos_track, t)
		hips.y = raw.y
		if sway_center != Vector3.INF:
			hips.z = _rest_hips.z + (raw.z - sway_center.z)
	_skel.set_bone_pose_position(_hips, hips)


func _raw_hips(clip: String, t: float) -> Vector3:
	var anim: Animation = _source[clip]
	var pos_track := int(_pos_track[clip])
	return anim.position_track_interpolate(pos_track, clampf(t, 0.0, anim.length)) if pos_track >= 0 else _rest_hips


## Piecewise time map: [[out, src], ...] sorted by out.
func _warp(keys: Array, t: float) -> float:
	for i in range(1, keys.size()):
		if t <= float(keys[i][0]) or i == keys.size() - 1:
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var w := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
			return lerpf(float(a[1]), float(b[1]), w)
	return float(keys[0][1])


## ------------------------------------------------------------------- idle --

## The hero stance. `breath` and `sway` run from -1 to 1.
func _stance(breath: float, sway: float) -> void:
	_put(_rest_pose)
	var out_side := RIGHT if _sword_side == "Right" else -RIGHT
	# A fighter's feet: the off foot a little ahead, the sword foot back
	# and turned out, knees soft.
	_skel.set_bone_pose_position(_hips, _rest_hips + Vector3(0.004, -0.012 - 0.0015 * breath, 0.0) + out_side * (0.004 * sway))
	_turn(_hips, UP, deg_to_rad(-5.0) * out_side.z)
	_plant(_off_side, FWD * 0.028 - out_side * 0.004, 4.0 * out_side.z)
	_plant(_sword_side, FWD * -0.022 + out_side * 0.008, -16.0 * out_side.z)
	# Breathing: the chest lifts and tips back a touch, the head stays level.
	_turn(_b("Spine"), RIGHT, deg_to_rad(-1.5 + 0.3 * breath))
	_turn(_b("Spine1"), RIGHT, deg_to_rad(0.6 * breath))
	_turn(_b("Spine2"), RIGHT, deg_to_rad(0.9 * breath))
	_turn(_b("RightShoulder"), FWD, deg_to_rad(-1.2 * breath))
	_turn(_b("LeftShoulder"), FWD, deg_to_rad(1.2 * breath))
	_turn(_b("Neck"), RIGHT, deg_to_rad(-0.6 * breath))
	_turn(_b("Head"), RIGHT, deg_to_rad(-6.0 - 0.9 * breath))
	_turn(_b("Head"), UP, deg_to_rad(2.5 * sway + 4.0 * out_side.z))
	if not _shield.is_empty():
		# The shield arm stands in guard and rides the breath.
		_guard(1.0, Vector3(0.0, 0.003 * breath, 0.0))
	else:
		# The off hand hangs loose by the thigh.
		var off_wrist: Vector3 = _recipe["idle_off_wrist"]
		off_wrist += Vector3(0.0, 0.004 * breath, 0.0) - out_side * (0.002 * sway)
		_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), off_wrist, -FWD - out_side * 0.4)
	# The sword hand holds the blade forward and down, tip just off the
	# ground. Find the elevation that puts the tip at the wanted height.
	var wrist: Vector3 = _recipe["idle_wrist"]
	wrist += Vector3(0.0, 0.003 * breath, 0.0)
	if _recipe.has("idle_elevation_deg"):
		_aim_idle_sword(wrist, float(_recipe["idle_elevation_deg"]) + 0.8 * breath)
		return
	var low := -85.0
	var high := -10.0
	for _i in 18:
		var mid := (low + high) * 0.5
		_aim_idle_sword(wrist, mid)
		if _sword_tip().y > float(_recipe["idle_tip_height"]):
			high = mid
		else:
			low = mid
	_aim_idle_sword(wrist, (low + high) * 0.5)


func _aim_idle_sword(wrist: Vector3, elevation_deg: float) -> void:
	var axis := _direction(elevation_deg, float(_recipe["idle_heading_deg"]))
	_hold_wrist(_sword_side, wrist, axis, -UP, -FWD + (RIGHT if _sword_side == "Right" else -RIGHT) * 0.5)


func _make_idle() -> Dictionary:
	var length := 8.0
	var fps := 15.0
	var frames := []
	var count := int(length * fps)
	for i in count + 1:
		var phase := float(i % count) / float(count)
		_stance(sin(phase * TAU * 2.0), sin(phase * TAU))
		frames.append(_grab())
	_stance(0.0, 0.0)
	_idle_pose = _grab()
	if not _shield.is_empty():
		print("polish_clips: guard twists the forearm %.0f degrees at the elbow in the stance" % _forearm_twist(str(_shield["side"])))
	return {"length": length, "loop": true, "frames": frames}


## ------------------------------------------------------------ walk and run --

func _make_move(clip: String) -> Dictionary:
	var anim: Animation = _source[clip]
	var length := anim.length
	var fps := 30.0
	var count := int(round(length * fps))
	# Middle of the hips' side sway and of the sword wrist's swing.
	var center := Vector3.ZERO
	for i in count:
		center += _raw_hips(clip, length * float(i) / float(count)) / float(count)
	var wrist_mean := Vector3.ZERO
	for i in count:
		_src(clip, length * float(i) / float(count), center)
		wrist_mean += _gp(_b(_sword_side + "Hand")) / float(count)
	var frames := []
	var fade := 0.18
	for i in count + 1:
		var t := length * float(i % count) / float(count)
		_src(clip, t, center)
		# Close the loop: the last stretch eases into the first frame.
		if t > length - fade:
			var here := _grab()
			_src(clip, 0.0, center)
			var first := _grab()
			_put(here)
			_toward(first, _smooth((t - (length - fade)) / fade))
		if clip == "run":
			_ease_hips(float(_recipe["run_hips"]))
			_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["run_lean"]))
		_carry_sword(wrist_mean)
		_guard()
		frames.append(_grab())
	return {"length": length, "loop": true, "frames": frames}


## The sword arm while moving: the wrist follows a share of the vendor's arm
## swing around a carry point, and the blade keeps one direction.
func _carry_sword(wrist_mean: Vector3, follow_scale: float = 1.0) -> void:
	var out_side := RIGHT if _sword_side == "Right" else -RIGHT
	var swing := _gp(_b(_sword_side + "Hand")) - wrist_mean
	var follow := float(_recipe["move_follow"]) * follow_scale
	var wrist: Vector3 = _recipe["move_wrist"]
	wrist += swing * follow
	wrist.y += _skel.get_bone_pose_position(_hips).y - _rest_hips.y
	wrist.z += _skel.get_bone_pose_position(_hips).z - _rest_hips.z
	# The blade nods a little with the arm.
	var elevation := float(_recipe["move_elevation_deg"]) + clampf(swing.x * 60.0, -8.0, 8.0) * follow_scale
	var axis := _direction(elevation, float(_recipe["move_heading_deg"]))
	_hold_wrist(_sword_side, wrist, axis, -UP, -FWD + out_side * 0.6)


## ----------------------------------------------------------------- strike --

func _make_strike() -> Dictionary:
	var fps := 30.0
	var count := int(round(STRIKE_SPAN * fps))
	var keys: Array = _recipe["strike_keys"]
	var blow: Array = _recipe["strike_blow"]
	var back := float(_recipe["strike_return"])
	var hand := _b(_sword_side + "Hand")
	_put(_idle_pose)
	var idle_wrist := _gp(hand)
	var idle_sword := _sword_now().basis.orthonormalized()
	var idle_pole := _elbow_pole(_sword_side)
	var frames := []
	for i in count + 1:
		var t := STRIKE_SPAN * float(i) / float(count)
		_src("strike", _warp(keys, t))
		_ease_hips(float(_recipe["strike_hips"]))
		_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["strike_spine"]))
		_ease_from_rest(["Neck", "Head"], float(_recipe["strike_head"]))
		# The blow: drop the hands and tip the blade down past level.
		var land := _smooth((t - float(blow[0])) / (float(blow[1]) - float(blow[0])))
		if land > 0.0:
			var now := _sword_now().basis.orthonormalized()
			var tip := Quaternion(RIGHT, -deg_to_rad(float(_recipe["strike_blow_tip_deg"])) * land)
			_hold_wrist(_sword_side, _gp(hand) + (_recipe["strike_blow_drop"] as Vector3) * land, tip * now.y, tip * now.x, _elbow_pole(_sword_side))
		var swing_wrist := _gp(hand)
		var swing_sword := _sword_now().basis.orthonormalized()
		var swing_pole := _elbow_pole(_sword_side)
		if bool(_recipe["two_handed"]):
			_second_hand(1.0)
		# The shield opens for the cut and closes again with the return.
		var open := _smooth(t / 0.25) * (1.0 - _smooth((t - back) / (STRIKE_SPAN - back)))
		_guard(1.0, (_recipe.get("strike_guard_shift", Vector3.ZERO) as Vector3) * open)
		# Out of the stance at the start.
		_toward(_idle_pose, 1.0 - _smooth(t / 0.12))
		# Back into it at the end. The body melts joint by joint; the
		# sword goes back along one clean arc, so the blade never flips
		# through the wrist on the way.
		var home := _smooth((t - back) / (STRIKE_SPAN - back))
		if home > 0.0:
			_toward(_idle_pose, home)
			var q := swing_sword.get_rotation_quaternion().slerp(idle_sword.get_rotation_quaternion(), home)
			_hold_wrist(_sword_side, swing_wrist.lerp(idle_wrist, home), q * UP, q * FWD, swing_pole.lerp(idle_pole, home))
			if bool(_recipe["two_handed"]):
				_second_hand(1.0 - _smooth((t - back) / 0.2))
			_guard(1.0, (_recipe.get("strike_guard_shift", Vector3.ZERO) as Vector3) * open)
		frames.append(_grab())
	return {"length": STRIKE_SPAN, "loop": false, "frames": frames}


## -------------------------------------------------------------------- hit --

func _make_hit() -> Dictionary:
	var anim: Animation = _source["hit"]
	var fps := 30.0
	var count := int(round(HIT_SPAN * fps))
	var frames := []
	_put(_idle_pose)
	var idle_wrist := _gp(_b(_sword_side + "Hand"))
	var idle_sword := _sword_now()
	for i in count + 1:
		var t := HIT_SPAN * float(i) / float(count)
		_src("hit", minf(anim.length, t / HIT_SPAN * minf(anim.length, 1.0)))
		# The flinch stays in the body. The arms keep low: the off arm
		# only goes part of the way up, the sword arm holds the blade.
		_toward(_idle_pose, 0.55, _chain(_off_side, "arm"))
		var shock := sin(clampf(t / HIT_SPAN, 0.0, 1.0) * PI)
		# A shield comes up and in to take the blow.
		_guard(1.0, Vector3(-0.01, 0.03, -0.01) * shock)
		var wrist := idle_wrist + Vector3(-0.02, 0.035, 0.0) * shock
		wrist.y += _skel.get_bone_pose_position(_hips).y - (_idle_pose["hips"] as Vector3).y
		var axis := idle_sword.basis.y.normalized().rotated(RIGHT, deg_to_rad(10.0) * shock)
		_hold_wrist(_sword_side, wrist, axis, -UP, -FWD + (RIGHT if _sword_side == "Right" else -RIGHT) * 0.5)
		var blend := maxf(1.0 - _smooth(t / 0.06), _smooth((t - 0.33) / (HIT_SPAN - 0.33)))
		_toward(_idle_pose, blend)
		frames.append(_grab())
	return {"length": HIT_SPAN, "loop": false, "frames": frames}


## ------------------------------------------------------------------ death --

func _make_death() -> Dictionary:
	var anim: Animation = _source["death"]
	var fps := 30.0
	var count := int(round(anim.length * fps))
	var frames := []
	for i in count + 1:
		var t := anim.length * float(i) / float(count)
		_src("death", t)
		_toward(_idle_pose, 1.0 - _smooth(t / 0.2))
		_guard(1.0 - _smooth(t / 0.45))
		_keep_sword_above_ground()
		frames.append(_grab())
	return {"length": anim.length, "loop": false, "frames": frames}


## A dropped arm must not push the blade through the floor: tip the fist
## until the whole blade lies on or above the ground.
func _keep_sword_above_ground() -> void:
	var hand := _b(_sword_side + "Hand")
	for _i in 6:
		var sword := _sword_now()
		var tip := _sword_tip()
		var floor_y := 0.012
		if tip.y >= floor_y:
			return
		var grip := sword.origin
		var flat := Vector3(tip.x - grip.x, 0.0, tip.z - grip.z)
		if flat.length() < 0.0001:
			flat = FWD
		var reach := grip.distance_to(tip)
		var rise := clampf((floor_y - grip.y) / reach, -1.0, 1.0)
		var want := flat.normalized() * sqrt(1.0 - rise * rise) + UP * rise
		_swing(hand, tip - grip, want)


## ------------------------------------------------------------------- jump --

func _make_jump() -> Dictionary:
	var anim: Animation = _source["jump"]
	# The air time of the raw clip: from the hips leaving their standing
	# height on the way up to coming back to it.
	var step := 1.0 / 120.0
	var top_t := 0.0
	var top := -INF
	var t := 0.0
	while t <= anim.length:
		var y := _raw_hips("jump", t).y
		if y > top:
			top = y
			top_t = t
		t += step
	var takeoff := top_t
	while takeoff > 0.0 and _raw_hips("jump", takeoff).y > _rest_hips.y:
		takeoff -= step
	var landing := top_t
	while landing < anim.length and _raw_hips("jump", landing).y > _rest_hips.y:
		landing += step
	var fps := 30.0
	var count := int(round(JUMP_SPAN * fps))
	var frames := []
	_put(_idle_pose)
	var idle_wrist := _gp(_b(_sword_side + "Hand"))
	var idle_off_wrist := _gp(_b(_off_side + "Hand"))
	var idle_sword := _sword_now()
	for i in count + 1:
		var out_t := JUMP_SPAN * float(i) / float(count)
		var phase := out_t / JUMP_SPAN
		_src("jump", lerpf(takeoff - 0.04, landing + 0.03, phase))
		# The capsule owns the height: the hips never rise above standing.
		var hips := _skel.get_bone_pose_position(_hips)
		hips.y = minf(hips.y, _rest_hips.y)
		_skel.set_bone_pose_position(_hips, hips)
		_ease_from_rest(["Spine", "Spine1", "Spine2"], 0.7)
		var lift := pow(sin(phase * PI), 0.7)
		var out_side := RIGHT if _sword_side == "Right" else -RIGHT
		# Knees up: a jump reads from behind only when the legs tuck.
		var lead := _gp(_b(_off_side + "Foot")) + (_recipe["jump_lead_foot"] as Vector3) * lift
		var trail := _gp(_b(_sword_side + "Foot")) + (_recipe["jump_trail_foot"] as Vector3) * lift
		_ik(_b(_off_side + "UpLeg"), _b(_off_side + "Leg"), _b(_off_side + "Foot"), lead, FWD)
		_ik(_b(_sword_side + "UpLeg"), _b(_sword_side + "Leg"), _b(_sword_side + "Foot"), trail, FWD)
		# The sword swings up in the air and comes back for the landing.
		var wrist := idle_wrist + (_recipe["jump_sword_lift"] as Vector3) * Vector3(1.0, 1.0, out_side.z) * lift
		var axis := idle_sword.basis.y.normalized().slerp(_direction(float(_recipe["jump_sword_elevation_deg"]), float(_recipe["jump_sword_heading_deg"])), lift)
		_hold_wrist(_sword_side, wrist, axis, -UP, -FWD + out_side * 0.5)
		# The off arm swings wide for balance.
		if not _shield.is_empty():
			# The shield lifts and swings out a little.
			_guard(1.0, (_recipe["jump_guard_shift"] as Vector3) * lift)
		else:
			var wide: Vector3 = _recipe["jump_off_wrist"]
			var off_wrist := idle_off_wrist.lerp(Vector3(wide.x, wide.y, -out_side.z * wide.z), lift)
			_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), off_wrist, -FWD - out_side * 0.4)
		var blend := maxf(1.0 - _smooth(out_t / 0.08), _smooth((out_t - (JUMP_SPAN - 0.1)) / 0.1) * 0.6)
		_toward(_idle_pose, blend)
		frames.append(_grab())
	print("polish_clips: jump air window %.2f..%.2f s of the raw clip" % [takeoff, landing])
	return {"length": JUMP_SPAN, "loop": false, "frames": frames}
