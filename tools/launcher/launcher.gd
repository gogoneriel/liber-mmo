extends Control
## LiberEther Launcher — Dark Arcane Fantasy UX.
## 1. Always checks version.json FIRST and downloads only changed delta files
##    (lightweight code .pck ~8 MB while keeping the cached 1.16 GB assets pack).
## 2. Displays community patch notes ("O que construímos nesta atualização") so
##    players always see what is new while updating or signing in.
## 3. Authenticates via 1-click LiberWallet + LiberPass loopback flow and passes
##    the signed HMAC ticket + update metadata strictly via env vars (never CLI args).
## 4. Watches the game for UPDATE_EXIT (86) and CHECK_UPDATE_EXIT (87) so the
##    in-game "Verificar atualizações" button checks live & relaunches seamlessly.

const VERSION_URL := "https://wallet.liberether.com/downloads/liberether/version.json"
const DOWNLOAD_PREFIX := "https://wallet.liberether.com/downloads/liberether/"
const AUTH_PAGE_URL := "https://wallet.liberether.com/game-auth"
const TICKET_EXCHANGE_URL := "https://wallet.liberether.com/api/game/mmo-ticket"
const LIBERPASS_URL := "https://wallet.liberether.com/liberpass"
const LOOPBACK_MIN_PORT := 49152
const LOOPBACK_MAX_PORT := 60999
## Same codes as Game.UPDATE_EXIT and Game.CHECK_UPDATE_EXIT.
const UPDATE_EXIT := 86
const CHECK_UPDATE_EXIT := 87

## Palette matching MenuTheme (Dark Arcane Fantasy)
const COL_BG := Color(0.035, 0.042, 0.072, 1.0)
const COL_PANEL := Color(0.065, 0.075, 0.115, 0.96)
const COL_INNER := Color(0.048, 0.056, 0.088, 0.96)
const COL_GOLD := Color(0.98, 0.83, 0.42, 1.0)
const COL_GOLD_BRIGHT := Color(1.0, 0.93, 0.65, 1.0)
const COL_GOLD_DIM := Color(0.76, 0.62, 0.30, 0.55)
const COL_BORDER := Color(0.75, 0.80, 0.94, 0.16)
const COL_TEXT := Color(0.95, 0.95, 0.98, 1.0)
const COL_MUTED := Color(0.72, 0.76, 0.86, 1.0)
const COL_SUBTLE := Color(0.52, 0.57, 0.68, 1.0)
const COL_SUCCESS := Color(0.45, 0.92, 0.66, 1.0)
const COL_DANGER := Color(1.0, 0.48, 0.42, 1.0)

const FALLBACK_RELEASES := [
	{
		"build": "10",
		"date": "2026-12-11",
		"title": {"pt-BR": "Social, Grupos na Torre & Atualizações Rápidas", "en": "Social System, Tower Parties & Fast Patch Updates"},
		"summary": {"pt-BR": "Jogue com amigos de qualquer nação, organize até 6 heróis e receba atualizações em segundos.", "en": "Team up across nations, manage 6 heroes, and get fast patch updates."},
		"highlights": {
			"pt-BR": [
				"Amigos, grupos multi-nação na Torre Infinita e menu de clique direito no jogador",
				"Menu ESC completo, 6 personagens por conta e janelas de Mochila, Herói, Missões e Guilda",
				"Atualizações rápidas (~poucos MB) + painel de novidades direto no Launcher e no Menu",
			],
			"en": [
				"Friends, mixed-nation Infinity Tower parties, and right-click player menu",
				"Full ESC menu, 6-character roster, and Bag, Hero, Quests & Guild windows",
				"Fast lightweight code patches + community patch notes in Launcher and Main Menu",
			],
		},
	},
]

var _http: HTTPRequest
var _build_pill_lbl: Label
var _step_pills: Array = []
var _headline_lbl: Label
var _status: Label
var _progress_lbl: Label
var _bar: ProgressBar
var _yes: Button
var _login_btn: Button
var _resume_btn: Button
var _recheck_btn: Button
var _pass_btn: Button
var _no: Button
var _notes_list: VBoxContainer
var _notes_sub_lbl: Label

var _local_build := ""
var _remote: Dictionary = {}
var _remote_releases: Array = []
var _remote_checked_at := 0
var _downloading := false
var _phase := ""
var _redirects := 0
## Queued delta file entries from version.json windows_files / linux_files / mac_files.
var _file_queue: Array = []
var _file_index := 0
var _file_dest := ""
var _file_tmp := ""
var _file_expected_sha := ""
var _file_expected_size := -1
var _file_label := ""
var _file_url := ""
var _update_mode := "" ## "zip" | "files"
var _curl_thread: Thread = null
var _curl_active := false
var _curl_done := false
var _curl_exit := -1
var _curl_err := ""
var _curl_mode := "" ## "file" | "zip"
var _curl_tmp := ""
var _curl_last_reason := ""

var _loopback: TCPServer
var _loopback_port := 0
var _auth_state := ""
var _waiting_callback := false
var _auth_timeout := 0.0
var _auth_ticket := ""
var _auth_friends_claim := ""
var _auth_nfts_claim := ""
var _auth_server_host := ""
var _game_pid := 0
var _watching_game := false
var _check_context := "startup" ## "startup" | "forced_update" | "manual_check"


func _ready() -> void:
	_build_ui()
	if "--self-test" in OS.get_cmdline_user_args():
		var ok := _self_test()
		print("launcher self-test: %s" % ("ok" if ok else "FAIL"))
		get_tree().quit(0 if ok else 1)
		return
	_ensure_http()
	if _running_dev_checkout():
		_local_build = _read_game_build_id(_dev_game_root(ProjectSettings.globalize_path("res://")))
	else:
		_local_build = _read_local_build()
	_refresh_build_pill()
	_render_patch_notes(FALLBACK_RELEASES)
	_begin_version_check("startup")


func _exit_tree() -> void:
	_stop_loopback()
	if _curl_thread != null:
		if _curl_thread.is_started():
			_curl_thread.wait_to_finish()
		_curl_thread = null


## --- Dark Arcane UI ---------------------------------------------------------

