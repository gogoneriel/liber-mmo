extends RefCounted
## The Golpe cycle is cosmetic and fixed: 0, 1, 2, then 0. Mages stay on 0.


static func run() -> Dictionary:
	var failures: Array[String] = []
	for code in ["paladin", "warrior", "assassin", "archer"]:
		var seen: Array[int] = []
		for swings_before in 4:
			seen.append(AttackVariants.variant_for_swing(code, swings_before))
		if seen != [0, 1, 2, 0]:
			failures.append("%s cycle %s" % [code, str(seen)])
	for code in ["white_mage", "black_mage"]:
		for swings_before in 4:
			var index := AttackVariants.variant_for_swing(code, swings_before)
			if index != 0:
				failures.append("%s swung %d" % [code, index])
	if not AttackVariants.lunges("warrior") or AttackVariants.lunges("archer"):
		failures.append("lunge classes")
	var flags := AttackVariants.hit_flags([
		{"dealt": 12, "crit": false, "killed": false},
		{"dealt": 40, "crit": true, "killed": true},
		{"dealt": 0, "crit": false, "killed": false},
	])
	if flags["bleeds"] != [true, true, false]:
		failures.append("bleeds %s" % str(flags["bleeds"]))
	if flags["crits"] != [false, true, false]:
		failures.append("crits %s" % str(flags["crits"]))
	if flags["killeds"] != [false, true, false]:
		failures.append("killeds %s" % str(flags["killeds"]))
	return {"pass": failures.is_empty(), "failures": failures}
