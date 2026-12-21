extends RefCounted
## Unit tests for TravelRules: the 5-ETH map fast-travel cost, the error
## codes, and the never-negative wallet charge.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Cost constant & allowed trip
	if TravelRules.FAST_TRAVEL_COST != 5:
		failures.append("FAST_TRAVEL_COST must be 5, got %d" % TravelRules.FAST_TRAVEL_COST)
	if not TravelRules.travel_error(10, "castle", "hunt_meadow").is_empty():
		failures.append("10 shards from castle to hunt_meadow must be allowed")
	if not TravelRules.travel_error(5, "hunt_ruins", "castle").is_empty():
		failures.append("exactly 5 shards must be allowed")

	# 2. Insufficient shards
	var err := str(TravelRules.travel_error(4, "castle", "hunt_meadow"))
	if err != "travel_shards":
		failures.append("4 shards must be travel_shards, got %s" % err)

	# 3. Same zone is never a trip
	err = str(TravelRules.travel_error(50, "hunt_meadow", "hunt_meadow"))
	if err != "travel_same_zone":
		failures.append("same zone must be travel_same_zone, got %s" % err)
	err = str(TravelRules.travel_error(50, "war", ZoneRules.ZONE_WAR))
	if err != "travel_same_zone":
		failures.append("normalized same zone must be travel_same_zone, got %s" % err)

	# 4. The Tower opens only through the plaza NPC
	err = str(TravelRules.travel_error(50, "castle", ZoneRules.ZONE_TOWER))
	if err != "travel_npc_only":
		failures.append("tower travel must be travel_npc_only, got %s" % err)

	# 5. Charge never goes negative
	if TravelRules.charged_shards(10) != 5:
		failures.append("10 shards must charge to 5, got %d" % TravelRules.charged_shards(10))
	if TravelRules.charged_shards(5) != 0:
		failures.append("5 shards must charge to 0, got %d" % TravelRules.charged_shards(5))
	if TravelRules.charged_shards(2) != 0:
		failures.append("2 shards must clamp to 0, got %d" % TravelRules.charged_shards(2))

	return {"pass": failures.is_empty(), "failures": failures}