static func _box(bg: Color, border: Color, radius: int = 10, bw: int = 1, px: int = 14, py: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = px
	s.content_margin_right = px
	s.content_margin_top = py
	s.content_margin_bottom = py
	return s


static func _lbl(text: String, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func _style_cta(btn: Button, accent: Color = COL_GOLD) -> void:
	var normal := _box(Color(accent.r * 0.88, accent.g * 0.72, accent.b * 0.30, 1.0), COL_GOLD_BRIGHT, 10, 2, 16, 10)
	var hover := _box(Color(accent.r, accent.g * 0.84, accent.b * 0.42, 1.0), Color.WHITE, 10, 2, 16, 10)
	var pressed := _box(Color(accent.r * 0.72, accent.g * 0.58, accent.b * 0.22, 1.0), COL_GOLD, 10, 2, 16, 10)
	var disabled := _box(Color(0.18, 0.19, 0.24, 0.75), COL_BORDER, 10, 1, 16, 10)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(0.06, 0.05, 0.04, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(0.05, 0.04, 0.03, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.05, 0.04, 0.03, 1.0))
	btn.add_theme_color_override("font_disabled_color", COL_SUBTLE)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func _style_secondary(btn: Button, accent: Color = COL_GOLD_DIM) -> void:
	var normal := _box(Color(0.095, 0.11, 0.165, 0.94), Color(accent.r, accent.g, accent.b, 0.42), 8, 1, 14, 8)
	var hover := _box(Color(0.14, 0.16, 0.23, 0.98), accent, 8, 1, 14, 8)
	var pressed := _box(Color(0.18, 0.20, 0.28, 0.98), COL_GOLD, 8, 2, 14, 8)
	var disabled := _box(Color(0.07, 0.08, 0.11, 0.65), COL_BORDER, 8, 1, 14, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", COL_SUBTLE)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = COL_BG
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var top_glow := ColorRect.new()
	top_glow.color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55)
	top_glow.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_glow.custom_minimum_size = Vector2(0, 2)
	add_child(top_glow)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 12)
	margin.add_child(shell)

	# Header bar: Brand + Build badge + 3-step indicator
	var header_panel := PanelContainer.new()
	header_panel.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_GOLD_DIM, 12, 1, 16, 10))
	shell.add_child(header_panel)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_panel.add_child(hdr_row)

	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	brand.add_child(_lbl("LIBERETHER MMO", 18, COL_GOLD_BRIGHT))
	brand.add_child(_lbl("MAGNOLIA · LAUNCHER", 10, COL_MUTED))
	hdr_row.add_child(brand)

	var build_pill := PanelContainer.new()
	build_pill.add_theme_stylebox_override("panel", _box(COL_INNER, COL_GOLD_DIM, 8, 1, 10, 4))
	_build_pill_lbl = _lbl("Build —", 11, COL_GOLD_BRIGHT)
	build_pill.add_child(_build_pill_lbl)
	hdr_row.add_child(build_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(spacer)

	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 6)
	var step_names := ["1. Atualizações", "2. LiberPass", "3. Jogar"]
	_step_pills.clear()
	for sname in step_names:
		var sp := PanelContainer.new()
		sp.add_theme_stylebox_override("panel", _box(COL_INNER, COL_BORDER, 8, 1, 10, 4))
		var sl := _lbl(sname, 11, COL_SUBTLE)
		sp.add_child(sl)
		steps_row.add_child(sp)
		_step_pills.append({"panel": sp, "label": sl, "name": sname})
	hdr_row.add_child(steps_row)

	# Main 2-column body: Left (Update & Auth actions) + Right (Community Patch Notes)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	shell.add_child(body)

	# Left card
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(330, 0)
	left_panel.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_GOLD_DIM, 14, 1, 18, 16))
	body.add_child(left_panel)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 12)
	left_panel.add_child(left_col)

	_headline_lbl = _lbl("Verificando atualizações…", 17, COL_GOLD_BRIGHT)
	_headline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(_headline_lbl)

	_status = _lbl("Conectando à LiberWallet para buscar a versão mais recente.", 13, COL_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(_status)

	_progress_lbl = _lbl("", 11, COL_GOLD)
	_progress_lbl.visible = false
	_progress_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(_progress_lbl)

	_bar = ProgressBar.new()
	_bar.visible = false
	_bar.custom_minimum_size = Vector2(0, 18)
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", _box(COL_INNER, COL_BORDER, 6, 1, 0, 0))
	_bar.add_theme_stylebox_override("fill", _box(COL_GOLD, COL_GOLD_BRIGHT, 6, 0, 0, 0))
	left_col.add_child(_bar)

	var left_spacer := Control.new()
	left_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(left_spacer)

	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 8)
	left_col.add_child(btn_col)

	_yes = Button.new()
	_yes.text = "Baixar atualização"
	_yes.visible = false
	_yes.custom_minimum_size = Vector2(0, 42)
	_yes.add_theme_font_size_override("font_size", 14)
	_style_cta(_yes)
	_yes.pressed.connect(_on_yes)
	btn_col.add_child(_yes)

	_resume_btn = Button.new()
	_resume_btn.text = "Voltar ao jogo"
	_resume_btn.visible = false
	_resume_btn.custom_minimum_size = Vector2(0, 42)
	_resume_btn.add_theme_font_size_override("font_size", 14)
	_style_cta(_resume_btn)
	_resume_btn.pressed.connect(_on_resume_game_pressed)
	btn_col.add_child(_resume_btn)

	_login_btn = Button.new()
	_login_btn.text = "Entrar com LiberWallet (LiberPass)"
	_login_btn.visible = false
	_login_btn.custom_minimum_size = Vector2(0, 44)
	_login_btn.add_theme_font_size_override("font_size", 14)
	_style_cta(_login_btn)
	_login_btn.pressed.connect(_on_login_pressed)
	btn_col.add_child(_login_btn)

	_pass_btn = Button.new()
	_pass_btn.text = "Ativar LiberPass na LiberWallet"
	_pass_btn.visible = false
	_pass_btn.custom_minimum_size = Vector2(0, 36)
	_pass_btn.add_theme_font_size_override("font_size", 12)
	_style_secondary(_pass_btn, COL_GOLD)
	_pass_btn.pressed.connect(_on_activate_pass_pressed)
	btn_col.add_child(_pass_btn)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	btn_col.add_child(bottom_row)

	_recheck_btn = Button.new()
	_recheck_btn.text = "Verificar atualizações"
	_recheck_btn.visible = false
	_recheck_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recheck_btn.custom_minimum_size = Vector2(0, 34)
	_recheck_btn.add_theme_font_size_override("font_size", 12)
	_style_secondary(_recheck_btn, COL_GOLD_DIM)
	_recheck_btn.pressed.connect(_on_recheck_pressed)
	bottom_row.add_child(_recheck_btn)

	_no = Button.new()
	_no.text = "Fechar"
	_no.visible = false
	_no.custom_minimum_size = Vector2(96, 34)
	_no.add_theme_font_size_override("font_size", 12)
	_style_secondary(_no, COL_BORDER)
	_no.pressed.connect(_on_no)
	bottom_row.add_child(_no)

	# Right card: Community Patch Notes ("Construindo juntos")
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_BORDER, 14, 1, 16, 14))
	body.add_child(right_panel)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_col)

	var notes_hdr := VBoxContainer.new()
	notes_hdr.add_theme_constant_override("separation", 2)
	notes_hdr.add_child(_lbl("Construindo LiberEther Juntos", 15, COL_GOLD_BRIGHT))
	_notes_sub_lbl = _lbl("Novidades das últimas atualizações da comunidade", 11, COL_MUTED)
	notes_hdr.add_child(_notes_sub_lbl)
	right_col.add_child(notes_hdr)

	var div := ColorRect.new()
	div.color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.22)
	div.custom_minimum_size = Vector2(0, 1)
	right_col.add_child(div)

	var notes_scroll := ScrollContainer.new()
	notes_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notes_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(notes_scroll)

	_notes_list = VBoxContainer.new()
	_notes_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes_list.add_theme_constant_override("separation", 8)
	notes_scroll.add_child(_notes_list)

	_set_step(0)


