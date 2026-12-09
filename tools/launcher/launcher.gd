extends Control
## Opens LiberEther, asks before replacing an older build, and starts the game
## only after a yes (or when nothing newer is published). Decline quits.
## This project is outside scripts/ and scenes/, so HTTP is allowed here.

const VERSION_URL := "https://wallet.liberether.com/downloads/liberether/version.json"
const DOWNLOAD_PREFIX := "https://wallet.liberether.com/downloads/liberether/"

var _http: HTTPRequest
var _status: Label
var _bar: ProgressBar
var _yes: Button
var _no: Button
var _local_build := ""
var _remote: Dictionary = {}
var _downloading := false
var _phase := ""
var _redirects := 0


func _ready() -> void:
	_build_ui()
	if "--self-test" in OS.get_cmdline_user_args():
		var ok := _self_test()
		print("launcher self-test: %s" % ("ok" if ok else "FAIL"))
		get_tree().quit(0 if ok else 1)
		return
	_local_build = _read_local_build()
	_status.text = "Verificando…"
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)
	_phase = "version"
	var err := _http.request(VERSION_URL)
	if err != OK:
		_start_installed_game()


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
	box.add_child(row)
	_yes = Button.new()
	_yes.text = "Baixar agora"
	_yes.visible = false
	_yes.pressed.connect(_on_yes)
	row.add_child(_yes)
	_no = Button.new()
	_no.text = "Não"
	_no.visible = false
	_no.pressed.connect(_on_no)
	row.add_child(_no)


func _process(_delta: float) -> void:
	if not _downloading:
		return
	var got := _http.get_downloaded_bytes()
	var total := _http.get_body_size()
	if total > 0:
		_bar.max_value = float(total)
		_bar.value = float(got)
	_status.text = "Baixando… %d MB" % int(got / 1048576)


func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if _phase == "version":
		_on_version(result, response_code, body)
	elif _phase == "download":
		_on_download(result, response_code, headers)


func _on_version(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_start_installed_game()
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_start_installed_game()
		return
	_remote = parsed
	var published := str(_remote.get("build", "")).strip_edges()
	if _action_for(_local_build, published, true) == "start":
		_start_installed_game()
		return
	_status.text = "Há uma atualização. Baixar agora?"
	_yes.visible = true
	_no.visible = true


func _on_no() -> void:
	get_tree().quit()


func _on_yes() -> void:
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
	_start_installed_game()


func _fail_download() -> void:
	_delete_zip()
	_downloading = false
	_bar.visible = false
	_status.text = "Não foi possível baixar."
	_no.text = "Fechar"
	_no.visible = true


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
	if OS.get_name() == "macOS":
		OS.create_process("/usr/bin/open", ["-n", game])
	else:
		OS.create_process(game, [])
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
	return "ask"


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
	if _action_for("1", "2", true) != "ask":
		return false
	if _action_for("", "1", true) != "ask":
		return false
	if _action_for("1", "2", false) != "start":
		return false
	if _action_for("1", "", true) != "start":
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
