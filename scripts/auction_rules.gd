class_name AuctionRules
extends RefCounted
## Pure deterministic rules for the Castle Main Square Timed Auction House
## (Leiloeiro NPC). Server-authoritative in-memory ledger over ENet:
##   - 5% upfront non-refundable Ouro listing fee
##   - Timed auctions (5m / 15m / 30m presets, or custom short test durations)
##   - Bidding with minimum 5% (min +1 Ouro) increment + immediate outbid refund
##   - Instant buyout + server-side Claim Mailbox for won items, sales & refunds

const LISTING_FEE_RATE := 0.05
const MIN_BID_INCREMENT_RATE := 0.05
const GOLD_CAP := 99999
const POTION_CAP := 999
const MAX_LISTINGS_PER_SELLER := 10
const MAX_TOTAL_LISTINGS := 120
const DURATIONS := [300, 900, 1800]
const MIN_DURATION_SEC := 5
const MAX_DURATION_SEC := 3600


static func listing_fee(start_bid: int, buyout: int) -> int:
	var base := maxi(1, buyout if buyout > 0 else start_bid)
	return maxi(1, int(ceil(float(base) * LISTING_FEE_RATE)))


static func min_next_bid(listing: Dictionary) -> int:
	var cur := int(listing.get("current_bid", 0))
	if cur <= 0:
		return maxi(1, int(listing.get("start_bid", 1)))
	var step := maxi(1, int(ceil(float(cur) * MIN_BID_INCREMENT_RATE)))
	return cur + step


static func create_state() -> Dictionary:
	return {
		"next_id": 1,
		"listings": {},
		"mailboxes": {},
	}


static func _mailbox_for(state: Dictionary, owner_key: String) -> Array:
	var boxes: Dictionary = state["mailboxes"]
	if not boxes.has(owner_key):
		boxes[owner_key] = []
	return boxes[owner_key]


static func _add_mail(state: Dictionary, owner_key: String, kind: String, gold: int, item: Dictionary, note: String) -> void:
	if owner_key.is_empty():
		return
	var box := _mailbox_for(state, owner_key)
	box.append({
		"kind": kind,
		"gold": maxi(0, gold),
		"item": item.duplicate(true),
		"note": note,
	})


## Create a new listing, charging the 5% fee and escrowing the item from wallet.
## item_spec:
##   {"kind": "relic", "spare_index": int}
##   {"kind": "potion", "sku": String, "qty": int}
##   {"kind": "eth_shards", "qty": int}
##   {"kind": "safeguards", "qty": int}
static func create_listing(
	state: Dictionary,
	seller_key: String,
	seller_name: String,
	seller_class: String,
	wallet: Dictionary,
	item_spec: Dictionary,
	start_bid: int,
	buyout: int,
	duration_sec: int,
	now: float
) -> Dictionary:
	var listings: Dictionary = state["listings"]
	if listings.size() >= MAX_TOTAL_LISTINGS:
		return {"ok": false, "reason": "house_full"}
	var mine := 0
	for id in listings:
		if str((listings[id] as Dictionary).get("seller_key", "")) == seller_key:
			mine += 1
	if mine >= MAX_LISTINGS_PER_SELLER:
		return {"ok": false, "reason": "seller_limit"}
	if start_bid < 1 or start_bid > GOLD_CAP:
		return {"ok": false, "reason": "invalid_price"}
	if buyout != 0 and (buyout < start_bid or buyout > GOLD_CAP):
		return {"ok": false, "reason": "invalid_buyout"}
	var dur := clampi(duration_sec, MIN_DURATION_SEC, MAX_DURATION_SEC)
	var fee := listing_fee(start_bid, buyout)
	if int(wallet.get("gold", 0)) < fee:
		return {"ok": false, "reason": "insufficient_fee"}

	var extracted := _extract_item(wallet, item_spec)
	if not bool(extracted["ok"]):
		return extracted

	wallet["gold"] = int(wallet.get("gold", 0)) - fee
	var lid := int(state["next_id"])
	state["next_id"] = lid + 1
	var listing := {
		"id": lid,
		"seller_key": seller_key,
		"seller_name": seller_name,
		"seller_class": seller_class,
		"item": extracted["item"],
		"start_bid": start_bid,
		"buyout": buyout,
		"current_bid": 0,
		"bidder_key": "",
		"bidder_name": "",
		"fee_paid": fee,
		"created_at": now,
		"expires_at": now + float(dur),
	}
	listings[lid] = listing
	return {"ok": true, "reason": "", "listing": listing, "fee": fee}