func _set_step(active_idx: int) -> void:
	for i in _step_pills.size():
		var item: Dictionary = _step_pills[i]
		var sp := item["panel"] as PanelContainer
		var sl := item["label"] as Label
		var base_name := str(item["name"])
		if i < active_idx:
			sp.add_theme_stylebox_override("panel", _box(Color(0.06, 0.20, 0.13, 0.92), COL_SUCCESS, 8, 1, 10, 4))
			sl.text = "✓ " + base_name
			sl.add_theme_color_override("font_color", COL_SUCCESS)
		elif i == active_idx:
			sp.add_theme_stylebox_override("panel", _box(Color(0.22, 0.17, 0.06, 0.95), COL_GOLD, 8, 1, 10, 4))
			sl.text = base_name
			sl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		else:
			sp.add_theme_stylebox_override("panel", _box(COL_INNER, COL_BORDER, 8, 1, 10, 4))
			sl.text = base_name
			sl.add_theme_color_override("font_color", COL_SUBTLE)


func _refresh_build_pill() -> void:
	if _build_pill_lbl == null:
		return
	var b := _running_build()
	_build_pill_lbl.text = ("Build %s" % b) if not b.is_empty() else "Novo"


func _render_patch_notes(releases: Array) -> void:
	if _notes_list == null:
		return
	for child in _notes_list.get_children():
		child.queue_free()
	var list := releases if not releases.is_empty() else FALLBACK_RELEASES
	var local_b := _running_build()
	for idx in mini(list.size(), 4):
		var raw: Variant = list[idx]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var rel: Dictionary = raw
		var b := str(rel.get("build", "")).strip_edges()
		var date_s := str(rel.get("date", "")).strip_edges()
		var title_s := _pick_pt_en(rel.get("title", "Build %s" % b))
		var summary_s := _pick_pt_en(rel.get("summary", ""))
		var bullets := _pick_pt_en_list(rel.get("highlights", []))
		var is_newest := idx == 0

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _box(
			Color(0.088, 0.10, 0.15, 0.96) if is_newest else COL_INNER,
			COL_GOLD_DIM if is_newest else COL_BORDER,
			10,
			1,
			12,
			10
		))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 5)
		card.add_child(col)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		var b_tag := PanelContainer.new()
		b_tag.add_theme_stylebox_override("panel", _box(Color(0.16, 0.13, 0.05, 0.95), COL_GOLD_DIM, 6, 1, 7, 2))
		b_tag.add_child(_lbl("Build %s" % b, 10, COL_GOLD_BRIGHT))
		top.add_child(b_tag)
		if not local_b.is_empty() and b == local_b:
			var cur := PanelContainer.new()
			cur.add_theme_stylebox_override("panel", _box(Color(0.06, 0.20, 0.13, 0.95), COL_SUCCESS, 6, 1, 6, 2))
			cur.add_child(_lbl("ATUAL", 9, COL_SUCCESS))
			top.add_child(cur)
		elif _is_newer_build(local_b, b):
			var nw := PanelContainer.new()
			nw.add_theme_stylebox_override("panel", _box(Color(0.28, 0.20, 0.04, 0.98), COL_GOLD, 6, 1, 6, 2))
			nw.add_child(_lbl("NOVA", 9, COL_GOLD_BRIGHT))
			top.add_child(nw)
		var t_lbl := _lbl(title_s, 13, COL_TEXT)
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top.add_child(t_lbl)
		if not date_s.is_empty():
			top.add_child(_lbl(date_s, 10, COL_SUBTLE))
		col.add_child(top)

		if not summary_s.is_empty():
			var s_lbl := _lbl(summary_s, 11, COL_MUTED)
			s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(s_lbl)

		for h in bullets:
			var brow := HBoxContainer.new()
			brow.add_theme_constant_override("separation", 6)
			var dot := _lbl("◆", 9, COL_GOLD)
			dot.custom_minimum_size = Vector2(10, 0)
			brow.add_child(dot)
			var bl := _lbl(str(h), 11, COL_TEXT)
			bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			brow.add_child(bl)
			col.add_child(brow)

		_notes_list.add_child(card)


static func _pick_pt_en(val: Variant) -> String:
	if typeof(val) == TYPE_STRING:
		return str(val).strip_edges()
	if typeof(val) != TYPE_DICTIONARY:
		return ""
	var d: Dictionary = val
	if d.has("pt-BR") and not str(d["pt-BR"]).strip_edges().is_empty():
		return str(d["pt-BR"]).strip_edges()
	if d.has("en") and not str(d["en"]).strip_edges().is_empty():
		return str(d["en"]).strip_edges()
	for k in d.keys():
		var s := str(d[k]).strip_edges()
		if not s.is_empty():
			return s
	return ""


static func _pick_pt_en_list(val: Variant) -> Array:
	var out: Array = []
	if typeof(val) == TYPE_ARRAY:
		for x in val as Array:
			var s := str(x).strip_edges()
			if not s.is_empty():
				out.append(s)
		return out
	if typeof(val) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = val
	var raw: Variant = d.get("pt-BR", d.get("en", []))
	if typeof(raw) == TYPE_ARRAY:
		for x in raw as Array:
			var s := str(x).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


static func _extract_releases(remote: Dictionary) -> Array:
	var raw: Variant = remote.get("releases", null)
	if typeof(raw) == TYPE_ARRAY and not (raw as Array).is_empty():
		return (raw as Array).duplicate(true)
	return FALLBACK_RELEASES.duplicate(true)


