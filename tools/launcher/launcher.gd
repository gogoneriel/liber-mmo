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
## Same code as Game.UPDATE_EXIT. The game quits with it from "Atualizar agora".
const UPDATE_EXIT := 86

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
## Queued file entries from version.json windows_files / mac_files.
var _file_queue: Array = []
var _file_index := 0
var _file_dest := ""
var _file_tmp := ""
var _file_expected_sha := ""
var _file_expected_size := -1
var _update_mode := "" ## "zip" | "files"

var _loopback: TCPServer
var _loopback_port := 0
var _auth_state := ""
var _waiting_callback := false
var _auth_timeout := 0.0
var _auth_ticket := ""
var _auth_server_host := ""
var _game_pid := 0
var _watching_game := false
var _one_click_update := false


func _ready() -> void:
	_build_ui()
	if "--self-test" in OS.get_cmdline_user_args():
		var ok := _self_test()
		print("launcher self-test: %s" % ("ok" if ok else "FAIL"))
		get_tree().quit(0 if ok else 1)
		return
	_ensure_http()
	# This checkout is the game. Skip the Windows/mac zip and ask for LiberPass.
	if _running_dev_checkout():
		_local_build = _read_game_build_id(_dev_game_root(ProjectSettings.globalize_path("res://")))
		_enter_auth_gate()
		return
	_local_build = _read_local_build()
	_status.text = "Verificando atualizações…"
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
	if _watching_game:
		_poll_game()
		return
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
	elif _phase == "file":
		_on_file_download(result, response_code, headers)
	elif _phase == "ticket":
		_on_ticket_response(result, response_code, body)


func _on_version(result: int, response_code: int, body: PackedByteArray) -> void:
	if _one_click_update:
		var published := ""
		if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
			var parsed_click: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed_click) == TYPE_DICTIONARY:
				_remote = parsed_click
				published = str(_remote.get("build", "")).strip_edges()
		_apply_one_click(published)
		return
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
	# Prefer per-file hashes when the manifest lists them; otherwise full zip.
	var plan := _update_plan(_install_dir(), _remote, OS.get_name())
	if str(plan.get("action", "")) == "start":
		_write_local_build(published)
		_local_build = published
		_enter_auth_gate()
		return
	if str(plan.get("action", "")) == "files":
		_file_queue = plan.get("files", []) as Array
		_begin_file_downloads()
		return
	_begin_download()


func _on_no() -> void:
	_stop_loopback()
	get_tree().quit()


func _on_yes() -> void:
	_begin_download()


func _begin_download() -> void:
	_yes.visible = false
	_no.visible = false
	_update_mode = "zip"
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


func _begin_file_downloads() -> void:
	_yes.visible = false
	_no.visible = false
	_update_mode = "files"
	_file_index = 0
	if _file_queue.is_empty():
		_finish_file_updates()
		return
	_bar.visible = true
	_bar.value = 0
	_start_next_file()


func _start_next_file() -> void:
	while _file_index < _file_queue.size():
		var entry: Variant = _file_queue[_file_index]
		if typeof(entry) != TYPE_DICTIONARY:
			_file_index += 1
			continue
		var info: Dictionary = entry
		var rel := str(info.get("path", "")).strip_edges().replace("\\", "/")
		var url := str(info.get("url", "")).strip_edges()
		var sha := str(info.get("sha256", "")).strip_edges().to_lower()
		var size := int(info.get("size", -1))
		if not _file_entry_ok(rel, url, sha):
			_fail_download()
			return
		_file_dest = _install_dir().path_join(rel)
		_file_tmp = _file_dest + ".part"
		_file_expected_sha = sha
		_file_expected_size = size
		_status.text = "Baixando… %s (%d/%d)" % [rel.get_file(), _file_index + 1, _file_queue.size()]
		_downloading = true
		_phase = "file"
		_redirects = 0
		_http.timeout = 0.0
		_http.download_file = _file_tmp
		var parent := _file_tmp.get_base_dir()
		if not DirAccess.dir_exists_absolute(parent):
			DirAccess.make_dir_recursive_absolute(parent)
		var err := _http.request(url)
		if err != OK:
			_downloading = false
			_fail_download()
		return
	_finish_file_updates()


