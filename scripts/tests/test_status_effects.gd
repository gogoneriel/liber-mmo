extends RefCounted
## Unit tests for StatusEffects: apply/refresh/expiry, movement, ticks,
## dispel and the stance/evasion helpers, per docs/design/milestone-3.md.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Basic apply and expiry.
	var s := {}
	StatusEffects.apply(s, "stun", 0.0, 3.0)
	if not StatusEffects.has(s, "stun", 2.9):
		failures.append("stun lost before 3.0 s")
	if StatusEffects.has(s, "stun", 3.0):
		failures.append("stun still active at 3.0 s")

	# Re-application refreshes the window and keeps the strongest magnitude.
	s = {}
	StatusEffects.apply(s, "slow", 0.0, 6.0, {"value": 0.4})
	StatusEffects.apply(s, "slow", 3.0, 2.0, {"value": 0.3})
	if not StatusEffects.has(s, "slow", 5.9) or StatusEffects.has(s, "slow", 6.0):
		failures.append("slow re-apply did not refresh to the longer window")
	if not is_equal_approx(StatusEffects.value(s, "slow", "value"), 0.4):
		failures.append("slow re-apply weakened the magnitude")
	StatusEffects.apply(s, "slow", 4.0, 6.0, {"value": 0.5})
	if not is_equal_approx(StatusEffects.value(s, "slow", "value"), 0.5):
		failures.append("stronger slow did not take over")

	# Different kinds coexist.
	s = {}
	StatusEffects.apply(s, "stun", 0.0, 1.0)
	StatusEffects.apply(s, "root", 0.0, 2.0)
	StatusEffects.apply(s, "slow", 0.0, 3.0, {"value": 0.4})
	for key in ["stun", "root", "slow"]:
		if not StatusEffects.has(s, key, 0.5):
			failures.append("%s does not coexist" % key)

	# Movement factors.
	s = {}
	StatusEffects.apply(s, "stun", 0.0, 1.0)
	if not is_zero_approx(StatusEffects.speed_factor(s, 0.5)):
		failures.append("stunned pawn still moves")
	if StatusEffects.can_move(s, 0.5) or StatusEffects.can_act(s, 0.5):
		failures.append("stunned pawn can move or act")
	s = {}
	StatusEffects.apply(s, "root", 0.0, 1.0)
	if not is_zero_approx(StatusEffects.speed_factor(s, 0.5)):
		failures.append("rooted pawn still moves")
	if StatusEffects.can_move(s, 0.5):
		failures.append("rooted pawn can move")
	if not StatusEffects.can_act(s, 0.5):
		failures.append("rooted pawn cannot act")
	s = {}
	StatusEffects.apply(s, "slow", 0.0, 1.0, {"value": 0.4})
	if not is_equal_approx(StatusEffects.speed_factor(s, 0.5), 0.6):
		failures.append("40% slow is not 0.6 speed")
	StatusEffects.apply(s, "haste", 0.0, 1.0, {"value": 0.25})
	if not is_equal_approx(StatusEffects.speed_factor(s, 0.5), 0.75):
		failures.append("haste+slow is not 0.75 speed")
	s = {}
	StatusEffects.apply(s, "polymorph", 0.0, 1.0)
	if not is_equal_approx(StatusEffects.speed_factor(s, 0.5), 0.8):
		failures.append("polymorph speed is not 0.8")
	if not StatusEffects.can_move(s, 0.5):
		failures.append("polymorphed pawn cannot move")
	if StatusEffects.can_act(s, 0.5):
		failures.append("polymorphed pawn can act")

	# DoT ticks: every 1.0 s while the window is open.
	s = {}
	StatusEffects.apply(s, "dot", 0.0, 6.0, {"dps": 25.0, "dtype": "physical", "interval": 1.0})
	var events := StatusEffects.tick(s, 0.5)
	if not (events["dot"] as Array).is_empty():
		failures.append("dot ticked before its interval")
	events = StatusEffects.tick(s, 1.0)
	if (events["dot"] as Array).size() != 1 or not is_equal_approx(float((events["dot"][0] as Dictionary)["dps"]), 25.0):
		failures.append("dot did not tick once at 1.0 s")
	var credited_dot := {}
	StatusEffects.apply(credited_dot, "dot", 0.0, 3.0, {"dps": 8.0, "dtype": "physical", "interval": 1.0, "by": 11, "by_name": "Ana"})
	var credited_events := StatusEffects.tick(credited_dot, 1.0)
	var credited: Dictionary = (credited_events["dot"] as Array)[0] if not (credited_events["dot"] as Array).is_empty() else {}
	if int(credited.get("by", -1)) != 11 or str(credited.get("by_name", "")) != "Ana":
		failures.append("dot tick must keep the attacker id and name")
	var ticks := 0
	var now := 1.1
	while now <= 6.2:
		events = StatusEffects.tick(s, now)
		ticks += (events["dot"] as Array).size()
		now += 0.1
	if ticks != 5:
		failures.append("dot did not tick 5 more times over 6 s (got %d)" % ticks)

	# HoT ticks: Regeneration heals 30 every 2.0 s for 10 s -> 5 ticks.
	s = {}
	StatusEffects.apply(s, "hot", 0.0, 10.0, {"amount": 30, "interval": 2.0})
	var heals := 0
	now = 0.1
	while now <= 10.2:
		events = StatusEffects.tick(s, now)
		heals += (events["heal"] as Array).size()
		now += 0.1
	if heals != 5:
		failures.append("hot did not tick 5 times (got %d)" % heals)

	# Prune reports and removes the expired entries.
	s = {}
	StatusEffects.apply(s, "stun", 0.0, 1.0)
	StatusEffects.apply(s, "guardian", 0.0, 10.0)
	var expired := StatusEffects.prune(s, 1.0)
	if not expired.has("stun") or expired.has("guardian") or s.has("stun"):
		failures.append("prune did not drop only the expired stun")

	# Dispel removes the most recent beneficial status and reports it.
	s = {}
	StatusEffects.apply(s, "guardian", 0.0, 10.0)
	StatusEffects.apply(s, "bless", 1.0, 300.0)
	StatusEffects.apply(s, "haste", 2.0, 10.0, {"value": 0.25})
	if StatusEffects.dispel(s, 2.5) != "haste" or s.has("haste"):
		failures.append("dispel did not remove the most recent buff")
	if StatusEffects.dispel(s, 2.5) != "bless":
		failures.append("second dispel did not take the next most recent")

	# Evasion rolls once per direct hit.
	var rng := RandomNumberGenerator.new()
	s = {}
	StatusEffects.apply(s, "evasion", 0.0, 1.0, {"value": 1.0})
	if not StatusEffects.evades(rng, s, 0.5):
		failures.append("evasion 1.0 did not dodge")
	s = {}
	if StatusEffects.evades(rng, s, 0.5):
		failures.append("evasion without the status dodged")

	# Stance window is the pinned 5.0 s.
	if StatusEffects.STANCE_WINDOW != 5.0:
		failures.append("STANCE_WINDOW is not 5.0")
	s = {}
	StatusEffects.apply(s, "stance", 0.0, StatusEffects.STANCE_WINDOW)
	if not StatusEffects.stance_active(s, 4.9) or StatusEffects.stance_active(s, 5.0):
		failures.append("stance window is not exactly 5.0 s")

	# Revitalize: 1.5% of max HP per second, precomputed per tick.
	s = {}
	StatusEffects.apply(s, "regen", 0.0, 45.0, {"amount": int(round(0.015 * 130.0)), "interval": 1.0})
	if int((s["regen"] as Dictionary)["amount"]) != 2:
		failures.append("warrior regen is not 2 HP per tick")

	# Elemental ETH statuses: freeze stops move+act; eth_air boosts speed; internal marks hidden.
	s = {}
	StatusEffects.apply(s, "freeze", 0.0, 3.0)
	if StatusEffects.can_move(s, 1.0) or StatusEffects.can_act(s, 1.0) or not is_zero_approx(StatusEffects.speed_factor(s, 1.0)):
		failures.append("freeze did not halt movement and actions")
	s = {}
	StatusEffects.apply(s, "eth_air", 0.0, 5.0, {"value": 0.20})
	if not is_equal_approx(StatusEffects.speed_factor(s, 1.0), 1.20):
		failures.append("eth_air 20% buff did not boost speed_factor to 1.20")
	StatusEffects.apply(s, "eth_mark", 0.0, 2.0, {"element": "fire", "owner_id": 1})
	StatusEffects.apply(s, "combo_immune", 0.0, 8.0)
	var vis := StatusEffects.visible_statuses(s, 1.0)
	if vis.has("eth_mark") or vis.has("combo_immune"):
		failures.append("internal status leaked into visible_statuses: " + str(vis))
	if not vis.has("eth_air"):
		failures.append("eth_air missing from visible_statuses")

	return {"pass": failures.is_empty(), "failures": failures}
