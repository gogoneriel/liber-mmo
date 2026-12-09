extends RefCounted
## Unit tests for AuthTicket: valid HMAC verification, tampered signature/payload,
## expired ticket, expired LiberPass, wrong build id, invalid wallet, and name
## sanitization.

static func run() -> Dictionary:
	var failures: Array[String] = []
	var secret := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	var wallet := "0xabcdef0123456789abcdef0123456789abcdef01"
	var now := 1800000000

	# 1. Valid ticket verifies cleanly.
	var payload := {
		"w": wallet,
		"n": "  GogoHero  ",
		"pe": now + 86400,
		"te": now + 7200,
		"jti": "nonce-1234567890",
		"b": "2",
	}
	var token := AuthTicket.sign_ticket(payload, secret)
	if token.is_empty():
		failures.append("sign_ticket returned empty string")
	var ok_res := AuthTicket.verify(token, secret, "2", now)
	if not bool(ok_res.get("ok", false)):
		failures.append("valid ticket failed: %s" % str(ok_res.get("error", "")))
	if str(ok_res.get("wallet", "")) != wallet:
		failures.append("wallet mismatch: %s" % str(ok_res.get("wallet", "")))
	if str(ok_res.get("name", "")) != "GogoHero":
		failures.append("name sanitization mismatch: %s" % str(ok_res.get("name", "")))

	# 2. Empty ticket -> auth_required.
	var empty_res := AuthTicket.verify("", secret, "2", now)
	if str(empty_res.get("error", "")) != "auth_required":
		failures.append("empty ticket expected auth_required got %s" % str(empty_res.get("error", "")))

	# 3. Wrong secret -> auth_invalid.
	var wrong_sec := AuthTicket.verify(token, "wrong-secret", "2", now)
	if bool(wrong_sec.get("ok", false)) or str(wrong_sec.get("error", "")) != "auth_invalid":
		failures.append("wrong secret should fail with auth_invalid")

	# 4. Tampered signature -> auth_invalid.
	var last_ch := token.substr(token.length() - 1, 1)
	var flipped := "0" if last_ch != "0" else "1"
	var tampered := token.substr(0, token.length() - 1) + flipped
	var tamp_res := AuthTicket.verify(tampered, secret, "2", now)
	if bool(tamp_res.get("ok", false)) or str(tamp_res.get("error", "")) != "auth_invalid":
		failures.append("tampered signature should fail with auth_invalid")

	# 5. Expired ticket -> auth_expired.
	var exp_ticket := AuthTicket.verify(token, secret, "2", now + 7201)
	if str(exp_ticket.get("error", "")) != "auth_expired":
		failures.append("expired ticket expected auth_expired got %s" % str(exp_ticket.get("error", "")))

	# 6. Expired LiberPass -> pass_expired (even if ticket_exp is further out).
	var pass_exp_tok := AuthTicket.sign_ticket({
		"w": wallet,
		"n": "Tester",
		"pe": now - 10,
		"te": now + 3600,
		"jti": "jti-pass-exp",
		"b": "2",
	}, secret)
	var exp_pass := AuthTicket.verify(pass_exp_tok, secret, "2", now)
	if str(exp_pass.get("error", "")) != "pass_expired":
		failures.append("expired pass expected pass_expired got %s" % str(exp_pass.get("error", "")))

	# 7. Wrong build -> update_required.
	var wrong_build := AuthTicket.verify(token, secret, "3", now)
	if str(wrong_build.get("error", "")) != "update_required":
		failures.append("wrong build expected update_required got %s" % str(wrong_build.get("error", "")))

	# 8. Invalid wallet address -> auth_invalid.
	var bad_wallet_tok := AuthTicket.sign_ticket({
		"w": "not-a-wallet",
		"n": "Hacker",
		"pe": now + 86400,
		"te": now + 3600,
		"jti": "jti-bad-wallet",
		"b": "2",
	}, secret)
	var bad_w := AuthTicket.verify(bad_wallet_tok, secret, "2", now)
	if str(bad_w.get("error", "")) != "auth_invalid":
		failures.append("bad wallet expected auth_invalid got %s" % str(bad_w.get("error", "")))

	# 9. Empty display name falls back to short wallet address.
	var anon_tok := AuthTicket.sign_ticket({
		"w": wallet,
		"n": "   ",
		"pe": now + 86400,
		"te": now + 3600,
		"jti": "jti-anon",
		"b": "2",
	}, secret)
	var anon_res := AuthTicket.verify(anon_tok, secret, "2", now)
	if not bool(anon_res.get("ok", false)) or str(anon_res.get("name", "")) != "0xabcd..ef01":
		failures.append("empty name fallback expected 0xabcd..ef01 got %s" % str(anon_res.get("name", "")))

	# 10. peek_payload extracts metadata without secret.
	var peeked := AuthTicket.peek_payload(token)
	if str(peeked.get("w", "")) != wallet:
		failures.append("peek_payload failed to read wallet")

	return {"pass": failures.is_empty(), "failures": failures}