## Place a bid on an active listing. Escrows Ouro from bidder and sends any
## previous high bidder's Ouro straight into their Claim Mailbox.
static func place_bid(
	state: Dictionary,
	listing_id: int,
	bidder_key: String,
	bidder_name: String,
	wallet: Dictionary,
	amount: int,
	now: float
) -> Dictionary:
	var listings: Dictionary = state["listings"]
	if not listings.has(listing_id):
		return {"ok": false, "reason": "not_found"}
	var listing: Dictionary = listings[listing_id]
	if float(listing["expires_at"]) <= now:
		return {"ok": false, "reason": "expired"}
	if str(listing["seller_key"]) == bidder_key:
		return {"ok": false, "reason": "own_listing"}
	if str(listing["bidder_key"]) == bidder_key:
		return {"ok": false, "reason": "already_highest"}
	var buyout := int(listing.get("buyout", 0))
	if buyout > 0 and amount >= buyout:
		return buyout_listing(state, listing_id, bidder_key, bidder_name, wallet, now)
	var needed := min_next_bid(listing)
	if amount < needed or amount > GOLD_CAP:
		return {"ok": false, "reason": "bid_too_low", "min_bid": needed}
	if int(wallet.get("gold", 0)) < amount:
		return {"ok": false, "reason": "insufficient_gold"}

	# Refund previous bidder via Claim Mailbox.
	var prev_key := str(listing.get("bidder_key", ""))
	var prev_bid := int(listing.get("current_bid", 0))
	if not prev_key.is_empty() and prev_bid > 0:
		_add_mail(state, prev_key, "outbid_refund", prev_bid, {}, "Lance superado #%d" % listing_id)

	wallet["gold"] = int(wallet.get("gold", 0)) - amount
	listing["current_bid"] = amount
	listing["bidder_key"] = bidder_key
	listing["bidder_name"] = bidder_name
	return {"ok": true, "reason": "", "outbid_key": prev_key, "listing": listing}


## Instant buyout of a listing that defines buyout > 0.
static func buyout_listing(
	state: Dictionary,
	listing_id: int,
	buyer_key: String,
	buyer_name: String,
	wallet: Dictionary,
	now: float
) -> Dictionary:
	var listings: Dictionary = state["listings"]
	if not listings.has(listing_id):
		return {"ok": false, "reason": "not_found"}
	var listing: Dictionary = listings[listing_id]
	if float(listing["expires_at"]) <= now:
		return {"ok": false, "reason": "expired"}
	if str(listing["seller_key"]) == buyer_key:
		return {"ok": false, "reason": "own_listing"}
	var buyout := int(listing.get("buyout", 0))
	if buyout <= 0:
		return {"ok": false, "reason": "no_buyout"}
	if int(wallet.get("gold", 0)) < buyout:
		return {"ok": false, "reason": "insufficient_gold"}

	var prev_key := str(listing.get("bidder_key", ""))
	var prev_bid := int(listing.get("current_bid", 0))
	if not prev_key.is_empty() and prev_bid > 0:
		_add_mail(state, prev_key, "outbid_refund", prev_bid, {}, "Compra imediata #%d" % listing_id)

	wallet["gold"] = int(wallet.get("gold", 0)) - buyout
	var item: Dictionary = listing["item"]
	var seller_key := str(listing["seller_key"])
	_add_mail(state, buyer_key, "won_item", 0, item, "Compra #%d" % listing_id)
	_add_mail(state, seller_key, "sale_proceeds", buyout, {}, "Venda #%d (%s)" % [listing_id, buyer_name])
	listings.erase(listing_id)
	return {"ok": true, "reason": "", "seller_key": seller_key, "outbid_key": prev_key, "price": buyout}


## Seller may cancel a listing only while it has zero bids (fee is not refunded).
static func cancel_listing(state: Dictionary, listing_id: int, seller_key: String) -> Dictionary:
	var listings: Dictionary = state["listings"]
	if not listings.has(listing_id):
		return {"ok": false, "reason": "not_found"}
	var listing: Dictionary = listings[listing_id]
	if str(listing["seller_key"]) != seller_key:
		return {"ok": false, "reason": "not_owner"}
	if int(listing.get("current_bid", 0)) > 0:
		return {"ok": false, "reason": "has_bids"}
	_add_mail(state, seller_key, "expired_return", 0, listing["item"], "Cancelado #%d" % listing_id)
	listings.erase(listing_id)
	return {"ok": true, "reason": ""}


