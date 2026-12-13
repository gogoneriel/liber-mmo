extends RefCounted
## GoldSinkRules: 80% destroyed, 20% to the castle box, and the weighted payout.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if GoldSinkRules.BURN_PERCENT + GoldSinkRules.BOX_PERCENT != 100:
		failures.append("burn and box do not add up to 100%")
	for spend in [0, 1, 2, 3, 5, 6, 15, 20, 26, 60, 100, 999]:
		var s := GoldSinkRules.split(spend)
		if int(s["burned"]) + int(s["box"]) != spend or int(s["burned"]) < 0 or int(s["box"]) < 0:
			failures.append("a spend of %d is not split without loss" % spend)
	if int(GoldSinkRules.split(100)["box"]) != 20 or int(GoldSinkRules.split(100)["burned"]) != 80:
		failures.append("100 gold is not 80 burned and 20 to the box")
	if int(GoldSinkRules.split(20)["box"]) != 4 or int(GoldSinkRules.split(60)["box"]) != 12:
		failures.append("the forge and SLETH prices do not pay 20% into the box")
	if GoldSinkRules.box_share(-5) != 0 or GoldSinkRules.box_share(0) != 0:
		failures.append("a non-spend paid the box")

	if GoldSinkRules.weight(0, 0) != 1 or GoldSinkRules.weight(3, 1) != 3 or GoldSinkRules.weight(0, 5) != 1:
		failures.append("weight is not max(1, 1 + kills - deaths)")

	var res := GoldSinkRules.payout(100, [
		{"id": 11, "kills": 0, "deaths": 0},
		{"id": 12, "kills": 3, "deaths": 0},
		{"id": 13, "kills": 0, "deaths": 4},
	])
	# Weights 1, 4, 1 of 6: 16, 66, 16 and 2 left over go to the heaviest first.
	if int(res[12]) != 67 or int(res[11]) != 17 or int(res[13]) != 16:
		failures.append("weighted payout is wrong: %s" % str(res))
	var sum := 0
	for k in res:
		sum += int(res[k])
	if sum != 100:
		failures.append("the payout of 100 paid %d" % sum)
	if GoldSinkRules.payout(0, [{"id": 1}]).size() != 0 or GoldSinkRules.payout(50, []).size() != 0:
		failures.append("an empty box or no citizens paid something")
	var solo := GoldSinkRules.payout(7, [{"id": 5, "kills": 0, "deaths": 9}])
	if int(solo[5]) != 7:
		failures.append("a lone citizen did not get the whole box")
	var even := GoldSinkRules.payout(10, [{"id": 1}, {"id": 2}, {"id": 3}])
	if int(even[1]) + int(even[2]) + int(even[3]) != 10 or int(even[1]) != 4:
		failures.append("an even split of 10 over 3 is wrong: %s" % str(even))

	return {"pass": failures.is_empty(), "failures": failures}
