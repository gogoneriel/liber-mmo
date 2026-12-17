class_name WalletLink
extends RefCounted
## Narrow allowlisted browser launcher for the LiberWallet NFT Forge.
##
## Opens the player's OS default browser — the exact same browser the desktop
## launcher opened for `/game-auth`, where the LiberWallet session cookie lives —
## strictly pinned to `https://wallet.liberether.com/dashboard/game-items`.
## Optional query params carry only public identifiers (`token`, `wallet`), never
## credentials or session tokens.

const FORGE_BASE_URL := "https://wallet.liberether.com/dashboard/game-items"


static func sanitize_token_id(raw: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty() or s.length() > 78:
		return ""
	for i in s.length():
		var code := s.unicode_at(i)
		if code < 48 or code > 57:
			return ""
	return s


static func sanitize_wallet(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	if s.length() != 42 or not s.begins_with("0x"):
		return ""
	for i in range(2, 42):
		var code := s.unicode_at(i)
		var is_digit := code >= 48 and code <= 57
		var is_hex := code >= 97 and code <= 102
		if not is_digit and not is_hex:
			return ""
	return s


static func build_forge_url(token_id: String = "", wallet: String = "") -> String:
	var params: PackedStringArray = PackedStringArray()
	var clean_token := sanitize_token_id(token_id)
	if not clean_token.is_empty():
		params.append("token=" + clean_token)
	var clean_wallet := sanitize_wallet(wallet)
	if not clean_wallet.is_empty():
		params.append("wallet=" + clean_wallet)
	if params.is_empty():
		return FORGE_BASE_URL
	return "%s?%s" % [FORGE_BASE_URL, "&".join(params)]


static func is_allowed_forge_url(url: String) -> bool:
	if url.is_empty() or url.length() > 256:
		return false
	for i in url.length():
		var code := url.unicode_at(i)
		if code <= 32 or code >= 127:
			return false
	if "@" in url or ".." in url or "#" in url or "\\" in url:
		return false
	if url == FORGE_BASE_URL:
		return true
	var prefix := FORGE_BASE_URL + "?"
	if not url.begins_with(prefix):
		return false
	var query := url.substr(prefix.length())
	if query.is_empty():
		return false
	for i in query.length():
		var code := query.unicode_at(i)
		var is_upper := code >= 65 and code <= 90
		var is_lower := code >= 97 and code <= 122
		var is_digit := code >= 48 and code <= 57
		var is_punct := code == 61 or code == 38 or code == 95 or code == 45
		if not (is_upper or is_lower or is_digit or is_punct):
			return false
	return true


static func should_skip_browser_launch() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	if OS.has_feature("dedicated_server") or Engine.is_editor_hint():
		return true
	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest" or arg == "--server":
			return true
	return false


static func open_forge(token_id: String = "", wallet: String = "") -> Dictionary:
	var url := build_forge_url(token_id, wallet)
	if not is_allowed_forge_url(url):
		return {"ok": false, "url": FORGE_BASE_URL, "error": ERR_INVALID_PARAMETER, "skipped": false}
	if should_skip_browser_launch():
		return {"ok": false, "url": url, "error": ERR_UNAVAILABLE, "skipped": true}
	var err: int = OS.shell_open(url)
	return {"ok": err == OK, "url": url, "error": err, "skipped": false}