static func _is_newer_build(local_build: String, remote_build: String) -> bool:
	var loc := local_build.strip_edges()
	var rem := remote_build.strip_edges()
	if rem.is_empty():
		return false
	if loc.is_empty():
		return true
	if loc.is_valid_int() and rem.is_valid_int():
		return int(rem) > int(loc)
	return rem != loc


## --- Step 1: Always Check Updates First -------------------------------------

func _begin_version_check(context: String) -> void:
	_check_context = context
	_stop_loopback()
	_set_step(0)
	_yes.visible = false
	_login_btn.visible = false
	_resume_btn.visible = false
	_pass_btn.visible = false
	_recheck_btn.visible = false
	_no.visible = false
	_bar.visible = false
	_progress_lbl.visible = false
	_headline_lbl.text = "Verificando atualizações…"
	_status.text = "Buscando a versão mais recente na LiberWallet."
	_ensure_http()
	_phase = "version"
	_http.timeout = 12.0
	_http.download_file = ""
	var url := "%s?t=%d" % [VERSION_URL, int(Time.get_unix_time_from_system())]
	var err := _http.request(url)
	if err != OK:
		_on_version_check_failed()


func _process(delta: float) -> void:
	if _watching_game:
		_poll_game()
		return
	if _curl_active:
		if _curl_done:
			_finish_curl_download()
			return
		var got_c := _file_size(_curl_tmp) if FileAccess.file_exists(_curl_tmp) else 0
		var total_c := _file_expected_size if _curl_mode == "file" else -1
		if total_c > 0:
			_bar.max_value = float(total_c)
			_bar.value = float(mini(got_c, total_c))
			var pct_c := clampi(int(round(100.0 * float(got_c) / float(total_c))), 0, 100)
			_progress_lbl.text = "%s (%d/%d)  ·  %.1f / %.1f MB  (%d%%) · modo compatível" % [
				_file_label, _file_index + 1, _file_queue.size(),
				float(got_c) / 1048576.0, float(total_c) / 1048576.0, pct_c
			]
		else:
			_progress_lbl.text = "Baixando (modo compatível)… %.1f MB" % (float(maxi(0, got_c)) / 1048576.0)
		return
	if _downloading:
		var got := _http.get_downloaded_bytes()
		var total := _http.get_body_size()
		if total <= 0 and _file_expected_size > 0 and _update_mode == "files":
			total = _file_expected_size
		if total > 0:
			_bar.max_value = float(total)
			_bar.value = float(got)
			var pct := clampi(int(round(100.0 * float(got) / float(total))), 0, 100)
			if _update_mode == "files":
				_progress_lbl.text = "%s (%d/%d)  ·  %.1f / %.1f MB  (%d%%)" % [
					_file_label, _file_index + 1, _file_queue.size(),
					float(got) / 1048576.0, float(total) / 1048576.0, pct
				]
			else:
				_progress_lbl.text = "%.1f / %.1f MB  (%d%%)" % [
					float(got) / 1048576.0, float(total) / 1048576.0, pct
				]
		else:
			_progress_lbl.text = "Baixando… %.1f MB" % (float(got) / 1048576.0)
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


func _on_version_check_failed() -> void:
	if _check_context == "manual_check" and _ticket_still_valid(_auth_ticket):
		_show_up_to_date_resume("Não foi possível consultar a LiberWallet agora. Você pode voltar ao jogo normalmente.")
		return
	if _check_context == "forced_update" and _ticket_still_valid(_auth_ticket):
		_start_installed_game()
		return
	_enter_auth_gate("Sem resposta do servidor de atualizações. Você ainda pode entrar com seu LiberPass.")


