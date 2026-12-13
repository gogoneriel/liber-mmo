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
