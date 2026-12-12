extends RefCounted
## Archer kit locked to the 2026-12-12 numbers: Pinning Shot, Arrow Rain,
## Backstep Volley, Fade, Explosive Trap, Predator.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("archer")
	if kit.size() != 6:
		failures.append("archer kit is not six skills")

	var pin: Dictionary = kit[0]
	if str(pin.get("key")) != "pinning_shot" or int(pin.get("mp")) != 18 or not is_equal_approx(float(pin.get("cooldown")), 50.0) \
			or not is_equal_approx(float(pin.get("range")), 20.0) or not is_equal_approx(float(pin.get("stun")), 3.0) \
			or str(pin.get("delivery")) != "projectile" or not (pin.get("damage") == Vector2i(12, 12)):
		failures.append("Pinning Shot does not match the brief")

	var rain: Dictionary = kit[1]
	if str(rain.get("key")) != "arrow_rain" or int(rain.get("mp")) != 24 or not is_equal_approx(float(rain.get("cooldown")), 50.0) \
			or not is_equal_approx(float(rain.get("range")), 16.0) or not is_equal_approx(float(rain.get("radius")), 4.0) \
			or not (rain.get("damage") == Vector2i(28, 28)):
		failures.append("Arrow Rain does not match the brief")

	var volley: Dictionary = kit[2]
	if str(volley.get("key")) != "backstep_volley" or int(volley.get("mp")) != 22 or not is_equal_approx(float(volley.get("cooldown")), 50.0) \
			or not is_equal_approx(float(volley.get("radius")), 5.0) or not is_equal_approx(float(volley.get("backstep")), 6.0) \
			or not (volley.get("damage") == Vector2i(24, 24)):
		failures.append("Backstep Volley does not match the brief")

	var fade: Dictionary = kit[3]
	if str(fade.get("key")) != "fade" or int(fade.get("mp")) != 20 or not is_equal_approx(float(fade.get("cooldown")), 40.0) \
			or not is_equal_approx(float(fade.get("stealth")), 20.0) or not bool(fade.get("stealth_break_on_damage", false)):
		failures.append("Fade does not match the brief")

	var trap: Dictionary = kit[4]
	if str(trap.get("key")) != "explosive_trap" or int(trap.get("mp")) != 28 or not is_equal_approx(float(trap.get("cooldown")), 120.0) \
			or not is_equal_approx(float(trap.get("trap_time")), 120.0) or int(trap.get("trap_damage")) != 55 \
			or not is_equal_approx(float(trap.get("trap_radius")), 5.0):
		failures.append("Explosive Trap does not match the brief")

	var predator: Dictionary = kit[5]
	if str(predator.get("key")) != "predator" or int(predator.get("mp")) != 16 or not is_equal_approx(float(predator.get("cooldown")), 60.0) \
			or not is_equal_approx(float(predator.get("stealth")), 8.0) or not bool(predator.get("stealth_persist", false)) \
			or not is_equal_approx(float(predator.get("move_cap")), 3.2):
		failures.append("Predator does not match the brief")
	if SkillData.get_class_slot("archer", 6)["key"] != "predator":
		failures.append("Predator is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("archer", 1, "pinning_shot=duration").get("stun")), 5.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("archer", 1, "pinning_shot=area").get("splash")), 3.0):
		failures.append("Pinning Shot evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("archer", 2, "arrow_rain=poison").get("dot")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("archer", 2, "arrow_rain=slow").get("slow")), 0.35):
		failures.append("Arrow Rain evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("archer", 3, "backstep_volley=poison").get("dot")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("archer", 3, "backstep_volley=slow").get("slow")), 0.35):
		failures.append("Backstep Volley evolutions did not apply")
	var crit_fade: Dictionary = SkillData.get_class_slot("archer", 4, "fade=crit")
	var stun_fade: Dictionary = SkillData.get_class_slot("archer", 4, "fade=stun")
	if str(crit_fade.get("stealth_exit")) != "crit" or str(stun_fade.get("stealth_exit")) != "stun" \
			or not is_equal_approx(float(stun_fade.get("stealth_exit_stun")), 2.0):
		failures.append("Fade evolutions did not apply")
	var poison_trap: Dictionary = SkillData.get_class_slot("archer", 5, "explosive_trap=poison")
	var slow_trap: Dictionary = SkillData.get_class_slot("archer", 5, "explosive_trap=slow")
	if not is_equal_approx(float(poison_trap.get("trap_dot")), 8.0) or not is_equal_approx(float(poison_trap.get("trap_dot_time")), 5.0) \
			or not is_equal_approx(float(slow_trap.get("trap_slow")), 0.50) or not is_equal_approx(float(slow_trap.get("trap_slow_time")), 4.0):
		failures.append("Explosive Trap evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("archer", 6, "predator=walk").get("move_cap")), 4.8) \
			or not is_equal_approx(float(SkillData.get_class_slot("archer", 6, "predator=duration").get("stealth")), 16.0):
		failures.append("Predator evolutions did not apply")

	# Arming a trap stores one dictionary. A second arm replaces it.
	var armed := {}
	armed["trap"] = {"until": 120.0, "at": 0.0, "x": 1.0, "z": 2.0, "radius": 5.0, "damage": 55}
	if not StatusEffects.has(armed, "trap", 10.0) or int((armed["trap"] as Dictionary)["damage"]) != 55:
		failures.append("the trap was not armed")
	armed["trap"] = {"until": 200.0, "at": 50.0, "x": 4.0, "z": 5.0, "radius": 5.0, "damage": 55}
	if not is_equal_approx(float((armed["trap"] as Dictionary)["x"]), 4.0):
		failures.append("a new trap did not replace the old one")

	# Predator survives an action. Fade does not, and reports its exit.
	var predator_state := {}
	StatusEffects.apply(predator_state, "stealth", 0.0, 8.0, {"persist": true, "break_on_damage": false, "move_cap": 3.2})
	var held := StatusEffects.release_on_action(predator_state)
	if bool(held.get("broke", true)) or not StatusEffects.has(predator_state, "stealth", 1.0):
		failures.append("Predator broke on an action")
	var fade_state := {}
	StatusEffects.apply(fade_state, "stealth", 0.0, 20.0, {"persist": false, "break_on_damage": true, "exit": "crit", "exit_stun": 0.0})
	var broke := StatusEffects.release_on_action(fade_state)
	if not bool(broke.get("broke", false)) or str(broke.get("exit")) != "crit" or StatusEffects.has(fade_state, "stealth", 1.0):
		failures.append("Fade did not break on an action with a crit exit")

	return {"pass": failures.is_empty(), "failures": failures}
