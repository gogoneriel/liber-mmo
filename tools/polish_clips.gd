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
##           (strike_kind "chop"); or class-specific: "double" two fast
##           dagger slashes, "shot" a bow draw and release, "jab" a staff
##           thrust
##
## A class with a shield keeps its shield arm in guard in every clip: the
## forearm across the front of the body, the shield's face out. A class
## with a second grip weapon (the assassin's left dagger) carries it in
## every clip, mirroring the first.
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
		# The six Warrior skills. Each clip is one gesture and returns to
		# the stance. home=stance copies the solved idle sword into the
		# first and last frame, because this idle has no fixed elevation.
		# Sword keys are the middle only: [t, wx, wy, wz, elevation, heading].
		# lean_deg tips the chest (positive is back). A step is the sword
		# foot. A stamp lifts the off foot and puts it back down. yaw_deg
		# turns the spine and the feet in place. The hips stay put.
		"skill_clips": {
			"charge": {
				"span": 0.8,
				"home": "stance",
				"lean_deg": -14.0,
				"step": 0.12,
				"sword": [
					[0.34, 0.30, 0.70, 0.06, -8.0, 6.0],
					[0.50, 0.30, 0.70, 0.06, -8.0, 6.0],
				],
			},
			"war_stomp": {
				"span": 0.8,
				"home": "stance",
				"stamp": 0.16,
				"sword": [
					[0.32, 0.16, 0.78, 0.02, 2.0, -55.0],
					[0.50, 0.16, 0.78, 0.02, 2.0, -55.0],
				],
			},
			"crushing_leap": {
				"span": 0.8,
				"home": "stance",
				"sword": [
					[0.24, 0.02, 0.96, 0.05, 76.0, 8.0],
					[0.42, 0.02, 0.96, 0.05, 76.0, 8.0],
					[0.62, 0.30, 0.50, 0.08, -58.0, 6.0],
				],
			},
			"second_wind": {
				"span": 0.8,
				"home": "stance",
				"sword": [
					[0.32, 0.12, 0.80, 0.04, 58.0, 8.0],
					[0.50, 0.12, 0.80, 0.04, 58.0, 8.0],
				],
			},
			"keen_edge": {
				"span": 0.8,
				"home": "stance",
				"sword": [
					[0.26, 0.18, 0.72, 0.20, 4.0, 48.0],
					[0.48, 0.20, 0.70, -0.06, 2.0, -28.0],
				],
			},
			"crescent_cut": {
				"span": 0.8,
				"home": "stance",
				"yaw_deg": 34.0,
				"sword": [
					[0.16, 0.06, 0.74, 0.32, 12.0, 68.0],
					[0.34, 0.22, 0.82, 0.04, 10.0, 8.0],
					[0.52, 0.12, 0.72, -0.14, 6.0, -42.0],
				],
			},
		},
		"strike_variants": {
			"strike": {
				"span": 0.96,
				"home": "stance",
				"body": [
					[0.20, -32.0, -0.048, -0.025, 8.0, -22.0, 9.0],
					[0.36, 32.0, -0.066, 0.095, -16.0, 26.0, -11.0],
					[0.54, 36.0, -0.058, 0.098, -18.0, 28.0, -12.0],
				],
				"step_keys": [
					[0.20, -0.02, 0.02, 0.0, -0.02, 0.02],
					[0.36, 0.14, 0.03, 0.0, -0.05, 0.02],
					[0.54, 0.14, 0.03, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.20, -0.02, 0.86, 0.34, 40.0, 78.0],
					[0.31, 0.30, 0.72, 0.06, 6.0, 6.0],
					[0.44, 0.12, 0.52, -0.26, -24.0, -70.0],
					[0.58, 0.10, 0.52, -0.24, -22.0, -64.0],
				],
			},
			"strike_b": {
				"span": 0.96,
				"home": "stance",
				"body": [
					[0.20, 28.0, -0.068, 0.030, -12.0, 22.0, -10.0],
					[0.38, -32.0, -0.036, 0.088, 10.0, -26.0, 12.0],
					[0.56, -36.0, -0.032, 0.085, 12.0, -28.0, 12.0],
				],
				"step_keys": [
					[0.20, 0.07, 0.01, 0.0, 0.01, 0.02],
					[0.38, 0.12, 0.02, 0.0, 0.08, 0.03],
					[0.56, 0.12, 0.02, 0.0, 0.08, 0.03],
				],
				"sword": [
					[0.20, 0.10, 0.50, -0.26, -34.0, -66.0],
					[0.32, 0.30, 0.70, 0.02, 10.0, 4.0],
					[0.46, 0.06, 0.90, 0.36, 48.0, 74.0],
					[0.60, 0.05, 0.88, 0.34, 44.0, 70.0],
				],
			},
			"strike_c": {
				"span": 1.06,
				"home": "stance",
				"body": [
					[0.24, -14.0, 0.012, -0.030, 18.0, -12.0, 6.0],
					[0.42, 20.0, -0.078, 0.115, -26.0, 18.0, -6.0],
					[0.62, 22.0, -0.074, 0.112, -24.0, 18.0, -6.0],
				],
				"step_keys": [
					[0.24, 0.02, 0.01, 0.04, -0.03, 0.01],
					[0.42, 0.16, 0.03, 0.0, -0.06, 0.02],
					[0.62, 0.16, 0.03, 0.0, -0.06, 0.02],
				],
				"sword": [
					[0.24, -0.02, 1.02, 0.10, 84.0, 10.0],
					[0.35, 0.32, 0.76, 0.06, 16.0, 4.0],
					[0.46, 0.24, 0.44, -0.08, -50.0, -20.0],
					[0.64, 0.22, 0.44, -0.08, -48.0, -18.0],
				],
			},
		},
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
		# Hook: the sword hand leaves the hip, reaches forward, and yanks
		# back. Keys are [t, wx, wy, wz, elevation, heading]. The shield
		# arm is not in this path; every frame re-applies the guard.
		"hook_span": 0.8,
		"hook_keys": [
			[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
			[0.18, 0.16, 0.64, 0.12, -6.0, 10.0],
			[0.36, 0.28, 0.70, 0.06, 2.0, 4.0],
			[0.52, 0.02, 0.56, 0.18, -24.0, 20.0],
			[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
		],
		# How far the sword foot steps forward, in skeleton units, at mid clip.
		# The shield foot stays planted so the kite shield does not meet a thigh.
		"hook_step": 0.14,
		"hook_lean_deg": 14.0,
		# The other Paladin skills. Each clip is one gesture and returns
		# to the stance. Sword keys are [t, wx, wy, wz, elevation, heading].
		# guard_peak is the shield-wrist shift at mid clip (x forward, y up,
		# z out to the shield side); a negative z crosses the chest.
		# lean_deg tips the chest (positive is back). yaw_deg turns the
		# spine and the feet in place and returns. The hips stay put.
		"skill_clips": {
			"aegis": {
				"span": 0.8,
				"guard_peak": Vector3(0.05, 0.20, -0.22),
				"lean_deg": 8.0,
				"sword": [
					[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
					[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
				],
			},
			"blood_pact": {
				"span": 0.8,
				"sword": [
					[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
					[0.30, 0.10, 0.78, 0.06, 58.0, 8.0],
					[0.48, 0.10, 0.78, 0.06, 58.0, 8.0],
					[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
				],
			},
			"still_field": {
				"span": 0.8,
				"lean_deg": -10.0,
				"step": 0.02,
				"sword": [
					[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
					[0.32, 0.28, 0.50, 0.10, -72.0, 6.0],
					[0.50, 0.28, 0.50, 0.10, -72.0, 6.0],
					[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
				],
			},
			"sanctum": {
				"span": 0.8,
				"guard_peak": Vector3(0.08, 0.16, -0.16),
				"lean_deg": 6.0,
				"sword": [
					[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
					[0.34, 0.02, 0.94, 0.06, 74.0, 8.0],
					[0.52, 0.02, 0.94, 0.06, 74.0, 8.0],
					[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
				],
			},
			"blade_storm": {
				"span": 0.8,
				"yaw_deg": 36.0,
				"sword": [
					[0.00, 0.012, 0.552, 0.205, -16.0, 22.0],
					[0.14, 0.04, 0.72, 0.34, 12.0, 58.0],
					[0.30, 0.14, 0.94, 0.08, 68.0, 10.0],
					[0.46, 0.10, 0.76, -0.06, 16.0, -36.0],
					[0.62, 0.04, 0.50, 0.10, -42.0, 6.0],
					[0.80, 0.012, 0.552, 0.205, -16.0, 22.0],
				],
			},
		},
		"strike_variants": {
			"strike": {
				"span": 0.92,
				"home": "stance",
				"body": [
					[0.18, -26.0, -0.045, -0.020, 6.0, -18.0, 8.0],
					[0.34, 28.0, -0.060, 0.085, -14.0, 22.0, -10.0],
					[0.52, 32.0, -0.052, 0.090, -16.0, 24.0, -11.0],
				],
				"guard_keys": [
					[0.18, 0.06, 0.04, -0.10],
					[0.34, -0.04, 0.02, 0.14],
					[0.52, -0.05, 0.01, 0.12],
				],
				"step_keys": [
					[0.18, -0.02, 0.02, 0.0, 0.0, 0.02],
					[0.34, 0.13, 0.03, 0.0, -0.05, 0.02],
					[0.52, 0.14, 0.03, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.18, -0.02, 0.84, 0.34, 38.0, 76.0],
					[0.29, 0.28, 0.72, 0.06, 8.0, 8.0],
					[0.42, 0.14, 0.54, -0.26, -24.0, -68.0],
					[0.56, 0.10, 0.54, -0.24, -22.0, -62.0],
				],
			},
			"strike_b": {
				"span": 0.94,
				"home": "stance",
				"body": [
					[0.18, 26.0, -0.055, 0.030, -10.0, 20.0, -8.0],
					[0.35, -30.0, -0.040, 0.080, 6.0, -24.0, 11.0],
					[0.54, -34.0, -0.036, 0.082, 8.0, -26.0, 12.0],
				],
				"guard_keys": [
					[0.18, 0.15, 0.04, -0.06],
					[0.35, 0.12, 0.07, -0.08],
					[0.54, 0.08, 0.05, -0.04],
				],
				"step_keys": [
					[0.18, 0.08, 0.01, 0.0, 0.02, 0.02],
					[0.35, 0.12, 0.02, 0.0, 0.09, 0.03],
					[0.54, 0.11, 0.02, 0.0, 0.08, 0.03],
				],
				"sword": [
					[0.18, 0.12, 0.52, -0.24, -32.0, -64.0],
					[0.30, 0.30, 0.68, 0.02, 6.0, 6.0],
					[0.44, 0.08, 0.86, 0.36, 44.0, 74.0],
					[0.58, 0.06, 0.84, 0.34, 40.0, 70.0],
				],
			},
			"strike_c": {
				"span": 1.04,
				"home": "stance",
				"body": [
					[0.22, -14.0, 0.012, -0.030, 16.0, -14.0, 6.0],
					[0.40, 18.0, -0.075, 0.110, -24.0, 16.0, -6.0],
					[0.60, 20.0, -0.072, 0.110, -22.0, 16.0, -6.0],
				],
				"guard_keys": [
					[0.22, -0.06, 0.04, 0.15],
					[0.40, 0.12, -0.04, -0.10],
					[0.60, 0.10, -0.03, -0.08],
				],
				"step_keys": [
					[0.22, 0.02, 0.01, 0.05, -0.03, 0.01],
					[0.40, 0.16, 0.03, 0.0, -0.06, 0.02],
					[0.60, 0.16, 0.03, 0.0, -0.06, 0.02],
				],
				"sword": [
					[0.22, -0.02, 1.02, 0.14, 82.0, 12.0],
					[0.33, 0.30, 0.78, 0.06, 18.0, 4.0],
					[0.44, 0.24, 0.44, -0.10, -52.0, -24.0],
					[0.60, 0.22, 0.44, -0.10, -50.0, -22.0],
				],
			},
		},
	},
	"assassin": {
		"mesh": "tripo_assassin",
		"two_handed": false,
		"strike_kind": "double",
		# Both daggers in a reverse grip (scripts/class_gear.gd): the blade
		# leaves the pinky side. The fist rolls with the forearm up to the
		# first angle and bends at the wrist up to the second.
		"reverse_grip": true,
		"wrist_roll_deg": 60.0,
		"wrist_limit_deg": 40.0,
		# Idle, like the hero art: the arms hang loose beside the thighs,
		# a little out from the body, elbows nearly straight, blades down
		# and back. The angles tip the arm out from the body and forward.
		"hang_out_deg": 13.0,
		"hang_fwd_deg": 4.0,
		"hang_reach": 0.975,
		"idle_elevation_deg": -60.0,
		"idle_heading_deg": 155.0,
		# Walking and running: each arm keeps this share of the vendor's
		# swing, the carry point moves out from the coat, blades trail.
		"move_follow": 0.8,
		"move_out": 0.02,
		"move_elevation_deg": -50.0,
		"move_heading_deg": 185.0,
		# Strike: a right stab from box_02 (`strike`), then a left slash
		# from box_03's hook (`strike_off`). Keys map clip seconds to the
		# vendor's: the right fist leaves its guard at 1.55 s and lands at
		# 1.8 s; the left hook winds up at 0.4 s and crosses at 0.72 s. The
		# torso follows the stab until the first swap key and the slash
		# after the second.
		"strike_keys": [[0.0, 1.55], [0.3, 1.8], [0.5, 2.0], [1.1, 2.0]],
		"strike_off_keys": [[0.0, 0.2], [0.45, 0.4], [0.7, 0.72], [0.9, 1.0], [1.1, 1.2]],
		"strike_body_swap": [0.38, 0.52],
		"strike_blade_lead": 0.0,
		"strike_hips": 0.6,
		"strike_spine": 0.6,
		"strike_head": 0.5,
		"strike_drop": 0.35,
		"run_hips": 0.7,
		"run_lean": 0.7,
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		# In the air the arms lift out; the blades sweep back and out.
		"jump_sword_lift": Vector3(0.03, 0.07, 0.05),
		"jump_sword_elevation_deg": -30.0,
		"jump_sword_heading_deg": 140.0,
		"jump_off_lift": Vector3(0.03, 0.07, -0.05),
		"jump_off_elevation_deg": -30.0,
		"jump_off_heading_deg": 140.0,
		"skill_clips": {
			"shadow_blink": {
				"span": 0.65,
				"home": "stance",
				"off_home": "stance",
				"lean_deg": -16.0,
				"yaw_deg": 24.0,
				"step": 0.14,
				"sword": [
					[0.18, 0.24, 0.76, 0.14, -12.0, 32.0],
					[0.38, 0.32, 0.72, -0.08, 4.0, -24.0],
				],
				"off": [
					[0.18, 0.22, 0.74, -0.14, -14.0, 36.0],
					[0.38, 0.30, 0.70, 0.06, 6.0, -18.0],
				],
			},
			"vanish": {
				"span": 0.70,
				"home": "stance",
				"off_home": "stance",
				"lean_deg": -12.0,
				"sword": [
					[0.20, 0.18, 0.78, -0.02, 16.0, -35.0],
					[0.44, 0.02, 0.54, 0.26, -54.0, 145.0],
				],
				"off": [
					[0.20, 0.18, 0.76, 0.02, 18.0, -35.0],
					[0.44, 0.02, 0.54, -0.26, -54.0, 145.0],
				],
			},
			"blinding_powder": {
				"span": 0.70,
				"home": "stance",
				"off_home": "stance",
				"yaw_deg": -18.0,
				"step": 0.08,
				"sword": [
					[0.18, 0.10, 0.76, 0.06, 10.0, -10.0],
					[0.38, 0.30, 0.80, 0.20, 8.0, 48.0],
				],
				"off": [
					[0.22, 0.16, 0.72, -0.10, -20.0, 80.0],
					[0.44, 0.10, 0.64, -0.18, -42.0, 130.0],
				],
			},
			"killer_instinct": {
				"span": 0.75,
				"home": "stance",
				"off_home": "stance",
				"lean_deg": 6.0,
				"sword": [
					[0.26, 0.18, 0.86, 0.02, 28.0, -28.0],
					[0.48, 0.14, 0.72, 0.26, -24.0, 96.0],
				],
				"off": [
					[0.26, 0.18, 0.84, -0.02, 28.0, -28.0],
					[0.48, 0.14, 0.72, -0.26, -24.0, 96.0],
				],
			},
			"adrenaline": {
				"span": 0.75,
				"home": "stance",
				"off_home": "stance",
				"lean_deg": 10.0,
				"stamp": 0.12,
				"sword": [
					[0.24, 0.04, 0.68, 0.26, -34.0, 118.0],
					[0.48, 0.06, 0.64, 0.28, -42.0, 132.0],
				],
				"off": [
					[0.24, 0.04, 0.68, -0.26, -34.0, 118.0],
					[0.48, 0.06, 0.64, -0.28, -42.0, 132.0],
				],
			},
			"shadow_clones": {
				"span": 0.85,
				"home": "stance",
				"off_home": "stance",
				"lean_deg": 6.0,
				"yaw_deg": 28.0,
				"sword": [
					[0.24, 0.20, 0.88, 0.04, 34.0, -22.0],
					[0.50, 0.12, 0.78, 0.30, -8.0, 88.0],
				],
				"off": [
					[0.24, 0.20, 0.86, -0.04, 34.0, -22.0],
					[0.50, 0.12, 0.78, -0.30, -8.0, 88.0],
				],
			},
		},
		"strike_variants": {
			"strike": {
				"span": 0.84,
				"home": "stance",
				"off_home": "stance",
				"body": [
					[0.14, -22.0, -0.055, 0.020, -10.0, -16.0, 6.0],
					[0.28, 24.0, -0.065, 0.090, -14.0, 20.0, -8.0],
					[0.46, -26.0, -0.060, 0.095, -16.0, -22.0, 9.0],
				],
				"step_keys": [
					[0.14, 0.04, 0.02, 0.0, -0.03, 0.02],
					[0.28, 0.13, 0.03, 0.0, -0.04, 0.02],
					[0.46, 0.14, 0.03, 0.0, 0.04, 0.03],
				],
				"sword": [
					[0.14, 0.04, 0.68, 0.26, -12.0, 56.0],
					[0.28, 0.34, 0.76, 0.02, 6.0, 6.0],
					[0.46, 0.08, 0.60, 0.24, -36.0, 44.0],
				],
				"off": [
					[0.14, 0.06, 0.62, -0.22, -40.0, 120.0],
					[0.32, 0.08, 0.70, -0.30, -8.0, 80.0],
					[0.46, 0.32, 0.78, 0.04, 12.0, -10.0],
					[0.60, 0.14, 0.62, -0.18, -36.0, 110.0],
				],
			},
			"strike_b": {
				"span": 0.86,
				"home": "stance",
				"off_home": "stance",
				"body": [
					[0.16, -8.0, -0.050, -0.015, 6.0, -6.0, 0.0],
					[0.34, 12.0, -0.072, 0.105, -20.0, 10.0, 0.0],
					[0.52, 10.0, -0.066, 0.100, -18.0, 8.0, 0.0],
				],
				"step_keys": [
					[0.16, 0.01, 0.02, 0.0, -0.02, 0.02],
					[0.34, 0.15, 0.03, 0.0, -0.05, 0.02],
					[0.52, 0.14, 0.03, 0.0, -0.04, 0.02],
				],
				"sword": [
					[0.16, 0.06, 0.80, 0.32, 18.0, 74.0],
					[0.34, 0.30, 0.74, -0.12, -10.0, -36.0],
					[0.52, 0.18, 0.62, -0.14, -26.0, -30.0],
				],
				"off": [
					[0.16, 0.06, 0.80, -0.32, 18.0, 74.0],
					[0.34, 0.30, 0.74, 0.12, -10.0, -36.0],
					[0.52, 0.18, 0.62, 0.14, -26.0, -30.0],
				],
			},
			"strike_c": {
				"span": 0.92,
				"home": "stance",
				"off_home": "stance",
				"body": [
					[0.18, -36.0, -0.062, -0.020, 4.0, -24.0, 10.0],
					[0.38, 42.0, -0.074, 0.115, -20.0, 28.0, -12.0],
					[0.58, 46.0, -0.068, 0.112, -18.0, 30.0, -12.0],
				],
				"step_keys": [
					[0.18, -0.02, 0.02, 0.03, -0.03, 0.02],
					[0.38, 0.16, 0.04, 0.0, -0.06, 0.03],
					[0.58, 0.16, 0.04, 0.0, -0.06, 0.03],
				],
				"sword": [
					[0.18, -0.02, 0.86, 0.34, 34.0, 82.0],
					[0.32, 0.34, 0.78, 0.04, 6.0, 6.0],
					[0.46, 0.10, 0.56, -0.26, -24.0, -68.0],
					[0.60, 0.08, 0.56, -0.24, -22.0, -62.0],
				],
				"off": [
					[0.18, 0.16, 0.74, -0.14, 16.0, 18.0],
					[0.38, 0.24, 0.68, -0.32, -18.0, 96.0],
					[0.58, 0.14, 0.60, -0.28, -32.0, 118.0],
				],
			},
		},
	},
	"archer": {
		"mesh": "tripo_archer",
		"two_handed": false,
		"strike_kind": "shot",
		# The bow hangs at the left side, the arrow line down and forward.
		# The loose right fist sits out by the right hip, not against the spine.
		"idle_wrist": Vector3(0.02, 0.55, -0.17),
		"idle_elevation_deg": -35.0,
		"idle_heading_deg": 20.0,
		"idle_off_wrist": Vector3(0.02, 0.55, 0.20),
		"move_wrist": Vector3(0.05, 0.6, -0.16),
		"move_elevation_deg": -8.0,
		"move_heading_deg": 12.0,
		"move_follow": 0.2,
		"move_off_wrist": Vector3(0.04, 0.56, 0.20),
		# The shot: raise the bow to the aim line, draw to the right cheek,
		# hold, release, recover. Times are clip seconds.
		# The bow arm reaches forward to shoulder height, a little to the left.
		"shot_wrist": Vector3(0.32, 0.80, -0.10),
		"shot_elevation_deg": 2.0,
		"shot_heading_deg": 4.0,
		"shot_raise": 0.18,
		"shot_draw": 0.5,
		"shot_release": 0.68,
		"draw_to": Vector3(0.10, 0.84, 0.06),
		"strike_keys": [[0.0, 1.05], [0.24, 1.88], [0.38, 2.82], [0.62, 3.2], [1.1, 3.6]],
		# Little of the vendor sword-swing lean, so the torso stays upright
		# under the draw.
		"strike_hips": 0.25,
		"strike_spine": 0.15,
		"strike_head": 0.2,
		"run_hips": 0.7,
		"run_lean": 0.7,
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		"jump_sword_lift": Vector3(0.03, 0.1, 0.05),
		"jump_sword_elevation_deg": -10.0,
		"jump_sword_heading_deg": 30.0,
		"jump_off_wrist": Vector3(0.04, 0.62, 0.24),
		"skill_clips": {
			"pinning_shot": {
				"span": 0.75,
				"home": "stance",
				"step": 0.08,
				"sword": [
					[0.18, 0.32, 0.80, -0.10, 4.0, 4.0],
					[0.48, 0.32, 0.80, -0.10, 4.0, 4.0],
				],
				"off_hand": [
					[0.18, 0.28, 0.80, -0.04],
					[0.42, 0.08, 0.84, 0.10],
					[0.56, 0.18, 0.82, 0.14],
				],
			},
			"arrow_rain": {
				"span": 0.85,
				"home": "stance",
				"lean_deg": 10.0,
				"sword": [
					[0.22, 0.26, 0.96, -0.10, 48.0, 4.0],
					[0.56, 0.26, 0.96, -0.10, 52.0, 4.0],
				],
				"off_hand": [
					[0.22, 0.24, 0.92, -0.02],
					[0.48, 0.08, 0.78, 0.12],
					[0.64, 0.18, 0.86, 0.16],
				],
			},
			"backstep_volley": {
				"span": 0.70,
				"home": "stance",
				"lean_deg": 12.0,
				"yaw_deg": -14.0,
				"sword": [
					[0.16, 0.28, 0.74, -0.12, -6.0, 12.0],
					[0.44, 0.28, 0.76, -0.08, 4.0, -8.0],
				],
				"off_hand": [
					[0.16, 0.22, 0.74, -0.02],
					[0.36, 0.08, 0.78, 0.12],
					[0.50, 0.18, 0.76, 0.16],
				],
			},
			"fade": {
				"span": 0.70,
				"home": "stance",
				"lean_deg": -10.0,
				"yaw_deg": -20.0,
				"sword": [
					[0.24, 0.08, 0.60, -0.22, -40.0, 40.0],
					[0.46, 0.06, 0.58, -0.22, -44.0, 44.0],
				],
				"off_hand": [
					[0.22, 0.18, 0.82, 0.04],
					[0.46, 0.08, 0.72, 0.24],
				],
			},
			"explosive_trap": {
				"span": 0.75,
				"home": "stance",
				"lean_deg": -20.0,
				"step": 0.10,
				"sword": [
					[0.26, 0.04, 0.62, -0.22, -42.0, 32.0],
					[0.50, 0.04, 0.62, -0.22, -42.0, 32.0],
				],
				"off_hand": [
					[0.28, 0.24, 0.38, 0.12],
					[0.50, 0.24, 0.36, 0.10],
				],
			},
			"predator": {
				"span": 0.80,
				"home": "stance",
				"lean_deg": 6.0,
				"sword": [
					[0.26, 0.30, 0.84, -0.12, 12.0, 8.0],
					[0.54, 0.30, 0.84, -0.12, 12.0, 8.0],
				],
				"off_hand": [
					[0.24, 0.14, 0.90, 0.12],
					[0.52, 0.08, 0.84, 0.10],
				],
			},
		},
		"strike_variants": {
			"strike": {
				"span": 0.88,
				"home": "stance",
				"body": [
					[0.16, 22.0, -0.042, 0.025, 4.0, 14.0, -4.0],
					[0.40, 26.0, -0.048, 0.030, 6.0, 18.0, -5.0],
					[0.56, 14.0, -0.036, 0.055, -6.0, 8.0, 2.0],
				],
				"step_keys": [
					[0.16, 0.08, 0.02, 0.0, -0.04, 0.02],
					[0.40, 0.10, 0.03, 0.0, -0.05, 0.02],
					[0.56, 0.10, 0.03, 0.0, -0.04, 0.02],
				],
				"sword": [
					[0.16, 0.30, 0.80, -0.10, 2.0, 4.0],
					[0.40, 0.34, 0.82, -0.10, 4.0, 2.0],
					[0.56, 0.30, 0.86, -0.14, 12.0, 14.0],
				],
				"off_hand": [
					[0.16, 0.28, 0.80, -0.04],
					[0.40, 0.06, 0.84, 0.10],
					[0.56, -0.02, 0.86, 0.24],
				],
			},
			"strike_b": {
				"span": 0.90,
				"home": "stance",
				"body": [
					[0.18, 28.0, -0.068, 0.060, -10.0, 18.0, -8.0],
					[0.42, 32.0, -0.072, 0.068, -8.0, 22.0, -8.0],
					[0.58, 18.0, -0.054, 0.082, -12.0, 10.0, 2.0],
				],
				"step_keys": [
					[0.18, 0.12, 0.03, 0.0, -0.06, 0.03],
					[0.42, 0.14, 0.03, 0.0, -0.06, 0.03],
					[0.58, 0.14, 0.03, 0.0, -0.05, 0.03],
				],
				"sword": [
					[0.18, 0.32, 0.72, -0.12, 12.0, 6.0],
					[0.42, 0.34, 0.74, -0.10, 14.0, 4.0],
					[0.58, 0.30, 0.78, -0.16, 22.0, 16.0],
				],
				"off_hand": [
					[0.18, 0.28, 0.72, -0.04],
					[0.42, 0.05, 0.76, 0.12],
					[0.58, -0.04, 0.80, 0.26],
				],
			},
			"strike_c": {
				"span": 0.96,
				"home": "stance",
				"body": [
					[0.20, 32.0, -0.052, -0.020, 10.0, 24.0, -6.0],
					[0.46, 36.0, -0.058, -0.015, 12.0, 26.0, -8.0],
					[0.64, 12.0, -0.044, 0.085, -10.0, 4.0, 4.0],
				],
				"step_keys": [
					[0.20, 0.10, 0.03, 0.0, -0.06, 0.03],
					[0.46, 0.12, 0.03, 0.0, -0.07, 0.03],
					[0.64, 0.15, 0.03, 0.0, -0.04, 0.02],
				],
				"sword": [
					[0.20, 0.34, 0.86, -0.08, 8.0, 2.0],
					[0.46, 0.36, 0.88, -0.08, 10.0, 0.0],
					[0.64, 0.28, 0.94, -0.18, 26.0, 22.0],
				],
				"off_hand": [
					[0.20, 0.30, 0.86, -0.02],
					[0.46, 0.04, 0.88, 0.12],
					[0.64, -0.06, 0.92, 0.28],
				],
			},
		},
	},
	"white_mage": {
		"mesh": "tripo_white_mage",
		"two_handed": false,
		"strike_kind": "jab",
		# The staff rests planted beside the right foot: the butt reaches
		# the ground on the right, the orb stays up and out on that side.
		"idle_wrist": Vector3(0.04, 0.44, 0.18),
		"idle_elevation_deg": 68.0,
		"idle_heading_deg": 36.0,
		"idle_off_wrist": Vector3(0.0, 0.5, -0.16),
		"move_wrist": Vector3(0.03, 0.46, 0.18),
		"move_elevation_deg": 54.0,
		"move_heading_deg": 30.0,
		"move_follow": 0.15,
		# The jab: cock back, thrust the orb forward on the right, hold,
		# recover. The head never crosses the chest.
		"jab_wrist": Vector3(0.22, 0.66, 0.20),
		"jab_elevation_deg": 14.0,
		"jab_heading_deg": 32.0,
		"jab_thrust": 0.4,
		"jab_hold": 0.55,
		"strike_keys": [[0.0, 1.05], [0.24, 1.88], [0.38, 2.82], [0.62, 3.2], [1.1, 3.6]],
		"strike_hips": 0.5,
		"strike_spine": 0.4,
		"strike_head": 0.4,
		"run_hips": 0.7,
		"run_lean": 0.65,
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		"jump_sword_lift": Vector3(0.04, 0.1, 0.05),
		"jump_sword_elevation_deg": 20.0,
		"jump_sword_heading_deg": 55.0,
		"jump_off_wrist": Vector3(0.04, 0.62, 0.24),
		"skill_clips": {
			"white_rain": {
				"span": 0.85,
				"home": "stance",
				"lean_deg": 8.0,
				"sword": [
					[0.26, 0.16, 0.96, 0.18, 78.0, 18.0],
					[0.56, 0.18, 0.98, 0.18, 80.0, 16.0],
				],
				"off_hand": [
					[0.26, 0.18, 0.94, -0.18],
					[0.56, 0.20, 0.96, -0.20],
				],
			},
			"cure": {
				"span": 0.75,
				"home": "stance",
				"lean_deg": -6.0,
				"sword": [
					[0.26, 0.20, 0.78, 0.22, 54.0, 24.0],
					[0.50, 0.22, 0.80, 0.22, 56.0, 22.0],
				],
				"off_hand": [
					[0.26, 0.28, 0.80, -0.10],
					[0.50, 0.30, 0.82, -0.08],
				],
			},
			"bastion": {
				"span": 0.75,
				"home": "stance",
				"stamp": 0.10,
				"sword": [
					[0.26, 0.14, 0.64, 0.24, 84.0, 12.0],
					[0.50, 0.14, 0.64, 0.24, 84.0, 12.0],
				],
				"off_hand": [
					[0.26, 0.30, 0.82, -0.06],
					[0.50, 0.30, 0.82, -0.06],
				],
			},
			"zeal": {
				"span": 0.80,
				"home": "stance",
				"lean_deg": 10.0,
				"sword": [
					[0.28, 0.14, 0.94, 0.18, 82.0, 14.0],
					[0.54, 0.14, 0.94, 0.18, 82.0, 14.0],
				],
				"off_hand": [
					[0.28, 0.14, 0.92, -0.22],
					[0.54, 0.14, 0.92, -0.22],
				],
			},
			"cleanse": {
				"span": 0.70,
				"home": "stance",
				"yaw_deg": -16.0,
				"sword": [
					[0.20, 0.22, 0.78, 0.08, 48.0, -8.0],
					[0.46, 0.18, 0.82, 0.26, 62.0, 36.0],
				],
				"off_hand": [
					[0.20, 0.22, 0.78, -0.04],
					[0.46, 0.20, 0.84, -0.26],
				],
			},
			"sanctuary": {
				"span": 0.90,
				"home": "stance",
				"lean_deg": 8.0,
				"stamp": 0.14,
				"sword": [
					[0.24, 0.22, 0.56, 0.16, 86.0, 12.0],
					[0.52, 0.16, 0.96, 0.18, 84.0, 16.0],
				],
				"off_hand": [
					[0.24, 0.18, 0.72, -0.14],
					[0.54, 0.18, 0.94, -0.26],
				],
			},
		},
		# Three escalating radiant staff casts: stepping thrust, sweeping sunburst arc, overhead lance.
		"strike_variants": {
			"strike": {
				"span": 0.88,
				"home": "stance",
				"body": [
					[0.18, -20.0, -0.036, -0.015, 6.0, -14.0, 4.0],
					[0.38, 20.0, -0.048, 0.075, -12.0, 16.0, -5.0],
					[0.56, 22.0, -0.044, 0.075, -10.0, 16.0, -5.0],
				],
				"step_keys": [
					[0.18, 0.0, 0.01, 0.0, -0.02, 0.02],
					[0.38, 0.12, 0.02, 0.0, -0.04, 0.02],
					[0.56, 0.12, 0.02, 0.0, -0.04, 0.02],
				],
				"sword": [
					[0.18, 0.04, 0.62, 0.24, 54.0, 44.0],
					[0.38, 0.32, 0.76, 0.14, 12.0, 12.0],
					[0.56, 0.30, 0.74, 0.14, 14.0, 14.0],
				],
				"off_hand": [
					[0.18, 0.14, 0.72, -0.10],
					[0.38, 0.24, 0.82, -0.26],
					[0.56, 0.20, 0.80, -0.24],
				],
			},
			"strike_b": {
				"span": 0.92,
				"home": "stance",
				"body": [
					[0.18, -28.0, -0.044, -0.020, 6.0, -20.0, 8.0],
					[0.40, 32.0, -0.040, 0.075, -8.0, 24.0, -8.0],
					[0.58, 34.0, -0.036, 0.072, -6.0, 24.0, -8.0],
				],
				"step_keys": [
					[0.18, -0.01, 0.02, 0.0, -0.02, 0.02],
					[0.40, 0.12, 0.03, 0.0, -0.05, 0.02],
					[0.58, 0.12, 0.03, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.18, 0.06, 0.56, 0.30, 28.0, 68.0],
					[0.32, 0.28, 0.78, 0.10, 42.0, 14.0],
					[0.46, 0.18, 0.94, -0.10, 66.0, -28.0],
					[0.60, 0.16, 0.90, -0.08, 62.0, -24.0],
				],
				"off_hand": [
					[0.18, 0.18, 0.70, -0.12],
					[0.40, 0.16, 0.96, -0.26],
					[0.58, 0.14, 0.92, -0.24],
				],
			},
			"strike_c": {
				"span": 0.98,
				"home": "stance",
				"body": [
					[0.22, -14.0, 0.010, -0.025, 14.0, -10.0, 4.0],
					[0.42, 16.0, -0.058, 0.095, -18.0, 14.0, -4.0],
					[0.62, 16.0, -0.054, 0.092, -16.0, 14.0, -4.0],
				],
				"step_keys": [
					[0.22, 0.01, 0.01, 0.03, -0.03, 0.01],
					[0.42, 0.14, 0.02, 0.0, -0.05, 0.02],
					[0.62, 0.14, 0.02, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.22, 0.06, 0.98, 0.18, 78.0, 16.0],
					[0.42, 0.36, 0.76, 0.10, 14.0, 6.0],
					[0.62, 0.34, 0.74, 0.10, 16.0, 8.0],
				],
				"off_hand": [
					[0.22, 0.14, 0.96, -0.18],
					[0.42, 0.24, 0.80, -0.30],
					[0.62, 0.20, 0.78, -0.26],
				],
			},
		},
	},
	"black_mage": {
		"mesh": "tripo_black_mage",
		"two_handed": false,
		"strike_kind": "jab",
		"idle_wrist": Vector3(0.05, 0.46, 0.20),
		"idle_elevation_deg": 64.0,
		"idle_heading_deg": 42.0,
		"idle_off_wrist": Vector3(0.0, 0.5, -0.16),
		"move_wrist": Vector3(0.03, 0.48, 0.20),
		"move_elevation_deg": 52.0,
		"move_heading_deg": 34.0,
		"move_follow": 0.15,
		"jab_wrist": Vector3(0.22, 0.66, 0.20),
		"jab_elevation_deg": 14.0,
		"jab_heading_deg": 32.0,
		"jab_thrust": 0.4,
		"jab_hold": 0.55,
		"strike_keys": [[0.0, 1.05], [0.24, 1.88], [0.38, 2.82], [0.62, 3.2], [1.1, 3.6]],
		"strike_hips": 0.5,
		"strike_spine": 0.4,
		"strike_head": 0.4,
		"run_hips": 0.7,
		"run_lean": 0.65,
		"jump_lead_foot": Vector3(0.1, 0.17, 0.0),
		"jump_trail_foot": Vector3(-0.12, 0.1, 0.0),
		"jump_sword_lift": Vector3(0.04, 0.1, 0.05),
		"jump_sword_elevation_deg": 18.0,
		"jump_sword_heading_deg": 55.0,
		"jump_off_wrist": Vector3(0.04, 0.62, 0.24),
		"skill_clips": {
			"mana_shield": {
				"span": 0.75,
				"home": "stance",
				"sword": [
					[0.24, 0.16, 0.74, 0.12, 76.0, 12.0],
					[0.50, 0.16, 0.74, 0.16, 78.0, 16.0],
				],
				"off_hand": [
					[0.24, 0.26, 0.80, -0.04],
					[0.50, 0.20, 0.78, -0.22],
				],
			},
			"shrink": {
				"span": 0.75,
				"home": "stance",
				"lean_deg": -10.0,
				"sword": [
					[0.22, 0.12, 0.68, 0.22, 34.0, 28.0],
					[0.44, 0.28, 0.72, 0.16, 8.0, 12.0],
				],
				"off_hand": [
					[0.22, 0.12, 0.74, -0.14],
					[0.44, 0.32, 0.78, -0.08],
				],
			},
			"slumber_mist": {
				"span": 0.80,
				"home": "stance",
				"yaw_deg": 24.0,
				"sword": [
					[0.22, 0.20, 0.76, 0.28, 44.0, 44.0],
					[0.52, 0.24, 0.76, 0.04, 38.0, -14.0],
				],
				"off_hand": [
					[0.24, 0.24, 0.78, -0.06],
					[0.52, 0.22, 0.80, -0.26],
				],
			},
			"dark_bolt": {
				"span": 0.70,
				"home": "stance",
				"lean_deg": -12.0,
				"step": 0.08,
				"sword": [
					[0.16, 0.08, 0.66, 0.24, 38.0, 32.0],
					[0.36, 0.32, 0.76, 0.16, 6.0, 10.0],
					[0.50, 0.30, 0.74, 0.16, 8.0, 12.0],
				],
				"off_hand": [
					[0.16, 0.16, 0.74, -0.14],
					[0.38, 0.04, 0.68, -0.24],
				],
			},
			"black_rain": {
				"span": 0.85,
				"home": "stance",
				"lean_deg": 8.0,
				"sword": [
					[0.24, 0.18, 0.96, 0.20, 74.0, 18.0],
					[0.52, 0.24, 0.66, 0.18, 12.0, 16.0],
				],
				"off_hand": [
					[0.24, 0.20, 0.96, -0.20],
					[0.52, 0.24, 0.68, -0.18],
				],
			},
			"meteor": {
				"span": 0.95,
				"home": "stance",
				"lean_deg": 12.0,
				"stamp": 0.14,
				"sword": [
					[0.28, 0.16, 1.00, 0.16, 84.0, 12.0],
					[0.46, 0.16, 1.00, 0.16, 84.0, 12.0],
					[0.68, 0.30, 0.56, 0.14, -18.0, 10.0],
				],
				"off_hand": [
					[0.28, 0.18, 0.98, -0.18],
					[0.46, 0.18, 0.98, -0.18],
					[0.68, 0.28, 0.58, -0.14],
				],
			},
		},
		"strike_variants": {
			"strike": {
				"span": 0.88,
				"home": "stance",
				"body": [
					[0.16, -26.0, -0.042, -0.020, 6.0, -18.0, 6.0],
					[0.36, 24.0, -0.056, 0.085, -14.0, 20.0, -8.0],
					[0.54, 26.0, -0.052, 0.082, -12.0, 20.0, -8.0],
				],
				"step_keys": [
					[0.16, -0.01, 0.02, 0.0, -0.02, 0.02],
					[0.36, 0.13, 0.02, 0.0, -0.05, 0.02],
					[0.54, 0.13, 0.02, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.16, 0.02, 0.64, 0.28, 48.0, 56.0],
					[0.36, 0.34, 0.74, 0.12, 8.0, 8.0],
					[0.54, 0.32, 0.72, 0.12, 10.0, 10.0],
				],
				"off_hand": [
					[0.16, 0.22, 0.74, -0.10],
					[0.36, 0.04, 0.68, -0.28],
					[0.54, 0.06, 0.68, -0.24],
				],
			},
			"strike_b": {
				"span": 0.92,
				"home": "stance",
				"body": [
					[0.18, -30.0, -0.048, -0.020, 4.0, -22.0, 9.0],
					[0.40, 34.0, -0.046, 0.080, -10.0, 26.0, -10.0],
					[0.58, 36.0, -0.042, 0.078, -8.0, 26.0, -10.0],
				],
				"step_keys": [
					[0.18, -0.02, 0.02, 0.0, -0.02, 0.02],
					[0.40, 0.13, 0.03, 0.0, -0.05, 0.02],
					[0.58, 0.13, 0.03, 0.0, -0.05, 0.02],
				],
				"sword": [
					[0.18, 0.04, 0.60, 0.32, 26.0, 72.0],
					[0.32, 0.30, 0.76, 0.08, 34.0, 10.0],
					[0.46, 0.16, 0.88, -0.16, 56.0, -34.0],
					[0.60, 0.14, 0.84, -0.14, 52.0, -30.0],
				],
				"off_hand": [
					[0.18, 0.20, 0.76, -0.10],
					[0.40, 0.28, 0.86, -0.22],
					[0.58, 0.22, 0.82, -0.24],
				],
			},
			"strike_c": {
				"span": 0.98,
				"home": "stance",
				"body": [
					[0.22, -16.0, 0.010, -0.030, 15.0, -12.0, 5.0],
					[0.42, 18.0, -0.068, 0.105, -20.0, 16.0, -6.0],
					[0.62, 18.0, -0.064, 0.102, -18.0, 16.0, -6.0],
				],
				"step_keys": [
					[0.22, 0.01, 0.01, 0.03, -0.03, 0.01],
					[0.42, 0.15, 0.03, 0.0, -0.06, 0.02],
					[0.62, 0.15, 0.03, 0.0, -0.06, 0.02],
				],
				"sword": [
					[0.22, 0.06, 1.00, 0.18, 78.0, 18.0],
					[0.42, 0.36, 0.70, 0.08, 6.0, 4.0],
					[0.62, 0.34, 0.68, 0.08, 8.0, 6.0],
				],
				"off_hand": [
					[0.22, 0.16, 0.96, -0.16],
					[0.42, 0.28, 0.72, -0.26],
					[0.62, 0.24, 0.70, -0.24],
				],
			},
		},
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
var _off_sword := {}
var _off_sword_side := ""
var _chest_rest := Basis.IDENTITY
var _foot_rest := {}
var _idle_pose := {}
var _gesture_book := "skill_clips"
var _relax_sources := false


func _initialize() -> void:
	# The skeleton only refreshes its bones once the tree is running.
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var only := ""
	if args.size() == 4 and str(args[3]).begins_with("--only="):
		only = str(args[3]).substr(7)
	if (args.size() != 3 and args.size() != 4) or not RECIPES.has(str(args[0])):
		printerr("usage: -s tools/polish_clips.gd -- <%s> <raw.glb> <out.json> [--only=hook|skills|strikes|<skill>]" % "|".join(RECIPES.keys()))
		quit(2)
		return
	_class = str(args[0])
	_recipe = (RECIPES[_class] as Dictionary).duplicate(true)
	_relax_sources = only == "strikes" or only == "skills" or _skill_clip_names().has(only)
	if not _load(str(args[1])):
		quit(1)
		return
	var clips := {}
	if only == "hook":
		clips["hook"] = _make_hook()
	elif only == "skills" or _skill_clip_names().has(only):
		_stance(0.0, 0.0)
		_idle_pose = _grab()
		var wanted: Array = _skill_clip_names() if only == "skills" else [only]
		for skill_name in wanted:
			clips[str(skill_name)] = _make_skill(str(skill_name))
	elif only == "strikes":
		if not _recipe.has("strike_variants"):
			printerr("polish_clips: %s has no strike variants" % _class)
			quit(2)
			return
		_stance(0.0, 0.0)
		_idle_pose = _grab()
		_gesture_book = "strike_variants"
		for skill_name in (_recipe["strike_variants"] as Dictionary).keys():
			clips[str(skill_name)] = _make_skill(str(skill_name))
	elif only.is_empty():
		clips = {
			"idle": _make_idle(),
			"walk": _make_move("walk"),
			"run": _make_move("run"),
			"strike": _make_strike(),
			"hit": _make_hit(),
			"death": _make_death(),
			"jump": _make_jump(),
		}
		if _recipe.has("hook_keys"):
			clips["hook"] = _make_hook()
	else:
		printerr("polish_clips: unknown --only=%s" % only)
		quit(2)
		return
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
	# A recipe that throws its off hand from a second preset reads it as
	# `strike_off`.
	var wanted := ["walk", "run", "strike", "hit", "death", "jump"]
	if _recipe.has("strike_off_keys"):
		wanted.append("strike_off")
	for clip in wanted:
		if not player.has_animation(clip):
			if _relax_sources:
				continue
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
	var grips: Array = []
	for entry in ClassGearScript.entries(str(_recipe["mesh"])):
		var hold := str(entry.get("hold", "grip"))
		if hold == "grip":
			grips.append(entry)
		elif hold == "strap" and _shield.is_empty():
			_shield = entry
			_shield_frame = ClassGearScript.hold_frame(_skel, entry)
	if not grips.is_empty():
		_sword = grips[0]
		_sword_side = str(_sword["side"])
		_off_side = "Left" if _sword_side == "Right" else "Right"
		_hold[_sword_side] = ClassGearScript.hold_frame(_skel, _sword)
	if grips.size() > 1:
		# A second grip weapon (the assassin's left dagger) rides the off
		# hand through every clip.
		_off_sword = grips[1]
		_off_sword_side = str(_off_sword["side"])
		_hold[_off_sword_side] = ClassGearScript.hold_frame(_skel, _off_sword)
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


## Elbow out from the ribs and level. Idle and the walk use this.
func _wide_pole(side: String) -> Vector3:
	var out := RIGHT if side == "Right" else -RIGHT
	return out * 0.55 - FWD * 0.05


## Elbow out past the shoulder and a touch above it, so the stab rides
## outside the coat and the wrist lands at upper-chest height. The strike only.
func _stab_pole(side: String) -> Vector3:
	var out := RIGHT if side == "Right" else -RIGHT
	return out * 0.55 + UP * 0.1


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


func _reverse() -> bool:
	return bool(_recipe.get("reverse_grip", false))


## Turn the fist from a straight wrist toward aiming its weapon along
## `axis`: first a roll around the forearm, as far as a forearm turns, then
## a bend no further than the recipe's wrist limit. A reverse-grip blade
## leaves the pinky side, so aiming it outright would wring the wrist.
func _bend_wrist(side: String, axis: Vector3) -> void:
	var hand := _b(side + "Hand")
	_skel.set_bone_pose_rotation(hand, _rest_rot[hand])
	var want := axis.normalized()
	var along := (_gp(hand) - _gp(_b(side + "ForeArm"))).normalized()
	var have := _weapon_frame(side).basis.y.normalized()
	var have_flat := have - along * have.dot(along)
	var want_flat := want - along * want.dot(along)
	if have_flat.length() > 0.05 and want_flat.length() > 0.05:
		var roll := have_flat.signed_angle_to(want_flat, along)
		var roll_limit := deg_to_rad(float(_recipe.get("wrist_roll_deg", 0.0)))
		_turn(hand, along, clampf(roll, -roll_limit, roll_limit))
	have = _weapon_frame(side).basis.y.normalized()
	var angle := have.angle_to(want)
	var limit := deg_to_rad(float(_recipe.get("wrist_limit_deg", 45.0)))
	if angle > limit:
		want = have.slerp(want, limit / angle)
	_swing(hand, have, want)


## Put a grip hand somewhere and aim its weapon: a reverse grip bends the
## wrist from straight, a forward grip turns the fist with the knuckles down.
func _place(side: String, wrist: Vector3, axis: Vector3, pole: Vector3) -> void:
	if _reverse():
		_ik(_b(side + "Arm"), _b(side + "ForeArm"), _b(side + "Hand"), wrist, pole)
		_bend_wrist(side, axis)
	else:
		_hold_wrist(side, wrist, axis, -UP, pole)


## Where a loosely hanging arm puts its wrist: down from the shoulder,
## tipped out from the body and a little forward, the elbow short of straight.
func _hang_wrist(side: String) -> Vector3:
	var out := RIGHT if side == "Right" else -RIGHT
	var shoulder := _gp(_b(side + "Arm"))
	var elbow := _gp(_b(side + "ForeArm"))
	var reach := elbow.distance_to(shoulder) + _gp(_b(side + "Hand")).distance_to(elbow)
	var spread := deg_to_rad(float(_recipe["hang_out_deg"]))
	var lead := deg_to_rad(float(_recipe["hang_fwd_deg"]))
	var dir := ((-UP * cos(spread) + out * sin(spread)) * cos(lead) + FWD * sin(lead)).normalized()
	return shoulder + dir * reach * float(_recipe["hang_reach"])


## A hanging elbow points back and a little out.
func _hang_pole(side: String) -> Vector3:
	var out := RIGHT if side == "Right" else -RIGHT
	return -FWD + out * 0.35


## Put the middle of a fist on a point and aim what it holds.
func _hold_grip(side: String, grip: Vector3, axis: Vector3, edge: Vector3, pole: Vector3) -> void:
	var basis := _hand_basis(side, axis, edge)
	_hold_wrist(side, grip - basis * (_hold[side] as Transform3D).origin, axis, edge, pole)


## The sword's frame in skeleton space for the current pose.
func _sword_now() -> Transform3D:
	return _weapon_frame(_sword_side)


## Any grip weapon's frame: which hand carries it comes from the table.
func _weapon_frame(side: String) -> Transform3D:
	return _skel.get_bone_global_pose(_b(side + "Hand")) * (_hold[side] as Transform3D)


## The off-hand grip weapon (the assassin's left dagger).
func _off_sword_now() -> Transform3D:
	return _weapon_frame(_off_sword_side)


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
	return _hand_direction(_sword_side, elevation_deg, heading_deg)


## Like _direction, but for one named hand: the heading counts from
## forward toward that hand's outside, so the same numbers mirror.
func _hand_direction(side: String, elevation_deg: float, heading_deg: float) -> Vector3:
	var e := deg_to_rad(elevation_deg)
	var h := deg_to_rad(heading_deg)
	var out_side := RIGHT if side == "Right" else -RIGHT
	return (FWD * cos(h) + out_side * sin(h)) * cos(e) + UP * sin(e)


func _plant(side: String, offset: Vector3, yaw_deg: float) -> void:
	var rest: Dictionary = _foot_rest[side]
	_ik(_b(side + "UpLeg"), _b(side + "Leg"), _b(side + "Foot"), (rest["pos"] as Vector3) + offset, FWD)
	_set_gq(_b(side + "Foot"), Quaternion(UP, deg_to_rad(yaw_deg)) * (rest["rot"] as Quaternion))


## A keyed weapon path: [[t, wx, wy, wz, elevation_deg, heading_deg], ...].
## Positions and angles ease between keys; outside the keys clamp.
func _path(keys: Array, t: float) -> Dictionary:
	var first: Array = keys[0]
	if t <= float(first[0]):
		return _path_point(first, first, 0.0)
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if t <= float(b[0]) or i == keys.size() - 1:
			return _path_point(a, b, _smooth((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)))
	return _path_point(keys[keys.size() - 1], keys[keys.size() - 1], 0.0)


func _path_point(a: Array, b: Array, w: float) -> Dictionary:
	var from := Vector3(float(a[1]), float(a[2]), float(a[3]))
	var to := Vector3(float(b[1]), float(b[2]), float(b[3]))
	return {"wrist": from.lerp(to, w), "elev": lerpf(float(a[4]), float(b[4]), w), "head": lerpf(float(a[5]), float(b[5]), w)}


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
	elif _reverse():
		# Both arms hang loose beside the thighs, blades down and back.
		for side in [_sword_side, _off_sword_side]:
			var out := RIGHT if side == "Right" else -RIGHT
			_place(side, _hang_wrist(side) + Vector3(0.0, 0.003 * breath, 0.0) + out * (0.002 * sway * out_side.z),
				_hand_direction(side, float(_recipe["idle_elevation_deg"]) + 0.8 * breath, float(_recipe["idle_heading_deg"])),
				_hang_pole(side))
		return
	elif not _off_sword.is_empty():
		# The off dagger mirrors the sword pose and rides the breath.
		var dagger_wrist: Vector3 = _recipe["idle_off_wrist"]
		_hold_wrist(_off_sword_side, dagger_wrist + Vector3(0.0, 0.003 * breath, 0.0),
			_hand_direction(_off_sword_side, float(_recipe["idle_off_elevation_deg"]), float(_recipe["idle_off_heading_deg"])),
			-UP, _wide_pole(_off_sword_side))
	else:
		# The off hand hangs loose by the thigh. The elbow pole is that
		# hand's own outside, so the arm hangs beside the hip.
		var off_wrist: Vector3 = _recipe["idle_off_wrist"]
		off_wrist += Vector3(0.0, 0.004 * breath, 0.0) - out_side * (0.002 * sway)
		var loose_out := RIGHT if _off_side == "Right" else -RIGHT
		_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), off_wrist, loose_out - UP * 0.35)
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
	var pole := -FWD + (RIGHT if _sword_side == "Right" else -RIGHT) * 0.5
	if str(_recipe.get("strike_kind", "")) == "double":
		pole = _wide_pole(_sword_side)
	_hold_wrist(_sword_side, wrist, axis, -UP, pole)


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


## ------------------------------------------------------------------ hook --

## Paladin Hook. Built from the stance, not from a vendor swing, so it can
## be appended without resampling the clips that are already polished.
## The sword arm reaches forward and yanks back to the hip. The off foot
## takes one short step and returns. The shield arm stays in guard. The
## hips keep the stance, so the pawn does not slide.
func _make_hook() -> Dictionary:
	var length := float(_recipe.get("hook_span", 0.8))
	var fps := 30.0
	var count := int(round(length * fps))
	var keys: Array = _recipe["hook_keys"]
	var step := float(_recipe.get("hook_step", 0.08))
	var lean := float(_recipe.get("hook_lean_deg", 12.0))
	var out_side := RIGHT if _sword_side == "Right" else -RIGHT
	var frames := []
	for i in count + 1:
		var t := length * float(i) / float(count)
		_stance(0.0, 0.0)
		# Positive RIGHT tips the chest back. The reach leans the other way.
		var reach := _smooth(t / 0.36) * (1.0 - _smooth((t - 0.52) / 0.28))
		_turn(_b("Spine"), RIGHT, deg_to_rad(-lean * reach))
		_turn(_b("Spine1"), RIGHT, deg_to_rad(-lean * 0.4 * reach))
		_turn(_b("Head"), RIGHT, deg_to_rad(3.0 * reach))
		var point := _path(keys, t)
		_hold_wrist(_sword_side, point["wrist"], _direction(point["elev"], point["head"]), -UP, _wide_pole(_sword_side))
		_guard()
		var planted := sin(clampf(t / length, 0.0, 1.0) * PI)
		_plant(_sword_side, FWD * (-0.022 + step * planted) + UP * (0.04 * planted) + out_side * 0.008, -16.0 * out_side.z)
		frames.append(_grab())
		if i == 0 or i == int(count * 0.36 / length) or i == int(count * 0.52 / length) or i == count:
			var tip := _sword_tip()
			var foot := _gp(_b(_off_side + "Foot"))
			print("polish_clips: hook t=%.2f tip=(%.3f, %.3f, %.3f) foot_x=%.3f hips_x=%.3f" % [t, tip.x, tip.y, tip.z, foot.x, _skel.get_bone_pose_position(_hips).x])
	return {"length": length, "loop": false, "frames": frames}


func _skill_clip_names() -> Array:
	if not _recipe.has("skill_clips"):
		return []
	return (_recipe["skill_clips"] as Dictionary).keys()


## One skill gesture, built from the stance the same way Hook is.
## The sword follows its keys. A shield stays in guard, shifted only when
## the gesture crosses it over the chest. A two-handed sword keeps the
## other fist on the hilt for every frame. Feet may take a short step, a
## stamp, or pivot in place. The hips keep the stance.
func _make_skill(skill_name: String) -> Dictionary:
	var spec: Dictionary = (_recipe[_gesture_book] as Dictionary)[skill_name]
	if str(spec.get("kind", "")) == "shot":
		return _make_shot_variant(spec)
	if str(spec.get("kind", "")) == "jab":
		return _make_jab_variant(spec)
	var length := float(spec.get("span", 0.8))
	var fps := 30.0
	var count := int(round(length * fps))
	var sword: Array = spec["sword"]
	if str(spec.get("home", "")) == "stance":
		_stance(0.0, 0.0)
		var home_wrist := _gp(_b(_sword_side + "Hand"))
		var axis := _sword_now().basis.y.normalized()
		var home_elev := rad_to_deg(asin(clampf(axis.y, -1.0, 1.0)))
		var home_out := RIGHT if _sword_side == "Right" else -RIGHT
		var flat := Vector3(axis.x, 0.0, axis.z)
		var home_head := 0.0
		if flat.length() > 0.05:
			flat = flat.normalized()
			home_head = rad_to_deg(atan2(flat.dot(home_out), flat.dot(FWD)))
		var keyed: Array = sword.duplicate()
		sword = [[0.0, home_wrist.x, home_wrist.y, home_wrist.z, home_elev, home_head]]
		for row in keyed:
			sword.append(row)
		sword.append([length, home_wrist.x, home_wrist.y, home_wrist.z, home_elev, home_head])
		print("polish_clips: %s home wrist=(%.3f, %.3f, %.3f) elev=%.1f head=%.1f" % [skill_name, home_wrist.x, home_wrist.y, home_wrist.z, home_elev, home_head])
	var off_keys: Array = []
	if spec.has("off") and not _off_sword_side.is_empty():
		off_keys = spec["off"]
		if str(spec.get("off_home", "")) == "stance":
			_stance(0.0, 0.0)
			var ow := _gp(_b(_off_sword_side + "Hand"))
			var oaxis := _weapon_frame(_off_sword_side).basis.y.normalized()
			var oelev := rad_to_deg(asin(clampf(oaxis.y, -1.0, 1.0)))
			var oout := RIGHT if _off_sword_side == "Right" else -RIGHT
			var oflat := Vector3(oaxis.x, 0.0, oaxis.z)
			var ohead := 0.0
			if oflat.length() > 0.05:
				oflat = oflat.normalized()
				ohead = rad_to_deg(atan2(oflat.dot(oout), oflat.dot(FWD)))
			var okeyed: Array = off_keys.duplicate()
			off_keys = [[0.0, ow.x, ow.y, ow.z, oelev, ohead]]
			for row in okeyed:
				off_keys.append(row)
			off_keys.append([length, ow.x, ow.y, ow.z, oelev, ohead])
	var off_hand_keys: Array = []
	if spec.has("off_hand"):
		_stance(0.0, 0.0)
		var ohw := _gp(_b(_off_side + "Hand"))
		off_hand_keys = [[0.0, ohw.x, ohw.y, ohw.z, 0.0, 0.0]]
		for row in (spec["off_hand"] as Array):
			off_hand_keys.append([float(row[0]), float(row[1]), float(row[2]), float(row[3]), 0.0, 0.0])
		off_hand_keys.append([length, ohw.x, ohw.y, ohw.z, 0.0, 0.0])
	var guard_peak: Vector3 = spec.get("guard_peak", Vector3.ZERO)
	var body_keys: Array = spec.get("body", [])
	var guard_keys: Array = spec.get("guard_keys", [])
	var step_keys: Array = spec.get("step_keys", [])
	var lean := float(spec.get("lean_deg", 0.0))
	var yaw := float(spec.get("yaw_deg", 0.0))
	var step := float(spec.get("step", 0.0))
	var stamp := float(spec.get("stamp", 0.0))
	var two_handed := bool(_recipe.get("two_handed", false))
	var out_side := RIGHT if _sword_side == "Right" else -RIGHT
	var off_out := RIGHT if _off_side == "Right" else -RIGHT
	var frames := []
	for i in count + 1:
		var t := length * float(i) / float(count)
		var pulse := sin(clampf(t / length, 0.0, 1.0) * PI)
		_stance(0.0, 0.0)
		var hip_yaw_deg := 0.0
		if not body_keys.is_empty():
			var bv := _sample_vec_keys(body_keys, t, length, 6)
			hip_yaw_deg = bv[0]
			var hip_drop := bv[1]
			var hip_fwd := bv[2]
			var sp_pitch := bv[3]
			var sp_yaw := bv[4]
			var sp_roll := bv[5]
			var hip_pos := _skel.get_bone_pose_position(_hips)
			hip_pos += FWD * hip_fwd + UP * hip_drop + out_side * (hip_yaw_deg * -0.00035)
			_skel.set_bone_pose_position(_hips, hip_pos)
			if absf(hip_yaw_deg) > 0.01:
				_turn(_hips, UP, deg_to_rad(hip_yaw_deg))
			if absf(sp_pitch) > 0.01:
				_turn(_b("Spine"), RIGHT, deg_to_rad(sp_pitch * 0.48))
				_turn(_b("Spine1"), RIGHT, deg_to_rad(sp_pitch * 0.32))
				_turn(_b("Spine2"), RIGHT, deg_to_rad(sp_pitch * 0.20))
			if absf(sp_yaw) > 0.01:
				_turn(_b("Spine"), UP, deg_to_rad(sp_yaw * 0.45))
				_turn(_b("Spine1"), UP, deg_to_rad(sp_yaw * 0.33))
				_turn(_b("Spine2"), UP, deg_to_rad(sp_yaw * 0.22))
			if absf(sp_roll) > 0.01:
				_turn(_b("Spine"), FWD, deg_to_rad(sp_roll * 0.45))
				_turn(_b("Spine1"), FWD, deg_to_rad(sp_roll * 0.35))
				_turn(_b("Spine2"), FWD, deg_to_rad(sp_roll * 0.20))
			# Keep the fighter's eyes locked forward on the opponent through the torque.
			var total_yaw := hip_yaw_deg + sp_yaw
			if absf(total_yaw) > 0.01:
				_turn(_b("Neck"), UP, deg_to_rad(-total_yaw * 0.32))
				_turn(_b("Head"), UP, deg_to_rad(-total_yaw * 0.52))
			if absf(sp_pitch) > 0.01:
				_turn(_b("Neck"), RIGHT, deg_to_rad(-sp_pitch * 0.28))
				_turn(_b("Head"), RIGHT, deg_to_rad(-sp_pitch * 0.40))
			# Re-plant feet after hip shift so knees bend & step dynamically.
			if not step_keys.is_empty():
				var sv := _sample_vec_keys(step_keys, t, length, 5)
				var lead_off := FWD * (0.028 + sv[0]) - out_side * (0.004 - sv[1]) + UP * maxf(0.0, sv[2])
				var trail_off := FWD * (-0.022 + sv[3]) + out_side * (0.008 + sv[4])
				_plant(_off_side, lead_off, 4.0 * out_side.z + hip_yaw_deg * 0.35)
				_plant(_sword_side, trail_off, -16.0 * out_side.z + hip_yaw_deg * 0.28)
			else:
				_plant(_off_side, FWD * 0.028 - out_side * 0.004, 4.0 * out_side.z + hip_yaw_deg * 0.25)
				_plant(_sword_side, FWD * -0.022 + out_side * 0.008, -16.0 * out_side.z + hip_yaw_deg * 0.25)
		else:
			if absf(lean) > 0.01:
				_turn(_b("Spine"), RIGHT, deg_to_rad(lean * pulse))
				_turn(_b("Spine1"), RIGHT, deg_to_rad(lean * 0.35 * pulse))
			if absf(yaw) > 0.01:
				_turn(_b("Spine"), UP, deg_to_rad(yaw * pulse))
				_turn(_b("Spine1"), UP, deg_to_rad(yaw * 0.2 * pulse))
		var point := _path(sword, t)
		_place(_sword_side, point["wrist"], _direction(point["elev"], point["head"]), _wide_pole(_sword_side))
		if not off_keys.is_empty():
			var off_point := _path(off_keys, t)
			_place(_off_sword_side, off_point["wrist"], _hand_direction(_off_sword_side, off_point["elev"], off_point["head"]), _wide_pole(_off_sword_side))
		elif not off_hand_keys.is_empty():
			var oh_point := _path(off_hand_keys, t)
			_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), oh_point["wrist"], off_out + UP * 0.45 - FWD * 0.25)
		if two_handed:
			_second_hand(1.0)
		if not guard_keys.is_empty():
			var gv := _sample_vec_keys(guard_keys, t, length, 3)
			_guard(1.0, Vector3(gv[0], gv[1], gv[2]))
		else:
			_guard(1.0, guard_peak * pulse)
		if body_keys.is_empty():
			if step > 0.001:
				_plant(_sword_side, FWD * (-0.022 + step * pulse) + out_side * 0.008, -16.0 * out_side.z)
			if stamp > 0.001:
				_plant(_off_side, FWD * 0.028 - out_side * 0.004 + UP * (stamp * pulse), 4.0 * out_side.z)
			if absf(yaw) > 0.01:
				_plant(_sword_side, FWD * -0.022 + out_side * 0.008, (-16.0 + yaw * pulse) * out_side.z)
				_plant(_off_side, FWD * 0.028 - out_side * 0.004, (4.0 + yaw * pulse) * out_side.z)
		else:
			_keep_sword_above_ground()
			if not _off_sword.is_empty():
				_keep_weapon_above_ground(_off_sword_side)
		frames.append(_grab())
		if i == 0 or i == count / 2 or i == count:
			var tip := _sword_tip()
			var other_side := str(_shield.get("side", _off_side))
			var other_hand := _gp(_b(other_side + "Hand"))
			print("polish_clips: %s t=%.2f tip=(%.3f, %.3f, %.3f) off=(%.3f, %.3f, %.3f) hips=(%.3f, %.3f)" % [skill_name, t, tip.x, tip.y, tip.z, other_hand.x, other_hand.y, other_hand.z, _skel.get_bone_pose_position(_hips).x, _skel.get_bone_pose_position(_hips).z])
	return {"length": length, "loop": false, "frames": frames}


## Sample a multi-channel keyframed array `[[t, v0, v1, ...], ...]` with
## smoothstep easing, automatically anchored to zeros at t = 0 and t = span.
func _sample_vec_keys(raw_keys: Array, t: float, span: float, width: int) -> Array[float]:
	var keys: Array = []
	var zeros: Array = [0.0]
	for _k in width:
		zeros.append(0.0)
	if raw_keys.is_empty() or float((raw_keys[0] as Array)[0]) > 0.001:
		keys.append(zeros)
	for row in raw_keys:
		keys.append(row)
	if raw_keys.is_empty() or float((raw_keys[raw_keys.size() - 1] as Array)[0]) < span - 0.001:
		var end_zeros := zeros.duplicate()
		end_zeros[0] = span
		keys.append(end_zeros)
	var out: Array[float] = []
	for _k in width:
		out.append(0.0)
	if t <= float((keys[0] as Array)[0]):
		var first: Array = keys[0]
		for k in width:
			out[k] = float(first[k + 1]) if k + 1 < first.size() else 0.0
		return out
	for idx in range(1, keys.size()):
		var a: Array = keys[idx - 1]
		var b: Array = keys[idx]
		if t <= float(b[0]) or idx == keys.size() - 1:
			var w := _smooth((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
			for k in width:
				var va := float(a[k + 1]) if k + 1 < a.size() else 0.0
				var vb := float(b[k + 1]) if k + 1 < b.size() else 0.0
				out[k] = lerpf(va, vb, w)
			return out
	return out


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
	var off_mean := Vector3.ZERO
	for i in count:
		_src(clip, length * float(i) / float(count), center)
		wrist_mean += _gp(_b(_sword_side + "Hand")) / float(count)
		if not _off_sword.is_empty():
			off_mean += _gp(_b(_off_sword_side + "Hand")) / float(count)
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
		_carry_sword(wrist_mean, 1.0, off_mean)
		_guard()
		frames.append(_grab())
	return {"length": length, "loop": true, "frames": frames}


## The sword arm while moving: the wrist follows a share of the vendor's arm
## swing around a carry point, and the blade keeps one direction. A second
## grip weapon gets its own share of its own arm's swing.
func _carry_sword(wrist_mean: Vector3, follow_scale: float = 1.0, off_mean: Vector3 = Vector3.INF) -> void:
	if _reverse() and off_mean != Vector3.INF:
		# Each arm keeps most of the vendor's swing and its own elbow; the
		# carry point sits a little out from the coat, the blade trails.
		var means := {_sword_side: wrist_mean, _off_sword_side: off_mean}
		for side in means:
			var out := RIGHT if side == "Right" else -RIGHT
			var swing := _gp(_b(side + "Hand")) - (means[side] as Vector3)
			var follow := float(_recipe["move_follow"]) * follow_scale
			var wrist := (means[side] as Vector3) + out * float(_recipe["move_out"]) + swing * follow
			var elevation := float(_recipe["move_elevation_deg"]) + clampf(swing.x * 60.0, -8.0, 8.0) * follow_scale
			_place(side, wrist, _hand_direction(side, elevation, float(_recipe["move_heading_deg"])), _elbow_pole(side) + out * 0.15)
		return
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
	var pole := -FWD + out_side * 0.6
	if str(_recipe.get("strike_kind", "")) == "double":
		pole = _wide_pole(_sword_side)
	_hold_wrist(_sword_side, wrist, axis, -UP, pole)
	if not _off_sword.is_empty() and off_mean != Vector3.INF:
		var off_out := RIGHT if _off_sword_side == "Right" else -RIGHT
		var off_swing := _gp(_b(_off_sword_side + "Hand")) - off_mean
		var off_wrist: Vector3 = _recipe["move_off_wrist"]
		off_wrist += off_swing * (float(_recipe["move_off_follow"]) * follow_scale)
		off_wrist.y += _skel.get_bone_pose_position(_hips).y - _rest_hips.y
		off_wrist.z += _skel.get_bone_pose_position(_hips).z - _rest_hips.z
		var off_elev := float(_recipe["move_off_elevation_deg"]) + clampf(off_swing.x * 60.0, -8.0, 8.0) * follow_scale
		var off_pole := -FWD + off_out * 0.6
		if str(_recipe.get("strike_kind", "")) == "double":
			off_pole = _wide_pole(_off_sword_side)
		_hold_wrist(_off_sword_side, off_wrist,
			_hand_direction(_off_sword_side, off_elev, float(_recipe["move_off_heading_deg"])), -UP, off_pole)
	elif _recipe.has("move_off_wrist"):
		# A loose off hand (the archer's string hand) rides beside the hip
		# instead of wherever the vendor clip left it.
		var loose: Vector3 = _recipe["move_off_wrist"]
		loose.y += _skel.get_bone_pose_position(_hips).y - _rest_hips.y
		loose.z += _skel.get_bone_pose_position(_hips).z - _rest_hips.z
		var loose_out := RIGHT if _off_side == "Right" else -RIGHT
		_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), loose, loose_out - UP * 0.25)


## ----------------------------------------------------------------- strike --

func _make_strike() -> Dictionary:
	match str(_recipe.get("strike_kind", "chop")):
		"double":
			return _make_strike_double()
		"shot":
			return _make_strike_shot()
		"jab":
			return _make_strike_jab()
	return _make_strike_chop()


## The two-handed or one-handed cut of the Warrior and the Paladin.
func _make_strike_chop() -> Dictionary:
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


## The assassin's double slash: two fast cuts, the sword arm first and
## the off arm second, over one eased source swing for the body.
func _make_strike_double() -> Dictionary:
	if _reverse():
		return _make_strike_reverse()
	var fps := 30.0
	var count := int(round(STRIKE_SPAN * fps))
	var keys: Array = _recipe["strike_keys"]
	var frames := []
	_put(_idle_pose)
	for i in count + 1:
		var t := STRIKE_SPAN * float(i) / float(count)
		_src("strike", _warp(keys, t))
		_ease_hips(float(_recipe["strike_hips"]))
		_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["strike_spine"]))
		_ease_from_rest(["Neck", "Head"], float(_recipe["strike_head"]))
		var slash := _path(_recipe["slash_sword"], t)
		_hold_wrist(_sword_side, slash["wrist"],
			_hand_direction(_sword_side, slash["elev"], slash["head"]), -UP, _stab_pole(_sword_side))
		var cross := _path(_recipe["slash_off"], t)
		_hold_wrist(_off_sword_side, cross["wrist"],
			_hand_direction(_off_sword_side, cross["elev"], cross["head"]), -UP, _stab_pole(_off_sword_side))
		var blend := maxf(1.0 - _smooth(t / 0.1), _smooth((t - (STRIKE_SPAN - 0.12)) / 0.12))
		_toward(_idle_pose, blend)
		frames.append(_grab())
	return {"length": STRIKE_SPAN, "loop": false, "frames": frames}


## The reverse-grip double cut: the vendor's arms and torso throw both
## blows, so the elbows bend and the chest turns into each one. When the
## catalogue has no two-handed attack, the off arm comes from a second
## preset (`strike_off`) and the torso passes from the first to the second
## between the cuts. Only the fists are corrected, a share of the way from
## the vendor's wrist toward the blade leading out ahead of the forearm.
func _make_strike_reverse() -> Dictionary:
	var fps := 30.0
	var count := int(round(STRIKE_SPAN * fps))
	var keys: Array = _recipe["strike_keys"]
	var lead := float(_recipe.get("strike_blade_lead", 0.0))
	var two_sources := _recipe.has("strike_off_keys")
	var frames := []
	_put(_idle_pose)
	var stance_feet := {}
	for side in ["Left", "Right"]:
		stance_feet[side] = _skel.get_bone_global_pose(_b(side + "Foot"))
	for i in count + 1:
		var t := STRIKE_SPAN * float(i) / float(count)
		_src("strike", _warp(keys, t))
		if two_sources:
			var first := _grab()
			_src("strike_off", _warp(_recipe["strike_off_keys"], t))
			var second := _grab()
			var swap: Array = _recipe["strike_body_swap"]
			_put(first)
			_toward(second, _smooth((t - float(swap[0])) / (float(swap[1]) - float(swap[0]))))
			_toward(first, 1.0, _chain(_sword_side, "arm"))
			_toward(second, 1.0, _chain(_off_sword_side, "arm"))
		_ease_hips(float(_recipe["strike_hips"]))
		_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["strike_spine"]))
		_ease_from_rest(["Neck", "Head"], float(_recipe["strike_head"]))
		# The boxing presets crouch into a wide stance; the boots stay where
		# the stance has them and the hips drop only part of the way.
		var hips := _skel.get_bone_pose_position(_hips)
		var stance_hips: Vector3 = _idle_pose["hips"]
		_skel.set_bone_pose_position(_hips, Vector3(stance_hips.x, lerpf(stance_hips.y, hips.y, float(_recipe["strike_drop"])), stance_hips.z))
		for side in ["Left", "Right"]:
			var foot: Transform3D = stance_feet[side]
			_ik(_b(side + "UpLeg"), _b(side + "Leg"), _b(side + "Foot"), foot.origin, FWD)
			_set_gq(_b(side + "Foot"), foot.basis.get_rotation_quaternion())
		for side in [_sword_side, _off_sword_side]:
			var hand := _b(side + "Hand")
			var have := _weapon_frame(side).basis.y.normalized()
			var forearm := (_gp(hand) - _gp(_b(side + "ForeArm"))).normalized()
			var vendor := _skel.get_bone_pose_rotation(hand)
			_bend_wrist(side, have.slerp(forearm, lead))
			if lead <= 0.0:
				_skel.set_bone_pose_rotation(hand, vendor)
		var blend := maxf(1.0 - _smooth(t / 0.12), _smooth((t - (STRIKE_SPAN - 0.16)) / 0.16))
		_toward(_idle_pose, blend)
		frames.append(_grab())
	return {"length": STRIKE_SPAN, "loop": false, "frames": frames}


## The archer's shot: raise the bow to the aim line, draw the string hand
## back to the cheek, hold, release, recover.
func _make_strike_shot() -> Dictionary:
	var fps := 30.0
	var count := int(round(STRIKE_SPAN * fps))
	var keys: Array = _recipe["strike_keys"]
	var frames := []
	_put(_idle_pose)
	var idle_wrist := _gp(_b(_sword_side + "Hand"))
	var idle_axis := _sword_now().basis.y.normalized()
	for i in count + 1:
		var t := STRIKE_SPAN * float(i) / float(count)
		_src("strike", _warp(keys, t))
		_ease_hips(float(_recipe["strike_hips"]))
		_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["strike_spine"]))
		_ease_from_rest(["Neck", "Head"], float(_recipe["strike_head"]))
		var raise := _smooth(t / float(_recipe["shot_raise"]))
		var draw := _smooth((t - float(_recipe["shot_raise"])) / maxf(float(_recipe["shot_draw"]) - float(_recipe["shot_raise"]), 0.0001))
		var released := _smooth((t - float(_recipe["shot_release"])) / 0.1)
		# The bow arm lifts to the aim line; the arrow line settles level.
		var aim: Vector3 = _recipe["shot_wrist"]
		var out_side := RIGHT if _sword_side == "Right" else -RIGHT
		var bow_wrist := idle_wrist.lerp(aim, raise)
		bow_wrist.y += _skel.get_bone_pose_position(_hips).y - (_idle_pose["hips"] as Vector3).y
		var aim_axis := _hand_direction(_sword_side, float(_recipe["shot_elevation_deg"]), float(_recipe["shot_heading_deg"]))
		var axis := idle_axis.slerp(aim_axis, raise).slerp(aim_axis.rotated(UP, deg_to_rad(3.0)), released)
		# The bow elbow stays out on the bow side, not back through the ribs.
		_hold_wrist(_sword_side, bow_wrist, axis, -UP, out_side - FWD * 0.25)
		# The string hand draws back from the extended bow to the cheek.
		# Its elbow lifts out to its own side, the way a draw holds.
		var grip := _sword_now().origin
		var anchor: Vector3 = _recipe["draw_to"]
		var draw_hand := grip.lerp(anchor, draw)
		draw_hand += UP * sin(draw * PI) * 0.03
		draw_hand = draw_hand.lerp(grip.lerp(anchor, 0.25), released)
		var draw_out := RIGHT if _off_side == "Right" else -RIGHT
		_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), draw_hand, draw_out + UP * 0.85)
		var blend := maxf(1.0 - _smooth(t / 0.12), _smooth((t - (STRIKE_SPAN - 0.18)) / 0.18))
		_toward(_idle_pose, blend)
		frames.append(_grab())
	return {"length": STRIKE_SPAN, "loop": false, "frames": frames}