func _on_file_download(result: int, response_code: int, headers: PackedStringArray) -> void:
	var next_url := _redirect_target(response_code, headers)
	if result == HTTPRequest.RESULT_SUCCESS and not next_url.is_empty() and _redirects < 5:
		_redirects += 1
		_delete_path(_file_tmp)
		_downloading = true
		_http.download_file = _file_tmp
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
	if not _verify_and_install_part(_file_tmp, _file_dest, _file_expected_sha, _file_expected_size):
		# Partial update failed verification — fall back to full zip once.
		_delete_path(_file_tmp)
		_file_queue.clear()
		_begin_download()
		return
	_file_index += 1
	_start_next_file()


func _finish_file_updates() -> void:
	var published := str(_remote.get("build", "")).strip_edges()
	_write_local_build(published)
	_local_build = _read_local_build()
	_bar.visible = false
	_status.text = "Atualizado."
	_after_install()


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
	_after_install()


func _fail_download() -> void:
	_delete_zip()
	_delete_path(_file_tmp)
	_downloading = false
	_bar.visible = false
	_file_queue.clear()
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
	var key := ""
	match OS.get_name():
		"macOS":
			key = "mac"
		"Windows":
			key = "windows"
		"Linux":
			key = "linux"
		_:
			return ""
	var url := str(_remote.get(key, "")).strip_edges()
	if not url.begins_with(DOWNLOAD_PREFIX):
		return ""
	return url


static func _platform_files_key(os_name: String) -> String:
	match os_name:
		"macOS":
			return "mac_files"
		"Windows":
			return "windows_files"
		"Linux":
			return "linux_files"
		_:
			return ""


## Decide start / files / zip from the remote manifest and local install tree.
## Returns { "action": "start"|"files"|"zip", "files": Array }.
static func _update_plan(install_root: String, remote: Dictionary, os_name: String) -> Dictionary:
	var key := _platform_files_key(os_name)
	if key.is_empty():
		return {"action": "zip", "files": []}
	var raw: Variant = remote.get(key, null)
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return {"action": "zip", "files": []}
	var needed: Array = []
	for item in raw as Array:
		if typeof(item) != TYPE_DICTIONARY:
			return {"action": "zip", "files": []}
		var info: Dictionary = item
		var rel := str(info.get("path", "")).strip_edges().replace("\\", "/")
		var url := str(info.get("url", "")).strip_edges()
		var sha := str(info.get("sha256", "")).strip_edges().to_lower()
		if not _file_entry_ok(rel, url, sha):
			return {"action": "zip", "files": []}
		var dest := install_root.path_join(rel)
		var size := int(info.get("size", -1))
		if _local_file_matches(dest, sha, size):
			continue
		needed.append(info)
	if needed.is_empty():
		return {"action": "start", "files": []}
	return {"action": "files", "files": needed}


static func _file_entry_ok(rel: String, url: String, sha: String) -> bool:
	if not _extract_allowed(rel):
		return false
	if url.is_empty() or not url.begins_with(DOWNLOAD_PREFIX):
		return false
	if sha.length() != 64:
		return false
	for i in sha.length():
		var c := sha.unicode_at(i)
		var ok_digit := c >= 48 and c <= 57
		var ok_hex := c >= 97 and c <= 102
		if not ok_digit and not ok_hex:
			return false
	return true


static func _local_file_matches(path: String, expected_sha: String, expected_size: int) -> bool:
	if not FileAccess.file_exists(path):
		return false
	if expected_size >= 0:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return false
		var got_size := f.get_length()
		f.close()
		if int(got_size) != expected_size:
			return false
	var got := FileAccess.get_sha256(path).to_lower()
	return got == expected_sha