func _on_version(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_on_version_check_failed()
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_on_version_check_failed()
		return
	_remote = parsed
	_remote_checked_at = int(Time.get_unix_time_from_system())
	_remote_releases = _extract_releases(_remote)
	_render_patch_notes(_remote_releases)
	var published := str(_remote.get("build", "")).strip_edges()

	# Dev checkout never overwrites git files, but still shows live patch notes.
	if _running_dev_checkout():
		if _check_context == "manual_check" and _ticket_still_valid(_auth_ticket):
			_show_up_to_date_resume("Ambiente de desenvolvimento (Build %s · Publicada: %s)." % [_running_build(), published])
			return
		if _check_context == "forced_update" and _ticket_still_valid(_auth_ticket):
			_start_installed_game()
			return
		_enter_auth_gate("Checkout local (Build %s). Entre com seu LiberPass para jogar." % _running_build())
		return

	# Check whether local files match the published manifest (fast delta check).
	var need_update := _action_for(_local_build, published, true) == "download"
	if not need_update and _check_context == "forced_update":
		# Even if build.txt matched, verify hashes when server rejected our build.
		var verify_plan := _update_plan(_install_dir(), _remote, OS.get_name())
		if str(verify_plan.get("action", "")) != "start":
			need_update = true

	if not need_update:
		if _check_context == "manual_check" and _ticket_still_valid(_auth_ticket):
			_show_up_to_date_resume("Você já está na versão mais recente (Build %s)!" % _running_build())
			return
		if _check_context == "forced_update":
			# The server refused this build but nothing newer is published: say so
			# instead of relaunching into the same "update the game" message.
			_show_server_build_mismatch(published)
			return
		_enter_auth_gate("Seu jogo está atualizado (Build %s). Entre com seu LiberPass para jogar." % _running_build())
		return

	# Prefer fast per-file SHA-256 delta plan (only downloads ~8 MB code .pck on code updates).
	var plan := _update_plan(_install_dir(), _remote, OS.get_name())
	var plan_action := str(plan.get("action", ""))
	if plan_action == "start":
		_write_local_build(published)
		_local_build = published
		_refresh_build_pill()
		_render_patch_notes(_remote_releases)
		if _check_context == "manual_check" and _ticket_still_valid(_auth_ticket):
			_show_up_to_date_resume("Você já está na versão mais recente (Build %s)!" % _local_build)
			return
		if _check_context == "forced_update":
			_show_server_build_mismatch(published)
			return
		_enter_auth_gate("Seu jogo está atualizado (Build %s). Entre com seu LiberPass para jogar." % _local_build)
		return

	_headline_lbl.text = "Atualizando para a Build %s" % published
	if plan_action == "files":
		_file_queue = plan.get("files", []) as Array
		var total_mb := _queue_total_mb(_file_queue)
		_status.text = "Baixando apenas os arquivos alterados (%.1f MB) — confira as novidades ao lado!" % total_mb
		call_deferred("_begin_file_downloads")
		return

	_status.text = "Baixando o pacote completo da Build %s — confira as novidades ao lado!" % published
	call_deferred("_begin_download")


static func _queue_total_mb(queue: Array) -> float:
	var total := 0
	for item in queue:
		if typeof(item) == TYPE_DICTIONARY:
			var sz := int((item as Dictionary).get("size", 0))
			if sz > 0:
				total += sz
	return float(total) / 1048576.0


func _show_up_to_date_resume(message: String) -> void:
	_set_step(2)
	_bar.visible = false
	_progress_lbl.visible = false
	_yes.visible = false
	_login_btn.visible = false
	_pass_btn.visible = false
	_headline_lbl.text = "Tudo atualizado!"
	_status.text = message
	_resume_btn.visible = true
	_recheck_btn.visible = true
	_no.text = "Fechar"
	_no.visible = true


## The server rejected this build and the CDN has nothing newer for it.
func _show_server_build_mismatch(published: String) -> void:
	_show_up_to_date_resume(
		"O servidor ainda não aceita esta versão. Seu jogo: Build %s · Publicada: Build %s. Aguarde alguns minutos e toque em Verificar de novo." % [_running_build(), published])
	_headline_lbl.text = "Versão em publicação"


func _on_resume_game_pressed() -> void:
	if _ticket_still_valid(_auth_ticket):
		_start_installed_game()
	else:
		_enter_auth_gate("Sua sessão LiberPass expirou. Entre novamente em 1 clique.")


func _on_recheck_pressed() -> void:
	_begin_version_check("manual_check" if _ticket_still_valid(_auth_ticket) else "startup")


func _on_no() -> void:
	_stop_loopback()
	get_tree().quit()


func _on_yes() -> void:
	_begin_version_check(_check_context)


func _begin_download() -> void:
	_yes.visible = false
	_no.visible = false
	_resume_btn.visible = false
	_recheck_btn.visible = false
	if not _is_dir_writable(_install_dir()):
		_fail_download("Sem permissão de escrita na pasta do jogo (%s). Extraia o ZIP para uma pasta simples como C:\\LiberEther e abra novamente." % _install_dir())
		return
	_update_mode = "zip"
	var url := _download_url()
	if url.is_empty():
		_fail_download("URL de download indisponível para este sistema.")
		return
	_bar.visible = true
	_bar.value = 0
	_progress_lbl.visible = true
	_progress_lbl.text = "Conectando ao download…"
	_downloading = true
	_phase = "download"
	_redirects = 0
	_http.timeout = 0.0
	_http.download_file = _zip_path()
	var err := _http.request(url, _request_headers())
	if err != OK:
		_downloading = false
		_start_curl_fallback("zip", url, _zip_path(), "HTTPRequest.request erro %d" % err)


func _begin_file_downloads() -> void:
	_yes.visible = false
	_no.visible = false
	_resume_btn.visible = false
	_recheck_btn.visible = false
	if not _is_dir_writable(_install_dir()):
		_fail_download("Sem permissão de escrita na pasta do jogo (%s). Extraia o ZIP para uma pasta simples como C:\\LiberEther e abra novamente." % _install_dir())
		return
	_update_mode = "files"
	_file_index = 0
	if _file_queue.is_empty():
		_finish_file_updates()
		return
	_bar.visible = true
	_bar.value = 0
	_progress_lbl.visible = true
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
			_fail_download("Entrada de manifesto inválida para %s." % rel)
			return
		_file_dest = _install_dir().path_join(rel)
		_file_tmp = _file_dest + ".part"
		_file_expected_sha = sha
		_file_expected_size = size
		_file_label = rel.get_file()
		_file_url = url
		_progress_lbl.text = "%s (%d/%d)…" % [_file_label, _file_index + 1, _file_queue.size()]
		_downloading = true
		_phase = "file"
		_redirects = 0
		_http.timeout = 0.0
		_http.download_file = _file_tmp
		var parent := _file_tmp.get_base_dir()
		if not DirAccess.dir_exists_absolute(parent):
			var mk := DirAccess.make_dir_recursive_absolute(parent)
			if mk != OK:
				_downloading = false
				_fail_download("Não foi possível criar a pasta %s (erro %d). Extraia o jogo em C:\\LiberEther." % [parent, mk])
				return
		var err := _http.request(url, _request_headers())
		if err != OK:
			_downloading = false
			_start_curl_fallback("file", url, _file_tmp, "HTTPRequest.request erro %d" % err)
		return
	_finish_file_updates()


func _on_file_download(result: int, response_code: int, headers: PackedStringArray) -> void:
	var next_url := _redirect_target(response_code, headers)
	if result == HTTPRequest.RESULT_SUCCESS and not next_url.is_empty() and _redirects < 5:
		_redirects += 1
		_delete_path(_file_tmp)
		_downloading = true
		_http.download_file = _file_tmp
		var err := _http.request(next_url, _request_headers())
		if err != OK:
			_downloading = false
			_start_curl_fallback("file", _file_url, _file_tmp, "Redirect erro %d" % err)
		return
	_downloading = false
	_http.download_file = ""
	_redirects = 0
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var reason := "%s / HTTP %d (%s)" % [_http_result_name(result), response_code, _file_label]
		_log("HTTPRequest file failed: " + reason + " -> trying curl fallback")
		_start_curl_fallback("file", _file_url, _file_tmp, reason)
		return
	_install_downloaded_file_part()


func _install_downloaded_file_part() -> void:
	if not _verify_and_install_part(_file_tmp, _file_dest, _file_expected_sha, _file_expected_size):
		_log("verify_and_install_part failed for %s -> falling back to full zip" % _file_label)
		_delete_path(_file_tmp)
		_file_queue.clear()
		call_deferred("_begin_download")
		return
	_file_index += 1
	call_deferred("_start_next_file")


func _finish_file_updates() -> void:
	var published := str(_remote.get("build", "")).strip_edges()
	_write_local_build(published)
	_local_build = _read_local_build()
	_refresh_build_pill()
	_render_patch_notes(_remote_releases)
	_bar.visible = false
	_progress_lbl.visible = false
	_after_install()


func _on_download(result: int, response_code: int, headers: PackedStringArray) -> void:
	var next_url := _redirect_target(response_code, headers)
	if result == HTTPRequest.RESULT_SUCCESS and not next_url.is_empty() and _redirects < 5:
		_redirects += 1
		_delete_zip()
		_downloading = true
		_http.download_file = _zip_path()
		var err := _http.request(next_url, _request_headers())
		if err != OK:
			_downloading = false
			_start_curl_fallback("zip", _download_url(), _zip_path(), "Redirect erro %d" % err)
		return
	_downloading = false
	_http.download_file = ""
	_redirects = 0
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var reason := "%s / HTTP %d (pacote completo)" % [_http_result_name(result), response_code]
		_log("HTTPRequest zip failed: " + reason + " -> trying curl fallback")
		_start_curl_fallback("zip", _download_url(), _zip_path(), reason)
		return
	_install_downloaded_zip()


func _install_downloaded_zip() -> void:
	_progress_lbl.text = "Extraindo e instalando atualização…"
	if not _install_zip(_zip_path()):
		_fail_download("Falha ao extrair a atualização. Feche o jogo no Gerenciador de Tarefas ou extraia para C:\\LiberEther.")
		return
	_delete_zip()
	_local_build = _read_local_build()
	_refresh_build_pill()
	_render_patch_notes(_remote_releases)
	_bar.visible = false
	_progress_lbl.visible = false
	_after_install()


func _start_curl_fallback(mode: String, url: String, tmp_path: String, primary_reason: String) -> void:
	var curl_bin := _curl_executable(OS.get_name())
	if curl_bin.is_empty() or url.is_empty():
		_fail_download(primary_reason)
		return
	if _curl_thread != null and _curl_thread.is_started():
		_curl_thread.wait_to_finish()
	_delete_path(tmp_path)
	_curl_mode = mode
	_curl_tmp = tmp_path
	_curl_last_reason = primary_reason
	_curl_done = false
	_curl_exit = -1
	_curl_err = ""
	_curl_active = true
	_bar.visible = true
	_progress_lbl.visible = true
	_progress_lbl.text = "Tentando modo compatível (Windows/TLS)…"
	var args := _curl_args(OS.get_name(), url, tmp_path)
	_curl_thread = Thread.new()
	var start_err := _curl_thread.start(_run_curl_worker.bind(curl_bin, args))
	if start_err != OK:
		_curl_active = false
		_fail_download(primary_reason + " · fallback thread erro %d" % start_err)


func _run_curl_worker(curl_bin: String, args: PackedStringArray) -> void:
	var output: Array = []
	var code := OS.execute(curl_bin, args, output, true)
	var snippet := ""
	if not output.is_empty():
		snippet = str(output[0]).strip_edges().replace("\r", " ").replace("\n", " ").substr(0, 180)
	_curl_exit = code
	_curl_err = snippet
	_curl_done = true


func _finish_curl_download() -> void:
	_curl_active = false
	if _curl_thread != null:
		if _curl_thread.is_started():
			_curl_thread.wait_to_finish()
		_curl_thread = null
	if _curl_exit != 0 or not FileAccess.file_exists(_curl_tmp):
		var detail := _curl_last_reason
		if _curl_exit != 0:
			detail += " · curl=%d" % _curl_exit
		if not _curl_err.is_empty():
			detail += " (%s)" % _curl_err.substr(0, 90)
		_log("curl fallback failed: " + detail)
		_fail_download(detail)
		return
	_log("curl fallback succeeded for %s" % _curl_tmp)
	if _curl_mode == "file":
		_install_downloaded_file_part()
	else:
		_install_downloaded_zip()


func _fail_download(detail: String = "") -> void:
	_delete_zip()
	_delete_path(_file_tmp)
	_downloading = false
	_curl_active = false
	_bar.visible = false
	_progress_lbl.visible = false
	_file_queue.clear()
	_headline_lbl.text = "Não foi possível baixar"
	if detail.is_empty():
		_status.text = "Verifique sua conexão e tente novamente."
	else:
		_log("FAIL: " + detail)
		_status.text = "Verifique sua conexão ou permissões da pasta.\nDetalhe: %s" % detail
	_yes.text = "Tentar novamente"
	_yes.visible = true
	_no.text = "Fechar"
	_no.visible = true


## --- Step 2: 1-Click LiberWallet + LiberPass Loopback Auth ------------------

func _enter_auth_gate(message: String = "", show_pass_cta: bool = false) -> void:
	_stop_loopback()
	_set_step(1)
	_yes.visible = false
	_resume_btn.visible = false
	_bar.visible = false
	_progress_lbl.visible = false
	_headline_lbl.text = "Entre com seu LiberPass"
	_status.text = message if not message.is_empty() else "Conecte sua LiberWallet em 1 clique para entrar no mundo de Magnolia."
	_login_btn.disabled = false
	_login_btn.visible = true
	_pass_btn.visible = show_pass_cta
	_recheck_btn.visible = true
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
	_headline_lbl.text = "Aguardando LiberWallet…"
	_status.text = "Conclua o login de 1 clique na aba do navegador para voltar automaticamente ao jogo."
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
		+ "<body style='background:#090b12;color:#f5e6c4;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;'>" \
		+ "<div style='padding:24px 32px;border:1px solid #fadb6b;border-radius:12px;background:#10131e;max-width:420px;text-align:center;'>" \
		+ "<h2>LiberEther MMO</h2><p>%s</p></div></body></html>" % message
	var payload := html.to_utf8_buffer()
	var resp := "HTTP/1.1 %d %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [
		status_code, reason, payload.size()
	]
	conn.put_data(resp.to_utf8_buffer())
	conn.put_data(payload)


