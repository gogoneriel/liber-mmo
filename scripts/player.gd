extends CharacterBody3D
## One player pawn. The server moves every pawn (authoritative) and syncs
## positions at 20 Hz; clients interpolate their remote view of each pawn.
## The owning client only sends its movement intent.

const SPEED := 8.0
const SYNC_INTERVAL := 1.0 / 20.0
const ARENA_HALF := 47.0

const FACTION_COLORS := {
	"aethor": Color(0.25, 0.5, 1.0),
	"drakhar": Color(0.9, 0.25, 0.2),
}

var owner_id := 1
var info: Dictionary = {}
var intent := Vector2.ZERO
var sync_accum := 0.0
var remote_target := Vector3.ZERO
var remote_has_target := false


func _ready() -> void:
	add_to_group("players")
	owner_id = str(name).to_int()
	info = Game.players.get(owner_id, {"name": "Player%d" % owner_id, "faction": "aethor"})
	var faction: String = info.get("faction", "aethor")
	var color: Color = FACTION_COLORS.get(faction, FACTION_COLORS["aethor"])

	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	add_child(shape)

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.height = 1.8
	capsule.radius = 0.4
	body.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.25
	body.material_override = mat
	add_child(body)

	var tag := Label3D.new()
	tag.text = str(info.get("name", "Player"))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = color
	tag.font_size = 64
	tag.pixel_size = 0.01
	tag.position = Vector3(0, 1.5, 0)
	tag.outline_size = 12
	add_child(tag)

	# Third-person camera: only the local player on a client gets one.
	if not multiplayer.is_server() and owner_id == multiplayer.get_unique_id():
		var arm := SpringArm3D.new()
		arm.spring_length = 6.0
		arm.position = Vector3(0, 1.6, 0)
		add_child(arm)
		var cam := Camera3D.new()
		arm.add_child(cam)
		cam.current = true


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_step(delta)
	elif remote_has_target:
		position = position.lerp(remote_target, minf(1.0, delta * 12.0))


func _server_step(delta: float) -> void:
	var dir := Vector3(intent.x, 0.0, intent.y)
	velocity = dir * SPEED
	if dir.length() > 0.01:
		rotation.y = atan2(dir.x, dir.z)
	move_and_slide()
	position.x = clampf(position.x, -ARENA_HALF, ARENA_HALF)
	position.z = clampf(position.z, -ARENA_HALF, ARENA_HALF)
	sync_accum += delta
	if sync_accum >= SYNC_INTERVAL:
		sync_accum = 0.0
		sync_state.rpc(position, rotation.y)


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
