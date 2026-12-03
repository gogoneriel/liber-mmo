extends RefCounted
## Unit tests for JumpRules, locked to the milestone-3 jump addendum:
## realistic gravity 9.8, impulse 4.5 (peak 1.033 m, airtime 0.918 s), one
## extra air jump per takeoff, and the full acceptance matrix.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Constants exact.
	if JumpRules.GRAVITY != 9.8:
		failures.append("GRAVITY is not 9.8")
	if JumpRules.JUMP_IMPULSE != 4.5:
		failures.append("JUMP_IMPULSE is not 4.5")
	if JumpRules.MAX_AIR_JUMPS != 1:
		failures.append("MAX_AIR_JUMPS is not 1")

	# The arc math: peak = impulse² / 2g, airtime = 2·impulse / g.
	if not is_equal_approx(JumpRules.peak_height(), 4.5 * 4.5 / (2.0 * 9.8)):
		failures.append("peak_height is not 1.033 m")
	if not is_equal_approx(JumpRules.air_time(), 2.0 * 4.5 / 9.8):
		failures.append("air_time is not 0.918 s")

	# The double-jump apex (jump at the first apex) stays under the 4 m walls
	# and clears the scenario's 1.2 m proof bar.
	var double_apex := 2.0 * JumpRules.peak_height()
	if double_apex < 1.2:
		failures.append("double-jump apex cannot prove the double jump")
	if double_apex >= 4.0:
		failures.append("double-jump apex can clear the walls")

	# Acceptance: refuse when dead, outside the running phases, or blocked
	# by crowd control.
	if JumpRules.can_jump(false, true, false, true, 0):
		failures.append("a dead pawn can jump")
	if JumpRules.can_jump(true, false, false, true, 0):
		failures.append("a pawn can jump outside the running phases")
	if JumpRules.can_jump(true, true, true, true, 0):
		failures.append("a CC-blocked pawn can jump")

	# Acceptance: the grounded jump is always available; the air jump is a
	# one-shot budget.
	if not JumpRules.can_jump(true, true, false, true, 0):
		failures.append("the grounded jump was refused")
	if not JumpRules.can_jump(true, true, false, true, 1):
		failures.append("the grounded jump was refused after an air jump")
	if not JumpRules.can_jump(true, true, false, false, 0):
		failures.append("the first air jump was refused")
	if JumpRules.can_jump(true, true, false, false, 1):
		failures.append("a second air jump was accepted")
	if JumpRules.can_jump(true, true, false, false, 2):
		failures.append("a third air jump was accepted")

	# Budget bookkeeping: the grounded takeoff keeps it, the air jump spends it.
	if JumpRules.air_jumps_after(true, 0) != 0:
		failures.append("a grounded jump spent the air budget")
	if JumpRules.air_jumps_after(true, 1) != 1:
		failures.append("a grounded jump changed the air budget")
	if JumpRules.air_jumps_after(false, 0) != 1:
		failures.append("the air jump did not spend the budget")

	return {"pass": failures.is_empty(), "failures": failures}
