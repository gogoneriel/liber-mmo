extends RefCounted
## Archer kit locked to docs/design/milestone-3.md: Dispel Shot, Explosive
## Arrow, Weakening Shot, Leg Shot, Camouflage. Every damaging skill flies
## as an arrow at 30 m/s.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("archer")

	if kit.size() != 5:
		failures.append("archer kit is not five skills")

	var dispel: Dictionary = kit[0]
	if str(dispel.get("key")) != "dispel_shot" or int(dispel.get("mp")) != 15 or not is_equal_approx(float(dispel.get("cooldown")), 12.0) \
			or str(dispel.get("delivery")) != "projectile" or str(dispel.get("projectile")) != "arrow" \
			or not is_equal_approx(float(dispel.get("range")), 20.0) or int(dispel.get("dispel")) != 1:
		failures.append("Dispel Shot does not match the brief")
	if dispel.has("damage"):
		failures.append("Dispel Shot deals damage")

	var explosive: Dictionary = kit[1]
	if str(explosive.get("key")) != "explosive_arrow" or int(explosive.get("mp")) != 30 or not is_equal_approx(float(explosive.get("cooldown")), 6.0) \
			or not (explosive.get("damage") == Vector2i(35, 50)) or not (explosive.get("blast_damage") == Vector2i(70, 100)) \
			or not is_equal_approx(float(explosive.get("blast_radius")), 3.0) or not is_equal_approx(float(explosive.get("blast_delay")), 3.0) \
			or not is_equal_approx(float(explosive.get("range")), 18.0) or str(explosive.get("projectile")) != "arrow":
		failures.append("Explosive Arrow does not match the brief")

	var weakening: Dictionary = kit[2]
	if str(weakening.get("key")) != "weakening_shot" or int(weakening.get("mp")) != 25 or not is_equal_approx(float(weakening.get("cooldown")), 8.0) \
			or not (weakening.get("damage") == Vector2i(45, 65)) or not is_equal_approx(float(weakening.get("vulnerability")), 0.2) \
			or not is_equal_approx(float(weakening.get("vulnerability_time")), 15.0) or not is_equal_approx(float(weakening.get("range")), 20.0):
		failures.append("Weakening Shot does not match the brief")

	var leg_shot: Dictionary = kit[3]
	if str(leg_shot.get("key")) != "leg_shot" or int(leg_shot.get("mp")) != 22 or not is_equal_approx(float(leg_shot.get("cooldown")), 10.0) \
			or not (leg_shot.get("damage") == Vector2i(40, 60)) or not is_equal_approx(float(leg_shot.get("slow")), 0.4) \
			or not is_equal_approx(float(leg_shot.get("slow_time")), 6.0) or not is_equal_approx(float(leg_shot.get("range")), 18.0):
		failures.append("Leg Shot does not match the brief")

	var camouflage: Dictionary = kit[4]
	if str(camouflage.get("key")) != "camouflage" or int(camouflage.get("mp")) != 35 or not is_equal_approx(float(camouflage.get("cooldown")), 40.0) \
			or not is_equal_approx(float(camouflage.get("stealth")), 20.0) or bool(camouflage.get("stealth_break_on_damage")):
		failures.append("Camouflage does not match the brief")

	# Every arrow flies at 30 m/s (the engine maps "arrow" to 30, "bolt" to 20).
	for index in range(4):
		if str(kit[index].get("projectile")) == "arrow":
			continue
		failures.append("archer skill %d does not fly an arrow" % index)

	# Signature behavior: Dispel Shot removes the most recent beneficial
	# status; Camouflage survives damage while Hide would not.
	var statuses := {}
	StatusEffects.apply(statuses, "bless", 0.0, 300.0)
	StatusEffects.apply(statuses, "haste", 1.0, 10.0, {"value": 0.25})
	StatusEffects.apply(statuses, "stealth", 2.0, float(camouflage["stealth"]), {"break_on_damage": false})
	if StatusEffects.dispel(statuses, 2.5) != "haste" or statuses.has("haste"):
		failures.append("Dispel Shot did not remove the most recent buff")
	var rng := RandomNumberGenerator.new()
	var target := {"id": 1, "hp": 90, "mp": 0.0, "max_hp": 90, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {}}
	var result: Dictionary = SkillEngine.damage(rng, {}, 9, target, 10, "physical", 3.0, true)
	if bool(result["broke_stealth"]):
		failures.append("Camouflage broke on damage")
	if not statuses.has("stealth"):
		failures.append("Camouflage vanished without damage")

	return {"pass": failures.is_empty(), "failures": failures}
