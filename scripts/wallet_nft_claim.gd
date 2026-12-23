class_name WalletNftClaim
extends RefCounted
## Signed LiberWallet NFT claim (companion to AuthTicket and WalletFriendsClaim).
## Wire format matches AuthTicket: v1.<base64url(json)>.<hmac-sha256-hex>
## The wallet signs it from /api/game/mmo-ticket; the server only verifies it.
## Payload keys:
##   w     : owner wallet (must match the auth ticket wallet)
##   te    : claim expiration Unix seconds
##   sl    : SLETH balance of the owner in hundredths (integer)
##   sp    : optional sLETH spot price in USD cents (integer, e.g. 122 for $1.22)
##   nfts  : array of { "id": tokenId (decimal string), "lv": refine level (5..),
##                      "el": element, "ss": SLETH stored inside the NFT in hundredths,
##                      "lk": 1 when the NFT is locked in the game escrow }
## The claim is a read-only view of what the chain says. The game never mints
## or edits an NFT from it. No HTTP / FileAccess: Gate 1 clean.

const PREFIX := "v1"
const MAX_CLAIM_LEN := 16384
const MAX_NFTS := 100
const MIN_NFT_LEVEL := 5
const MAX_NFT_LEVEL := 20
const MAX_TOKEN_ID_DIGITS := 78
const MAX_HUNDREDTHS := 1000000000000
const ELEMENTS := ["", "fire", "water", "air", "earth"]


static func sign_claim(payload: Dictionary, secret: String) -> String:
	return AuthTicket.sign_ticket(payload, secret)


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code, "sleth": 0, "sleth_price_cents": 0, "nfts": []}


## An empty claim is valid and means: no NFTs, no SLETH.
static func verify(claim: String, secret: String, expected_wallet: String, now_unix: int = -1) -> Dictionary:
	var trimmed := claim.strip_edges()
	if trimmed.is_empty():
		return {"ok": true, "error": "", "wallet": "", "sleth": 0, "sleth_price_cents": 0, "nfts": []}
	if trimmed.length() > MAX_CLAIM_LEN or secret.is_empty():
		return _fail("nft_claim_invalid")
	var parts := trimmed.split(".")
	if parts.size() != 3 or parts[0] != PREFIX:
		return _fail("nft_claim_invalid")
	var b64_payload := parts[1]
	var provided_sig := parts[2].to_lower()
	if provided_sig.length() != 64:
		return _fail("nft_claim_invalid")
	var expected_sig := AuthTicket.hmac_sha256_hex("%s.%s" % [PREFIX, b64_payload], secret)
	if not AuthTicket.constant_time_equal(provided_sig, expected_sig):
		return _fail("nft_claim_invalid")
	var raw := AuthTicket.base64url_decode(b64_payload)
	if raw.is_empty():
		return _fail("nft_claim_invalid")
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return _fail("nft_claim_invalid")
	var data: Dictionary = parsed
	var owner := str(data.get("w", "")).strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return _fail("nft_claim_invalid")
	var want := expected_wallet.strip_edges().to_lower()
	if not want.is_empty() and owner != want:
		return _fail("nft_claim_mismatch")
	var claim_exp := int(data.get("te", 0))
	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	if claim_exp <= 0 or now >= claim_exp:
		return _fail("nft_claim_expired")
	return {
		"ok": true,
		"error": "",
		"wallet": owner,
		"sleth": _hundredths(data.get("sl", 0)),
		"sleth_price_cents": _hundredths(data.get("sp", 0)),
		"nfts": _sanitize_nfts(data.get("nfts", [])),
	}


static func _hundredths(v: Variant) -> int:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return 0
	return clampi(int(v), 0, MAX_HUNDREDTHS)


static func _is_token_id(s: String) -> bool:
	if s.is_empty() or s.length() > MAX_TOKEN_ID_DIGITS:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return true


static func _sanitize_nfts(raw: Variant) -> Array:
	var out: Array = []
	var seen := {}
	if typeof(raw) != TYPE_ARRAY:
		return out
	for row in raw:
		if out.size() >= MAX_NFTS:
			break
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		var id := str(d.get("id", "")).strip_edges()
		if not _is_token_id(id) or seen.has(id):
			continue
		var lv := int(d.get("lv", 0))
		if lv < MIN_NFT_LEVEL or lv > MAX_NFT_LEVEL:
			continue
		var el := EthRelicRules.migrate_element(str(d.get("el", "")))
		if not ELEMENTS.has(el):
			el = ""
		# The element exists only from +7.
		if lv < 7:
			el = ""
		seen[id] = true
		out.append({
			"id": id,
			"lv": lv,
			"el": el,
			"ss": _hundredths(d.get("ss", 0)),
			"locked": int(d.get("lk", 0)) == 1,
		})
	return out


## NFTs unlocked in the owner's wallet (not locked in the game escrow).
static func usable_nfts(result: Dictionary) -> Array:
	var out: Array = []
	for n in result.get("nfts", []):
		if not bool((n as Dictionary).get("locked", false)):
			out.append(n)
	return out


## NFTs locked in the game escrow (brought into LiberEther MMO for combat use).
static func locked_nfts(result: Dictionary) -> Array:
	var out: Array = []
	for n in result.get("nfts", []):
		if bool((n as Dictionary).get("locked", false)):
			out.append(n)
	return out


static func find_nft(result: Dictionary, token_id: String) -> Dictionary:
	for n in result.get("nfts", []):
		if str((n as Dictionary).get("id", "")) == token_id:
			return n
	return {}


## Total SLETH stored inside the owner's NFTs, in hundredths.
static func stored_sleth(result: Dictionary) -> int:
	var total := 0
	for n in result.get("nfts", []):
		total += int((n as Dictionary).get("ss", 0))
	return total
