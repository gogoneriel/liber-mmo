extends CharacterBody3D
## One player pawn. The server owns every vitals, swing, cast, status, death
## and respawn in the `state` dictionary (the SkillEngine mutates it by
## reference). Clients render what the syncs say and send only movement
## intent, attack/cast edges, the pawn under the crosshair and the camera
## yaw the shot flies along. Movement records yaw as atan2(dir.x, dir.z)
## so the CombatRules facing vector (sin, cos) is the pawn's visual front.

const SPEED := 8.0
## Shift runs at this multiplier, free of cost (battle-feel addendum).
const SPRINT_MULT := 1.5
const SYNC_INTERVAL := 1.0 / 20.0
const ARENA_HALF := 47.0
const CAM_SENS := 0.003
const CAM_PITCH_MIN := -1.05
const CAM_PITCH_MAX := 0.45
const CAM_PITCH := -0.35
const CAM_DIST_MIN := 4.0
const CAM_DIST_MAX := 14.0
const CAM_DIST := 9.0
## Body table: mesh id -> scene path, child Y offset at the rest origin,
## base scale and visual height. Scenes load lazily in _build_body: the six
## class meshes together are tens of megabytes, and preloading all of them
## made every game process (server and every client) boot slow enough to
## fall over on a cold runner — each pawn now loads only its own mesh. The
## Tripo exports pivot at the feet and stand
## exactly 1 unit tall, so a bigger scale plants the feet on world ground
## and only grows upward (offset -0.9 from the resting origin); the knight's
## origin sits 0.3 above its feet at native size. "height" is the cosmetic
## body height the overhead tags ride on — the gameplay capsule stays 1.8 m
## for every class. All six classes have own meshes; the knight stays as a
## defensive fallback for an unknown mesh id.
const MESH_BODIES := {
	"kaykit_knight": {"scene": "res://assets/characters/kaykit/Knight.glb", "y": -0.3, "scale": Vector3.ONE, "height": 1.8},
	# yaw: the Tripo rigs face +X. The pawn's visual front is +Z (same as the
	# knight, and the direction atan2(dir.x, dir.z) treats as forward), so
	# the mesh turns -90°. The capsule's rotation.y is not touched.
	"tripo_paladin": {"scene": "res://assets/characters/paladin/Paladin.glb", "clips": "res://assets/characters/paladin/Paladin_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_warrior": {"scene": "res://assets/characters/warrior/Warrior.glb", "clips": "res://assets/characters/warrior/Warrior_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_assassin": {"scene": "res://assets/characters/assassin/Assassin.glb", "clips": "res://assets/characters/assassin/Assassin_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_archer": {"scene": "res://assets/characters/archer/Archer.glb", "clips": "res://assets/characters/archer/Archer_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_white_mage": {"scene": "res://assets/characters/white_mage/WhiteMage.glb", "clips": "res://assets/characters/white_mage/WhiteMage_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_black_mage": {"scene": "res://assets/characters/black_mage/BlackMage.glb", "clips": "res://assets/characters/black_mage/BlackMage_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
}
const PLINTH_RADIUS := 3.0
const TARGET_RANGE := 30.0
## The camera looks at the body, so a reticle at screen center sits on the
## pawn. This point is higher, in the space in front of the character.
const AIM_SCREEN_Y := 0.34
## How far off the plus an enemy can sit and still be the one under it.
const AIM_CONE := 0.22
## Overhead tag heights ride on the body's visual height (MESH_BODIES):
## a 2.2 m paladin head carries its nameplate at height + 0.45. The deltas
## keep today's 1.8 m knight layout unchanged.
const NAME_TAG_DY := 0.45
const CLASS_TAG_DY := -0.12
const OVERHEAD_BAR_DY := 1.05
const STATUS_TAG_DY := 1.32
const MARKER_DY := 1.70
const HIT_PAUSE_TIME := 0.07
const RECOIL_DIST := 0.36
const RECOIL_RECOVER := 7.5
## Seconds one clip takes to melt into the next, so a strike out of a run
## or a landing into a walk never snaps from pose to pose.
const CLIP_BLEND := 0.1
## Where an air jump winds the jump clip back to, as a share of its length:
## past the takeoff crouch, with the legs already tucking.
const AIR_JUMP_REWIND := 0.22
## Knight fallback gear (no class uses it today: all six have own meshes,
## all fused bodies with weapons included). Kept only for the defensive
## knight fallback path in _apply_gear.
const CLASS_GEAR := {
	"black_mage": {
		"show": ["1H_Sword"],
		"hide": ["2H_Sword", "1H_Sword_Offhand", "Badge_Shield", "Rectangle_Shield", "Round_Shield", "Spike_Shield"],
	},
}

var owner_id := 1
var info: Dictionary = {}
## Set before add_child for server-spawned NPCs: wins over the roster.
var custom_info: Dictionary = {}
var is_mob := false
var spawn_override := Vector3.ZERO
var has_spawn_override := false
var intent := Vector2.ZERO
## Shift held on the owning client, sent beside the intent.
var sprint_intent := false
## Sprint flag of the latest position sync (client-side mirror).
var _remote_sprint := false
## Skill slot held for aiming (keys 2..6), 0 when none.
var held_slot := 0
var sync_accum := 0.0
var remote_target := Vector3.ZERO
var remote_has_target := false
var anim: AnimationPlayer
var last_anim_pos := Vector3.ZERO
var arm: SpringArm3D
var _cam_yaw := 0.0
var _cam_pitch := CAM_PITCH

## The authoritative engine state (server mutates, clients mirror syncs).
var state := {}
var rng := RandomNumberGenerator.new()
var died_at := -1.0
var queued_swing := false
## Enemy under the crosshair when the swing was requested, or 0.
var queued_swing_target := 0
var queued_cast_slot := -1
var queued_cast_target := 0
## Horizontal aim, the same yaw W uses. sin/cos of it is the shot direction.
var queued_cast_yaw := PI
var queued_jump := false
var air_jumps_used := 0
## Server only: a jump is in the air, so its landing still has to be told
## to the clients.
var _jump_landing_due := false
var accepted_swings := 0

## The pawn under the crosshair this frame (only the owning client uses it).
var target_id := 0
var _target_marker: Label3D
var _aim_indicator: AimIndicator
## Change-detection mirrors (server: last sent; client: last received).
var _flag_mirror := {"stun": false, "root": false, "polymorph": false, "stealth": false}
var _status_mirror: Dictionary = {}
var _vitals_mirror := {"hp": -1, "alive": true, "invuln": false}
var _last_mp_sent := -1
var _mob_ai: Dictionary = {}
var _telegraph: AimIndicator.Telegraph
var _telegraph_active := false
var _telegraph_yaw := 0.0

## Visuals.
var knight: Node3D
var name_tag: Label3D
var class_tag: Label3D
var status_tag: Label3D
var hp_bar_root: Node3D
var hp_bar_fill: MeshInstance3D
var hp_bar_bg: MeshInstance3D
var hp_bar_fill_mesh: QuadMesh
var flash_mesh: MeshInstance3D
var collision_shape: CollisionShape3D
var _base_colors: Array = []
var flash_left := 0.0
var _action_anim_left := 0.0
var _hit_pause_left := 0.0
var _recoil_offset := Vector3.ZERO
var _cam_shake_left := 0.0
var _cam_shake_amp := 0.0
var class_code := "paladin"
## The mesh identity this pawn's body was built from (ClassData.mesh).
var mesh_code := ""
## Clip names on the body's AnimationPlayer: resolved per mesh, because the
## knight names its clips "Idle"/"Walking_A" and the paladin "idle"/"walk".
var _anim_idle := ""
var _anim_walk := ""
var _anim_run := ""
var _anim_strike := ""
var _anim_hit := ""
var _anim_death := ""
var _anim_jump := ""
## Playback rate locked while a strike, hit, or death clip is on screen.
var _action_anim_speed := 1.0
## Base scale and resting Y offset of the body mesh, from MESH_BODIES.
var _body_scale := Vector3.ONE
var _body_y := -0.3
## Cosmetic body height the overhead tags ride on (MESH_BODIES.height).
var _body_height := 1.8

var alive: bool:
	get:
		return bool(state.get("alive", true))
	set(value):
		state["alive"] = value


func _ready() -> void:
	add_to_group("players")
	owner_id = 1 if str(name) == "preview" else str(name).to_int()
	if not custom_info.is_empty():
		info = custom_info
	elif Game.preview:
		info = {"name": Game.my_name, "faction": Game.my_faction, "class": Game.my_class}
	else:
		info = Game.players.get(owner_id,
			Game.npcs.get(owner_id, {"name": "Player%d" % owner_id, "faction": "aethor", "class": "paladin"}))
	if not Game.players_changed.is_connected(_refresh_info):
		Game.players_changed.connect(_refresh_info)
	class_code = SkillData.normalize_class(str(info.get("class", "paladin")))
	is_mob = is_mob or str(info.get("faction", "")) == MobData.FACTION
	mesh_code = ClassData.mesh(class_code)
	rng.seed = owner_id * 7919 + 13
	if is_mob:
		_mob_ai = MobAI.new_state(_respawn_position())

	state = {
		"id": owner_id,
		"hp": ClassData.max_hp(class_code),
		"mp": float(ClassData.max_mp(class_code)),
		"max_hp": ClassData.max_hp(class_code),
		"max_mp": ClassData.max_mp(class_code),
		"alive": true,
		"invuln_until": -1.0,
		"statuses": {},
		"next_cast": {},
	}

	_build_body()
	_build_tags()
	_build_overhead_bar()
	_build_flash()

	# Orbit camera: the solo preview player, and the local player on a client.
	# Dummies never qualify: in preview Game.preview is true for every pawn,
	# and each pawn that passes here builds a camera and fights for
	# cam.current — the last dummy to spawn used to steal the view.
	var local_view := (Game.preview and not is_mob) \
			or (not Game.preview and not multiplayer.is_server() and owner_id == multiplayer.get_unique_id())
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
		_target_marker = Label3D.new()
		_target_marker.text = "▼"
		_target_marker.font_size = 48
		_target_marker.pixel_size = 0.008
		_target_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_target_marker.modulate = Color(1.0, 0.85, 0.3)
		add_child(_target_marker)
		_target_marker.visible = false
		_aim_indicator = AimIndicator.new()
		_aim_indicator.setup(self)
		add_child(_aim_indicator)
	last_anim_pos = global_position
	_apply_visual_state()


## The roster can arrive after this pawn spawned on a client. Class is locked
## per connection; a late class notice only rebuilds the placeholder gear.
## NPC identities (custom_info or the npc registry) never change.
func _refresh_info() -> void:
	if Game.preview or not custom_info.is_empty():
		return
	var fresh: Variant = Game.players.get(owner_id, Game.npcs.get(owner_id, {}))
	if not (fresh is Dictionary) or (fresh as Dictionary).is_empty():
		return
	info = fresh
	var new_class := SkillData.normalize_class(str((fresh as Dictionary).get("class", "paladin")))
	if new_class != class_code:
		class_code = new_class
		_apply_gear()
		if class_tag != null:
			class_tag.text = SkillData.display_name(class_code)
	_apply_visual_state()


func _exit_tree() -> void:
	if Game.players_changed.is_connected(_refresh_info):
		Game.players_changed.disconnect(_refresh_info)


## ---------------------------------------------------------------- building --

func _build_body() -> void:
	collision_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	collision_shape.shape = capsule
	add_child(collision_shape)

	var body: Dictionary = MESH_BODIES.get(mesh_code, MESH_BODIES["kaykit_knight"])
	# Lazy load: each pawn pays for its own mesh, not all six (see MESH_BODIES).
	var body_scene: PackedScene = load(str(body["scene"]))
	if body_scene == null:
		push_error("missing body scene %s" % str(body["scene"]))
		return
	knight = body_scene.instantiate()
	knight.name = "Knight"
	# With gravity the capsule rests on the floor at y 0.9 (half its 1.8 m
	# height), so the rig origin sits at world 0.6 at rest, same as before:
	# the child offset is -0.3 relative to the resting origin. The Tripo
	# exports pivot at the feet and stand exactly 1 unit tall, so they
	# scale to the capsule height and plant their feet on world ground:
	# child offset -0.9 from the resting origin (MESH_BODIES carries the
	# per-mesh offset and base scale).
	_body_y = float(body["y"])
	_body_height = float(body.get("height", 1.8))
	_body_scale = body["scale"] as Vector3
	knight.position.y = _body_y
	knight.rotation.y = float(body.get("yaw", 0.0))
	knight.scale = _body_scale
	add_child(knight)
	# A body made empty-handed gets its sword or shield hung on the hand
	# bone here, before _apply_gear caches the materials: the weapon then
	# fades and flashes with the body.
	ClassGear.attach(knight, mesh_code)
	_apply_gear()
	anim = knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		# Godot 4.3 loads a mesh imported by 4.6 with an empty animation
		# list, so the body stands in the bind pose. The sidecar library
		# carries idle, walk, run, strike, hit, and death, and jump for
		# the bodies that have one.
		_attach_clips(str(body.get("clips", "")))
		_resolve_clips()
		for clip in [_anim_idle, _anim_walk, _anim_run]:
			if clip.is_empty():
				continue
			var animation := anim.get_animation(clip)
			if animation:
				animation.loop_mode = Animation.LOOP_LINEAR
		for clip in [_anim_strike, _anim_hit, _anim_death, _anim_jump]:
			if clip.is_empty():
				continue
			var action := anim.get_animation(clip)
			if action:
				action.loop_mode = Animation.LOOP_NONE
		if not _anim_idle.is_empty():
			anim.play(_anim_idle)


## Fill an AnimationPlayer whose import dropped every clip. A no-op when
## the imported scene already has idle and walk, which is the Godot 4.6
## path and a fresh 4.3 import.
func _attach_clips(sidecar: String) -> void:
	if anim == null or sidecar.is_empty() or not anim.get_animation_list().is_empty():
		return
	if not ResourceLoader.exists(sidecar):
		push_error("missing animation clips %s" % sidecar)
		return
	var loaded := load(sidecar) as AnimationLibrary
	if loaded == null:
		push_error("unreadable animation clips %s" % sidecar)
		return
	var lib := loaded.duplicate(true) as AnimationLibrary
	if lib == null:
		return
	var err := anim.add_animation_library("", lib)
	if err == OK:
		return
	var dest := anim.get_animation_library("")
	if dest == null:
		push_error("could not attach animation clips %s" % sidecar)
		return
	for clip_name in lib.get_animation_list():
		if not dest.has_animation(str(clip_name)):
			dest.add_animation(str(clip_name), lib.get_animation(str(clip_name)))


## Find the idle, walk and run clips whatever the mesh names them: the knight
## uses "Idle"/"Walking_A"/"Running_A", the paladin "idle"/"walk". First match
## wins; a mesh without an AnimationPlayer or clips simply stays static. A
## mesh without a jump clip never jumps visually and keeps its shipped clips
## untouched.
func _resolve_clips() -> void:
	_anim_idle = ""
	_anim_walk = ""
	_anim_run = ""
	_anim_strike = ""
	_anim_hit = ""
	_anim_death = ""
	_anim_jump = ""
	for clip_name in anim.get_animation_list():
		var lower := str(clip_name).to_lower()
		if _anim_idle.is_empty() and lower.contains("idle"):
			_anim_idle = str(clip_name)
		elif _anim_walk.is_empty() and (lower.contains("walking") or lower.contains("walk")):
			_anim_walk = str(clip_name)
		elif _anim_run.is_empty() and (lower.contains("running") or lower.contains("run")):
			_anim_run = str(clip_name)
		elif _anim_strike.is_empty() and lower.contains("strike"):
			_anim_strike = str(clip_name)
		elif _anim_hit.is_empty() and lower.contains("hit"):
			_anim_hit = str(clip_name)
		elif _anim_death.is_empty() and lower.contains("death"):
			_anim_death = str(clip_name)
		elif _anim_jump.is_empty() and lower.contains("jump"):
			_anim_jump = str(clip_name)


## Show the placeholder gear (knight fallback only) and tint its shield
## with the nation color, then cache one duplicated material per surface
## for the visual state passes. Most own-mesh bodies are fused: the weapon
## is part of the one skinned body, so there are no gear nodes to toggle.
## A body listed in scripts/class_gear.gd carries its weapon as a separate
## rigid model on the hand bone, hung in _build_body before this runs. No
## own mesh tints a shield yet: the nation color rides on the name tag.
func _apply_gear() -> void:
	var faction: String = str(info.get("faction", "aethor"))
	var color: Color = Game.nation_color(faction)
	if not MESH_BODIES.has(mesh_code) or mesh_code == "kaykit_knight":
		var gear: Dictionary = CLASS_GEAR.get(class_code, {"show": [], "hide": []})
		var shield: MeshInstance3D = null
		for mesh_node in knight.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := mesh_node as MeshInstance3D
			if str(mesh_instance.name) in gear["hide"]:
				mesh_instance.visible = false
			elif str(mesh_instance.name) in gear["show"]:
				mesh_instance.visible = true
			if str(mesh_instance.name) == "Badge_Shield":
				shield = mesh_instance
		if shield != null and shield.mesh != null:
			var source: Material = shield.get_active_material(0)
			if source is StandardMaterial3D:
				var tint := source.duplicate() as StandardMaterial3D
				tint.albedo_color = color
				shield.set_surface_override_material(0, tint)
	_base_colors.clear()
	for mesh_node in knight.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if not mesh_instance.visible or mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material: Material = mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D:
				var duplicate_mat := (material as StandardMaterial3D).duplicate() as StandardMaterial3D
				mesh_instance.set_surface_override_material(surface, duplicate_mat)
				_base_colors.append({"mat": duplicate_mat, "base": (material as StandardMaterial3D).albedo_color})

func _build_tags() -> void:
	var faction: String = str(info.get("faction", "aethor"))
	var color: Color = Game.nation_color(faction)
	name_tag = Label3D.new()
	name_tag.text = str(info.get("name", "Player"))
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.modulate = color
	name_tag.font_size = 64
	name_tag.pixel_size = 0.01
	name_tag.position = Vector3(0, _body_height + NAME_TAG_DY, 0)
	name_tag.outline_size = 12
	add_child(name_tag)

	class_tag = Label3D.new()
	class_tag.text = SkillData.display_name(class_code)
	class_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	class_tag.modulate = Color(1, 1, 1, 0.75)
	class_tag.font_size = 40
	class_tag.pixel_size = 0.01
	class_tag.position = Vector3(0, _body_height + CLASS_TAG_DY, 0)
	class_tag.outline_size = 10
	add_child(class_tag)

	status_tag = Label3D.new()
	status_tag.text = ""
	status_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_tag.modulate = Color(1.0, 0.92, 0.55)
	status_tag.font_size = 36
	status_tag.pixel_size = 0.0085
	status_tag.position = Vector3(0, _body_height + STATUS_TAG_DY, 0)
	status_tag.outline_size = 10
	status_tag.visible = false
	add_child(status_tag)


func _build_overhead_bar() -> void:
	hp_bar_root = Node3D.new()
	hp_bar_root.position = Vector3(0, _body_height + OVERHEAD_BAR_DY, 0)
	add_child(hp_bar_root)

	hp_bar_bg = MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(1.06, 0.18)
	hp_bar_bg.mesh = bg_mesh
	hp_bar_bg.material_override = _flat(Color(0.05, 0.05, 0.07, 0.92))
	hp_bar_root.add_child(hp_bar_bg)

	hp_bar_fill = MeshInstance3D.new()
	hp_bar_fill_mesh = QuadMesh.new()
	hp_bar_fill_mesh.size = Vector2(1.0, 0.11)
	hp_bar_fill.mesh = hp_bar_fill_mesh
	hp_bar_fill.material_override = _flat(Color(0.85, 0.15, 0.15))
	hp_bar_root.add_child(hp_bar_fill)
	_update_overhead_bar()


## Flat unshaded quad. The bar root faces the camera, so these meshes do not
## billboard on their own — a separate billboard was sliding the red fill
## out of the black track.
func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _build_flash() -> void:
	flash_mesh = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.45
	capsule.height = 1.9
	flash_mesh.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.0)
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mesh.material_override = mat
	flash_mesh.visible = false
	add_child(flash_mesh)


## Server: the first syncs a fresh spawn owes its clients.
func push_initial_syncs() -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	_flag_mirror = {"stun": false, "root": false, "polymorph": false, "stealth": false}
	_status_mirror = StatusEffects.visible_statuses(state["statuses"], Game.sim_clock)
	_vitals_mirror = {"hp": -1, "alive": true, "invuln": false}
	_last_mp_sent = -1
	_sync_vitals(Game.sim_clock)
	sync_status.rpc(_flag_mirror)
	sync_statuses.rpc(_status_mirror)
	sync_state.rpc(position, rotation.y, sprint_intent)


## Server: the same first syncs, aimed at one late-joining peer. A
## server-spawned NPC's remote copies build from the spawner before any
## identity or vitals packet lands, so their state mirrors start on the
## fallback class and stay stale until the first change would push. The
## register flow sends this per fresh peer.
func push_initial_syncs_to(peer_id: int) -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	_flag_mirror = {"stun": false, "root": false, "polymorph": false, "stealth": false}
	_status_mirror = StatusEffects.visible_statuses(state["statuses"], Game.sim_clock)
	_vitals_mirror = {"hp": -1, "alive": true, "invuln": false}
	_last_mp_sent = -1
	_sync_vitals(Game.sim_clock)
	sync_status.rpc_id(peer_id, _flag_mirror)
	sync_statuses.rpc_id(peer_id, _status_mirror)
	sync_telegraph.rpc_id(peer_id, _telegraph_active, _telegraph_yaw)
	sync_state.rpc_id(peer_id, position, rotation.y, sprint_intent)


## ------------------------------------------------------------------- frame --

func _physics_process(delta: float) -> void:
	var capped := minf(delta, 0.1)
	if Game.preview:
		# Solo preview: this pawn is its own authority and runs the same
		# steps the server would, with the sync sends turned into no-ops.
		_local_step(capped)
	elif not multiplayer.is_server():
		if remote_has_target:
			position = position.lerp(remote_target, minf(1.0, delta * 12.0))
	_apply_camera_rig()
	_face_overhead_bar()
	_update_overhead_bar()
	_update_anim()
	_tick_visuals(delta)
	if _target_marker != null:
		_update_target_marker()
	if _aim_indicator != null and _aim_indicator.visible:
		if not alive or _chat_focused():
			held_slot = 0
			_aim_indicator.hide_all()
		else:
			_aim_indicator.update_frame()
	if _telegraph != null and _telegraph.visible:
		_telegraph.global_position = Vector3(position.x, AimIndicator.GROUND_Y, position.z)
		_telegraph.rotation = Vector3(0.0, _telegraph_yaw, 0.0)


## Preview parity: gravity, jump, motion and the full combat/status/respawn
## machinery, resolved locally. Every pawn runs this for itself — the local
## player and the dummies — so the solo bench behaves like a one-peer server.
func _local_step(capped: float) -> void:
	var now := Game.clock()
	if alive:
		velocity.y -= JumpRules.GRAVITY * capped
		if not is_mob and queued_jump:
			queued_jump = false
			var jump_grounded := is_on_floor()
			if JumpRules.can_jump(true, true, false, jump_grounded, air_jumps_used):
				velocity.y = JumpRules.JUMP_IMPULSE
				air_jumps_used = JumpRules.air_jumps_after(jump_grounded, air_jumps_used)
				_play_jump_anim(jump_grounded)
		if is_mob:
			_mob_ai_step(now, true)
		var factor := StatusEffects.speed_factor(state["statuses"], now)
		# Sprint rides on top of every status factor; dummies never sprint.
		var sprint_mult := SPRINT_MULT if (not is_mob and _read_sprint()) else 1.0
		_apply_motion(intent if is_mob else camera_intent(), maxf(factor, 0.0) * sprint_mult)
		if is_on_floor():
			air_jumps_used = 0
			_cut_jump_anim()
	_server_swing_step(now, true)
	_server_cast_step(now, true)
	_server_respawn_step(now)
	_server_status_step(capped, now)
	_apply_visual_state()
	_update_overhead_bar()


func _tick_visuals(delta: float) -> void:
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - delta)
		if flash_left <= 0.0:
			flash_mesh.visible = false
	if _hit_pause_left > 0.0:
		_hit_pause_left = maxf(0.0, _hit_pause_left - delta)
	elif _action_anim_left > 0.0:
		_action_anim_left = maxf(0.0, _action_anim_left - delta)
	if knight != null and _recoil_offset.length_squared() > 0.0001:
		_recoil_offset = _recoil_offset.move_toward(Vector3.ZERO, RECOIL_RECOVER * delta)
		knight.position = Vector3(_recoil_offset.x, _body_y, _recoil_offset.z)
	if arm != null:
		if _cam_shake_left > 0.0:
			_cam_shake_left = maxf(0.0, _cam_shake_left - delta)
			var decay := _cam_shake_left / 0.16
			arm.position = Vector3(
				randf_range(-_cam_shake_amp, _cam_shake_amp) * decay,
				1.2 + randf_range(-_cam_shake_amp, _cam_shake_amp) * decay,
				0.0)
		else:
			arm.position = Vector3(0.0, 1.2, 0.0)
	_refresh_status_tag()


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


## Shift is sprint. It costs nothing and stacks with haste and slow.
func _read_sprint() -> bool:
	return Input.is_key_pressed(KEY_SHIFT)


## The sprint edge that travels with the movement intent (20 Hz, like W).
func sprint_held() -> bool:
	return _read_sprint()


## What _update_anim plays: the local input in preview, the synced flag on a
## client, the accepted intent on the server.
func _sprinting_now() -> bool:
	if Game.preview:
		return not is_mob and _read_sprint()
	if multiplayer.is_server():
		return sprint_intent
	return _remote_sprint


## Keys turned by the camera yaw. At yaw 0, W is still world -Z.
func camera_intent() -> Vector2:
	var keys := _read_keys()
	var world := Vector3(keys.x, 0.0, keys.y).rotated(Vector3.UP, _cam_yaw)
	return Vector2(world.x, world.z)


func _apply_motion(dir2: Vector2, speed_mult: float) -> void:
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	# The vertical component is gravity-and-jump territory; keep it.
	velocity = Vector3(dir.x * SPEED * speed_mult, velocity.y, dir.z * SPEED * speed_mult)
	if dir.length() > 0.01:
		# Movement records yaw so facing (sin, cos) is the travel direction.
		rotation.y = atan2(dir.x, dir.z)
	move_and_slide()
	position.x = clampf(position.x, -ARENA_HALF, ARENA_HALF)
	position.z = clampf(position.z, -ARENA_HALF, ARENA_HALF)


func _update_anim() -> void:
	if anim == null or not alive:
		return
	if _hit_pause_left > 0.0:
		anim.speed_scale = 0.0
		return
	if _action_anim_left > 0.0:
		anim.speed_scale = _action_anim_speed
		return
	anim.speed_scale = 1.0
	var moving := global_position.distance_to(last_anim_pos) > 0.02
	last_anim_pos = global_position
	var sprinting := moving and _sprinting_now()
	var clip := _anim_idle
	if moving:
		if sprinting and not _anim_run.is_empty():
			clip = _anim_run
		else:
			clip = _anim_walk
			if sprinting:
				anim.speed_scale = 1.45
	if not clip.is_empty() and anim.current_animation != clip:
		anim.play(clip, CLIP_BLEND)


func _clip_length(clip: String) -> float:
	if anim == null or not anim.has_animation(clip):
		return 0.0
	var animation := anim.get_animation(clip)
	return animation.length if animation else 0.0


func _play_action_anim(clip: String, duration: float, speed: float = 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	_action_anim_left = duration
	_action_anim_speed = speed
	anim.speed_scale = speed
	if anim.current_animation == clip:
		# The same action again (a second swing, an air jump): start over.
		anim.stop()
		anim.play(clip)
	else:
		anim.play(clip, CLIP_BLEND)


func _play_attack_anim() -> void:
	if not _anim_strike.is_empty():
		var length := _clip_length(_anim_strike)
		var span := 1.1
		_play_action_anim(_anim_strike, span, length / span if length > 0.05 else 1.0)
		return
	var clip := "2H_Melee_Attack_Slice" if class_code == "warrior" else "1H_Melee_Attack_Slice_Diagonal"
	_play_action_anim(clip, 0.36)


func _play_death_anim() -> void:
	if _anim_death.is_empty():
		return
	var length := _clip_length(_anim_death)
	_play_action_anim(_anim_death, maxf(length, 0.2), 1.0)


## The jump takeoff: one accepted Space edge plays the jump clip once, timed
## to the physics airtime (2·impulse/gravity) so its land pose ends at the
## touchdown. The clip's root motion is stripped, so the capsule alone owns
## the height; the double jump re-triggers the same clip. Meshes without a
## jump clip (the KayKit knight, a class not yet given one) never play one.
func _play_jump_anim(grounded: bool) -> void:
	if _anim_jump.is_empty():
		return
	var airtime := 2.0 * JumpRules.JUMP_IMPULSE / JumpRules.GRAVITY
	if not grounded:
		# An air jump takes off from a rising or apex pawn and stays up
		# longer than one clean arc; the landing edge trims the rest.
		airtime *= 1.2
	var length := _clip_length(_anim_jump)
	if not grounded and anim != null and anim.current_animation == _anim_jump and length > 0.05:
		# A second jump in the air: starting the clip over would stand the
		# body up for a moment. Wind it back to the rising part instead.
		var from := length * AIR_JUMP_REWIND
		anim.seek(from, true)
		_action_anim_left = airtime
		_action_anim_speed = (length - from) / airtime
		anim.speed_scale = _action_anim_speed
		return
	_play_action_anim(_anim_jump, airtime, length / airtime if length > 0.05 else 1.0)


## The landing edge: cut the jump clip the frame the pawn is back on the
## floor, so locomotion owns the pose immediately instead of holding the
## air frame for the rest of the timed window.
func _cut_jump_anim() -> void:
	if _action_anim_left <= 0.0 or _anim_jump.is_empty() or anim == null:
		return
	if anim.current_animation == _anim_jump:
		_action_anim_left = 0.0


func _trigger_shake(amplitude: float) -> void:
	if arm == null:
		return
	_cam_shake_left = 0.16
	_cam_shake_amp = maxf(_cam_shake_amp, amplitude)


## ------------------------------------------------------- server authority --

func _server_move_step(capped: float, now: float, phase: String) -> void:
	var statuses: Dictionary = state["statuses"]
	if not alive:
		velocity = Vector3.ZERO
		queued_jump = false
		return
	# Gravity owns the vertical axis of every living pawn, every frame.
	velocity.y -= JumpRules.GRAVITY * capped
	# One queued jump per frame, accepted against the previous frame's floor
	# state; the impulse applies immediately, before this frame's slide.
	if queued_jump:
		queued_jump = false
		var grounded := is_on_floor()
		var cc_blocked := not StatusEffects.can_move(statuses, now) or not StatusEffects.can_act(statuses, now)
		if JumpRules.can_jump(true, phase != "encerrada", cc_blocked, grounded, air_jumps_used):
			velocity.y = JumpRules.JUMP_IMPULSE
			air_jumps_used = JumpRules.air_jumps_after(grounded, air_jumps_used)
			# The server is headless: every machine's copy of this pawn
			# plays the clip from the sync, exactly like a Golpe.
			sync_jump.rpc(grounded)
			_jump_landing_due = true
	var factor := StatusEffects.speed_factor(statuses, now)
	if phase == "encerrada" or factor <= 0.0:
		# Frozen steering still falls: keep gravity moving the pawn.
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
	else:
		_apply_motion(intent, factor * (SPRINT_MULT if sprint_intent else 1.0))
	if is_on_floor():
		air_jumps_used = 0
		if _jump_landing_due:
			_jump_landing_due = false
			sync_land.rpc()
	sync_accum += capped
	if sync_accum >= SYNC_INTERVAL:
		sync_accum = 0.0
		sync_state.rpc(position, rotation.y, sprint_intent)


func _server_swing_step(now: float, phase_running: bool) -> void:
	if not queued_swing:
		return
	queued_swing = false
	var swing_target := queued_swing_target
	queued_swing_target = 0
	var next_cast: Dictionary = state["next_cast"]
	if not CombatRules.can_accept(now, float(next_cast.get(0, 0.0)), alive, phase_running):
		return
	var statuses: Dictionary = state["statuses"]
	if statuses.has("stealth"):
		statuses.erase("stealth")
	next_cast[0] = now + SkillData.ATTACK_COOLDOWN
	_note_cast(0, float(next_cast[0]))
	# The arc stays frontal. Turn toward the enemy under the crosshair when
	# that enemy is already inside Golpe reach, so the swing meets them.
	var faced := _pawn_by_id(swing_target)
	if faced != null and faced.alive and str(faced.info.get("faction", "")) != str(info.get("faction", "")):
		var face := Vector2(faced.position.x - position.x, faced.position.z - position.z)
		if AimRules.in_skill_range(face.length(), SkillData.ATTACK_RANGE):
			rotation.y = atan2(face.x, face.y)
		# The archer's Golpe between melee reach and the longest arrow
		# leaves the ground: the same 25 physical fly at the marked enemy
		# instead of the arc (basic-arrow addendum). The flight sweep, the
		# walls and the plinth are the same as every other arrow.
		if AimRules.basic_attack_mode(class_code, face.length()) == "arrow":
			_spawn_projectile(SkillData.basic_arrow(), now, faced.owner_id)
			return

	var targets: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self:
			continue
		targets.append({
			"id": other.owner_id,
			"pos": other.position,
			"faction": str(other.info.get("faction", "aethor")),
			"alive": other.alive,
			"invuln": now < float(other.state.get("invuln_until", -1.0)),
		})
	var hit_ids: Array = CombatRules.resolve(owner_id, position, rotation.y, str(info.get("faction", "aethor")), targets)
	var hps := {}
	for hit_id in hit_ids:
		var target_pawn := _pawn_by_id(int(hit_id))
		if target_pawn == null:
			continue
		var result: Dictionary = SkillEngine.damage(
			rng, statuses, owner_id, target_pawn.state,
			SkillData.ATTACK_DAMAGE, "physical", now, true)
		hps[int(hit_id)] = int(target_pawn.state["hp"])
		if Game.preview:
			target_pawn.flash_left = 0.12
			target_pawn.flash_mesh.visible = true
		target_pawn.after_damage(str(info.get("name", "?")), result, owner_id, position)
	if Game.preview:
		AimIndicator.spawn_swing_flash(get_tree(), position, rotation.y)
		_play_attack_anim()
	else:
		sync_swing.rpc(owner_id, hit_ids, hps, position, rotation.y)
	_sync_vitals(now)


func _server_cast_step(now: float, phase_running: bool) -> void:
	if queued_cast_slot < 0:
		return
	var slot := queued_cast_slot
	var target_id := queued_cast_target
	queued_cast_slot = -1
	var skill := SkillData.get_class_slot(class_code, slot)
	if skill.is_empty() or not bool(skill.get("active", false)):
		return
	var reason := SkillEngine.can_cast(state, skill, slot, now, phase_running)
	if not reason.is_empty():
		return
	var delivery := str(skill.get("delivery", "instant"))
	var kind := str(skill.get("target", "self"))
	# Projectiles fly along the camera yaw and may miss. A body skill with
	# nobody under the crosshair is refused before it spends MP.
	if delivery != "projectile" and (kind == "enemy" or kind == "dash"):
		var target_pawn := _pawn_by_id(target_id)
		if target_pawn == null or not target_pawn.alive:
			return
		if str(target_pawn.info.get("faction", "")) == str(info.get("faction", "")):
			return
		var flat := Vector2(target_pawn.position.x - position.x, target_pawn.position.z - position.z)
		if not AimRules.in_skill_range(flat.length(), float(skill.get("range", 0.0))):
			return
	elif kind == "ally":
		queued_cast_target = _resolve_ally_id(target_id, float(skill.get("range", 0.0)))
	SkillEngine.commit(state, skill, slot, now)
	_resolve_skill(skill, now)
	_sync_vitals(now)
	_sync_status_flags(now)
	_note_cast(slot, float((state["next_cast"] as Dictionary).get(slot, 0.0)))


## The field-driven kit resolution. Every branch reads the skill dictionary
## from SkillData; the numbers live in docs/design/milestone-3.md.
func _resolve_skill(skill: Dictionary, now: float) -> void:
	var key := str(skill["key"])
	var kind := str(skill.get("target", "self"))
	var delivery := str(skill.get("delivery", "instant"))
	var statuses: Dictionary = state["statuses"]

	# Self and ally effects.
	if key == "provoke":
		for node in get_tree().get_nodes_in_group("players"):
			var other := node as CharacterBody3D
			if other == self or not other.alive:
				continue
			if str(other.info.get("faction", "")) == str(info.get("faction", "")):
				continue
			if Vector2(other.position.x - position.x, other.position.z - position.z).length() <= float(skill["radius"]):
				StatusEffects.apply(other.state["statuses"], "provoke", now, float(skill["provoke"]), {"by": owner_id})
				other._sync_status_flags(now)
		return
	if key == "guardian":
		StatusEffects.apply(statuses, "guardian", now, float(skill["guardian"]))
		return
	if key == "parry" or key == "sidestep":
		StatusEffects.apply(statuses, "stance", now, StatusEffects.STANCE_WINDOW)
		return
	if key == "revitalize":
		StatusEffects.apply(statuses, "regen", now, float(skill["regen_time"]),
			{"amount": int(round(float(skill["regen"]) * float(state["max_hp"]))), "interval": 1.0})
		return
	if key == "quickstep":
		StatusEffects.apply(statuses, "haste", now, float(skill["buff_time"]), {"value": float(skill["haste"])})
		StatusEffects.apply(statuses, "evasion", now, float(skill["buff_time"]), {"value": float(skill["evasion"])})
		return
	if key == "hide" or key == "camouflage":
		StatusEffects.apply(statuses, "stealth", now, float(skill["stealth"]),
			{"break_on_damage": bool(skill.get("stealth_break_on_damage", true))})
		return
	if key == "mana_draw":
		var pct := SkillEngine.roll_int(rng, skill["mana_restore"])
		var restored := SkillEngine.restore_mp(state, int(round(float(state["max_mp"]) * float(pct) / 100.0)))
		if restored > 0:
			_emit_hit_event(owner_id, {"mp_restore": restored, "attacker_id": owner_id, "direct": false})
		return
	if key == "mana_shield":
		StatusEffects.apply(statuses, "mana_shield", now, float(skill["mana_shield_time"]), {"rate": float(skill["mana_shield"])})
		return
	if key == "remedy" or key == "cure":
		var healed := _pawn_by_id(queued_cast_target)
		if healed != null:
			var healed_amt := SkillEngine.heal(healed.state, SkillEngine.roll_int(rng, skill["heal"]))
			healed._sync_vitals(now)
			if healed_amt > 0:
				healed._emit_hit_event(owner_id, {"heal": healed_amt, "attacker_id": owner_id, "direct": false})
		return
	if key == "magic_shield":
		var shielded := _pawn_by_id(queued_cast_target)
		if shielded != null:
			StatusEffects.apply(shielded.state["statuses"], "absorb", now, float(skill["absorb_time"]),
				{"pool": float(skill["absorb"])})
			shielded._sync_status_flags(now)
		return
	if key == "bless":
		var blessed := _pawn_by_id(queued_cast_target)
		if blessed != null:
			StatusEffects.apply(blessed.state["statuses"], "bless", now, float(skill["bless"]))
			blessed._sync_status_flags(now)
		return
	if key == "regeneration":
		var regen_target := _pawn_by_id(queued_cast_target)
		if regen_target != null:
			StatusEffects.apply(regen_target.state["statuses"], "hot", now, float(skill["hot_time"]),
				{"amount": int(skill["hot"]), "interval": float(skill["hot_interval"])})
			regen_target._sync_status_flags(now)
		return

	# Enemy skills: projectiles fly, dashes move, the rest hit at once.
	if delivery == "projectile":
		_spawn_projectile(skill, now, queued_cast_target)
		return
	var target_pawn := _pawn_by_id(queued_cast_target)
	if target_pawn == null:
		return
	if key == "charge":
		_dash_to(target_pawn, float(skill.get("dash_stop", 2.0)), float(skill["range"]))
	elif key == "shadow_step":
		_step_behind(target_pawn, float(skill.get("teleport_behind", 1.2)))
	_direct_hit(skill, target_pawn, now)


## One direct skill hit plus its rider effects. A pipeline-blocked hit
## (parry, evasion, invulnerability) lands nothing.
func _direct_hit(skill: Dictionary, target_pawn: CharacterBody3D, now: float) -> void:
	var amount := SkillEngine.roll_int(rng, skill["damage"])
	var result: Dictionary = SkillEngine.damage(
		rng, state["statuses"], owner_id, target_pawn.state,
		amount, str(skill.get("damage_type", "physical")), now, true,
		float(skill.get("crit_chance", 0.0)), float(skill.get("crit_mult", 1.0)))
	if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) and not bool(result.get("invuln", false)):
		_apply_hit_statuses(skill, target_pawn, now)
	target_pawn.after_damage(str(info.get("name", "?")), result, owner_id, position)


## The rider effects of a landed hit.
func _apply_hit_statuses(skill: Dictionary, target_pawn: CharacterBody3D, now: float) -> void:
	var target_statuses: Dictionary = target_pawn.state["statuses"]
	if skill.has("stun"):
		StatusEffects.apply(target_statuses, "stun", now, float(skill["stun"]))
	if skill.has("slow"):
		StatusEffects.apply(target_statuses, "slow", now, float(skill["slow_time"]), {"value": float(skill["slow"])})
	if skill.has("vulnerability"):
		StatusEffects.apply(target_statuses, "vulnerability", now, float(skill["vulnerability_time"]), {"value": float(skill["vulnerability"])})
	if skill.has("root"):
		StatusEffects.apply(target_statuses, "root", now, float(skill["root"]))
	if skill.has("dot"):
		StatusEffects.apply(target_statuses, "dot", now, float(skill["dot_time"]),
			{"dps": float(skill["dot"]), "dtype": str(skill.get("dot_type", "physical")), "interval": 1.0,
			 "by": owner_id, "by_name": str(info.get("name", "?"))})
	if skill.has("polymorph"):
		StatusEffects.apply(target_statuses, "polymorph", now, float(skill["polymorph"]))
	target_pawn._sync_status_flags(now)


func _dash_to(target_pawn: CharacterBody3D, stop_distance: float, max_distance: float) -> void:
	var flat := Vector2(target_pawn.position.x - position.x, target_pawn.position.z - position.z)
	if flat.length() < 0.001:
		return
	var dir := flat.normalized()
	var distance := maxf(0.0, minf(flat.length() - stop_distance, max_distance))
	var candidate := position
	var step := 0.4
	var walked := 0.0
	while walked < distance:
		var probe := Vector3(position.x + dir.x * (walked + step), position.y, position.z + dir.y * (walked + step))
		if absf(probe.x) > ARENA_HALF or absf(probe.z) > ARENA_HALF:
			break
		if Vector2(probe.x, probe.z).length() < PLINTH_RADIUS + 0.5:
			break
		candidate = probe
		walked += step
	position = candidate
	rotation.y = atan2(dir.x, dir.y)
	_note_position()


func _step_behind(target_pawn: CharacterBody3D, gap: float) -> void:
	var target_yaw := float(target_pawn.rotation.y)
	var behind := Vector3(
		target_pawn.position.x - sin(target_yaw) * gap,
		position.y,
		target_pawn.position.z - cos(target_yaw) * gap)
	behind.x = clampf(behind.x, -ARENA_HALF, ARENA_HALF)
	behind.z = clampf(behind.z, -ARENA_HALF, ARENA_HALF)
	position = behind
	var to_target := target_pawn.position - position
	rotation.y = atan2(to_target.x, to_target.z)
	_note_position()


func _spawn_projectile(skill: Dictionary, now: float, aim_target: int) -> void:
	var from := Vector3(position.x, 1.4, position.z)
	# An enemy under the crosshair is where the shot goes. With nobody there,
	# it still flies on the camera yaw and can miss.
	var dir := Vector3(sin(queued_cast_yaw), 0.0, cos(queued_cast_yaw))
	var aimed := _pawn_by_id(aim_target)
	if aimed != null and aimed.alive and str(aimed.info.get("faction", "")) != str(info.get("faction", "")):
		var to_aim := Vector3(aimed.position.x - position.x, 0.0, aimed.position.z - position.z)
		if to_aim.length() > 0.05 and to_aim.length() <= float(skill.get("range", 0.0)):
			dir = to_aim.normalized()
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, -1.0)
	get_tree().call_group("world", "spawn_projectile", {
		"caster_id": owner_id,
		"caster_name": str(info.get("name", "?")),
		"caster_faction": str(info.get("faction", "aethor")),
		"from": from,
		"dir": dir,
		"speed": 30.0 if str(skill.get("projectile", "arrow")) == "arrow" else 20.0,
		"range": float(skill["range"]),
		"skill": skill.duplicate(true),
		"at": now,
	})


## Server: a flying projectile reached this pawn. Resolve its payload.
func projectile_hit(skill: Dictionary, caster_id: int, caster_name: String, caster_faction: String, impact_pos: Vector3, now: float) -> void:
	if str(info.get("faction", "aethor")) == caster_faction:
		return
	var key := str(skill["key"])
	var statuses: Dictionary = state["statuses"]
	if key == "dispel_shot":
		var result: Dictionary = SkillEngine.damage(rng, {}, caster_id, state, 0, "physical", now, true)
		if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) and not bool(result.get("invuln", false)):
			StatusEffects.dispel(statuses, now)
			_sync_status_flags(now)
		else:
			_emit_hit_event(caster_id, _hit_payload(result, caster_id, impact_pos, true))
		return
	var result: Dictionary
	if skill.has("damage"):
		var amount := SkillEngine.roll_int(rng, skill["damage"])
		result = SkillEngine.damage(rng, {}, caster_id, state, amount,
			str(skill.get("damage_type", "physical")), now, true,
			float(skill.get("crit_chance", 0.0)), float(skill.get("crit_mult", 1.0)))
	else:
		result = SkillEngine.damage(rng, {}, caster_id, state, 0, "magic", now, true)
	if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) and not bool(result.get("invuln", false)):
		_apply_hit_statuses(skill, self, now)
		if key == "explosive_arrow":
			Game.pending_blasts.append({
				"at": now + float(skill["blast_delay"]),
				"pos": impact_pos,
				"caster_id": caster_id,
				"caster_name": caster_name,
				"caster_faction": caster_faction,
				"bounds": skill["blast_damage"],
				"radius": float(skill["blast_radius"]),
			})
			Game.announce_blast(impact_pos, float(skill["blast_radius"]), float(skill["blast_delay"]))
	after_damage(caster_name, result, caster_id, impact_pos)


## Ally-or-self: the locked ally in range, or the caster's own id.
func _resolve_ally_id(target_id: int, range_limit: float) -> int:
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other.owner_id != target_id or not other.alive:
			continue
		if str(other.info.get("faction", "")) != str(info.get("faction", "")):
			break
		var flat := Vector2(other.position.x - position.x, other.position.z - position.z)
		if flat.length() <= range_limit:
			return other.owner_id
		break
	return owner_id


## Arm a slot cooldown for the owner: an RPC from the server, a local note in
## preview (the HUD reads next_cast and accepted_swings directly).
func _note_cast(slot: int, ready_at: float) -> void:
	if Game.preview:
		(state["next_cast"] as Dictionary)[slot] = ready_at
		if slot == 0:
			accepted_swings += 1
	else:
		sync_cast.rpc_id(owner_id, slot, ready_at)


## The authoritative position after a teleport: an RPC from the server, a
## no-op in preview (the local transform already is the truth).
func _note_position() -> void:
	if Game.preview:
		return
	sync_state.rpc(position, rotation.y, false)


## The respawn point: an NPC returns to its own post, a player to the
## faction spawn of the milestone-2 rules.
func _respawn_position() -> Vector3:
	if has_spawn_override:
		return spawn_override
	return RespawnRules.spawn_point(str(info.get("faction", "aethor")))


## Training-mob AI: wander near the post, chase players seen within 10 m or
## who hit from afar, lock facing and telegraph a red sector for 0.6 s before
## swinging Golpe, and return home past the 20 m leash.
func _mob_ai_step(now: float, phase_running: bool) -> void:
	if not is_mob:
		return
	if not alive or not phase_running:
		intent = Vector2.ZERO
		_update_telegraph(false, 0.0)
		return
	if _mob_ai.is_empty():
		_mob_ai = MobAI.new_state(_respawn_position())
	var players: Array = []
	var my_faction := str(info.get("faction", MobData.FACTION))
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or other.is_mob:
			continue
		players.append({
			"id": other.owner_id,
			"pos": other.position,
			"alive": other.alive,
			"stealthed": StatusEffects.has(other.state["statuses"], "stealth", now),
			"same_faction": str(other.info.get("faction", "")) == my_faction,
		})
	var next_swing := float((state["next_cast"] as Dictionary).get(0, 0.0))
	var can_act := StatusEffects.can_act(state["statuses"], now)
	var cmd := MobAI.step(_mob_ai, position, _respawn_position(), now, next_swing, can_act, players, rng)
	intent = cmd["intent"]
	var face_yaw := float(cmd["face_yaw"])
	if not is_nan(face_yaw):
		rotation.y = face_yaw
	if bool(cmd["swing"]):
		queued_swing = true
		queued_swing_target = 0
	_update_telegraph(bool(cmd["telegraph"]), float(cmd["telegraph_yaw"]))


func _update_telegraph(active: bool, yaw: float) -> void:
	var changed := active != _telegraph_active or (active and absf(yaw - _telegraph_yaw) > 0.02)
	_telegraph_active = active
	_telegraph_yaw = yaw
	if Game.preview:
		_set_telegraph(active, yaw)
	elif changed and Game.is_server and multiplayer.is_server():
		sync_telegraph.rpc(active, yaw)


func _set_telegraph(active: bool, yaw: float) -> void:
	_telegraph_active = active
	_telegraph_yaw = yaw
	if active and _telegraph == null:
		_telegraph = AimIndicator.Telegraph.new(SkillData.ATTACK_RANGE, SkillData.ATTACK_ARC_DOT)
		add_child(_telegraph)
	if _telegraph != null:
		_telegraph.visible = active
		if active:
			_telegraph.global_position = Vector3(position.x, AimIndicator.GROUND_Y, position.z)
			_telegraph.rotation = Vector3(0.0, yaw, 0.0)


func _server_respawn_step(now: float) -> void:
	if alive:
		return
	if not RespawnRules.respawn_due(died_at, now):
		return
	_server_revive(now + RespawnRules.INVULN_SECONDS)
	position = _respawn_position()
	rotation.y = 0.0
	_note_position()


func _server_round_reset(now: float) -> void:
	_server_revive(now + RespawnRules.INVULN_SECONDS)
	position = _respawn_position()
	rotation.y = 0.0
	_note_position()


func _server_revive(invuln_until: float) -> void:
	state["alive"] = true
	state["hp"] = state["max_hp"]
	state["mp"] = state["max_mp"]
	(state["statuses"] as Dictionary).clear()
	(state["next_cast"] as Dictionary).clear()
	state["invuln_until"] = invuln_until
	died_at = -1.0
	if is_mob:
		_mob_ai = MobAI.new_state(_respawn_position())
		_update_telegraph(false, 0.0)
	collision_shape.set_deferred("disabled", false)
	_sync_vitals(Game.sim_clock)
	_sync_status_flags(Game.sim_clock)


func _server_status_step(capped: float, now: float) -> void:
	if not alive:
		return
	state["mp"] = minf(float(state["max_mp"]), float(state["mp"]) + ClassData.MP_REGEN * capped)
	var statuses: Dictionary = state["statuses"]
	var events := StatusEffects.tick(statuses, now)
	for dot_event in events["dot"]:
		var dot: Dictionary = dot_event
		var dot_by := int(dot.get("by", -1))
		var result: Dictionary = SkillEngine.damage(
			rng, {}, dot_by, state,
			int(round(float(dot["dps"]))), str(dot["dtype"]), now, false)
		_emit_hit_event(dot_by, _hit_payload(result, dot_by, position, false))
		if bool(result.get("killed", false)):
			_server_die(str(dot.get("by_name", "O veneno")))
	if alive:
		for heal_amount in events["heal"]:
			var healed_amt := SkillEngine.heal(state, int(heal_amount))
			if healed_amt > 0:
				_emit_hit_event(owner_id, {"heal": healed_amt, "attacker_id": owner_id, "direct": false})
	var expired := StatusEffects.prune(statuses, now)
	if not (events["dot"] as Array).is_empty() or not (events["heal"] as Array).is_empty() or not expired.is_empty():
		_sync_status_flags(now)
	_sync_vitals(now)


## Server: register the death and its chat line, then sync.
func _server_die(killer_name: String) -> void:
	state["alive"] = false
	state["hp"] = 0
	died_at = Game.sim_clock
	velocity = Vector3.ZERO
	intent = Vector2.ZERO
	queued_cast_slot = -1
	if is_mob:
		_mob_ai = MobAI.new_state(_respawn_position())
		_update_telegraph(false, 0.0)
	collision_shape.set_deferred("disabled", true)
	_play_death_anim()
	Game.report_kill(killer_name, str(info.get("name", "?")))
	_sync_vitals(Game.sim_clock)
	_sync_status_flags(Game.sim_clock)


## Server (or preview): post-damage bookkeeping on the target.
func after_damage(attacker_name: String, result: Dictionary, attacker_id: int = -1, attacker_pos: Vector3 = Vector3.ZERO) -> void:
	if is_mob and attacker_id > 0:
		MobAI.on_damaged(_mob_ai, attacker_id)
	if Game.preview and int(result.get("dealt", 0)) > 0:
		flash_left = 0.12
		flash_mesh.visible = true
	_emit_hit_event(attacker_id, _hit_payload(result, attacker_id, attacker_pos, true))
	if bool(result.get("killed", false)) and alive:
		_server_die(attacker_name)
	_sync_vitals(Game.sim_clock)


func _hit_payload(result: Dictionary, attacker_id: int, attacker_pos: Vector3, direct: bool) -> Dictionary:
	return {
		"dealt": int(result.get("dealt", 0)),
		"mp_burn": int(result.get("mp_burn", 0)),
		"crit": bool(result.get("crit", false)),
		"parried": bool(result.get("parried", false)),
		"evaded": bool(result.get("evaded", false)),
		"invuln": bool(result.get("invuln", false)),
		"attacker_id": attacker_id,
		"attacker_pos": attacker_pos,
		"direct": direct,
	}


## Deliver one hit/heal popup only to the attacker and the victim (battle-feel
## addendum). Preview fires locally when the solo player dealt or took it.
func _emit_hit_event(attacker_id: int, ev: Dictionary) -> void:
	var has_content := int(ev.get("dealt", 0)) > 0 or int(ev.get("mp_burn", 0)) > 0 \
		or int(ev.get("heal", 0)) > 0 or int(ev.get("mp_restore", 0)) > 0 \
		or bool(ev.get("parried", false)) or bool(ev.get("evaded", false)) or bool(ev.get("invuln", false))
	if not has_content:
		return
	if Game.preview:
		# In preview, the solo human pawn has owner_id == 1 and is_mob == false.
		if not is_mob or attacker_id == 1:
			_on_hit_event(ev)
		return
	if not (Game.is_server and multiplayer.is_server()):
		return
	if not is_mob and Game.players.has(owner_id):
		sync_hit_event.rpc_id(owner_id, ev)
	if attacker_id > 0 and attacker_id != owner_id and Game.players.has(attacker_id):
		sync_hit_event.rpc_id(attacker_id, ev)


func _on_hit_event(ev: Dictionary) -> void:
	CombatText.spawn_event(get_tree(), global_position, ev)
	var dealt := int(ev.get("dealt", 0))
	if not bool(ev.get("direct", false)) or dealt <= 0:
		return
	var clip := _anim_hit if not _anim_hit.is_empty() else "Hit_A"
	var length := _clip_length(clip)
	var span := 0.55
	_play_action_anim(clip, span, length / span if length > 0.05 else 1.0)
	_hit_pause_left = HIT_PAUSE_TIME
	var attacker_pos: Vector3 = ev.get("attacker_pos", position)
	var away := Vector3(position.x - attacker_pos.x, 0.0, position.z - attacker_pos.z)
	if away.length_squared() > 0.0001:
		var local_away := away.normalized().rotated(Vector3.UP, -rotation.y)
		_recoil_offset = local_away * RECOIL_DIST
		if knight != null:
			knight.position = Vector3(_recoil_offset.x, _body_y, _recoil_offset.z)
	var crit := bool(ev.get("crit", false))
	if arm != null:
		_trigger_shake(0.18 if crit else 0.12)
	var attacker_id := int(ev.get("attacker_id", -1))
	var atk := _pawn_by_id(attacker_id)
	if atk != null and atk != self:
		atk._hit_pause_left = HIT_PAUSE_TIME
		if atk.arm != null:
			atk._trigger_shake(0.15 if crit else 0.09)


## Server: push vitals when they changed. HP, life and invulnerability sync
## immediately; MP syncs when a whole point moved (regen runs every frame).
func _sync_vitals(now: float) -> void:
	if not (Game.is_server and multiplayer.is_server()):
		return
	var hp_now := int(state["hp"])
	var invuln := now < float(state["invuln_until"])
	var vital_change := hp_now != int(_vitals_mirror["hp"]) or alive != bool(_vitals_mirror["alive"]) or invuln != bool(_vitals_mirror["invuln"])
	var mp_now := int(floor(float(state["mp"])))
	var mp_change := absi(mp_now - _last_mp_sent) >= 1
	if vital_change or mp_change:
		_vitals_mirror = {"hp": hp_now, "alive": alive, "invuln": invuln}
		_last_mp_sent = mp_now
		sync_vitals.rpc(float(state["hp"]), float(state["mp"]), alive, float(state["invuln_until"]), int(state["max_hp"]), int(state["max_mp"]))


func absi(value: int) -> int:
	return value if value >= 0 else -value


## Push the status flags and full status deadlines when they changed. Preview
## has no RPC peer, so the mirrors are written locally in the same frame.
func _sync_status_flags(now: float) -> void:
	var flags := StatusEffects.flags(state["statuses"], now)
	var active := StatusEffects.visible_statuses(state["statuses"], now)
	if Game.preview:
		_flag_mirror = flags
		_status_mirror = active
		_apply_visual_state()
		return
	if not (Game.is_server and multiplayer.is_server()):
		return
	var changed := false
	for key in flags:
		if bool(flags[key]) != bool(_flag_mirror.get(key, false)):
			changed = true
	if changed:
		_flag_mirror = flags
		sync_status.rpc(flags)
	if _statuses_changed(active, _status_mirror):
		_status_mirror = active
		sync_statuses.rpc(active)


func _statuses_changed(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return true
	for key in a:
		if not b.has(key) or absf(float(a[key]) - float(b[key])) > 0.05:
			return true
	return false


func _pawn_by_id(peer_id: int) -> CharacterBody3D:
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn.owner_id == peer_id:
			return pawn
	return null


## ------------------------------------------------------------------- input --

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
		elif button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			request_cast(0)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var motion := event as InputEventMouseMotion
		_cam_yaw -= motion.relative.x * CAM_SENS
		_cam_pitch = clampf(_cam_pitch - motion.relative.y * CAM_SENS, CAM_PITCH_MIN, CAM_PITCH_MAX)
		_apply_camera_rig()
	elif event is InputEventKey and not event.echo:
		var key_event := event as InputEventKey
		var key := key_event.keycode
		if key_event.pressed:
			if key == KEY_1:
				request_cast(0)
			elif key == KEY_SPACE:
				if Game.preview:
					queued_jump = true
				else:
					server_jump.rpc_id(1)
			elif key == KEY_TAB:
				get_viewport().set_input_as_handled()
			elif key == KEY_ESCAPE and held_slot > 0:
				held_slot = 0
				if _aim_indicator != null:
					_aim_indicator.hide_all()
			else:
				var slot := _key_to_slot(key)
				if slot >= 1:
					var skill := SkillData.get_class_slot(class_code, slot)
					if bool(skill.get("active", false)):
						held_slot = slot
						if _aim_indicator != null:
							_aim_indicator.show_skill(skill)
		else:
			var released_slot := _key_to_slot(key)
			if released_slot >= 1 and released_slot == held_slot:
				held_slot = 0
				if _aim_indicator != null:
					_aim_indicator.hide_all()
				request_cast(released_slot)


## One cast request from the owning client, by key or by clicking a HUD slot.
## Projectiles fly along the camera and can miss. A melee skill or a dash
## with nobody under the crosshair is not sent, so it spends nothing.
## Slot 0 always swings: the marked enemy inside the 30 m window rides
## along, and the server turns to it inside Golpe reach or, for an archer,
## trades the swing for a basic arrow between melee reach and the shot
## range.
func request_cast(slot: int) -> void:
	if slot == 0:
		var aimed_id := _aimed_enemy_id(TARGET_RANGE)
		if Game.preview:
			queued_swing = true
			queued_swing_target = aimed_id
		else:
			server_attack.rpc_id(1, aimed_id)
		return
	var skill := SkillData.get_class_slot(class_code, slot)
	if skill.is_empty() or not bool(skill.get("active", false)):
		return
	var delivery := str(skill.get("delivery", "instant"))
	var kind := str(skill.get("target", "self"))
	var aim_id := 0
	var aim_yaw := _camera_aim_yaw()
	if delivery == "projectile":
		var shot := _pawn_under_crosshair()
		if shot != null and str(shot.info.get("faction", "")) != str(info.get("faction", "")):
			var shot_flat := Vector2(shot.position.x - position.x, shot.position.z - position.z)
			if AimRules.in_skill_range(shot_flat.length(), float(skill.get("range", 0.0))):
				aim_id = shot.owner_id
				aim_yaw = atan2(shot_flat.x, shot_flat.y)
	elif delivery != "projectile" and (kind == "enemy" or kind == "dash"):
		var aimed := _pawn_under_crosshair()
		if aimed == null or str(aimed.info.get("faction", "")) == str(info.get("faction", "")):
			return
		var flat := Vector2(aimed.position.x - position.x, aimed.position.z - position.z)
		if not AimRules.in_skill_range(flat.length(), float(skill.get("range", 0.0))):
			return
		aim_id = aimed.owner_id
	elif kind == "ally":
		var ally := _pawn_under_crosshair()
		if ally != null and ally != self and str(ally.info.get("faction", "")) == str(info.get("faction", "")):
			var ally_flat := Vector2(ally.position.x - position.x, ally.position.z - position.z)
			if ally_flat.length() <= float(skill.get("range", 0.0)):
				aim_id = ally.owner_id
	if Game.preview:
		queued_cast_slot = slot
		queued_cast_target = aim_id
		queued_cast_yaw = aim_yaw
	else:
		server_cast.rpc_id(1, slot, aim_id, aim_yaw)


func _key_to_slot(key: int) -> int:
	for slot in range(1, 6):
		if key == KEY_2 + slot - 1:
			return slot
	return -1


## Screen position of the reticle. Not the viewport center: that pixel is the
## character, because the orbit camera looks at the body.
func aim_screen_point() -> Vector2:
	var rect := get_viewport().get_visible_rect()
	return rect.position + Vector2(rect.size.x * 0.5, rect.size.y * AIM_SCREEN_Y)


## The camera's ground direction: the same vector W moves along at this yaw.
func _camera_aim_yaw() -> float:
	var look := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, _cam_yaw)
	return atan2(look.x, look.z)


## Enemy under the crosshair inside `reach`, or 0 when there is nobody.
func _aimed_enemy_id(reach: float) -> int:
	var aimed := _pawn_under_crosshair()
	if aimed == null or str(aimed.info.get("faction", "")) == str(info.get("faction", "")):
		return 0
	var flat := Vector2(aimed.position.x - position.x, aimed.position.z - position.z)
	if not AimRules.in_skill_range(flat.length(), reach):
		return 0
	return aimed.owner_id


func _view_camera() -> Camera3D:
	if arm == null or arm.get_child_count() == 0:
		return null
	return arm.get_child(0) as Camera3D


## First living pawn whose capsule the reticle ray meets, within 30 m of
## the shooter and in front of the camera. The reticle sits above the body.
## The ray reaches past the camera's spring arm: the orbit camera looks at
## the body from up to CAM_DIST_MAX behind, so a target at the 30 m window
## edge sits that much farther from the camera than from the pawn. A
## stealthed enemy is skipped: enemies see nothing.
func _pawn_under_crosshair() -> CharacterBody3D:
	var cam := _view_camera()
	if cam == null:
		return null
	var center := aim_screen_point()
	var origin := cam.project_ray_origin(center)
	var dir := cam.project_ray_normal(center)
	if dir.length_squared() < 0.0001:
		return null
	dir = dir.normalized()
	var best: CharacterBody3D = null
	var best_t := TARGET_RANGE + CAM_DIST_MAX
	var my_faction := str(info.get("faction", ""))
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or not other.alive:
			continue
		var enemy := str(other.info.get("faction", "")) != my_faction
		if enemy and other.stealthed():
			continue
		var flat := Vector2(other.position.x - position.x, other.position.z - position.z)
		if flat.length() > TARGET_RANGE:
			continue
		var along := _ray_capsule_t(origin, dir, other.global_position)
		if along >= 0.0 and along < best_t:
			best_t = along
			best = other
	if best != null:
		return best
	# The plus can sit just beside a body. Take the nearest enemy inside a
	# narrow cone around that same ray, still inside the 30 m window.
	var best_angle := AIM_CONE
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or not other.alive:
			continue
		var enemy := str(other.info.get("faction", "")) != my_faction
		if enemy and other.stealthed():
			continue
		var flat := Vector2(other.position.x - position.x, other.position.z - position.z)
		if flat.length() > TARGET_RANGE:
			continue
		var to_body := other.global_position + Vector3(0.0, 0.6, 0.0) - origin
		if to_body.length_squared() < 0.0001:
			continue
		var angle := dir.angle_to(to_body)
		if angle < best_angle:
			best_angle = angle
			best = other
	return best


## Ray parameter of the closest hit on the pawn capsule (radius 0.4, height
## 1.8, centered on the body), or -1 when the ray misses or starts behind.
## The cylinder covers the straight section; the two spheres close the caps.
func _ray_capsule_t(origin: Vector3, dir: Vector3, center: Vector3) -> float:
	var radius := 0.4
	var half := 0.5
	var local_origin := origin - center
	var radial_a := dir.x * dir.x + dir.z * dir.z
	var best := -1.0
	if radial_a > 0.000001:
		var radial_b := 2.0 * (local_origin.x * dir.x + local_origin.z * dir.z)
		var radial_c := local_origin.x * local_origin.x + local_origin.z * local_origin.z - radius * radius
		var radial_disc := radial_b * radial_b - 4.0 * radial_a * radial_c
		if radial_disc >= 0.0:
			var radial_root := sqrt(radial_disc)
			var near := (-radial_b - radial_root) / (2.0 * radial_a)
			var far := (-radial_b + radial_root) / (2.0 * radial_a)
			if near >= 0.05:
				var near_height := local_origin.y + dir.y * near
				if absf(near_height) <= half:
					best = near
			if far >= 0.05 and (best < 0.0 or far < best):
				var far_height := local_origin.y + dir.y * far
				if absf(far_height) <= half:
					best = far
	best = _ray_sphere_t(local_origin, dir, Vector3(0.0, -half, 0.0), radius, best)
	best = _ray_sphere_t(local_origin, dir, Vector3(0.0, half, 0.0), radius, best)
	return best


func _ray_sphere_t(origin: Vector3, dir: Vector3, center: Vector3, radius: float, best: float) -> float:
	var from_cap := origin - center
	var toward := from_cap.dot(dir)
	var cap_c := from_cap.length_squared() - radius * radius
	var cap_disc := toward * toward - cap_c
	if cap_disc < 0.0:
		return best
	var cap_t := -toward - sqrt(cap_disc)
	if cap_t >= 0.05 and (best < 0.0 or cap_t < best):
		return cap_t
	return best


func _update_target_marker() -> void:
	var aimed := _pawn_under_crosshair()
	if aimed == null:
		target_id = 0
		_target_marker.visible = false
		return
	target_id = aimed.owner_id
	var ally := str(aimed.info.get("faction", "")) == str(info.get("faction", ""))
	_target_marker.modulate = Color(0.45, 0.75, 1.0) if ally else Color(1.0, 0.85, 0.3)
	_target_marker.visible = true
	_target_marker.global_position = aimed.position + Vector3(0, aimed._body_height + MARKER_DY, 0)


func _chat_focused() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit


## World yaw and pitch, subtracted from the body's own yaw so the view stays put.
func _apply_camera_rig() -> void:
	if arm == null:
		return
	arm.rotation = Vector3(_cam_pitch, _cam_yaw - rotation.y, 0.0)


## ------------------------------------------------------------------- syncs --

@rpc("any_peer", "call_remote", "unreliable_ordered")
func server_move(dir: Vector2, sprint: bool = false) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_id:
		intent = dir
		sprint_intent = sprint and dir.length() > 0.01


## Owning client -> server: one swing edge on key 1 or left click.
## aim_target is the marked enemy under the crosshair inside the 30 m
## window: the server turns to it inside Golpe reach and, for an archer,
## trades the swing for a basic arrow between melee reach and the shot
## range.
@rpc("any_peer", "call_remote", "reliable")
func server_attack(aim_target: int = 0) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_id:
		queued_swing = true
		queued_swing_target = aim_target


## Owning client -> server: one jump edge on SPACE.
@rpc("any_peer", "call_remote", "reliable")
func server_jump() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_id:
		queued_jump = true


## Owning client -> server: one cast edge, the pawn under the crosshair
## (0 when the shot just flies forward) and the camera's horizontal yaw.
@rpc("any_peer", "call_remote", "reliable")
func server_cast(slot: int, aim_target: int, aim_yaw: float) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_id:
		if slot >= 1 and slot <= 9:
			queued_cast_slot = slot
			queued_cast_target = aim_target
			queued_cast_yaw = aim_yaw


## Server -> everyone: authoritative position at 20 Hz.
@rpc("authority", "call_remote", "unreliable_ordered")
func sync_state(pos: Vector3, yaw: float, sprint: bool = false) -> void:
	remote_target = pos
	remote_has_target = true
	rotation.y = yaw
	_remote_sprint = sprint


## Server -> everyone: vitals. The invulnerability is a clock deadline so the
## client-side alpha fades on its own between syncs.
@rpc("authority", "call_remote", "reliable")
func sync_vitals(hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	var hp_before := int(float(state.get("hp", 0.0)))
	var was_alive := bool(state.get("alive", true))
	state["hp"] = hp
	state["mp"] = mp
	state["alive"] = is_alive
	if was_alive and not is_alive:
		_play_death_anim()
	state["max_hp"] = max_hp
	state["max_mp"] = max_mp
	state["invuln_until"] = invuln_until
	if int(hp) < hp_before:
		flash_left = 0.12
		flash_mesh.visible = true
	_apply_visual_state()
	_update_overhead_bar()


## Server -> everyone: one accepted Golpe, the ids hit and their HP after.
@rpc("authority", "call_remote", "reliable")
func sync_swing(attacker_id: int, hit_ids: Array, hps: Dictionary, swing_pos: Vector3 = Vector3.ZERO, swing_yaw: float = 0.0) -> void:
	AimIndicator.spawn_swing_flash(get_tree(), swing_pos, swing_yaw)
	var atk := _pawn_by_id(attacker_id)
	if atk != null:
		atk._play_attack_anim()
	for hit_id in hit_ids:
		var victim := _pawn_by_id(int(hit_id))
		if victim != null:
			victim.flash_left = 0.12
			victim.flash_mesh.visible = true
	if hps.has(owner_id):
		state["hp"] = hps[owner_id]
		_apply_visual_state()
		_update_overhead_bar()


## Server -> attacker and victim only: floating numbers and impact feel.
@rpc("authority", "call_remote", "reliable")
func sync_hit_event(ev: Dictionary) -> void:
	_on_hit_event(ev)


## Server -> everyone: one accepted jump takeoff, so every machine's copy of
## this pawn plays the jump clip. The takeoff ground flag keeps the air jump's
## longer window honest; each machine times the clip from the same locked
## JumpRules constants.
@rpc("authority", "call_remote", "reliable")
func sync_jump(grounded: bool) -> void:
	_play_jump_anim(grounded)


## Server -> everyone: the jump is back on the floor. Only the server knows
## the floor, so without this a client held the air pose until the timed
## window ran out, even after a short hop onto a ledge.
@rpc("authority", "call_remote", "reliable")
func sync_land() -> void:
	_cut_jump_anim()


## Server -> everyone: every visible status mapped to its expiry deadline.
@rpc("authority", "call_remote", "reliable")
func sync_statuses(active: Dictionary) -> void:
	_status_mirror = active
	_refresh_status_tag()


## Server -> everyone: mob wind-up telegraph sector on the ground.
@rpc("authority", "call_remote", "reliable")
func sync_telegraph(active: bool, yaw: float) -> void:
	_set_telegraph(active, yaw)


## Server -> owner: the slot cooldown is armed only after acceptance.
@rpc("authority", "call_remote", "reliable")
func sync_cast(slot: int, ready_at: float) -> void:
	(state["next_cast"] as Dictionary)[slot] = ready_at
	if slot == 0:
		accepted_swings += 1


## Server -> everyone: the status flags the clients can see.
@rpc("authority", "call_remote", "reliable")
func sync_status(flags: Dictionary) -> void:
	_flag_mirror = {
		"stun": bool(flags.get("stun", false)),
		"root": bool(flags.get("root", false)),
		"polymorph": bool(flags.get("polymorph", false)),
		"stealth": bool(flags.get("stealth", false)),
	}
	_apply_visual_state()


## ----------------------------------------------------------------- visuals --

func stealthed() -> bool:
	return bool(_flag_mirror.get("stealth", false))


## Active statuses visible to the HUD / overhead badges, pruned to `now`.
func active_statuses(now: float) -> Dictionary:
	var source := _status_mirror
	if Game.preview and state.has("statuses"):
		source = StatusEffects.visible_statuses(state["statuses"], now)
	var out := {}
	for key in source:
		var until := float(source[key])
		if until > now:
			out[str(key)] = until
	return out


func _refresh_status_tag() -> void:
	if status_tag == null:
		return
	var is_local := (Game.preview and not is_mob) \
			or (not Game.preview and not Game.is_server and owner_id == multiplayer.get_unique_id())
	var same_faction := str(info.get("faction", "aethor")) == str(Game.my_faction)
	var hidden := stealthed() and not (is_local or same_faction)
	if not alive or hidden:
		status_tag.visible = false
		return
	var active := active_statuses(Game.clock())
	var codes: Array = []
	var has_debuff := false
	for key in active:
		if str(key) == "stealth" and not (is_local or same_faction):
			continue
		var meta := StatusEffects.badge(str(key))
		codes.append("[%s]" % str(meta["code"]))
		if bool(meta.get("debuff", false)):
			has_debuff = true
	if codes.is_empty():
		status_tag.visible = false
		return
	status_tag.text = " ".join(codes)
	status_tag.modulate = Color(1.0, 0.55, 0.45) if has_debuff else Color(0.55, 0.92, 1.0)
	status_tag.visible = true


func _update_overhead_bar() -> void:
	if hp_bar_fill == null or hp_bar_fill_mesh == null or hp_bar_bg == null:
		return
	var max_hp := maxf(1.0, float(state.get("max_hp", 100)))
	var fraction := clampf(float(state.get("hp", 0.0)) / max_hp, 0.0, 1.0)
	# Left edge stays put. The fill only grows to the right, inside the track.
	var width := 1.0 * fraction
	hp_bar_fill_mesh.size = Vector2(maxf(width, 0.001), 0.11)
	hp_bar_fill.position = Vector3(-(1.0 - fraction) / 2.0, 0.0, 0.02)
	hp_bar_fill.visible = hp_bar_bg.visible and fraction > 0.001


## Point the whole bar at the camera so the red fill and the black track
## share one facing. QuadMesh looks along +Z, and look_at aims -Z, so the
## extra half-turn brings the front toward the camera.
func _face_overhead_bar() -> void:
	if hp_bar_root == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to_cam := cam.global_position - hp_bar_root.global_position
	if to_cam.length_squared() < 0.0001:
		return
	# look_at rejects a direction parallel to the up vector.
	if absf(to_cam.normalized().dot(Vector3.UP)) > 0.98:
		return
	hp_bar_root.look_at(cam.global_position, Vector3.UP)
	hp_bar_root.rotate_object_local(Vector3.UP, PI)


## One visual pass from the current state: death dim, invulnerability alpha,
## polymorph scale, stealth visibility and the tag words.
func _apply_visual_state() -> void:
	if knight == null:
		return
	# Preview keeps the mesh in step with the status clock every frame, so a
	# stealth window that has ended cannot leave the body transparent.
	if Game.preview and state.has("statuses"):
		_flag_mirror = StatusEffects.flags(state["statuses"], Game.clock())
	# Preview has no peer, so "local" is the human's pawn and never a dummy.
	# The second clause is not evaluated while Game.preview is true.
	var is_local := (Game.preview and not is_mob) \
			or (not Game.preview and not Game.is_server and owner_id == multiplayer.get_unique_id())
	var same_faction := str(info.get("faction", "aethor")) == str(Game.my_faction)
	# You and your allies see a ghost. Enemies lose the body, the name and the bar.
	var ghost := stealthed() and (is_local or same_faction)
	var hidden := stealthed() and not ghost
	knight.visible = not hidden
	if name_tag != null:
		name_tag.visible = not hidden
	if class_tag != null:
		class_tag.visible = not hidden
	if hp_bar_bg != null:
		hp_bar_bg.visible = alive and not hidden
		hp_bar_fill.visible = alive and not hidden

	var invuln := Game.clock() < float(state.get("invuln_until", -1.0))
	for entry in _base_colors:
		var mat: StandardMaterial3D = entry["mat"]
		var base: Color = entry["base"]
		if not alive:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(base.r * 0.25, base.g * 0.25, base.b * 0.25, 1.0)
		elif ghost:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(base.r, base.g, base.b, 0.35)
		elif invuln:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(base.r, base.g, base.b, 0.55)
		else:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color = Color(base.r, base.g, base.b, 1.0)

	if bool(_flag_mirror.get("polymorph", false)):
		knight.scale = _body_scale * 0.5
	else:
		knight.scale = _body_scale

	if name_tag != null:
		var display := str(info.get("name", "Player"))
		if not alive:
			name_tag.text = "† %s" % display
		elif bool(_flag_mirror.get("stun", false)):
			name_tag.text = "%s (atordoado)" % display
		elif bool(_flag_mirror.get("root", false)):
			name_tag.text = "%s (preso)" % display
		elif bool(_flag_mirror.get("polymorph", false)):
			name_tag.text = "%s (bicho)" % display
		else:
			name_tag.text = display
