extends RefCounted
## Paladin kit locked to docs/design/milestone-3.md: Shield Bash, Remedy,
## Nemesis, Provoke, Guardian.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("paladin")

	if kit.size() != 5:
		failures.append("paladin kit is not five skills")

	var bash: Dictionary = kit[0]
	if str(bash.get("key")) != "shield_bash" or int(bash.get("mp")) != 25 or not is_equal_approx(float(bash.get("cooldown")), 12.0) \
			or int(bash.get("stun")) != 3 or not (bash.get("damage") == Vector2i(40, 60)) \
			or str(bash.get("target")) != "enemy" or not is_equal_approx(float(bash.get("range")), 3.0):
		failures.append("Shield Bash does not match the brief")
	if SkillData.get_class_slot("paladin", 1)["key"] != "shield_bash":
		failures.append("Shield Bash is not slot 2")

	var remedy: Dictionary = kit[1]
	if str(remedy.get("key")) != "remedy" or int(remedy.get("mp")) != 35 or not is_equal_approx(float(remedy.get("cooldown")), 8.0) \
			or not (remedy.get("heal") == Vector2i(120, 180)) or str(remedy.get("target")) != "ally" \
			or not is_equal_approx(float(remedy.get("range")), 12.0):
		failures.append("Remedy does not match the brief")

	var nemesis: Dictionary = kit[2]
	if str(nemesis.get("key")) != "nemesis" or int(nemesis.get("mp")) != 28 or not is_equal_approx(float(nemesis.get("cooldown")), 6.0) \
			or not (nemesis.get("damage") == Vector2i(50, 70)) or not is_equal_approx(float(nemesis.get("slow")), 0.4) \
			or not is_equal_approx(float(nemesis.get("slow_time")), 6.0) or not is_equal_approx(float(nemesis.get("range")), 3.0):
		failures.append("Nemesis does not match the brief")
	if nemesis.has("undead") or str(nemesis.get("key")) == "":
		failures.append("Nemesis still carries the dropped undead bonus")

	var provoke: Dictionary = kit[3]
	if str(provoke.get("key")) != "provoke" or int(provoke.get("mp")) != 20 or not is_equal_approx(float(provoke.get("cooldown")), 12.0) \
			or not is_equal_approx(float(provoke.get("radius")), 5.0) or not is_equal_approx(float(provoke.get("provoke")), 4.0):
		failures.append("Provoke does not match the brief")

	var guardian: Dictionary = kit[4]
	if str(guardian.get("key")) != "guardian" or int(guardian.get("mp")) != 40 or not is_equal_approx(float(guardian.get("cooldown")), 30.0) \
			or not is_equal_approx(float(guardian.get("guardian")), 10.0) or str(guardian.get("target")) != "self":
		failures.append("Guardian does not match the brief")

	# Signature behavior: Guardian cuts damage by 30% through the pipeline.
	var statuses := {}
	StatusEffects.apply(statuses, "guardian", 0.0, float(guardian["guardian"]))
	var rng := RandomNumberGenerator.new()
	var target := {"id": 1, "hp": 100, "mp": 0.0, "max_hp": 100, "max_mp": 0, "alive": true, "invuln_until": -1.0, "statuses": statuses, "next_cast": {}}
	SkillEngine.damage(rng, {}, 9, target, 60, "physical", 1.0, true)
	if int(target["hp"]) != 58:
		failures.append("Guardian did not cut the hit to 42")

	# Signature behavior: Remedy heals inside its range, clamped at max.
	var roll := SkillEngine.roll_int(rng, remedy["heal"])
	if roll < 120 or roll > 180:
		failures.append("Remedy roll left the [120, 180] range")
	var wounded := {"id": 2, "hp": 10, "mp": 0.0, "max_hp": 100, "max_mp": 0, "alive": true}
	if SkillEngine.heal(wounded, roll) != 90:
		failures.append("Remedy did not clamp at max HP")

	return {"pass": failures.is_empty(), "failures": failures}