## A second or third bow shot. The body still rides the strike clip; only
## the aim line, the draw, and the release time change.
func _make_shot_variant(spec: Dictionary) -> Dictionary:
	var saved := {}
	for key in ["shot_wrist", "shot_elevation_deg", "shot_heading_deg", "shot_raise", "shot_draw", "shot_release", "draw_to"]:
		if spec.has(key):
			saved[key] = _recipe[key]
			_recipe[key] = spec[key]
	var clip := _make_strike_shot()
	for key in saved:
		_recipe[key] = saved[key]
	return clip


## A second or third staff cast. The body still rides the strike clip;
## only where the orb finishes, and how long the thrust holds, change.
func _make_jab_variant(spec: Dictionary) -> Dictionary:
	var saved := {}
	for key in ["jab_wrist", "jab_elevation_deg", "jab_heading_deg", "jab_thrust", "jab_hold"]:
		if spec.has(key):
			saved[key] = _recipe[key]
			_recipe[key] = spec[key]
	var clip := _make_strike_jab()
	for key in saved:
		_recipe[key] = saved[key]
	return clip


## The mage's jab: cock the staff back, thrust the orb to the cast pose,
## hold, recover. strike is the forward thrust. strike_b and strike_c
## reuse this with a higher finish.
func _make_strike_jab() -> Dictionary:
	var fps := 30.0
	var count := int(round(STRIKE_SPAN * fps))
	var keys: Array = _recipe["strike_keys"]
	var frames := []
	_put(_idle_pose)
	var idle_wrist := _gp(_b(_sword_side + "Hand"))
	var idle_axis := _sword_now().basis.y.normalized()
	for i in count + 1:
		var t := STRIKE_SPAN * float(i) / float(count)
		_src("strike", _warp(keys, t))
		_ease_hips(float(_recipe["strike_hips"]))
		_ease_from_rest(["Spine", "Spine1", "Spine2"], float(_recipe["strike_spine"]))
		_ease_from_rest(["Neck", "Head"], float(_recipe["strike_head"]))
		var cock := _smooth(t / 0.18) * (1.0 - _smooth((t - 0.18) / 0.12))
		var thrust := _smooth((t - 0.28) / maxf(float(_recipe["jab_thrust"]) - 0.28, 0.0001))
		var back := _smooth((t - float(_recipe["jab_hold"])) / 0.25)
		var out_t := clampf(thrust, 0.0, 1.0 - back)
		var back_wrist := idle_wrist + Vector3(-0.05, 0.0, 0.0)
		var wrist := idle_wrist.lerp(back_wrist, cock).lerp(_recipe["jab_wrist"], out_t)
		var axis := idle_axis.slerp(_hand_direction(_sword_side, float(_recipe["jab_elevation_deg"]), float(_recipe["jab_heading_deg"])), out_t)
		_hold_wrist(_sword_side, wrist, axis, -UP, _elbow_pole(_sword_side))
		var blend := maxf(1.0 - _smooth(t / 0.12), _smooth((t - (STRIKE_SPAN - 0.2)) / 0.2))
		_toward(_idle_pose, blend)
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
	var idle_off_axis := _off_sword_now().basis.y.normalized() if not _off_sword.is_empty() else Vector3.ZERO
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
		_place(_sword_side, wrist, axis, -FWD + (RIGHT if _sword_side == "Right" else -RIGHT) * 0.5)
		if _reverse():
			_bend_wrist(_off_sword_side, idle_off_axis)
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
		if not _off_sword.is_empty():
			_keep_weapon_above_ground(_off_sword_side)
		frames.append(_grab())
	return {"length": anim.length, "loop": false, "frames": frames}