func _exchange_code_for_ticket(code: String) -> void:
	_headline_lbl.text = "Validando LiberPass…"
	_status.text = "Confirmando seu passe ativo na LiberWallet."
	_phase = "ticket"
	_http.timeout = 15.0
	_http.download_file = ""
	var body := JSON.stringify({
		"code": code,
		"buildId": _running_build() if not _running_build().is_empty() else "10",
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
	var raw_fc: Variant = data.get("friends", null)
	if typeof(raw_fc) != TYPE_STRING or str(raw_fc).strip_edges().is_empty():
		raw_fc = data.get("friendsClaim", "")
	_auth_friends_claim = str(raw_fc).strip_edges() if typeof(raw_fc) == TYPE_STRING else ""
	var raw_nc: Variant = data.get("walletNfts", "")
	_auth_nfts_claim = str(raw_nc).strip_edges() if typeof(raw_nc) == TYPE_STRING else ""
	_set_step(2)
	_headline_lbl.text = "LiberPass verificado!"
	_status.text = "Iniciando LiberEther MMO…"
	_start_installed_game()


## --- Step 3: Launch & Watch Game --------------------------------------------

func _after_install() -> void:
	_bar.visible = false
	_progress_lbl.visible = false
	if _check_context != "startup" and _ticket_still_valid(_auth_ticket):
		_set_step(2)
		_headline_lbl.text = "Atualização concluída!"
		_status.text = "Build %s instalada. Voltando para o LiberEther…" % _running_build()
		_start_installed_game()
		return
	_enter_auth_gate("Atualização concluída (Build %s)! Entre com seu LiberPass para jogar." % _running_build())


func _start_dev_checkout() -> void:
	var game_root := _dev_game_root(ProjectSettings.globalize_path("res://"))
	if not FileAccess.file_exists(game_root.path_join("project.godot")):
		_headline_lbl.text = "Jogo não encontrado"
		_status.text = "Não foi possível localizar project.godot."
		return
	_launch_and_watch(OS.get_executable_path(), _dev_launch_args(game_root))


func _start_installed_game() -> void:
	if _running_dev_checkout():
		_start_dev_checkout()
		return
	var game := _game_path()
	var ready := DirAccess.dir_exists_absolute(game) if OS.get_name() == "macOS" else FileAccess.file_exists(game)
	if not ready:
		_headline_lbl.text = "Jogo não encontrado"
		_status.text = "Tente verificar atualizações novamente para restaurar os arquivos."
		_recheck_btn.visible = true
		_no.visible = true
		return
	if OS.get_name() == "macOS":
		var mac_bin := game.path_join("Contents/MacOS/LiberEtherGame")
		if FileAccess.file_exists(mac_bin):
			_launch_and_watch(mac_bin, PackedStringArray())
			return
		_pass_child_env()
		OS.create_process("/usr/bin/open", ["-n", game])
		_clear_child_env()
		get_tree().quit()
		return
	_launch_and_watch(game, PackedStringArray())


func _build_update_state_json() -> String:
	var local_b := _running_build()
	var remote_b := str(_remote.get("build", "")).strip_edges()
	var rels := _remote_releases if not _remote_releases.is_empty() else FALLBACK_RELEASES
	return JSON.stringify({
		"local_build": local_b,
		"remote_build": remote_b,
		"update_available": _is_newer_build(local_b, remote_b),
		"checked_at": _remote_checked_at,
		"releases": rels.slice(0, 6),
	})


func _pass_child_env() -> void:
	# Pass the signed LiberPass ticket & update metadata via child process env ONLY.
	OS.set_environment("LIBER_AUTH_TICKET", _auth_ticket)
	OS.set_environment("LIBER_LAUNCHER_ACTIVE", "1")
	OS.set_environment("LIBER_UPDATE_STATE", _build_update_state_json())
	if not _auth_friends_claim.is_empty():
		OS.set_environment("LIBER_WALLET_FRIENDS", _auth_friends_claim)
	if not _auth_nfts_claim.is_empty():
		OS.set_environment("LIBER_WALLET_NFTS", _auth_nfts_claim)
	if not _auth_server_host.is_empty():
		OS.set_environment("LIBER_MMO_SERVER_HOST", _auth_server_host)


func _clear_child_env() -> void:
	OS.set_environment("LIBER_AUTH_TICKET", "")
	OS.set_environment("LIBER_LAUNCHER_ACTIVE", "")
	OS.set_environment("LIBER_UPDATE_STATE", "")
	OS.set_environment("LIBER_WALLET_FRIENDS", "")
	OS.set_environment("LIBER_WALLET_NFTS", "")


func _launch_and_watch(path: String, args: PackedStringArray) -> void:
	_pass_child_env()
	var pid := OS.create_process(path, args)
	_clear_child_env()
	if pid <= 0:
		visible = true
		get_window().show()
		_headline_lbl.text = "Não foi possível abrir o jogo"
		_status.text = "Tente novamente ou verifique atualizações."
		_recheck_btn.visible = true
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
		_begin_version_check("forced_update")
		return
	if code == CHECK_UPDATE_EXIT:
		_begin_version_check("manual_check")
		return
	get_tree().quit()


## --- Crypto / Auth / Update Helpers -----------------------------------------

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


static func _ticket_payload(ticket: String) -> Dictionary:
	var parts := ticket.strip_edges().split(".")
	if parts.size() != 3 or parts[0] != "v1":
		return {}
	var raw := _b64url_decode(parts[1])
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}


static func _ticket_still_valid(ticket: String, now_unix: int = -1) -> bool:
	if ticket.is_empty():
		return false
	var payload := _ticket_payload(ticket)
	if payload.is_empty():
		return false
	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var te := int(payload.get("te", 0))
	var pe := int(payload.get("pe", 0))
	return te > now + 30 and pe > now


static func _ticket_build(ticket: String) -> String:
	return str(_ticket_payload(ticket).get("b", "")).strip_edges()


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


static func _needs_exec_bit(dest_path: String) -> bool:
	var norm := dest_path.replace("\\", "/")
	return norm.ends_with(".x86_64") or norm.contains("/Contents/MacOS/")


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
	# Retry a few times on Windows in case Defender briefly locks the new .part file.
	var moved := false
	for _attempt in range(5):
		if FileAccess.file_exists(dest_path):
			DirAccess.remove_absolute(dest_path)
		if DirAccess.rename_absolute(tmp_path, dest_path) == OK:
			moved = true
			break
		OS.delay_msec(150)
	if not moved:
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
	if _needs_exec_bit(dest_path):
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
	_http.max_redirects = 8
	_http.accept_gzip = false
	_http.use_threads = true
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)