static func _verify_and_install_part(tmp_path: String, dest_path: String, expected_sha: String, expected_size: int) -> bool:
	if not FileAccess.file_exists(tmp_path):
		return false
	if expected_size >= 0:
		var f := FileAccess.open(tmp_path, FileAccess.READ)
		if f == null:
			return false
		var got_size := f.get_length()
		f.close()
		if int(got_size) != expected_size:
			return false
	var got := FileAccess.get_sha256(tmp_path).to_lower()
	if got != expected_sha:
		return false
	var parent := dest_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		if DirAccess.make_dir_recursive_absolute(parent) != OK:
			return false
	if FileAccess.file_exists(dest_path):
		DirAccess.remove_absolute(dest_path)
	var renamed := DirAccess.rename_absolute(tmp_path, dest_path)
	if renamed != OK:
		# Fallback copy+delete when rename crosses volumes.
		var src := FileAccess.open(tmp_path, FileAccess.READ)
		var dst := FileAccess.open(dest_path, FileAccess.WRITE)
		if src == null or dst == null:
			if src != null:
				src.close()
			if dst != null:
				dst.close()
			return false
		dst.store_buffer(src.get_buffer(src.get_length()))
		src.close()
		dst.close()
		DirAccess.remove_absolute(tmp_path)
	if dest_path.ends_with(".x86_64"):
		_mark_executable(dest_path)
	return FileAccess.get_sha256(dest_path).to_lower() == expected_sha


static func _mark_executable(path: String) -> void:
	if OS.get_name() == "Windows":
		return
	FileAccess.set_unix_permissions(
		path,
		FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER
		| FileAccess.UNIX_READ_GROUP | FileAccess.UNIX_EXECUTE_GROUP
		| FileAccess.UNIX_READ_OTHER | FileAccess.UNIX_EXECUTE_OTHER
	)


func _read_local_build() -> String:
	var path := _install_dir().path_join("build.txt")
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path).strip_edges()


func _write_local_build(build: String) -> void:
	if build.is_empty():
		return
	_write_text(_install_dir().path_join("build.txt"), build)


func _install_dir() -> String:
	if not OS.has_feature("template"):
		return ProjectSettings.globalize_path("res://")
	var exe := OS.get_executable_path()
	if OS.get_name() == "macOS":
		return exe.get_base_dir().get_base_dir().get_base_dir().get_base_dir()
	return exe.get_base_dir()


func _game_path() -> String:
	var root := _install_dir()
	match OS.get_name():
		"macOS":
			return root.path_join("game/LiberEtherGame.app")
		"Linux":
			return root.path_join("game/liber-mmo_linux.x86_64")
		_:
			return root.path_join("game/liber-mmo_windows.exe")


func _zip_path() -> String:
	var ext := ".tar.gz" if _download_url().ends_with(".tar.gz") else ".zip"
	return _install_dir().path_join("update" + ext)


func _delete_zip() -> void:
	_delete_path(_zip_path())


func _delete_path(path: String) -> void:
	if path.is_empty():
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _ensure_http() -> void:
	if _http != null:
		return
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)


func _running_dev_checkout() -> bool:
	var game_project := _dev_game_root(ProjectSettings.globalize_path("res://")).path_join("project.godot")
	return _is_dev_checkout(OS.has_feature("template"), game_project)


func _read_game_build_id(game_root: String) -> String:
	var path := game_root.path_join("scripts/game.gd")
	if not FileAccess.file_exists(path):
		return ""
	return _parse_build_id(FileAccess.get_file_as_string(path))


func _start_dev_checkout() -> void:
	var game_root := _dev_game_root(ProjectSettings.globalize_path("res://"))
	if not FileAccess.file_exists(game_root.path_join("project.godot")):
		_status.text = "Jogo não encontrado."
		return
	_launch_and_watch(OS.get_executable_path(), _dev_launch_args(game_root))


