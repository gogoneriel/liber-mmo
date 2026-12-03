class_name JumpRules
extends RefCounted
## Pure static jump rules for the milestone-3 jump addendum. Second owner
## override of 2026-12-03: the milestone-2 brief listed the jump as out of
## scope; the owner asked for it anyway. No scene tree, no state.
##
## Space is a jump edge. The first jump needs the floor; one extra air jump
## is allowed per takeoff. Air control is total and every hit test ignores Y,
## so the jump never touches combat.

const GRAVITY := 9.8
const JUMP_IMPULSE := 4.5
const MAX_AIR_JUMPS := 1


## Peak height of one jump: impulse² / (2·gravity) = 1.033 m.
static func peak_height() -> float:
	return JUMP_IMPULSE * JUMP_IMPULSE / (2.0 * GRAVITY)


## Total airtime of one jump: 2·impulse / gravity = 0.918 s.
static func air_time() -> float:
	return 2.0 * JUMP_IMPULSE / GRAVITY


## Acceptance: alive, phase running, not blocked by crowd control. On the
## floor the first jump is always available; airborne, the MAX_AIR_JUMPS
## budget decides.
static func can_jump(alive: bool, phase_running: bool, cc_blocked: bool, grounded: bool, air_jumps_used: int) -> bool:
	if not alive or not phase_running or cc_blocked:
		return false
	return grounded or air_jumps_used < MAX_AIR_JUMPS


## The budget after an accepted jump: a grounded takeoff keeps it intact for
## the air jump; an airborne jump spends one.
static func air_jumps_after(grounded: bool, air_jumps_used: int) -> int:
	return air_jumps_used if grounded else air_jumps_used + 1
