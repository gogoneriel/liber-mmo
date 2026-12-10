extends Control
## 1v1 PvP Duel UI + Mestre da Arena leaderboard modal for the Castle Main Square.
## Handles challenge wager modal, incoming duel accept/decline toast,
## 3-2-1 countdown overlay, ring-out warning, and session 1v1 rankings.

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT

var _backdrop: ColorRect
var _modal: PanelContainer
var _modal_title: Label
var _modal_sub: Label
var _modal_body: VBoxContainer
var _modal_hint: Label
var _modal_kind := "" # "challenge" | "arena"
var _challenge_target_id := 0
var _wager_spin: SpinBox

var _invite_card: PanelContainer
var _invite_lbl: Label
var _invite_challenger_id := 0

var _hud_card: PanelContainer
var _hud_lbl: Label
var _countdown_lbl: Label
var _ring_warn_lbl: Label


func _ready() -> void:
	add_to_group("duel_ui")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_modal()
	_build_invite_card()
	_build_active_overlay()
	if Game.has_signal("duel_state_changed") and not Game.duel_state_changed.is_connected(_refresh_state):
		Game.duel_state_changed.connect(_refresh_state)
	if Game.has_signal("duel_invite_received") and not Game.duel_invite_received.is_connected(_on_invite_received):
		Game.duel_invite_received.connect(_on_invite_received)
	if Game.has_signal("duel_feedback") and not Game.duel_feedback.is_connected(_on_feedback):
		Game.duel_feedback.connect(_on_feedback)
	_refresh_state()


func _exit_tree() -> void:
	if not _modal_kind.is_empty():
		Game.ui_modal_open = false


func _build_modal() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.045, 0.62)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)

	_modal = PanelContainer.new()
	_modal.visible = false
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.055, 0.062, 0.098, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.82),
		14, 2, 22, 18
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.7)
	frame.shadow_size = 24
	frame.shadow_offset = Vector2(0, 8)
	_modal.add_theme_stylebox_override("panel", frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.add_theme_constant_override("separation", 2)
	_modal_title = Label.new()
	_modal_title.add_theme_font_size_override("font_size", 21)
	_modal_title.add_theme_color_override("font_color", GOLD_BRIGHT)
	tcol.add_child(_modal_title)
	_modal_sub = Label.new()
	_modal_sub.add_theme_font_size_override("font_size", 12)
	_modal_sub.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	tcol.add_child(_modal_sub)
	hdr.add_child(tcol)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	x_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(x_btn, MenuTheme.TEXT_MUTED, 8, 6, 4)
	x_btn.pressed.connect(close_modal)
	hdr.add_child(x_btn)
	col.add_child(hdr)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.25)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 290)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_modal_body)
	col.add_child(scroll)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_modal_hint = Label.new()
	_modal_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_hint.add_theme_font_size_override("font_size", 12)
	_modal_hint.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	foot.add_child(_modal_hint)
	var close_btn := Button.new()
	close_btn.text = Locale.line(Game.lang, "shop_close") + " (Esc)"
	close_btn.custom_minimum_size = Vector2(124, 34)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn, GOLD, 8, 12, 5)
	close_btn.pressed.connect(close_modal)
	foot.add_child(close_btn)
	col.add_child(foot)

	_modal.add_child(col)
	add_child(_modal)


