class_name WalletFriendsClaim
extends RefCounted
## Signed LiberWallet mutual-friends claim (companion to AuthTicket).
## Wire format matches AuthTicket: v1.<base64url(json)>.<hmac-sha256-hex>
## Payload keys:
##   w       : owner wallet (must match the auth ticket wallet)
##   te      : claim expiration Unix seconds
##   friends : array of { "w": wallet, "n": display name }
##   blocks  : optional array of { "w": wallet, "n": display name }
## No HTTP / FileAccess — Gate 1 clean.

const PREFIX := "v1"
const MAX_CLAIM_LEN := 8192
const MAX_FRIENDS := 50
const MAX_BLOCKS := 50


static func sign_claim(payload: Dictionary, secret: String) -> String:
	return AuthTicket.sign_ticket(payload, secret)


static func verify(claim: String, secret: String, expected_wallet: String, now_unix: int = -1) -> Dictionary:
	var trimmed := claim.strip_edges()
	if trimmed.is_empty():
		return {"ok": true, "error": "", "friends": [], "blocks": []}
	if trimmed.length() > MAX_CLAIM_LEN or secret.is_empty():
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var parts := trimmed.split(".")
	if parts.size() != 3 or parts[0] != PREFIX:
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var b64_payload := parts[1]
	var provided_sig := parts[2].to_lower()
	if provided_sig.length() != 64:
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var expected_sig := AuthTicket.hmac_sha256_hex("%s.%s" % [PREFIX, b64_payload], secret)
	if not AuthTicket.constant_time_equal(provided_sig, expected_sig):
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var raw := AuthTicket.base64url_decode(b64_payload)
	if raw.is_empty():
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var data: Dictionary = parsed
	var owner := str(data.get("w", "")).strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return {"ok": false, "error": "friends_claim_invalid", "friends": [], "blocks": []}
	var want := expected_wallet.strip_edges().to_lower()
	if not want.is_empty() and owner != want:
		return {"ok": false, "error": "friends_claim_mismatch", "friends": [], "blocks": []}
	var claim_exp := int(data.get("te", 0))
	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	if claim_exp <= 0 or now >= claim_exp:
		return {"ok": false, "error": "friends_claim_expired", "friends": [], "blocks": []}
	return {
		"ok": true,
		"error": "",
		"wallet": owner,
		"friends": _sanitize_wallet_rows(data.get("friends", []), MAX_FRIENDS, owner),
		"blocks": _sanitize_wallet_rows(data.get("blocks", []), MAX_BLOCKS, owner),
	}


static func _sanitize_wallet_rows(raw: Variant, cap: int, owner: String) -> Array:
	var out: Array = []
	var seen := {}
	if typeof(raw) != TYPE_ARRAY:
		return out
	for row in raw:
		if out.size() >= cap:
			break
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		var w := str(d.get("w", "")).strip_edges().to_lower()
		if not AuthTicket.is_valid_wallet(w) or w == owner or seen.has(w):
			continue
		seen[w] = true
		out.append({
			"w": w,
			"n": AuthTicket.sanitize_name(str(d.get("n", "")), w),
		})
	return out


