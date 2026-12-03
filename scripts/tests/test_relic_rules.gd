extends RefCounted
## Unit tests for RelicRules. Runs headless through run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Radius: XZ distance from the origin.
	if not RelicRules.in_radius(Vector3(8.0, 1.5, 0.0)):
		failures.append("in_radius false at exactly 8 m")
	if RelicRules.in_radius(Vector3(8.01, 1.5, 0.0)):
		failures.append("in_radius true past 8 m")
	if not RelicRules.in_radius(Vector3(0.0, 30.0, 0.0)):
		failures.append("in_radius false at the origin height (Y ignored)")

	# 1 attacker: 0 -> +100 in exactly 10.0 s of accumulated delta.
	var control := 0.0
	for _step in range(100):
		control = RelicRules.integrate(control, 1, 0, 0.1)
	if not is_equal_approx(control, 100.0):
		failures.append("one attacker did not reach +100 in 10.0 s (got %f)" % control)
	if not RelicRules.owns(control, "aethor"):
		failures.append("aethor does not own +100")

	# 2 attackers in 6.67 s (15/s).
	control = RelicRules.integrate(0.0, 2, 0, 6.67)
	if not is_equal_approx(control, 100.0):
		failures.append("two attackers did not reach +100 in 6.67 s (got %f)" % control)

	# 4 and 7 attackers clamp at the same 20/s speed.
	if not is_equal_approx(RelicRules.integrate(0.0, 4, 0, 5.0), 100.0):
		failures.append("four attackers do not move at 20/s")
	if not is_equal_approx(RelicRules.integrate(0.0, 7, 0, 5.0), 100.0):
		failures.append("seven attackers do not clamp at 20/s")

	# Contested freezes at +40; an empty radius freezes a partial control.
	if not is_equal_approx(RelicRules.integrate(40.0, 3, 2, 5.0), 40.0):
		failures.append("contested control moved")
	if not is_equal_approx(RelicRules.integrate(40.0, 0, 0, 5.0), 40.0):
		failures.append("empty radius decayed a partial control")

	# Rocket direction and the mirror extreme.
	control = 0.0
	for _step in range(100):
		control = RelicRules.integrate(control, 0, 1, 0.1)
	if not is_equal_approx(control, -100.0):
		failures.append("one drakhar did not reach -100 (got %f)" % control)
	if not RelicRules.owns(control, "drakhar"):
		failures.append("drakhar does not own -100")
	if RelicRules.owns(99.9, "aethor") or RelicRules.owns(-99.9, "drakhar"):
		failures.append("possession exists away from the extreme")
	if RelicRules.owns(100.0, "uni"):
		failures.append("uni can own the relic")

	# Capture: +5 once, 0 on re-entry with the same owner, +5 again after
	# the enemy held it.
	var award := RelicRules.capture_award(99.0, 100.0, "")
	if int(award["award"]) != 5 or str(award["last_owner"]) != "aethor":
		failures.append("first aethor capture did not award 5 to aethor")
	award = RelicRules.capture_award(99.5, 100.0, "aethor")
	if int(award["award"]) != 0 or str(award["last_owner"]) != "aethor":
		failures.append("aethor re-entry awarded again")
	award = RelicRules.capture_award(99.0, 100.0, "drakhar")
	if int(award["award"]) != 5 or str(award["last_owner"]) != "aethor":
		failures.append("capture back from drakhar did not award 5")
	award = RelicRules.capture_award(-99.0, -100.0, "aethor")
	if int(award["award"]) != 5 or str(award["last_owner"]) != "drakhar":
		failures.append("drakhar capture did not award 5 to drakhar")
	award = RelicRules.capture_award(30.0, 60.0, "")
	if int(award["award"]) != 0 or str(award["last_owner"]) != "":
		failures.append("partial control awarded or changed the owner")
	award = RelicRules.capture_award(100.0, 100.0, "aethor")
	if int(award["award"]) != 0:
		failures.append("staying at the extreme awarded")

	# Hold tick: 1 point per full 10 s, remainder kept; contest pauses; not
	# holding zeroes.
	var tick := RelicRules.hold_tick(9.5, 0.6, true, false)
	if int(tick["points"]) != 1 or not is_equal_approx(float(tick["accumulator"]), 0.1):
		failures.append("hold tick did not pay 1 and keep the remainder")
	tick = RelicRules.hold_tick(9.5, 5.0, true, true)
	if int(tick["points"]) != 0 or not is_equal_approx(float(tick["accumulator"]), 9.5):
		failures.append("contest did not pause the accumulator")
	tick = RelicRules.hold_tick(9.5, 5.0, false, false)
	if int(tick["points"]) != 0 or not is_equal_approx(float(tick["accumulator"]), 0.0):
		failures.append("losing the extreme did not zero the accumulator")

	return {"pass": failures.is_empty(), "failures": failures}
