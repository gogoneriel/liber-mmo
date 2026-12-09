class_name AuthTicket
extends RefCounted
## Pure-GDScript HMAC-SHA256 verifier for LiberWallet + LiberPass desktop game
## tickets minted by wallet.liberether.com (/api/game/mmo-ticket).
##
## Wire format (no HTTP, no FileAccess — Gate 1 clean):
##   v1.<base64url(payloadJson)>.<hexHmacSha256>
##
## HMAC input is the exact ASCII string "v1." + base64url(payloadJson).
## Payload JSON keys:
##   w   : lowercase 0x + 40 hex chars (LiberWallet address)
##   n   : sanitized display name (1..16 chars)
##   pe  : LiberPass expiration Unix timestamp (seconds)
##   te  : Ticket expiration Unix timestamp (seconds, <= pe)
##   jti : random token id
##   b   : expected Game.BUILD_ID

const PREFIX := "v1"
const MAX_TICKET_LEN := 2048


static func base64url_encode(raw: PackedByteArray) -> String:
	var b64 := Marshalls.raw_to_base64(raw)
	b64 = b64.replace("+", "-").replace("/", "_")
	while b64.ends_with("="):
		b64 = b64.substr(0, b64.length() - 1)
	return b64


static func base64url_decode(text: String) -> PackedByteArray:
	if text.is_empty():
		return PackedByteArray()
	var b64 := text.replace("-", "+").replace("_", "/")
	var rem := b64.length() % 4
	if rem == 1:
		return PackedByteArray()
	if rem == 2:
		b64 += "=="
	elif rem == 3:
		b64 += "="
	return Marshalls.base64_to_raw(b64)


static func hmac_sha256_hex(message: String, secret: String) -> String:
	if secret.is_empty():
		return ""
	var ctx := HMACContext.new()
	if ctx.start(HashingContext.HASH_SHA256, secret.to_utf8_buffer()) != OK:
		return ""
	if ctx.update(message.to_utf8_buffer()) != OK:
		return ""
	var digest := ctx.finish()
	if digest.size() != 32:
		return ""
	return digest.hex_encode()


static func constant_time_equal(a: String, b: String) -> bool:
	var ba := a.to_utf8_buffer()
	var bb := b.to_utf8_buffer()
	if ba.size() != bb.size() or ba.is_empty():
		return false
	var diff := 0
	for i in ba.size():
		diff |= ba[i] ^ bb[i]
	return diff == 0


static func is_valid_wallet(addr: String) -> bool:
	if addr.length() != 42 or not addr.begins_with("0x"):
		return false
	for i in range(2, 42):
		var c := addr.unicode_at(i)
		var is_digit := c >= 48 and c <= 57
		var is_lower_hex := c >= 97 and c <= 102
		if not is_digit and not is_lower_hex:
			return false
	return true


static func sanitize_name(raw_name: String, wallet: String) -> String:
	var cleaned := raw_name.strip_edges()
	var out := ""
	for i in cleaned.length():
		var code := cleaned.unicode_at(i)
		if code >= 32 and code != 127:
			out += cleaned.substr(i, 1)
			if out.length() >= 16:
				break
	out = out.strip_edges()
	if not out.is_empty():
		return out
	if is_valid_wallet(wallet):
		return "%s..%s" % [wallet.substr(0, 6), wallet.substr(38, 4)]
	return "LiberPlayer"


static func sign_ticket(payload: Dictionary, secret: String) -> String:
	if secret.is_empty():
		return ""
	var json_text := JSON.stringify(payload)
	var b64_payload := base64url_encode(json_text.to_utf8_buffer())
	var signing_input := "%s.%s" % [PREFIX, b64_payload]
	var sig := hmac_sha256_hex(signing_input, secret)
	if sig.is_empty():
		return ""
	return "%s.%s" % [signing_input, sig]


## Client-side helper to inspect non-authoritative metadata (display name /
## wallet / expiry) for menu presentation. The server NEVER trusts this without
## full HMAC verification via verify().
static func peek_payload(ticket: String) -> Dictionary:
	var trimmed := ticket.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_TICKET_LEN:
		return {}
	var parts := trimmed.split(".")
	if parts.size() != 3 or parts[0] != PREFIX:
		return {}
	var raw := base64url_decode(parts[1])
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


## Authoritative server-side ticket validation.
static func verify(ticket: String, secret: String, expected_build: String = "", now_unix: int = -1) -> Dictionary:
	var trimmed := ticket.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "auth_required"}
	if trimmed.length() > MAX_TICKET_LEN or secret.is_empty():
		return {"ok": false, "error": "auth_invalid"}
	var parts := trimmed.split(".")
	if parts.size() != 3 or parts[0] != PREFIX:
		return {"ok": false, "error": "auth_invalid"}
	var b64_payload := parts[1]
	var provided_sig := parts[2].to_lower()
	if provided_sig.length() != 64:
		return {"ok": false, "error": "auth_invalid"}

	var expected_sig := hmac_sha256_hex("%s.%s" % [PREFIX, b64_payload], secret)
	if not constant_time_equal(provided_sig, expected_sig):
		return {"ok": false, "error": "auth_invalid"}

	var raw := base64url_decode(b64_payload)
	if raw.is_empty():
		return {"ok": false, "error": "auth_invalid"}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "auth_invalid"}
	var data: Dictionary = parsed

	var wallet := str(data.get("w", "")).strip_edges().to_lower()
	if not is_valid_wallet(wallet):
		return {"ok": false, "error": "auth_invalid"}

	var build := str(data.get("b", "")).strip_edges()
	if not expected_build.is_empty() and build != expected_build:
		return {"ok": false, "error": "update_required"}

	var jti := str(data.get("jti", "")).strip_edges()
	if jti.is_empty() or jti.length() > 128:
		return {"ok": false, "error": "auth_invalid"}

	var pass_exp := int(data.get("pe", 0))
	var ticket_exp := int(data.get("te", 0))
	if pass_exp <= 0 or ticket_exp <= 0:
		return {"ok": false, "error": "auth_invalid"}

	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	if now >= pass_exp:
		return {"ok": false, "error": "pass_expired"}
	if now >= ticket_exp:
		return {"ok": false, "error": "auth_expired"}

	return {
		"ok": true,
		"error": "",
		"wallet": wallet,
		"name": sanitize_name(str(data.get("n", "")), wallet),
		"pass_exp": pass_exp,
		"ticket_exp": ticket_exp,
		"jti": jti,
		"build": build,
	}
