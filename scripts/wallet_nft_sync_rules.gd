class_name WalletNftSyncRules
extends RefCounted
## Pure deterministic reconciliation between a player's in-game ETH Relic bag
## (`eth_equipped`, `eth_spares`) and a verified Arbitrum One `WalletNftClaim`.
##
## Rules:
## - Locked onchain NFTs (`lk == 1`, "Equipped in Game") are account-shared for
##   whichever character of that wallet is currently online (1 peer per wallet).
## - When an off-chain +5 relic is minted into an onchain NFT and locked, its
##   off-chain copy is retired (by exact `mint_item_id` match or legacy +5
##   fallback) and replaced seamlessly by the onchain NFT without duplication.
## - Existing onchain NFTs update in place (`refine`, `element`, `sleth`), or
##   are removed if unlocked/melted/broken onchain.
## - Onchain +7+ elements are authoritative from the contract; local rerolls
##   are disallowed.
## No scene tree and no disk I/O (Gate-1 clean).


static func _relics_equal(a: Dictionary, b: Dictionary) -> bool:
	var ca := EthRelicRules.sanitize_relic(a)
	var cb := EthRelicRules.sanitize_relic(b)
	if EthRelicRules.has_relic(ca) != EthRelicRules.has_relic(cb):
		return false
	if not EthRelicRules.has_relic(ca):
		return true
	return (
		EthRelicRules.refine_level(ca) == EthRelicRules.refine_level(cb)
		and EthRelicRules.relic_element(ca) == EthRelicRules.relic_element(cb)
		and EthRelicRules.stored_sleth(ca) == EthRelicRules.stored_sleth(cb)
		and str(ca.get("token_id", "")) == str(cb.get("token_id", ""))
		and str(ca.get("mint_item_id", "")) == str(cb.get("mint_item_id", ""))
	)


static func _spares_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if not _relics_equal(a[i] as Dictionary, b[i] as Dictionary):
			return false
	return true


static func _sort_locked_ids(locked_by_id: Dictionary) -> Array:
	var ids: Array = locked_by_id.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ra: Dictionary = locked_by_id[a]
		var rb: Dictionary = locked_by_id[b]
		var la := EthRelicRules.refine_level(ra)
		var lb := EthRelicRules.refine_level(rb)
		if la != lb:
			return la > lb
		var sa := EthRelicRules.stored_sleth(ra)
		var sb := EthRelicRules.stored_sleth(rb)
		if sa != sb:
			return sa > sb
		return str(a) < str(b)
	)
	return ids