func _build_invite_card() -> void:
	_invite_card = PanelContainer.new()
	_invite_card.visible = false
	_invite_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_invite_card.add_theme_stylebox_override("panel", MenuTheme.panel_box(
		Color(0.065, 0.055, 0.095, 0.96),
		Color(0.95, 0.48, 0.16, 0.9),
		12, 2, 16, 12
	))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var hdr := Label.new()
	hdr.text = "DESAFIO DE DUELO 1x1"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", GOLD_BRIGHT)
	v.add_child(hdr)
	_invite_lbl = Label.new()
	_invite_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_invite_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_invite_lbl.add_theme_font_size_override("font_size", 14)
	_invite_lbl.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(_invite_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	var acc := Button.new()
	acc.text = "Aceitar Duelo"
	acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc.custom_minimum_size = Vector2(0, 34)
	acc.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(acc, Color(0.32, 0.88, 0.48), 8, 10, 5)
	acc.pressed.connect(func() -> void:
		var cid := _invite_challenger_id
		_invite_card.visible = false
		_invite_challenger_id = 0
		Game.send_duel_response(cid, true)
	)
	btns.add_child(acc)

	var dec := Button.new()
	dec.text = "Recusar"
	dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dec.custom_minimum_size = Vector2(0, 34)
	dec.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(dec, MenuTheme.DANGER, 8, 10, 5)
	dec.pressed.connect(func() -> void:
		var cid := _invite_challenger_id
		_invite_card.visible = false
		_invite_challenger_id = 0
		Game.send_duel_response(cid, false)
	)
	btns.add_child(dec)
	v.add_child(btns)
	_invite_card.add_child(v)
	add_child(_invite_card)


func _build_active_overlay() -> void:
	_hud_card = PanelContainer.new()
	_hud_card.visible = false
	_hud_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.08, 0.045, 0.055, 0.90),
		Color(0.95, 0.42, 0.20, 0.85),
		10, 2, 14, 8
	))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hud_lbl = Label.new()
	_hud_lbl.add_theme_font_size_override("font_size", 14)
	_hud_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	row.add_child(_hud_lbl)
	var forfeit := Button.new()
	forfeit.text = "Desistir"
	forfeit.custom_minimum_size = Vector2(82, 26)
	forfeit.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(forfeit, MenuTheme.DANGER, 6, 8, 3)
	forfeit.pressed.connect(func() -> void: Game.send_duel_forfeit())
	row.add_child(forfeit)
	_hud_card.add_child(row)
	add_child(_hud_card)

	_countdown_lbl = Label.new()
	_countdown_lbl.visible = false
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_lbl.add_theme_font_size_override("font_size", 64)
	_countdown_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	_countdown_lbl.add_theme_constant_override("outline_size", 8)
	_countdown_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.92))
	add_child(_countdown_lbl)

	_ring_warn_lbl = Label.new()
	_ring_warn_lbl.visible = false
	_ring_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ring_warn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_warn_lbl.add_theme_font_size_override("font_size", 22)
	_ring_warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.28))
	_ring_warn_lbl.add_theme_constant_override("outline_size", 5)
	_ring_warn_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	add_child(_ring_warn_lbl)


func open_challenge_dialog(target_id: int) -> void:
	if not Game.is_peacetime_castle():
		return
	_challenge_target_id = target_id
	_modal_kind = "challenge"
	_open_modal_shell()


func open_arena_board() -> void:
	if not Game.is_peacetime_castle():
		return
	_modal_kind = "arena"
	_open_modal_shell()


func _open_modal_shell() -> void:
	_backdrop.visible = true
	_modal.visible = true
	Game.ui_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_modal_hint.text = ""
	_rebuild_modal()
	_layout()


func close_modal() -> void:
	if _modal_kind.is_empty():
		return
	_modal_kind = ""
	_backdrop.visible = false
	_modal.visible = false
	Game.ui_modal_open = false


func _unhandled_input(event: InputEvent) -> void:
	if _modal_kind.is_empty():
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()


func _on_invite_received(challenger_id: int, challenger_name: String, challenger_class: String, wager: int) -> void:
	_invite_challenger_id = challenger_id
	var wager_txt := "Amistoso (0 Ouro)" if wager <= 0 else "Aposta: %d Ouro cada" % wager
	_invite_lbl.text = "%s (%s) desafiou você!\n%s" % [challenger_name, SkillData.display_name(challenger_class), wager_txt]
	_invite_card.visible = true
	_layout()


func _on_feedback(message: String) -> void:
	if not _modal_kind.is_empty():
		_modal_hint.text = message
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(message)