static func _request_headers() -> PackedStringArray:
	return PackedStringArray(["User-Agent: LiberEtherLauncher/1.0"])


static func _http_result_name(result: int) -> String:
	match result:
		HTTPRequest.RESULT_SUCCESS:
			return "OK"
		HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH:
			return "CHUNKED_MISMATCH"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "CANT_CONNECT"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "CANT_RESOLVE"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "CONNECTION_ERROR"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS_HANDSHAKE_ERROR"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "NO_RESPONSE"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "BODY_LIMIT"
		HTTPRequest.RESULT_REQUEST_FAILED:
			return "REQUEST_FAILED"
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN:
			return "FILE_CANT_OPEN"
		HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return "FILE_WRITE_ERROR"
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "REDIRECT_LIMIT"
		HTTPRequest.RESULT_TIMEOUT:
			return "TIMEOUT"
		_:
			return "ERR_%d" % result


static func _is_dir_writable(dir_path: String) -> bool:
	if dir_path.is_empty():
		return false
	if not DirAccess.dir_exists_absolute(dir_path):
		if DirAccess.make_dir_recursive_absolute(dir_path) != OK:
			return false
	var probe := dir_path.path_join(".liber_write_probe.tmp")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)
	return true


static func _curl_executable(os_name: String) -> String:
	if os_name == "Windows":
		if FileAccess.file_exists("C:/Windows/System32/curl.exe"):
			return "C:/Windows/System32/curl.exe"
		return "curl.exe"
	if FileAccess.file_exists("/usr/bin/curl"):
		return "/usr/bin/curl"
	return "curl"


