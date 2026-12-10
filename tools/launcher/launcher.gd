extends Control
## Opens LiberEther, downloads a newer build before play, authenticates via 1-click LiberWallet
## + LiberPass loopback OAuth-style flow, and launches the game with the signed
## HMAC ticket passed strictly via environment variable (never CLI args).
## This project is outside scripts/ and scenes/, so HTTP/OS calls are allowed.

const VERSION_URL := "https://wallet.liberether.com/downloads/liberether/version.json"
const DOWNLOAD_PREFIX := "https://wallet.liberether.com/downloads/liberether/"
const AUTH_PAGE_URL := "https://wallet.liberether.com/game-auth"
const TICKET_EXCHANGE_URL := "https://wallet.liberether.com/api/game/mmo-ticket"
const LIBERPASS_URL := "https://wallet.liberether.com/liberpass"
const LOOPBACK_MIN_PORT := 49152
const LOOPBACK_MAX_PORT := 60999

var _http: HTTPRequest
var _status: Label
var _bar: ProgressBar
var _yes: Button
var _no: Button
var _login_btn: Button
var _pass_btn: Button
var _local_build := ""
var _remote: Dictionary = {}
var _downloading := false
var _phase := ""
var _redirects := 0

var _loopback: TCPServer
var _loopback_port := 0
var _auth_state := ""
var _waiting_callback := false
var _auth_timeout := 0.0
var _auth_ticket := ""
var _auth_server_host := ""


func _ready() -> void:
	_build_ui()
	if "--self-test" in OS.get_cmdline_user_args():
		var ok := _self_test()
		print("launcher self-test: %s" % ("ok" if ok else "FAIL"))
		get_tree().quit(0 if ok else 1)
		return
	_local_build = _read_local_build()
	_status.text = "Verificando atualizações…"
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)
	_phase = "version"
	var err := _http.request(VERSION_URL)
	if err != OK:
		_enter_auth_gate()


