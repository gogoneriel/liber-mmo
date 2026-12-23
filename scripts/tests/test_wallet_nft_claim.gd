extends RefCounted
## Signed LiberWallet NFT claim: HMAC, owner match, expiry and row cleaning.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var secret := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	var owner := "0xabcdef0123456789abcdef0123456789abcdef01"
	var other := "0x1111111111111111111111111111111111111111"
	var now := 1800000000

	var empty := WalletNftClaim.verify("", secret, owner, now)
	if not bool(empty.get("ok", false)) or not (empty.get("nfts", []) as Array).is_empty() or int(empty.get("sleth", -1)) != 0:
		failures.append("empty claim verifies as no NFTs and no SLETH")

	var payload := {
		"w": owner,
		"te": now + 3600,
		"sl": 12345,
		"nfts": [
			{"id": "7", "lv": 5, "el": "fire", "ss": 400, "lk": 0},
			{"id": "123456789012345678901234567890", "lv": 8, "el": "ice", "ss": 900, "lk": 1},
			{"id": "7", "lv": 6, "el": "", "ss": 1, "lk": 0},
			{"id": "0xbad", "lv": 5, "el": "", "ss": 0, "lk": 0},
			{"id": "9", "lv": 4, "el": "", "ss": 0, "lk": 0},
			{"id": "10", "lv": 6, "el": "lightning", "ss": -50, "lk": 0},
			{"id": "11", "lv": 20, "el": "ether", "ss": 1200, "lk": 1},
			{"id": "12", "lv": 21, "el": "fire", "ss": 0, "lk": 0},
			"junk",
		],
	}
	var tok := WalletNftClaim.sign_claim(payload, secret)
	var ok := WalletNftClaim.verify(tok, secret, owner, now)
	if not bool(ok.get("ok", false)):
		failures.append("valid claim failed: %s" % str(ok.get("error", "")))
	if int(ok.get("sleth", 0)) != 12345:
		failures.append("SLETH balance in hundredths is kept")
	if int(ok.get("sleth_price_cents", -1)) != 0:
		failures.append("missing sp defaults sleth_price_cents to 0")
	var priced_tok := WalletNftClaim.sign_claim({"w": owner, "te": now + 3600, "sl": 500, "sp": 122, "nfts": []}, secret)
	var priced := WalletNftClaim.verify(priced_tok, secret, owner, now)
	if not bool(priced.get("ok", false)) or int(priced.get("sleth_price_cents", 0)) != 122:
		failures.append("optional sp is parsed into sleth_price_cents")
	var neg_price_tok := WalletNftClaim.sign_claim({"w": owner, "te": now + 3600, "sl": 500, "sp": -15, "nfts": []}, secret)
	var neg_price := WalletNftClaim.verify(neg_price_tok, secret, owner, now)
	if not bool(neg_price.get("ok", false)) or int(neg_price.get("sleth_price_cents", -1)) != 0:
		failures.append("negative sp clamps to 0")
	var nfts: Array = ok.get("nfts", [])
	if nfts.size() != 4:
		failures.append("duplicate, non-decimal, below +5, and above +20 rows are dropped, got %d" % nfts.size())
	elif str((nfts[0] as Dictionary)["el"]) != "":
		failures.append("the element exists only from +7")
	elif str((nfts[1] as Dictionary)["el"]) != "water" or not bool((nfts[1] as Dictionary)["locked"]):
		failures.append("a +8 keeps its migrated element (ice -> water) and the escrow lock")
	elif int((nfts[2] as Dictionary)["ss"]) != 0 or str((nfts[2] as Dictionary)["el"]) != "":
		failures.append("negative stored SLETH clamps to zero and +6 has no element")
	elif int((nfts[3] as Dictionary)["lv"]) != 20 or str((nfts[3] as Dictionary)["el"]) != "earth":
		failures.append("a +20 NFT keeps level 20 and migrated earth element (ether -> earth)")
	if WalletNftClaim.usable_nfts(ok).size() != 2:
		failures.append("unlocked NFTs count is 2")
	if WalletNftClaim.locked_nfts(ok).size() != 2:
		failures.append("locked in-game NFTs count is 2")
	if WalletNftClaim.find_nft(ok, "7").is_empty() or not WalletNftClaim.find_nft(ok, "99").is_empty():
		failures.append("find_nft by token id")
	if WalletNftClaim.stored_sleth(ok) != 400 + 900 + 0 + 1200:
		failures.append("stored SLETH sums the NFTs")

	var mismatch := WalletNftClaim.verify(tok, secret, other, now)
	if bool(mismatch.get("ok", false)) or str(mismatch.get("error", "")) != "nft_claim_mismatch":
		failures.append("owner mismatch must be nft_claim_mismatch")
	var expired := WalletNftClaim.verify(tok, secret, owner, now + 7200)
	if bool(expired.get("ok", false)) or str(expired.get("error", "")) != "nft_claim_expired":
		failures.append("expired claim must be nft_claim_expired")
	var wrong_secret := WalletNftClaim.verify(tok, secret + "x", owner, now)
	if bool(wrong_secret.get("ok", false)) or str(wrong_secret.get("error", "")) != "nft_claim_invalid":
		failures.append("a wrong secret must be nft_claim_invalid")
	var parts := tok.split(".")
	var forged_payload := WalletNftClaim.sign_claim({"w": owner, "te": now + 3600, "sl": 99999999, "nfts": []}, secret).split(".")[1]
	var forged := "%s.%s.%s" % [parts[0], forged_payload, parts[2]]
	if bool(WalletNftClaim.verify(forged, secret, owner, now).get("ok", false)):
		failures.append("a swapped payload must fail the HMAC")
	# Same bytes a LiberWallet signer produces: v1.<b64url(json)>.<hex hmac>.
	if not tok.begins_with("v1.") or tok.split(".").size() != 3:
		failures.append("wire format is v1.payload.sig")
	return {"pass": failures.is_empty(), "failures": failures}