func _start_installed_game() -> void:
	if _running_dev_checkout():
		_start_dev_checkout()
		return
	var game := _game_path()
	var ready := DirAccess.dir_exists_absolute(game) if OS.get_name() == "macOS" else FileAccess.file_exists(game)
	if not ready:
		_status.text = "Jogo não encontrado."
		return
	if OS.get_name() == "macOS":
		var mac_bin := game.path_join("Contents/MacOS/LiberEtherGame")
		if FileAccess.file_exists(mac_bin):
			_launch_and_watch(mac_bin, PackedStringArray())
			return
		# `open` returns at once, so the launcher cannot see the game's exit.
		_pass_ticket_env()
		OS.create_process("/usr/bin/open", ["-n", game])
		OS.set_environment("LIBER_AUTH_TICKET", "")
		get_tree().quit()
		return
	_launch_and_watch(game, PackedStringArray())


func _pass_ticket_env() -> void:
	# Pass the signed LiberPass ticket via child process environment ONLY (never CLI args).
	OS.set_environment("LIBER_AUTH_TICKET", _auth_ticket)
	if not _auth_server_host.is_empty():
		OS.set_environment("LIBER_MMO_SERVER_HOST", _auth_server_host)


func _launch_and_watch(path: String, args: PackedStringArray) -> void:
	_pass_ticket_env()
	var pid := OS.create_process(path, args)
	OS.set_environment("LIBER_AUTH_TICKET", "")
	if pid <= 0:
		visible = true
		get_window().show()
		_status.text = "Não foi possível abrir o jogo."
		_no.text = "Fechar"
		_no.visible = true
		return
	_game_pid = pid
	_watching_game = true
	get_window().hide()


func _poll_game() -> void:
	if _game_pid <= 0 or OS.is_process_running(_game_pid):
		return
	var code := OS.get_process_exit_code(_game_pid)
	_watching_game = false
	_game_pid = 0
	visible = true
	var window := get_window()
	window.show()
	window.grab_focus()
	if code == UPDATE_EXIT:
		_begin_one_click_update()
		return
	get_tree().quit()


func _begin_one_click_update() -> void:
	_one_click_update = true
	_login_btn.visible = false
	_yes.visible = false
	_pass_btn.visible = false
	_no.visible = false
	_bar.visible = false
	_status.text = "Atualizando…"
	_ensure_http()
	_phase = "version"
	_http.timeout = 12.0
	_http.download_file = ""
	var err := _http.request(VERSION_URL)
	if err != OK:
		_apply_one_click("")


func _apply_one_click(published: String) -> void:
	var game_build := _running_build()
	var action := _one_click_action(game_build, published, _can_download_update())
	if action == "download":
		_begin_download()
		return
	_one_click_update = false
	_status.text = "LiberPass verificado! Iniciando LiberEther…"
	_start_installed_game()


func _after_install() -> void:
	_bar.visible = false
	if not _one_click_update:
		_enter_auth_gate()
		return
	_one_click_update = false
	_status.text = "Atualizado. Iniciando LiberEther…"
	_start_installed_game()


func _running_build() -> String:
	if _running_dev_checkout():
		return _read_game_build_id(_dev_game_root(ProjectSettings.globalize_path("res://")))
	return _local_build


func _can_download_update() -> bool:
	if _running_dev_checkout():
		return false
	return not _download_url().is_empty()


## A Godot editor run of this repo: launcher lives in tools/launcher, game is two folders up.
static func _dev_game_root(launcher_res_dir: String) -> String:
	var dir := launcher_res_dir
	if dir.ends_with("/"):
		dir = dir.substr(0, dir.length() - 1)
	return dir.get_base_dir().get_base_dir()


static func _is_dev_checkout(template_export: bool, game_project_path: String) -> bool:
	if template_export or game_project_path.is_empty():
		return false
	return FileAccess.file_exists(game_project_path)


static func _dev_launch_args(game_root: String) -> PackedStringArray:
	return PackedStringArray(["--path", game_root, "--"])