func _refresh_state() -> void:
	if not _modal_kind.is_empty():
		_rebuild_modal()
	var d: Dictionary = Game.c_my_duel
	if d.is_empty() or not Game.is_peacetime_castle():
		_hud_card.visible = false
		_countdown_lbl.visible = false
		_ring_warn_lbl.visible = false
		return
	var state := str(d.get("state", ""))
	var opp_name := str(d.get("opponent_name", "?"))
	var wager := int(d.get("wager", 0))
	var pot_txt := " · Pote %d Ouro" % (wager * 2) if wager > 0 else " · Amistoso"
	_hud_lbl.text = "DUELO 1x1 vs %s%s" % [opp_name, pot_txt]
	_hud_card.visible = state == "countdown" or state == "active"


func _process(_delta: float) -> void:
	if not Game.is_peacetime_castle():
		_invite_card.visible = false
		_hud_card.visible = false
		_countdown_lbl.visible = false
		_ring_warn_lbl.visible = false
		if not _modal_kind.is_empty():
			close_modal()
		return
	var d: Dictionary = Game.c_my_duel
	if not d.is_empty():
		var state := str(d.get("state", ""))
		var now := Game.clock()
		if state == "countdown":
			var rem := maxf(0.0, float(d.get("starts_at", 0.0)) - now)
			_countdown_lbl.visible = true
			_countdown_lbl.text = str(maxi(1, int(ceil(rem)))) if rem > 0.05 else "LUTEM!"
			_ring_warn_lbl.visible = false
		elif state == "active":
			var started_ago := now - float(d.get("starts_at", 0.0))
			_countdown_lbl.visible = started_ago >= 0.0 and started_ago < 0.9
			if _countdown_lbl.visible:
				_countdown_lbl.text = "LUTEM!"
			var me := _local_pawn()
			if me != null and not DuelRules.in_ring(me.position):
				_ring_warn_lbl.visible = true
				_ring_warn_lbl.text = "FORA DO RINGUE! Volte para o Ringue Leste!"
			else:
				_ring_warn_lbl.visible = false
		else:
			_countdown_lbl.visible = false
			_ring_warn_lbl.visible = false
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	if _modal.visible:
		var pw := minf(600.0, view.x - 40.0)
		var ph := minf(500.0, view.y - 80.0)
		var ps := _modal.get_combined_minimum_size()
		_modal.size = Vector2(maxf(pw, minf(ps.x, view.x - 40.0)), minf(maxf(380.0, ps.y), ph))
		_modal.position = (view - _modal.size) * 0.5
	if _invite_card.visible:
		var isz := _invite_card.get_combined_minimum_size()
		_invite_card.size = Vector2(maxf(340.0, isz.x), isz.y)
		_invite_card.position = Vector2((view.x - _invite_card.size.x) * 0.5, 118.0)
	if _hud_card.visible:
		var hsz := _hud_card.get_combined_minimum_size()
		_hud_card.size = Vector2(maxf(320.0, hsz.x), hsz.y)
		_hud_card.position = Vector2((view.x - _hud_card.size.x) * 0.5, 108.0)
	if _countdown_lbl.visible:
		_countdown_lbl.size = Vector2(360.0, 90.0)
		_countdown_lbl.position = Vector2((view.x - 360.0) * 0.5, view.y * 0.34)
	if _ring_warn_lbl.visible:
		_ring_warn_lbl.size = Vector2(520.0, 42.0)
		_ring_warn_lbl.position = Vector2((view.x - 520.0) * 0.5, view.y * 0.25)


func _rebuild_modal() -> void:
	for c in _modal_body.get_children():
		c.queue_free()
	if _modal_kind == "challenge":
		_fill_challenge()
	elif _modal_kind == "arena":
		_fill_arena_board()


