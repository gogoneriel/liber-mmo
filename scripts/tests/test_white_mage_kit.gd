extends RefCounted
## White Mage kit locked to the 2026-12-12 numbers: White Rain, Cure,
## Bastion, Zeal, Cleanse, Sanctuary.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var kit := SkillData.get_kit("white_mage")
	if kit.size() != 6:
		failures.append("white_mage kit is not six skills")

	var rain: Dictionary = kit[0]
	if str(rain.get("key")) != "white_rain" or int(rain.get("mp")) != 18 or not is_equal_approx(float(rain.get("cooldown")), 12.0) \
			or not is_equal_approx(float(rain.get("range")), 16.0) or not is_equal_approx(float(rain.get("radius")), 4.0) \
			or not (rain.get("damage") == Vector2i(32, 32)) or str(rain.get("damage_type")) != "magic":
		failures.append("White Rain does not match the brief")

	var cure: Dictionary = kit[1]
	if str(cure.get("key")) != "cure" or int(cure.get("mp")) != 24 or not is_equal_approx(float(cure.get("cooldown")), 10.0) \
			or not (cure.get("heal") == Vector2i(40, 40)) or not is_equal_approx(float(cure.get("range")), 14.0) \
			or str(cure.get("target")) != "ally":
		failures.append("Cure does not match the brief")

	var bastion: Dictionary = kit[2]
	if str(bastion.get("key")) != "bastion" or int(bastion.get("mp")) != 35 or not is_equal_approx(float(bastion.get("cooldown")), 120.0) \
			or not is_equal_approx(float(bastion.get("absorb")), 50.0) or not is_equal_approx(float(bastion.get("absorb_time")), 60.0) \
			or not is_equal_approx(float(bastion.get("range")), 14.0):
		failures.append("Bastion does not match the brief")

	var zeal: Dictionary = kit[3]
	if str(zeal.get("key")) != "zeal" or int(zeal.get("mp")) != 30 or not is_equal_approx(float(zeal.get("cooldown")), 60.0) \
			or not is_equal_approx(float(zeal.get("haste")), 0.20) or not is_equal_approx(float(zeal.get("damage_bonus")), 0.15) \
			or not is_equal_approx(float(zeal.get("buff_time")), 300.0):
		failures.append("Zeal does not match the brief")

	var cleanse: Dictionary = kit[4]
	if str(cleanse.get("key")) != "cleanse" or int(cleanse.get("mp")) != 16 or not is_equal_approx(float(cleanse.get("cooldown")), 15.0) \
			or int(cleanse.get("cleanse")) != 1 or not is_equal_approx(float(cleanse.get("range")), 14.0):
		failures.append("Cleanse does not match the brief")

	var sanctuary: Dictionary = kit[5]
	if str(sanctuary.get("key")) != "sanctuary" or int(sanctuary.get("mp")) != 45 or not is_equal_approx(float(sanctuary.get("cooldown")), 120.0) \
			or int(sanctuary.get("sanctuary_hp")) != 8 or int(sanctuary.get("sanctuary_mp")) != 6 \
			or not is_equal_approx(float(sanctuary.get("sanctuary_time")), 5.0) or not is_equal_approx(float(sanctuary.get("radius")), 5.0):
		failures.append("Sanctuary does not match the brief")
	if SkillData.get_class_slot("white_mage", 6)["key"] != "sanctuary":
		failures.append("Sanctuary is not slot 7")

	if not is_equal_approx(float(SkillData.get_class_slot("white_mage", 1, "white_rain=area").get("radius")), 6.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("white_mage", 1, "white_rain=stun").get("stun")), 2.0):
		failures.append("White Rain evolutions did not apply")
	if not (SkillData.get_class_slot("white_mage", 2, "cure=heal").get("heal") == Vector2i(65, 65)) \
			or not is_equal_approx(float(SkillData.get_class_slot("white_mage", 2, "cure=area").get("heal_radius")), 5.0):
		failures.append("Cure evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("white_mage", 3, "bastion=absorb").get("absorb")), 90.0) \
			or not is_equal_approx(float(SkillData.get_class_slot("white_mage", 3, "bastion=area").get("absorb_radius")), 4.0):
		failures.append("Bastion evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("white_mage", 4, "zeal=speed").get("haste")), 0.35) \
			or not is_equal_approx(float(SkillData.get_class_slot("white_mage", 4, "zeal=damage").get("damage_bonus")), 0.30) \
			or not is_equal_approx(float(SkillData.get_class_slot("white_mage", 4, "zeal=speed").get("damage_bonus")), 0.15):
		failures.append("Zeal evolutions did not apply")
	if int(SkillData.get_class_slot("white_mage", 5, "cleanse=heal").get("cleanse_heal")) != 25 \
			or int(SkillData.get_class_slot("white_mage", 5, "cleanse=all").get("cleanse")) != 99:
		failures.append("Cleanse evolutions did not apply")
	if not is_equal_approx(float(SkillData.get_class_slot("white_mage", 6, "sanctuary=area").get("radius")), 8.0) \
			or int(SkillData.get_class_slot("white_mage", 6, "sanctuary=ratio").get("sanctuary_hp")) != 14 \
			or int(SkillData.get_class_slot("white_mage", 6, "sanctuary=ratio").get("sanctuary_mp")) != 10:
		failures.append("Sanctuary evolutions did not apply")

	# One cleanse takes the stun and leaves the slow. Removing every
	# debuff takes both.
	var one := {}
	StatusEffects.apply(one, "slow", 0.0, 4.0, {"value": 0.3})
	StatusEffects.apply(one, "stun", 1.0, 3.0)
	if StatusEffects.cleanse(one, 1.5, false) != 1 or one.has("stun") or not one.has("slow"):
		failures.append("Cleanse did not remove the stun and leave the slow")
	var many := {}
	StatusEffects.apply(many, "stun", 0.0, 3.0)
	StatusEffects.apply(many, "slow", 0.0, 4.0, {"value": 0.3})
	if StatusEffects.cleanse(many, 1.0, true) != 2 or many.has("stun") or many.has("slow"):
		failures.append("Cleanse did not remove every debuff")

	return {"pass": failures.is_empty(), "failures": failures}
