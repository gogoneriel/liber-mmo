extends RefCounted
## Unit tests for AuctionRules (5% listing fee, bids, buyout, expiry, mailbox).


static func _wallet(gold: int, spares: Array = [], pots: Dictionary = {}) -> Dictionary:
	return {
		"gold": gold,
		"eth_shards": 10,
		"safeguards": 1,
		"potions": pots.duplicate(true),
		"eth_spares": spares.duplicate(true),
	}


static func run() -> Dictionary:
	var failures: Array = []
	var st := AuctionRules.create_state()

	# 5% listing fee check
	if AuctionRules.listing_fee(100, 200) != 10:
		failures.append("listing fee on 200 buyout should be 10")
	if AuctionRules.listing_fee(5, 0) != 1:
		failures.append("minimum listing fee should be 1")

	var seller := _wallet(100, [EthRelicRules.new_relic(8, "ice")], {"hp30": 10})
	var bidder_a := _wallet(300)
	var bidder_b := _wallet(400)

	# 1. Create listing for +8 ice relic (start 100, buyout 200 -> fee 10)
	var list_res := AuctionRules.create_listing(
		st, "s1", "Seller", "paladin", seller,
		{"kind": "relic", "spare_index": 0}, 100, 200, 60, 10.0
	)
	if not bool(list_res["ok"]) or int(seller["gold"]) != 90 or seller["eth_spares"].size() != 0:
		failures.append("create_listing should deduct 5% fee and escrow relic")
	var lid := int((list_res["listing"] as Dictionary)["id"])

	# 2. Bidder A bids 100
	var bid_a := AuctionRules.place_bid(st, lid, "b1", "BidA", bidder_a, 100, 12.0)
	if not bool(bid_a["ok"]) or int(bidder_a["gold"]) != 200:
		failures.append("bid A should escrow 100 gold")

	# 3. Bidder B outbids with 120 -> Bidder A gets 100 refund in mailbox
	var bid_b := AuctionRules.place_bid(st, lid, "b2", "BidB", bidder_b, 120, 15.0)
	if not bool(bid_b["ok"]) or int(bidder_b["gold"]) != 280:
		failures.append("bid B should escrow 120 gold")
	var claim_a := AuctionRules.claim_mailbox(st, "b1", bidder_a)
	if not bool(claim_a["ok"]) or int(bidder_a["gold"]) != 300:
		failures.append("outbid refund claim failed for bidder A")

	# 4. Expire auction at t=75 -> Bidder B wins relic, Seller gets 120 gold in mailbox
	var touched := AuctionRules.settle_expired(st, 75.0)
	if touched.size() != 2:
		failures.append("expiry should touch seller and winner")
	var claim_b := AuctionRules.claim_mailbox(st, "b2", bidder_b)
	if not bool(claim_b["ok"]) or bidder_b["eth_spares"].size() != 1 or int(bidder_b["eth_spares"][0]["refine"]) != 8:
		failures.append("winner mailbox claim should deliver +8 ice relic")
	var claim_s := AuctionRules.claim_mailbox(st, "s1", seller)
	if not bool(claim_s["ok"]) or int(seller["gold"]) != 210:
		failures.append("seller mailbox claim should deliver 120 gold (90 + 120 = 210)")

	# 5. Instant buyout test on potion bundle
	var list_p := AuctionRules.create_listing(
		st, "s1", "Seller", "paladin", seller,
		{"kind": "potion", "sku": "hp30", "qty": 5}, 40, 80, 300, 80.0
	)
	var lid2 := int((list_p["listing"] as Dictionary)["id"])
	var buy_res := AuctionRules.buyout_listing(st, lid2, "b1", "BidA", bidder_a, 82.0)
	if not bool(buy_res["ok"]) or int(bidder_a["gold"]) != 220:
		failures.append("instant buyout should deduct buyout price")
	AuctionRules.claim_mailbox(st, "b1", bidder_a)
	if int(bidder_a["potions"].get("hp30", 0)) != 5:
		failures.append("buyout claim should deliver 5 hp30 potions")

	return {"pass": failures.is_empty(), "failures": failures}
