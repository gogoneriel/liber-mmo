extends RefCounted
## Assassin kit locked to docs/design/milestone-3.md: Sidestep, Shadow
## Step, Venom Strike, Quickstep, Hide.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("assassin")

	if kit.size() != 5:
		failures.append("assassin kit is not five skills")

	var sidestep: Dictionary = kit[0]
	if str(sidestep.get("key")) != "sidestep" or int(sidestep.get("mp")) != 12 or not is_equal_approx(float(sidestep.get("cooldown")), 15.0) \
			or not is_equal_approx(float(sidestep.get("stance")), 5.0) or str(sidestep.get("target")) != "self":
		failures.append("Sidestep does not match the brief")

	var shadow_step: Dictionary = kit[1]
	if str(shadow_step.get("key")) != "shadow_step" or int(shadow_step.get("mp")) != 25 or not is_equal_approx(float(shadow_step.get("cooldown")), 12.0) \
			or not (shadow_step.get("damage") == Vector2i(50, 70)) or not is_equal_approx(float(shadow_step.get("teleport_behind")), 1.2) \
			or not is_equal_approx(float(shadow_step.get("range")), 6.0):
		failures.append("Shadow Step does not match the brief")

	var venom: Dictionary = kit[2]
	if str(venom.get("key")) != "venom_strike" or int(venom.get("mp")) != 28 or not is_equal_approx(float(venom.get("cooldown")), 10.0) \
			or not (venom.get("damage") == Vector2i(40, 60)) or not is_equal_approx(float(venom.get("dot")), 25.0) \
			or not is_equal_approx(float(venom.get("dot_time")), 6.0) or str(venom.get("dot_type")) != "physical" \
			or not is_equal_approx(float(venom.get("root")), 2.5) or not is_equal_approx(float(venom.get("range")), 2.5):
		failures.append("Venom Strike does not match the brief")

	var quickstep: Dictionary = kit[3]
	if str(quickstep.get("key")) != "quickstep" or int(quickstep.get("mp")) != 20 or not is_equal_approx(float(quickstep.get("cooldown")), 25.0) \
			or not is_equal_approx(float(quickstep.get("haste")), 0.25) or not is_equal_approx(float(quickstep.get("evasion")), 0.15) \
			or not is_equal_approx(float(quickstep.get("buff_time")), 10.0):
		failures.append("Quickstep does not match the brief")

	var hide: Dictionary = kit[4]
	if str(hide.get("key")) != "hide" or int(hide.get("mp")) != 30 or not is_equal_approx(float(hide.get("cooldown")), 30.0) \
			or not is_equal_approx(float(hide.get("stealth")), 15.0) or not bool(hide.get("stealth_break_on_damage")):
		failures.append("Hide does not match the brief")

	# Signature behavior: Quickstep gives 1.25x speed and 15% evasion.
	var statuses := {}
	StatusEffects.apply(statuses, "haste", 0.0, float(quickstep["buff_time"]), {"value": float(quickstep["haste"])})
	StatusEffects.apply(statuses, "evasion", 0.0, float(quickstep["buff_time"]), {"value": float(quickstep["evasion"])})
	if not is_equal_approx(StatusEffects.speed_factor(statuses, 1.0), 1.25):
		failures.append("Quickstep speed is not 1.25x")
	if not is_equal_approx(StatusEffects.value(statuses, "evasion", "value"), 0.15):
		failures.append("Quickstep evasion is not 15%")

	# Signature behavior: Venom Strike's poison ticks 25 physical per second
	# for 6 s through the pipeline (guardian would mitigate, plain here).
	StatusEffects.apply(statuses, "dot", 0.0, float(venom["dot_time"]),
		{"dps": float(venom["dot"]), "dtype": str(venom["dot_type"]), "interval": 1.0, "by": 7, "by_name": "Vex"})
	var ticks := 0
	var now := 0.1
	while now <= 6.2:
		var events := StatusEffects.tick(statuses, now)
		ticks += (events["dot"] as Array).size()
		now += 0.1
	if ticks != 6:
		failures.append("Venom poison did not tick 6 times (got %d)" % ticks)

	return {"pass": failures.is_empty(), "failures": failures}