static func _curl_args(os_name: String, url: String, out_path: String) -> PackedStringArray:
	var args := PackedStringArray([
		"-fSL",
		"--retry", "3",
		"--retry-delay", "2",
		"--connect-timeout", "15",
		"--max-time", "900",
		"-A", "LiberEtherLauncher/1.0",
	])
	if os_name == "Windows":
		# Windows 10 Schannel often fails offline CRL revocation checks behind AV/proxies.
		args.append("--ssl-no-revoke")
	args.append("-o")
	args.append(out_path)
	args.append(url)
	return args


func _log(msg: String) -> void:
	var line := "[%s] %s\n" % [Time.get_datetime_string_from_system(true), msg]
	print("launcher: " + msg)
	var f := FileAccess.open("user://launcher.log", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open("user://launcher.log", FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_string(line)
		f.close()


func _running_dev_checkout() -> bool:
	var game_project := _dev_game_root(ProjectSettings.globalize_path("res://")).path_join("project.godot")
	return _is_dev_checkout(OS.has_feature("template"), game_project)


func _read_game_build_id(game_root: String) -> String:
	var path := game_root.path_join("scripts/game.gd")
	if not FileAccess.file_exists(path):
		return ""
	return _parse_build_id(FileAccess.get_file_as_string(path))


func _running_build() -> String:
	if _running_dev_checkout():
		return _read_game_build_id(_dev_game_root(ProjectSettings.globalize_path("res://")))
	return _local_build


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


static func _one_click_action(game_build: String, published: String, can_download: bool) -> String:
	if can_download and not published.is_empty() and published != game_build:
		return "download"
	return "relaunch"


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


## --- Self-Tests -------------------------------------------------------------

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
	if not _extract_allowed("game/liber-mmo_assets.pck") or not _extract_allowed("game/LiberEtherGame.app/Contents/Resources/liber-mmo_assets.pck"):
		return false
	if not _needs_exec_bit("game/liber-mmo_linux.x86_64") or not _needs_exec_bit("game/LiberEtherGame.app/Contents/MacOS/LiberEtherGame"):
		return false
	if _needs_exec_bit("game/liber-mmo_assets.pck"):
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

	# Hash delta plan: split code pck changes while cached assets pck stays untouched.
	var assets_path := root.path_join("game/liber-mmo_assets.pck")
	var code_path := root.path_join("game/liber-mmo_windows.pck")
	_write_text(assets_path, "HEAVY_ASSETS_UNCHANGED")
	_write_text(code_path, "OLD_CODE_PCK")
	var assets_sha := FileAccess.get_sha256(assets_path).to_lower()
	var assets_sz := _file_size(assets_path)
	var exe_path := root.path_join("game/liber-mmo_windows.exe")
	var exe_sha := FileAccess.get_sha256(exe_path).to_lower()
	var exe_sz := _file_size(exe_path)
	var split_manifest := {
		"build": "10",
		"windows_files": [
			{"path": "game/liber-mmo_windows.exe", "url": DOWNLOAD_PREFIX + "liber-mmo_windows.exe", "sha256": exe_sha, "size": exe_sz},
			{"path": "game/liber-mmo_assets.pck", "url": DOWNLOAD_PREFIX + "liber-mmo_assets.pck", "sha256": assets_sha, "size": assets_sz},
			{"path": "game/liber-mmo_windows.pck", "url": DOWNLOAD_PREFIX + "liber-mmo_windows.pck", "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "size": 99},
		],
	}
	var split_plan := _update_plan(root, split_manifest, "Windows")
	if str(split_plan.get("action", "")) != "files":
		return false
	var need_split: Array = split_plan.get("files", []) as Array
	if need_split.size() != 1 or str((need_split[0] as Dictionary).get("path", "")) != "game/liber-mmo_windows.pck":
		return false

	# Ticket validity & update state JSON handoff.
	var valid_payload := JSON.stringify({"b": "10", "n": "Hero", "te": 2000, "pe": 3000})
	var valid_b64 := Marshalls.raw_to_base64(valid_payload.to_utf8_buffer()).replace("+", "-").replace("/", "_")
	while valid_b64.ends_with("="):
		valid_b64 = valid_b64.substr(0, valid_b64.length() - 1)
	var sample_ticket := "v1.%s.sig" % valid_b64
	if not _ticket_still_valid(sample_ticket, 1000):
		return false
	if _ticket_still_valid(sample_ticket, 1980):
		return false
	if _ticket_build(sample_ticket) != "10":
		return false
	if _extract_releases({}).is_empty():
		return false
	if not _is_newer_build("9", "10") or _is_newer_build("10", "10"):
		return false
	_remote = {"build": "10", "releases": FALLBACK_RELEASES}
	_remote_releases = _extract_releases(_remote)
	var state_str := _build_update_state_json()
	var parsed_state: Variant = JSON.parse_string(state_str)
	if typeof(parsed_state) != TYPE_DICTIONARY or str((parsed_state as Dictionary).get("remote_build", "")) != "10":
		return false

	# Linux partial install + exec bit.
	var linux_game := root.path_join("game/liber-mmo_linux.x86_64")
	var linux_part := root.path_join("game/liber-mmo_linux.x86_64.part")
	_write_text(linux_part, "LINUXGAME")
	var linux_sha := FileAccess.get_sha256(linux_part).to_lower()
	var linux_size := _file_size(linux_part)
	if not _verify_and_install_part(linux_part, linux_game, linux_sha, linux_size):
		return false
	if OS.get_name() == "Linux":
		var perms := FileAccess.get_unix_permissions(linux_game)
		if (perms & FileAccess.UNIX_EXECUTE_OWNER) == 0:
			return false

	# Windows fallback helpers & writable-dir probe.
	if not _is_dir_writable(root):
		return false
	if _http_result_name(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR) != "TLS_HANDSHAKE_ERROR":
		return false
	var win_args := _curl_args("Windows", DOWNLOAD_PREFIX + "build.txt", root.path_join("build.txt.part"))
	if not ("--ssl-no-revoke" in win_args) or not ("-fSL" in win_args):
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