## Settle all expired listings at timestamp `now`. Returns array of affected owner keys.
static func settle_expired(state: Dictionary, now: float) -> Array[String]:
	var listings: Dictionary = state["listings"]
	var due: Array[int] = []
	for id_v in listings:
		var id := int(id_v)
		if float((listings[id] as Dictionary).get("expires_at", 0.0)) <= now:
			due.append(id)
	var touched := {}
	for id in due:
		var listing: Dictionary = listings[id]
		var seller_key := str(listing["seller_key"])
		var bidder_key := str(listing.get("bidder_key", ""))
		var bid := int(listing.get("current_bid", 0))
		if not bidder_key.is_empty() and bid > 0:
			_add_mail(state, bidder_key, "won_item", 0, listing["item"], "Leilão vencido #%d" % id)
			_add_mail(state, seller_key, "sale_proceeds", bid, {}, "Venda #%d" % id)
			touched[bidder_key] = true
			touched[seller_key] = true
		else:
			_add_mail(state, seller_key, "expired_return", 0, listing["item"], "Expirado #%d" % id)
			touched[seller_key] = true
		listings.erase(id)
	var out: Array[String] = []
	for k in touched:
		out.append(str(k))
	return out


## Claim all deliverable mail entries for owner_key into wallet. Leaves any
## entry whose destination bag/cap is full in the mailbox for later retry.
static func claim_mailbox(state: Dictionary, owner_key: String, wallet: Dictionary) -> Dictionary:
	var box := _mailbox_for(state, owner_key)
	var claimed := 0
	var gold_claimed := 0
	var remaining: Array = []
	for entry_v in box:
		var entry: Dictionary = entry_v
		var ok := true
		var g := int(entry.get("gold", 0))
		if g > 0 and int(wallet.get("gold", 0)) + g > GOLD_CAP:
			ok = false
		var item: Dictionary = entry.get("item", {}) if entry.get("item", {}) is Dictionary else {}
		if ok and not item.is_empty():
			ok = _can_grant_item(wallet, item)
		if ok:
			if g > 0:
				wallet["gold"] = int(wallet.get("gold", 0)) + g
				gold_claimed += g
			if not item.is_empty():
				_grant_item(wallet, item)
			claimed += 1
		else:
			remaining.append(entry)
	state["mailboxes"][owner_key] = remaining
	return {"ok": claimed > 0, "claimed": claimed, "remaining": remaining.size(), "gold_claimed": gold_claimed}


static func snapshot_for(state: Dictionary, owner_key: String, now: float) -> Dictionary:
	var out_listings: Array = []
	var listings: Dictionary = state["listings"]
	for id_v in listings:
		var row: Dictionary = (listings[id_v] as Dictionary).duplicate(true)
		row["seconds_left"] = maxf(0.0, float(row.get("expires_at", 0.0)) - now)
		row["min_next_bid"] = min_next_bid(row)
		row["is_mine"] = str(row.get("seller_key", "")) == owner_key
		row["is_highest"] = str(row.get("bidder_key", "")) == owner_key
		out_listings.append(row)
	out_listings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) > int(b["id"])
	)
	var mail: Array = []
	for m in _mailbox_for(state, owner_key):
		mail.append((m as Dictionary).duplicate(true))
	return {"listings": out_listings, "mail": mail}