func _exit_tree() -> void:
	_stop_loopback()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.08, 0.09, 0.12)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24
	box.offset_top = 28
	box.offset_right = -24
	box.offset_bottom = -24
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "LiberEther"
	box.add_child(_status)
	_bar = ProgressBar.new()
	_bar.visible = false
	_bar.custom_minimum_size = Vector2(0, 18)
	box.add_child(_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_yes = Button.new()
	_yes.text = "Baixar agora"
	_yes.visible = false
	_yes.pressed.connect(_on_yes)
	row.add_child(_yes)
	_login_btn = Button.new()
	_login_btn.text = "Entrar com LiberWallet (LiberPass)"
	_login_btn.visible = false
	_login_btn.pressed.connect(_on_login_pressed)
	row.add_child(_login_btn)
	_pass_btn = Button.new()
	_pass_btn.text = "Ativar LiberPass"
	_pass_btn.visible = false
	_pass_btn.pressed.connect(_on_activate_pass_pressed)
	row.add_child(_pass_btn)
	_no = Button.new()
	_no.text = "Não"
	_no.visible = false
	_no.pressed.connect(_on_no)
	row.add_child(_no)


func _process(delta: float) -> void:
	if _downloading:
		var got := _http.get_downloaded_bytes()
		var total := _http.get_body_size()
		if total > 0:
			_bar.max_value = float(total)
			_bar.value = float(got)
		_status.text = "Baixando… %d MB" % int(got / 1048576)
		return
	if _waiting_callback:
		_poll_loopback(delta)


func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if _phase == "version":
		_on_version(result, response_code, body)
	elif _phase == "download":
		_on_download(result, response_code, headers)
	elif _phase == "ticket":
		_on_ticket_response(result, response_code, body)


func _on_version(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_enter_auth_gate()
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_enter_auth_gate()
		return
	_remote = parsed
	var published := str(_remote.get("build", "")).strip_edges()
	if _action_for(_local_build, published, true) == "start":
		_enter_auth_gate()
		return
	# Opening the launcher is the update. A newer build downloads before play.
	_begin_download()


func _on_no() -> void:
	_stop_loopback()
	get_tree().quit()


func _on_yes() -> void:
	_begin_download()


func _begin_download() -> void:
	_yes.visible = false
	_no.visible = false
	var url := _download_url()
	if url.is_empty():
		_fail_download()
		return
	_bar.visible = true
	_bar.value = 0
	_status.text = "Baixando…"
	_downloading = true
	_phase = "download"
	_redirects = 0
	_http.timeout = 0.0
	_http.download_file = _zip_path()
	var err := _http.request(url)
	if err != OK:
		_downloading = false
		_fail_download()


func _on_download(result: int, response_code: int, headers: PackedStringArray) -> void:
	var next_url := _redirect_target(response_code, headers)
	if result == HTTPRequest.RESULT_SUCCESS and not next_url.is_empty() and _redirects < 5:
		_redirects += 1
		_delete_zip()
		_downloading = true
		_http.download_file = _zip_path()
		var err := _http.request(next_url)
		if err != OK:
			_fail_download()
		return
	_downloading = false
	_http.download_file = ""
	_redirects = 0
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_download()
		return
	_status.text = "Instalando…"
	if not _install_zip(_zip_path()):
		_fail_download()
		return
	_delete_zip()
	_local_build = _read_local_build()
	_bar.visible = false
	_enter_auth_gate()


func _fail_download() -> void:
	_delete_zip()
	_downloading = false
	_bar.visible = false
	_status.text = "Não foi possível baixar."
	_no.text = "Fechar"
	_no.visible = true


## --- 1-click LiberWallet + LiberPass Loopback Auth --------------------------

func _enter_auth_gate(message: String = "", show_pass_cta: bool = false) -> void:
	_stop_loopback()
	_yes.visible = false
	_bar.visible = false
	_status.text = message if not message.is_empty() else "Entre com sua LiberWallet (LiberPass ativo) para jogar."
	_login_btn.disabled = false
	_login_btn.visible = true
	_pass_btn.visible = show_pass_cta
	_no.text = "Fechar"
	_no.visible = true


func _on_activate_pass_pressed() -> void:
	OS.shell_open(LIBERPASS_URL)


func _on_login_pressed() -> void:
	_stop_loopback()
	_pass_btn.visible = false
	var port := _start_loopback_server()
	if port <= 0:
		_enter_auth_gate("Não foi possível abrir porta local de login. Tente novamente.")
		return
	_auth_state = _random_state()
	_waiting_callback = true
	_auth_timeout = 180.0
	_login_btn.disabled = true
	_status.text = "Conclua o login de 1 clique na LiberWallet no navegador…"
	var url := "%s?port=%d&state=%s" % [AUTH_PAGE_URL, port, _auth_state]
	OS.shell_open(url)


func _start_loopback_server() -> int:
	_loopback = TCPServer.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _attempt in range(25):
		var candidate := rng.randi_range(LOOPBACK_MIN_PORT, LOOPBACK_MAX_PORT)
		if _loopback.listen(candidate, "127.0.0.1") == OK:
			_loopback_port = candidate
			return candidate
	_loopback = null
	_loopback_port = 0
	return 0


func _stop_loopback() -> void:
	_waiting_callback = false
	_auth_timeout = 0.0
	if _loopback != null:
		_loopback.stop()
		_loopback = null
	_loopback_port = 0


func _poll_loopback(delta: float) -> void:
	_auth_timeout -= delta
	if _auth_timeout <= 0.0:
		_enter_auth_gate("Tempo de login esgotado. Clique para tentar novamente.")
		return
	if _loopback == null or not _loopback.is_connection_available():
		return
	var conn := _loopback.take_connection()
	if conn == null:
		return
	# Read first line of the local HTTP GET callback (bounded small wait).
	var req_text := ""
	var deadline := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline:
		conn.poll()
		var avail := conn.get_available_bytes()
		if avail > 0:
			var chunk := conn.get_utf8_string(mini(avail, 4096))
			req_text += chunk
			if req_text.contains("\r\n") or req_text.length() >= 4096:
				break
		OS.delay_msec(10)
	var first_line := req_text.split("\r\n")[0] if not req_text.is_empty() else ""
	var parsed := _parse_callback_query(first_line)
	var code := str(parsed.get("code", ""))
	var state := str(parsed.get("state", ""))
	if code.is_empty() or state != _auth_state:
		_send_loopback_html(conn, 400, "Falha na validação de login. Feche esta aba e tente novamente no Launcher.")
		conn.disconnect_from_host()
		return
	_send_loopback_html(conn, 200, "Login LiberWallet concluído! Pode fechar esta aba e voltar ao LiberEther.")
	conn.disconnect_from_host()
	_stop_loopback()
	_exchange_code_for_ticket(code)


func _send_loopback_html(conn: StreamPeerTCP, status_code: int, message: String) -> void:
	var reason := "OK" if status_code == 200 else "Bad Request"
	var html := "<!doctype html><html><head><meta charset='utf-8'><title>LiberEther</title></head>" \
		+ "<body style='background:#0f1118;color:#f5e6c4;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;'>" \
		+ "<div style='padding:24px 32px;border:1px solid #c9a24b;border-radius:12px;background:#171a24;max-width:420px;text-align:center;'>" \
		+ "<h2>LiberEther MMO</h2><p>%s</p></div></body></html>" % message
	var payload := html.to_utf8_buffer()
	var resp := "HTTP/1.1 %d %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [
		status_code, reason, payload.size()
	]
	conn.put_data(resp.to_utf8_buffer())
	conn.put_data(payload)


func _exchange_code_for_ticket(code: String) -> void:
	_status.text = "Validando LiberPass…"
	_phase = "ticket"
	_http.timeout = 15.0
	_http.download_file = ""
	var body := JSON.stringify({
		"code": code,
		"buildId": _local_build if not _local_build.is_empty() else "2",
	})
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var err := _http.request(TICKET_EXCHANGE_URL, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_enter_auth_gate("Erro de rede ao validar LiberPass. Tente novamente.")


func _on_ticket_response(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_enter_auth_gate("Sem conexão com wallet.liberether.com. Tente novamente.")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var data: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if response_code == 403:
		_enter_auth_gate("LiberPass inativo. Ative seu LiberPass na LiberWallet para jogar.", true)
		return
	if response_code != 200 or not _validate_ticket_response(data):
		var err_code := str(data.get("error", ""))
		if err_code == "liberpass_required" or err_code == "pass_expired":
			_enter_auth_gate("LiberPass inativo ou expirado. Renove na LiberWallet para jogar.", true)
			return
		_enter_auth_gate("Falha ao autenticar na LiberWallet (HTTP %d). Tente novamente." % response_code)
		return
	_auth_ticket = str(data.get("ticket", "")).strip_edges()
	_auth_server_host = str(data.get("serverHost", "")).strip_edges()
	_status.text = "LiberPass verificado! Iniciando LiberEther…"
	_start_installed_game()


static func _random_state() -> String:
	var crypto := Crypto.new()
	var raw := crypto.generate_random_bytes(24)
	var b64 := Marshalls.raw_to_base64(raw)
	b64 = b64.replace("+", "-").replace("/", "_")
	while b64.ends_with("="):
		b64 = b64.substr(0, b64.length() - 1)
	return b64


static func _parse_callback_query(request_line: String) -> Dictionary:
	var parts := request_line.strip_edges().split(" ")
	if parts.size() < 2 or parts[0] != "GET":
		return {}
	var target := parts[1]
	var q_idx := target.find("?")
	if q_idx < 0:
		return {}
	var path := target.substr(0, q_idx)
	if path != "/cb":
		return {}
	var query := target.substr(q_idx + 1)
	var out := {}
	for pair in query.split("&"):
		var eq := pair.find("=")
		if eq <= 0:
			continue
		var k := pair.substr(0, eq).uri_decode()
		var v := pair.substr(eq + 1).uri_decode()
		out[k] = v
	return out


static func _validate_ticket_response(data: Dictionary) -> bool:
	var ticket := str(data.get("ticket", "")).strip_edges()
	if not ticket.begins_with("v1."):
		return false
	return ticket.split(".").size() == 3


func _download_url() -> String:
	var key := "mac" if OS.get_name() == "macOS" else "windows"
	if OS.get_name() != "macOS" and OS.get_name() != "Windows":
		return ""
	var url := str(_remote.get(key, "")).strip_edges()
	if not url.begins_with(DOWNLOAD_PREFIX):
		return ""
	return url


func _read_local_build() -> String:
	var path := _install_dir().path_join("build.txt")
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path).strip_edges()


func _install_dir() -> String:
	if not OS.has_feature("template"):
		return ProjectSettings.globalize_path("res://")
	var exe := OS.get_executable_path()
	if OS.get_name() == "macOS":
		return exe.get_base_dir().get_base_dir().get_base_dir().get_base_dir()
	return exe.get_base_dir()


func _game_path() -> String:
	var root := _install_dir()
	if OS.get_name() == "macOS":
		return root.path_join("game/LiberEtherGame.app")
	return root.path_join("game/liber-mmo_windows.exe")


func _zip_path() -> String:
	return _install_dir().path_join("update.zip")


func _delete_zip() -> void:
	var path := _zip_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _start_installed_game() -> void:
	var game := _game_path()
	var ready := DirAccess.dir_exists_absolute(game) if OS.get_name() == "macOS" else FileAccess.file_exists(game)
	if not ready:
		_status.text = "Jogo não encontrado."
		return
	# Pass the signed LiberPass ticket via child process environment ONLY (never CLI args).
	OS.set_environment("LIBER_AUTH_TICKET", _auth_ticket)
	if not _auth_server_host.is_empty():
		OS.set_environment("LIBER_MMO_SERVER_HOST", _auth_server_host)
	if OS.get_name() == "macOS":
		var mac_bin := game.path_join("Contents/MacOS/LiberEtherGame")
		if FileAccess.file_exists(mac_bin):
			OS.create_process(mac_bin, [])
		else:
			OS.create_process("/usr/bin/open", ["-n", game])
	else:
		OS.create_process(game, [])
	OS.set_environment("LIBER_AUTH_TICKET", "")
	get_tree().quit()


func _redirect_target(response_code: int, headers: PackedStringArray) -> String:
	if response_code < 300 or response_code >= 400:
		return ""
	for header in headers:
		if header.to_lower().begins_with("location:"):
			return header.substr(header.find(":") + 1).strip_edges()
	return ""


func _action_for(local_build: String, published: String, request_ok: bool) -> String:
	if not request_ok or published.is_empty() or published == local_build:
		return "start"
	return "download"


func _install_zip(zip_path: String) -> bool:
	if OS.get_name() == "macOS":
		return _install_zip_unzip(zip_path, _install_dir())
	return _install_zip_reader(zip_path, _install_dir())


func _install_zip_unzip(zip_path: String, dest_root: String) -> bool:
	var output: Array = []
	var code := OS.execute("/usr/bin/unzip", [
		"-o", "-d", dest_root, zip_path,
		"-x", "LiberEther.app/*", "LiberEther.exe",
	], output, true)
	return code == 0


func _install_zip_reader(zip_path: String, dest_root: String) -> bool:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return false
	var wrote := false
	for raw in reader.get_files():
		var original := str(raw)
		var name := original.replace("\\", "/")
		if name.ends_with("/") or not _extract_allowed(name):
			continue
		var dest := dest_root.path_join(name)
		var parent := dest.get_base_dir()
		if not DirAccess.dir_exists_absolute(parent):
			var made := DirAccess.make_dir_recursive_absolute(parent)
			if made != OK:
				reader.close()
				return false
		var file := FileAccess.open(dest, FileAccess.WRITE)
		if file == null:
			reader.close()
			return false
		file.store_buffer(reader.read_file(original))
		file.close()
		wrote = true
	reader.close()
	return wrote


func _extract_allowed(name: String) -> bool:
	if name.contains("..") or name.begins_with("/") or name.contains(":"):
		return false
	if name == "build.txt":
		return true
	return name.begins_with("game/")


func _self_test() -> bool:
	if _action_for("1", "1", true) != "start":
		return false
	if _action_for("1", "2", true) != "download":
		return false
	if _action_for("", "1", true) != "download":
		return false
	if _action_for("1", "2", false) != "start":
		return false
	if _action_for("1", "", true) != "start":
		return false
	var cb := _parse_callback_query("GET /cb?code=otc%2D123&state=state_abc_987 HTTP/1.1")
	if str(cb.get("code", "")) != "otc-123" or str(cb.get("state", "")) != "state_abc_987":
		return false
	if not _parse_callback_query("GET /wrong?code=1&state=2 HTTP/1.1").is_empty():
		return false
	if not _validate_ticket_response({"ticket": "v1.abc.def"}):
		return false
	if _validate_ticket_response({"ticket": "bad"}):
		return false
	var st := _random_state()
	if st.length() < 24:
		return false
	var location := PackedStringArray(["Location: https://github.com/gogoneriel/liber-mmo/releases/download/desktop-1/liber-mmo_windows.zip"])
	if _redirect_target(307, location) != "https://github.com/gogoneriel/liber-mmo/releases/download/desktop-1/liber-mmo_windows.zip":
		return false
	if not _redirect_target(200, location).is_empty():
		return false
	if _extract_allowed("../evil.txt") or _extract_allowed("game/../../evil.txt"):
		return false
	if _extract_allowed("LiberEther.exe") or _extract_allowed("LiberEther.app/Contents/Info.plist"):
		return false
	if not _extract_allowed("build.txt") or not _extract_allowed("game/nested/ok.txt"):
		return false
	var root := "/tmp/liber-launcher-selftest"
	_wipe_dir(root)
	DirAccess.make_dir_recursive_absolute(root.path_join("game"))
	_write_text(root.path_join("LiberEther.exe"), "LAUNCHER")
	_write_text(root.path_join("game/liber-mmo_windows.exe"), "OLD")
	var zip_path := root.path_join("sample.zip")
	if not _pack_sample(zip_path):
		return false
	if not _install_zip_reader(zip_path, root):
		return false
	if _read_text(root.path_join("build.txt")) != "2":
		return false
	if _read_text(root.path_join("game/liber-mmo_windows.exe")) != "NEWGAME":
		return false
	if _read_text(root.path_join("game/nested/ok.txt")) != "ok":
		return false
	if _read_text(root.path_join("LiberEther.exe")) != "LAUNCHER":
		return false
	if FileAccess.file_exists(root.path_join("LiberEther.app/Contents/Info.plist")):
		return false
	var mac_root := root.path_join("mac")
	DirAccess.make_dir_recursive_absolute(mac_root)
	_write_text(mac_root.path_join("keep.txt"), "stay")
	if not _install_zip_unzip(zip_path, mac_root):
		return false
	if _read_text(mac_root.path_join("build.txt")) != "2":
		return false
	if _read_text(mac_root.path_join("game/LiberEtherGame.app/Contents/Info.plist")) != "game":
		return false
	if FileAccess.file_exists(mac_root.path_join("LiberEther.app/Contents/Info.plist")):
		return false
	if FileAccess.file_exists(mac_root.path_join("LiberEther.exe")):
		return false
	if _read_text(mac_root.path_join("keep.txt")) != "stay":
		return false
	_wipe_dir(root)
	return true


func _pack_sample(zip_path: String) -> bool:
	var packer := ZIPPacker.new()
	if packer.open(zip_path) != OK:
		return false
	_pack_file(packer, "LiberEther.exe", "NEWLAUNCHER")
	_pack_file(packer, "LiberEther.app/Contents/Info.plist", "launcher-app")
	_pack_file(packer, "build.txt", "2")
	_pack_file(packer, "game/liber-mmo_windows.exe", "NEWGAME")
	_pack_file(packer, "game/nested/ok.txt", "ok")
	_pack_file(packer, "game/LiberEtherGame.app/Contents/Info.plist", "game")
	packer.close()
	return true


func _pack_file(packer: ZIPPacker, path: String, text: String) -> void:
	packer.start_file(path)
	packer.write_file(text.to_utf8_buffer())
	packer.close_file()


func _write_text(path: String, text: String) -> void:
	var parent := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _wipe_dir(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		OS.execute("/usr/bin/rm", ["-rf", path])