static func reconcile_relic_bag(
	raw_equipped: Dictionary,
	raw_spares: Array,
	verified_claim: Dictionary,
	minted_keys: Array = []
) -> Dictionary:
	var old_eq := EthRelicRules.sanitize_relic(raw_equipped)
	var old_spares: Array = []
	for item in raw_spares:
		var clean := EthRelicRules.sanitize_relic(item)
		if EthRelicRules.has_relic(clean) and old_spares.size() < EthRelicRules.MAX_SPARES:
			old_spares.append(clean)

	if not bool(verified_claim.get("ok", false)):
		return {
			"equipped": old_eq.duplicate(true),
			"spares": old_spares.duplicate(true),
			"changed": false,
			"event_kind": "",
			"old_refine": EthRelicRules.refine_level(old_eq),
			"new_refine": EthRelicRules.refine_level(old_eq),
			"new_element": EthRelicRules.relic_element(old_eq),
			"token_id": str(old_eq.get("token_id", "")),
			"stored_sleth": EthRelicRules.stored_sleth(old_eq),
			"unlocked_count": 0,
			"locked_count": 0,
		}

	var minted_set := {}
	for k in minted_keys:
		var s := str(k).strip_edges()
		if not s.is_empty():
			minted_set[s] = true

	var locked_by_id := {}
	for n in WalletNftClaim.locked_nfts(verified_claim):
		var nd: Dictionary = n
		var tid := str(nd.get("id", "")).strip_edges()
		if tid.is_empty():
			continue
		locked_by_id[tid] = EthRelicRules.new_relic(
			int(nd.get("lv", 5)),
			str(nd.get("el", "")),
			int(nd.get("ss", 0)),
			tid
		)
	var locked_ids := _sort_locked_ids(locked_by_id)
	var unlocked_count := WalletNftClaim.usable_nfts(verified_claim).size()

	# Identify locked NFTs that are newly arriving into this character's bag.
	var prev_onchain_ids := {}
	if EthRelicRules.is_onchain_nft(old_eq):
		prev_onchain_ids[str(old_eq.get("token_id", ""))] = true
	for sp in old_spares:
		if EthRelicRules.is_onchain_nft(sp):
			prev_onchain_ids[str((sp as Dictionary).get("token_id", ""))] = true
	var legacy_replacements_left := 0
	for tid in locked_ids:
		if not prev_onchain_ids.has(tid):
			legacy_replacements_left += 1

	var seen_ids := {}
	var next_eq: Dictionary = EthRelicRules.empty_relic()
	var replaced_offchain_equipped := false
	var has_locked_nft := not locked_ids.is_empty()

	if EthRelicRules.is_onchain_nft(old_eq):
		var tid := str(old_eq.get("token_id", ""))
		if locked_by_id.has(tid):
			next_eq = (locked_by_id[tid] as Dictionary).duplicate(true)
			seen_ids[tid] = true
	elif EthRelicRules.has_relic(old_eq):
		var mid := str(old_eq.get("mint_item_id", "")).strip_edges()
		var exact_minted := not mid.is_empty() and minted_set.has(mid)
		var legacy_minted := (
			EthRelicRules.refine_level(old_eq) >= EthRelicRules.NFT_MIN_REFINE
			and legacy_replacements_left > 0
		)
		var legacy_pre_onchain := (
			has_locked_nft
			and (
				EthRelicRules.refine_level(old_eq) > EthRelicRules.NFT_MIN_REFINE
				or EthRelicRules.stored_sleth(old_eq) > 0
			)
		)
		if exact_minted:
			replaced_offchain_equipped = true
			if legacy_replacements_left > 0:
				legacy_replacements_left -= 1
		elif legacy_minted:
			replaced_offchain_equipped = true
			legacy_replacements_left -= 1
		elif legacy_pre_onchain:
			replaced_offchain_equipped = true
		else:
			next_eq = old_eq.duplicate(true)

	var new_spares: Array = []
	for sp in old_spares:
		var sd: Dictionary = sp
		if EthRelicRules.is_onchain_nft(sd):
			var stid := str(sd.get("token_id", ""))
			if locked_by_id.has(stid) and not seen_ids.has(stid):
				new_spares.append((locked_by_id[stid] as Dictionary).duplicate(true))
				seen_ids[stid] = true
		else:
			var smid := str(sd.get("mint_item_id", "")).strip_edges()
			if not smid.is_empty() and minted_set.has(smid):
				if legacy_replacements_left > 0:
					legacy_replacements_left -= 1
				continue
			if EthRelicRules.refine_level(sd) >= EthRelicRules.NFT_MIN_REFINE and legacy_replacements_left > 0:
				legacy_replacements_left -= 1
				continue
			# Prune legacy pre-onchain un-ID'd >+5 or sLETH-bearing spares once the wallet holds a locked onchain NFT.
			if has_locked_nft and (
				EthRelicRules.refine_level(sd) > EthRelicRules.NFT_MIN_REFINE
				or EthRelicRules.stored_sleth(sd) > 0
			):
				continue
			new_spares.append(sd.duplicate(true))

	for tid in locked_ids:
		if seen_ids.has(tid):
			continue
		if not EthRelicRules.has_relic(next_eq):
			next_eq = (locked_by_id[tid] as Dictionary).duplicate(true)
			seen_ids[tid] = true
		elif new_spares.size() < EthRelicRules.MAX_SPARES:
			new_spares.append((locked_by_id[tid] as Dictionary).duplicate(true))
			seen_ids[tid] = true

	var changed := (not _relics_equal(old_eq, next_eq)) or (not _spares_equal(old_spares, new_spares))
	var old_refine := EthRelicRules.refine_level(old_eq)
	var new_refine := EthRelicRules.refine_level(next_eq)
	var old_el := EthRelicRules.relic_element(old_eq)
	var new_el := EthRelicRules.relic_element(next_eq)
	var old_tid := str(old_eq.get("token_id", ""))
	var new_tid := str(next_eq.get("token_id", ""))

	var event_kind := ""
	if EthRelicRules.is_onchain_nft(next_eq):
		var newly_awakened := not new_el.is_empty() and (old_el != new_el or old_refine < EthRelicRules.ELEMENTAL_MIN_REFINE or old_tid != new_tid)
		var leveled_up := new_refine > old_refine
		var newly_equipped := (old_tid != new_tid) or replaced_offchain_equipped
		if newly_awakened:
			event_kind = "awakened"
		elif leveled_up:
			event_kind = "upgraded"
		elif newly_equipped:
			event_kind = "equipped"
	elif EthRelicRules.is_onchain_nft(old_eq) and not EthRelicRules.is_onchain_nft(next_eq):
		event_kind = "removed"

	return {
		"equipped": next_eq,
		"spares": new_spares,
		"changed": changed,
		"event_kind": event_kind,
		"old_refine": old_refine,
		"new_refine": new_refine,
		"new_element": new_el,
		"token_id": new_tid,
		"stored_sleth": EthRelicRules.stored_sleth(next_eq),
		"unlocked_count": unlocked_count,
		"locked_count": locked_ids.size(),
	}
