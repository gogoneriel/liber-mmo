class_name TradeRules
extends RefCounted
## Pure deterministic rules for server-authoritative 2-step player-to-player
## trades in the Castle Main Square.
##
## Supports Ouro (`gold`), Spare ETH Relics (`spare_indices`), Potions
## (`potions` SKU -> qty), ETH Shards (`eth_shards`), and SLETH Safeguards
## (`safeguards`). Editing either offer clears both Lock & Confirm flags.

const GOLD_CAP := 99999
const POTION_CAP := 999
const INVITE_TTL_SECONDS := 30.0
const MAX_RELICS_PER_OFFER := 6


static func empty_offer() -> Dictionary:
	return {
		"gold": 0,
		"eth_shards": 0,
		"safeguards": 0,
		"potions": {},
		"spare_indices": [],
	}


static func sanitize_offer(raw: Variant, wallet: Dictionary) -> Dictionary:
	var out := empty_offer()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw
	var max_gold := maxi(0, int(wallet.get("gold", 0)))
	var max_shards := maxi(0, int(wallet.get("eth_shards", 0)))
	var max_safeguards := maxi(0, int(wallet.get("safeguards", 0)))
	out["gold"] = clampi(int(d.get("gold", 0)), 0, max_gold)
	out["eth_shards"] = clampi(int(d.get("eth_shards", 0)), 0, max_shards)
	out["safeguards"] = clampi(int(d.get("safeguards", 0)), 0, max_safeguards)

	var pots := {}
	var w_pots: Dictionary = wallet.get("potions", {}) if wallet.get("potions", {}) is Dictionary else {}
	var raw_pots: Variant = d.get("potions", {})
	if raw_pots is Dictionary:
		for sku in PotionRules.ORDER:
			var have := maxi(0, int(w_pots.get(sku, 0)))
			var want := clampi(int((raw_pots as Dictionary).get(sku, 0)), 0, have)
			if want > 0:
				pots[sku] = want
	out["potions"] = pots

	var spares: Array = wallet.get("eth_spares", []) if wallet.get("eth_spares", []) is Array else []
	var seen := {}
	var indices: Array = []
	var raw_indices: Variant = d.get("spare_indices", [])
	if raw_indices is Array:
		for item in (raw_indices as Array):
			var idx := int(item)
			if idx >= 0 and idx < spares.size() and not seen.has(idx) and indices.size() < MAX_RELICS_PER_OFFER:
				seen[idx] = true
				indices.append(idx)
	indices.sort()
	out["spare_indices"] = indices
	return out


## Build a client-safe preview of an offer with resolved ETH Relic metadata.
static func describe_offer(offer: Dictionary, wallet: Dictionary) -> Dictionary:
	var spares: Array = wallet.get("eth_spares", []) if wallet.get("eth_spares", []) is Array else []
	var relics: Array = []
	for idx_v in offer.get("spare_indices", []):
		var idx := int(idx_v)
		if idx >= 0 and idx < spares.size():
			relics.append({"index": idx, "relic": (spares[idx] as Dictionary).duplicate(true)})
	return {
		"gold": int(offer.get("gold", 0)),
		"eth_shards": int(offer.get("eth_shards", 0)),
		"safeguards": int(offer.get("safeguards", 0)),
		"potions": (offer.get("potions", {}) as Dictionary).duplicate(true),
		"spare_indices": (offer.get("spare_indices", []) as Array).duplicate(),
		"relics": relics,
	}


static func is_offer_empty(offer: Dictionary) -> bool:
	if int(offer.get("gold", 0)) > 0:
		return false
	if int(offer.get("eth_shards", 0)) > 0:
		return false
	if int(offer.get("safeguards", 0)) > 0:
		return false
	var pots: Dictionary = offer.get("potions", {})
	if not pots.is_empty():
		return false
	var idxs: Array = offer.get("spare_indices", [])
	return idxs.is_empty()


## Validate that both wallets still cover their offers and can hold incoming
## items without exceeding caps.
static func validate_swap(
	wallet_a: Dictionary,
	offer_a: Dictionary,
	wallet_b: Dictionary,
	offer_b: Dictionary
) -> Dictionary:
	var chk_a := _check_side(wallet_a, offer_a, wallet_b, offer_b)
	if not bool(chk_a["ok"]):
		return chk_a
	var chk_b := _check_side(wallet_b, offer_b, wallet_a, offer_a)
	if not bool(chk_b["ok"]):
		return chk_b
	return {"ok": true, "reason": ""}