static func _parse_build_id(source: String) -> String:
	var marker := "const BUILD_ID := \""
	var idx := source.find(marker)
	if idx < 0:
		return ""
	var start := idx + marker.length()
	var end := source.find("\"", start)
	if end < 0:
		return ""
	return source.substr(start, end - start).strip_edges()


## "download" when the published build is newer and this OS can install it.
## "relaunch" when this copy is already that build. Never send the player back
## through LiberPass: a new login stamps the same wallet build and loops.
static func _one_click_action(game_build: String, published: String, can_download: bool) -> String:
	if can_download and not published.is_empty() and published != game_build:
		return "download"
	return "relaunch"


static func _ticket_build(ticket: String) -> String:
	var parts := ticket.strip_edges().split(".")
	if parts.size() != 3 or parts[0] != "v1":
		return ""
	var raw := _b64url_decode(parts[1])
	if raw.is_empty():
		return ""
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""
	return str((parsed as Dictionary).get("b", "")).strip_edges()


static func _b64url_decode(text: String) -> PackedByteArray:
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
	if zip_path.ends_with(".tar.gz"):
		return _install_targz(zip_path, _install_dir())
	if OS.get_name() == "macOS":
		return _install_zip_unzip(zip_path, _install_dir())
	return _install_zip_reader(zip_path, _install_dir())


func _install_targz(archive_path: String, dest_root: String) -> bool:
	var output: Array = []
	var code := OS.execute("/usr/bin/env", [
		"tar", "-xzf", archive_path, "-C", dest_root, "build.txt", "game",
	], output, true)
	if code != 0:
		return false
	var linux_game := dest_root.path_join("game/liber-mmo_linux.x86_64")
	if FileAccess.file_exists(linux_game):
		_mark_executable(linux_game)
	return true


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