func _fill_challenge() -> void:
	var target_info: Dictionary = Game.players.get(_challenge_target_id, {})
	var t_name := str(target_info.get("name", "Jogador"))
	var t_cls := SkillData.display_name(str(target_info.get("class", "paladin")))
	_modal_title.text = "Desafiar para Duelo 1x1"
	_modal_sub.text = "Oponente: %s (%s) · Ringue Leste (não-letal, termina em 1 HP)" % [t_name, t_cls]

	var rules_lbl := Label.new()
	rules_lbl.text = "Ambos os duelistas são levados ao Ringue Leste com contagem 3-2-1. Habilidades e poções funcionam normalmente. Se houver aposta em Ouro, o servidor guarda o valor de ambos e paga o dobro ao vencedor (reembolso total se a guerra iniciar)."
	rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_lbl.add_theme_font_size_override("font_size", 13)
	rules_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	_modal_body.add_child(rules_lbl)

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 10)
	var w_lbl := Label.new()
	w_lbl.text = "Aposta em Ouro (seu saldo: %d):" % Game.gold
	w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_lbl.add_theme_font_size_override("font_size", 14)
	w_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	w_row.add_child(w_lbl)

	_wager_spin = SpinBox.new()
	_wager_spin.min_value = 0
	_wager_spin.max_value = maxi(0, Game.gold)
	_wager_spin.step = 5
	_wager_spin.value = 0
	_wager_spin.custom_minimum_size = Vector2(130, 34)
	w_row.add_child(_wager_spin)
	_modal_body.add_child(w_row)

	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 8)
	for amt in [0, 25, 100, 500]:
		var pb := Button.new()
		pb.text = "Amistoso" if amt == 0 else "%d Ouro" % amt
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 32)
		pb.focus_mode = Control.FOCUS_NONE
		pb.disabled = amt > Game.gold
		MenuTheme.apply_button(pb, GOLD, 8, 8, 4)
		pb.pressed.connect(func() -> void:
			if _wager_spin != null:
				_wager_spin.value = mini(amt, Game.gold)
		)
		presets.add_child(pb)
	_modal_body.add_child(presets)

	var send_btn := Button.new()
	send_btn.text = "Enviar Desafio 1x1"
	send_btn.custom_minimum_size = Vector2(0, 42)
	send_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(send_btn, Color(0.95, 0.48, 0.16), 10, 14, 8)
	send_btn.pressed.connect(func() -> void:
		var wager := int(_wager_spin.value) if _wager_spin != null else 0
		Game.send_duel_request(_challenge_target_id, wager)
		close_modal()
	)
	_modal_body.add_child(send_btn)


func _fill_arena_board() -> void:
	_modal_title.text = "Mestre da Arena"
	_modal_sub.text = "Ringue de Duelos 1x1 · Ranking da sessão e regras"

	var info := Label.new()
	info.text = "Clique em qualquer jogador na praça para travar o alvo e use 'Duelo 1x1' na barra de ações. Lutas terminam em 1 HP (sem morte), restauram vida/mana e pagam a aposta em Ouro automaticamente."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	_modal_body.add_child(info)

	var board_card := PanelContainer.new()
	board_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.082, 0.094, 0.142, 0.96),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.30),
		10, 1, 14, 12
	))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var hdr := Label.new()
	hdr.text = "Classificação 1x1 (Sessão Atual)"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", GOLD_BRIGHT)
	v.add_child(hdr)

	var rows: Array = Game.c_duel_leaderboard
	if rows.is_empty():
		var empty := Label.new()
		empty.text = "Nenhum duelo concluído ainda. Desafie outro guerreiro!"
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		v.add_child(empty)
	else:
		for i in mini(10, rows.size()):
			var r: Dictionary = rows[i]
			var line := Label.new()
			line.text = "#%d  %s  ·  %dV / %dD  ·  +%d Ouro" % [
				i + 1,
				str(r.get("name", "?")),
				int(r.get("wins", 0)),
				int(r.get("losses", 0)),
				int(r.get("ouro_won", 0)),
			]
			line.add_theme_font_size_override("font_size", 13)
			line.add_theme_color_override("font_color", GOLD_BRIGHT if i == 0 else Color.WHITE)
			v.add_child(line)
	board_card.add_child(v)
	_modal_body.add_child(board_card)


func _local_pawn() -> CharacterBody3D:
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p != null and p.get("arm") != null:
			return p
	return null
