class_name UiScaleRules
extends RefCounted
## Pure static zoom-adaptive scaling curves for 3D overhead labels, HP bars,
## and floating CombatText popups, plus non-overlapping popup staggering.
## No scene tree, no state.

const NEAR_DIST := 4.0
const MID_DIST := 10.5
const FAR_DIST := 24.0

const OVERHEAD_MIN := 0.42
const OVERHEAD_MID := 0.78
const OVERHEAD_MAX := 1.12

const POPUP_MIN := 0.48
const POPUP_MID := 0.85
const POPUP_MAX := 1.15


## Smooth zoom-adaptive scale factor for overhead nameplates, HP bars, and
## status badges: compact when zoomed in close, legible at mid/far distance.
static func overhead_scale(cam_dist: float) -> float:
	var d := maxf(0.5, cam_dist)
	if d <= NEAR_DIST:
		return OVERHEAD_MIN
	if d <= MID_DIST:
		var t := (d - NEAR_DIST) / (MID_DIST - NEAR_DIST)
		return lerpf(OVERHEAD_MIN, OVERHEAD_MID, t)
	var t2 := clampf((d - MID_DIST) / (FAR_DIST - MID_DIST), 0.0, 1.0)
	return lerpf(OVERHEAD_MID, OVERHEAD_MAX, t2)


## Compact vertical stack positions above a pawn's head, scaled with zoom so
## tags hug the character cleanly at close zoom without overlapping.
static func overhead_stack_y(body_height: float, scale: float) -> Dictionary:
	var s := clampf(scale, OVERHEAD_MIN, OVERHEAD_MAX)
	var base := body_height + 0.24
	return {
		"class_y": base + 0.14 * s,
		"name_y": base + 0.46 * s,
		"bar_y": base + 0.78 * s,
		"status_y": base + 1.02 * s,
	}


## Smooth zoom-adaptive scale for floating CombatText damage/gold/heal popups.
static func combat_text_scale(cam_dist: float) -> float:
	var d := maxf(0.5, cam_dist)
	if d <= NEAR_DIST:
		return POPUP_MIN
	if d <= MID_DIST:
		var t := (d - NEAR_DIST) / (MID_DIST - NEAR_DIST)
		return lerpf(POPUP_MIN, POPUP_MID, t)
	var t2 := clampf((d - MID_DIST) / (FAR_DIST - MID_DIST), 0.0, 1.0)
	return lerpf(POPUP_MID, POPUP_MAX, t2)


## Non-overlapping 3D spawn offset for simultaneous CombatText popups in the
## same spatial bucket (slot_index 0, 1, 2, ...).
static func stagger_offset(slot_index: int, kind: String = "damage") -> Vector3:
	var lane := slot_index % 4
	var tier := int(slot_index / 4)
	if kind == "gold":
		var gx := 0.48 + 0.22 * float(lane % 2)
		return Vector3(gx, 0.62 + 0.34 * float(lane) + 0.25 * float(tier), 0.0)
	if kind == "heal":
		var hx := -0.45 - 0.18 * float(lane % 2)
		return Vector3(hx, 0.22 + 0.32 * float(lane) + 0.22 * float(tier), 0.0)
	var side := 1.0 if lane % 2 == 0 else -1.0
	var mag := 0.26 + 0.22 * float(int(lane / 2))
	return Vector3(side * mag, 0.30 * float(lane) + 0.28 * float(tier), 0.0)
