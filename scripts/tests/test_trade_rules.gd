extends RefCounted
## Unit tests for TradeRules (2-step atomic player-to-player wallet swap).


static func _wallet(gold: int, shards: int, safeguards: int, pots: Dictionary, spares: Array) -> Dictionary:
	return {
		"gold": gold,
		"eth_shards": shards,
		"safeguards": safeguards,
		"potions": pots.duplicate(true),
		"eth_spares": spares.duplicate(true),
	}


static func run() -> Dictionary:
	var failures: Array = []

	var wa := _wallet(200, 10, 2, {"hp20": 5}, [EthRelicRules.new_relic(7, "fire")])
	var wb := _wallet(50, 3, 0, {"mp20": 4}, [EthRelicRules.new_relic(3, "")])

	var oa := TradeRules.sanitize_offer({
		"gold": 80,
		"eth_shards": 4,
		"safeguards": 1,
		"potions": {"hp20": 3},
		"spare_indices": [0],
	}, wa)
	var ob := TradeRules.sanitize_offer({
		"gold": 25,
		"potions": {"mp20": 2},
		"spare_indices": [0],
	}, wb)

	var res := TradeRules.execute_swap(wa, oa, wb, ob)
	if not bool(res["ok"]):
		failures.append("valid swap failed: %s" % str(res.get("reason", "")))
	if int(wa["gold"]) != 145 or int(wb["gold"]) != 105:
		failures.append("gold swap wrong: A=%d B=%d" % [int(wa["gold"]), int(wb["gold"])])
	if int(wa["eth_shards"]) != 6 or int(wb["eth_shards"]) != 7:
		failures.append("shards swap wrong")
	if int(wa["safeguards"]) != 1 or int(wb["safeguards"]) != 1:
		failures.append("safeguards swap wrong")
	if int(wa["potions"].get("hp20", 0)) != 2 or int(wa["potions"].get("mp20", 0)) != 2:
		failures.append("A potions swap wrong")
	if int(wb["potions"].get("hp20", 0)) != 3 or int(wb["potions"].get("mp20", 0)) != 2:
		failures.append("B potions swap wrong")
	if wa["eth_spares"].size() != 1 or int(wa["eth_spares"][0]["refine"]) != 3:
		failures.append("A did not receive B's +3 relic")
	if wb["eth_spares"].size() != 1 or int(wb["eth_spares"][0]["refine"]) != 7 or str(wb["eth_spares"][0]["element"]) != "fire":
		failures.append("B did not receive A's +7 fire relic")

	# Capacity check: refuse swap that overflows MAX_SPARES without mutating wallets.
	var full_spares: Array = []
	for i in EthRelicRules.MAX_SPARES:
		full_spares.append(EthRelicRules.new_relic(0, ""))
	var w_full := _wallet(100, 0, 0, {}, full_spares)
	var w_give := _wallet(100, 0, 0, {}, [EthRelicRules.new_relic(5, "")])
	var fail_res := TradeRules.execute_swap(w_give, {"gold": 0, "eth_shards": 0, "safeguards": 0, "potions": {}, "spare_indices": [0]}, w_full, TradeRules.empty_offer())
	if bool(fail_res["ok"]) or str(fail_res["reason"]) != "relic_bag_full":
		failures.append("overflow swap should fail with relic_bag_full")
	if w_give["eth_spares"].size() != 1:
		failures.append("failed swap must not mutate giver wallet")

	if not TradeRules.pvp_cross_nation_allowed(true, false, false):
		failures.append("same nation must trade outside the Safe Zone")
	if TradeRules.pvp_cross_nation_allowed(false, false, false):
		failures.append("different nations must not trade outside the Safe Zone")
	if TradeRules.pvp_cross_nation_allowed(false, true, false) or TradeRules.pvp_cross_nation_allowed(false, false, true):
		failures.append("different nations need both players in the Safe Zone")
	if not TradeRules.pvp_cross_nation_allowed(false, true, true):
		failures.append("different nations may trade when both are in the Safe Zone")

	return {"pass": failures.is_empty(), "failures": failures}
