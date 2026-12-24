extends CharacterBody3D
## One player pawn. The server owns every vitals, swing, cast, status, death
## and respawn in the `state` dictionary (the SkillEngine mutates it by
## reference). Clients render what the syncs say and send only movement
## intent, attack/cast edges, the locked pawn and the camera yaw the shot
## flies along. Movement records yaw as atan2(dir.x, dir.z) so the
## CombatRules facing vector (sin, cos) is the pawn's visual front.

const SPEED := 8.0
## Shift runs at this multiplier, free of cost (battle-feel addendum).
const SPRINT_MULT := 1.5
## How fast the body turns toward a locked enemy, in radians per second.
const FACE_TURN := 10.0
## A one-shot skill stops this far inside its own range, so the cast connects.
const APPROACH_INSET := 0.6
## How close a click-to-walk gets before it stops, so the pawn does not shuffle on the point.
const CLICK_WALK_STOP := 0.55
const SYNC_INTERVAL := 1.0 / 20.0
const ARENA_HALF := 47.0
const CAM_SENS := 0.003
const CAM_PITCH_MIN := -1.05
const CAM_PITCH_MAX := 0.45
const CAM_PITCH := -0.35
const RMB_DRAG_THRESHOLD := 6.0
const CAM_DIST_MIN := 4.0
const CAM_DIST_MAX := 14.0
const CAM_DIST := 9.0
## First-person NPC dialogue camera. The eye sits above the resting origin
## (the capsule center rests 0.9 above the ground), nudged toward the NPC,
## and the blend seconds shape the cinematic dive in and the way back out.
const DIALOGUE_EYE_UP := 0.72
const DIALOGUE_EYE_FORWARD := 0.16
const DIALOGUE_FACE_UP := 0.78
## The eye never sits farther than this from the NPC's face, so the talk
## always reads as a close-up even when E was pressed from across the plaza.
const DIALOGUE_MAX_DIST := 2.2
const DIALOGUE_CAM_IN := 0.55
const DIALOGUE_CAM_OUT := 0.45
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
	# Torre Infinita creatures (docs/design/tower-dungeon.md): worn through
	# custom_info "mesh", sized further by TowerData.CREATURE_SCALE.
	"tripo_crypt_brute": {"scene": "res://assets/tower/mobs/crypt_brute/CryptBrute.glb", "clips": "res://assets/tower/mobs/crypt_brute/CryptBrute_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_obsidian_stalker": {"scene": "res://assets/tower/mobs/obsidian_stalker/ObsidianStalker.glb", "clips": "res://assets/tower/mobs/obsidian_stalker/ObsidianStalker_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_ether_fletcher": {"scene": "res://assets/tower/mobs/ether_fletcher/EtherFletcher.glb", "clips": "res://assets/tower/mobs/ether_fletcher/EtherFletcher_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_ash_acolyte": {"scene": "res://assets/tower/mobs/ash_acolyte/AshAcolyte.glb", "clips": "res://assets/tower/mobs/ash_acolyte/AshAcolyte_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_seal_warden": {"scene": "res://assets/tower/mobs/seal_warden/SealWarden.glb", "clips": "res://assets/tower/mobs/seal_warden/SealWarden_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_lumen_monk": {"scene": "res://assets/tower/mobs/lumen_monk/LumenMonk.glb", "clips": "res://assets/tower/mobs/lumen_monk/LumenMonk_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_floor_warden": {"scene": "res://assets/tower/mobs/floor_warden/FloorWarden.glb", "clips": "res://assets/tower/mobs/floor_warden/FloorWarden_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_tower_eye": {"scene": "res://assets/tower/mobs/tower_eye/TowerEye.glb", "clips": "res://assets/tower/mobs/tower_eye/TowerEye_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	# -1500 Netheriel Lower Mines creatures (Floors 1-5, docs/design/netheriel-mobs.md).
	"tripo_mine_goblin": {"scene": "res://assets/tower/mobs/mine_goblin/MineGoblin.glb", "clips": "res://assets/tower/mobs/mine_goblin/MineGoblin_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_mine_raider": {"scene": "res://assets/tower/mobs/mine_raider/MineRaider.glb", "clips": "res://assets/tower/mobs/mine_raider/MineRaider_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_mine_ogre": {"scene": "res://assets/tower/mobs/mine_ogre/MineOgre.glb", "clips": "res://assets/tower/mobs/mine_ogre/MineOgre_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_mine_warchief": {"scene": "res://assets/tower/mobs/mine_warchief/MineWarchief.glb", "clips": "res://assets/tower/mobs/mine_warchief/MineWarchief_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	# -1500 Netheriel Elven Containment Ward (Tier 2).
	"tripo_ward_treant": {"scene": "res://assets/tower/mobs/ward_treant/WardTreant.glb", "clips": "res://assets/tower/mobs/ward_treant/WardTreant_clips.tres", "y": -0.9, "scale": Vector3(2.4, 2.4, 2.4), "height": 2.5, "yaw": -PI / 2.0},
	"tripo_ward_blade": {"scene": "res://assets/tower/mobs/ward_blade/WardBlade.glb", "clips": "res://assets/tower/mobs/ward_blade/WardBlade_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_ward_sentinel": {"scene": "res://assets/tower/mobs/ward_sentinel/WardSentinel.glb", "clips": "res://assets/tower/mobs/ward_sentinel/WardSentinel_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_ward_archer": {"scene": "res://assets/tower/mobs/ward_archer/WardArcher.glb", "clips": "res://assets/tower/mobs/ward_archer/WardArcher_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_ward_hound": {"scene": "res://assets/tower/mobs/ward_hound/WardHound.glb", "clips": "res://assets/tower/mobs/ward_hound/WardHound_clips.tres", "y": -0.9, "scale": Vector3(1.8, 1.8, 1.8), "height": 1.6, "yaw": -PI / 2.0},
	# -1500 Netheriel Construct Forges (Tier 3).
	"tripo_forge_colossus": {"scene": "res://assets/tower/mobs/forge_colossus/ForgeColossus.glb", "clips": "res://assets/tower/mobs/forge_colossus/ForgeColossus_clips.tres", "y": -0.9, "scale": Vector3(2.5, 2.5, 2.5), "height": 2.6, "yaw": -PI / 2.0},
	"tripo_forge_stitched": {"scene": "res://assets/tower/mobs/forge_stitched/ForgeStitched.glb", "clips": "res://assets/tower/mobs/forge_stitched/ForgeStitched_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_forge_artificer": {"scene": "res://assets/tower/mobs/forge_artificer/ForgeArtificer.glb", "clips": "res://assets/tower/mobs/forge_artificer/ForgeArtificer_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_forge_clay_golem": {"scene": "res://assets/tower/mobs/forge_clay_golem/ForgeClayGolem.glb", "clips": "res://assets/tower/mobs/forge_clay_golem/ForgeClayGolem_clips.tres", "y": -0.9, "scale": Vector3(2.3, 2.3, 2.3), "height": 2.3, "yaw": -PI / 2.0},
	# -1500 Netheriel Underdark Breach (Tier 4).
	"tripo_breach_maw": {"scene": "res://assets/tower/mobs/breach_maw/BreachMaw.glb", "clips": "res://assets/tower/mobs/breach_maw/BreachMaw_clips.tres", "y": -0.9, "scale": Vector3(2.5, 2.5, 2.5), "height": 2.6, "yaw": -PI / 2.0},
	"tripo_breach_flayer": {"scene": "res://assets/tower/mobs/breach_flayer/BreachFlayer.glb", "clips": "res://assets/tower/mobs/breach_flayer/BreachFlayer_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_breach_hulk": {"scene": "res://assets/tower/mobs/breach_hulk/BreachHulk.glb", "clips": "res://assets/tower/mobs/breach_hulk/BreachHulk_clips.tres", "y": -0.9, "scale": Vector3(2.35, 2.35, 2.35), "height": 2.4, "yaw": -PI / 2.0},
	# -1500 Netheriel Scroll Vaults (Tier 5).
	"tripo_vault_maw_colossus": {"scene": "res://assets/tower/mobs/vault_maw_colossus/VaultMawColossus.glb", "clips": "res://assets/tower/mobs/vault_maw_colossus/VaultMawColossus_clips.tres", "y": -0.9, "scale": Vector3(2.5, 2.5, 2.5), "height": 2.6, "yaw": -PI / 2.0},
	"tripo_vault_hammerer": {"scene": "res://assets/tower/mobs/vault_hammerer/VaultHammerer.glb", "clips": "res://assets/tower/mobs/vault_hammerer/VaultHammerer_clips.tres", "y": -0.9, "scale": Vector3(2.3, 2.3, 2.3), "height": 2.3, "yaw": -PI / 2.0},
	"tripo_vault_automaton": {"scene": "res://assets/tower/mobs/vault_automaton/VaultAutomaton.glb", "clips": "res://assets/tower/mobs/vault_automaton/VaultAutomaton_clips.tres", "y": -0.9, "scale": Vector3(2.25, 2.25, 2.25), "height": 2.3, "yaw": -PI / 2.0},
	# -1500 Netheriel Mythallar Sanctum (Tier 6).
	"tripo_sanctum_horror": {"scene": "res://assets/tower/mobs/sanctum_horror/SanctumHorror.glb", "clips": "res://assets/tower/mobs/sanctum_horror/SanctumHorror_clips.tres", "y": -0.9, "scale": Vector3(2.6, 2.6, 2.6), "height": 2.6, "yaw": -PI / 2.0},
	"tripo_sanctum_arcanist": {"scene": "res://assets/tower/mobs/sanctum_arcanist/SanctumArcanist.glb", "clips": "res://assets/tower/mobs/sanctum_arcanist/SanctumArcanist_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
	"tripo_sanctum_fiend": {"scene": "res://assets/tower/mobs/sanctum_fiend/SanctumFiend.glb", "clips": "res://assets/tower/mobs/sanctum_fiend/SanctumFiend_clips.tres", "y": -0.9, "scale": Vector3(2.3, 2.3, 2.3), "height": 2.3, "yaw": -PI / 2.0},
	"tripo_sanctum_shade": {"scene": "res://assets/tower/mobs/sanctum_shade/SanctumShade.glb", "clips": "res://assets/tower/mobs/sanctum_shade/SanctumShade_clips.tres", "y": -0.9, "scale": Vector3(2.2, 2.2, 2.2), "height": 2.2, "yaw": -PI / 2.0},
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
const HIT_PAUSE_CRIT := 0.12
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
static var _active_clone_counts: Dictionary = {}

var is_mob := false
var is_clone := false
var clone_owner_id := 0
var _clone_registered := false
var clone_ratio := CloneRules.DEFAULT_RATIO
var clone_until := 0.0
var clone_slot_index := 0
var _clone_echo_key := ""
## Peer id of the last pawn whose hit actually landed. War gold pays this id.
var last_hitter_id := 0
## Peer ids that dealt damage to this mob. Tower and hunt share uses this set.
var tower_hitters := {}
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
var last_input_seq := 0
var remote_target := Vector3.ZERO
var remote_has_target := false
var _net_buf: Dictionary = NetInterp.new_state()
var _csp: Dictionary = NetInterp.new_csp_state()
var _csp_visual_offset := Vector3.ZERO
## Predicted position after the last prediction tick and before it. The node
## itself is drawn between the two, so the owner's view stays smooth at any
## frame rate. `_render_pos` is what this script last wrote into `position`.
var _sim_pos := Vector3.ZERO
var _sim_prev := Vector3.ZERO
var _sim_ready := false
var _render_pos := Vector3.ZERO
## Server: physics ticks simulated since the newest accepted move intent.
var input_age_ticks := 0
var _synced_speed_factor := 1.0
var _pred_jump_at := -10.0
var _net_yaw_override := 0.0
var _net_yaw_override_until := 0.0
var anim: AnimationPlayer
var last_anim_pos := Vector3.ZERO
var _foot_dist := 0.0
var arm: SpringArm3D
var _cam_yaw := 0.0
var _cam_pitch := CAM_PITCH
var _rmb_down := false
var _rmb_dragging := false
var _rmb_press_pos := Vector2.ZERO
## Overhead quest-marker animation clock and rest height.
var _marker_anim_t := 0.0
var _marker_base_y := 0.0
## First-person NPC dialogue camera state (local pawn only) plus the
## cosmetic NPC face-turn tween (remote NPC pawns only).
var _dialogue_cam_on := false
var _dialogue_blend := 0.0
var _dialogue_focus := Vector3.ZERO
var _dialogue_cam: Camera3D
var _dialogue_from := Transform3D.IDENTITY
var _face_tween: Tween
## Cosmetic talk facing: while locked, the NPC keeps looking at the local player.
var _face_lock_on := false
var _face_returning := false
var _face_lock_pos := Vector3.ZERO

## The authoritative engine state (server mutates, clients mirror syncs).
var state := {}
var rng := RandomNumberGenerator.new()
var died_at := -1.0
var last_combat_t := -999.0
var _area_proc_active := false
var _area_proc_rolled := false
var queued_swing := false
## Enemy under the crosshair when the swing was requested, or 0.
var queued_swing_target := 0
var queued_cast_slot := -1
var queued_cast_target := 0
## Horizontal aim, the same yaw W uses. sin/cos of it is the shot direction.
var queued_cast_yaw := PI
## Ground point a left click released, in XZ. Ignored unless the flag is set.
var queued_cast_point := Vector2.ZERO
var queued_cast_has_point := false
## Set by the click, consumed by request_cast before the cast is queued.
var _pending_point := Vector2.ZERO
var _pending_has_point := false
## The point the cast that is resolving right now was released on.
var _cast_point := Vector2.ZERO
var _cast_has_point := false
var queued_jump := false
var air_jumps_used := 0
## Server only: a jump is in the air, so its landing still has to be told
## to the clients.
var _jump_landing_due := false
var accepted_swings := 0
## Seconds until the next stone step. The walk and run clips share one cue.
## The first anim frame only arms the timer, so a spawn far from the origin
## does not count as a step.
var _foot_wait := 0.0
var _foot_armed := false
var _frame_delta := 0.0

## Sticky hard lock (owner id). 0 is nobody. The owning view sets it with a
## left click or Tab, and it stays until a new lock, a clear, death or stealth.
## A headless --scenario= row still reads the forward ray when this is 0.
var target_id := 0
## Golpe repeats at the locked enemy while this is on. With no movement
## key held, the pawn also walks in until the swing can reach.
var auto_attack := false
var _auto_next := 0.0
## True while a chase has started and has not yet reached its stop distance.
var _chase_holding := false
## Kit slot being walked to for one cast. -1 is none. Auto is a separate chase.
var _approach_slot := -1
## Short client-side combat input buffer so presses just before a cooldown or
## brief CC ends fire on the exact frame the slot becomes ready.
var _buffered_slot := -1
var _buffered_until := 0.0
## Server copy of the enemy the owning client is staring at. 0 is nobody.
var face_lock := 0
## True on the scenario client, which has no mouse lock of its own.
var _ray_fallback := false
var _target_marker: Label3D
var _lock_ring: MeshInstance3D
var _hover_ring: MeshInstance3D
## Left click on empty floor. XZ goal, and the floor height the marker sits on.
var _click_goal := Vector2.ZERO
var _click_goal_y := 0.0
var _click_walking := false
var _click_ring: MeshInstance3D
var _lock_tint := Color(-1, -1, -1)
var _hover_tint := Color(-1, -1, -1)
var _aim_indicator: AimIndicator
## Change-detection mirrors (server: last sent; client: last received).
var _flag_mirror := {"stun": false, "freeze": false, "root": false, "polymorph": false, "stealth": false, "sleep": false, "shrink": false}
var _status_mirror: Dictionary = {}
var _vitals_mirror := {"hp": -1, "alive": true, "invuln": false}
## Hundredths of one HP waiting for the next passive tick. Not synced.
var _hp_regen_bank := 0
## Sim clock of the next 1% tick. Negative until this pawn has lived one step.
var _hp_regen_next := -1.0
var _last_mp_sent := -1
var _mob_ai: Dictionary = {}
var _telegraph: AimIndicator.Telegraph
var _telegraph_active := false
var _telegraph_yaw := 0.0
var _telegraph_kind := "sector"
var _telegraph_radius := SkillData.ATTACK_RANGE
var _telegraph_length := 0.0
var _telegraph_duration := MobData.WINDUP_TIME
var _telegraph_pos := Vector3.ZERO
var _mob_next_skill := 0.0

## Visuals.
var _body_pivot: Node3D
var knight: Node3D
var name_tag: Label3D
var class_tag: Label3D
var status_tag: Label3D
var quest_marker_tag: Label3D
var hp_bar_root: Node3D
var hp_bar_fill: MeshInstance3D
var hp_bar_bg: MeshInstance3D
var hp_bar_fill_mesh: QuadMesh
var flash_mesh: MeshInstance3D
var _relic_shine_root: Node3D
var _relic_shine_sphere: MeshInstance3D
var _relic_shine_sphere_mat: StandardMaterial3D
var _relic_shine_crystal: MeshInstance3D
var _relic_shine_beam: MeshInstance3D
var _relic_shine_spin := 0.0
var _spawn_shield_mesh: MeshInstance3D
var collision_shape: CollisionShape3D
var _base_colors: Array = []
var flash_left := 0.0
var _action_anim_left := 0.0
var _action_commit_left := 0.0
var _action_kind := ""
var _swing_variant := 0
var _attack_span := 0.72
var _attack_elapsed := 0.0
var _hit_pause_left := 0.0
var _hit_stop_delay := 0.0
var _hit_stop_pending := 0.0
var _hit_stop_punch := 0.0
var _recoil_offset := Vector3.ZERO
var _travel: Dictionary = {}
var _rig_pitch := 0.0
var _rig_roll := 0.0
var _land_squash := 0.0
var _prev_yaw := 0.0
var _visual_vel := Vector3.ZERO
var _windup_progress := 0.0
var _cam_shake_left := 0.0
var _cam_shake_amp := 0.0
var _cam_pivot: Node3D
var _cam_node: Camera3D
var _cam_target_dist := CAM_DIST
var _cam_smooth_dist := CAM_DIST
var _anim_speed_ema := 0.0
var _move_stop_hold := 0.0
const MOVE_STOP_HYSTERESIS := 0.08
var class_code := "paladin"
## "key=branch,key=branch" locked at register. Empty ships every base effect.
var evolutions := ""
var _zone_ring: MeshInstance3D
var _zone_ring_radius := -1.0
var _zone_kind := ""
var _echo_visuals: Array = []
var eth_relic: Dictionary = {}
var _eth_companion: EthCompanion
## The mesh identity this pawn's body was built from (ClassData.mesh).
var mesh_code := ""
var _char_rig: CharacterRig
var _appearance: Dictionary = CharacterAppearance.defaults()
## Clip names on the body's AnimationPlayer: resolved per mesh, because the
## knight names its clips "Idle"/"Walking_A" and the paladin "idle"/"walk".
var _anim_idle := ""
var _anim_walk := ""
var _anim_run := ""
var _anim_strike := ""
var _anim_hit := ""
var _anim_death := ""
var _anim_jump := ""
## strike, then strike_b, then strike_c. Missing names fall back to strike.
var _anim_strikes: Array[String] = []
## True when the swing waiting on the server came from Auto, so a landed
## melee Golpe may lunge.
var queued_from_auto := false
var _aura_nodes: Dictionary = {}
var _aura_sig := ""
var _hover_next_at := 0.0
var _hover_last_mouse := Vector2(-9999.0, -9999.0)
var _hovered_pawn: CharacterBody3D = null
var _bar_last_frac := -1.0
var _bar_last_bg_vis := false
var _status_tag_sig := ""
var _status_tag_next_at := 0.0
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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			_ray_fallback = true
	owner_id = 1 if str(name) == "preview" else str(name).to_int()
	if not custom_info.is_empty():
		info = custom_info
	elif Game.preview:
		info = {"name": Game.my_name, "faction": Game.my_faction, "class": Game.my_class, "evolutions": Game.my_evolutions}
	else:
		var roster_entry: Variant = Game.players.get(owner_id, Game.npcs.get(owner_id, {}))
		if roster_entry is Dictionary and not (roster_entry as Dictionary).is_empty():
			var merged := info.duplicate(true)
			for k in (roster_entry as Dictionary).keys():
				merged[k] = (roster_entry as Dictionary)[k]
			info = merged
		elif info.is_empty():
			info = {"name": "Player%d" % owner_id, "faction": "aethor", "class": "paladin"}
	if not Game.players_changed.is_connected(_refresh_info):
		Game.players_changed.connect(_refresh_info)
	class_code = SkillData.normalize_class(str(info.get("class", "paladin")))
	evolutions = str(info.get("evolutions", ""))
	is_mob = is_mob or bool(info.get("mob", false)) or str(info.get("faction", "")) == MobData.FACTION
	is_clone = is_clone or bool(info.get("is_clone", false))
	if info.has("clone_owner"):
		clone_owner_id = int(info.get("clone_owner", clone_owner_id))
	if info.has("clone_ratio"):
		clone_ratio = float(info.get("clone_ratio", clone_ratio))
	mesh_code = ClassData.mesh(class_code)
	# A tower creature wears its own body and keeps its class for every rule.
	var worn := str(info.get("mesh", ""))
	if MESH_BODIES.has(worn):
		mesh_code = worn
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
	if bool(info.get("hunt_mob", false)) and is_mob:
		var hhp := maxi(20, int(info.get("hp", 120)))
		state["hp"] = hhp
		state["max_hp"] = hhp
	elif bool(info.get("war_bot", false)) and is_mob:
		var whp := maxi(40, int(info.get("max_hp", 110)))
		state["hp"] = whp
		state["max_hp"] = whp
	elif (Game.tower or bool(info.get("dungeon_mob", false))) and is_mob:
		var floor_n := int(info.get("eff_floor", info.get("floor", 1)))
		var party_n := int(info.get("party_size", 1))
		var mob_hp := TowerData.boss_hp(class_code, floor_n, party_n) if bool(info.get("boss", false)) else TowerData.enemy_hp(class_code, floor_n, party_n)
		state["hp"] = mob_hp
		state["max_hp"] = mob_hp
		var mob_mp := TowerData.enemy_mp(class_code, floor_n)
		state["mp"] = float(mob_mp)
		state["max_mp"] = mob_mp
	elif not is_mob and not is_clone and not _is_bystander():
		eth_relic = Game.pawn_eth_relic(owner_id)
		apply_hero_growth(false)

	_build_body()
	_build_tags()
	_build_overhead_bar()
	_build_flash()
	_build_relic_shine_vfx()
	if not is_mob and not is_clone and not _is_bystander():
		sync_eth_companion()

	# Orbit camera: the solo preview player, and the local player on a client.
	# Dummies never qualify: in preview Game.preview is true for every pawn,
	# and each pawn that passes here builds a camera and fights for
	# cam.current — the last dummy to spawn used to steal the view.
	var has_peer := multiplayer.multiplayer_peer != null
	var local_view := (Game.preview and not is_mob and not is_clone and not _is_bystander()) \
			or (not Game.preview and has_peer and not multiplayer.is_server() and not is_clone and owner_id == multiplayer.get_unique_id())
	if _is_bystander():
		if _is_shopkeeper_npc():
			add_to_group("shopkeeper")
		if CastleLayout.is_castle_npc_id(owner_id) or ZoneRules.is_zone_npc_id(owner_id):
			add_to_group("castle_npcs")
	if Game.tower and not is_mob and not is_clone:
		# The camp is due west of the tower entrance. Look at it.
		_cam_yaw = PI / 2.0
	elif Game.uses_war_castle_relic_rules() and not is_mob and not is_clone:
		# Face inward from the nation's outer base straight through its open gate toward the Relic.
		var my_nat := str(info.get("faction", Game.my_faction))
		if my_nat == "drakhar":
			_cam_yaw = -PI * 0.5
		elif my_nat == "uni":
			_cam_yaw = PI * 0.5
		else:
			_cam_yaw = 0.0
	if local_view:
		arm = SpringArm3D.new()
		_cam_target_dist = CAM_DIST
		_cam_smooth_dist = CAM_DIST
		arm.spring_length = CAM_DIST
		arm.position = Vector3(0, 1.2, 0)
		arm.margin = 0.25
		# Collide only with environment walls/floor/plinth (layer 1), never
		# with other players or mobs (layer 2), so the camera never jumps.
		arm.collision_mask = 1
		add_child(arm)
		arm.add_excluded_object(get_rid())
		_cam_pivot = Node3D.new()
		arm.add_child(_cam_pivot)
		_cam_node = Camera3D.new()
		_cam_pivot.add_child(_cam_node)
		_cam_node.current = true
		_apply_camera_rig()
		_target_marker = Label3D.new()
		_target_marker.text = "▼"
		_target_marker.font_size = 48
		_target_marker.pixel_size = 0.008
		_target_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_target_marker.modulate = Color(1.0, 0.85, 0.3)
		add_child(_target_marker)
		_target_marker.visible = false
		_lock_ring = _make_ring()
		_hover_ring = _make_ring()
		_click_ring = _make_ring()
		_aim_indicator = AimIndicator.new()
		_aim_indicator.setup(self)
		add_child(_aim_indicator)
	last_anim_pos = global_position
	_sync_clone_registry()
	_apply_visual_state()


## The roster can arrive after this pawn spawned on a client. Class is locked
## per connection; a late class notice only rebuilds the placeholder gear.
## NPC identities (custom_info or the npc registry) never change.
func _refresh_info() -> void:
	if Game.preview and custom_info.is_empty() and owner_id == 1:
		evolutions = Game.my_evolutions
	if Game.preview or not custom_info.is_empty():
		return
	var fresh: Variant = Game.players.get(owner_id, Game.npcs.get(owner_id, {}))
	if not (fresh is Dictionary) or (fresh as Dictionary).is_empty():
		return
	var prev_mob := is_mob
	var prev_boss := bool(info.get("boss", false))
	var prev_no_weapon := bool(info.get("no_weapon", false))
	var prev_mesh_path := str(info.get("mesh_path", ""))
	var prev_tfloor := int(info.get("tower_floor", 0))
	var prev_floor := int(info.get("floor", 0))
	var prev_zone := str(info.get("zone_id", ""))
	info = (fresh as Dictionary).duplicate(true)
	if prev_tfloor > 0 and not info.has("tower_floor"):
		info["tower_floor"] = prev_tfloor
	if prev_floor > 0 and not info.has("floor"):
		info["floor"] = prev_floor
	if not prev_zone.is_empty() and not info.has("zone_id"):
		info["zone_id"] = prev_zone
	evolutions = str((fresh as Dictionary).get("evolutions", ""))
	is_mob = is_mob or str((fresh as Dictionary).get("faction", "")) == MobData.FACTION
	if _is_bystander():
		if _is_shopkeeper_npc() and not is_in_group("shopkeeper"):
			add_to_group("shopkeeper")
		if (CastleLayout.is_castle_npc_id(owner_id) or ZoneRules.is_zone_npc_id(owner_id)) and not is_in_group("castle_npcs"):
			add_to_group("castle_npcs")
	var new_class := SkillData.normalize_class(str((fresh as Dictionary).get("class", "paladin")))
	var desired_mesh := ClassData.mesh(new_class)
	var worn := str((fresh as Dictionary).get("mesh", ""))
	if MESH_BODIES.has(worn):
		desired_mesh = worn
	var needs_mesh_swap := desired_mesh != mesh_code or prev_mob != is_mob \
		or prev_boss != bool(info.get("boss", false)) \
		or prev_no_weapon != bool(info.get("no_weapon", false)) \
		or prev_mesh_path != str(info.get("mesh_path", ""))
	class_code = new_class
	if needs_mesh_swap:
		mesh_code = desired_mesh
		_mount_body_mesh()
	else:
		if _is_customizable_hero():
			var next_app := _resolve_appearance()
			if not CharacterAppearance.equals(_appearance, next_app):
				var gender_changed := str(next_app.get("gender", "male")) != str(_appearance.get("gender", "male"))
				_appearance = next_app
				if gender_changed:
					# True male/female class bodies: remount the gender-specific GLB.
					_mount_body_mesh()
				else:
					var body_spec: Dictionary = ClassBodies.resolve(mesh_code, str(_appearance.get("gender", "male")))
					_body_scale = CharacterAppearance.body_scale(body_spec["scale"] as Vector3, _appearance)
					_body_height = CharacterAppearance.visual_height(float(body_spec.get("height", 1.8)), _appearance)
					if knight != null and is_instance_valid(knight):
						knight.scale = _body_scale
					if _char_rig != null and is_instance_valid(_char_rig):
						_char_rig.apply_appearance(_appearance)
						_char_rig.set_all_head_parts_visible_for_cache()
					_apply_gear()
					if _char_rig != null and is_instance_valid(_char_rig):
						_char_rig.set_helmet_hidden(bool(_appearance["hide_helmet"]))
			else:
				_apply_gear()
		else:
			_apply_gear()
	if name_tag != null:
		var base_nm := str(info.get("name", "?"))
		var g_tag := GuildRules.format_tag(str(info.get("guild_tag", "")))
		name_tag.text = ("%s %s" % [g_tag, base_nm]) if not g_tag.is_empty() else base_nm
		name_tag.modulate = Game.nation_color(str(info.get("faction", "aethor")))
		name_tag.position.y = _head_top() + NAME_TAG_DY
	if class_tag != null:
		class_tag.text = _class_tag_text()
		class_tag.position.y = _head_top() + CLASS_TAG_DY
	if status_tag != null:
		status_tag.position.y = _head_top() + STATUS_TAG_DY
	if hp_bar_root != null:
		hp_bar_root.position.y = _head_top() + OVERHEAD_BAR_DY
	_apply_visual_state()


func _exit_tree() -> void:
	_sync_clone_registry(true)
	if Game.players_changed.is_connected(_refresh_info):
		Game.players_changed.disconnect(_refresh_info)
	if Game.quests_changed.is_connected(_refresh_quest_marker):
		Game.quests_changed.disconnect(_refresh_quest_marker)
	if Game.wallet_changed.is_connected(_refresh_quest_marker):
		Game.wallet_changed.disconnect(_refresh_quest_marker)
	if Game.players_changed.is_connected(_refresh_quest_marker):
		Game.players_changed.disconnect(_refresh_quest_marker)
	if Game.progression_changed.is_connected(_refresh_quest_marker):
		Game.progression_changed.disconnect(_refresh_quest_marker)
	# Camera look hides the cursor. Leaving the world (menu, death, disconnect)
	# must show it again even if the button-up never reached this pawn.
	if arm != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## ---------------------------------------------------------------- building --

func _is_customizable_hero() -> bool:
	return (not is_mob) and (not _is_bystander()) and mesh_code in [
		"tripo_paladin", "tripo_warrior", "tripo_assassin",
		"tripo_archer", "tripo_white_mage", "tripo_black_mage",
	]


func _resolve_appearance() -> Dictionary:
	if info.has("appearance") and info["appearance"] is Dictionary:
		return CharacterAppearance.sanitize(info["appearance"])
	if Game.preview and not is_mob and not _is_bystander():
		return CharacterAppearance.sanitize(Game.my_appearance)
	if not Game.preview and multiplayer.multiplayer_peer != null and owner_id == multiplayer.get_unique_id():
		return CharacterAppearance.sanitize(Game.my_appearance)
	return CharacterAppearance.defaults()


func set_helmet_hidden(hidden: bool) -> void:
	_appearance["hide_helmet"] = hidden
	if info.has("appearance") and info["appearance"] is Dictionary:
		var app: Dictionary = (info["appearance"] as Dictionary).duplicate(true)
		app["hide_helmet"] = hidden
		info["appearance"] = app
	if _char_rig != null and is_instance_valid(_char_rig):
		_char_rig.set_helmet_hidden(hidden)


func _build_body() -> void:
	collision_layer = 2
	collision_mask = 3
	# Keep safe_margin well above 32-bit float ULP at elevated Tower/Dungeon Y bands
	# so GodotPhysics3D move_and_slide() never locks horizontally on floor contact.
	safe_margin = 0.02
	collision_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	collision_shape.shape = capsule
	add_child(collision_shape)
	_mount_body_mesh()


func _mount_body_mesh() -> void:
	if _body_pivot == null:
		_body_pivot = Node3D.new()
		_body_pivot.name = "BodyPivot"
		add_child(_body_pivot)
	if knight != null:
		if knight.get_parent() != null:
			knight.get_parent().remove_child(knight)
		knight.free()
		knight = null
	var old_trail := get_node_or_null("WeaponTrail")
	if old_trail != null:
		remove_child(old_trail)
		old_trail.free()
	_base_colors.clear()
	_char_rig = null
	anim = null
	var body: Dictionary
	var custom_mesh_path := str(info.get("mesh_path", ""))
	if DisplayServer.get_name() != "headless" and not custom_mesh_path.is_empty() and ResourceLoader.exists(custom_mesh_path):
		body = {
			"scene": custom_mesh_path,
			"y": -0.9,
			"scale": Vector3.ONE * 1.85,
			"height": 1.85,
			"yaw": 0.0,
		}
	elif _is_customizable_hero():
		_appearance = _resolve_appearance()
		body = ClassBodies.resolve(mesh_code, str(_appearance.get("gender", "male")))
	else:
		body = MESH_BODIES.get(mesh_code, MESH_BODIES["kaykit_knight"])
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
	if _is_customizable_hero():
		_body_scale = CharacterAppearance.body_scale(_body_scale, _appearance)
		_body_height = CharacterAppearance.visual_height(_body_height, _appearance)
	knight.position.y = _body_y
	knight.rotation.y = float(body.get("yaw", 0.0))
	knight.scale = _body_scale
	if (Game.tower or bool(info.get("dungeon_mob", false))) and is_mob:
		var floor_n := int(info.get("eff_floor", info.get("floor", info.get("tower_floor", Game.tower_floor))))
		var grow := TowerData.mob_visual_scale(str(info.get("creature", "")), floor_n, bool(info.get("boss", false)))
		# Mesh only. The capsule above stays radius 0.4 and height 1.8.
		_body_scale *= grow
		_body_height *= grow
		knight.scale = _body_scale
	_body_pivot.add_child(knight)
	# A body made empty-handed gets its sword or shield hung on the hand
	# bone here, before _apply_gear caches the materials: the weapon then
	# fades and flashes with the body. The shopkeeper stands without one.
	if not bool(info.get("no_weapon", false)):
		ClassGear.attach(knight, mesh_code)
	if _is_customizable_hero():
		_char_rig = CharacterRig.attach(knight, mesh_code, _appearance)
		if _char_rig != null:
			_char_rig.set_all_head_parts_visible_for_cache()
	_apply_gear()
	if _char_rig != null:
		_char_rig.set_helmet_hidden(bool(_appearance["hide_helmet"]))
	if DisplayServer.get_name() != "headless" and not Game.autotest:
		var trail := WeaponTrail.new()
		trail.name = "WeaponTrail"
		add_child(trail)
		trail.setup(self)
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
		for clip_name in [
			"hook", "aegis", "blood_pact", "still_field", "sanctum", "blade_storm",
			"charge", "war_stomp", "crushing_leap", "second_wind", "keen_edge", "unbreakable", "crescent_cut",
			"shadow_blink", "vanish", "blinding_powder", "killer_instinct", "adrenaline", "shadow_clones",
			"pinning_shot", "arrow_rain", "backstep_volley", "fade", "explosive_trap", "predator",
			"white_rain", "cure", "bastion", "zeal", "cleanse", "sanctuary",
			"mana_shield", "shrink", "slumber_mist", "dark_bolt", "black_rain", "meteor",
			"cast", "strike_b", "strike_c", "war_cry",
		]:
			if not anim.has_animation(clip_name):
				continue
			var once := anim.get_animation(clip_name)
			if once:
				once.loop_mode = Animation.LOOP_NONE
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
	_anim_strikes = []
	var strike_b := ""
	var strike_c := ""
	for clip_name in anim.get_animation_list():
		var lower := str(clip_name).to_lower()
		if _anim_idle.is_empty() and lower.contains("idle"):
			_anim_idle = str(clip_name)
		elif _anim_walk.is_empty() and (lower.contains("walking") or lower.contains("walk")):
			_anim_walk = str(clip_name)
		elif _anim_run.is_empty() and (lower.contains("running") or lower.contains("run")):
			_anim_run = str(clip_name)
		elif lower == "strike":
			_anim_strike = str(clip_name)
		elif lower == "strike_b":
			strike_b = str(clip_name)
		elif lower == "strike_c":
			strike_c = str(clip_name)
		elif _anim_hit.is_empty() and lower.contains("hit"):
			_anim_hit = str(clip_name)
		elif _anim_death.is_empty() and lower.contains("death"):
			_anim_death = str(clip_name)
		elif _anim_jump.is_empty() and lower.contains("jump"):
			_anim_jump = str(clip_name)
	if not _anim_strike.is_empty():
		_anim_strikes.append(_anim_strike)
	if not strike_b.is_empty():
		_anim_strikes.append(strike_b)
	if not strike_c.is_empty():
		_anim_strikes.append(strike_c)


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
	if bool(info.get("hunt_mob", false)) or bool(info.get("dungeon_mob", false)):
		var mlvl := int(info.get("level", int(info.get("eff_floor", 1))))
		var btag := " [BOSS]" if bool(info.get("boss", false)) else ""
		name_tag.text = "Nv.%d %s%s" % [mlvl, str(info.get("name", "Mob")), btag]
		color = Color(1.0, 0.36, 0.28) if bool(info.get("boss", false)) else Color(1.0, 0.72, 0.42)
	else:
		name_tag.text = str(info.get("name", "Player"))
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.modulate = color
	name_tag.font_size = 48
	name_tag.pixel_size = 0.0085
	name_tag.position = Vector3(0, _head_top() + NAME_TAG_DY, 0)
	name_tag.outline_size = 10
	add_child(name_tag)

	var npc_role := str(info.get("npc_role", ""))
	if npc_role == "quest_giver" or npc_role == "skill_trainer":
		quest_marker_tag = Label3D.new()
		quest_marker_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		quest_marker_tag.font_size = 96
		quest_marker_tag.pixel_size = 0.011
		quest_marker_tag.outline_size = 16
		quest_marker_tag.position = Vector3(0, _head_top() + NAME_TAG_DY + 0.65, 0)
		_marker_base_y = quest_marker_tag.position.y
		add_child(quest_marker_tag)
		if not Game.quests_changed.is_connected(_refresh_quest_marker):
			Game.quests_changed.connect(_refresh_quest_marker)
		if not Game.wallet_changed.is_connected(_refresh_quest_marker):
			Game.wallet_changed.connect(_refresh_quest_marker)
		if not Game.players_changed.is_connected(_refresh_quest_marker):
			Game.players_changed.connect(_refresh_quest_marker)
		if not Game.progression_changed.is_connected(_refresh_quest_marker):
			Game.progression_changed.connect(_refresh_quest_marker)
		_refresh_quest_marker()

	class_tag = Label3D.new()
	class_tag.text = _class_tag_text()
	class_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	class_tag.modulate = Color(1, 1, 1, 0.78)
	class_tag.font_size = 32
	class_tag.pixel_size = 0.008
	class_tag.position = Vector3(0, _head_top() + CLASS_TAG_DY, 0)
	class_tag.outline_size = 8
	add_child(class_tag)

	status_tag = Label3D.new()
	status_tag.text = ""
	status_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_tag.modulate = Color(1.0, 0.92, 0.55)
	status_tag.font_size = 28
	status_tag.pixel_size = 0.0075
	status_tag.position = Vector3(0, _head_top() + STATUS_TAG_DY, 0)
	status_tag.outline_size = 8
	status_tag.visible = false
	add_child(status_tag)
	if not Game.voice_speaking_changed.is_connected(_on_voice_speaking):
		Game.voice_speaking_changed.connect(_on_voice_speaking)
	if Game.voice_peer != null and Game.voice_peer.is_speaking(owner_id):
		_on_voice_speaking(owner_id, true)


## A green glow around the name while this player's voice is on the air.
func _on_voice_speaking(peer_id: int, speaking: bool) -> void:
	if peer_id != owner_id or name_tag == null or not is_instance_valid(name_tag):
		return
	name_tag.outline_modulate = Color(0.3, 1.0, 0.45, 1.0) if speaking else Color(0, 0, 0, 1)
	name_tag.outline_size = 24 if speaking else 10


## The overhead ! / ? bobs and pulses so it reads alive from across the plaza.
func _tick_quest_marker(dt: float) -> void:
	if quest_marker_tag == null or not is_instance_valid(quest_marker_tag) or not quest_marker_tag.visible:
		return
	_marker_anim_t += dt
	var bob := sin(_marker_anim_t * 2.4) * 0.08
	var pulse := 0.78 + 0.22 * (0.5 + 0.5 * sin(_marker_anim_t * 3.2))
	quest_marker_tag.position = Vector3(0.0, _marker_base_y + bob, 0.0)
	var c := quest_marker_tag.modulate
	c.a = pulse
	quest_marker_tag.modulate = c


func _refresh_quest_marker() -> void:
	if quest_marker_tag == null or not is_instance_valid(quest_marker_tag):
		return
	var npc_key := str(info.get("npc_key", ""))
	var npc_role := str(info.get("npc_role", ""))
	if npc_key.is_empty():
		quest_marker_tag.visible = false
		return
	# Hub NPCs carry campaign quests on top of their service role (Guardião
	# da Torre, Arauto da Guerra, Mestre Arcano, Alquimista), and the class
	# masters carry both trainer duties and quests: the strongest marker of
	# the two wins (turn-in > available/repeatable > active).
	var marker := QuestRules.npc_marker_for(npc_key, Game.my_npc_quests, Game.my_level, Game.my_materials)
	if npc_role == "skill_trainer" and SkillProgressionRules.trainer_teaches_class(npc_key, Game.my_class):
		var pending := SkillProgressionRules.pending_trainer_actions(
			Game.my_class, Game.my_learned_skills, Game.my_evolutions, Game.my_skill_level()
		)
		var q_visit := QuestRules.has_active_trainer_quest(Game.my_npc_quests)
		if (pending > 0 or q_visit) and (marker == "" or marker == "active"):
			marker = "available"
	match marker:
		"turnin":
			quest_marker_tag.text = "?"
			quest_marker_tag.modulate = Color(1.0, 0.86, 0.22)
			quest_marker_tag.visible = true
		"available":
			quest_marker_tag.text = "!"
			quest_marker_tag.modulate = Color(1.0, 0.86, 0.22)
			quest_marker_tag.visible = true
		"repeatable":
			quest_marker_tag.text = "!"
			quest_marker_tag.modulate = Color(0.38, 0.82, 1.0)
			quest_marker_tag.visible = true
		"active":
			quest_marker_tag.text = "?"
			quest_marker_tag.modulate = Color(0.76, 0.78, 0.84)
			quest_marker_tag.visible = true
		_:
			quest_marker_tag.visible = false


func _build_overhead_bar() -> void:
	hp_bar_root = Node3D.new()
	hp_bar_root.position = Vector3(0, _head_top() + OVERHEAD_BAR_DY, 0)
	add_child(hp_bar_root)

	hp_bar_bg = MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(0.92, 0.13)
	hp_bar_bg.mesh = bg_mesh
	hp_bar_bg.material_override = _flat(Color(0.05, 0.05, 0.07, 0.92))
	hp_bar_root.add_child(hp_bar_bg)

	hp_bar_fill = MeshInstance3D.new()
	hp_bar_fill_mesh = QuadMesh.new()
	hp_bar_fill_mesh.size = Vector2(0.86, 0.08)
	hp_bar_fill.mesh = hp_bar_fill_mesh
	hp_bar_fill.material_override = _flat(Color(0.85, 0.15, 0.15))
	hp_bar_root.add_child(hp_bar_fill)
	if _is_bystander():
		hp_bar_root.visible = false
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


func _build_relic_shine_vfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_relic_shine_root = Node3D.new()
	_relic_shine_root.name = "RelicCarrierShine"
	_relic_shine_root.visible = false
	add_child(_relic_shine_root)

	# Huge round pulsing golden-ether sphere (~3.0m radius) enveloping the carrier.
	var sphere_m := SphereMesh.new()
	sphere_m.radius = 2.95
	sphere_m.height = 5.9
	sphere_m.radial_segments = 28
	sphere_m.rings = 16
	_relic_shine_sphere_mat = StandardMaterial3D.new()
	_relic_shine_sphere_mat.albedo_color = Color(1.0, 0.84, 0.24, 0.24)
	_relic_shine_sphere_mat.emission_enabled = true
	_relic_shine_sphere_mat.emission = Color(1.0, 0.78, 0.18)
	_relic_shine_sphere_mat.emission_energy_multiplier = 2.8
	_relic_shine_sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_relic_shine_sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_relic_shine_sphere_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_relic_shine_sphere_mat.no_depth_test = false
	_relic_shine_sphere = MeshInstance3D.new()
	_relic_shine_sphere.mesh = sphere_m
	_relic_shine_sphere.material_override = _relic_shine_sphere_mat
	_relic_shine_sphere.position = Vector3(0.0, 0.5, 0.0)
	_relic_shine_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relic_shine_root.add_child(_relic_shine_sphere)

	# Bright ground ring under the huge round shine so the carrier footprint pops.
	var g_ring := TorusMesh.new()
	g_ring.inner_radius = 2.65
	g_ring.outer_radius = 2.95
	g_ring.rings = 36
	g_ring.ring_segments = 8
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color(1.0, 0.90, 0.35, 0.85)
	g_mat.emission_enabled = true
	g_mat.emission = Color(1.0, 0.82, 0.24)
	g_mat.emission_energy_multiplier = 3.5
	g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var g_inst := MeshInstance3D.new()
	g_inst.mesh = g_ring
	g_inst.material_override = g_mat
	g_inst.position = Vector3(0.0, -0.78, 0.0)
	g_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relic_shine_root.add_child(g_inst)

	# Orbiting floating golden relic crystal overhead.
	var cry_m := CylinderMesh.new()
	cry_m.top_radius = 0.05
	cry_m.bottom_radius = 0.48
	cry_m.height = 1.45
	cry_m.radial_segments = 6
	var cry_mat := StandardMaterial3D.new()
	cry_mat.albedo_color = Color(1.0, 0.92, 0.40)
	cry_mat.emission_enabled = true
	cry_mat.emission = Color(1.0, 0.82, 0.22)
	cry_mat.emission_energy_multiplier = 5.5
	_relic_shine_crystal = MeshInstance3D.new()
	_relic_shine_crystal.mesh = cry_m
	_relic_shine_crystal.material_override = cry_mat
	_relic_shine_crystal.position = Vector3(0.0, 3.0, 0.0)
	_relic_shine_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relic_shine_root.add_child(_relic_shine_crystal)

	# Tall vertical sky-beam visible over the inner Main Square walls.
	var beam_m := CylinderMesh.new()
	beam_m.top_radius = 0.40
	beam_m.bottom_radius = 0.65
	beam_m.height = 28.0
	beam_m.radial_segments = 12
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(1.0, 0.86, 0.28, 0.22)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(1.0, 0.82, 0.24)
	beam_mat.emission_energy_multiplier = 3.0
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_relic_shine_beam = MeshInstance3D.new()
	_relic_shine_beam.mesh = beam_m
	_relic_shine_beam.material_override = beam_mat
	_relic_shine_beam.position = Vector3(0.0, 15.0, 0.0)
	_relic_shine_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relic_shine_root.add_child(_relic_shine_beam)

	var shine_light := OmniLight3D.new()
	shine_light.position = Vector3(0.0, 1.4, 0.0)
	shine_light.light_color = Color(1.0, 0.84, 0.30)
	shine_light.omni_range = 16.0
	shine_light.light_energy = 3.2
	_relic_shine_root.add_child(shine_light)

	# Subtle 4s post-respawn invulnerability bubble.
	var sh_m := SphereMesh.new()
	sh_m.radius = 1.15
	sh_m.height = 2.3
	sh_m.radial_segments = 18
	sh_m.rings = 10
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.55, 0.90, 1.0, 0.16)
	sh_mat.emission_enabled = true
	sh_mat.emission = Color(0.45, 0.85, 1.0)
	sh_mat.emission_energy_multiplier = 1.5
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spawn_shield_mesh = MeshInstance3D.new()
	_spawn_shield_mesh.mesh = sh_m
	_spawn_shield_mesh.material_override = sh_mat
	_spawn_shield_mesh.position = Vector3(0.0, 0.15, 0.0)
	_spawn_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spawn_shield_mesh.visible = false
	add_child(_spawn_shield_mesh)


func _tick_relic_shine_and_shield(dt: float) -> void:
	if _relic_shine_root != null:
		var carrying := alive and Game.is_relic_carrier(owner_id)
		_relic_shine_root.visible = carrying
		if carrying:
			_relic_shine_spin += dt
			var pulse := 1.0 + 0.07 * sin(_relic_shine_spin * 4.5)
			if _relic_shine_sphere != null:
				_relic_shine_sphere.scale = Vector3.ONE * pulse
			if _relic_shine_sphere_mat != null:
				_relic_shine_sphere_mat.albedo_color.a = 0.21 + 0.08 * (0.5 + 0.5 * sin(_relic_shine_spin * 4.5))
			if _relic_shine_crystal != null:
				_relic_shine_crystal.rotation.y = _relic_shine_spin * 2.2
				_relic_shine_crystal.position.y = 3.0 + 0.22 * sin(_relic_shine_spin * 3.5)
	if _spawn_shield_mesh != null:
		var show_shield := alive and Game.uses_war_castle_relic_rules() and float(state.get("invuln_until", -1.0)) > Game.clock()
		_spawn_shield_mesh.visible = show_shield


## Server: pack this pawn's full initial state for explicit Game spawn RPCs.
func build_spawn_spec() -> Dictionary:
	var now := Game.sim_clock
	var flags := StatusEffects.flags(state["statuses"], now)
	var active := StatusEffects.visible_statuses(state["statuses"], now)
	return {
		"id": owner_id,
		"pos": position,
		"yaw": rotation.y,
		"is_mob": is_mob,
		"is_clone": is_clone,
		"clone_owner_id": clone_owner_id,
		"clone_ratio": clone_ratio,
		"clone_until": clone_until,
		"info": info.duplicate(true),
		"hp": float(state["hp"]),
		"mp": float(state["mp"]),
		"max_hp": int(state["max_hp"]),
		"max_mp": int(state["max_mp"]),
		"alive": alive,
		"invuln_until": float(state["invuln_until"]),
		"flags": flags,
		"statuses": active,
		"telegraph_active": _telegraph_active,
		"telegraph_yaw": _telegraph_yaw,
		"sprint": sprint_intent,
		"eth_relic": eth_relic.duplicate(true),
		"server_t": now,
	}


## Client: initialize this pawn from the server's explicit spawn spec so it
## never appears at (0, 0, 0) or with fallback class visuals.
func apply_spawn_spec(spec: Dictionary) -> void:
	var pos: Vector3 = spec.get("pos", position)
	var yaw := float(spec.get("yaw", rotation.y))
	var sprint := bool(spec.get("sprint", false))
	var server_t := float(spec.get("server_t", Game.net_server_clock()))
	position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	remote_target = pos
	remote_has_target = true
	_remote_sprint = sprint
	NetInterp.push(_net_buf, server_t, pos, yaw, Vector3.ZERO, sprint, true, Time.get_ticks_msec() * 0.001)
	_csp = NetInterp.new_csp_state()
	NetInterp.reconcile_csp(_csp, pos, pos, 0, 0, true, false)
	_csp_visual_offset = Vector3.ZERO
	_sim_pos = pos
	_sim_prev = pos
	_render_pos = pos
	_sim_ready = true
	var spec_info_v: Variant = spec.get("info", {})
	if spec_info_v is Dictionary and not (spec_info_v as Dictionary).is_empty():
		var sd: Dictionary = spec_info_v
		for k in sd.keys():
			info[k] = sd[k]
	last_anim_pos = global_position
	_foot_dist = 0.0
	_foot_armed = false
	_refresh_info()
	apply_sync_vitals(
		float(spec.get("hp", state["hp"])),
		float(spec.get("mp", state["mp"])),
		bool(spec.get("alive", true)),
		float(spec.get("invuln_until", -1.0)),
		int(spec.get("max_hp", state["max_hp"])),
		int(spec.get("max_mp", state["max_mp"])),
	)
	var flags: Variant = spec.get("flags", {})
	if flags is Dictionary:
		apply_sync_status(flags as Dictionary)
	var active: Variant = spec.get("statuses", {})
	if active is Dictionary:
		apply_sync_statuses(active as Dictionary)
	if spec.has("eth_relic") and not is_mob and not is_clone and not _is_bystander():
		eth_relic = EthRelicRules.sanitize_relic(spec.get("eth_relic", {}))
		sync_eth_companion()
	_set_telegraph(bool(spec.get("telegraph_active", false)), float(spec.get("telegraph_yaw", 0.0)))
	_apply_camera_rig()
	_apply_visual_state()


func _uses_csp() -> bool:
	return arm != null and not Game.preview and not Game.is_server and not is_mob and not is_clone and not _is_bystander()


## World calls this as it sends a move intent, before this tick's prediction.
func record_predicted_input(seq: int) -> void:
	if _uses_csp():
		NetInterp.record_csp_sample(_csp, seq)


## Anything that moved the node outside prediction (spawn, zone travel, a
## teleport) becomes the new predicted position.
func _csp_adopt_external_move() -> void:
	if _sim_ready and position.distance_squared_to(_render_pos) <= 0.000001:
		return
	_sim_pos = position
	_sim_prev = position
	_render_pos = position
	_sim_ready = true
	_csp_visual_offset = Vector3.ZERO
	last_anim_pos = global_position
	NetInterp.reset_csp_history(_csp)


## Reset transient client movement/targeting state after a zone or dungeon floor
## transition so stale click-walk goals or CSP offsets never stall the player.
func on_zone_teleported(dest: Vector3) -> void:
	position = dest
	velocity = Vector3.ZERO
	intent = Vector2.ZERO
	_clear_click_walk()
	_clear_approach()
	clear_lock()
	_sim_pos = dest
	_sim_prev = dest
	_render_pos = dest
	_sim_ready = true
	_csp_visual_offset = Vector3.ZERO
	last_anim_pos = global_position
	NetInterp.reset_csp_history(_csp)


## Client: accept a batched snapshot or explicit teleport snap from Game.
func apply_net_state(server_t: float, pos: Vector3, yaw: float, vel: Vector3, sprint: bool, snap: bool, travel_kind: String = "", ack_seq: int = 0, ack_age: int = 0) -> void:
	var prev_pos := position
	remote_target = pos
	remote_has_target = true
	_remote_sprint = sprint
	var snapped := NetInterp.push(_net_buf, server_t, pos, yaw, vel, sprint, snap, Time.get_ticks_msec() * 0.001)
	if _uses_csp():
		_csp_adopt_external_move()
		var is_moving := steer_intent().length() > 0.01 or Vector2(velocity.x, velocity.z).length() > 0.2
		var rec := NetInterp.reconcile_csp(_csp, _sim_pos, pos, ack_seq, ack_age, snap, is_moving)
		if bool(rec["snapped"]):
			_sim_pos = rec["pos"]
			_sim_prev = _sim_pos
			position = _sim_pos
			_render_pos = _sim_pos
			velocity = Vector3.ZERO if snap else vel
			if snap:
				rotation.y = yaw
			if not travel_kind.is_empty():
				_start_travel(prev_pos, pos, travel_kind)
			last_anim_pos = global_position
			_anim_speed_ema = 0.0
			_move_stop_hold = 0.0
			_foot_dist = 0.0
			_foot_wait = 0.25
			_csp_visual_offset = Vector3.ZERO
			_apply_camera_rig()
		elif bool(rec["corrected"]):
			# The drawn position stays where it is: the visual error took the
			# opposite of the nudge and fades out over the next frames.
			var nudge: Vector3 = rec["delta"]
			_sim_pos += nudge
			_sim_prev += nudge
			last_anim_pos += nudge
		return
	if snapped:
		position = pos
		rotation.y = yaw
		if not travel_kind.is_empty():
			_start_travel(prev_pos, pos, travel_kind)
		last_anim_pos = global_position
		_anim_speed_ema = 0.0
		_move_stop_hold = 0.0
		_foot_dist = 0.0
		_foot_wait = 0.25
		_apply_camera_rig()
	if Game.tower and not Game.is_server and arm == null:
		var y_floor := TowerData.floor_from_y(pos.y)
		var cur_floor := int(info.get("tower_floor", info.get("floor", 0)))
		var should_show := y_floor == Game.tower_floor
		if cur_floor != y_floor or visible != should_show:
			info["tower_floor"] = y_floor
			_apply_visual_state()


func apply_tower_floor_update(floor_n: int) -> void:
	info["tower_floor"] = maxi(1, floor_n)
	_apply_visual_state()


func _resolved_tower_floor() -> int:
	var tagged := int(info.get("tower_floor", info.get("floor", 0)))
	if Game.tower:
		if tagged <= 0 or absf(position.y - TowerData.floor_y(tagged)) > 50.0:
			var from_y := TowerData.floor_from_y(position.y)
			info["tower_floor"] = from_y
			return from_y
	return maxi(1, tagged)


func _start_travel(from_pos: Vector3, to_pos: Vector3, kind: String) -> void:
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	var state_tr := BattleMotion.create_travel(from_pos, to_pos, kind)
	if bool(state_tr.get("active", false)):
		_travel = state_tr
		if kind == "leap" and arm != null:
			_trigger_shake(0.22)


## ------------------------------------------------------------------- frame --

func _process(delta: float) -> void:
	if Game.is_server and multiplayer.is_server():
		return
	if not visible and arm == null:
		return
	var dt := minf(delta, 0.1)
	if Game.preview:
		_tick_camera_visuals(dt)
		return
	if _uses_csp():
		_csp_visual_offset = NetInterp.decay_csp_error(_csp, dt)
		_csp_adopt_external_move()
		var frac := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		position = _sim_prev.lerp(_sim_pos, frac) + _csp_visual_offset
		_render_pos = position
	elif bool(_net_buf.get("has", false)):
		var delay := NetInterp.recommended_delay(_net_buf, NetInterp.REMOTE_DELAY)
		var sample := NetInterp.sample(_net_buf, Game.net_server_clock() - delay, dt, _stand_floor_y() + 0.9, _arena_half_extent())
		position = sample["pos"]
		var want_yaw := float(sample["yaw"])
		if arm == null and Game.clock() < _net_yaw_override_until:
			want_yaw = lerp_angle(want_yaw, _net_yaw_override, 0.65)
		rotation.y = want_yaw
		if bool(sample.get("snapped", false)):
			last_anim_pos = global_position
			_anim_speed_ema = 0.0
			_move_stop_hold = 0.0
			_foot_dist = 0.0
	_tick_camera_visuals(dt)
	if not _uses_csp():
		_frame_delta = dt
		_update_anim()
	if _telegraph != null and _telegraph.visible:
		_telegraph.global_position = Vector3(position.x, AimIndicator.floor_ground_y(position.y), position.z)
		_telegraph.rotation = Vector3(0.0, _telegraph_yaw, 0.0)


func _physics_process(delta: float) -> void:
	var capped := minf(delta, 0.1)
	if arm != null:
		_tick_input_buffer()
		_tick_auto_attack()
	if Game.preview:
		# Solo preview: this pawn is its own authority and runs the same
		# steps the server would, with the sync sends turned into no-ops.
		_local_step(capped)
		_frame_delta = capped
		_update_anim()
	elif Game.is_server and multiplayer.is_server():
		return
	elif _uses_csp():
		# Prediction runs from the predicted position, not from the drawn one.
		_csp_adopt_external_move()
		position = _sim_pos
		NetInterp.begin_csp_tick(_csp, _sim_pos)
		_sim_prev = _sim_pos
		_client_predict_step(capped)
		_sim_pos = position
		_render_pos = position
		_frame_delta = capped
		_update_anim()
	if arm != null:
		_tick_approach()
	if DisplayServer.get_name() == "headless":
		return
	if not visible and arm == null:
		return
	_apply_camera_rig()
	if _dialogue_cam_on:
		_hold_dialogue_camera()
	_face_overhead_bar()
	_update_overhead_scale()
	_update_overhead_bar()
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
		_telegraph.global_position = Vector3(position.x, AimIndicator.floor_ground_y(position.y), position.z)
		_telegraph.rotation = Vector3(0.0, _telegraph_yaw, 0.0)
	_refresh_zone_ring()
	_refresh_echoes()


## Owning client local movement & jump prediction (reconciled against server
## snapshots via NetInterp.reconcile_csp). Zero damage or combat prediction.
func _client_predict_step(capped: float) -> void:
	if not alive:
		velocity = Vector3.ZERO
		queued_jump = false
		return
	velocity.y -= JumpRules.GRAVITY * capped
	if Game.tower_hold or Game.c_phase == "encerrada":
		queued_jump = false
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_catch_floor()
		return
	if queued_jump:
		queued_jump = false
		var grounded := is_on_floor()
		var cc_blocked := bool(_flag_mirror.get("stun", false)) or bool(_flag_mirror.get("freeze", false)) \
			or bool(_flag_mirror.get("root", false)) or bool(_flag_mirror.get("sleep", false)) \
			or bool(_flag_mirror.get("polymorph", false))
		if JumpRules.can_jump(alive, Game.c_phase != "encerrada", cc_blocked, grounded, air_jumps_used):
			velocity.y = JumpRules.JUMP_IMPULSE
			air_jumps_used = JumpRules.air_jumps_after(grounded, air_jumps_used)
			_pred_jump_at = Game.clock()
			_play_jump_anim(grounded)
	var can_move_local := not bool(_flag_mirror.get("stun", false)) and not bool(_flag_mirror.get("freeze", false)) \
		and not bool(_flag_mirror.get("root", false)) and not bool(_flag_mirror.get("sleep", false))
	var factor := _synced_speed_factor if can_move_local else 0.0
	if factor <= 0.0:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_catch_floor()
	else:
		var carrying := Game.is_relic_carrier(owner_id)
		var sprint_mult := 1.0 if carrying else (SPRINT_MULT if _read_sprint() else 1.0)
		var carry_mult := Game.carrier_speed_mult(owner_id)
		_apply_motion(steer_intent(), factor * sprint_mult * carry_mult, capped)
	_turn_toward_lock(capped)
	if is_on_floor():
		air_jumps_used = 0
		_cut_jump_anim()


## Preview parity: gravity, jump, motion and the full combat/status/respawn
## machinery, resolved locally. Every pawn runs this for itself — the local
## player and the dummies — so the solo bench behaves like a one-peer server.
func _local_step(capped: float) -> void:
	if Game.tower_hold:
		if alive:
			velocity.x = 0.0
			velocity.z = 0.0
			velocity.y -= JumpRules.GRAVITY * capped
			move_and_slide()
			_catch_floor()
		return
	var now := Game.clock()
	if alive:
		velocity.y -= JumpRules.GRAVITY * capped
		if _is_bystander():
			_apply_motion(Vector2.ZERO, 1.0, capped)
			if is_on_floor():
				air_jumps_used = 0
			_server_status_step(capped, now)
			_apply_visual_state()
			_update_overhead_bar()
			return
		if not is_mob and not is_clone and queued_jump:
			queued_jump = false
			var jump_grounded := is_on_floor()
			if JumpRules.can_jump(true, true, false, jump_grounded, air_jumps_used):
				velocity.y = JumpRules.JUMP_IMPULSE
				air_jumps_used = JumpRules.air_jumps_after(jump_grounded, air_jumps_used)
				_play_jump_anim(jump_grounded)
		if is_mob:
			_mob_ai_step(now, true)
		elif is_clone:
			_clone_ai_step(now, true)
		var carrying := Game.is_relic_carrier(owner_id)
		var factor := StatusEffects.speed_factor(state["statuses"], now)
		# Sprint rides on top of every status factor; dummies, clones, and relic carriers never sprint.
		var sprint_mult := SPRINT_MULT if (not is_mob and not is_clone and not carrying and _read_sprint()) else 1.0
		var steer := intent if (is_mob or is_clone) else steer_intent()
		# Same Predator rule as the server step: a cap under 1 m/s breaks
		# as soon as you steer. The walk branch clamps instead.
		var move_cap := -1.0
		var statuses: Dictionary = state["statuses"]
		if carrying and statuses.has("stealth"):
			statuses.erase("stealth")
			_sync_status_flags(now)
		if not is_mob and not is_clone and StatusEffects.has(statuses, "stealth", now):
			var stealth_entry: Dictionary = statuses["stealth"]
			if stealth_entry.has("move_cap"):
				move_cap = float(stealth_entry["move_cap"])
		if move_cap >= 0.0 and move_cap < 1.0 and steer.length() > 0.2:
			statuses.erase("stealth")
			move_cap = -1.0
			_sync_status_flags(now)
		var speed_mult := maxf(factor, 0.0) * sprint_mult * Game.carrier_speed_mult(owner_id)
		if move_cap >= 1.0 and speed_mult > 0.0:
			speed_mult = minf(speed_mult, move_cap / SPEED)
		_apply_motion(steer, speed_mult, capped)
		if not is_mob and not is_clone:
			_turn_toward_lock(capped)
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
	var dt := minf(delta, 0.1)
	_tick_quest_marker(dt)
	_tick_relic_shine_and_shield(dt)
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - dt)
		if flash_left <= 0.0:
			flash_mesh.visible = false
	if _hit_stop_delay > 0.0:
		_hit_stop_delay = maxf(0.0, _hit_stop_delay - dt)
		if _hit_stop_delay <= 0.0 and _hit_stop_pending > 0.0:
			_hit_pause_left = maxf(_hit_pause_left, _hit_stop_pending)
			_hit_stop_pending = 0.0
			if arm != null and _hit_stop_punch > 0.0:
				_trigger_shake(_hit_stop_punch)
			_hit_stop_punch = 0.0
	if _hit_pause_left > 0.0:
		_hit_pause_left = maxf(0.0, _hit_pause_left - dt)
	else:
		if _action_anim_left > 0.0:
			_action_anim_left = maxf(0.0, _action_anim_left - dt)
			if _action_kind == "attack":
				_attack_elapsed += dt
			if _action_anim_left <= 0.0:
				_action_kind = ""
		if _action_commit_left > 0.0:
			_action_commit_left = maxf(0.0, _action_commit_left - dt)
	if _recoil_offset.length_squared() > 0.0001:
		_recoil_offset = _recoil_offset.move_toward(Vector3.ZERO, RECOIL_RECOVER * dt)
	if _land_squash > 0.0001:
		_land_squash = maxf(0.0, _land_squash - 1.1 * dt)
	if _body_pivot != null:
		var travel_off := Vector3.ZERO
		var travel_arc_y := 0.0
		var travel_lean := 0.0
		var was_travel := bool(_travel.get("active", false))
		if was_travel:
			var tr := BattleMotion.sample_travel(_travel, dt)
			travel_off = (tr["offset"] as Vector3).rotated(Vector3.UP, -rotation.y)
			travel_arc_y = float(tr["arc_y"])
			travel_lean = float(tr["lean"])
			if not bool(tr["active"]) and str(_travel.get("kind", "")) == "leap":
				_land_squash = maxf(_land_squash, 0.18)
		var atk_imp := Vector3.ZERO
		if _action_kind == "attack" and _action_anim_left > 0.0 and _attack_span > 0.05:
			atk_imp = BattleMotion.attack_body_impulse(_swing_variant, _attack_elapsed / _attack_span)
		_body_pivot.position = Vector3(
			_recoil_offset.x + travel_off.x,
			travel_arc_y,
			_recoil_offset.z + travel_off.z + atk_imp.z,
		)
		var local_v := _visual_vel.rotated(Vector3.UP, -rotation.y)
		var dyaw := wrapf(rotation.y - _prev_yaw, -PI, PI)
		var yaw_rate := dyaw / maxf(dt, 0.008)
		_prev_yaw = rotation.y
		var want_tilt := Vector2.ZERO
		if alive and not _is_bystander():
			want_tilt = BattleMotion.compute_rig_tilt(
				Vector2(local_v.x, local_v.z),
				yaw_rate,
				_sprinting_now(),
				_windup_progress if _telegraph_active else 0.0,
			)
		var tilt_blend := 1.0 - exp(-14.0 * dt)
		_rig_pitch = lerpf(_rig_pitch, want_tilt.x + travel_lean, tilt_blend)
		_rig_roll = lerpf(_rig_roll, want_tilt.y, tilt_blend)
		# Castle NPCs keep a cosmetic yaw: talk lock looks at the player,
		# otherwise the pivot holds its last facing instead of snapping home.
		var face_yaw := atk_imp.y
		if _is_bystander() or _face_lock_on or _face_returning:
			face_yaw = _npc_face_yaw(dt)
		_body_pivot.rotation = Vector3(_rig_pitch + atk_imp.x, face_yaw, _rig_roll)
		var sq := _land_squash
		_body_pivot.scale = Vector3(1.0 + sq * 0.45, 1.0 - sq, 1.0 + sq * 0.45)
	if arm != null:
		arm.spring_length = lerpf(arm.spring_length, _cam_target_dist, 1.0 - exp(-14.0 * dt))
	_refresh_status_tag()


func _tick_camera_visuals(dt: float) -> void:
	if arm == null:
		return
	_apply_camera_rig()
	if _cam_node == null:
		return
	var hit_len := arm.get_hit_length()
	if hit_len <= 0.05:
		hit_len = arm.spring_length
	if hit_len < _cam_smooth_dist:
		# Never clip through walls: pull inward briskly.
		_cam_smooth_dist = lerpf(_cam_smooth_dist, hit_len, 1.0 - exp(-30.0 * dt))
		if _cam_smooth_dist > hit_len:
			_cam_smooth_dist = hit_len
	else:
		# Ease camera pull-out after wall occlusion so it never snaps violently.
		_cam_smooth_dist = lerpf(_cam_smooth_dist, hit_len, 1.0 - exp(-9.0 * dt))
	var shake_x := 0.0
	var shake_y := 0.0
	if _cam_shake_left > 0.0:
		_cam_shake_left = maxf(0.0, _cam_shake_left - dt)
		var decay := _cam_shake_left / 0.16
		shake_x = randf_range(-_cam_shake_amp, _cam_shake_amp) * decay
		shake_y = randf_range(-_cam_shake_amp, _cam_shake_amp) * decay
	_cam_node.position = Vector3(shake_x, shake_y, _cam_smooth_dist - hit_len)
	_tick_dialogue_camera(dt)


## --- First-person NPC dialogue camera --------------------------------------

## The local pawn enters the cinematic NPC view: a dedicated eye-level camera
## takes over the viewport, blending from the orbit rig pose to a framing of
## the NPC's face while the body hides. The pawn's own SpringArm rig is left
## untouched, so leaving the talk snaps straight back to the exact orbit.
func start_dialogue_camera(npc_pos: Vector3) -> void:
	_dialogue_focus = npc_pos + Vector3.UP * DIALOGUE_FACE_UP
	if _dialogue_cam == null:
		_dialogue_cam = Camera3D.new()
		_dialogue_cam.fov = 72.0
		_dialogue_cam.top_level = true
		add_child(_dialogue_cam)
	_dialogue_cam.top_level = true
	_dialogue_from = _cam_node.global_transform if _cam_node != null else global_transform
	_dialogue_blend = 0.0
	_dialogue_cam_on = true
	if _cam_node != null:
		_cam_node.current = false
	_dialogue_cam.current = true
	_dialogue_cam.make_current()
	set_local_body_hidden(true)


func stop_dialogue_camera() -> void:
	if not _dialogue_cam_on and _dialogue_blend <= 0.0:
		return
	_dialogue_cam_on = false
	if _dialogue_cam != null:
		_dialogue_cam.current = false
		_dialogue_cam.visible = false
	if _cam_node != null:
		_cam_node.current = true
	set_local_body_hidden(false)


## The first-person body, its floating Eth companion and the hit-flash shell
## would block the dialogue framing, so the local pawn hides them for the talk.
func set_local_body_hidden(hidden: bool) -> void:
	if _body_pivot != null:
		_body_pivot.visible = not hidden
	if knight != null:
		knight.visible = not hidden
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.visible = not hidden
	if flash_mesh != null and is_instance_valid(flash_mesh):
		flash_mesh.visible = false if hidden else flash_mesh.visible


## Keep the talk camera current and the local body hidden. Physics and the
## visual pass can otherwise hand the viewport back to the orbit rig.
func _hold_dialogue_camera() -> void:
	if _cam_node != null:
		_cam_node.current = false
	if _dialogue_cam != null:
		_dialogue_cam.visible = true
		_dialogue_cam.current = true
	set_local_body_hidden(true)


## Blends the dedicated dialogue camera between the captured orbit pose and
## the eye-level framing. Runs after the rig tick so the hand-back on close
## eases into the exact orbit the player had.
func _tick_dialogue_camera(dt: float) -> void:
	if _dialogue_cam == null:
		return
	if _dialogue_cam_on:
		_dialogue_blend = minf(1.0, _dialogue_blend + dt / DIALOGUE_CAM_IN)
		var w := ease(_dialogue_blend, 0.35)
		_dialogue_cam.global_transform = _dialogue_from.interpolate_with(_dialogue_pose(), w)
		_hold_dialogue_camera()
	elif _dialogue_blend > 0.0:
		_dialogue_blend = maxf(0.0, _dialogue_blend - dt / DIALOGUE_CAM_OUT)
		if _dialogue_blend <= 0.0:
			_dialogue_cam.visible = false
			return
		var pose := _dialogue_pose()
		_dialogue_cam.global_transform = pose.interpolate_with(_dialogue_from, 1.0 - ease(_dialogue_blend, 0.35))


## Eye-level transform looking at the NPC's face and upper torso. When the
## player opened the talk from farther away, the eye slides in along the
## line to the NPC so the framing stays an intimate close-up.
func _dialogue_pose() -> Transform3D:
	var head := global_position + Vector3.UP * DIALOGUE_EYE_UP
	var flat := _dialogue_focus - head
	flat.y = 0.0
	var d := flat.length()
	var fwd := flat.normalized() if d > 0.05 else (Vector3.FORWARD.rotated(Vector3.UP, rotation.y))
	var eye := head + fwd * DIALOGUE_EYE_FORWARD
	if d > DIALOGUE_MAX_DIST:
		eye = _dialogue_focus - fwd * DIALOGUE_MAX_DIST
		eye.y = head.y
	var look := _dialogue_focus
	# Aim between the face and the chest so tall bosses still frame well.
	look.y = lerpf(head.y, _dialogue_focus.y, 0.72)
	var basis := Basis.looking_at(look - eye, Vector3.UP)
	return Transform3D(basis, eye)


## Cosmetic, client-side only: an NPC pawn turns its body to face the local
## player for the talk and returns to its post orientation afterwards. The
## pawn's own rotation (set at spawn, mirrored by syncs) is never touched.
func npc_face_toward(world_pos: Vector3) -> void:
	if _body_pivot == null:
		return
	_kill_face_tween()
	_face_lock_on = true
	_face_returning = false
	_face_lock_pos = world_pos


func npc_face_reset() -> void:
	if _body_pivot == null:
		return
	_kill_face_tween()
	_face_lock_on = false
	_face_returning = true


## Castle NPC meshes face +X. Yaw `atan2(dx, dz) - PI/2` turns that face
## toward the look target. Spawn uses the same offset.
func _npc_face_yaw(dt: float) -> float:
	var current := _body_pivot.rotation.y if _body_pivot != null else 0.0
	var want := current
	if _face_lock_on:
		var flat := _face_lock_pos - global_position
		flat.y = 0.0
		if flat.length() >= 0.05:
			want = wrapf(atan2(flat.x, flat.z) - PI * 0.5 - rotation.y, -PI, PI)
	elif _face_returning:
		want = 0.0
	else:
		return current
	var blend := 1.0 - exp(-12.0 * dt)
	var next := lerp_angle(current, want, blend)
	if _face_returning and absf(wrapf(next, -PI, PI)) < 0.01:
		_face_returning = false
		return 0.0
	return next


func _kill_face_tween() -> void:
	if _face_tween != null and _face_tween.is_valid():
		_face_tween.kill()
	_face_tween = null


func _read_keys() -> Vector2:
	if Game.dialogue_active:
		return Vector2.ZERO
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
	if Game.preview or _uses_csp():
		return not is_mob and _read_sprint()
	if multiplayer.multiplayer_peer != null and multiplayer.is_server():
		return sprint_intent
	return _remote_sprint


## Keys turned by the camera yaw. At yaw 0, W is still world -Z.
func camera_intent() -> Vector2:
	var keys := _read_keys()
	var world := Vector3(keys.x, 0.0, keys.y).rotated(Vector3.UP, _cam_yaw)
	return Vector2(world.x, world.z)


## Surface the capsule stands on. Floor 1 is y=0; each climb adds FLOOR_Y_GAP.
## A stale tag must not win over a body that is already on a higher floor,
## and a fall through that floor still catches there instead of at y=0.9.
func _stand_floor_y() -> float:
	if Game.is_mmorpg_active():
		var zid := ""
		var tfloor := 1
		var dpvp := false
		if typeof(info) == TYPE_DICTIONARY:
			zid = str(info.get("zone_id", ""))
			tfloor = maxi(1, int(info.get("tower_floor", info.get("floor", 1))))
			dpvp = bool(info.get("dungeon_pvp", false))
		if zid.is_empty():
			zid = ZoneRules.zone_for_y(position.y)
		if DungeonRules.is_dungeon_zone(zid):
			var expected_y := DungeonRules.band_y(zid, dpvp, tfloor)
			if absf(position.y - expected_y) > 50.0:
				var dec := DungeonRules.decode_y(position.y)
				if bool(dec.get("ok", false)):
					return DungeonRules.band_y(str(dec["dungeon_id"]), bool(dec["pvp"]), int(dec["floor"]))
			return expected_y
		if zid == "tower":
			var from_y := maxi(1, int(floor((position.y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
			var floor_n := maxi(tfloor, from_y) if position.y >= TowerData.floor_y(tfloor) - 0.2 else tfloor
			return TowerData.floor_y(floor_n)
		return ZoneRules.zone_y(zid, tfloor, dpvp)
	if not Game.tower:
		return 0.0
	var tagged := maxi(1, Game.tower_floor)
	if typeof(info) == TYPE_DICTIONARY:
		var from_info := int(info.get("tower_floor", info.get("floor", 0)))
		if from_info > 0:
			tagged = from_info
	var from_y := maxi(1, int(floor((position.y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
	var floor_n := tagged
	if position.y >= TowerData.floor_y(tagged) - 0.2:
		floor_n = maxi(tagged, from_y)
	return TowerData.floor_y(floor_n)


func _catch_floor() -> void:
	var stand := _stand_floor_y() + 0.9
	if position.y < stand:
		position.y = stand
		if velocity.y < 0.0:
			velocity.y = 0.0


func _arena_half_extent() -> float:
	if Game.uses_war_castle_relic_rules():
		return WarCastleLayout.OUTER_HALF_EXTENT - 2.0
	return ARENA_HALF


func _apply_motion(dir2: Vector2, speed_mult: float, delta: float = 0.016) -> void:
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	var desired_xz := Vector2(dir.x, dir.z) * SPEED * speed_mult
	var next_xz := BattleMotion.step_ground_velocity(Vector2(velocity.x, velocity.z), desired_xz, delta, is_on_floor())
	# The vertical component is gravity-and-jump territory; keep it.
	velocity = Vector3(next_xz.x, velocity.y, next_xz.y)
	if dir.length() > 0.01 and _enemy_to_face() == null:
		# Movement records yaw so facing (sin, cos) is the travel direction.
		# A locked enemy keeps that yaw for the stare instead.
		var want_yaw := atan2(dir.x, dir.z)
		var turn_rate := BattleMotion.MOB_TURN_RATE if is_mob else BattleMotion.FREE_TURN_RATE
		rotation.y = BattleMotion.step_facing_yaw(rotation.y, want_yaw, delta, turn_rate)
	move_and_slide()
	var half_ext := _arena_half_extent()
	position.x = clampf(position.x, -half_ext, half_ext)
	position.z = clampf(position.z, -half_ext, half_ext)
	_catch_floor()


func _update_anim() -> void:
	if anim == null or not alive:
		_anim_speed_ema = 0.0
		_move_stop_hold = 0.0
		return
	var dx := global_position.x - last_anim_pos.x
	var dz := global_position.z - last_anim_pos.z
	var horiz := sqrt(dx * dx + dz * dz)
	var dt := maxf(_frame_delta, 0.001)
	var pos_speed := horiz / dt
	_visual_vel = Vector3(dx / dt, 0.0, dz / dt)
	last_anim_pos = global_position
	var is_srv := multiplayer.multiplayer_peer != null and multiplayer.is_server()
	var raw_speed := pos_speed
	if not Game.preview and not is_srv and not _uses_csp() and bool(_net_buf.get("has", false)):
		var net_vel: Vector3 = _net_buf.get("latest_vel", Vector3.ZERO)
		var net_speed := Vector2(net_vel.x, net_vel.z).length()
		if net_speed > 0.35:
			raw_speed = maxf(pos_speed, net_speed * 0.85)
	_anim_speed_ema = lerpf(_anim_speed_ema, raw_speed, 1.0 - exp(-18.0 * dt))
	var local_steering := (Game.preview or _uses_csp()) and steer_intent().length() > 0.05
	if _anim_speed_ema > 0.35 or local_steering:
		_move_stop_hold = MOVE_STOP_HYSTERESIS
	elif _move_stop_hold > 0.0:
		_move_stop_hold = maxf(0.0, _move_stop_hold - dt)
	var horiz_speed := _anim_speed_ema
	if _hit_pause_left > 0.0:
		anim.speed_scale = 0.05
		return
	if _action_anim_left > 0.0:
		if BattleMotion.can_cancel_action_for_move(_action_kind, _action_commit_left, horiz_speed):
			_action_anim_left = 0.0
			_action_commit_left = 0.0
			_action_kind = ""
		else:
			anim.speed_scale = _action_anim_speed
			_foot_dist = 0.0
			return
	var grounded := is_on_floor() if (Game.preview or is_srv or _uses_csp()) \
		else (global_position.y <= _stand_floor_y() + 1.08 and (_anim_jump.is_empty() or anim.current_animation != _anim_jump))
	var loco := {"state": "idle", "speed_scale": 1.0}
	if not _is_bystander() and (horiz_speed > 0.35 or (_move_stop_hold > 0.0 and horiz_speed > 0.12)):
		loco = BattleMotion.locomotion_state(maxf(horiz_speed, 0.4), _sprinting_now(), is_mob, not _anim_run.is_empty())
	var state_name := str(loco["state"])
	var moving := state_name != "idle"
	var running := state_name == "run"
	var clip := _anim_idle
	if running:
		clip = _anim_run
	elif moving:
		clip = _anim_walk
	anim.speed_scale = float(loco["speed_scale"])
	if _foot_wait > 0.0:
		_foot_wait = maxf(0.0, _foot_wait - _frame_delta)
	if moving and grounded and _foot_armed:
		_foot_dist += horiz
		var stride := 3.2 if running else 2.8
		if _foot_wait <= 0.0 and _foot_dist >= stride:
			_foot_dist = 0.0
			_foot_wait = 0.26 if running else 0.36
			AudioDirector.play_pawn("footstep", self)
	else:
		_foot_dist = 0.0
	_foot_armed = true
	if not clip.is_empty() and anim.current_animation != clip:
		anim.play(clip, CLIP_BLEND)


func _clip_length(clip: String) -> float:
	if anim == null or not anim.has_animation(clip):
		return 0.0
	var animation := anim.get_animation(clip)
	return animation.length if animation else 0.0


func _play_action_anim(clip: String, duration: float, speed: float = 1.0, kind: String = "attack", commit: float = -1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	_action_anim_left = duration
	_action_commit_left = duration if commit < 0.0 else minf(duration, commit)
	_action_kind = kind
	_action_anim_speed = speed
	anim.speed_scale = speed
	if anim.current_animation == clip:
		# The same action again (a second swing, an air jump): start over.
		anim.stop()
		anim.play(clip)
	else:
		anim.play(clip, CLIP_BLEND)


## An accepted cast. A body that has a clip named for the skill plays that
## clip for its own length. Paladin and Warrior skills use that name. The
## Golpe stays the strike, and a class whose body has no such clip stays
## on the strike.
func _play_cast_anim(slot: int, fx_ctx: Dictionary = {}) -> void:
	var skill := _skill(slot)
	var key := str(skill.get("key", ""))
	var is_ult := FxLibrary.is_ultimate(key)
	var pitch := 0.82 if is_ult else 1.0
	AudioDirector.play_pawn(AudioDirector.cast_cue(class_code, key), self, pitch)
	var ctx := fx_ctx.duplicate()
	if not ctx.has("evolution"):
		ctx["evolution"] = str(skill.get("evolution", ""))
	if not ctx.has("radius") and skill.has("radius"):
		ctx["radius"] = float(skill.get("radius", 0.0))
	var cf := str(ctx.get("caster_faction", info.get("faction", "")))
	if not cf.is_empty():
		ctx["hostile"] = not Game.are_allies(cf, Game.my_faction)
	if not Game.is_server and not Game.preview and arm == null and ctx.has("target_pos"):
		var tp: Vector3 = ctx["target_pos"]
		var flat := Vector2(tp.x - position.x, tp.z - position.z)
		if flat.length() > 0.05:
			rotation.y = atan2(flat.x, flat.y)
	FxLibrary.spawn_cast(get_tree(), key, global_position, rotation.y, ctx)
	if is_ult:
		# Heavier audio layer plus the cinematic beat for the viewer.
		AudioDirector.play_pawn(AudioDirector.cast_cue(class_code, key), self, 0.55, 3.0)
		Hitstop.trigger(0.12)
		ScreenFx.flash(FxLibrary.color_for_key(key))
	var clip_key := key
	if key == "unbreakable" and anim != null and not anim.has_animation(key) and anim.has_animation("crescent_cut"):
		clip_key = "crescent_cut"
	var anim_override := str(skill.get("anim", ""))
	if anim != null and not anim_override.is_empty() and anim.has_animation(anim_override):
		var ov_len := _clip_length(anim_override)
		var ov_span := 1.15 if anim_override == "war_cry" else (0.82 if anim_override == "strike_b" else 0.58)
		_play_action_anim(anim_override, ov_span, ov_len / ov_span if ov_len > 0.05 else 1.0, "skill", BattleMotion.skill_commit(ov_span, is_ult))
		return
	if anim != null and not clip_key.is_empty() and anim.has_animation(clip_key):
		var length := _clip_length(clip_key)
		var span := maxf(length, 0.28)
		_play_action_anim(clip_key, span, 1.0, "skill", BattleMotion.skill_commit(span, is_ult))
		return
	if anim != null and is_mob and anim.has_animation("cast"):
		var cast_len := _clip_length("cast")
		var cast_span := 0.85
		_play_action_anim("cast", cast_span, cast_len / cast_span if cast_len > 0.05 else 1.0, "skill", BattleMotion.skill_commit(cast_span, is_ult))
		return
	_play_attack_anim(posmod(slot, AttackVariants.COUNT), true)


## The Golpe's cosmetic arc, one plane per variant. The archer gets a bow
## string snap instead of a blade arc.
func _play_swing_fx(variant: int, swing_yaw: float = NAN) -> void:
	var yaw := rotation.y if is_nan(swing_yaw) else swing_yaw
	if _has_mob_kit():
		FxLibrary.slash_arc(get_tree(), global_position, yaw, MobKits.slash_tint(_creature_code()), posmod(variant, 2))
		return
	var tint := FxLibrary.color_for_class(class_code)
	if class_code == "white_mage" or class_code == "black_mage":
		FxLibrary.staff_flash(get_tree(), global_position, yaw, tint, posmod(variant, AttackVariants.COUNT))
		return
	if not AttackVariants.cycles(class_code):
		return
	if class_code == "archer":
		FxLibrary.bow_flash(get_tree(), global_position, yaw, tint, posmod(variant, AttackVariants.COUNT))
		return
	FxLibrary.slash_arc(get_tree(), global_position, yaw, tint, posmod(variant, AttackVariants.COUNT))


func _play_attack_anim(variant: int = 0, as_skill: bool = false) -> void:
	# `variant` is the clip index. A class that does not cycle stays on strike.
	var has_mob_kit := _has_mob_kit()
	var index := posmod(variant, maxi(1, _anim_strikes.size())) if has_mob_kit else (0 if not AttackVariants.cycles(class_code) else posmod(variant, AttackVariants.COUNT))
	if not as_skill:
		_swing_variant = index
		var audio_code := _creature_code() if has_mob_kit else class_code
		AudioDirector.play_pawn(AudioDirector.golpe_cue(audio_code, index), self, 0.9 + float(index) * 0.08)
	var clip := _anim_strike
	if index < _anim_strikes.size():
		clip = _anim_strikes[index]
	var timing := BattleMotion.attack_timing("warrior" if has_mob_kit else class_code, index)
	var span := float(timing["span"])
	var commit := float(timing["commit"])
	var kind := "skill" if as_skill else "attack"
	if not as_skill:
		_attack_span = span
		_attack_elapsed = 0.0
	if not clip.is_empty():
		var length := _clip_length(clip)
		_play_action_anim(clip, span, length / span if length > 0.05 else 1.0, kind, commit)
		return
	var fallback := "2H_Melee_Attack_Slice" if class_code == "warrior" else "1H_Melee_Attack_Slice_Diagonal"
	_play_action_anim(fallback, 0.36, 1.0, kind, 0.24)


func _queue_melee_hit_stop(variant: int, hit_ids: Array, crits: Array, killeds: Array) -> void:
	if hit_ids.is_empty():
		return
	if not _has_mob_kit() and (class_code == "archer" or class_code == "white_mage" or class_code == "black_mage"):
		return
	var has_crit := false
	for c in crits:
		if bool(c):
			has_crit = true
			break
	var has_kill := false
	for k in killeds:
		if bool(k):
			has_kill = true
			break
	_hit_stop_delay = BattleMotion.HIT_STOP_IMPACT_DELAY
	_hit_stop_pending = BattleMotion.hit_stop_duration(variant, has_crit, has_kill)
	var step := posmod(variant, AttackVariants.COUNT)
	_hit_stop_punch = 0.095 if (has_crit or has_kill) else (0.075 if step == 2 else 0.045)


func _play_death_anim() -> void:
	AudioDirector.play_pawn("death", self)
	if arm != null:
		AudioDirector.dip()
	if _anim_death.is_empty():
		return
	var length := _clip_length(_anim_death)
	_play_action_anim(_anim_death, maxf(length, 0.2), 1.0, "death", maxf(length, 0.2))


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
		_action_commit_left = airtime
		_action_kind = "jump"
		_action_anim_speed = (length - from) / airtime
		anim.speed_scale = _action_anim_speed
		return
	_play_action_anim(_anim_jump, airtime, length / airtime if length > 0.05 else 1.0, "jump", airtime)


## The landing edge: cut the jump clip the frame the pawn is back on the
## floor, so locomotion owns the pose immediately instead of holding the
## air frame for the rest of the timed window.
func _cut_jump_anim() -> void:
	if _action_anim_left <= 0.0 or _anim_jump.is_empty() or anim == null:
		return
	if anim.current_animation == _anim_jump:
		_action_anim_left = 0.0
		_action_commit_left = 0.0
		_action_kind = ""
		_land_squash = maxf(_land_squash, 0.13)


func _trigger_shake(amplitude: float) -> void:
	if arm == null:
		return
	_cam_shake_left = 0.16
	_cam_shake_amp = maxf(_cam_shake_amp, amplitude)


## ------------------------------------------------------- server authority --

func _server_move_step(capped: float, now: float, phase: String) -> void:
	var statuses: Dictionary = state["statuses"]
	# One more tick simulated with the current intent. The owning client uses
	# this with `last_input_seq` to line a snapshot up with its prediction.
	input_age_ticks = mini(input_age_ticks + 1, 250)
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
			Game.broadcast_pawn_jump(owner_id, grounded)
			_jump_landing_due = true
	var carrying := Game.is_relic_carrier(owner_id)
	if carrying and statuses.has("stealth"):
		statuses.erase("stealth")
		_sync_status_flags(now)
	var factor := StatusEffects.speed_factor(statuses, now)
	var move_cap := -1.0
	if StatusEffects.has(statuses, "stealth", now):
		var stealth_entry: Dictionary = statuses["stealth"]
		if stealth_entry.has("move_cap"):
			move_cap = float(stealth_entry["move_cap"])
	# Predator's base line breaks as soon as you steer. The walk branch
	# clamps speed instead, so a slow step stays invisible.
	if move_cap >= 0.0 and move_cap < 1.0 and intent.length() > 0.2:
		statuses.erase("stealth")
		move_cap = -1.0
		_sync_status_flags(now)
	if phase == "encerrada" or factor <= 0.0:
		# Frozen steering still falls: keep gravity moving the pawn.
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_catch_floor()
	else:
		var sprint_mult := 1.0 if carrying else (SPRINT_MULT if sprint_intent else 1.0)
		var speed_mult := factor * sprint_mult * Game.carrier_speed_mult(owner_id)
		if move_cap >= 1.0 and speed_mult > 0.0:
			speed_mult = minf(speed_mult, move_cap / SPEED)
		_apply_motion(intent, speed_mult, capped)
	if not is_mob and not is_clone:
		_turn_toward_lock(capped)
	if is_on_floor():
		air_jumps_used = 0
		if _jump_landing_due:
			_jump_landing_due = false
			Game.broadcast_pawn_land(owner_id)


func _server_swing_step(now: float, phase_running: bool) -> void:
	if not queued_swing:
		return
	queued_swing = false
	var from_auto := queued_from_auto
	queued_from_auto = false
	var swing_target := queued_swing_target
	queued_swing_target = 0
	var next_cast: Dictionary = state["next_cast"]
	if not CombatRules.can_accept(now, float(next_cast.get(0, 0.0)), alive, phase_running):
		return
	var statuses: Dictionary = state["statuses"]
	if not StatusEffects.can_act(statuses, now):
		return
	var released := StatusEffects.release_on_action(statuses)
	if bool(released.get("broke", false)):
		state["stealth_exit"] = str(released.get("exit", ""))
		state["stealth_exit_stun"] = float(released.get("exit_stun", 0.0))
	var swing_damage := SkillData.ATTACK_DAMAGE
	var swing_cooldown := SkillData.ATTACK_COOLDOWN
	if is_mob:
		swing_damage = MobData.STRIKE_DAMAGE
		swing_cooldown = MobData.STRIKE_COOLDOWN
		if bool(info.get("hunt_mob", false)):
			var is_boss_h := bool(info.get("boss", false))
			swing_damage = maxi(1, int(info.get("strike", MobData.STRIKE_DAMAGE)))
			swing_cooldown = TowerData.BOSS_STRIKE_COOLDOWN if is_boss_h else MobData.STRIKE_COOLDOWN
		elif Game.tower or bool(info.get("dungeon_mob", false)):
			var floor_n := int(info.get("eff_floor", info.get("floor", Game.tower_floor)))
			var is_boss := bool(info.get("boss", false))
			swing_damage = TowerData.boss_strike(floor_n) if is_boss else TowerData.enemy_strike(floor_n)
			swing_cooldown = TowerData.boss_strike_cooldown(floor_n) if is_boss else TowerData.STRIKE_COOLDOWN
	elif is_clone:
		swing_damage = CloneRules.scale_damage(tower_outgoing(swing_damage), clone_ratio)
	else:
		swing_damage = tower_outgoing(swing_damage)
	# A marked enemy past the shot is not a cast. Drop it before the
	# cooldown, so Auto can keep walking to the 16 m stop and fire there.
	# An unlocked swing still leaves on the facing.
	var mob_melee := _has_mob_kit()
	if not mob_melee and (class_code == "white_mage" or class_code == "black_mage"):
		var marked := _pawn_by_id(swing_target)
		if marked != null and marked.alive and _is_enemy(marked):
			var away := Vector2(marked.position.x - position.x, marked.position.z - position.z).length()
			if away > SkillData.BASIC_ARROW_RANGE:
				return
		elif from_auto:
			return
	elif from_auto and swing_target > 0:
		var auto_foe := _pawn_by_id(swing_target)
		if auto_foe == null or not auto_foe.alive or not _is_enemy(auto_foe):
			return
		var auto_dist := Vector2(auto_foe.position.x - position.x, auto_foe.position.z - position.z).length()
		var in_melee := AimRules.in_skill_range(auto_dist, SkillData.ATTACK_RANGE)
		var in_arrow := not mob_melee and AimRules.basic_attack_mode(class_code, auto_dist) == "arrow"
		if not in_melee and not in_arrow:
			return
	next_cast[0] = now + swing_cooldown
	var swings_before := accepted_swings
	_note_cast(0, float(next_cast[0]))
	if not Game.preview:
		accepted_swings += 1
	var variant := AttackVariants.variant_for_swing("warrior" if mob_melee else class_code, swings_before)
	# A mage's Golpe is a school bolt at every distance, including point
	# blank. An old ground-cast point must not steal the aim: with a marked
	# enemy inside the shot the bolt tracks them, otherwise it flies on the
	# facing and can miss.
	if not mob_melee and (class_code == "white_mage" or class_code == "black_mage"):
		_cast_has_point = false
		queued_cast_yaw = rotation.y
		var bolt := SkillData.basic_bolt(class_code)
		bolt["variant"] = variant
		_spawn_projectile(bolt, now, swing_target)
		_present_swing(variant, [], {}, [], [], [])
		_clear_stealth_exit()
		return
	# The arc stays frontal. Turn toward the enemy under the crosshair when
	# that enemy is already inside Golpe reach, so the swing meets them.
	var faced := _pawn_by_id(swing_target)
	if faced != null and faced.alive and _is_enemy(faced):
		var face := Vector2(faced.position.x - position.x, faced.position.z - position.z)
		if AimRules.in_skill_range(face.length(), SkillData.ATTACK_RANGE):
			rotation.y = atan2(face.x, face.y)
		# The archer's Golpe between melee reach and the longest arrow
		# leaves the ground: the same 25 physical fly at the marked enemy
		# instead of the arc (basic-arrow addendum). The flight sweep, the
		# walls and the plinth are the same as every other arrow.
		if not mob_melee and AimRules.basic_attack_mode(class_code, face.length()) == "arrow":
			var arrow := SkillData.basic_arrow()
			if Game.tower and is_mob:
				arrow["damage"] = Vector2i(swing_damage, swing_damage)
			_spawn_projectile(arrow, now, faced.owner_id)
			_present_swing(variant, [], {}, [], [], [])
			_clear_stealth_exit()
			return

	var targets: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not _is_enemy(other):
			continue
		targets.append({
			"id": other.owner_id,
			"pos": other.position,
			"faction": "__hostile",
			"alive": other.alive and not other._is_bystander(),
			"invuln": now < float(other.state.get("invuln_until", -1.0)),
		})
	var hit_ids: Array = CombatRules.resolve(owner_id, position, rotation.y, "__self", targets)
	var hps := {}
	var results: Array = []
	var lunge_at := Vector3.ZERO
	var lunge := false
	for hit_id in hit_ids:
		var target_pawn := _pawn_by_id(int(hit_id))
		if target_pawn == null:
			results.append({})
			continue
		if _echo_in_reach(target_pawn, position, SkillData.ATTACK_RANGE):
			results.append({})
			continue
		var chance := _eth_crit_bonus()
		var mult := 1.5 if chance > 0.0 else 1.0
		if chance > 0.0:
			mult += _eth_crit_mult_bonus()
		if str(state.get("stealth_exit", "")) == "crit":
			chance = 1.0
			mult = maxf(mult, 1.5 + _eth_crit_mult_bonus())
		var result: Dictionary = SkillEngine.damage(
			rng, statuses, owner_id, target_pawn.state,
			swing_damage, "physical", now, true, chance, mult)
		if str(state.get("stealth_exit", "")) == "stun" and int(result.get("dealt", 0)) >= 1:
			StatusEffects.apply(target_pawn.state["statuses"], "stun", now, float(state.get("stealth_exit_stun", 2.0)))
			target_pawn._sync_status_flags(now)
		_pay_on_hit(owner_id, target_pawn, result, now)
		hps[int(hit_id)] = int(target_pawn.state["hp"])
		results.append(result)
		if not lunge and from_auto and AttackVariants.lunges(class_code) and int(result.get("dealt", 0)) >= 1:
			lunge = true
			lunge_at = target_pawn.position
		if Game.preview:
			target_pawn.flash_left = 0.12
			target_pawn.flash_mesh.visible = true
		# The swing's own blood rides on sync_swing, so this hit does not bleed twice.
		target_pawn.after_damage(str(info.get("name", "?")), result, owner_id, position, "physical", false)
	if lunge:
		_lunge_toward(lunge_at)
	var flags := AttackVariants.hit_flags(results)
	_present_swing(variant, hit_ids, hps, flags["bleeds"], flags["crits"], flags["killeds"])
	_clear_stealth_exit()
	_sync_vitals(now)


func _present_swing(variant: int, hit_ids: Array, hps: Dictionary, bleeds: Array, crits: Array, killeds: Array) -> void:
	if Game.preview:
		if _has_mob_kit() or (class_code != "white_mage" and class_code != "black_mage"):
			AimIndicator.spawn_swing_flash(get_tree(), position, rotation.y)
		_play_attack_anim(variant)
		_play_swing_fx(variant, rotation.y)
		_queue_melee_hit_stop(variant, hit_ids, crits, killeds)
		_spill_blood(hit_ids, bleeds, crits, killeds)
		if owner_id == 1 and not hit_ids.is_empty():
			Game.notify_combat_skill_used(1, 1)
		return
	Game.broadcast_pawn_swing(owner_id, hit_ids, hps, position, rotation.y, variant, bleeds, crits, killeds)
	if not is_mob and not hit_ids.is_empty() and Game.is_server and multiplayer.is_server():
		Game.notify_combat_skill_used(owner_id, 1)


func _spill_blood(hit_ids: Array, bleeds: Array, crits: Array, killeds: Array) -> void:
	var i := 0
	for hit_id in hit_ids:
		var bleed := i < bleeds.size() and bool(bleeds[i])
		var crit := i < crits.size() and bool(crits[i])
		var killed := i < killeds.size() and bool(killeds[i])
		i += 1
		if not bleed and not killed:
			continue
		var victim := _pawn_by_id(int(hit_id))
		if victim == null:
			continue
		FxLibrary.spawn_hit(get_tree(), victim.global_position, crit, killed)
		BloodFx.spurt(get_tree(), victim.global_position, victim.global_position - global_position, crit, killed)


func _lunge_toward(target: Vector3) -> void:
	var flat := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var dist := flat.length()
	if dist < 0.2:
		return
	var step := minf(AttackVariants.LUNGE_DIST, maxf(0.0, dist - 1.2))
	if step < 0.01:
		return
	var next := position + flat.normalized() * step
	if Vector2(next.x, next.z).length() < 3.4:
		return
	var prev := position
	var half_ext := _arena_half_extent()
	position.x = clampf(next.x, -half_ext, half_ext)
	position.z = clampf(next.z, -half_ext, half_ext)
	_start_travel(prev, position, "lunge")
	_note_position("lunge")


func _server_cast_step(now: float, phase_running: bool) -> void:
	if queued_cast_slot < 0:
		return
	var slot := queued_cast_slot
	var target_id := queued_cast_target
	var has_point := queued_cast_has_point
	var point := queued_cast_point
	queued_cast_slot = -1
	queued_cast_has_point = false
	var skill := _skill(slot)
	if skill.is_empty() or not bool(skill.get("active", false)):
		return
	var reason := SkillEngine.can_cast(_gated_caster(state), skill, slot, now, phase_running)
	if not reason.is_empty():
		return
	var delivery := str(skill.get("delivery", "instant"))
	var kind := str(skill.get("target", "self"))
	# A click on the ground is the center. Out of range spends nothing.
	# Projectiles fly along the camera yaw and may miss. A body skill with
	# nobody under the crosshair is refused before it spends MP.
	if AimShapes.places_on_ground(skill) and has_point:
		var aimed_flat := Vector2(point.x - position.x, point.y - position.z)
		if not AimRules.in_skill_range(aimed_flat.length(), float(skill.get("range", 0.0))):
			return
	elif delivery != "projectile" and (kind == "enemy" or kind == "dash"):
		var target_pawn := _pawn_by_id(target_id)
		if target_pawn == null or not target_pawn.alive:
			return
		if not _is_enemy(target_pawn):
			return
		var flat := Vector2(target_pawn.position.x - position.x, target_pawn.position.z - position.z)
		if not AimRules.in_skill_range(flat.length(), float(skill.get("range", 0.0))):
			return
	elif kind == "ally":
		queued_cast_target = _resolve_ally_id(target_id, float(skill.get("range", 0.0)))
	var fx_ctx := {
		"origin": position,
		"evolution": str(skill.get("evolution", "")),
		"radius": float(skill.get("radius", 0.0)),
		"caster_faction": str(info.get("faction", "")),
	}
	if has_point:
		fx_ctx["target_pos"] = Vector3(point.x, position.y, point.y)
		fx_ctx["has_target"] = true
	else:
		var fx_target := _pawn_by_id(queued_cast_target if kind == "ally" else target_id)
		if fx_target != null and fx_target != self:
			fx_ctx["target_pos"] = fx_target.position
			fx_ctx["has_target"] = true
	# The ultimate costs ETH Shards from the bag. A cast the bag cannot pay
	# is refused before it spends anything. Mobs and clones never pay.
	var shard_cost := 0 if (is_mob or is_clone) else int(skill.get("shards", 0))
	if shard_cost > 0 and Game.shards_of(owner_id) < shard_cost:
		return
	SkillEngine.commit(state, skill, slot, now)
	if shard_cost > 0:
		Game.spend_shards(owner_id, shard_cost)
	# Align body facing with the cast target or ground point so animations and
	# projectiles always launch along the pawn's visual front.
	if has_point:
		var face_pt := Vector2(point.x - position.x, point.y - position.z)
		if face_pt.length() > 0.05:
			rotation.y = atan2(face_pt.x, face_pt.y)
	elif target_id > 0:
		var face_target := _pawn_by_id(queued_cast_target if kind == "ally" else target_id)
		if face_target != null and face_target != self and face_target.alive:
			var face_vec := Vector2(face_target.position.x - position.x, face_target.position.z - position.z)
			if face_vec.length() > 0.05:
				rotation.y = atan2(face_vec.x, face_vec.y)
	elif delivery == "projectile":
		rotation.y = queued_cast_yaw
	_cast_has_point = has_point
	_cast_point = point
	_resolve_skill(skill, now)
	_cast_has_point = false
	if not is_clone and CloneRules.should_mirror_skill(str(skill.get("key", ""))):
		_mirror_skill_to_clones(slot, skill, target_id, has_point, point, now)
	_clear_stealth_exit()
	_sync_vitals(now)
	_sync_status_flags(now)
	_note_cast(slot, float((state["next_cast"] as Dictionary).get(slot, 0.0)))
	# An accepted cast plays on every screen. A Paladin or Warrior skill
	# plays the clip of its own name. The Golpe stays the strike, and
	# every other class stays on the strike.
	if Game.preview:
		_play_cast_anim(slot, fx_ctx)
		if owner_id == 1:
			Game.notify_combat_skill_used(1, slot)
	else:
		Game.broadcast_pawn_cast_anim(owner_id, slot, fx_ctx)
		if not is_mob and Game.is_server and multiplayer.is_server():
			Game.notify_combat_skill_used(owner_id, slot)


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
			if other == self or not other.alive or not _is_enemy(other):
				continue
			if Vector2(other.position.x - position.x, other.position.z - position.z).length() <= float(skill["radius"]):
				StatusEffects.apply(other.state["statuses"], "provoke", now, float(skill["provoke"]), {"by": owner_id})
				other._sync_status_flags(now)
		return
	if key == "guardian":
		StatusEffects.apply(statuses, "guardian", now, float(skill["guardian"]))
		_trigger_eth_buff_proc(self, now)
		return
	if key == "parry" or key == "sidestep":
		StatusEffects.apply(statuses, "stance", now, StatusEffects.STANCE_WINDOW)
		_trigger_eth_buff_proc(self, now)
		return
	if key == "revitalize":
		StatusEffects.apply(statuses, "regen", now, float(skill["regen_time"]),
			{"amount": int(round(float(skill["regen"]) * float(state["max_hp"]))), "interval": 1.0})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "quickstep":
		StatusEffects.apply(statuses, "haste", now, float(skill["buff_time"]), {"value": float(skill["haste"])})
		StatusEffects.apply(statuses, "evasion", now, float(skill["buff_time"]), {"value": float(skill["evasion"])})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "hide" or key == "camouflage":
		if Game.carrier_blocks_stealth(owner_id):
			return
		StatusEffects.apply(statuses, "stealth", now, float(skill["stealth"]),
			{"break_on_damage": bool(skill.get("stealth_break_on_damage", true))})
		return
	if key == "mana_draw":
		var pct := SkillEngine.roll_int(rng, skill["mana_restore"])
		var restored := SkillEngine.restore_mp(state, int(round(float(state["max_mp"]) * float(pct) / 100.0)))
		if restored > 0:
			_emit_hit_event(owner_id, {"mp_restore": restored, "attacker_id": owner_id, "direct": false})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "mana_shield":
		StatusEffects.apply(statuses, "mana_shield", now, float(skill["mana_shield_time"]), {
			"rate": float(skill["mana_shield"]),
			"cost": float(skill.get("mana_shield_cost", 1.0)),
		})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "remedy" or key == "cure":
		var healed := _pawn_by_id(queued_cast_target)
		if healed != null:
			var healed_amt := SkillEngine.roll_int(rng, skill["heal"])
			var got := SkillEngine.heal(healed.state, healed_amt)
			healed._sync_vitals(now)
			if got > 0:
				healed._emit_hit_event(owner_id, {"heal": got, "attacker_id": owner_id, "direct": false})
			_trigger_eth_buff_proc(healed, now)
			if skill.has("heal_radius"):
				_heal_allies_near(healed, float(skill["heal_radius"]), healed_amt, now)
		return
	if key == "magic_shield":
		var shielded := _pawn_by_id(queued_cast_target)
		if shielded != null:
			StatusEffects.apply(shielded.state["statuses"], "absorb", now, float(skill["absorb_time"]),
				{"pool": float(skill["absorb"])})
			shielded._sync_status_flags(now)
			_trigger_eth_buff_proc(shielded, now)
		return
	if key == "bless":
		var blessed := _pawn_by_id(queued_cast_target)
		if blessed != null:
			StatusEffects.apply(blessed.state["statuses"], "bless", now, float(skill["bless"]))
			blessed._sync_status_flags(now)
			_trigger_eth_buff_proc(blessed, now)
		return
	if key == "regeneration":
		var regen_target := _pawn_by_id(queued_cast_target)
		if regen_target != null:
			StatusEffects.apply(regen_target.state["statuses"], "hot", now, float(skill["hot_time"]),
				{"amount": int(skill["hot"]), "interval": float(skill["hot_interval"])})
			regen_target._sync_status_flags(now)
			_trigger_eth_buff_proc(regen_target, now)
		return
	if key == "aegis":
		StatusEffects.apply(statuses, "aegis", now, float(skill["aegis_time"]), {
			"charges": float(skill["aegis_charges"]),
			"ratio": float(skill["aegis"]),
			"reflect": float(skill.get("aegis_reflect", 0.0)),
			"reflect_ready": float(skill.get("aegis_reflect", 0.0)) > 0.0,
		})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "blood_pact":
		StatusEffects.apply(statuses, "leech", now, float(skill["leech_time"]), {"ratio": float(skill["leech"])})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "sanctum":
		StatusEffects.apply(statuses, "skill_ward", now, float(skill["skill_ward_time"]), {"charges": float(skill["skill_ward"])})
		StatusEffects.apply(statuses, "absorb", now, float(skill["absorb_time"]), {"pool": float(skill["absorb"])})
		_trigger_eth_buff_proc(self, now)
		return
	if key == "blade_storm":
		StatusEffects.apply(statuses, "blade_storm", now, float(skill["pulse_time"]), {
			"radius": float(skill["radius"]),
			"amount": float(skill["pulse"]),
			"dtype": str(skill.get("damage_type", "physical")),
			"interval": float(skill.get("pulse_interval", 1.0)),
		})
		return
	if key == "still_field":
		_hit_enemies_in_radius(skill, float(skill["radius"]), now)
		_mark_area(position, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		return
	if _resolve_extra(skill, now):
		return

	# Enemy skills: projectiles fly, dashes move, the rest hit at once.
	if delivery == "projectile":
		_spawn_projectile(skill, now, queued_cast_target)
		return
	var target_pawn := _pawn_by_id(queued_cast_target)
	if target_pawn == null:
		return
	if key == "hook":
		# An invulnerable pawn ignores the pull and the root together.
		if now < float(target_pawn.state.get("invuln_until", -1.0)):
			return
		if StatusEffects.has(target_pawn.state["statuses"], "unbreakable", now):
			return
		_pull_enemy(target_pawn, float(skill.get("pull", 1.6)))
		if skill.has("root"):
			StatusEffects.apply(target_pawn.state["statuses"], "root", now, float(skill["root"]))
			target_pawn._sync_status_flags(now)
		return
	if key == "charge" or kind == "dash":
		_dash_to(target_pawn, float(skill.get("dash_stop", 2.0)), float(skill["range"]))
	elif skill.has("teleport_behind"):
		_step_behind(target_pawn, float(skill.get("teleport_behind", 1.2)))
	_direct_hit(skill, target_pawn, now)


## Skills the original key chain does not name. Returns true when this cast
## is fully resolved.
func _resolve_extra(skill: Dictionary, now: float) -> bool:
	var kind := str(skill.get("target", "self"))
	var statuses: Dictionary = state["statuses"]
	if str(skill.get("key", "")) == "unbreakable":
		_cast_unbreakable(skill, now)
		_trigger_eth_buff_proc(self, now)
		return true
	if skill.has("stealth"):
		if Game.carrier_blocks_stealth(owner_id):
			return true
		var data := {
			"break_on_damage": bool(skill.get("stealth_break_on_damage", true)),
			"persist": bool(skill.get("stealth_persist", false)),
			"exit": str(skill.get("stealth_exit", "")),
			"exit_stun": float(skill.get("stealth_exit_stun", 0.0)),
		}
		if skill.has("move_cap"):
			data["move_cap"] = float(skill["move_cap"])
		StatusEffects.apply(statuses, "stealth", now, float(skill["stealth"]), data)
		if skill.has("haste"):
			StatusEffects.apply(statuses, "haste", now, float(skill.get("buff_time", skill["stealth"])), {"value": float(skill["haste"])})
		return true
	if skill.has("clones"):
		_summon_echoes(skill, now)
		return true
	if skill.has("trap_time"):
		statuses["trap"] = {
			"until": now + float(skill["trap_time"]),
			"at": now,
			"x": position.x,
			"z": position.z,
			"radius": float(skill["trap_radius"]),
			"damage": int(skill["trap_damage"]),
			"dot": float(skill.get("trap_dot", 0.0)),
			"dot_time": float(skill.get("trap_dot_time", 0.0)),
			"slow": float(skill.get("trap_slow", 0.0)),
			"slow_time": float(skill.get("trap_slow_time", 0.0)),
		}
		_mark_area(position, float(skill["trap_radius"]), float(skill["trap_time"]), "trap_%d" % owner_id, str(skill.get("key", "")))
		return true
	if skill.has("sanctuary_hp"):
		StatusEffects.apply(statuses, "sanctuary", now, float(skill["sanctuary_time"]), {
			"hp": int(skill["sanctuary_hp"]),
			"mp": int(skill["sanctuary_mp"]),
			"radius": float(skill["radius"]),
			"interval": float(skill["sanctuary_interval"]),
		})
		_trigger_eth_buff_proc(self, now)
		return true
	if skill.has("cleanse"):
		_cast_cleanse(skill, now)
		return true
	if skill.has("absorb") and kind == "ally":
		_cast_absorb(skill, now)
		return true
	if kind == "self" and skill.has("regen"):
		var regen_amt := maxi(1, int(round(float(skill["regen"]) * float(state["max_hp"]))))
		StatusEffects.apply(statuses, "regen", now, float(skill["regen_time"]),
			{"amount": regen_amt, "interval": float(skill.get("regen_interval", 1.0))})
		_trigger_eth_buff_proc(self, now)
		return true
	if kind == "self" and skill.has("hot"):
		StatusEffects.apply(statuses, "hot", now, float(skill["hot_time"]),
			{"amount": int(skill["hot"]), "interval": float(skill["hot_interval"])})
		_trigger_eth_buff_proc(self, now)
		return true
	if kind == "self" and skill.has("crit_chance") and not skill.has("damage"):
		StatusEffects.apply(statuses, "crit_buff", now, float(skill["buff_time"]),
			{"chance": float(skill["crit_chance"]), "mult": float(skill.get("crit_mult", 1.5))})
		_trigger_eth_buff_proc(self, now)
		return true
	if kind == "self" and skill.has("ally_rally_radius"):
		var window := float(skill.get("buff_time", 8.0))
		var rally_r := float(skill["ally_rally_radius"])
		var my_faction := str(info.get("faction", ""))
		var my_floor := int(info.get("floor", info.get("tower_floor", Game.tower_floor))) if Game.tower else 0
		if skill.has("haste"):
			StatusEffects.apply(statuses, "haste", now, window, {"value": float(skill["haste"])})
		if skill.has("damage_bonus"):
			StatusEffects.apply(statuses, "damage_buff", now, window, {"value": float(skill["damage_bonus"])})
		for node in get_tree().get_nodes_in_group("players"):
			var other := node as CharacterBody3D
			if other == null or other == self or not other.alive or not other.is_mob:
				continue
			if not Game.are_allies(str(other.info.get("faction", "")), my_faction):
				continue
			if Game.tower:
				var ofloor := int(other.info.get("floor", other.info.get("tower_floor", Game.tower_floor)))
				if ofloor != my_floor:
					continue
			elif Game.is_mmorpg_active() and absf(other.position.y - position.y) > 50.0:
				continue
			if Vector2(other.position.x - position.x, other.position.z - position.z).length() > rally_r:
				continue
			var ostatuses: Dictionary = other.state["statuses"]
			if skill.has("haste"):
				StatusEffects.apply(ostatuses, "haste", now, window, {"value": float(skill["haste"])})
			if skill.has("damage_bonus"):
				StatusEffects.apply(ostatuses, "damage_buff", now, window, {"value": float(skill["damage_bonus"])})
			other._sync_status_flags(now)
		return true
	if kind == "self" and (skill.has("haste") or skill.has("damage_bonus")) and not skill.has("damage"):
		var window := float(skill.get("buff_time", 0.0))
		if skill.has("haste"):
			StatusEffects.apply(statuses, "haste", now, window, {"value": float(skill["haste"])})
		if skill.has("damage_bonus"):
			StatusEffects.apply(statuses, "damage_buff", now, window, {"value": float(skill["damage_bonus"])})
		_trigger_eth_buff_proc(self, now)
		return true
	if kind == "self" and skill.has("blind"):
		var dusted := position
		_tag_enemies(skill, "blind", float(skill["blind"]), now)
		_mark_area(dusted, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		if skill.has("backstep"):
			_step_back(float(skill["backstep"]))
		return true
	if kind == "self" and skill.has("sleep"):
		_tag_enemies(skill, "sleep", float(skill["sleep"]), now)
		_mark_area(position, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		return true
	if kind == "self" and skill.has("radius") and skill.has("damage"):
		var stomped := position
		_hit_enemies_in_radius(skill, float(skill["radius"]), now)
		_mark_area(stomped, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		if skill.has("self_damage_bonus"):
			StatusEffects.apply(statuses, "damage_buff", now, float(skill.get("buff_time", 5.0)), {"value": float(skill["self_damage_bonus"])})
		if skill.has("backstep"):
			_step_back(float(skill["backstep"]))
		return true
	if bool(skill.get("leap", false)):
		if _cast_has_point:
			_dash_toward(_cast_point, float(skill.get("dash_stop", 2.0)), float(skill["range"]), "leap")
		else:
			var leapt := _pawn_by_id(queued_cast_target)
			if leapt != null:
				_dash_to(leapt, float(skill.get("dash_stop", 2.0)), float(skill["range"]), "leap")
		_hit_enemies_in_radius(skill, float(skill["radius"]), now)
		_mark_area(position, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		return true
	if bool(skill.get("ground", false)):
		_place_pool(skill, now)
		return true
	if skill.has("shrink"):
		_cast_shrink(skill, now)
		return true
	if kind == "enemy" and skill.has("radius") and skill.has("damage") and str(skill.get("delivery", "instant")) != "projectile":
		var origin := position
		if _cast_has_point:
			origin = Vector3(_cast_point.x, position.y, _cast_point.y)
		else:
			var marked := _pawn_by_id(queued_cast_target)
			if marked == null:
				return true
			origin = marked.position
		_hit_enemies_near(origin, skill, float(skill["radius"]), now)
		_mark_area(origin, float(skill["radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
		return true
	return false


func _clear_stealth_exit() -> void:
	state.erase("stealth_exit")
	state.erase("stealth_exit_stun")


func _summon_echoes(skill: Dictionary, now: float) -> void:
	if is_clone:
		return
	_despawn_owned_clones()
	var statuses: Dictionary = state["statuses"]
	for key in statuses.keys():
		if str(key).begins_with("echo"):
			statuses.erase(key)
	var count := int(skill.get("clones", 2))
	var offsets := CloneRules.formation_offsets(count)
	var until := now + float(skill.get("clone_time", 30.0))
	var ratio := float(skill.get("clone_ratio", CloneRules.DEFAULT_RATIO))
	var world := get_tree().get_first_node_in_group("world")
	var forward := Vector2(sin(rotation.y), cos(rotation.y))
	var right := Vector2(cos(rotation.y), -sin(rotation.y))
	var origin_flat := Vector2(position.x, position.z)
	# Subtle lateral shift for the real Assassin on cast so enemies cannot
	# tell who remained stationary at the center of the smoke burst.
	var step_side := 1.0 if rng.randf() >= 0.5 else -1.0
	var shifted := origin_flat + right * (step_side * 0.85)
	var half_ext := _arena_half_extent()
	if absf(shifted.x) < half_ext - 1.2 and absf(shifted.y) < half_ext - 1.2 and shifted.length() > PLINTH_RADIUS + 1.0:
		var prev := position
		position.x = shifted.x
		position.z = shifted.y
		_start_travel(prev, position, "blink")
		_note_position("blink")
	for i in offsets.size():
		var off: Vector2 = offsets[i]
		var target_flat := origin_flat + right * off.x + forward * off.y
		target_flat.x = clampf(target_flat.x, -half_ext + 0.8, half_ext - 0.8)
		target_flat.y = clampf(target_flat.y, -half_ext + 0.8, half_ext - 0.8)
		if target_flat.length() < PLINTH_RADIUS + 0.8:
			var push := target_flat.normalized() if target_flat.length() > 0.01 else Vector2(1.0, 0.0)
			target_flat = push * (PLINTH_RADIUS + 0.85)
		var spawn_pos := Vector3(target_flat.x, maxf(position.y, 1.0), target_flat.y)
		var clone_id := 0
		if world != null and world.has_method("spawn_shadow_clone"):
			var clone: CharacterBody3D = world.spawn_shadow_clone(self, spawn_pos, rotation.y, until, ratio, i)
			if clone != null:
				clone._clone_echo_key = "echo%d" % i
				clone_id = clone.owner_id
				if StatusEffects.has(statuses, "stealth", now):
					clone.state["statuses"]["stealth"] = (statuses["stealth"] as Dictionary).duplicate(true)
					clone._sync_status_flags(now)
		statuses["echo%d" % i] = {
			"until": until,
			"at": now,
			"ox": off.x,
			"oz": off.y,
			"ratio": ratio,
			"clone_id": clone_id,
		}


func _live_owned_clones() -> Array[CharacterBody3D]:
	var out: Array[CharacterBody3D] = []
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and is_instance_valid(pawn) and not pawn.is_queued_for_deletion() and pawn.is_clone and pawn.clone_owner_id == owner_id and pawn.alive:
			out.append(pawn)
	return out


func _despawn_owned_clones() -> void:
	var world := get_tree().get_first_node_in_group("world")
	for clone in _live_owned_clones():
		if world != null and world.has_method("despawn_shadow_clone"):
			world.despawn_shadow_clone(clone)
		else:
			clone.queue_free()


func _clear_owner_echo_key(now: float) -> void:
	if not is_clone or clone_owner_id <= 0:
		return
	var owner_pawn := _pawn_by_id(clone_owner_id)
	if owner_pawn == null or not owner_pawn.state.has("statuses"):
		return
	var statuses: Dictionary = owner_pawn.state["statuses"]
	var changed := false
	if not _clone_echo_key.is_empty() and statuses.has(_clone_echo_key):
		statuses.erase(_clone_echo_key)
		changed = true
	else:
		for key in statuses.keys():
			if str(key).begins_with("echo") and int((statuses[key] as Dictionary).get("clone_id", 0)) == owner_id:
				statuses.erase(key)
				changed = true
	if changed:
		owner_pawn._sync_status_flags(now)


func _mirror_skill_to_clones(slot: int, skill: Dictionary, target_id_in: int, has_point: bool, point: Vector2, now: float) -> void:
	var clones := _live_owned_clones()
	if clones.is_empty():
		return
	var key := str(skill.get("key", ""))
	var is_stealth_skill := skill.has("stealth")
	var total := clones.size()
	for idx in total:
		var clone := clones[idx]
		var scaled := CloneRules.scale_skill(skill, clone.clone_ratio)
		var clone_target_id := target_id_in
		if clone_target_id <= 0:
			var fallback: CharacterBody3D = clone._clone_pick_target(now)
			if fallback != null:
				clone_target_id = fallback.owner_id
		clone.queued_cast_target = clone_target_id
		clone.queued_cast_yaw = clone.rotation.y
		clone._cast_has_point = has_point
		clone._cast_point = point
		if is_stealth_skill:
			# Clones turn invisible right alongside the owner on Vanish.
			var stealth_data := {
				"break_on_damage": bool(skill.get("stealth_break_on_damage", true)),
				"persist": bool(skill.get("stealth_persist", false)),
				"exit": str(skill.get("stealth_exit", "")),
				"exit_stun": float(scaled.get("stealth_exit_stun", 0.0)),
			}
			if skill.has("move_cap"):
				stealth_data["move_cap"] = float(skill["move_cap"])
			StatusEffects.apply(clone.state["statuses"], "stealth", now, float(skill["stealth"]), stealth_data)
			if scaled.has("haste"):
				StatusEffects.apply(clone.state["statuses"], "haste", now, float(scaled.get("buff_time", skill["stealth"])), {"value": float(scaled["haste"]), "from_clone": true})
		else:
			# Offensive or utility skill breaks this clone's own stealth.
			var released := StatusEffects.release_on_action(clone.state["statuses"])
			if bool(released.get("broke", false)):
				clone.state["stealth_exit"] = str(released.get("exit", ""))
				clone.state["stealth_exit_stun"] = float(released.get("exit_stun", 0.0))
			if key == "shadow_blink":
				var victim := _pawn_by_id(clone_target_id)
				if victim != null and victim.alive and clone._is_enemy(victim):
					clone._step_behind_angled(victim, float(scaled.get("teleport_behind", 1.2)), CloneRules.blink_angle_offset(idx, total))
					clone._direct_hit(scaled, victim, now)
			else:
				clone._resolve_skill(scaled, now)
			clone._clear_stealth_exit()
		clone._cast_has_point = false
		clone._sync_vitals(now)
		clone._sync_status_flags(now)
		var c_fx := {
			"origin": clone.position,
			"evolution": str(skill.get("evolution", "")),
			"radius": float(skill.get("radius", 0.0)),
			"caster_faction": str(clone.info.get("faction", "")),
		}
		if has_point:
			c_fx["target_pos"] = Vector3(point.x, clone.position.y, point.y)
			c_fx["has_target"] = true
		elif clone_target_id > 0:
			var fx_t := _pawn_by_id(clone_target_id)
			if fx_t != null and fx_t != clone:
				c_fx["target_pos"] = fx_t.position
				c_fx["has_target"] = true
		if Game.preview:
			clone._play_cast_anim(slot, c_fx)
		else:
			Game.broadcast_pawn_cast_anim(clone.owner_id, slot, c_fx)


func _step_behind_angled(target_pawn: CharacterBody3D, gap: float, angle_offset: float) -> void:
	var target_yaw := float(target_pawn.rotation.y) + angle_offset
	var behind := Vector3(
		target_pawn.position.x - sin(target_yaw) * gap,
		maxf(position.y, 0.9),
		target_pawn.position.z - cos(target_yaw) * gap)
	var half_ext := _arena_half_extent()
	behind.x = clampf(behind.x, -half_ext, half_ext)
	behind.z = clampf(behind.z, -half_ext, half_ext)
	var flat := Vector2(behind.x, behind.z)
	if flat.length() < PLINTH_RADIUS + 0.5:
		var push := flat.normalized() if flat.length() > 0.01 else Vector2(1.0, 0.0)
		behind.x = push.x * (PLINTH_RADIUS + 0.5)
		behind.z = push.y * (PLINTH_RADIUS + 0.5)
	var prev := position
	position = behind
	var to_target := target_pawn.position - position
	rotation.y = atan2(to_target.x, to_target.z)
	_start_travel(prev, position, "blink")
	_note_position("blink")


func _clone_pick_target(now: float) -> CharacterBody3D:
	var owner_pawn := _pawn_by_id(clone_owner_id)
	if owner_pawn != null and int(owner_pawn.target_id) > 0:
		var locked := _pawn_by_id(int(owner_pawn.target_id))
		if locked != null and locked.alive and _is_enemy(locked) \
				and not StatusEffects.has(locked.state["statuses"], "stealth", now):
			var d_locked := Vector2(locked.position.x - position.x, locked.position.z - position.z).length()
			if d_locked <= CloneRules.ENGAGE_RANGE + 4.0:
				return locked
	var best: CharacterBody3D = null
	var best_d := CloneRules.ENGAGE_RANGE
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or not other.alive or not _is_enemy(other):
			continue
		if StatusEffects.has(other.state["statuses"], "stealth", now):
			continue
		var d := Vector2(other.position.x - position.x, other.position.z - position.z).length()
		if d < best_d:
			best_d = d
			best = other
	return best


func _clone_ai_step(now: float, phase_running: bool) -> void:
	if not is_clone:
		return
	var owner_pawn := _pawn_by_id(clone_owner_id)
	if not alive or now >= clone_until or owner_pawn == null or not owner_pawn.alive:
		_clear_owner_echo_key(now)
		var world := get_tree().get_first_node_in_group("world")
		if world != null and world.has_method("despawn_shadow_clone"):
			world.despawn_shadow_clone(self)
		else:
			queue_free()
		return
	if not phase_running or not StatusEffects.can_act(state["statuses"], now):
		intent = Vector2.ZERO
		return
	# When the owner is stealthed and idle, stay stealthy alongside them instead
	# of immediately breaking stealth to poke a distant mob.
	var my_stealth := StatusEffects.has(state["statuses"], "stealth", now)
	var foe: CharacterBody3D = null
	if not my_stealth:
		foe = _clone_pick_target(now)
	if foe != null:
		var flat := Vector2(foe.position.x - position.x, foe.position.z - position.z)
		var dist := flat.length()
		if dist > 0.05:
			rotation.y = atan2(flat.x, flat.y)
		if dist <= SkillData.ATTACK_RANGE - 0.15:
			intent = Vector2.ZERO
			var next_swing := float((state["next_cast"] as Dictionary).get(0, 0.0))
			if now >= next_swing:
				queued_swing = true
				queued_swing_target = foe.owner_id
				queued_from_auto = true
		else:
			intent = flat.normalized()
		return
	# Out of combat (or moving silently in Vanish): hold flanking formation around owner.
	var offsets := CloneRules.formation_offsets(3)
	var off := offsets[clone_slot_index % offsets.size()]
	var forward := Vector2(sin(owner_pawn.rotation.y), cos(owner_pawn.rotation.y))
	var right := Vector2(cos(owner_pawn.rotation.y), -sin(owner_pawn.rotation.y))
	var goal := Vector2(owner_pawn.position.x, owner_pawn.position.z) + right * off.x + forward * off.y
	var to_goal := goal - Vector2(position.x, position.z)
	if to_goal.length() > 0.65:
		intent = to_goal.normalized()
	else:
		intent = Vector2.ZERO
		rotation.y = lerp_angle(rotation.y, owner_pawn.rotation.y, 0.18)


## Self-only CC break: cleanses every harmful effect on the caster (usable
## even while stunned, asleep, polymorphed, or silenced) and grants
## undispellable immunity to new debuffs and pulls for the window. Direct
## damage still lands normally.
func _cast_unbreakable(skill: Dictionary, now: float) -> void:
	var window := float(skill.get("immune_time", 10.0))
	StatusEffects.cleanse(state["statuses"], now, true)
	StatusEffects.apply(state["statuses"], "unbreakable", now, window)
	_sync_status_flags(now)
	_sync_vitals(now)


func _cast_cleanse(skill: Dictionary, now: float) -> void:
	var ally := _pawn_by_id(queued_cast_target)
	if ally == null:
		ally = self
	StatusEffects.cleanse(ally.state["statuses"], now, int(skill.get("cleanse", 1)) > 1)
	if skill.has("cleanse_heal"):
		var got := SkillEngine.heal(ally.state, int(skill["cleanse_heal"]))
		if got > 0:
			ally._emit_hit_event(owner_id, {"heal": got, "attacker_id": owner_id, "direct": false})
	ally._sync_vitals(now)
	ally._sync_status_flags(now)
	_trigger_eth_buff_proc(ally, now)


func _cast_absorb(skill: Dictionary, now: float) -> void:
	var ally := _pawn_by_id(queued_cast_target)
	if ally == null:
		ally = self
	_give_absorb(ally, skill, now)
	_trigger_eth_buff_proc(ally, now)
	if not skill.has("absorb_radius"):
		return
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == ally or not other.alive:
			continue
		if not Game.are_allies(str(other.info.get("faction", "")), str(info.get("faction", ""))):
			continue
		if Vector2(other.position.x - ally.position.x, other.position.z - ally.position.z).length() > float(skill["absorb_radius"]):
			continue
		_give_absorb(other, skill, now)


func _give_absorb(pawn: CharacterBody3D, skill: Dictionary, now: float) -> void:
	StatusEffects.apply(pawn.state["statuses"], "absorb", now, float(skill["absorb_time"]), {"pool": float(skill["absorb"])})
	pawn._sync_status_flags(now)


func _heal_allies_near(center: CharacterBody3D, radius: float, amount: int, now: float) -> void:
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == center or not other.alive:
			continue
		if not Game.are_allies(str(other.info.get("faction", "")), str(info.get("faction", ""))):
			continue
		if Vector2(other.position.x - center.position.x, other.position.z - center.position.z).length() > radius:
			continue
		var got := SkillEngine.heal(other.state, amount)
		other._sync_vitals(now)
		if got > 0:
			other._emit_hit_event(owner_id, {"heal": got, "attacker_id": owner_id, "direct": false})


func _tag_enemies(skill: Dictionary, status_key: String, duration: float, now: float) -> void:
	var radius := float(skill.get("radius", 0.0))
	var from_clone := is_clone or bool(skill.get("from_clone", false))
	var extra := {}
	if from_clone:
		extra["from_clone"] = true
	if status_key == "blind" and skill.has("blind_chance"):
		extra["chance"] = float(skill["blind_chance"])
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x - position.x, other.position.z - position.z).length() > radius:
			continue
		if now < float(other.state.get("invuln_until", -1.0)):
			continue
		StatusEffects.apply(other.state["statuses"], status_key, now, duration, extra)
		other._sync_status_flags(now)


func _cast_shrink(skill: Dictionary, now: float) -> void:
	var marked := _pawn_by_id(queued_cast_target)
	if marked == null:
		return
	var victims: Array[CharacterBody3D] = []
	if skill.has("shrink_radius"):
		var radius := float(skill["shrink_radius"])
		for node in get_tree().get_nodes_in_group("players"):
			var other := node as CharacterBody3D
			if not other.alive or not _is_enemy(other):
				continue
			if Vector2(other.position.x - marked.position.x, other.position.z - marked.position.z).length() > radius:
				continue
			victims.append(other)
	else:
		victims.append(marked)
	for pawn in victims:
		if now < float(pawn.state.get("invuln_until", -1.0)):
			continue
		StatusEffects.apply(pawn.state["statuses"], "slow", now, float(skill["slow_time"]), {"value": float(skill["slow"])})
		StatusEffects.apply(pawn.state["statuses"], "shrink", now, float(skill["shrink"]), {"by": owner_id})
		pawn._sync_status_flags(now)


func _place_pool(skill: Dictionary, now: float) -> void:
	var origin_x := position.x
	var origin_z := position.z
	if _cast_has_point:
		origin_x = _cast_point.x
		origin_z = _cast_point.y
	else:
		var marked := _pawn_by_id(queued_cast_target)
		if marked == null:
			return
		origin_x = marked.position.x
		origin_z = marked.position.z
	var interval := float(skill.get("pulse_interval", 1.0))
	state["statuses"]["ground_pool"] = {
		"until": now + float(skill["pulse_time"]),
		"at": now,
		"radius": float(skill["radius"]),
		"amount": float(skill["pulse"]),
		"dtype": str(skill.get("damage_type", "magic")),
		"interval": interval,
		"next_tick": now + interval,
		"origin_x": origin_x,
		"origin_z": origin_z,
		"slow": float(skill.get("pulse_slow", 0.0)),
		"slow_time": float(skill.get("pulse_slow_time", 0.0)),
	}
	_mark_area(Vector3(origin_x, position.y, origin_z), float(skill["radius"]), float(skill["pulse_time"]), "pool_%d" % owner_id, str(skill.get("key", "")))


func _step_back(distance: float) -> void:
	var dir := Vector2(-sin(rotation.y), -cos(rotation.y))
	var candidate := Vector2(position.x, position.z)
	var step := 0.4
	var walked := 0.0
	var half_ext := _arena_half_extent()
	while walked < distance:
		var advance := minf(step, distance - walked)
		var next := candidate + dir * advance
		if absf(next.x) > half_ext or absf(next.y) > half_ext:
			break
		if next.length() < PLINTH_RADIUS + 0.5:
			break
		candidate = next
		walked += advance
	var prev := position
	position = Vector3(candidate.x, position.y, candidate.y)
	_start_travel(prev, position, "backstep")
	_note_position("backstep")


func _hit_enemies_near(origin: Vector3, skill: Dictionary, radius: float, now: float) -> void:
	_area_proc_active = true
	_area_proc_rolled = false
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x - origin.x, other.position.z - origin.z).length() > radius:
			continue
		_direct_hit(skill, other, now)
	_area_proc_active = false


## One direct skill hit plus its rider effects. A pipeline-blocked hit
## (parry, evasion, invulnerability) lands nothing. An echo in reach dies
## instead of the owner.
func _direct_hit(skill: Dictionary, target_pawn: CharacterBody3D, now: float) -> void:
	if not _is_enemy(target_pawn):
		return
	var reach := float(skill.get("range", 0.0))
	if reach <= 0.0:
		reach = float(skill.get("radius", SkillData.ATTACK_RANGE))
	if _echo_in_reach(target_pawn, position, reach):
		return
	if str(skill.get("key", "")) == "meteor":
		# Every viewer sees the rock fall onto the true strike point; the
		# zone announce is the existing vehicle, so no new sync is added.
		_mark_area(Vector3(target_pawn.position.x, position.y, target_pawn.position.z),
			float(skill.get("radius", 4.0)), _area_mark_time(skill), "", "meteor")
	var chance := float(skill.get("crit_chance", 0.0)) + _eth_crit_bonus()
	var mult := float(skill.get("crit_mult", 1.0))
	if chance > 0.0:
		mult = maxf(mult, 1.5) + _eth_crit_mult_bonus()
	var exit := str(state.get("stealth_exit", skill.get("stealth_exit", "")))
	if exit == "crit":
		chance = 1.0
		mult = maxf(mult, 1.5 + _eth_crit_mult_bonus())
	var amount := tower_outgoing(SkillEngine.roll_int(rng, skill["damage"]))
	var result: Dictionary = SkillEngine.damage(
		rng, state["statuses"], owner_id, target_pawn.state,
		amount, str(skill.get("damage_type", "physical")), now, true,
		chance, mult, true)
	if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) \
			and not bool(result.get("invuln", false)) and not bool(result.get("warded", false)):
		_apply_hit_statuses(skill, target_pawn, now)
		var exit_stun := float(state.get("stealth_exit_stun", skill.get("stealth_exit_stun", 0.0)))
		if exit == "stun" and exit_stun > 0.0:
			StatusEffects.apply(target_pawn.state["statuses"], "stun", now, exit_stun)
			target_pawn._sync_status_flags(now)
	_pay_on_hit(owner_id, target_pawn, result, now)
	target_pawn.after_damage(str(info.get("name", "?")), result, owner_id, position, str(skill.get("damage_type", "physical")))


## The rider effects of a landed hit.
func _apply_hit_statuses(skill: Dictionary, target_pawn: CharacterBody3D, now: float) -> void:
	var target_statuses: Dictionary = target_pawn.state["statuses"]
	var from_clone := is_clone or bool(skill.get("from_clone", false))
	var tag := {"from_clone": true} if from_clone else {}
	if skill.has("stun"):
		StatusEffects.apply(target_statuses, "stun", now, float(skill["stun"]), tag)
	if skill.has("slow"):
		var slow_data := {"value": float(skill["slow"])}
		if from_clone:
			slow_data["from_clone"] = true
		StatusEffects.apply(target_statuses, "slow", now, float(skill["slow_time"]), slow_data)
	if skill.has("vulnerability"):
		var vuln_data := {"value": float(skill["vulnerability"])}
		if from_clone:
			vuln_data["from_clone"] = true
		StatusEffects.apply(target_statuses, "vulnerability", now, float(skill["vulnerability_time"]), vuln_data)
	if skill.has("root"):
		StatusEffects.apply(target_statuses, "root", now, float(skill["root"]), tag)
	if skill.has("silence"):
		StatusEffects.apply(target_statuses, "silence", now, float(skill["silence"]), tag)
	if skill.has("blind"):
		StatusEffects.apply(target_statuses, "blind", now, float(skill["blind"]), tag)
	if skill.has("dot"):
		var dot_data := {
			"dps": float(skill["dot"]), "dtype": str(skill.get("dot_type", "physical")), "interval": 1.0,
			"by": owner_id, "by_name": str(info.get("name", "?")),
		}
		if from_clone:
			dot_data["from_clone"] = true
		StatusEffects.apply(target_statuses, "dot", now, float(skill["dot_time"]), dot_data)
	if skill.has("polymorph"):
		StatusEffects.apply(target_statuses, "polymorph", now, float(skill["polymorph"]), tag)
	target_pawn._sync_status_flags(now)


func _dash_to(target_pawn: CharacterBody3D, stop_distance: float, max_distance: float, travel_kind: String = "dash") -> void:
	_dash_toward(Vector2(target_pawn.position.x, target_pawn.position.z), stop_distance, max_distance, travel_kind)


func _dash_toward(flat_target: Vector2, stop_distance: float, max_distance: float, travel_kind: String = "dash") -> void:
	var flat := Vector2(flat_target.x - position.x, flat_target.y - position.z)
	if flat.length() < 0.001:
		return
	var dir := flat.normalized()
	var distance := maxf(0.0, minf(flat.length() - stop_distance, max_distance))
	var candidate := position
	var step := 0.4
	var walked := 0.0
	var half_ext := _arena_half_extent()
	while walked < distance:
		var probe := Vector3(position.x + dir.x * (walked + step), position.y, position.z + dir.y * (walked + step))
		if absf(probe.x) > half_ext or absf(probe.z) > half_ext:
			break
		if Vector2(probe.x, probe.z).length() < PLINTH_RADIUS + 0.5:
			break
		candidate = probe
		walked += step
	var prev := position
	position = candidate
	rotation.y = atan2(dir.x, dir.y)
	_start_travel(prev, position, travel_kind)
	_note_position(travel_kind)


## Drag the enemy to `stop_distance` metres in front of this pawn. Walls
## and the plinth stop the slide the same way a dash does.
func _pull_enemy(target_pawn: CharacterBody3D, stop_distance: float) -> void:
	var forward := Vector2(sin(rotation.y), cos(rotation.y))
	var dest := Vector2(position.x, position.z) + forward * stop_distance
	var start := Vector2(target_pawn.position.x, target_pawn.position.z)
	var travel := dest - start
	var distance := travel.length()
	if distance < 0.05:
		return
	var dir := travel / distance
	var candidate := start
	var step := 0.4
	var walked := 0.0
	var half_ext := _arena_half_extent()
	while walked < distance:
		var advance := minf(step, distance - walked)
		var next := candidate + dir * advance
		if absf(next.x) > half_ext or absf(next.y) > half_ext:
			break
		if next.length() < PLINTH_RADIUS + 0.5:
			break
		candidate = next
		walked += advance
	var prev := target_pawn.position
	target_pawn.position = Vector3(candidate.x, target_pawn.position.y, candidate.y)
	var face := Vector2(position.x - candidate.x, position.z - candidate.y)
	if face.length_squared() > 0.0001:
		target_pawn.rotation.y = atan2(face.x, face.y)
	target_pawn._start_travel(prev, target_pawn.position, "pull")
	target_pawn._note_position("pull")


## One skill cast against every living enemy inside `radius`.
func _hit_enemies_in_radius(skill: Dictionary, radius: float, now: float) -> void:
	_area_proc_active = true
	_area_proc_rolled = false
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x - position.x, other.position.z - position.z).length() > radius:
			continue
		_direct_hit(skill, other, now)
	_area_proc_active = false


## One pulse: not a direct hit and not a skill cast. A ground pool stays
## on the point it was placed; Blade Storm follows the caster.
func _blade_storm_pulse(pulse: Dictionary, now: float) -> void:
	var radius := float(pulse.get("radius", 0.0))
	var amount := tower_outgoing(int(round(float(pulse.get("amount", 0.0)))))
	var dtype := str(pulse.get("dtype", "physical"))
	var origin := Vector2(position.x, position.z)
	if pulse.has("origin_x"):
		origin = Vector2(float(pulse["origin_x"]), float(pulse["origin_z"]))
	_area_proc_active = true
	_area_proc_rolled = false
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x - origin.x, other.position.z - origin.y).length() > radius:
			continue
		var result: Dictionary = SkillEngine.damage(
			rng, state["statuses"], owner_id, other.state,
			amount, dtype, now, false)
		if float(pulse.get("slow", 0.0)) > 0.0 and not bool(result.get("invuln", false)):
			StatusEffects.apply(other.state["statuses"], "slow", now, float(pulse.get("slow_time", 0.0)), {"value": float(pulse["slow"])})
			other._sync_status_flags(now)
		_pay_on_hit(owner_id, other, result, now)
		other.after_damage(str(info.get("name", "?")), result, owner_id, position, dtype)
	_area_proc_active = false


## Leech heals the attacker. Reflect chips the attacker and does not
## itself count as a direct hit, so Aegis cannot bounce it back.
func _pay_on_hit(attacker_id: int, target_pawn: CharacterBody3D, result: Dictionary, now: float) -> void:
	var leech_amt := int(result.get("leech", 0))
	var attacker := _pawn_by_id(attacker_id)
	if leech_amt > 0 and attacker != null and attacker.alive:
		var healed := SkillEngine.heal(attacker.state, leech_amt)
		if healed > 0:
			attacker._emit_hit_event(attacker_id, {"heal": healed, "attacker_id": attacker_id, "direct": false})
			attacker._sync_vitals(now)
	if attacker != null and attacker.alive and not attacker.is_clone and int(result.get("dealt", 0)) >= 1:
		attacker._trigger_eth_element_proc(target_pawn, result, now)
		var has_live_clone := false
		for ek in (attacker.state["statuses"] as Dictionary):
			if str(ek).begins_with("echo") and int(((attacker.state["statuses"] as Dictionary)[ek] as Dictionary).get("clone_id", 0)) > 0:
				has_live_clone = true
				break
		if not has_live_clone:
			var extra := StatusEffects.echo_damage(int(result["dealt"]), attacker.state["statuses"], now)
			if extra > 0 and target_pawn.alive:
				var echo_hit: Dictionary = SkillEngine.damage(
					rng, {}, attacker_id, target_pawn.state, extra, "physical", now, false)
				target_pawn.after_damage(str(attacker.info.get("name", "?")), echo_hit, attacker_id, attacker.position)
	var reflect_amt := int(result.get("reflect", 0))
	if reflect_amt <= 0 or attacker == null or attacker == target_pawn or not attacker.alive:
		return
	var back_statuses: Dictionary = target_pawn.state["statuses"]
	var back: Dictionary = SkillEngine.damage(
		rng, back_statuses, target_pawn.owner_id, attacker.state,
		reflect_amt, "physical", now, false)
	var back_leech := int(back.get("leech", 0))
	if back_leech > 0 and target_pawn.alive:
		var healed_back := SkillEngine.heal(target_pawn.state, back_leech)
		if healed_back > 0:
			target_pawn._emit_hit_event(target_pawn.owner_id, {"heal": healed_back, "attacker_id": target_pawn.owner_id, "direct": false})
			target_pawn._sync_vitals(now)
	attacker.after_damage(str(target_pawn.info.get("name", "?")), back, target_pawn.owner_id, target_pawn.position)


func _step_behind(target_pawn: CharacterBody3D, gap: float) -> void:
	var target_yaw := float(target_pawn.rotation.y)
	var behind := Vector3(
		target_pawn.position.x - sin(target_yaw) * gap,
		maxf(position.y, 0.9),
		target_pawn.position.z - cos(target_yaw) * gap)
	var half_ext := _arena_half_extent()
	behind.x = clampf(behind.x, -half_ext, half_ext)
	behind.z = clampf(behind.z, -half_ext, half_ext)
	var flat := Vector2(behind.x, behind.z)
	if flat.length() < PLINTH_RADIUS + 0.5:
		var push := flat.normalized() if flat.length() > 0.01 else Vector2(1.0, 0.0)
		behind.x = push.x * (PLINTH_RADIUS + 0.5)
		behind.z = push.y * (PLINTH_RADIUS + 0.5)
	var prev := position
	position = behind
	var to_target := target_pawn.position - position
	rotation.y = atan2(to_target.x, to_target.z)
	_start_travel(prev, position, "blink")
	_note_position("blink")


func _spawn_projectile(skill: Dictionary, now: float, aim_target: int) -> void:
	var from := Vector3(position.x, 1.4, position.z)
	# An enemy under the crosshair is where the shot goes. With nobody there,
	# it still flies on the camera yaw and can miss.
	var dir := Vector3(sin(queued_cast_yaw), 0.0, cos(queued_cast_yaw))
	var aimed := _pawn_by_id(aim_target)
	if aimed != null and aimed.alive and _is_enemy(aimed):
		var to_aim := Vector3(aimed.position.x - position.x, 0.0, aimed.position.z - position.z)
		if to_aim.length() > 0.05 and to_aim.length() <= float(skill.get("range", 0.0)):
			dir = to_aim.normalized()
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, -1.0)
	var flight := float(skill["range"])
	if _cast_has_point:
		var to_point := Vector3(_cast_point.x - position.x, 0.0, _cast_point.y - position.z)
		if to_point.length() > 0.05 and to_point.length() <= float(skill.get("range", 0.0)) + 0.05:
			dir = to_point.normalized()
			flight = to_point.length()
	var payload: Dictionary = skill.duplicate(true)
	if _cast_has_point and skill.has("blast_radius"):
		payload["placed"] = true
		_mark_area(Vector3(_cast_point.x, position.y, _cast_point.y), float(skill["blast_radius"]), _area_mark_time(skill), "", str(skill.get("key", "")))
	if str(state.get("stealth_exit", "")) != "":
		payload["stealth_exit"] = str(state.get("stealth_exit", ""))
		payload["stealth_exit_stun"] = float(state.get("stealth_exit_stun", 0.0))
	get_tree().call_group("world", "spawn_projectile", {
		"caster_id": owner_id,
		"caster_name": str(info.get("name", "?")),
		"caster_faction": str(info.get("faction", "aethor")),
		"from": from,
		"dir": dir,
		"speed": 30.0 if str(skill.get("projectile", "arrow")) == "arrow" else 20.0,
		"range": flight,
		"skill": payload,
		"at": now,
	})


## A placed burst reached its ground point with no body in the way.
## The splash and the circle are the same ones a body hit would leave.
func projectile_ground_blast(skill: Dictionary, impact_pos: Vector3, now: float) -> void:
	var statuses: Dictionary = state["statuses"] if state.has("statuses") else {}
	_splash_from(skill, owner_id, str(info.get("name", "?")), impact_pos, now, statuses)
	Game.announce_impact(impact_pos, str(skill.get("key", "")), {
		"evolution": str(skill.get("evolution", "")),
		"radius": float(skill.get("blast_radius", 3.0)),
		"caster_faction": str(info.get("faction", "")),
	})


## Server: a flying projectile reached this pawn. Resolve its payload.
func projectile_hit(skill: Dictionary, caster_id: int, caster_name: String, caster_faction: String, impact_pos: Vector3, now: float) -> void:
	if _is_bystander() or not Game.can_pawns_harm(caster_id, caster_faction, owner_id, str(info.get("faction", "aethor"))):
		return
	if _echo_in_reach(self, impact_pos, 1.6):
		return
	var caster := _pawn_by_id(caster_id)
	var attacker_statuses: Dictionary = {} if caster == null else caster.state["statuses"]
	var key := str(skill["key"])
	var statuses: Dictionary = state["statuses"]
	var bonus_crit: float = float(caster.call("_eth_crit_bonus")) if caster != null else 0.0
	var bonus_mult: float = float(caster.call("_eth_crit_mult_bonus")) if caster != null else 0.0
	var chance: float = float(skill.get("crit_chance", 0.0)) + bonus_crit
	var mult: float = float(skill.get("crit_mult", 1.0))
	if chance > 0.0:
		mult = maxf(mult, 1.5) + bonus_mult
	if str(skill.get("stealth_exit", "")) == "crit":
		chance = 1.0
		mult = maxf(mult, 1.5 + bonus_mult)
	if key == "dispel_shot":
		var result: Dictionary = SkillEngine.damage(rng, attacker_statuses, caster_id, state, 0, "physical", now, true, 0.0, 1.0, true)
		var blocked := bool(result.get("warded", false)) or bool(result.get("parried", false)) \
			or bool(result.get("evaded", false)) or bool(result.get("invuln", false))
		if not blocked:
			StatusEffects.dispel(statuses, now)
			_sync_status_flags(now)
		elif not bool(result.get("warded", false)):
			_emit_hit_event(caster_id, _hit_payload(result, caster_id, impact_pos, true))
		_pay_on_hit(caster_id, self, result, now)
		return
	var result: Dictionary
	if skill.has("damage"):
		var amount := SkillEngine.roll_int(rng, skill["damage"])
		if caster != null:
			amount = caster.tower_outgoing(amount)
		result = SkillEngine.damage(rng, attacker_statuses, caster_id, state, amount,
			str(skill.get("damage_type", "physical")), now, true, chance, mult, true)
	else:
		result = SkillEngine.damage(rng, attacker_statuses, caster_id, state, 0, "magic", now, true, chance, mult, true)
	var blocked_hit := bool(result.get("parried", false)) or bool(result.get("evaded", false)) \
			or bool(result.get("invuln", false)) or bool(result.get("warded", false))
	if not blocked_hit:
		_apply_hit_statuses(skill, self, now)
		if str(skill.get("stealth_exit", "")) == "stun":
			StatusEffects.apply(statuses, "stun", now, float(skill.get("stealth_exit_stun", 2.0)))
			_sync_status_flags(now)
		if skill.has("blast_radius") and not skill.has("blast_delay"):
			_splash_from(skill, caster_id, caster_name, impact_pos, now, attacker_statuses)
		elif float(skill.get("splash", 0.0)) > 0.0:
			_splash_stun(skill, impact_pos, now, caster_faction)
		elif key == "explosive_arrow":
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
	_pay_on_hit(caster_id, self, result, now)
	var hit_ctx := {
		"evolution": str(skill.get("evolution", "")),
		"caster_faction": caster_faction,
	}
	if Game.preview:
		FxLibrary.spawn_impact(get_tree(), key, impact_pos, hit_ctx)
	else:
		Game.announce_impact(impact_pos, key, hit_ctx)
	after_damage(caster_name, result, caster_id, impact_pos, str(skill.get("damage_type", "physical")))


## An enemy hit that reaches a living echo kills that echo and does not
## land on the owner. `reach` is the distance from the attacker.
func _echo_in_reach(target_pawn: CharacterBody3D, from_pos: Vector3, reach: float) -> bool:
	if target_pawn == null or not target_pawn.state.has("statuses"):
		return false
	var statuses: Dictionary = target_pawn.state["statuses"]
	var now := Game.clock()
	var best := ""
	var best_dist := reach
	for key in statuses.keys():
		if not str(key).begins_with("echo") or not StatusEffects.has(statuses, str(key), now):
			continue
		var entry: Dictionary = statuses[key]
		if int(entry.get("clone_id", 0)) > 0:
			continue
		var yaw := float(target_pawn.rotation.y)
		var forward := Vector2(sin(yaw), cos(yaw))
		var right := Vector2(cos(yaw), -sin(yaw))
		var world := Vector2(target_pawn.position.x, target_pawn.position.z) + right * float(entry.get("ox", 0.0)) + forward * float(entry.get("oz", 0.0))
		var dist := Vector2(from_pos.x, from_pos.z).distance_to(world)
		if dist <= reach and (best.is_empty() or dist < best_dist):
			best = str(key)
			best_dist = dist
	if best.is_empty():
		return false
	statuses.erase(best)
	target_pawn._sync_status_flags(now)
	return true


func _echo_world(entry: Dictionary) -> Vector2:
	var forward := Vector2(sin(rotation.y), cos(rotation.y))
	var right := Vector2(cos(rotation.y), -sin(rotation.y))
	return Vector2(position.x, position.z) + right * float(entry.get("ox", 0.0)) + forward * float(entry.get("oz", 0.0))


func _splash_from(skill: Dictionary, caster_id: int, caster_name: String, impact_pos: Vector3, now: float, attacker_statuses: Dictionary) -> void:
	var radius := float(skill["blast_radius"])
	var caster_faction := ""
	var caster := _pawn_by_id(caster_id)
	if caster != null:
		caster_faction = str(caster.info.get("faction", ""))
		caster._area_proc_active = true
		caster._area_proc_rolled = false
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or other._is_bystander():
			continue
		if not Game.can_pawns_harm(caster_id, caster_faction, other.owner_id, str(other.info.get("faction", ""))):
			continue
		if Vector2(other.position.x - impact_pos.x, other.position.z - impact_pos.z).length() > radius:
			continue
		var amount := SkillEngine.roll_int(rng, skill["blast_damage"])
		if caster != null:
			amount = caster.tower_outgoing(amount)
		var result: Dictionary = SkillEngine.damage(
			rng, attacker_statuses, caster_id, other.state,
			amount, str(skill.get("damage_type", "physical")), now, true, 0.0, 1.0, false)
		if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) \
				and not bool(result.get("invuln", false)):
			_apply_hit_statuses(skill, other, now)
		_pay_on_hit(caster_id, other, result, now)
		other.after_damage(caster_name, result, caster_id, impact_pos, str(skill.get("damage_type", "physical")))
	if caster != null:
		caster._area_proc_active = false
	if not bool(skill.get("placed", false)):
		_mark_area(impact_pos, radius, _area_mark_time(skill), "", str(skill.get("key", "")))


func _splash_stun(skill: Dictionary, impact_pos: Vector3, now: float, caster_faction: String) -> void:
	var radius := float(skill["splash"])
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or other._is_bystander():
			continue
		if not Game.can_pawns_harm(-1, caster_faction, other.owner_id, str(other.info.get("faction", ""))):
			continue
		if Vector2(other.position.x - impact_pos.x, other.position.z - impact_pos.z).length() > radius:
			continue
		if now < float(other.state.get("invuln_until", -1.0)):
			continue
		StatusEffects.apply(other.state["statuses"], "stun", now, float(skill.get("stun", 0.0)))
		other._sync_status_flags(now)


func _sanctuary_pulse(aid: Dictionary, now: float) -> void:
	var radius := float(aid.get("radius", 0.0))
	var hp := int(aid.get("hp", 0))
	var mp := int(aid.get("mp", 0))
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if not other.alive:
			continue
		if other != self and not Game.are_allies(str(other.info.get("faction", "")), str(info.get("faction", ""))):
			continue
		if Vector2(other.position.x - position.x, other.position.z - position.z).length() > radius:
			continue
		var got := SkillEngine.heal(other.state, hp)
		var restored := SkillEngine.restore_mp(other.state, mp)
		if got > 0:
			other._emit_hit_event(owner_id, {"heal": got, "attacker_id": owner_id, "direct": false})
		if restored > 0:
			other._emit_hit_event(owner_id, {"mp_restore": restored, "attacker_id": owner_id, "direct": false})
		other._sync_vitals(now)


func _check_trap(now: float) -> void:
	var statuses: Dictionary = state["statuses"]
	if not StatusEffects.has(statuses, "trap", now):
		return
	var entry: Dictionary = statuses["trap"]
	var pos := Vector2(float(entry.get("x", 0.0)), float(entry.get("z", 0.0)))
	var radius := float(entry.get("radius", 0.0))
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x, other.position.z).distance_to(pos) > radius:
			continue
		_detonate_trap(entry, now)
		statuses.erase("trap")
		Game.clear_area("trap_%d" % owner_id)
		_sync_status_flags(now)
		return


func _detonate_trap(entry: Dictionary, now: float) -> void:
	var pos := Vector3(float(entry.get("x", position.x)), position.y, float(entry.get("z", position.z)))
	var radius := float(entry.get("radius", 0.0))
	var amount := tower_outgoing(int(entry.get("damage", 0)))
	var evo := "poison" if float(entry.get("dot", 0.0)) > 0.0 else ("slow" if float(entry.get("slow", 0.0)) > 0.0 else "")
	Game.announce_impact(pos, "explosive_trap", {
		"radius": radius,
		"evolution": evo,
		"caster_faction": str(info.get("faction", "")),
	})
	_area_proc_active = true
	_area_proc_rolled = false
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == self or not other.alive or not _is_enemy(other):
			continue
		if Vector2(other.position.x - pos.x, other.position.z - pos.z).length() > radius:
			continue
		var result: Dictionary = SkillEngine.damage(
			rng, {}, owner_id, other.state, amount, "physical", now, true, 0.0, 1.0, false)
		if not bool(result.get("parried", false)) and not bool(result.get("evaded", false)) \
				and not bool(result.get("invuln", false)):
			if float(entry.get("dot", 0.0)) > 0.0:
				StatusEffects.apply(other.state["statuses"], "dot", now, float(entry["dot_time"]),
					{"dps": float(entry["dot"]), "dtype": "physical", "interval": 1.0,
					 "by": owner_id, "by_name": str(info.get("name", "?"))})
			if float(entry.get("slow", 0.0)) > 0.0:
				StatusEffects.apply(other.state["statuses"], "slow", now, float(entry["slow_time"]), {"value": float(entry["slow"])})
			other._sync_status_flags(now)
		_pay_on_hit(owner_id, other, result, now)
		other.after_damage(str(info.get("name", "?")), result, owner_id, pos)
	_area_proc_active = false


## Ally-or-self: the locked ally in range, or the caster's own id.
func _resolve_ally_id(target_id: int, range_limit: float) -> int:
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other.owner_id != target_id or not other.alive:
			continue
		if not Game.are_allies(str(other.info.get("faction", "")), str(info.get("faction", ""))):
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
		Game.send_pawn_cast(owner_id, owner_id, slot, ready_at)


## The authoritative position after a teleport: a reliable snap RPC from the
## server, a no-op in preview (the local transform already is the truth).
func _note_position(travel_kind: String = "") -> void:
	if Game.preview:
		return
	Game.broadcast_pawn_snap(owner_id, position, rotation.y, travel_kind)


## The respawn point: an NPC returns to its own post, a player to the
## faction spawn of the milestone-2 rules.
func _respawn_position() -> Vector3:
	if has_spawn_override:
		return spawn_override
	if Game.uses_war_castle_at_origin():
		return WarCastleLayout.spawn_point(owner_id, str(info.get("faction", "aethor")), 0.0)
	if Game.is_mmorpg_active() and not is_mob:
		var zid := str(info.get("zone_id", "castle"))
		var dpvp := bool(info.get("dungeon_pvp", false))
		return ZoneRules.spawn_point(zid, owner_id, str(info.get("faction", "aethor")), maxi(1, int(info.get("tower_floor", 1))), dpvp)
	return RespawnRules.spawn_point(str(info.get("faction", "aethor")))


## Training-mob AI (war field), Hunting Zone mob AI, and Torre Infinita tactical enemy AI.
func _mob_ai_step(now: float, phase_running: bool, floor_peers: Array = []) -> void:
	if not is_mob:
		return
	if not alive or not phase_running:
		intent = Vector2.ZERO
		_windup_progress = 0.0
		_update_telegraph(false, 0.0)
		return
	if _mob_ai.is_empty():
		_mob_ai = MobAI.new_state(_respawn_position())
		_mob_ai["flank_sign"] = -1.0 if (owner_id % 2 == 0) else 1.0
	var players: Array = []
	var allies: Array = []
	var my_faction := str(info.get("faction", MobData.FACTION))
	var my_floor := int(info.get("floor", info.get("tower_floor", Game.tower_floor))) if Game.tower else 0
	var my_zone := str(info.get("zone_id", ""))
	var candidates: Array = floor_peers if not floor_peers.is_empty() else get_tree().get_nodes_in_group("players")
	for node in candidates:
		var other := node as CharacterBody3D
		if other == null or other == self:
			continue
		if Game.is_mmorpg_active() and absf(other.position.y - position.y) > 50.0:
			continue
		if Game.tower and floor_peers.is_empty():
			var ofloor := int(other.info.get("tower_floor", other.info.get("floor", Game.tower_floor)))
			if ofloor != my_floor:
				continue
		if other.is_mob:
			if (Game.tower or DungeonRules.is_dungeon_zone(my_zone)) and Game.are_allies(str(other.info.get("faction", "")), my_faction):
				var omax := maxf(1.0, float(other.state.get("max_hp", 100.0)))
				allies.append({
					"id": other.owner_id,
					"pos": other.position,
					"hp_ratio": float(other.state.get("hp", omax)) / omax,
					"alive": other.alive,
				})
			continue
		# PvP Tower & MMORPG Hunting Safe Camps: nobody inside a safe zone draws aggro.
		if Game.tower and Game.tower_pvp and TowerData.is_in_safe_zone(other.position):
			continue
		if Game.is_mmorpg_active() and not my_zone.is_empty() and ZoneRules.in_safe_zone(my_zone, other.position):
			continue
		players.append({
			"id": other.owner_id,
			"pos": other.position,
			"alive": other.alive,
			"stealthed": StatusEffects.has(other.state["statuses"], "stealth", now),
			"same_faction": other._is_bystander() or str(other.info.get("faction", "")) == my_faction,
		})
	var next_swing := float((state["next_cast"] as Dictionary).get(0, 0.0))
	var can_act := StatusEffects.can_act(state["statuses"], now)
	var creature := _creature_code()
	var has_kit := _has_mob_kit()
	var mage := class_code == "white_mage" or class_code == "black_mage"
	var ranged := false if has_kit else (mage or (Game.tower and class_code == "archer"))
	var hold := -1.0 if has_kit else ((TowerData.RANGED_HOLD_DIST if Game.tower else AimRules.CHASE_ARROW_STOP) if ranged else -1.0)
	var opts := {}
	if Game.tower:
		var ready_slots := {}
		var ai_mode := str(_mob_ai.get("mode", "wander"))
		if can_act and ai_mode == "chase" and now >= _mob_next_skill and not players.is_empty():
			var kit := MobKits.get_kit(creature) if has_kit else SkillData.get_kit(class_code)
			for slot_i in range(1, kit.size()):
				var skill: Dictionary = kit[slot_i]
				if not bool(skill.get("active", false)):
					continue
				if SkillEngine.can_cast(state, skill, slot_i, now, phase_running).is_empty():
					ready_slots[str(skill.get("key", ""))] = {"slot": slot_i, "skill": skill}
		var my_max := maxf(1.0, float(state.get("max_hp", 100.0)))
		opts = {
			"tower_mode": true,
			"class_code": class_code,
			"creature": creature,
			"is_boss": bool(info.get("boss", false)),
			"allies": allies,
			"ready_slots": ready_slots,
			"next_skill_at": _mob_next_skill,
			"self_hp_ratio": float(state.get("hp", my_max)) / my_max,
		}
	var cmd := MobAI.step(_mob_ai, position, _respawn_position(), now, next_swing, can_act, players, rng, hold, opts)
	intent = cmd["intent"]
	_windup_progress = float(cmd.get("windup_progress", 0.0))
	var face_yaw := float(cmd["face_yaw"])
	if not is_nan(face_yaw):
		rotation.y = face_yaw
	var cast_slot := int(cmd.get("cast_slot", 0))
	if cast_slot > 0:
		queued_cast_slot = cast_slot
		queued_cast_target = int(cmd.get("cast_target", 0))
		queued_cast_yaw = face_yaw if not is_nan(face_yaw) else rotation.y
		queued_cast_has_point = bool(cmd.get("cast_has_point", false))
		queued_cast_point = cmd.get("cast_point", Vector2.ZERO)
		var skill_cd := TowerData.boss_skill_interval(my_floor) if bool(info.get("boss", false)) else TowerData.SKILL_INTERVAL
		_mob_next_skill = now + skill_cd
	elif bool(cmd["swing"]):
		queued_swing = true
		queued_swing_target = int(_mob_ai.get("target_id", 0)) if ranged else 0
	var tpos: Vector3 = cmd.get("telegraph_pos", position)
	_update_telegraph(
		bool(cmd["telegraph"]),
		float(cmd["telegraph_yaw"]),
		str(cmd.get("telegraph_kind", "sector")),
		float(cmd.get("telegraph_radius", SkillData.ATTACK_RANGE)),
		float(cmd.get("telegraph_length", 0.0)),
		float(cmd.get("telegraph_duration", MobData.WINDUP_TIME)),
		tpos
	)


func _update_telegraph(active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	var pos := position if not at.is_finite() else at
	var changed := (
		active != _telegraph_active
		or (active and (
			absf(yaw - _telegraph_yaw) > 0.02
			or kind != _telegraph_kind
			or absf(radius - _telegraph_radius) > 0.05
			or absf(length - _telegraph_length) > 0.05
			or pos.distance_to(_telegraph_pos) > 0.2
		))
	)
	_telegraph_active = active
	_telegraph_yaw = yaw
	_telegraph_kind = kind
	_telegraph_radius = radius
	_telegraph_length = length
	_telegraph_duration = duration
	_telegraph_pos = pos
	if Game.preview:
		_set_telegraph(active, yaw, kind, radius, length, duration, pos)
	elif changed and Game.is_server and multiplayer.is_server():
		Game.broadcast_pawn_telegraph(owner_id, active, yaw, kind, radius, length, duration, pos)


func _set_telegraph(active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	var was_active := _telegraph_active
	var kind_changed := kind != _telegraph_kind or absf(radius - _telegraph_radius) > 0.05
	_telegraph_active = active
	_telegraph_yaw = yaw
	_telegraph_kind = kind
	_telegraph_radius = radius
	_telegraph_length = length
	_telegraph_duration = duration
	if active and _telegraph == null:
		_telegraph = AimIndicator.Telegraph.new(SkillData.ATTACK_RANGE, SkillData.ATTACK_ARC_DOT)
		add_child(_telegraph)
	if _telegraph != null:
		_telegraph.visible = active
		if active:
			var world_pos := position if not at.is_finite() else at
			_telegraph_pos = world_pos
			var restart := (not was_active) or kind_changed
			_telegraph.configure(kind, radius, length, SkillData.ATTACK_ARC_DOT, duration, world_pos, yaw, restart)


func _server_respawn_step(now: float) -> void:
	if alive:
		return
	if Game.mmorpg and is_mob and bool(info.get("hunt_mob", false)):
		var hdelay := float(info.get("respawn", 20.0))
		if now - died_at < hdelay:
			return
		_server_revive(now + RespawnRules.INVULN_SECONDS)
		position = _respawn_position()
		tower_hitters.clear()
		rotation.y = 0.0
		_note_position()
		return
	if Game.mmorpg and is_mob and bool(info.get("dungeon_mob", false)):
		if now - died_at < TowerData.MOB_RESPAWN_SECONDS:
			return
		_server_revive(now + RespawnRules.INVULN_SECONDS)
		position = _respawn_position()
		tower_hitters.clear()
		rotation.y = 0.0
		_note_position()
		return
	if Game.tower:
		var delay := TowerData.MOB_RESPAWN_SECONDS if is_mob else RespawnRules.RESPAWN_DELAY
		if now - died_at < delay:
			return
		_server_revive(now + RespawnRules.INVULN_SECONDS)
		if is_mob:
			position = _respawn_position()
			tower_hitters.clear()
			rotation.y = 0.0
		else:
			var fn := maxi(1, int(info.get("tower_floor", Game.tower_floor)))
			var slot := 0
			if Game.is_server and multiplayer.is_server():
				slot = maxi(0, Game.players.keys().find(owner_id))
			stand_at_tower_entrance(slot, fn)
			if Game.is_server and multiplayer.is_server() and owner_id > 0:
				Game.send_pawn_tower_entrance(owner_id)
		_note_position()
		return
	var in_war_castle := Game.uses_war_castle_at_origin() or (Game.is_mmorpg_active() and str(info.get("zone_id", "")) == ZoneRules.ZONE_WAR)
	if in_war_castle:
		if now - died_at < RelicCarryRules.WAR_RESPAWN_SEC:
			return
		_server_revive(now + RelicCarryRules.SPAWN_SHIELD_SEC)
		position = _respawn_position()
		rotation.y = WarCastleLayout.spawn_yaw(str(info.get("faction", "aethor")))
		_note_position()
		return
	if not RespawnRules.respawn_due(died_at, now):
		return
	_server_revive(now + RespawnRules.INVULN_SECONDS)
	position = _respawn_position()
	rotation.y = 0.0
	_note_position()


func _server_round_reset(now: float) -> void:
	_server_revive(now + RespawnRules.INVULN_SECONDS)
	if Game.is_peacetime_castle() and not is_mob and not _is_bystander():
		var slot := maxi(0, Game.players.keys().find(owner_id))
		var pos := CastleLayout.spawn_point(slot)
		position = pos
		rotation.y = atan2(-pos.x, -pos.z)
	else:
		position = _respawn_position()
		rotation.y = 0.0
	_note_position()


## Place a duelist cleanly on their Duel Ring starting mark with full HP/MP.
func _server_duel_prepare(pos: Vector3, yaw: float, now: float) -> void:
	_server_revive(now + DuelRules.COUNTDOWN_SECONDS)
	position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	intent = Vector2.ZERO
	_note_position()


## Post-duel restoration: cleanse debuffs and restore full HP/MP without killing.
func _server_duel_restore(now: float) -> void:
	state["alive"] = true
	state["hp"] = state["max_hp"]
	state["mp"] = state["max_mp"]
	(state["statuses"] as Dictionary).clear()
	state["invuln_until"] = now + 1.5
	died_at = -1.0
	collision_shape.set_deferred("disabled", false)
	_sync_vitals(now)
	_sync_status_flags(now)


func _server_revive(invuln_until: float) -> void:
	state["alive"] = true
	state["hp"] = state["max_hp"]
	state["mp"] = state["max_mp"]
	(state["statuses"] as Dictionary).clear()
	(state["next_cast"] as Dictionary).clear()
	state["invuln_until"] = invuln_until
	died_at = -1.0
	AudioDirector.play_pawn("respawn", self)
	if arm != null:
		AudioDirector.restore()
	if is_mob:
		_mob_ai = MobAI.new_state(_respawn_position())
		_update_telegraph(false, 0.0)
	collision_shape.set_deferred("disabled", false)
	_sync_vitals(Game.sim_clock)
	_sync_status_flags(Game.sim_clock)


func _server_status_step(capped: float, now: float) -> void:
	if not alive:
		return
	_passive_hp_tick(now)
	if _is_bystander():
		_sync_vitals(now)
		return
	state["mp"] = minf(float(state["max_mp"]), float(state["mp"]) + ClassData.MP_REGEN * capped)
	var statuses: Dictionary = state["statuses"]
	var events := StatusEffects.tick(statuses, now)
	for dot_event in events["dot"]:
		var dot: Dictionary = dot_event
		var dot_by := int(dot.get("by", -1))
		var dot_credit := _credit_attacker_id(dot_by)
		var dot_amount := int(round(float(dot["dps"])))
		var dot_attacker := _pawn_by_id(dot_by)
		if dot_attacker != null:
			dot_amount = dot_attacker.tower_outgoing(dot_amount)
		var result: Dictionary = SkillEngine.damage(
			rng, {}, dot_by, state,
			dot_amount, str(dot["dtype"]), now, false)
		if int(result.get("dealt", 0)) >= 1:
			_mark_combat(now)
			if dot_attacker != null:
				dot_attacker._mark_combat(now)
		if is_mob and dot_credit > 0 and int(result.get("dealt", 0)) > 0:
			last_hitter_id = dot_credit
			tower_hitters[dot_credit] = true
		_emit_hit_event(dot_by, _hit_payload(result, dot_by, position, false))
		if bool(result.get("killed", false)):
			var dot_name := str(dot.get("by_name", ""))
			if dot_name.is_empty():
				dot_name = "O veneno"
			_server_die(dot_name, _pvp_killer_for(dot_by), dot_by)
	if alive:
		for pulse_event in events["pulse"]:
			_blade_storm_pulse(pulse_event, now)
	if alive:
		for heal_amount in events["heal"]:
			var healed_amt := SkillEngine.heal(state, int(heal_amount))
			if healed_amt > 0:
				_emit_hit_event(owner_id, {"heal": healed_amt, "attacker_id": owner_id, "direct": false})
	if alive:
		for aid_event in events["aid"]:
			_sanctuary_pulse(aid_event, now)
	if alive:
		_check_trap(now)
	var expired := StatusEffects.prune(statuses, now)
	if expired.has("eth_water"):
		apply_hero_growth(true)
	var pulsed := not (events["pulse"] as Array).is_empty()
	var aided := not (events["aid"] as Array).is_empty()
	if not (events["dot"] as Array).is_empty() or not (events["heal"] as Array).is_empty() or pulsed or aided or not expired.is_empty():
		_sync_status_flags(now)
	_sync_vitals(now)


## One 1% tick when the 3 s clock is due. An overdue clock (death, a hitch)
## pays a single tick and schedules the next one from now, so a pause cannot
## dump a burst. A full bar banks the fraction and gains no points.
func _passive_hp_tick(now: float) -> void:
	if _hp_regen_next < 0.0:
		_hp_regen_next = now + ClassData.HP_REGEN_INTERVAL
		return
	if now < _hp_regen_next:
		return
	var tick: Dictionary = ClassData.passive_hp_grant(int(state.get("max_hp", 1)), _hp_regen_bank)
	_hp_regen_bank = int(tick["bank"])
	_hp_regen_next = now + ClassData.HP_REGEN_INTERVAL
	var healed := SkillEngine.heal(state, int(tick["grant"]))
	if healed > 0:
		_emit_hit_event(owner_id, {"heal": healed, "attacker_id": owner_id, "direct": false})


## Server: register the death and its chat line, then sync.
func _server_die(killer_name: String, killer_player_id: int = 0, attacker_id: int = 0) -> void:
	if _is_bystander():
		state["alive"] = true
		state["hp"] = int(state.get("max_hp", 1))
		return
	if is_clone:
		state["alive"] = false
		state["hp"] = 0
		_clear_owner_echo_key(Game.sim_clock)
		var world := get_tree().get_first_node_in_group("world")
		if world != null and world.has_method("despawn_shadow_clone"):
			world.despawn_shadow_clone(self)
		else:
			queue_free()
		return
	_despawn_owned_clones()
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
	if Game.uses_war_castle_relic_rules():
		Game.on_war_castle_pawn_died(owner_id, killer_player_id, global_position)
	# Read the killer before the reset below: kill XP goes to who landed the hit.
	var killer_id := last_hitter_id
	if is_mob:
		var is_boss := bool(info.get("boss", false))
		if Game.mmorpg and (Game.preview or (Game.is_server and multiplayer.is_server())):
			Game.on_mmorpg_mob_killed(self, killer_id, killer_name)
		elif Game.tower and Game.is_server and multiplayer.is_server():
			Game.grant_tower_mob_kill(self, killer_id, killer_name)
		else:
			Game.grant_drop(global_position, GoldRules.kill_gold(is_boss, int(info.get("floor", 1)) if Game.tower else 1), killer_id)
			if Game.tower and killer_id > 0:
				var floor_n := int(info.get("floor", Game.tower_floor))
				var shard_count := EthRelicRules.roll_shard_drop(rng, floor_n, is_boss)
				if shard_count > 0:
					Game.grant_eth_shard(global_position, shard_count, killer_id, killer_name)
		last_hitter_id = 0
	if Game.tower and is_mob:
		var kill_xp := TowerData.kill_exp(bool(info.get("boss", false)), int(info.get("floor", Game.tower_floor)), Game.tower_pvp)
		if kill_xp > 0 and (Game.preview or not Game.is_server):
			Game.add_tower_exp(kill_xp)
	elif Game.tower and not is_mob and killer_player_id > 0 and Game.is_server and multiplayer.is_server():
		# PvP Tower: the victim loses 1% of total XP, the killer banks half of it.
		Game.apply_tower_pvp_death(owner_id, killer_player_id)
	elif Game.mmorpg and not is_mob and killer_player_id > 0 and Game.is_server and multiplayer.is_server() and (Game.player_zone(owner_id) == ZoneRules.ZONE_HUNT_ABYSS or (DungeonRules.is_dungeon_zone(Game.player_zone(owner_id)) and Game.player_dungeon_pvp(owner_id))):
		# Abismo do Olho & PvP Dungeons: 1% of total XP lost, half to the killer.
		Game.apply_abyss_pvp_death(owner_id, killer_player_id)
	elif not is_mob and Game.is_server and multiplayer.is_server() and not Game.preview and not Game.autotest:
		# Mob or hazard: lose 1% of total XP. The mob never banks it.
		if not _attacker_is_player_pawn(attacker_id) and killer_player_id <= 0:
			Game.apply_mob_death_xp(owner_id, killer_name)
	elif Game.tower and Game.preview:
		# Shared Tower: players respawn at the floor entrance; preview no longer soft-locks.
		pass
	_sync_vitals(Game.sim_clock)
	_sync_status_flags(Game.sim_clock)


## Server (or preview): post-damage bookkeeping on the target.
func after_damage(attacker_name: String, result: Dictionary, attacker_id: int = -1, attacker_pos: Vector3 = Vector3.ZERO, damage_type: String = "physical", bleed: bool = true) -> void:
	if _is_bystander():
		state["hp"] = int(state.get("max_hp", state.get("hp", 1)))
		state["alive"] = true
		return
	if int(result.get("dealt", 0)) >= 1:
		_mark_combat(Game.sim_clock)
		if attacker_id > 0:
			var ap := _pawn_by_id(attacker_id)
			if ap != null:
				ap._mark_combat(Game.sim_clock)
	if is_mob and attacker_id > 0 and int(result.get("dealt", 0)) > 0:
		var attacker_pawn := _pawn_by_id(attacker_id)
		last_hitter_id = attacker_pawn.clone_owner_id if (attacker_pawn != null and attacker_pawn.is_clone and attacker_pawn.clone_owner_id > 0) else attacker_id
		if last_hitter_id > 0:
			tower_hitters[last_hitter_id] = true
	if is_mob and attacker_id > 0:
		MobAI.on_damaged(_mob_ai, attacker_id)
	if Game.preview and int(result.get("dealt", 0)) > 0:
		flash_left = 0.12
		flash_mesh.visible = true
	if int(result.get("dealt", 0)) > 0 and Game.uses_war_castle_relic_rules():
		Game.on_war_castle_pawn_damaged(owner_id)
	_emit_hit_event(attacker_id, _hit_payload(result, attacker_id, attacker_pos, true))
	if bleed and damage_type == "physical" and int(result.get("dealt", 0)) >= 1:
		_broadcast_blood(attacker_pos, bool(result.get("crit", false)), bool(result.get("killed", false)))
	if bool(result.get("killed", false)) and alive:
		if Game.is_server and multiplayer.is_server() and Game.is_active_duel_participant(owner_id):
			state["hp"] = DuelRules.FINISH_HP
			state["alive"] = true
			_sync_vitals(Game.sim_clock)
			Game.finish_duel_by_ko(owner_id)
			return
		_server_die(attacker_name, _pvp_killer_for(attacker_id), attacker_id)
	_sync_vitals(Game.sim_clock)


## Player behind a killing blow on the PvP Tower or in the Abyss, or 0.
## A clone credits its owner; mobs, NPCs and the victim itself never count.
func _pvp_killer_for(attacker_id: int) -> int:
	if is_mob or is_clone or attacker_id <= 0:
		return 0
	var pvp_tower := Game.tower and Game.tower_pvp and Game.is_server
	var z_owner := Game.player_zone(owner_id) if Game.mmorpg else ""
	var abyss := Game.mmorpg and Game.is_server and (z_owner == ZoneRules.ZONE_HUNT_ABYSS or (DungeonRules.is_dungeon_zone(z_owner) and Game.player_dungeon_pvp(owner_id)))
	if not (pvp_tower or abyss):
		return 0
	var credit := _credit_attacker_id(attacker_id)
	if credit <= 0 or credit == owner_id or not Game.players.has(credit):
		return 0
	var attacker := _pawn_by_id(attacker_id)
	if attacker != null and attacker.is_mob:
		return 0
	return credit


## Player id behind a hit or DoT. A clone credits its owner.
func _credit_attacker_id(attacker_id: int) -> int:
	if attacker_id <= 0:
		return 0
	var attacker := _pawn_by_id(attacker_id)
	if attacker != null and attacker.is_clone and attacker.clone_owner_id > 0:
		return attacker.clone_owner_id
	return attacker_id


## True when the killing blow came from a player pawn or that player's clone.
func _attacker_is_player_pawn(attacker_id: int) -> bool:
	if attacker_id <= 0:
		return false
	var credit := _credit_attacker_id(attacker_id)
	if Game.players.has(credit):
		return true
	var attacker := _pawn_by_id(attacker_id)
	if attacker == null or attacker.is_mob:
		return false
	if attacker.is_clone:
		return attacker.clone_owner_id > 0 and Game.players.has(attacker.clone_owner_id)
	return false


func _broadcast_blood(attacker_pos: Vector3, crit: bool, killed: bool) -> void:
	var direction := global_position - attacker_pos
	if Game.preview:
		BloodFx.spurt(get_tree(), global_position, direction, crit, killed)
		return
	if Game.is_server and multiplayer.is_server():
		Game.broadcast_pawn_blood(global_position, direction, crit, killed)


func _hit_payload(result: Dictionary, attacker_id: int, attacker_pos: Vector3, direct: bool) -> Dictionary:
	return {
		"dealt": int(result.get("dealt", 0)),
		"mp_burn": int(result.get("mp_burn", 0)),
		"crit": bool(result.get("crit", false)),
		"killed": bool(result.get("killed", false)),
		"parried": bool(result.get("parried", false)),
		"evaded": bool(result.get("evaded", false)),
		"invuln": bool(result.get("invuln", false)),
		"attacker_id": attacker_id,
		"attacker_pos": attacker_pos,
		"direct": direct,
	}


## Deliver one hit/heal popup only to the attacker and the victim (battle-feel
## addendum). Preview fires locally when the solo player dealt or took it.
## Events with an `eth_fx` payload also notify nearby peers on the same floor/zone.
func _emit_hit_event(attacker_id: int, ev: Dictionary) -> void:
	var has_eth_fx := ev.has("eth_fx") and typeof(ev["eth_fx"]) == TYPE_DICTIONARY
	var has_content := has_eth_fx or int(ev.get("dealt", 0)) > 0 or int(ev.get("mp_burn", 0)) > 0 \
		or int(ev.get("heal", 0)) > 0 or int(ev.get("mp_restore", 0)) > 0 \
		or bool(ev.get("parried", false)) or bool(ev.get("evaded", false)) or bool(ev.get("invuln", false))
	if not has_content:
		return
	var credit_attacker := attacker_id
	var attacker_pawn := _pawn_by_id(attacker_id)
	if attacker_pawn != null and attacker_pawn.is_clone and attacker_pawn.clone_owner_id > 0:
		credit_attacker = attacker_pawn.clone_owner_id
	if Game.preview:
		# In preview, the solo human pawn has owner_id == 1 and is_mob == false.
		if has_eth_fx or (not is_mob and not is_clone) or credit_attacker == 1:
			_on_hit_event(ev)
		return
	if not (Game.is_server and multiplayer.is_server()):
		return
	var sent := {}
	if not is_mob and not is_clone and Game.players.has(owner_id):
		Game.send_pawn_hit_event(owner_id, owner_id, ev)
		sent[owner_id] = true
	if credit_attacker > 0 and not sent.has(credit_attacker) and Game.players.has(credit_attacker):
		Game.send_pawn_hit_event(credit_attacker, owner_id, ev)
		sent[credit_attacker] = true
	if has_eth_fx:
		for node in get_tree().get_nodes_in_group("players"):
			var peer_pawn := node as CharacterBody3D
			if peer_pawn == null or bool(peer_pawn.get("is_mob")) or bool(peer_pawn.get("is_clone")):
				continue
			var pid: int = int(peer_pawn.get("owner_id"))
			if sent.has(pid) or not Game.players.has(pid):
				continue
			if absf(peer_pawn.position.y - position.y) > 50.0:
				continue
			Game.send_pawn_hit_event(pid, owner_id, ev)
			sent[pid] = true


func _on_hit_event(ev: Dictionary) -> void:
	CombatText.spawn_event(get_tree(), global_position, ev)
	if ev.has("eth_fx") and typeof(ev["eth_fx"]) == TYPE_DICTIONARY:
		EthVfx.spawn_from_event(get_tree(), self, ev["eth_fx"] as Dictionary)
	var dealt := int(ev.get("dealt", 0))
	if not bool(ev.get("direct", false)) or dealt <= 0:
		return
	var crit := bool(ev.get("crit", false))
	var killed := bool(ev.get("killed", false))
	var max_hp := maxi(1, int(state.get("max_hp", 100)))
	var flinch := BattleMotion.should_play_hit_flinch(dealt, max_hp, crit, _action_kind, _action_anim_left)
	AudioDirector.play_pawn("hit", self, 1.0, 3.0 if crit else 0.0)
	if flinch:
		var clip := _anim_hit if not _anim_hit.is_empty() else "Hit_A"
		var length := _clip_length(clip)
		var span := 0.42
		_play_action_anim(clip, span, length / span if length > 0.05 else 1.0, "hit", 0.20)
	var attacker_pos: Vector3 = ev.get("attacker_pos", position)
	var away := Vector3(position.x - attacker_pos.x, 0.0, position.z - attacker_pos.z)
	if away.length_squared() > 0.0001:
		var local_away := away.normalized().rotated(Vector3.UP, -rotation.y)
		var knock := RECOIL_DIST if flinch else RECOIL_DIST * 0.45
		_recoil_offset = local_away * knock
	if flinch or crit or killed:
		_hit_pause_left = HIT_PAUSE_CRIT if crit else HIT_PAUSE_TIME
	var attacker_id := int(ev.get("attacker_id", -1))
	var atk := _pawn_by_id(attacker_id)
	if arm != null:
		# This is my screen and I took the hit.
		if flinch or crit or killed:
			_trigger_shake(0.32 if crit else 0.16)
		if killed:
			ScreenFx.hurt(1.0)
			Hitstop.trigger(0.12)
		elif crit or dealt >= 15:
			ScreenFx.hurt(clampf(float(dealt) / 40.0, 0.35, 1.0))
			if crit:
				Hitstop.trigger(0.1)
	if atk != null and atk != self:
		if crit or killed or dealt >= 15:
			atk._hit_pause_left = HIT_PAUSE_CRIT if crit else HIT_PAUSE_TIME
		if atk.arm != null:
			# I landed this hit: heavier feedback on crits and kills.
			atk._trigger_shake(0.2 if crit else 0.12)
			if killed:
				ScreenFx.flash(Color(1.0, 0.9, 0.7))
				Hitstop.trigger(0.12)
				AudioDirector.play_pawn("hit", atk, 0.6, 4.0)
			elif crit:
				Hitstop.trigger(0.1)


## Server: push vitals when they changed. HP, life and invulnerability sync
## immediately; MP syncs when a whole point moved (regen runs every frame).
func _sync_vitals(now: float) -> void:
	if not (Game.is_server and multiplayer.is_server()) or not is_inside_tree():
		return
	var hp_now := int(state["hp"])
	var max_hp_now := int(state["max_hp"])
	var max_mp_now := int(state["max_mp"])
	var invuln := now < float(state["invuln_until"])
	var vital_change := hp_now != int(_vitals_mirror["hp"]) or alive != bool(_vitals_mirror["alive"]) \
		or invuln != bool(_vitals_mirror["invuln"]) \
		or max_hp_now != int(_vitals_mirror.get("max_hp", -1)) \
		or max_mp_now != int(_vitals_mirror.get("max_mp", -1))
	var mp_now := int(floor(float(state["mp"])))
	var mp_change := absi(mp_now - _last_mp_sent) >= 1
	if vital_change or mp_change:
		_vitals_mirror = {"hp": hp_now, "alive": alive, "invuln": invuln, "max_hp": max_hp_now, "max_mp": max_mp_now}
		_last_mp_sent = mp_now
		Game.broadcast_pawn_vitals(owner_id, float(state["hp"]), float(state["mp"]), alive, float(state["invuln_until"]), max_hp_now, max_mp_now)


func absi(value: int) -> int:
	return value if value >= 0 else -value


## Level, Perfect Party, and ETH Relic growth for a player pawn. Active across
## Infinity Tower, Solo Field, and War of Nations (base stats untouched when no
## ETH Relic is equipped).
## The level this pawn fights with. A clone borrows its owner's level.
func _hero_level() -> int:
	if is_clone and clone_owner_id > 0:
		return Game.pawn_level(clone_owner_id)
	return Game.pawn_level(owner_id)


func apply_hero_growth(sync_now: bool = true) -> void:
	if is_mob or is_clone or _is_bystander():
		return
	var hero_level := _hero_level()
	var base_hp := LevelRules.max_hp(class_code, hero_level)
	var base_mp := LevelRules.max_mp(class_code, hero_level)
	if Game.tower:
		base_hp = TowerData.scaled_stat(base_hp, Game.tower_perfect_party)
		base_mp = TowerData.scaled_stat(base_mp, Game.tower_perfect_party)
	var eq_stats := ItemRules.total_equipment_stats(Game.player_equipment(owner_id))
	var gear_def := int(eq_stats.get("def", 0))
	state["rpg_def"] = EthRelicRules.scale_def(gear_def, eth_relic)
	state["eth_def_bonus"] = EthRelicRules.def_multiplier(eth_relic) - 1.0
	var champ_mult := Game.champion_stat_multiplier(str(info.get("faction", "")))
	var new_hp := CastleWarRules.scale_stat(EthRelicRules.scale_stat(base_hp, eth_relic, false), champ_mult)
	var new_mp := CastleWarRules.scale_stat(EthRelicRules.scale_stat(base_mp, eth_relic, true), champ_mult)
	if state.has("statuses") and StatusEffects.has(state["statuses"], "eth_water", Game.sim_clock):
		var water_pct := StatusEffects.value(state["statuses"], "eth_water", "value")
		var water_bonus := maxi(1, int(round(float(new_hp) * water_pct)))
		(state["statuses"]["eth_water"] as Dictionary)["hp_bonus"] = float(water_bonus)
		new_hp += water_bonus
	var old_hp := maxi(1, int(state["max_hp"]))
	var old_mp := maxi(1, int(state["max_mp"]))
	if alive:
		state["hp"] = mini(new_hp, maxi(1, int(round(float(state["hp"]) * float(new_hp) / float(old_hp)))))
	else:
		state["hp"] = 0
	state["mp"] = minf(float(new_mp), float(state["mp"]) * float(new_mp) / float(old_mp))
	state["max_hp"] = new_hp
	state["max_mp"] = new_mp
	if sync_now:
		_sync_vitals(Game.sim_clock)


func apply_tower_growth(sync_now: bool = true) -> void:
	apply_hero_growth(sync_now)


func apply_eth_relic(relic: Dictionary, sync_now: bool = true) -> void:
	if is_mob or is_clone or _is_bystander():
		return
	eth_relic = EthRelicRules.sanitize_relic(relic)
	apply_hero_growth(sync_now)
	sync_eth_companion()


func sync_eth_companion() -> void:
	if DisplayServer.get_name() == "headless" or is_mob or is_clone or _is_bystander():
		return
	if not EthRelicRules.has_relic(eth_relic):
		if _eth_companion != null and is_instance_valid(_eth_companion):
			_eth_companion.queue_free()
		_eth_companion = null
		return
	if _eth_companion == null or not is_instance_valid(_eth_companion):
		_eth_companion = EthCompanion.new()
		_eth_companion.name = "EthCompanion"
		add_child(_eth_companion)
		_eth_companion.setup(eth_relic, true)
	else:
		_eth_companion.update_relic(eth_relic)


func pulse_eth_companion() -> void:
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(true)


## Crit chance this hero adds to every hit: the level's own steps. Refining
## no longer adds crit. Level 1 is 0, so a fresh hero never crits.
func _eth_crit_bonus() -> float:
	if is_mob or is_clone:
		return 0.0
	return LevelRules.crit_chance(_hero_level())


## Extra crit damage multiplier: +5 points per level.
func _eth_crit_mult_bonus() -> float:
	if is_mob or is_clone:
		return 0.0
	return LevelRules.crit_damage_bonus(_hero_level())


func _mark_combat(now: float) -> void:
	last_combat_t = now


func is_in_combat(now: float) -> bool:
	return (now - last_combat_t) <= EthRelicRules.COMBAT_WINDOW


func _eth_companion_world_pos() -> Vector3:
	if _eth_companion != null and is_instance_valid(_eth_companion):
		return _eth_companion.global_position
	var yaw := rotation.y
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	return global_position + right * EthCompanion.BASE_LOCAL_OFFSET.x + Vector3.UP * EthCompanion.BASE_LOCAL_OFFSET.y + forward * EthCompanion.BASE_LOCAL_OFFSET.z


## Attack elemental proc (+7..+20): refine% chance to fire an elemental attack
## (+50% of triggering hit as magic damage) and leave a 2 s elemental mark. If
## the target already holds a different element's mark from a different player
## within 2 s and is not combo-immune, triggers the paraelemental combo (Ice,
## Ooze, Magma, Ash) for 3 s (1.5 s on bosses) followed by 8 s combo immunity.
func _trigger_eth_element_proc(target_pawn: CharacterBody3D, result: Dictionary, now: float) -> void:
	if is_mob or is_clone or not EthRelicRules.has_relic(eth_relic):
		return
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(bool(result.get("crit", false)))
	if not EthRelicRules.is_elemental(eth_relic):
		return
	if _area_proc_active:
		if _area_proc_rolled:
			return
		_area_proc_rolled = true
	var proc := EthRelicRules.attack_proc_spec(eth_relic)
	if proc.is_empty():
		return
	if rng.randf() >= float(proc.get("chance", 0.0)):
		return
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(true)
	var el := str(proc.get("element", ""))
	var dealt := int(result.get("dealt", 0))
	if not target_pawn.alive or dealt <= 0:
		return
	var bonus := maxi(1, int(round(float(dealt) * float(proc.get("damage_ratio", EthRelicRules.ATTACK_PROC_RATIO)))))
	var proc_res: Dictionary = SkillEngine.damage(rng, {}, owner_id, target_pawn.state, bonus, "magic", now, false)
	var fx_data := {
		"kind": "attack",
		"element": el,
		"from_id": owner_id,
		"to_id": target_pawn.owner_id,
		"from_pos": _eth_companion_world_pos(),
		"to_pos": target_pawn.global_position,
	}
	var ev: Dictionary = target_pawn._hit_payload(proc_res, owner_id, position, false)
	ev["eth_fx"] = fx_data
	target_pawn._emit_hit_event(owner_id, ev)
	# Attack procs also activate the attacker's 5 s elemental buff (heal/buff procs never trigger attacks).
	var self_buff := EthRelicRules.buff_spec(eth_relic)
	if not self_buff.is_empty():
		_apply_eth_buff(self, self_buff, now)
	if bool(proc_res.get("killed", false)) and target_pawn.alive:
		target_pawn.after_damage(str(info.get("name", "?")), proc_res, owner_id, position, "magic", false)
		return
	target_pawn._sync_vitals(now)
	# Paraelemental mark & combo check.
	var t_statuses: Dictionary = target_pawn.state["statuses"]
	var triggered_combo := false
	if StatusEffects.has(t_statuses, "eth_mark", now):
		var mark: Dictionary = t_statuses["eth_mark"]
		var prev_el := str(mark.get("element", ""))
		var prev_owner := int(mark.get("owner_id", -1))
		if prev_owner != owner_id and prev_el != el and not StatusEffects.has(t_statuses, "combo_immune", now):
			var combo := EthRelicRules.combo_for(prev_el, el)
			if not combo.is_empty():
				triggered_combo = true
				t_statuses.erase("eth_mark")
				var is_boss: bool = bool(target_pawn.is_mob) and bool(target_pawn.info.get("boss", false))
				var dur := EthRelicRules.combo_duration(float(combo.get("duration", EthRelicRules.COMBO_TIME)), is_boss)
				var cname := str(combo.get("combo", ""))
				match cname:
					"ice":
						StatusEffects.apply(t_statuses, "freeze", now, dur, {"combo": "ice"})
					"ooze":
						StatusEffects.apply(t_statuses, "root", now, dur, {"combo": "ooze"})
						StatusEffects.apply(t_statuses, "slow", now, dur, {"value": float(combo.get("slow", EthRelicRules.OOZE_SLOW)), "combo": "ooze"})
					"magma":
						var burn_dps := maxf(float(combo.get("min_dps", EthRelicRules.MAGMA_MIN_DPS)), float(dealt) * float(combo.get("burn_ratio", EthRelicRules.MAGMA_BURN_RATIO)))
						StatusEffects.apply(t_statuses, "dot", now, dur, {
							"dps": burn_dps,
							"dtype": "magic",
							"interval": 1.0,
							"by": owner_id,
							"by_name": str(info.get("name", "?")),
							"combo": "magma",
						})
					"ash":
						StatusEffects.apply(t_statuses, "blind", now, dur, {"chance": 1.0, "block_cast": true, "combo": "ash"})
				StatusEffects.apply(t_statuses, "combo_immune", now, dur + float(combo.get("immune", EthRelicRules.COMBO_IMMUNE)))
				target_pawn._sync_status_flags(now)
				target_pawn._emit_hit_event(owner_id, {
					"attacker_id": owner_id,
					"direct": false,
					"eth_fx": {
						"kind": "combo",
						"combo": cname,
						"duration": dur,
						"to_id": target_pawn.owner_id,
						"to_pos": target_pawn.global_position,
					},
				})
	if not triggered_combo:
		t_statuses["eth_mark"] = {
			"until": now + EthRelicRules.MARK_WINDOW,
			"at": now,
			"element": el,
			"owner_id": owner_id,
		}


## Heal/buff elemental proc (+7..+20): when healing or buffing a target who
## dealt or took damage in the last 10 s, refine% chance to grant a 5 s buff
## to whoever was healed or buffed. Never triggers an attack proc.
func _trigger_eth_buff_proc(target_pawn: CharacterBody3D, now: float) -> void:
	if is_mob or is_clone or not EthRelicRules.is_elemental(eth_relic):
		return
	if target_pawn == null or not target_pawn.alive:
		return
	if not target_pawn.is_in_combat(now):
		return
	var spec := EthRelicRules.buff_spec(eth_relic)
	if spec.is_empty():
		return
	if rng.randf() >= float(spec.get("chance", 0.0)):
		return
	_apply_eth_buff(target_pawn, spec, now)


func _apply_eth_buff(target_pawn: CharacterBody3D, spec: Dictionary, now: float) -> void:
	if target_pawn == null or not target_pawn.alive or spec.is_empty():
		return
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(true)
	var el := str(spec.get("element", ""))
	var val := float(spec.get("value", 0.0))
	var dur := float(spec.get("duration", EthRelicRules.BUFF_TIME))
	var t_statuses: Dictionary = target_pawn.state["statuses"]
	match el:
		"fire":
			StatusEffects.apply(t_statuses, "eth_fire", now, dur, {"value": val})
		"water":
			var old_bonus := 0
			if StatusEffects.has(t_statuses, "eth_water", now):
				old_bonus = int(round(StatusEffects.value(t_statuses, "eth_water", "hp_bonus")))
			var base_max := maxi(1, int(target_pawn.state["max_hp"]) - old_bonus)
			var new_bonus := maxi(1, int(round(float(base_max) * val)))
			StatusEffects.apply(t_statuses, "eth_water", now, dur, {"value": val, "hp_bonus": float(new_bonus)})
			var delta_bonus := maxi(0, new_bonus - old_bonus)
			target_pawn.state["max_hp"] = base_max + new_bonus
			if delta_bonus > 0:
				target_pawn.state["hp"] = mini(int(target_pawn.state["max_hp"]), int(target_pawn.state["hp"]) + delta_bonus)
		"earth":
			StatusEffects.apply(t_statuses, "eth_earth", now, dur, {"value": val})
		"air":
			var was_air := StatusEffects.has(t_statuses, "eth_air", now)
			StatusEffects.apply(t_statuses, "eth_air", now, dur, {"value": val})
			if not was_air and target_pawn.state.has("next_cast"):
				var nc: Dictionary = target_pawn.state["next_cast"]
				for s_key in nc.keys():
					var s_idx := int(s_key)
					if s_idx <= 0:
						continue
					var ready_at := float(nc[s_key])
					if ready_at > now:
						var new_ready := now + (ready_at - now) * (1.0 - val)
						nc[s_key] = new_ready
						target_pawn._note_cast(s_idx, new_ready)
	target_pawn._sync_vitals(now)
	target_pawn._sync_status_flags(now)
	target_pawn._emit_hit_event(owner_id, {
		"attacker_id": owner_id,
		"direct": false,
		"eth_fx": {
			"kind": "buff",
			"element": el,
			"value": val,
			"duration": dur,
			"to_id": target_pawn.owner_id,
			"to_pos": target_pawn.global_position,
		},
	})


## Rescale a living tower creature when a teammate drops in mid-floor.
func rescale_tower_mob(party_size: int) -> void:
	if not Game.tower or not is_mob or not alive:
		return
	var floor_n := int(info.get("floor", Game.tower_floor))
	var new_hp := TowerData.boss_hp(class_code, floor_n, party_size) if bool(info.get("boss", false)) else TowerData.enemy_hp(class_code, floor_n, party_size)
	var old_hp := maxi(1, int(state["max_hp"]))
	if new_hp == old_hp:
		return
	state["hp"] = mini(new_hp, maxi(1, int(round(float(state["hp"]) * float(new_hp) / float(old_hp)))))
	state["max_hp"] = new_hp
	info["party_size"] = party_size
	_sync_vitals(Game.sim_clock)


## Each floor starts at the entrance, west-facing, not where the last fight ended.
func stand_at_tower_entrance(slot: int = 0, floor_n: int = -1) -> void:
	var fn := floor_n if floor_n > 0 else maxi(1, int(info.get("tower_floor", Game.tower_floor)))
	info["tower_floor"] = fn
	position = TowerData.entrance_on_floor(slot, fn)
	rotation.y = -PI / 2.0
	velocity = Vector3.ZERO
	intent = Vector2.ZERO
	_cam_yaw = PI / 2.0


## Server: revive downed teammates and line them at that floor's entrance.
func revive_for_tower_floor(slot: int = 0, floor_n: int = -1) -> void:
	if not alive:
		_server_revive(Game.sim_clock + RespawnRules.INVULN_SECONDS)
	apply_tower_growth()
	stand_at_tower_entrance(slot, floor_n)
	_note_position()
	if Game.is_server and multiplayer.is_server() and owner_id > 0:
		Game.send_pawn_tower_entrance(owner_id)


func apply_sync_tower_entrance() -> void:
	_cam_yaw = PI / 2.0
	_apply_camera_rig()


## Outgoing damage scaling: ATK from the character level (25 + 5 per level,
## relative to today's 25) plus equipped ETH Relic damage & elemental
## floor-weakness multiplier. Active in every mode.
func tower_outgoing(amount: int) -> int:
	if is_mob:
		if (Game.tower or bool(info.get("dungeon_mob", false))) and amount > 0:
			var eff_floor := int(info.get("eff_floor", info.get("floor", Game.tower_floor)))
			return TowerData.scale_mob_damage(amount, eff_floor, bool(info.get("boss", false)))
		return amount
	if amount <= 0:
		return amount
	var out := LevelRules.scale_damage(amount, _hero_level())
	if EthRelicRules.has_relic(eth_relic):
		var weakness := ""
		if Game.tower:
			weakness = str(TowerFloors.spec(Game.tower_floor).get("weakness", ""))
		elif Game.is_mmorpg_active():
			var zid := str(info.get("zone_id", ZoneRules.zone_for_y(position.y)))
			if DungeonRules.is_dungeon_zone(zid):
				weakness = str(DungeonRules.dungeon_spec(zid).get("weakness", ""))
		out = EthRelicRules.scale_damage(out, eth_relic, weakness)
	var champ_mult := Game.champion_stat_multiplier(str(info.get("faction", "")))
	if champ_mult > 1.0:
		out = CastleWarRules.scale_stat(out, champ_mult)
	return out


## Push the status flags and full status deadlines when they changed. Preview
## has no RPC peer, so the mirrors are written locally in the same frame.
func _sync_status_flags(now: float) -> void:
	var flags := StatusEffects.flags(state["statuses"], now)
	var spd := StatusEffects.speed_factor(state["statuses"], now)
	flags["speed_factor"] = spd
	var active := StatusEffects.visible_statuses(state["statuses"], now)
	if Game.preview:
		_flag_mirror = flags
		_synced_speed_factor = spd
		_status_mirror = active
		_apply_visual_state()
		return
	if not (Game.is_server and multiplayer.is_server()):
		return
	var changed := false
	for key in flags:
		if key == "speed_factor":
			if absf(float(flags[key]) - float(_flag_mirror.get(key, 1.0))) > 0.01:
				changed = true
		elif bool(flags[key]) != bool(_flag_mirror.get(key, false)):
			changed = true
	if changed:
		_flag_mirror = flags
		_synced_speed_factor = spd
		Game.broadcast_pawn_status(owner_id, flags)
	if _statuses_changed(active, _status_mirror):
		_status_mirror = active
		Game.broadcast_pawn_statuses(owner_id, active)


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

## Runs before the HUD. A right-click release over the skill bar is consumed
## there, so the look-capture has to be cleared here or the cursor stays hidden
## after the pawn is gone and the menu is back.
func _input(event: InputEvent) -> void:
	if arm != null and event is InputEventKey:
		var key_event := event as InputEventKey
		var key := key_event.keycode
		if key_event.pressed and not key_event.echo and (key == KEY_TAB or key == KEY_BACKTAB):
			# Chat and the shop keep the key, but it never walks their buttons.
			if not _chat_focused() and not Game.ui_modal_open:
				_cycle_lock(key_event.shift_pressed or key == KEY_BACKTAB)
			get_viewport().set_input_as_handled()
			return
	if arm == null:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT and not button.pressed:
			var was_down := _rmb_down
			var was_dragging := _rmb_dragging
			_rmb_down = false
			_rmb_dragging = false
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if was_down and not was_dragging and not _chat_focused() and not Game.ui_modal_open:
				_on_right_click_release(button.position)
		return
	if event is InputEventMouseMotion and _rmb_down:
		if _chat_focused() or Game.ui_modal_open:
			_rmb_down = false
			_rmb_dragging = false
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return
		var motion := event as InputEventMouseMotion
		if not _rmb_dragging:
			if motion.position.distance_to(_rmb_press_pos) < RMB_DRAG_THRESHOLD:
				return
			_rmb_dragging = true
			Game.close_player_menu()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var sens := CAM_SENS * float(Game.settings.get("cam_sensitivity", 1.0))
		var y_sign := -1.0 if bool(Game.settings.get("invert_y", false)) else 1.0
		_cam_yaw -= motion.relative.x * sens
		_cam_pitch = clampf(_cam_pitch - motion.relative.y * sens * y_sign, CAM_PITCH_MIN, CAM_PITCH_MAX)
		_apply_camera_rig()


func _unhandled_input(event: InputEvent) -> void:
	if arm == null:
		return
	if Game.ui_modal_open:
		_rmb_down = false
		_rmb_dragging = false
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if _chat_focused():
		_rmb_down = false
		_rmb_dragging = false
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_target_dist = clampf(_cam_target_dist - 0.8, CAM_DIST_MIN, CAM_DIST_MAX)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_target_dist = clampf(_cam_target_dist + 0.8, CAM_DIST_MIN, CAM_DIST_MAX)
		elif button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			Game.close_player_menu()
			_on_left_click(button.double_click)
			get_viewport().set_input_as_handled()
		elif button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_down = true
			_rmb_dragging = false
			_rmb_press_pos = button.position
			Game.close_player_menu()
	elif event is InputEventKey and not event.echo:
		var key_event := event as InputEventKey
		var key := key_event.keycode
		if key_event.pressed:
			if key == KEY_1:
				engage_attack()
			elif key == KEY_SPACE:
				if Game.preview:
					queued_jump = true
				else:
					if _uses_csp():
						queued_jump = true
					Game.send_jump()
			elif key == KEY_ESCAPE:
				var hud_check := get_tree().get_first_node_in_group("hud")
				if hud_check != null and hud_check.has_method("is_player_menu_open") and hud_check.is_player_menu_open():
					Game.close_player_menu()
					get_viewport().set_input_as_handled()
					return
				var had_target_or_aim := target_id > 0 or held_slot > 0 or _buffered_slot >= 0
				if had_target_or_aim:
					clear_lock()
					held_slot = 0
					_buffered_slot = -1
					if _aim_indicator != null:
						_aim_indicator.hide_all()
				else:
					var hud_node := get_tree().get_first_node_in_group("hud")
					if hud_node != null and hud_node.has_method("open_hud_panel"):
						Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
						hud_node.open_hud_panel("esc")
				get_viewport().set_input_as_handled()
			else:
				var potion_index := _potion_shortcut(key)
				if potion_index >= 0 and not str(Game.potion_slots[potion_index]).is_empty():
					request_potion(potion_index)
					get_viewport().set_input_as_handled()
				else:
					var slot := _key_to_slot(key)
					if slot >= 1:
						var skill := _skill(slot)
						if bool(skill.get("active", false)):
							if _should_cast_on_press(skill):
								engage_skill(slot)
							else:
								held_slot = slot
								if _aim_indicator != null:
									_aim_indicator.show_skill(skill)
		else:
			var released_potion := _potion_shortcut(key)
			if released_potion >= 0 and not str(Game.potion_slots[released_potion]).is_empty():
				pass
			else:
				var released_slot := _key_to_slot(key)
				if released_slot >= 1 and released_slot == held_slot:
					engage_skill(released_slot)


## Left click locks the body under the cursor. Empty floor clears the lock
## and walks there. A double click on an enemy also turns Auto on, so the
## pawn walks in and swings. A ground skill that is already armed releases
## on that click: on the locked enemy's feet when the click hit them and
## they are in range, or on the ground point when the click missed everybody.
func _on_left_click(double_click: bool = false) -> void:
	var body := _pawn_under_cursor()
	var armed := held_slot > 0 and AimShapes.places_on_ground(_skill(held_slot))
	if body != null:
		_clear_click_walk()
		if (Game.is_peacetime_castle() or Game.is_mmorpg_active()) and (CastleLayout.is_castle_npc_id(body.owner_id) or ZoneRules.is_zone_npc_id(body.owner_id)):
			var npc_ui := get_tree().get_first_node_in_group("castle_npc_ui")
			if npc_ui != null and npc_ui.has_method("open_npc_by_id"):
				npc_ui.open_npc_by_id(body.owner_id)
			return
		_try_lock(body)
		if double_click and target_id == body.owner_id and _is_enemy(body):
			auto_attack = true
		if armed and _enemy_in_range(_skill(held_slot)):
			var foe := _focus_pawn(true)
			if foe != null:
				_release_ground_at(Vector2(foe.position.x, foe.position.z))
		return
	clear_lock()
	if not armed:
		_begin_click_walk()
		return
	var skill := _skill(held_slot)
	var hit := _ground_under_cursor()
	var flat := Vector2(hit.x - position.x, hit.z - position.z)
	if hit.is_finite() and AimRules.in_skill_range(flat.length(), float(skill.get("range", 0.0))):
		_release_ground_at(Vector2(hit.x, hit.z))


func _release_ground_at(point: Vector2) -> void:
	var slot := held_slot
	held_slot = 0
	if _aim_indicator != null:
		_aim_indicator.hide_all()
	_pending_has_point = true
	_pending_point = point
	request_cast(slot)


## The Golpe slot, from key 1 or a click on that slot. An enemy lock turns
## Auto on, the same as a double left click. An ally, an empty lock, and a
## scenario row stay a single swing.
func engage_attack() -> void:
	if not _ray_fallback:
		var locked := _valid_lock()
		if locked != null and _is_enemy(locked):
			auto_attack = true
			return
	var now := Game.clock()
	var ready_at := float((state.get("next_cast", {}) as Dictionary).get(0, 0.0))
	if not _ray_fallback and now < ready_at and (ready_at - now) <= BattleMotion.INPUT_BUFFER_WINDOW:
		_buffered_slot = 0
		_buffered_until = now + BattleMotion.INPUT_BUFFER_WINDOW
		return
	_buffered_slot = -1
	request_cast(0)


## Whether pressing a skill key should fire immediately instead of holding an
## aim reticle until release. Everything except un-locked ground placement
## fires on the key-down edge for zero release lag.
func _should_cast_on_press(skill: Dictionary) -> bool:
	if _ray_fallback:
		return true
	if AimShapes.places_on_ground(skill):
		return _focus_pawn(true) != null
	return true


## Drain a buffered attack or skill press as soon as its cooldown / brief CC
## clears within the buffer window.
func _tick_input_buffer() -> void:
	if _buffered_slot < 0:
		return
	var now := Game.clock()
	if not alive or Game.tower_hold or now > _buffered_until:
		_buffered_slot = -1
		return
	var slot := _buffered_slot
	if slot == 0:
		var ready_at := float((state.get("next_cast", {}) as Dictionary).get(0, 0.0))
		if now < ready_at:
			return
		var statuses: Dictionary = {}
		if Game.preview:
			statuses = state["statuses"]
		else:
			for key in _status_mirror:
				statuses[str(key)] = {"until": float(_status_mirror[key]), "at": 0.0}
		if not StatusEffects.can_act(statuses, now):
			return
		_buffered_slot = -1
		request_cast(0)
		return
	var skill := _skill(slot)
	if skill.is_empty():
		_buffered_slot = -1
		return
	var reason := _skill_block_reason(slot, skill)
	if reason == "cooldown" or reason == "cc":
		return
	_buffered_slot = -1
	if reason.is_empty():
		engage_skill(slot)


## One bar click or key. A ready skill that needs range walks in and casts
## once. A self skill casts here. A ground skill with nobody locked stays
## armed so the next left click can place it.
func cast_slot(slot: int) -> void:
	if slot <= 0:
		engage_attack()
		return
	engage_skill(slot)


func engage_skill(slot: int) -> void:
	var skill := _skill(slot)
	if skill.is_empty() or not bool(skill.get("active", false)):
		held_slot = 0
		if _aim_indicator != null:
			_aim_indicator.hide_all()
		return
	if _ray_fallback:
		_finish_ready_cast(slot)
		return
	var block := _skill_block_reason(slot, skill)
	if not block.is_empty():
		if block == "shards":
			_hint_no_shard()
		if block == "level":
			_hint_skill_locked(slot)
		if block == "unlearned":
			var hint_hud := get_tree().get_first_node_in_group("hud")
			if hint_hud != null and hint_hud.has_method("hint"):
				hint_hud.hint(Locale.line(Game.lang, "unlearned"))
		if block == "cooldown" or block == "cc":
			_buffered_slot = slot
			_buffered_until = Game.clock() + BattleMotion.INPUT_BUFFER_WINDOW
		held_slot = 0
		if _aim_indicator != null:
			_aim_indicator.hide_all()
		return
	_buffered_slot = -1
	var kind := str(skill.get("target", "self"))
	var skill_range := float(skill.get("range", 0.0))
	if kind == "ally":
		var ally := _focus_pawn(false)
		if ally != null and ally != self and not AimRules.in_skill_range(_flat_to(ally), skill_range):
			_begin_approach(slot)
			return
		_finish_ready_cast(slot)
		return
	if AimShapes.places_on_ground(skill):
		var placed := _focus_pawn(true)
		if placed == null:
			held_slot = slot
			_clear_approach()
			if _aim_indicator != null:
				_aim_indicator.show_skill(skill)
			return
		if not AimRules.in_skill_range(_flat_to(placed), skill_range):
			_begin_approach(slot)
			return
		_finish_ready_cast(slot)
		return
	if kind == "enemy" or kind == "dash" or str(skill.get("delivery", "")) == "projectile":
		var aimed := _focus_pawn(true)
		if aimed == null or aimed == self:
			_clear_approach()
			held_slot = 0
			if _aim_indicator != null:
				_aim_indicator.hide_all()
			_hint_no_target()
			return
		if not AimRules.in_skill_range(_flat_to(aimed), skill_range):
			_begin_approach(slot)
			return
		_finish_ready_cast(slot)
		return
	_finish_ready_cast(slot)


func _finish_ready_cast(slot: int) -> void:
	_clear_approach()
	held_slot = 0
	if _aim_indicator != null:
		_aim_indicator.hide_all()
	request_cast(slot)


func _begin_approach(slot: int) -> void:
	_approach_slot = slot
	held_slot = 0
	if _aim_indicator != null:
		_aim_indicator.hide_all()


func _clear_approach() -> void:
	_approach_slot = -1


func clear_lock() -> void:
	target_id = 0
	_clear_approach()


## Keys when any are held. Otherwise, while Auto is on, a step toward the
## locked enemy until the swing can reach. A held key wins for that moment.
func steer_intent() -> Vector2:
	if Game.tower_hold:
		_chase_holding = false
		return Vector2.ZERO
	var keys := camera_intent()
	if keys.length() > 0.1:
		_chase_holding = false
		_clear_click_walk()
		return keys
	if not alive or is_mob:
		_chase_holding = false
		_clear_approach()
		_clear_click_walk()
		return Vector2.ZERO
	var statuses: Dictionary = state.get("statuses", {})
	if not StatusEffects.can_move(statuses, Game.clock()):
		return Vector2.ZERO
	var approach := _approach_vector()
	if approach.length() > 0.01:
		return approach
	var clicked := _click_walk_vector()
	if clicked.length() > 0.01:
		return clicked
	if not auto_attack:
		_chase_holding = false
		return Vector2.ZERO
	var foe := _enemy_to_face()
	if foe == null:
		_chase_holding = false
		return Vector2.ZERO
	var flat := Vector2(foe.position.x - position.x, foe.position.z - position.z)
	var dist := flat.length()
	if dist < 0.05 or not _should_chase(dist):
		return Vector2.ZERO
	return flat / dist


## The enemy this pawn stares at: the local lock on the owning view, the
## id the client sent once the server is the authority.
func _enemy_to_face() -> CharacterBody3D:
	if is_mob:
		return null
	if arm != null or Game.preview:
		var locked := _valid_lock()
		if locked != null and _is_enemy(locked):
			return locked
		return null
	if face_lock == 0:
		return null
	var pawn := _pawn_by_id(face_lock)
	if pawn == null or pawn == self or not pawn.alive or not _is_enemy(pawn) or pawn.stealthed():
		return null
	return pawn


func face_lock_id() -> int:
	var foe := _enemy_to_face()
	return foe.owner_id if foe != null else 0


## Walk in from outside the attack window, and keep walking until the stop
## distance, so the pawn does not stutter on the edge. Archer and both
## mages share AimRules.chase_window: stop at 16 m, inside the 20 m shot.
func _should_chase(dist: float) -> bool:
	var window := AimRules.chase_window(class_code)
	var outer := window.x
	var inner := window.y
	if _chase_holding:
		if dist <= inner:
			_chase_holding = false
			return false
		return true
	if dist > outer:
		_chase_holding = true
		return true
	return false


## A step toward the skill being walked to, or zero once that cast can land.
## Auto's closer chase takes over on the next steer, after this returns zero.
func _approach_vector() -> Vector2:
	if _approach_slot < 1:
		return Vector2.ZERO
	var skill := _skill(_approach_slot)
	if skill.is_empty():
		_clear_approach()
		return Vector2.ZERO
	var reason := _skill_block_reason(_approach_slot, skill)
	if reason == "cc":
		return Vector2.ZERO
	if not reason.is_empty():
		_clear_approach()
		return Vector2.ZERO
	var body := _approach_body(skill)
	if body == null:
		_clear_approach()
		return Vector2.ZERO
	var flat := Vector2(body.position.x - position.x, body.position.z - position.z)
	var dist := flat.length()
	if dist < 0.05 or dist <= _approach_stop(skill):
		return Vector2.ZERO
	return flat / dist


func _approach_body(skill: Dictionary) -> CharacterBody3D:
	if str(skill.get("target", "self")) == "ally":
		var ally := _focus_pawn(false)
		if ally == null or ally == self:
			return null
		return ally
	return _focus_pawn(true)


func _approach_stop(skill: Dictionary) -> float:
	var reach := maxf(0.0, float(skill.get("range", 0.0)))
	return clampf(reach - APPROACH_INSET, 0.05, maxf(0.05, reach - 0.05))


## Cast the walked skill once it is inside its stop. Root and stun pause it.
func _tick_approach() -> void:
	if _approach_slot < 1 or not alive:
		return
	var skill := _skill(_approach_slot)
	if skill.is_empty():
		_clear_approach()
		return
	var reason := _skill_block_reason(_approach_slot, skill)
	if reason == "cc":
		return
	if not reason.is_empty():
		_clear_approach()
		return
	var body := _approach_body(skill)
	if body == null:
		_clear_approach()
		return
	var reach := float(skill.get("range", 0.0))
	var dist := _flat_to(body)
	if dist > _approach_stop(skill) or not AimRules.in_skill_range(dist, reach):
		return
	var slot := _approach_slot
	if AimShapes.places_on_ground(skill):
		_pending_has_point = true
		_pending_point = Vector2(body.position.x, body.position.z)
	_clear_approach()
	request_cast(slot)


## Why a skill must not be walked or cast. Empty means it can fire now.
## "cc" pauses a walk that has already started.
func _skill_block_reason(slot: int, skill: Dictionary) -> String:
	var statuses: Dictionary = {}
	if Game.preview:
		statuses = state["statuses"]
	else:
		for key in _status_mirror:
			statuses[str(key)] = {"until": float(_status_mirror[key]), "at": 0.0}
	var next_cast: Dictionary = state["next_cast"]
	var caster := {
		"alive": bool(state.get("alive", true)),
		"mp": float(state.get("mp", 0.0)),
		"statuses": statuses,
		"next_cast": next_cast,
		"shards": Game.eth_shards,
	}
	return SkillEngine.can_cast(_gated_caster(caster), skill, slot, Game.clock(), Game.c_phase != "encerrada")


## Smooth yaw toward the locked enemy. The camera rig runs after this and
## subtracts the body yaw, so the orbit stays put.
func _turn_toward_lock(delta: float) -> void:
	var foe := _enemy_to_face()
	if foe == null:
		return
	var flat := Vector2(foe.position.x - position.x, foe.position.z - position.z)
	if flat.length() < 0.05:
		return
	var want := atan2(flat.x, flat.y)
	rotation.y = BattleMotion.step_facing_yaw(rotation.y, want, delta, BattleMotion.LOCK_TURN_RATE)


## Auto repeats the Golpe edge while a living enemy is locked and in reach.
## Out of range it waits, so the 0.8 s cooldown is not spent on a miss.
func _tick_auto_attack() -> void:
	if not auto_attack or not alive or Game.tower_hold:
		return
	var now := Game.clock()
	if now < _auto_next:
		return
	var ready_at := 0.0
	if state.has("next_cast"):
		ready_at = float((state["next_cast"] as Dictionary).get(0, 0.0))
	if now < ready_at:
		return
	var locked := _valid_lock()
	if locked == null or not _is_enemy(locked):
		return
	var dist := _flat_to(locked)
	var melee := AimRules.in_skill_range(dist, SkillData.ATTACK_RANGE)
	var ranged := AimRules.basic_attack_mode(class_code, dist) != "melee"
	if not melee and not ranged:
		return
	_auto_next = now + SkillData.ATTACK_COOLDOWN
	if Game.preview:
		queued_swing = true
		queued_swing_target = locked.owner_id
		queued_from_auto = true
	else:
		Game.send_attack(locked.owner_id, true)


## One cast request from the owning client, by key or by a HUD slot.
## The locked pawn is who the skill hits. A scenario row with no lock still
## uses the forward ray. Slot 0 always swings: the locked enemy inside the
## 30 m window rides along.
func request_cast(slot: int) -> void:
	if slot == 0:
		var aimed_id := _swing_target_id()
		if Game.preview:
			queued_swing = true
			queued_swing_target = aimed_id
			queued_from_auto = false
		else:
			Game.send_attack(aimed_id, false)
		return
	var skill := _skill(slot)
	if skill.is_empty() or not bool(skill.get("active", false)):
		_pending_has_point = false
		return
	var has_point := _pending_has_point
	var point := _pending_point
	_pending_has_point = false
	var delivery := str(skill.get("delivery", "instant"))
	var kind := str(skill.get("target", "self"))
	var aim_id := 0
	var aim_yaw := _camera_aim_yaw()
	var skill_range := float(skill.get("range", 0.0))
	if AimShapes.places_on_ground(skill) and not has_point:
		var grounded := _focus_pawn(true)
		if grounded != null:
			var ground_flat := Vector2(grounded.position.x - position.x, grounded.position.z - position.z)
			if AimRules.in_skill_range(ground_flat.length(), skill_range):
				has_point = true
				point = Vector2(grounded.position.x, grounded.position.z)
				aim_id = grounded.owner_id
				aim_yaw = atan2(ground_flat.x, ground_flat.y)
	if AimShapes.places_on_ground(skill) and has_point:
		var flat := Vector2(point.x - position.x, point.y - position.z)
		if not AimRules.in_skill_range(flat.length(), skill_range):
			return
		aim_yaw = atan2(flat.x, flat.y)
	elif delivery == "projectile":
		var shot := _focus_pawn(true)
		if shot != null:
			var shot_flat := Vector2(shot.position.x - position.x, shot.position.z - position.z)
			if AimRules.in_skill_range(shot_flat.length(), skill_range):
				aim_id = shot.owner_id
				aim_yaw = atan2(shot_flat.x, shot_flat.y)
			elif not _ray_fallback:
				return
		elif not _ray_fallback:
			_hint_no_target()
			return
	elif delivery != "projectile" and (kind == "enemy" or kind == "dash"):
		var aimed := _focus_pawn(true)
		if aimed == null or aimed == self:
			if not _ray_fallback:
				_hint_no_target()
			return
		var body_flat := Vector2(aimed.position.x - position.x, aimed.position.z - position.z)
		if not AimRules.in_skill_range(body_flat.length(), skill_range):
			return
		aim_id = aimed.owner_id
	elif kind == "ally":
		var ally := _focus_pawn(false)
		if ally != null and ally != self and _flat_to(ally) <= skill_range:
			aim_id = ally.owner_id
	if Game.preview:
		queued_cast_slot = slot
		queued_cast_target = aim_id
		queued_cast_yaw = aim_yaw
		queued_cast_point = point
		queued_cast_has_point = has_point
	else:
		Game.send_cast(slot, aim_id, aim_yaw, point.x, point.y, has_point)


## Keys 8, 9, 0, then 7. Key 7 stays the ultimate until a potion is put there.
func _potion_shortcut(key: int) -> int:
	var keys := [KEY_8, KEY_9, KEY_0, KEY_7]
	for i in keys.size():
		if key == keys[i]:
			return i
	return -1


func request_potion(index: int) -> void:
	if arm == null or not alive or Game.tower_hold:
		return
	if Game.preview:
		var reason := Game.drink_local(self, index)
		if reason != "":
			_potion_hint(reason, str(Game.potion_slots[index]) if index >= 0 and index < Game.potion_slots.size() else "")
		return
	Game.send_potion(index)


func _potion_hint(reason: String, sku: String) -> void:
	var key := "drink_empty"
	if reason == "cooldown":
		key = "drink_cooldown"
	elif reason == "full":
		key = "drink_full_hp" if str(PotionRules.sku(sku).get("kind", "hp")) == "hp" else "drink_full_mp"
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(Locale.line(Game.lang, key))


func _key_to_slot(key: int) -> int:
	# Keys 2 through 7 are kit slots 1 through 6. Paladin's special is key 7.
	for slot in range(1, 7):
		if key == KEY_2 + slot - 1:
			return slot
	return -1


func _creature_code() -> String:
	return str(info.get("creature", "")) if is_mob else ""


func _has_mob_kit() -> bool:
	return is_mob and MobKits.has_kit(_creature_code())


func _skill(slot: int) -> Dictionary:
	if _has_mob_kit():
		return MobKits.get_slot(_creature_code(), slot)
	var lv := _progression_level()
	if lv < 0:
		return SkillData.get_class_slot(class_code, slot, evolutions)
	return SkillData.get_class_slot(class_code, slot, SkillProgressionRules.filter_evolutions_for_level(class_code, evolutions, lv))


## The level that gates this pawn's skills, or -1 when nothing is gated
## (mobs, clones, bystanders, the War demo and the autotest rows).
func _progression_level() -> int:
	if is_mob or is_clone or _is_bystander() or not Game.skill_progression_enforced():
		return -1
	return LevelRules.clamp_level(Game.pawn_level(owner_id))


## The caster view `SkillEngine.can_cast` reads, with the level gate when it applies.
func _gated_caster(caster: Dictionary) -> Dictionary:
	var lv := _progression_level()
	if lv < 0:
		return caster
	var view := caster.duplicate()
	view["level"] = lv
	view["learned_skills"] = Game.pawn_learned_skills(owner_id)
	return view


## How long the ground circle stays. A rider (silence, stun, blind, sleep)
## keeps it for that window. An instant hit keeps it long enough to read.
func _area_mark_time(skill: Dictionary) -> float:
	for key in ["silence", "stun", "blind", "sleep"]:
		var seconds := float(skill.get(key, 0.0))
		if seconds > 0.0:
			return seconds
	return 1.5


func _mark_area(at: Vector3, radius: float, seconds: float, tag := "", skill_key := "") -> void:
	var evo := ""
	if not skill_key.is_empty():
		var picks := SkillData.parse_evolutions(str(info.get("evolutions", "")))
		evo = str(picks.get(skill_key, ""))
	Game.announce_area(at, radius, seconds, tag, skill_key, {
		"evolution": evo,
		"caster_faction": str(info.get("faction", "")),
	})


## Floor under the cursor, from the environment collision. Infinite on a miss,
## so a click on the sky does not start a walk. The y=0 plane is wrong on a
## Tower floor, which sits hundreds of metres up.
func _floor_under_cursor() -> Vector3:
	var cam := _view_camera()
	if cam == null:
		return Vector3(INF, INF, INF)
	var space := get_world_3d().direct_space_state
	if space == null:
		return Vector3(INF, INF, INF)
	var from := cam.project_ray_origin(get_viewport().get_mouse_position())
	var dir := cam.project_ray_normal(get_viewport().get_mouse_position())
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 80.0)
	query.collision_mask = 1
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return Vector3(INF, INF, INF)
	return hit.position


func _begin_click_walk() -> void:
	var hit := _floor_under_cursor()
	if not hit.is_finite():
		_clear_click_walk()
		return
	_click_goal = Vector2(hit.x, hit.z)
	_click_goal_y = hit.y
	_click_walking = true
	if _click_ring != null and _click_ring.mesh == null:
		_click_ring.mesh = AimIndicator.ring_mesh(0.55, Color(0.95, 0.82, 0.35))
	if _click_ring != null:
		_click_ring.visible = true
		_click_ring.global_position = Vector3(_click_goal.x, _click_goal_y + 0.05, _click_goal.y)


func _clear_click_walk() -> void:
	_click_walking = false
	if _click_ring != null:
		_click_ring.visible = false


## A step toward the clicked floor point. Zero, and the order ends, once the
## pawn is standing on it. Keys and a new lock cancel it before this runs.
func _click_walk_vector() -> Vector2:
	if not _click_walking:
		return Vector2.ZERO
	var flat := _click_goal - Vector2(position.x, position.z)
	if flat.length() <= CLICK_WALK_STOP:
		_clear_click_walk()
		return Vector2.ZERO
	return flat / flat.length()


## Where the cursor meets the active floor plane. Infinite when the ray misses.
func _ground_under_cursor() -> Vector3:
	var cam := _view_camera()
	if cam == null:
		return Vector3(INF, 0.0, INF)
	var origin := cam.project_ray_origin(get_viewport().get_mouse_position())
	var dir := cam.project_ray_normal(get_viewport().get_mouse_position())
	if absf(dir.y) < 0.00001:
		return Vector3(INF, 0.0, INF)
	var plane_y := _stand_floor_y()
	var t := (plane_y - origin.y) / dir.y
	if t < 0.0:
		return Vector3(INF, 0.0, INF)
	var hit := origin + dir * t
	return Vector3(hit.x, plane_y, hit.z)


## Screen position of the reticle. Not the viewport center: that pixel is the
## character, because the orbit camera looks at the body.
func aim_screen_point() -> Vector2:
	var rect := get_viewport().get_visible_rect()
	return rect.position + Vector2(rect.size.x * 0.5, rect.size.y * AIM_SCREEN_Y)


## The camera's ground direction: the same vector W moves along at this yaw.
func _camera_aim_yaw() -> float:
	var look := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, _cam_yaw)
	return atan2(look.x, look.z)


## Enemy the Golpe should face. The lock wins. A scenario row with no lock
## still uses the forward ray. The keyboard player with nobody locked swings
## the frontal arc and sends 0.
func _swing_target_id() -> int:
	var locked := _valid_lock()
	if locked != null and _is_enemy(locked) and _flat_to(locked) <= TARGET_RANGE:
		return locked.owner_id
	if _ray_fallback:
		return _aimed_enemy_id(TARGET_RANGE)
	return 0


## The locked pawn when it is the kind this skill wants. A scenario row with
## no lock still reads the forward ray. A lock of the other kind does not
## fall through to that ray.
func _focus_pawn(enemies: bool) -> CharacterBody3D:
	var locked := _valid_lock()
	if locked != null:
		if _is_enemy(locked) == enemies:
			return locked
		return null
	if not _ray_fallback:
		return null
	var ray := _pawn_under_crosshair()
	if ray == null or ray == self or _is_enemy(ray) != enemies:
		return null
	return ray


func _valid_lock() -> CharacterBody3D:
	if target_id == 0:
		return null
	var locked := _pawn_by_id(target_id)
	if locked == null or locked == self or not locked.alive or (_is_enemy(locked) and locked.stealthed()):
		target_id = 0
		_clear_approach()
		return null
	return locked


func _is_bystander() -> bool:
	return str(info.get("faction", "")) == "npc"


func _is_shopkeeper_npc() -> bool:
	if not _is_bystander():
		return false
	if owner_id == 1900000001 or TowerData.is_alquimista_id(owner_id):
		return true
	return str(info.get("npc_role", "alquimista")) == "alquimista"


## A tower creature's name is its whole tag; its class is only its rules.
func _class_tag_text() -> String:
	var npc_title := str(info.get("npc_title", ""))
	if not npc_title.is_empty():
		return npc_title
	if _is_bystander() or info.has("creature"):
		return ""
	return SkillData.display_name(class_code)


func _is_enemy(other: CharacterBody3D) -> bool:
	if other == null or other == self or _is_bystander() or other._is_bystander():
		return false
	return Game.can_pawns_harm(owner_id, str(info.get("faction", "")), other.owner_id, str(other.info.get("faction", "")))


func _flat_to(other: CharacterBody3D) -> float:
	return Vector2(other.position.x - position.x, other.position.z - position.z).length()


func _enemy_in_range(skill: Dictionary) -> bool:
	var foe := _focus_pawn(true)
	if foe == null:
		return false
	return AimRules.in_skill_range(_flat_to(foe), float(skill.get("range", 0.0)))


func _try_lock(body: CharacterBody3D) -> void:
	if body == null or body == self or not body.alive or body._is_bystander():
		return
	if _is_enemy(body) and body.stealthed():
		return
	target_id = body.owner_id


func lock_target_by_id(peer_id: int) -> void:
	if peer_id <= 0 or peer_id == owner_id:
		return
	var body := _pawn_by_id(peer_id)
	if body != null:
		_try_lock(body)


func _on_right_click_release(screen_pos: Vector2) -> void:
	var body := _pawn_on_ray(screen_pos)
	if body == null or body == self:
		return
	if Game.npcs.has(body.owner_id) or not Game.players.has(body.owner_id):
		return
	_try_lock(body)
	var pinfo: Dictionary = Game.players.get(body.owner_id, {})
	var zone := "tower" if Game.tower else ("castle" if Game.match_phase == "aguardando" else "war")
	var room := PartyRules.room_number(Game.server_port) if Game.tower else 0
	Game.open_player_menu({
		"peer_id": body.owner_id,
		"social_key": str(pinfo.get("social_key", "")),
		"name": str(pinfo.get("name", "?")),
		"nation": str(pinfo.get("faction", "aethor")),
		"class": str(pinfo.get("class", "paladin")),
		"guild_id": str(pinfo.get("guild_id", "")),
		"guild_tag": str(pinfo.get("guild_tag", "")),
		"online": true,
		"in_world": true,
		"zone": zone,
		"room": room,
	}, screen_pos)


## Closest on-screen pawn of the asked side, then the next by distance, wrapping.
func _cycle_lock(allies: bool) -> void:
	var ranked: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or not other.alive or other._is_bystander():
			continue
		var enemy := _is_enemy(other)
		if allies == enemy:
			continue
		if enemy and other.stealthed():
			continue
		if _flat_to(other) > TARGET_RANGE or not _pawn_on_screen(other):
			continue
		ranked.append(other)
	ranked.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		var da := _flat_to(a)
		var db := _flat_to(b)
		if absf(da - db) < 0.01:
			return a.owner_id < b.owner_id
		return da < db
	)
	if ranked.is_empty():
		return
	var pick: CharacterBody3D = ranked[0]
	for i in ranked.size():
		var pawn := ranked[i] as CharacterBody3D
		if pawn.owner_id == target_id:
			pick = ranked[(i + 1) % ranked.size()]
			break
	target_id = pick.owner_id


func _pawn_on_screen(other: CharacterBody3D) -> bool:
	var cam := _view_camera()
	if cam == null:
		return false
	var point := other.global_position + Vector3(0.0, 1.0, 0.0)
	if cam.is_position_behind(point) or not cam.is_position_in_frustum(point):
		return false
	return get_viewport().get_visible_rect().has_point(cam.unproject_position(point))


func _hint_no_shard() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(Locale.line(Game.lang, "ult_need_shard"))


func _hint_skill_locked(slot: int) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(Locale.line(Game.lang, "skill_locked_hint") % SkillProgressionRules.skill_unlock_level(slot))


func _hint_no_target() -> void:
	if _ray_fallback:
		return
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint("Sem alvo travado (TAB)")


## Enemy under the forward ray inside `reach`, or 0 when there is nobody.
## Scenario rows use this when nothing is locked.
func _aimed_enemy_id(reach: float) -> int:
	var aimed := _pawn_under_crosshair()
	if aimed == null or not _is_enemy(aimed):
		return 0
	if not AimRules.in_skill_range(_flat_to(aimed), reach):
		return 0
	return aimed.owner_id


func _view_camera() -> Camera3D:
	if _cam_node != null and is_instance_valid(_cam_node):
		return _cam_node
	if arm == null or arm.get_child_count() == 0:
		return null
	return arm.get_child(0) as Camera3D


## First living pawn the forward ray meets. Scenario rows still aim this way.
func _pawn_under_crosshair() -> CharacterBody3D:
	return _pawn_on_ray(aim_screen_point())


## First living pawn the cursor ray meets. A left click locks that pawn.
func _pawn_under_cursor() -> CharacterBody3D:
	return _pawn_on_ray(get_viewport().get_mouse_position())


## First living pawn whose capsule `screen` meets, within 30 m of the
## shooter and in front of the camera. The ray reaches past the camera's
## spring arm: the orbit camera looks at the body from up to CAM_DIST_MAX
## behind, so a target at the 30 m window edge sits that much farther from
## the camera than from the pawn. A stealthed enemy is skipped.
func _pawn_on_ray(screen: Vector2) -> CharacterBody3D:
	var cam := _view_camera()
	if cam == null:
		return null
	var origin := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if dir.length_squared() < 0.0001:
		return null
	dir = dir.normalized()
	var best: CharacterBody3D = null
	var best_t := TARGET_RANGE + CAM_DIST_MAX
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as CharacterBody3D
		if other == null or other == self or not other.alive or not other.visible or other._is_bystander():
			continue
		if absf(other.position.y - position.y) > 50.0:
			continue
		var enemy := _is_enemy(other)
		if enemy and other.stealthed():
			continue
		if _flat_to(other) > TARGET_RANGE:
			continue
		var along := _ray_aim_body_t(origin, dir, other)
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
		if other == null or other == self or not other.alive or not other.visible or other._is_bystander():
			continue
		if absf(other.position.y - position.y) > 50.0:
			continue
		var enemy := _is_enemy(other)
		if enemy and other.stealthed():
			continue
		if _flat_to(other) > TARGET_RANGE:
			continue
		var angle := _angle_to_visual_body(origin, dir, other)
		if angle < best_angle:
			best_angle = angle
			best = other
	return best


## The aim ray uses the visible body, not the 1.8 m gameplay capsule. The
## mesh stands `height` metres from its foot offset, so a crosshair on the
## head of a 2.2 m pawn still meets the body. Radius stays 0.4.
func _ray_aim_body_t(origin: Vector3, dir: Vector3, other: CharacterBody3D) -> float:
	var spec: Dictionary = MESH_BODIES.get(other.mesh_code, MESH_BODIES["kaykit_knight"])
	var foot := float(spec.get("y", -0.9))
	var body_h := float(spec.get("height", 2.2))
	var mid := foot + body_h * 0.5
	var half := maxf(0.05, body_h * 0.5 - 0.4)
	return _ray_capsule_t(origin, dir, other.global_position + Vector3(0.0, mid, 0.0), 0.4, half)


## Smallest angle from the reticle ray to the visible body, feet to head.
func _angle_to_visual_body(origin: Vector3, dir: Vector3, other: CharacterBody3D) -> float:
	var spec: Dictionary = MESH_BODIES.get(other.mesh_code, MESH_BODIES["kaykit_knight"])
	var foot := float(spec.get("y", -0.9))
	var body_h := float(spec.get("height", 2.2))
	var best := 99.0
	for share in [0.2, 0.55, 0.9]:
		var to_body := other.global_position + Vector3(0.0, foot + body_h * share, 0.0) - origin
		if to_body.length_squared() < 0.0001:
			return 0.0
		best = minf(best, dir.angle_to(to_body))
	return best


## Ray parameter of the closest hit on a vertical capsule, or -1 when the
## ray misses or starts behind. `half` is the cylinder half-length; the
## spheres of `radius` close the caps. The gameplay capsule is radius 0.4,
## cylinder half 0.5 (height 1.8). The aim ray passes a taller one.
func _ray_capsule_t(origin: Vector3, dir: Vector3, center: Vector3, radius := 0.4, half := 0.5) -> float:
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
	var locked := _valid_lock()
	if locked == null:
		_target_marker.visible = false
		if _lock_ring != null:
			_lock_ring.visible = false
	else:
		var ally := not _is_enemy(locked)
		var tint := Color(0.45, 0.75, 1.0) if ally else Color(1.0, 0.85, 0.3)
		_target_marker.modulate = tint
		_target_marker.visible = true
		_target_marker.global_position = locked.position + Vector3(0, locked._head_top() + MARKER_DY, 0)
		var lock_scale := clampf(locked._body_height / 2.2, 1.0, 2.6)
		_show_ring(_lock_ring, tint, 0.95, locked.position, true, lock_scale)
	_update_hover_ring(locked)


func _update_hover_ring(locked: CharacterBody3D) -> void:
	if _hover_ring == null:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_hover_ring.visible = false
		_hovered_pawn = null
		return
	var mouse := get_viewport().get_mouse_position()
	var now_s := Time.get_ticks_msec() * 0.001
	if mouse.distance_squared_to(_hover_last_mouse) > 4.0 or now_s >= _hover_next_at:
		_hover_last_mouse = mouse
		_hover_next_at = now_s + 0.066
		_hovered_pawn = _pawn_under_cursor()
	var hovered := _hovered_pawn
	if hovered == null or not is_instance_valid(hovered) or hovered.is_queued_for_deletion() or not hovered.alive or hovered == locked:
		_hover_ring.visible = false
		return
	var tint := Color(0.45, 0.75, 1.0) if not _is_enemy(hovered) else Color(1.0, 0.85, 0.3)
	tint = Color(tint.r * 0.55, tint.g * 0.55, tint.b * 0.55)
	var hover_scale := clampf(hovered._body_height / 2.2, 1.0, 2.6)
	_show_ring(_hover_ring, tint, 0.72, hovered.position, false, hover_scale)


func _make_ring() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.top_level = true
	node.material_override = AimIndicator._indicator_material()
	node.visible = false
	add_child(node)
	return node


func _show_ring(node: MeshInstance3D, tint: Color, radius: float, at: Vector3, lock: bool, ring_scale: float = 1.0) -> void:
	if node == null:
		return
	var cached := _lock_tint if lock else _hover_tint
	if node.mesh == null or cached != tint:
		node.mesh = AimIndicator.ring_mesh(radius, tint)
		if lock:
			_lock_tint = tint
		else:
			_hover_tint = tint
	node.visible = true
	node.scale = Vector3(ring_scale, 1.0, ring_scale)
	node.global_position = Vector3(at.x, AimIndicator.floor_ground_y(at.y), at.z)


func _chat_focused() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit


## World yaw and pitch, subtracted from the body's own yaw so the view stays put.
func _apply_camera_rig() -> void:
	if arm == null:
		return
	arm.rotation = Vector3(_cam_pitch, _cam_yaw - rotation.y, 0.0)


## ------------------------------------------------------------------- syncs --
## All multiplayer RPCs route through /root/Game so a disconnecting or
## unready peer never hits a missing World/Players/<id> node.

func apply_client_move(dir: Vector2, sprint: bool = false, face_id: int = 0, seq: int = 0) -> void:
	intent = dir
	sprint_intent = sprint and dir.length() > 0.01
	face_lock = face_id
	if seq > last_input_seq:
		last_input_seq = seq
		input_age_ticks = 0


func apply_client_attack(aim_target: int = 0, from_auto: bool = false) -> void:
	queued_swing = true
	queued_swing_target = aim_target
	queued_from_auto = from_auto


func apply_client_potion(index: int) -> void:
	var sku := ""
	if index >= 0 and index < Game.potion_slots.size():
		sku = str(Game.potion_slots[index])
	var wallet: Dictionary = Game._server_wallet(owner_id)
	var slots: Array = wallet.get("slots", [])
	if index >= 0 and index < slots.size():
		sku = str(slots[index])
	var reason := Game.drink_authoritative(owner_id, self, index)
	if reason != "":
		Game.send_pawn_potion_refused(owner_id, reason, sku)


func apply_client_jump() -> void:
	queued_jump = true


func apply_client_cast(slot: int, aim_target: int, aim_yaw: float, aim_x: float = 0.0, aim_z: float = 0.0, has_point: bool = false) -> void:
	if slot >= 1 and slot <= 9:
		queued_cast_slot = slot
		queued_cast_target = aim_target
		queued_cast_yaw = aim_yaw
		queued_cast_point = Vector2(aim_x, aim_z)
		queued_cast_has_point = has_point


func apply_sync_vitals(hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	var hp_before := int(float(state.get("hp", 0.0)))
	var was_alive := bool(state.get("alive", true))
	state["hp"] = hp
	state["mp"] = mp
	state["alive"] = is_alive
	if was_alive and not is_alive:
		_play_death_anim()
	elif not was_alive and is_alive:
		(state["next_cast"] as Dictionary).clear()
		AudioDirector.play_pawn("respawn", self)
		if arm != null:
			AudioDirector.restore()
	state["max_hp"] = max_hp
	state["max_mp"] = max_mp
	state["invuln_until"] = invuln_until
	if int(hp) < hp_before:
		flash_left = 0.12
		flash_mesh.visible = true
	_apply_visual_state()
	_update_overhead_bar()


func apply_sync_swing(hit_ids: Array, hps: Dictionary, swing_pos: Vector3 = Vector3.ZERO, swing_yaw: float = 0.0, variant: int = 0, bleeds: Array = [], crits: Array = [], killeds: Array = []) -> void:
	var mage := not _has_mob_kit() and (class_code == "white_mage" or class_code == "black_mage")
	if not mage:
		AimIndicator.spawn_swing_flash(get_tree(), swing_pos, swing_yaw)
	if arm == null:
		_net_yaw_override = swing_yaw
		_net_yaw_override_until = Game.clock() + 0.25
	_play_attack_anim(variant)
	_play_swing_fx(variant, swing_yaw)
	_queue_melee_hit_stop(variant, hit_ids, crits, killeds)
	_spill_blood(hit_ids, bleeds, crits, killeds)
	for hit_id in hit_ids:
		var victim := _pawn_by_id(int(hit_id))
		if victim != null:
			victim.flash_left = 0.12
			victim.flash_mesh.visible = true
			if hps.has(int(hit_id)):
				victim.state["hp"] = hps[int(hit_id)]
				victim._apply_visual_state()
				victim._update_overhead_bar()


func apply_sync_statuses(active: Dictionary) -> void:
	_status_mirror = active
	_refresh_status_tag(true)


func apply_sync_cast(slot: int, ready_at: float) -> void:
	(state["next_cast"] as Dictionary)[slot] = ready_at
	if slot == 0:
		accepted_swings += 1


func apply_sync_status(flags: Dictionary) -> void:
	_flag_mirror = {
		"stun": bool(flags.get("stun", false)),
		"freeze": bool(flags.get("freeze", false)),
		"root": bool(flags.get("root", false)),
		"polymorph": bool(flags.get("polymorph", false)),
		"stealth": bool(flags.get("stealth", false)),
		"sleep": bool(flags.get("sleep", false)),
		"shrink": bool(flags.get("shrink", false)),
		"speed_factor": float(flags.get("speed_factor", 1.0)),
	}
	_synced_speed_factor = float(_flag_mirror["speed_factor"])
	_apply_visual_state()


func apply_sync_jump(grounded: bool) -> void:
	if _uses_csp() and Game.clock() - _pred_jump_at < 0.35:
		return
	_play_jump_anim(grounded)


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


## Blade Storm and Sanctuary follow the caster. Black Rain stays on the
## point where the enemy stood when it was cast.
func _refresh_zone_ring() -> void:
	var now := Game.clock()
	var active := active_statuses(now)
	var kind := ""
	var radius := 0.0
	var tint := Color(1.0, 0.85, 0.3)
	var at := position
	if alive and active.has("blade_storm"):
		kind = "blade_storm"
		radius = float(_skill(6).get("radius", 3.0))
	elif alive and active.has("sanctuary"):
		kind = "sanctuary"
		radius = float(_skill(6).get("radius", 5.0))
		tint = Color(0.85, 0.95, 0.45)
	elif alive and active.has("ground_pool"):
		kind = "ground_pool"
		radius = float(_skill(5).get("radius", 4.0))
		tint = Color(0.45, 0.28, 0.75)
		if state.has("statuses") and (state["statuses"] as Dictionary).has("ground_pool"):
			var pool: Dictionary = state["statuses"]["ground_pool"]
			at = Vector3(float(pool.get("origin_x", position.x)), position.y, float(pool.get("origin_z", position.z)))
	if kind.is_empty():
		if _zone_ring != null:
			_zone_ring.visible = false
		_zone_kind = ""
		return
	if _zone_ring == null:
		_zone_ring = MeshInstance3D.new()
		_zone_ring.top_level = true
		add_child(_zone_ring)
	if _zone_kind != kind or not is_equal_approx(_zone_ring_radius, radius):
		_zone_ring.mesh = FxBuilders.ground_quad(maxf(1.4, radius * 2.0))
		var key_map := "black_rain" if kind == "ground_pool" else kind
		var hostile := not Game.are_allies(str(info.get("faction", "")), Game.my_faction)
		var pal := FxLibrary.palette_for(key_map, "", hostile)
		_zone_ring.material_override = FxShaders.rune_ring_material(
			pal["core"], pal["mid"], pal["hostile_rim"], 3.0, 0.78, hostile, 1.15
		)
		_zone_ring_radius = radius
		_zone_kind = kind
	_zone_ring.visible = true
	_zone_ring.global_position = Vector3(at.x, AimIndicator.floor_ground_y(at.y) + 0.02, at.z)


func _refresh_echoes() -> void:
	# Shadow Clones are now full targetable Assassin pawns with normal armor,
	# so legacy passive spectral mesh copies are cleared if any remain.
	if not _echo_visuals.is_empty():
		for node in _echo_visuals:
			if is_instance_valid(node):
				node.queue_free()
		_echo_visuals.clear()


func _sync_clone_registry(leaving: bool = false) -> void:
	var should_count := (not leaving) and is_clone and clone_owner_id > 0 and alive and is_inside_tree()
	if should_count == _clone_registered:
		return
	_clone_registered = should_count
	var cur := int(_active_clone_counts.get(clone_owner_id, 0))
	if should_count:
		_active_clone_counts[clone_owner_id] = cur + 1
	else:
		var nxt := maxi(0, cur - 1)
		if nxt <= 0:
			_active_clone_counts.erase(clone_owner_id)
		else:
			_active_clone_counts[clone_owner_id] = nxt


func _has_active_clones() -> bool:
	if is_mob or _is_bystander() or class_code != "assassin":
		return false
	if not is_clone and int(_active_clone_counts.get(owner_id, 0)) > 0:
		return true
	var now := Game.clock()
	var active := active_statuses(now)
	for key in active:
		if str(key).begins_with("echo"):
			return true
	return false


func _clone_deception_active() -> bool:
	return is_clone or _has_active_clones()


func _refresh_status_tag(force: bool = false) -> void:
	var now_s := Time.get_ticks_msec() * 0.001
	if not force and now_s < _status_tag_next_at:
		return
	_status_tag_next_at = now_s + 0.10
	if _status_mirror.is_empty():
		if not _aura_sig.is_empty():
			_aura_sig = ""
			FxLibrary.sync_auras(self, _status_mirror)
	else:
		var akeys: PackedStringArray = []
		for k in _status_mirror:
			akeys.append(str(k))
		akeys.sort()
		var sig := ",".join(akeys)
		if sig != _aura_sig:
			_aura_sig = sig
			FxLibrary.sync_auras(self, _status_mirror)
	if status_tag == null:
		return
	var is_local := (Game.preview and not is_mob and not is_clone) \
			or (not Game.preview and not Game.is_server and not is_clone and multiplayer.multiplayer_peer != null and owner_id == multiplayer.get_unique_id())
	var same_faction := Game.are_allies(str(info.get("faction", "aethor")), str(Game.my_faction))
	var hidden := stealthed() and not (is_local or same_faction)
	if not alive or hidden or _clone_deception_active() or Game.ui_modal_open:
		if status_tag.visible:
			status_tag.visible = false
			_status_tag_sig = ""
		return
	var active := active_statuses(Game.clock())
	if active.is_empty():
		if status_tag.visible:
			status_tag.visible = false
			_status_tag_sig = ""
		return
	var codes: Array = []
	var has_debuff := false
	for key in active:
		var k := str(key)
		if k.begins_with("echo"):
			continue
		if k == "stealth" and not (is_local or same_faction):
			continue
		var meta := StatusEffects.badge(k)
		codes.append("[%s]" % str(meta["code"]))
		if bool(meta.get("debuff", false)):
			has_debuff = true
	if codes.is_empty():
		if status_tag.visible:
			status_tag.visible = false
			_status_tag_sig = ""
		return
	var txt := " ".join(codes)
	var tag_sig := ("%s|%d" % [txt, 1 if has_debuff else 0])
	if tag_sig != _status_tag_sig or not status_tag.visible:
		_status_tag_sig = tag_sig
		status_tag.text = txt
		status_tag.modulate = Color(1.0, 0.55, 0.45) if has_debuff else Color(0.55, 0.92, 1.0)
		status_tag.visible = true


func _update_overhead_bar() -> void:
	if hp_bar_fill == null or hp_bar_fill_mesh == null or hp_bar_bg == null:
		return
	var max_hp := maxf(1.0, float(state.get("max_hp", 100)))
	var fraction := clampf(float(state.get("hp", 0.0)) / max_hp, 0.0, 1.0)
	var bg_vis := hp_bar_bg.visible
	if absf(fraction - _bar_last_frac) < 0.0005 and bg_vis == _bar_last_bg_vis:
		return
	_bar_last_frac = fraction
	_bar_last_bg_vis = bg_vis
	# Left edge stays put. The fill only grows to the right, inside the track.
	var full_w := 0.86
	var width := full_w * fraction
	hp_bar_fill_mesh.size = Vector2(maxf(width, 0.001), 0.08)
	hp_bar_fill.position = Vector3(-(full_w - width) * 0.5, 0.0, 0.015)
	hp_bar_fill.visible = bg_vis and fraction > 0.001


## Scale overhead labels and HP bar smoothly with camera distance so zooming
## in shrinks tags instead of letting them balloon over the pawn.
## Top of the visible head in this node's space. The node origin rests at
## the capsule center, 0.9 m above the floor, while `_body_height` counts
## from the mesh's feet at `_body_y`.
func _head_top() -> float:
	return _body_y + _body_height


func _update_overhead_scale() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var anchor := global_position + Vector3(0.0, _head_top() + 0.5, 0.0)
	var dist := cam.global_position.distance_to(anchor)
	var s := UiScaleRules.overhead_scale(dist)
	var stack := UiScaleRules.overhead_stack_y(_head_top(), s)
	var sv := Vector3.ONE * s
	if class_tag != null:
		class_tag.scale = sv
		class_tag.position.y = float(stack["class_y"])
	if name_tag != null:
		name_tag.scale = sv
		name_tag.position.y = float(stack["name_y"])
	if hp_bar_root != null:
		hp_bar_root.scale = sv
		hp_bar_root.position.y = float(stack["bar_y"])
	if status_tag != null:
		status_tag.scale = sv
		status_tag.position.y = float(stack["status_y"])
	# Keep 3D overhead tags hidden immediately whenever a modal opens on both
	# preview and multiplayer clients, without waiting for the next status RPC.
	if Game.ui_modal_open:
		if name_tag != null:
			name_tag.visible = false
		if class_tag != null:
			class_tag.visible = false
		if status_tag != null:
			status_tag.visible = false
		if hp_bar_root != null:
			hp_bar_root.visible = false
		if hp_bar_bg != null:
			hp_bar_bg.visible = false
			hp_bar_fill.visible = false
	elif name_tag != null and not name_tag.visible and not _clone_deception_active():
		_apply_visual_state()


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
	_sync_clone_registry()
	if knight == null:
		return
	# Preview keeps the mesh in step with the status clock every frame, so a
	# stealth window that has ended cannot leave the body transparent.
	if Game.preview and state.has("statuses"):
		_flag_mirror = StatusEffects.flags(state["statuses"], Game.clock())
		_status_mirror = StatusEffects.visible_statuses(state["statuses"], Game.clock())
	# Preview has no peer, so "local" is the human's pawn and never a dummy.
	# The second clause is not evaluated while Game.preview is true.
	var is_local := (Game.preview and not is_mob and not is_clone) \
			or (not Game.preview and not Game.is_server and not is_clone and multiplayer.multiplayer_peer != null and owner_id == multiplayer.get_unique_id())
	if Game.tower and not is_local and not Game.is_server:
		var my_floor := _resolved_tower_floor()
		if my_floor != Game.tower_floor:
			visible = false
			if anim != null:
				anim.active = false
			return
		visible = true
	elif Game.is_mmorpg_active() and not is_local and not Game.is_server:
		var active_y := Game.active_client_y()
		if absf(position.y - active_y) > 50.0:
			visible = false
			if anim != null:
				anim.active = false
			return
		visible = true
	elif not visible:
		visible = true
	if anim != null and not anim.active:
		anim.active = true
	var same_faction := Game.are_allies(str(info.get("faction", "aethor")), str(Game.my_faction))
	# You and your allies see a ghost. Enemies lose the body, the name and the bar.
	var ghost := stealthed() and (is_local or same_faction)
	var hidden := stealthed() and not ghost
	var hide_overhead := hidden or _clone_deception_active() or Game.ui_modal_open
	knight.visible = not hidden and not _dialogue_cam_on
	if name_tag != null:
		name_tag.visible = not hide_overhead
	if class_tag != null:
		class_tag.visible = not hide_overhead
	if status_tag != null and hide_overhead:
		status_tag.visible = false
	if hp_bar_bg != null:
		var show_bar := alive and not hide_overhead and not _is_bystander()
		if hp_bar_root != null:
			hp_bar_root.visible = show_bar
		hp_bar_bg.visible = show_bar
		hp_bar_fill.visible = show_bar

	var ally_clone_rim := is_clone and alive and (is_local or same_faction)
	var invuln := Game.clock() < float(state.get("invuln_until", -1.0))
	for entry in _base_colors:
		var mat: StandardMaterial3D = entry["mat"]
		var base: Color = entry["base"]
		if ally_clone_rim:
			mat.emission_enabled = true
			mat.emission = Color(0.28, 0.34, 0.52)
			mat.emission_energy_multiplier = 0.08
		else:
			mat.emission_enabled = false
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
			var max_hp := maxi(1, int(state.get("max_hp", 100)))
			var lost := clampf(1.0 - float(state.get("hp", max_hp)) / float(max_hp), 0.0, 1.0)
			var stained := base.lerp(Color(0.42, 0.04, 0.04), lost * 0.55)
			mat.albedo_color = Color(stained.r, stained.g, stained.b, 1.0)

	if _char_rig != null and is_instance_valid(_char_rig):
		var max_hp_h := maxi(1, int(state.get("max_hp", 100)))
		var lost_h := clampf(1.0 - float(state.get("hp", max_hp_h)) / float(max_hp_h), 0.0, 1.0)
		_char_rig.set_combat_visual(alive, ghost, invuln, lost_h, ally_clone_rim)

	if bool(_flag_mirror.get("polymorph", false)) or bool(_flag_mirror.get("shrink", false)):
		knight.scale = _body_scale * 0.5
	else:
		knight.scale = _body_scale

	if name_tag != null:
		var base_name := str(info.get("name", "Player"))
		var raw_tag := str(info.get("guild_tag", ""))
		if not is_mob and not is_clone:
			var pid := int(name)
			if pid > 0 and Game.players.has(pid):
				raw_tag = str(Game.players[pid].get("guild_tag", raw_tag))
			elif arm != null and raw_tag.is_empty():
				raw_tag = Game.my_guild_tag
		var fmt_tag := GuildRules.format_tag(raw_tag)
		var display := ("%s %s" % [fmt_tag, base_name]) if not fmt_tag.is_empty() else base_name
		if not alive:
			name_tag.text = "† %s" % display
		elif bool(_flag_mirror.get("stun", false)):
			name_tag.text = "%s (atordoado)" % display
		elif bool(_flag_mirror.get("freeze", false)):
			name_tag.text = "%s (congelado)" % display
		elif bool(_flag_mirror.get("sleep", false)):
			name_tag.text = "%s (sono)" % display
		elif bool(_flag_mirror.get("root", false)):
			name_tag.text = "%s (preso)" % display
		elif bool(_flag_mirror.get("polymorph", false)):
			name_tag.text = "%s (bicho)" % display
		elif bool(_flag_mirror.get("shrink", false)):
			name_tag.text = "%s (pequeno)" % display
		else:
			name_tag.text = display
