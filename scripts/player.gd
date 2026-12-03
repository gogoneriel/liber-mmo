extends CharacterBody3D
## One player pawn. The server moves every pawn (authoritative) and syncs
## positions at 20 Hz; clients interpolate their remote view of each pawn.
## The owning client only sends its movement intent.

const SPEED := 8.0
const SYNC_INTERVAL := 1.0 / 20.0
const ARENA_HALF := 47.0
const CAM_SENS := 0.003
const CAM_PITCH_MIN := -1.05
const CAM_PITCH_MAX := 0.45
const CAM_PITCH := -0.35
const CAM_DIST_MIN := 4.0
const CAM_DIST_MAX := 14.0
const CAM_DIST := 9.0
const KNIGHT_SCENE := preload("res://assets/characters/kaykit/Knight.glb")
const HIDDEN_GEAR := [
	"1H_Sword_Offhand", "2H_Sword", "Rectangle_Shield", "Round_Shield", "Spike_Shield",
]


var owner_id := 1
var info: Dictionary = {}
var intent := Vector2.ZERO
var sync_accum := 0.0
var remote_target := Vector3.ZERO
var remote_has_target := false
var anim: AnimationPlayer
var last_anim_pos := Vector3.ZERO
var arm: SpringArm3D
var _cam_yaw := 0.0
var _cam_pitch := CAM_PITCH


func _ready() -> void:
	add_to_group("players")
	owner_id = str(name).to_int()
	if Game.preview:
		info = {"name": Game.my_name, "faction": Game.my_faction}
	else:
		info = Game.players.get(owner_id, {"name": "Player%d" % owner_id, "faction": "aethor"})
	var faction: String = info.get("faction", "aethor")
	var color: Color = Game.nation_color(faction)
	_build_knight(color)

	var tag := Label3D.new()
	tag.text = str(info.get("name", "Player"))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = color
	tag.font_size = 64
	tag.pixel_size = 0.01
	tag.position = Vector3(0, 1.5, 0)
	tag.outline_size = 12
	add_child(tag)

	# Orbit camera: the solo preview, and the local player on a client.
	# Yaw and pitch stay on this client. The arm does not inherit the body's facing.
	var local_view := Game.preview or (not multiplayer.is_server() and owner_id == multiplayer.get_unique_id())
	if local_view:
		arm = SpringArm3D.new()
		arm.spring_length = CAM_DIST
		arm.position = Vector3(0, 1.2, 0)
		arm.margin = 0.25
		add_child(arm)
		arm.add_excluded_object(get_rid())
		var cam := Camera3D.new()
		arm.add_child(cam)
		cam.current = true
		_apply_camera_rig()
	last_anim_pos = global_position


func _build_knight(color: Color) -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	add_child(shape)

	var knight := KNIGHT_SCENE.instantiate()
	knight.name = "Knight"
	# The rig origin sits near the waist of this body. Drop it to the feet.
	# The mesh faces +Z; Godot's forward is -Z, so turn the model around.
	knight.position.y = -0.9
	knight.rotation.y = PI
	add_child(knight)
	var shield: MeshInstance3D = null
	for mesh_node in knight.find_children("*", "MeshInstance3D", true, false):
		if mesh_node.name in HIDDEN_GEAR:
			mesh_node.visible = false
		elif mesh_node.name == "Badge_Shield":
			shield = mesh_node
	if shield != null and shield.mesh != null:
		var source: Material = shield.get_active_material(0)
		if source is StandardMaterial3D:
			var tint := source.duplicate() as StandardMaterial3D
			tint.albedo_color = color
			shield.set_surface_override_material(0, tint)
	anim = knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		for clip in ["Idle", "Walking_A"]:
			var animation := anim.get_animation(clip)
			if animation:
				animation.loop_mode = Animation.LOOP_LINEAR
		anim.play("Idle")


func _physics_process(delta: float) -> void:
	if Game.preview:
		_apply_motion(camera_intent())
	elif multiplayer.is_server():
		_server_step(delta)
	elif remote_has_target:
		position = position.lerp(remote_target, minf(1.0, delta * 12.0))
	_apply_camera_rig()
	_update_anim()


func _read_keys() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	return dir.limit_length(1.0)


## Keys turned by the camera yaw. At yaw 0, W is still world -Z.
func camera_intent() -> Vector2:
	var keys := _read_keys()
	var world := Vector3(keys.x, 0.0, keys.y).rotated(Vector3.UP, _cam_yaw)
	return Vector2(world.x, world.z)


func _apply_motion(dir2: Vector2) -> void:
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	velocity = dir * SPEED
	if dir.length() > 0.01:
		# Face Godot's -Z along the movement. The capsule used the opposite yaw.
		rotation.y = atan2(-dir.x, -dir.z)
	move_and_slide()
	position.x = clampf(position.x, -ARENA_HALF, ARENA_HALF)
	position.z = clampf(position.z, -ARENA_HALF, ARENA_HALF)


func _server_step(delta: float) -> void:
	_apply_motion(intent)
	sync_accum += delta
	if sync_accum >= SYNC_INTERVAL:
		sync_accum = 0.0
		sync_state.rpc(position, rotation.y)


func _update_anim() -> void:
	if anim == null:
		return
	var moving := global_position.distance_to(last_anim_pos) > 0.02
	last_anim_pos = global_position
	var clip := "Walking_A" if moving else "Idle"
	if anim.current_animation != clip:
		anim.play(clip)


func _unhandled_input(event: InputEvent) -> void:
	if arm == null:
		return
	if _chat_focused():
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if button.pressed else Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			arm.spring_length = clampf(arm.spring_length - 0.8, CAM_DIST_MIN, CAM_DIST_MAX)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			arm.spring_length = clampf(arm.spring_length + 0.8, CAM_DIST_MIN, CAM_DIST_MAX)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var motion := event as InputEventMouseMotion
		_cam_yaw -= motion.relative.x * CAM_SENS
		_cam_pitch = clampf(_cam_pitch + motion.relative.y * CAM_SENS, CAM_PITCH_MIN, CAM_PITCH_MAX)
		_apply_camera_rig()


func _chat_focused() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit


## World yaw and pitch, subtracted from the body's own yaw so the view stays put.
func _apply_camera_rig() -> void:
	if arm == null:
		return
	arm.rotation = Vector3(_cam_pitch, _cam_yaw - rotation.y, 0.0)


## Owning client -> server: this frame's movement intent (camera-relative x/z).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func server_move(dir: Vector2) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_id:
		intent = dir


## Server -> everyone: authoritative position at 20 Hz.
@rpc("authority", "call_remote", "unreliable_ordered")
func sync_state(pos: Vector3, yaw: float) -> void:
	remote_target = pos
	remote_has_target = true
	rotation.y = yaw