static func _check_side(
	src: Dictionary,
	out_offer: Dictionary,
	dst: Dictionary,
	in_offer: Dictionary
) -> Dictionary:
	var g_out := int(out_offer.get("gold", 0))
	var g_in := int(in_offer.get("gold", 0))
	if g_out < 0 or g_out > int(src.get("gold", 0)):
		return {"ok": false, "reason": "insufficient_gold"}
	if int(src.get("gold", 0)) - g_out + g_in > GOLD_CAP:
		return {"ok": false, "reason": "gold_cap_exceeded"}

	var s_out := int(out_offer.get("eth_shards", 0))
	var s_in := int(in_offer.get("eth_shards", 0))
	if s_out < 0 or s_out > int(src.get("eth_shards", 0)):
		return {"ok": false, "reason": "insufficient_shards"}
	if int(src.get("eth_shards", 0)) - s_out + s_in > EthRelicRules.SHARDS_CAP:
		return {"ok": false, "reason": "shards_cap_exceeded"}

	var sg_out := int(out_offer.get("safeguards", 0))
	var sg_in := int(in_offer.get("safeguards", 0))
	if sg_out < 0 or sg_out > int(src.get("safeguards", 0)):
		return {"ok": false, "reason": "insufficient_safeguards"}
	if int(src.get("safeguards", 0)) - sg_out + sg_in > EthRelicRules.SAFEGUARD_CAP:
		return {"ok": false, "reason": "safeguards_cap_exceeded"}

	var src_pots: Dictionary = src.get("potions", {})
	var out_pots: Dictionary = out_offer.get("potions", {})
	var in_pots: Dictionary = in_offer.get("potions", {})
	for sku in PotionRules.ORDER:
		var have := int(src_pots.get(sku, 0))
		var give := int(out_pots.get(sku, 0))
		var take := int(in_pots.get(sku, 0))
		if give < 0 or give > have:
			return {"ok": false, "reason": "insufficient_potions"}
		if have - give + take > POTION_CAP:
			return {"ok": false, "reason": "potion_cap_exceeded"}

	var src_spares: Array = src.get("eth_spares", [])
	var out_idxs: Array = out_offer.get("spare_indices", [])
	var in_idxs: Array = in_offer.get("spare_indices", [])
	var seen := {}
	for idx_v in out_idxs:
		var idx := int(idx_v)
		if idx < 0 or idx >= src_spares.size() or seen.has(idx):
			return {"ok": false, "reason": "invalid_relic"}
		seen[idx] = true
	if src_spares.size() - out_idxs.size() + in_idxs.size() > EthRelicRules.MAX_SPARES:
		return {"ok": false, "reason": "relic_bag_full"}
	var dst_spares: Array = dst.get("eth_spares", [])
	if dst_spares.size() - in_idxs.size() + out_idxs.size() > EthRelicRules.MAX_SPARES:
		return {"ok": false, "reason": "relic_bag_full"}
	return {"ok": true, "reason": ""}


## Execute an atomic swap directly on two server wallet dictionaries after
## validating. Returns {ok, reason}. Never partially mutates on failure.
static func execute_swap(
	wallet_a: Dictionary,
	offer_a: Dictionary,
	wallet_b: Dictionary,
	offer_b: Dictionary
) -> Dictionary:
	var check := validate_swap(wallet_a, offer_a, wallet_b, offer_b)
	if not bool(check["ok"]):
		return check

	# 1. Extract spare relics from both wallets before appending to targets.
	var relics_from_a := _take_spares(wallet_a, offer_a.get("spare_indices", []))
	var relics_from_b := _take_spares(wallet_b, offer_b.get("spare_indices", []))
	for r in relics_from_b:
		(wallet_a["eth_spares"] as Array).append(r)
	for r in relics_from_a:
		(wallet_b["eth_spares"] as Array).append(r)

	# 2. Swap currencies.
	var ga := int(offer_a.get("gold", 0))
	var gb := int(offer_b.get("gold", 0))
	wallet_a["gold"] = int(wallet_a.get("gold", 0)) - ga + gb
	wallet_b["gold"] = int(wallet_b.get("gold", 0)) - gb + ga

	var sa := int(offer_a.get("eth_shards", 0))
	var sb := int(offer_b.get("eth_shards", 0))
	wallet_a["eth_shards"] = int(wallet_a.get("eth_shards", 0)) - sa + sb
	wallet_b["eth_shards"] = int(wallet_b.get("eth_shards", 0)) - sb + sa

	var sga := int(offer_a.get("safeguards", 0))
	var sgb := int(offer_b.get("safeguards", 0))
	wallet_a["safeguards"] = int(wallet_a.get("safeguards", 0)) - sga + sgb
	wallet_b["safeguards"] = int(wallet_b.get("safeguards", 0)) - sgb + sga

	# 3. Swap potions.
	if not (wallet_a.get("potions") is Dictionary):
		wallet_a["potions"] = {}
	if not (wallet_b.get("potions") is Dictionary):
		wallet_b["potions"] = {}
	var pa: Dictionary = wallet_a["potions"]
	var pb: Dictionary = wallet_b["potions"]
	var oa_pots: Dictionary = offer_a.get("potions", {})
	var ob_pots: Dictionary = offer_b.get("potions", {})
	for sku in PotionRules.ORDER:
		var give_a := int(oa_pots.get(sku, 0))
		var give_b := int(ob_pots.get(sku, 0))
		if give_a == 0 and give_b == 0:
			continue
		var next_a := int(pa.get(sku, 0)) - give_a + give_b
		var next_b := int(pb.get(sku, 0)) - give_b + give_a
		if next_a > 0:
			pa[sku] = next_a
		else:
			pa.erase(sku)
		if next_b > 0:
			pb[sku] = next_b
		else:
			pb.erase(sku)

	return {"ok": true, "reason": ""}


static func _take_spares(wallet: Dictionary, raw_indices: Array) -> Array:
	var spares: Array = wallet.get("eth_spares", [])
	var sorted_idxs: Array[int] = []
	for v in raw_indices:
		sorted_idxs.append(int(v))
	sorted_idxs.sort()
	var taken: Array = []
	for idx in sorted_idxs:
		taken.append((spares[idx] as Dictionary).duplicate(true))
	# Erase highest-to-lowest so earlier indices stay valid.
	for i in range(sorted_idxs.size() - 1, -1, -1):
		spares.remove_at(sorted_idxs[i])
	return taken