## Sanitize persisted wallet->wallet friend/block link map (`user://server_wallet_links.cfg`).
static func sanitize_links(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for owner_k in (raw as Dictionary).keys():
		var owner := str(owner_k).strip_edges().to_lower()
		if not AuthTicket.is_valid_wallet(owner):
			continue
		var entry: Variant = (raw as Dictionary)[owner_k]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		out[owner] = {
			"friends": _sanitize_wallet_list(d.get("friends", []), MAX_FRIENDS, owner),
			"blocks": _sanitize_wallet_list(d.get("blocks", []), MAX_BLOCKS, owner),
		}
	return out


## Merge one verified claim's friend and block wallets into the link table.
static func merge_links(links: Dictionary, owner_wallet: String, friends: Array, blocks: Array) -> Dictionary:
	var clean := sanitize_links(links)
	var owner := owner_wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return clean
	var f_wallets: Array = []
	for row in friends:
		if typeof(row) == TYPE_DICTIONARY:
			f_wallets.append(str((row as Dictionary).get("w", "")))
		elif typeof(row) == TYPE_STRING:
			f_wallets.append(str(row))
	var b_wallets: Array = []
	for row in blocks:
		if typeof(row) == TYPE_DICTIONARY:
			b_wallets.append(str((row as Dictionary).get("w", "")))
		elif typeof(row) == TYPE_STRING:
			b_wallets.append(str(row))
	clean[owner] = {
		"friends": _sanitize_wallet_list(f_wallets, MAX_FRIENDS, owner),
		"blocks": _sanitize_wallet_list(b_wallets, MAX_BLOCKS, owner),
	}
	return clean


## Return all LiberWallet friend wallets linked to `wallet` (either direction),
## excluding any wallet blocked by either side.
static func linked_friend_wallets(links: Dictionary, wallet: String) -> Array:
	var owner := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return []
	var clean := sanitize_links(links)
	var blocked := {}
	if clean.has(owner):
		for bw in ((clean[owner] as Dictionary).get("blocks", []) as Array):
			blocked[str(bw)] = true
	var out: Array = []
	var seen := {}
	if clean.has(owner):
		for fw in ((clean[owner] as Dictionary).get("friends", []) as Array):
			var w := str(fw)
			if w == owner or seen.has(w) or blocked.has(w):
				continue
			if clean.has(w) and ((clean[w] as Dictionary).get("blocks", []) as Array).has(owner):
				continue
			seen[w] = true
			out.append(w)
	for other_k in clean.keys():
		var other := str(other_k)
		if other == owner or seen.has(other) or blocked.has(other):
			continue
		var entry: Dictionary = clean[other]
		if (entry.get("blocks", []) as Array).has(owner):
			continue
		if (entry.get("friends", []) as Array).has(owner):
			seen[other] = true
			out.append(other)
	return out


static func blocked_wallets(links: Dictionary, wallet: String) -> Array:
	var owner := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return []
	var clean := sanitize_links(links)
	if not clean.has(owner):
		return []
	return ((clean[owner] as Dictionary).get("blocks", []) as Array).duplicate()


## Seed mutual `origin: wallet` friendships and wallet blocks into FriendRules
## books for `target_wallet` against all existing characters of its linked
## LiberWallet friends/blocks. Pure-GDScript, idempotent, Gate-1 clean.
static func seed_links_into_books(
	books: Dictionary,
	links: Dictionary,
	rosters: Dictionary,
	target_wallet: String
) -> Dictionary:
	var owner := target_wallet.strip_edges().to_lower()
	var updated := FriendRules.sanitize(books)
	var changed := false
	var affected_keys: Array = []
	if not AuthTicket.is_valid_wallet(owner):
		return {"books": updated, "changed": false, "affected_keys": affected_keys}
	var my_slots: Array = rosters.get(owner, []) if typeof(rosters.get(owner, [])) == TYPE_ARRAY else []
	if my_slots.is_empty():
		return {"books": updated, "changed": false, "affected_keys": affected_keys}

	for bw_raw in blocked_wallets(links, owner):
		var bw := str(bw_raw)
		var their_slots: Array = rosters.get(bw, []) if typeof(rosters.get(bw, [])) == TYPE_ARRAY else []
		for a_raw in my_slots:
			if typeof(a_raw) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = a_raw
			var ka := "%s:%s" % [owner, str(a.get("id", ""))]
			if str(a.get("id", "")).is_empty():
				continue
			for b_raw in their_slots:
				if typeof(b_raw) != TYPE_DICTIONARY:
					continue
				var b: Dictionary = b_raw
				var kb := "%s:%s" % [bw, str(b.get("id", ""))]
				if str(b.get("id", "")).is_empty() or FriendRules.is_blocked(updated, ka, kb):
					continue
				var blk := FriendRules.block(
					updated, ka, kb,
					str(b.get("name", "Hero")),
					str(b.get("faction", "aethor")),
					str(b.get("class", "paladin"))
				)
				if bool(blk.get("ok", false)):
					updated = blk["books"]
					changed = true
					if not affected_keys.has(ka):
						affected_keys.append(ka)
					if not affected_keys.has(kb):
						affected_keys.append(kb)

	for fw_raw in linked_friend_wallets(links, owner):
		var fw := str(fw_raw)
		var their_slots: Array = rosters.get(fw, []) if typeof(rosters.get(fw, [])) == TYPE_ARRAY else []
		for a_raw in my_slots:
			if typeof(a_raw) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = a_raw
			var aid := str(a.get("id", ""))
			if aid.is_empty():
				continue
			var ka := "%s:%s" % [owner, aid]
			var na := str(a.get("name", "Hero"))
			var fa := str(a.get("faction", "aethor"))
			var ca := str(a.get("class", "paladin"))
			for b_raw in their_slots:
				if typeof(b_raw) != TYPE_DICTIONARY:
					continue
				var b: Dictionary = b_raw
				var bid := str(b.get("id", ""))
				if bid.is_empty():
					continue
				var kb := "%s:%s" % [fw, bid]
				var nb := str(b.get("name", "Hero"))
				var fb := str(b.get("faction", "aethor"))
				var cb := str(b.get("class", "paladin"))
				var res := FriendRules.seed_wallet_friend(
					updated, ka, kb, na, fa, ca, nb, fb, cb
				)
				if bool(res.get("ok", false)):
					updated = res["books"]
					if bool(res.get("changed", false)):
						changed = true
						if not affected_keys.has(ka):
							affected_keys.append(ka)
						if not affected_keys.has(kb):
							affected_keys.append(kb)
	return {"books": updated, "changed": changed, "affected_keys": affected_keys}


static func _sanitize_wallet_list(raw: Variant, cap: int, owner: String) -> Array:
	var out: Array = []
	var seen := {}
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in (raw as Array):
		if out.size() >= cap:
			break
		var w := str(item).strip_edges().to_lower()
		if not AuthTicket.is_valid_wallet(w) or w == owner or seen.has(w):
			continue
		seen[w] = true
		out.append(w)
	return out