## A dropped arm must not push the blade through the floor: tip the fist
## until the whole blade lies on or above the ground.
func _keep_sword_above_ground() -> void:
	_keep_weapon_above_ground(_sword_side)


func _keep_weapon_above_ground(side: String) -> void:
	var hand := _b(side + "Hand")
	var tip_along := float(_sword["tip"]) if side == _sword_side else float(_off_sword["tip"])
	for _i in 6:
		var sword := _weapon_frame(side)
		var tip := sword * Vector3(0.0, tip_along, 0.0)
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
		_place(_sword_side, wrist, axis, -FWD + out_side * 0.5)
		# The off arm swings wide for balance.
		if not _shield.is_empty():
			# The shield lifts and swings out a little.
			_guard(1.0, (_recipe["jump_guard_shift"] as Vector3) * lift)
		elif not _off_sword.is_empty():
			# The off dagger rides its own lift and sweep.
			var dagger_wrist := idle_off_wrist + (_recipe["jump_off_lift"] as Vector3) * lift
			var off_out := RIGHT if _off_sword_side == "Right" else -RIGHT
			var off_axis := (_off_sword_now().basis.y.normalized()).slerp(
				_hand_direction(_off_sword_side, float(_recipe["jump_off_elevation_deg"]), float(_recipe["jump_off_heading_deg"])), lift)
			_place(_off_sword_side, dagger_wrist, off_axis, -FWD + off_out * 0.5)
		else:
			var wide: Vector3 = _recipe["jump_off_wrist"]
			var off_wrist := idle_off_wrist.lerp(Vector3(wide.x, wide.y, -out_side.z * wide.z), lift)
			_ik(_b(_off_side + "Arm"), _b(_off_side + "ForeArm"), _b(_off_side + "Hand"), off_wrist, -FWD - out_side * 0.4)
		var blend := maxf(1.0 - _smooth(out_t / 0.08), _smooth((out_t - (JUMP_SPAN - 0.1)) / 0.1) * 0.6)
		_toward(_idle_pose, blend)
		frames.append(_grab())
	print("polish_clips: jump air window %.2f..%.2f s of the raw clip" % [takeoff, landing])
	return {"length": JUMP_SPAN, "loop": false, "frames": frames}