static func _extract_item(wallet: Dictionary, spec: Dictionary) -> Dictionary:
	var kind := str(spec.get("kind", ""))
	match kind:
		"relic":
			var idx := int(spec.get("spare_index", -1))
			var spares: Array = wallet.get("eth_spares", [])
			if idx < 0 or idx >= spares.size():
				return {"ok": false, "reason": "invalid_relic"}
			var relic: Dictionary = (spares[idx] as Dictionary).duplicate(true)
			spares.remove_at(idx)
			return {"ok": true, "item": {"kind": "relic", "relic": relic}}
		"potion":
			var sku := str(spec.get("sku", ""))
			var qty := int(spec.get("qty", 0))
			if not PotionRules.known(sku) or qty <= 0:
				return {"ok": false, "reason": "invalid_potion"}
			var pots: Dictionary = wallet.get("potions", {})
			var have := int(pots.get(sku, 0))
			if have < qty:
				return {"ok": false, "reason": "insufficient_potions"}
			if have == qty:
				pots.erase(sku)
			else:
				pots[sku] = have - qty
			return {"ok": true, "item": {"kind": "potion", "sku": sku, "qty": qty}}
		"eth_shards":
			var qty := int(spec.get("qty", 0))
			var have := int(wallet.get("eth_shards", 0))
			if qty <= 0 or have < qty:
				return {"ok": false, "reason": "insufficient_shards"}
			wallet["eth_shards"] = have - qty
			return {"ok": true, "item": {"kind": "eth_shards", "qty": qty}}
		"safeguards":
			var qty := int(spec.get("qty", 0))
			var have := int(wallet.get("safeguards", 0))
			if qty <= 0 or have < qty:
				return {"ok": false, "reason": "insufficient_safeguards"}
			wallet["safeguards"] = have - qty
			return {"ok": true, "item": {"kind": "safeguards", "qty": qty}}
		"gear":
			var idx := int(spec.get("bag_index", -1))
			var inv: Array = wallet.get("inventory", [])
			if idx < 0 or idx >= inv.size():
				return {"ok": false, "reason": "invalid_gear"}
			var gear_item: Dictionary = (inv[idx] as Dictionary).duplicate(true)
			inv.remove_at(idx)
			return {"ok": true, "item": {"kind": "gear", "gear": gear_item}}
		"material":
			var mid := str(spec.get("material_id", ""))
			var qty := int(spec.get("qty", 0))
			if not ItemRules.known_material(mid) or qty <= 0:
				return {"ok": false, "reason": "invalid_material"}
			var mats: Dictionary = wallet.get("materials", {})
			var have := int(mats.get(mid, 0))
			if have < qty:
				return {"ok": false, "reason": "insufficient_materials"}
			if have == qty:
				mats.erase(mid)
			else:
				mats[mid] = have - qty
			return {"ok": true, "item": {"kind": "material", "material_id": mid, "qty": qty}}
		_:
			return {"ok": false, "reason": "unknown_item"}


static func _can_grant_item(wallet: Dictionary, item: Dictionary) -> bool:
	match str(item.get("kind", "")):
		"relic":
			var spares: Array = wallet.get("eth_spares", [])
			return spares.size() < EthRelicRules.MAX_SPARES
		"potion":
			var sku := str(item.get("sku", ""))
			var qty := int(item.get("qty", 0))
			var pots: Dictionary = wallet.get("potions", {})
			return PotionRules.known(sku) and int(pots.get(sku, 0)) + qty <= POTION_CAP
		"eth_shards":
			return int(wallet.get("eth_shards", 0)) + int(item.get("qty", 0)) <= EthRelicRules.SHARDS_CAP
		"safeguards":
			return int(wallet.get("safeguards", 0)) + int(item.get("qty", 0)) <= EthRelicRules.SAFEGUARD_CAP
		"gear":
			var inv: Array = wallet.get("inventory", [])
			return inv.size() < ItemRules.MAX_BAG_ITEMS
		"material":
			var mid := str(item.get("material_id", ""))
			var qty := int(item.get("qty", 0))
			var mats: Dictionary = wallet.get("materials", {})
			return ItemRules.known_material(mid) and int(mats.get(mid, 0)) + qty <= ItemRules.MAX_MATERIAL_STACK
		_:
			return true


static func _grant_item(wallet: Dictionary, item: Dictionary) -> void:
	match str(item.get("kind", "")):
		"relic":
			if not (wallet.get("eth_spares") is Array):
				wallet["eth_spares"] = []
			(wallet["eth_spares"] as Array).append((item.get("relic", {}) as Dictionary).duplicate(true))
		"potion":
			if not (wallet.get("potions") is Dictionary):
				wallet["potions"] = {}
			var sku := str(item.get("sku", ""))
			var pots: Dictionary = wallet["potions"]
			pots[sku] = int(pots.get(sku, 0)) + int(item.get("qty", 0))
		"eth_shards":
			wallet["eth_shards"] = int(wallet.get("eth_shards", 0)) + int(item.get("qty", 0))
		"safeguards":
			wallet["safeguards"] = int(wallet.get("safeguards", 0)) + int(item.get("qty", 0))
		"gear":
			if not (wallet.get("inventory") is Array):
				wallet["inventory"] = []
			var clean := ItemRules.sanitize_item(item.get("gear", {}))
			if not clean.is_empty():
				(wallet["inventory"] as Array).append(clean)
		"material":
			if not (wallet.get("materials") is Dictionary):
				wallet["materials"] = {}
			var mid := str(item.get("material_id", ""))
			var mats: Dictionary = wallet["materials"]
			mats[mid] = int(mats.get(mid, 0)) + int(item.get("qty", 0))
