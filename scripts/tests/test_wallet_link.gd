extends RefCounted
## WalletLink URL building, allowlist enforcement, and headless launch guard.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var base := WalletLink.FORGE_BASE_URL
	var wallet := "0xAbCdEf0123456789abcdef0123456789ABCDEF01"
	var wallet_lower := "0xabcdef0123456789abcdef0123456789abcdef01"

	if WalletLink.build_forge_url() != base:
		failures.append("empty params must return bare FORGE_BASE_URL")

	if WalletLink.build_forge_url("17") != base + "?token=17":
		failures.append("numeric token_id must append ?token=17")

	if WalletLink.build_forge_url("", wallet) != base + "?wallet=" + wallet_lower:
		failures.append("valid wallet must append lowercase ?wallet=0x...")

	var both := WalletLink.build_forge_url(" 42 ", " " + wallet + " ")
	if both != base + "?token=42&wallet=" + wallet_lower:
		failures.append("trimmed token + wallet must both appear, got: " + both)

	# Invalid params must be stripped, never injected.
	if WalletLink.build_forge_url("12&evil=1", "not-a-wallet") != base:
		failures.append("non-digit token and non-hex wallet must be dropped")
	if WalletLink.build_forge_url("0x123", "0x1234") != base:
		failures.append("hex token and short wallet must be dropped")

	# Allowlist checks.
	if not WalletLink.is_allowed_forge_url(base):
		failures.append("base forge URL must be allowed")
	if not WalletLink.is_allowed_forge_url(both):
		failures.append("built forge URL with query must be allowed")

	var rejected := [
		"",
		"https://evil.example.com/dashboard/game-items",
		base + ".evil.com/dashboard/game-items",
		base + "/../admin",
		base + "@evil.com",
		base + "?",
		base + "?token=1#frag",
		base + "?token=1\nSet-Cookie:x",
		base + "?token=1%202",
		"javascript:alert(1)",
		"file:///etc/passwd",
	]
	for bad in rejected:
		if WalletLink.is_allowed_forge_url(bad):
			failures.append("must reject URL: " + bad)

	# Headless test runs must never spawn a browser process.
	var res := WalletLink.open_forge("1", wallet)
	if not bool(res.get("skipped", false)) or bool(res.get("ok", true)):
		failures.append("open_forge must safely skip launching a browser in headless mode")
	if str(res.get("url", "")) != base + "?token=1&wallet=" + wallet_lower:
		failures.append("open_forge must still return the sanitized deep-link URL when skipped")

	return {"pass": failures.is_empty(), "failures": failures}
