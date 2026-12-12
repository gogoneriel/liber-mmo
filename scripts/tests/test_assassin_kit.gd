extends RefCounted
## Assassin kit locked to the 2026-12-05 addendum: Shadow Blink, Vanish,
## Blinding Powder, Killer Instinct, Adrenaline, Shadow Clones.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("assassin")
	if kit.size() != 6:
		failures.append("assassin kit is not six skills")

	var blink: Dictionary = kit[0]
	if str(blink.get("key")) != "shadow_blink" or int(blink.get("mp")) != 18 or not is_equal_approx(float(blink.get("cooldown")), 20.0) \
			or not is_equal_approx(float(blink.get("range")), 12.0) or not is_equal_approx(float(blink.get("stun")), 3.0) \
			or not is_equal_approx(float(blink.get("teleport_behind")), 1.2) or not (blink.get("damage") == Vector2i(15, 15)):
		failures.append("Shadow Blink does not match the brief")

	var vanish: Dictionary = kit[1]
	if str(vanish.get("key")) != "vanish" or int(vanish.get("mp")) != 22 or not is_equal_approx(float(vanish.get("cooldown")), 40.0) \
			or not is_equal_approx(float(vanish.get("stealth")), 20.0) or not bool(vanish.get("stealth_break_on_damage", false)):
		failures.append("Vanish does not match the brief")

	var powder: Dictionary = kit[2]
	if str(powder.get("key")) != "blinding_powder" or int(powder.get("mp")) != 20 or not is_equal_approx(float(powder.get("cooldown")), 50.0) \
			or not is_equal_approx(float(powder.get("blind")), 5.0) or not is_equal_approx(float(powder.get("radius")), 4.0) \
			or not is_equal_approx(float(powder.get("backstep")), 4.0):
		failures.append("Blinding Powder does not match the brief")

	var instinct: Dictionary = kit[3]
	if str(instinct.get("key")) != "killer_instinct" or int(instinct.get("mp")) != 25 or not is_equal_approx(float(instinct.get("cooldown")), 120.0) \
			or not is_equal_approx(float(instinct.get("crit_chance")), 0.40) or not is_equal_approx(float(instinct.get("buff_time")), 120.0):
		failures.append("Killer Instinct does not match the brief")

	var adrenaline: Dictionary = kit[4]
	if str(adrenaline.get("key")) != "adrenaline" or int(adrenaline.get("mp")) != 18 or not is_equal_approx(float(adrenaline.get("cooldown")), 90.0) \
			or not is_equal_approx(float(adrenaline.get("haste")), 0.40) or not is_equal_approx(float(adrenaline.get("buff_time")), 30.0):
		failures.append("Adrenaline does not match the brief")

	var clones: Dictionary = kit[5]
	if str(clones.get("key")) != "shadow_clones" or int(clones.get("mp")) != 40 or not is_equal_approx(float(clones.get("cooldown")), 180.0) \
			or int(clones.get("clones")) != 2 or not is_equal_approx(float(clones.get("clone_time")), 30.0) \
			or not is_equal_approx(float(clones.get("clone_ratio")), 0.50):
		failures.append("Shadow Clones does not match the brief")
	if SkillData.get_class_slot("assassin", 6)["key"] != "shadow_clones":
		failures.append("Shadow Clones is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 1, "shadow_blink=range").get("range")), 16.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("assassin", 1, "shadow_blink=duration").get("stun")), 5.0):
		failures.append("Shadow Blink evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 2, "vanish=speed").get("haste")), 0.30) \
			or not is_equal_approx(float(SkillData.get_class_slot("assassin", 2, "vanish=duration").get("stealth")), 30.0):
		failures.append("Vanish evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 3, "blinding_powder=area").get("radius")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("assassin", 3, "blinding_powder=duration").get("blind")), 8.0):
		failures.append("Blinding Powder evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 4, "killer_instinct=crit").get("crit_chance")), 0.60) \
			or not is_equal_approx(float(SkillData.get_class_slot("assassin", 4, "killer_instinct=duration").get("buff_time")), 180.0):
		failures.append("Killer Instinct evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 5, "adrenaline=speed").get("haste")), 0.60) \
			or not is_equal_approx(float(SkillData.get_class_slot("assassin", 5, "adrenaline=duration").get("buff_time")), 45.0):
		failures.append("Adrenaline evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("assassin", 6, "shadow_clones=duration").get("clone_time")), 45.0) \
			or int(SkillData.get_class_slot("assassin", 6, "shadow_clones=count").get("clones")) != 3:
		failures.append("Shadow Clones evolutions did not apply")

	# Two living echoes add 50% each. One enemy hit kills one echo.
	var statuses := {}
	statuses["echo0"] = {"until": 30.0, "at": 0.0, "ratio": 0.50, "ox": 1.2, "oz": 0.4}
	statuses["echo1"] = {"until": 30.0, "at": 0.0, "ratio": 0.50, "ox": -1.2, "oz": 0.4}
	if StatusEffects.echo_count(statuses, 1.0) != 2 or StatusEffects.echo_damage(20, statuses, 1.0) != 20:
		failures.append("two echoes did not add 50% each of a 20 hit")
	if not StatusEffects.kill_echo(statuses, 1.0) or StatusEffects.echo_count(statuses, 1.0) != 1:
		failures.append("one hit did not kill one echo")
	if StatusEffects.echo_damage(20, statuses, 1.0) != 10:
		failures.append("the surviving echo did not add 50%")
	var blinded := {"blind": {"until": 5.0, "at": 0.0}}
	var rng := RandomNumberGenerator.new()
	var target := {"id": 2, "hp": 95, "mp": 70.0, "max_hp": 95, "max_mp": 70, "alive": true, "statuses": {}, "invuln_until": -1.0}
	var missed: Dictionary = SkillEngine.damage(rng, blinded, 1, target, 25, "physical", 1.0, true)
	if int(missed.get("dealt", 0)) != 0 or int(target["hp"]) != 95:
		failures.append("a blinded direct hit dealt damage")

	return {"pass": failures.is_empty(), "failures": failures}