static func _extract_allowed(name: String) -> bool:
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
	if _extract_allowed("LiberEther.exe") or _extract_allowed("LiberEther.app/Contents/Info.plist") or _extract_allowed("LiberEther.x86_64") or _extract_allowed("install.sh"):
		return false
	if not _extract_allowed("build.txt") or not _extract_allowed("game/liber-mmo_linux.x86_64"):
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
	# Hash plan: missing files array → zip fallback.
	if str(_update_plan(root, {"windows_files": []}, "Windows").get("action", "")) != "zip":
		return false
	if str(_update_plan(root, {}, "Windows").get("action", "")) != "zip":
		return false
	# Matching hashes → start (no download) even when local build stamp differs.
	var game_path := root.path_join("game/liber-mmo_windows.exe")
	var game_sha := FileAccess.get_sha256(game_path).to_lower()
	var game_size := _file_size(game_path)
	var build_path := root.path_join("build.txt")
	var build_sha := FileAccess.get_sha256(build_path).to_lower()
	var build_size := _file_size(build_path)
	var manifest := {
		"build": "9",
		"windows_files": [
			{
				"path": "build.txt",
				"url": DOWNLOAD_PREFIX + "build.txt",
				"sha256": build_sha,
				"size": int(build_size),
			},
			{
				"path": "game/liber-mmo_windows.exe",
				"url": DOWNLOAD_PREFIX + "liber-mmo_windows.exe",
				"sha256": game_sha,
				"size": int(game_size),
			},
		],
	}
	var plan_ok: Dictionary = _update_plan(root, manifest, "Windows")
	if str(plan_ok.get("action", "")) != "start":
		return false
	# One mismatched file → files action with only that entry.
	_write_text(game_path, "STALE")
	var plan_need: Dictionary = _update_plan(root, manifest, "Windows")
	if str(plan_need.get("action", "")) != "files":
		return false
	var need_files: Array = plan_need.get("files", []) as Array
	if need_files.size() != 1:
		return false
	if str((need_files[0] as Dictionary).get("path", "")) != "game/liber-mmo_windows.exe":
		return false
	# Reject path traversal in file entries.
	var evil := {
		"windows_files": [{
			"path": "../evil.txt",
			"url": DOWNLOAD_PREFIX + "evil.txt",
			"sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
			"size": 1,
		}],
	}
	if str(_update_plan(root, evil, "Windows").get("action", "")) != "zip":
		return false
	# Install a .part file via hash verify.
	var part := root.path_join("game/liber-mmo_windows.exe.part")
	_write_text(part, "NEWGAME")
	var part_sha := FileAccess.get_sha256(part).to_lower()
	var part_size := _file_size(part)
	if not _verify_and_install_part(part, game_path, part_sha, part_size):
		return false
	if _read_text(game_path) != "NEWGAME":
		return false
	# Dev checkout: editor launch of the game two folders above the launcher.
	var dev_launcher := root.path_join("checkout/tools/launcher")
	var dev_game := root.path_join("checkout/project.godot")
	_write_text(dev_game, "; fake\n")
	_write_text(root.path_join("checkout/scripts/game.gd"), "const BUILD_ID := \"7\"\n")
	if _dev_game_root(dev_launcher) != root.path_join("checkout"):
		return false
	if not _is_dev_checkout(false, dev_game):
		return false
	if _is_dev_checkout(true, dev_game):
		return false
	if _is_dev_checkout(false, root.path_join("checkout/missing.godot")):
		return false
	var launch_args := _dev_launch_args(root.path_join("checkout"))
	if launch_args.size() != 3 or launch_args[0] != "--path" or launch_args[1] != root.path_join("checkout") or launch_args[2] != "--":
		return false
	if _parse_build_id(_read_text(root.path_join("checkout/scripts/game.gd"))) != "7":
		return false
	if not _parse_build_id("no build here").is_empty():
		return false
	if _one_click_action("7", "7", false) != "relaunch":
		return false
	if _one_click_action("6", "7", true) != "download":
		return false
	if _one_click_action("7", "7", true) != "relaunch":
		return false
	if _one_click_action("7", "8", false) != "relaunch":
		return false
	# Linux partial update plan + executable bit on .x86_64.
	var linux_game := root.path_join("game/liber-mmo_linux.x86_64")
	var linux_part := root.path_join("game/liber-mmo_linux.x86_64.part")
	_write_text(linux_part, "LINUXGAME")
	var linux_sha := FileAccess.get_sha256(linux_part).to_lower()
	var linux_size := _file_size(linux_part)
	var linux_manifest := {
		"linux_files": [
			{
				"path": "game/liber-mmo_linux.x86_64",
				"url": DOWNLOAD_PREFIX + "liber-mmo_linux.x86_64",
				"sha256": linux_sha,
				"size": linux_size,
			},
		],
	}
	var linux_plan_before := _update_plan(root, linux_manifest, "Linux")
	if str(linux_plan_before.get("action", "")) != "files":
		return false
	if not _verify_and_install_part(linux_part, linux_game, linux_sha, linux_size):
		return false
	var linux_plan_after := _update_plan(root, linux_manifest, "Linux")
	if str(linux_plan_after.get("action", "")) != "start":
		return false
	if OS.get_name() == "Linux":
		var perms := FileAccess.get_unix_permissions(linux_game)
		if (perms & FileAccess.UNIX_EXECUTE_OWNER) == 0:
			return false
	var sample_payload := JSON.stringify({"b": "2", "n": "Fernando"})
	var sample_b64 := Marshalls.raw_to_base64(sample_payload.to_utf8_buffer()).replace("+", "-").replace("/", "_")
	while sample_b64.ends_with("="):
		sample_b64 = sample_b64.substr(0, sample_b64.length() - 1)
	if _ticket_build("v1.%s.ab" % sample_b64) != "2":
		return false
	if not _ticket_build("nope").is_empty():
		return false
	_wipe_dir(root)
	return true


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n := int(f.get_length())
	f.close()
	return n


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
