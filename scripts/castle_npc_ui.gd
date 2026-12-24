extends Control
## Unified Castle Main Square NPC interaction controller and lightweight modals
## for Arauto da Guerra, Guardião da Torre, and Player Inspection.
## Alquimista delegates to ShopUI; Mestre da Arena delegates to DuelUI;
## Leiloeiro delegates to AuctionUI.

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT

var _prompt_pill: PanelContainer
var _prompt_lbl: Label
var _backdrop: ColorRect
var _panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _body: VBoxContainer
var _hint_lbl: Label

var _open_kind := ""
var _open_npc_spec: Dictionary = {}
var _enlist_use_treasury := true
var _inspect_peer_id := 0
var _nearest_npc: Dictionary = {}
var _nearest_portal: Dictionary = {}
var _nearest_drop: Dictionary = {}


func _ready() -> void:
	add_to_group("castle_npc_ui")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_prompt()
	_build_modal()
	if not Game.players_changed.is_connected(_refresh_if_open):
		Game.players_changed.connect(_refresh_if_open)
	if not Game.tower_rank_changed.is_connected(_refresh_if_open):
		Game.tower_rank_changed.connect(_refresh_if_open)
	if not Game.quests_changed.is_connected(_refresh_if_open):
		Game.quests_changed.connect(_refresh_if_open)
	if not Game.wallet_changed.is_connected(_refresh_if_open):
		Game.wallet_changed.connect(_refresh_if_open)
	if Game.has_signal("castle_state_changed") and not Game.castle_state_changed.is_connected(_refresh_if_open):
		Game.castle_state_changed.connect(_refresh_if_open)
	if Game.has_signal("castle_war_state_changed") and not Game.castle_war_state_changed.is_connected(_refresh_if_open):
		Game.castle_war_state_changed.connect(_refresh_if_open)


func _exit_tree() -> void:
	if not _open_kind.is_empty():
		Game.ui_modal_open = false


func is_modal_open() -> bool:
	return not _open_kind.is_empty()


func _build_prompt() -> void:
	_prompt_pill = PanelContainer.new()
	_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.07, 0.11, 0.92),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.78),
		12, 2, 18, 8
	))
	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 15)
	_prompt_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.add_child(_prompt_lbl)
	_prompt_pill.visible = false
	add_child(_prompt_pill)


func _build_modal() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.045, 0.62)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.055, 0.062, 0.098, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.80),
		14, 2, 22, 18
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.7)
	frame.shadow_size = 24
	frame.shadow_offset = Vector2(0, 8)
	_panel.add_theme_stylebox_override("panel", frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.add_theme_constant_override("separation", 2)
	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	tcol.add_child(_title_lbl)
	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	tcol.add_child(_sub_lbl)
	hdr.add_child(tcol)

	var close_x := Button.new()
	close_x.text = "✕"
	close_x.custom_minimum_size = Vector2(34, 34)
	close_x.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_x, MenuTheme.TEXT_MUTED, 8, 6, 4)
	close_x.pressed.connect(close_modal)
	hdr.add_child(close_x)
	col.add_child(hdr)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.25)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	col.add_child(scroll)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_hint_lbl = Label.new()
	_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	foot.add_child(_hint_lbl)
	var close_btn := Button.new()
	close_btn.text = Locale.line(Game.lang, "shop_close") + " (Esc)"
	close_btn.custom_minimum_size = Vector2(124, 34)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn, GOLD, 8, 12, 5)
	close_btn.pressed.connect(close_modal)
	foot.add_child(close_btn)
	col.add_child(foot)

	_panel.add_child(col)
	add_child(_panel)


func _process(_delta: float) -> void:
	var active := Game.is_peacetime_castle() or Game.is_mmorpg_active()
	if not active:
		_prompt_pill.visible = false
		if not _open_kind.is_empty():
			close_modal()
		return
	_nearest_drop = _find_nearest_drop() if Game.is_mmorpg_active() else {}
	_nearest_npc = _find_nearest_npc()
	_nearest_portal = _find_nearest_portal() if Game.is_mmorpg_active() else {}
	var near_warstone := _is_near_warstone()
	var any_open := Game.ui_modal_open or not _open_kind.is_empty()
	if any_open:
		_prompt_pill.visible = false
	elif not _nearest_drop.is_empty():
		_prompt_lbl.text = "E  ·  Pegar %s" % _describe_drop(_nearest_drop)
		_prompt_pill.visible = true
	elif near_warstone:
		var mode_tag := Locale.line(Game.lang, "dungeon_pvp_mode" if Game.my_dungeon_pvp else "dungeon_pve_mode")
		_prompt_lbl.text = "E  ·  %s (%s)" % [Locale.line(Game.lang, "dungeon_warstone_prompt"), mode_tag]
		_prompt_pill.visible = true
	elif not _nearest_npc.is_empty():
		var marker := ""
		var nrole := str(_nearest_npc.get("role", ""))
		var ncode := str(_nearest_npc.get("code", _nearest_npc.get("key", "")))
		# Hub NPCs carry campaign quests on top of their service role, so the
		# overhead prompt marker mirrors the pawn marker: turn-in > available.
		var m := QuestRules.npc_marker_for(ncode, Game.my_npc_quests, Game.my_level, Game.my_materials)
		if nrole == "skill_trainer" and SkillProgressionRules.trainer_teaches_class(ncode, Game.my_class):
			var pend := SkillProgressionRules.pending_trainer_actions(Game.my_class, Game.my_learned_skills, Game.my_evolutions, Game.my_skill_level())
			if (pend > 0 or QuestRules.has_active_trainer_quest(Game.my_npc_quests)) and (m == "" or m == "active"):
				m = "available"
		if m == "turnin":
			marker = " [?]"
		elif m == "available" or m == "repeatable":
			marker = " [!]"
		_prompt_lbl.text = "E  ·  %s%s" % [str(_nearest_npc["name"]), marker]
		_prompt_pill.visible = true
	elif not _nearest_portal.is_empty():
		_prompt_lbl.text = "E  ·  %s" % str(_nearest_portal.get("label", "Portal"))
		_prompt_pill.visible = true
	else:
		_prompt_pill.visible = false
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	var psize := _prompt_pill.get_combined_minimum_size()
	_prompt_pill.size = Vector2(maxf(230.0, psize.x), psize.y)
	_prompt_pill.position = Vector2((view.x - _prompt_pill.size.x) * 0.5, view.y - 156.0)
	if _panel.visible:
		var pw := minf(640.0, view.x - 40.0)
		var ph := minf(520.0, view.y - 80.0)
		var ps := _panel.get_combined_minimum_size()
		_panel.size = Vector2(maxf(pw, minf(ps.x, view.x - 40.0)), minf(maxf(400.0, ps.y), ph))
		_panel.position = (view - _panel.size) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if not (Game.is_peacetime_castle() or Game.is_mmorpg_active()):
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE and not _open_kind.is_empty():
		close_modal()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_E and not Game.ui_modal_open and _open_kind.is_empty():
		if Game.is_mmorpg_active():
			var drop := _find_nearest_drop()
			if not drop.is_empty():
				AudioDirector.play_ui("ui_confirm")
				Game.pickup_ground_drop(int(drop.get("id", 0)))
				get_viewport().set_input_as_handled()
				return
		if _is_near_warstone():
			AudioDirector.play_ui("ui_confirm")
			Game.toggle_dungeon_pvp_mode()
			get_viewport().set_input_as_handled()
			return
		var npc := _find_nearest_npc()
		if not npc.is_empty():
			open_npc_spec(npc)
			get_viewport().set_input_as_handled()
			return
		if Game.is_mmorpg_active():
			var portal := _find_nearest_portal()
			if not portal.is_empty():
				AudioDirector.play_ui("ui_confirm")
				Game.request_zone_travel(str(portal.get("to_zone", "castle")))
				get_viewport().set_input_as_handled()


func open_npc_by_id(pawn_id: int) -> bool:
	var spec := CastleLayout.npc_by_id(pawn_id)
	if spec.is_empty():
		spec = ZoneRules.npc_by_id(pawn_id)
	if spec.is_empty():
		return false
	open_npc_spec(spec)
	return true


func open_npc_spec(spec: Dictionary) -> void:
	_open_npc_spec = spec
	Game.record_npc_interaction(spec)
	# The immersive first-person talk view owns every NPC open: quests are
	# offered inside the dialogue bar and the service panel is a button there.
	var dlg := get_tree().get_first_node_in_group("npc_dialogue_ui")
	if dlg != null and dlg.has_method("open_dialogue"):
		dlg.open_dialogue(spec)
		return
	open_npc_by_role(str(spec.get("role", "")))


func open_npc_by_role(role: String) -> void:
	if not (Game.is_peacetime_castle() or Game.is_mmorpg_active()):
		return
	_close_sibling_modals()
	match role:
		"skill_trainer":
			var tree_ui := get_tree().get_first_node_in_group("skill_tree_ui")
			if tree_ui != null and tree_ui.has_method("open_for_trainer"):
				tree_ui.open_for_trainer(_open_npc_spec)
		"quest_giver":
			_open_custom("quest_giver")
		"shop":
			var shop := get_tree().get_first_node_in_group("shop_ui")
			if shop == null and get_parent() != null:
				shop = get_parent().get_node_or_null("Shop")
			if shop != null and shop.has_method("open_shop"):
				shop.open_shop()
		"auction":
			var auc := get_tree().get_first_node_in_group("auction_ui")
			if auc != null and auc.has_method("open_auction"):
				auc.open_auction()
			else:
				_open_custom("auction")
		"arena":
			var duel := get_tree().get_first_node_in_group("duel_ui")
			if duel != null and duel.has_method("open_arena_board"):
				duel.open_arena_board()
			else:
				_open_custom("arena")
		"war":
			_open_custom("war")
		"tower":
			_open_custom("tower")


func open_inspect(peer_id: int) -> void:
	_close_sibling_modals()
	_inspect_peer_id = peer_id
	_open_custom("inspect")


func _open_custom(kind: String) -> void:
	_open_kind = kind
	_backdrop.visible = true
	_panel.visible = true
	Game.ui_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hint_lbl.text = ""
	_rebuild_body()
	_layout()


func close_modal() -> void:
	if _open_kind.is_empty():
		return
	_open_kind = ""
	_backdrop.visible = false
	_panel.visible = false
	Game.ui_modal_open = false


func _close_sibling_modals() -> void:
	close_modal()
	for grp in ["shop_ui", "duel_ui", "trade_ui", "auction_ui", "skill_tree_ui"]:
		var node := get_tree().get_first_node_in_group(grp)
		if node == null:
			continue
		if node.has_method("close_shop"):
			node.close_shop()
		elif node.has_method("close_modal"):
			node.close_modal()
		elif node.has_method("close_auction"):
			node.close_auction()
		elif node.has_method("close_trade"):
			node.close_trade()


func _refresh_if_open() -> void:
	if not _open_kind.is_empty():
		_rebuild_body()


func _rebuild_body() -> void:
	for child in _body.get_children():
		child.queue_free()
	match _open_kind:
		"quest_giver":
			_fill_quest_giver()
		"war":
			_fill_war_herald()
		"tower":
			_fill_tower_guardian()
		"inspect":
			_fill_inspect()
		_:
			_title_lbl.text = "Praça do Castelo"
			_sub_lbl.text = "Santuário de paz entre guerras"


func _fill_quest_giver() -> void:
	var npc_key := str(_open_npc_spec.get("code", _open_npc_spec.get("key", "comandante_guarda")))
	_title_lbl.text = str(_open_npc_spec.get("name", "Missões"))
	_sub_lbl.text = str(_open_npc_spec.get("title", "Missões de Aventura"))
	var qids := QuestRules.npc_quests_for_giver(npc_key)
	if qids.is_empty():
		_body.add_child(MenuTheme.make_label("Nenhuma missão disponível no momento.", 13, MenuTheme.TEXT_MUTED))
		return
	for qid in qids:
		var def: Dictionary = QuestRules.NPC_CATALOG[qid]
		var st := QuestRules.npc_quest_status(Game.my_npc_quests, qid, Game.my_level, Game.my_materials)
		var prog := QuestRules.npc_quest_progress(Game.my_npc_quests, qid, Game.my_materials)
		var target := int(def.get("target", 1))
		var card := _info_card()
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)

		var status_text := ""
		var status_col := MenuTheme.TEXT_MUTED
		match st:
			"ready_to_turn_in":
				status_text = "[?] PRONTA PARA ENTREGAR"
				status_col = GOLD_BRIGHT
			"available":
				status_text = "[!] DISPONÍVEL" + (" (Repetível)" if bool(def.get("repeatable", false)) else "")
				status_col = Color(0.45, 0.92, 1.0) if bool(def.get("repeatable", false)) else GOLD_BRIGHT
			"active":
				status_text = "• EM ANDAMENTO (%d/%d)" % [prog, target]
				status_col = Color(0.75, 0.88, 1.0)
			"completed":
				status_text = "✓ CONCLUÍDA"
				status_col = Color(0.45, 0.92, 0.58)
			_:
				var pre := str(def.get("prereq", ""))
				if Game.my_level >= int(def.get("min_level", 1)) and QuestRules.NPC_CATALOG.has(pre):
					status_text = "Bloqueada (conclua: %s)" % str((QuestRules.NPC_CATALOG[pre] as Dictionary).get("title", pre))
				else:
					status_text = "Bloqueada (Nv.%d)" % int(def.get("min_level", 1))
		v.add_child(MenuTheme.make_label("%s  —  %s" % [QuestRules.quest_title(str(qid), Game.lang), status_text], 14, status_col))
		var desc := MenuTheme.make_label(QuestRules.quest_desc(str(qid), Game.lang), 12, MenuTheme.TEXT_PRIMARY)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(desc)
		var qtip := QuestRules.quest_tip(str(qid), Game.lang)
		if not qtip.is_empty():
			var tip_lbl := MenuTheme.make_label("Dica: " + qtip, 11, Color(0.55, 0.88, 1.0))
			tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(tip_lbl)

		var rw_parts: Array[String] = []
		if int(def.get("reward_exp", 0)) > 0:
			rw_parts.append("+%d EXP" % int(def["reward_exp"]))
		if int(def.get("reward_gold", 0)) > 0:
			rw_parts.append("+%d Ouro" % int(def["reward_gold"]))
		if int(def.get("reward_shards", 0)) > 0:
			rw_parts.append("+%d ETH" % int(def["reward_shards"]))
		var rgear_item := QuestRules.reward_gear_for_class(str(qid), Game.my_class)
		if not rgear_item.is_empty() and ItemRules.known_gear(rgear_item):
			rw_parts.append("Item: " + ItemRules.item_name(ItemRules.make_item(rgear_item, str(def.get("reward_rarity", "uncommon")))))
		v.add_child(MenuTheme.make_label("Recompensa: " + " · ".join(rw_parts), 11, GOLD))

		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		if st == "available":
			var abtn := Button.new()
			abtn.text = "Aceitar Missão"
			abtn.custom_minimum_size = Vector2(140, 32)
			abtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_cta(abtn, GOLD)
			abtn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.accept_npc_quest(qid)
			)
			act_row.add_child(abtn)
		elif st == "ready_to_turn_in":
			var tbtn := Button.new()
			tbtn.text = "Entregar e Receber Recompensa"
			tbtn.custom_minimum_size = Vector2(220, 34)
			tbtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_cta(tbtn, Color(0.32, 0.85, 0.50))
			tbtn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.turnin_npc_quest(qid)
			)
			act_row.add_child(tbtn)
		elif st == "active":
			var xbtn := Button.new()
			xbtn.text = "Abandonar"
			xbtn.custom_minimum_size = Vector2(110, 28)
			xbtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(xbtn, MenuTheme.DANGER, 6, 10, 4)
			xbtn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_click")
				Game.abandon_npc_quest(qid)
			)
			act_row.add_child(xbtn)
		if act_row.get_child_count() > 0:
			v.add_child(act_row)
		card.add_child(v)
		_body.add_child(card)


func _fill_war_herald() -> void:
	_title_lbl.text = "Arauto da Guerra"
	_sub_lbl.text = "Estado das nações · Convocação para o campo de batalha"

	var counts := {"aethor": 0, "drakhar": 0, "uni": 0}
	if Game.preview:
		counts[Game.my_faction] = 1
	else:
		for pid in Game.players:
			var f := str((Game.players[pid] as Dictionary).get("faction", "aethor"))
			if counts.has(f):
				counts[f] = int(counts[f]) + 1

	var card := _info_card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var status_line := Label.new()
	if Game.is_mmorpg_active():
		if Game.preview:
			status_line.text = "Modo Solo (Teste Offline): teste a Praça do Castelo, inscrição de 500g, Arena 3-Nações e Buff +20% a qualquer hora."
		elif Game.c_war_open:
			status_line.text = "A Guerra das Nações está ABERTA. Entre na Arena pelo botão abaixo."
		else:
			var left := Game.c_war_next_in
			status_line.text = "Próxima Guerra das Nações: domingo 12:00 (Brasília), em %dd %02dh %02dm." % [left / 86400, (left % 86400) / 3600, (left % 3600) / 60]
	elif Game.castle_lock:
		status_line.text = "Modo Praça Permanente: a guerra está suspensa neste servidor."
	elif Game.c_peacetime_left > 0.0:
		var secs := int(ceil(Game.c_peacetime_left))
		status_line.text = "Próxima guerra automática em %02d:%02d (quando Arbone e Rocket estiverem presentes)." % [secs / 60, secs % 60]
	else:
		status_line.text = "Aguardando guerreiros de Arbone e Rocket para iniciar a guerra."
	status_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_line.add_theme_font_size_override("font_size", 14)
	status_line.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(status_line)

	var nations_row := HBoxContainer.new()
	nations_row.add_theme_constant_override("separation", 10)
	for code in Game.FACTIONS:
		var badge := PanelContainer.new()
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := Game.nation_color(code)
		badge.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(col.r * 0.16, col.g * 0.16, col.b * 0.16, 0.9),
			Color(col.r, col.g, col.b, 0.7), 8, 1, 10, 6
		))
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.text = "%s: %d" % [Game.nation_name(code), int(counts[code])]
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.3))
		badge.add_child(lbl)
		nations_row.add_child(badge)
	v.add_child(nations_row)
	card.add_child(v)
	_body.add_child(card)

	if Game.is_mmorpg_active():
		_fill_herald_castle_war()
		return

	var votes := Game.c_war_ready_count
	var needed := maxi(2, Game.players.size()) if not Game.preview else 2
	var vote_info := Label.new()
	vote_info.text = "Prontidão para Guerra imediata: %d / %d jogadores prontos. Duelos e trocas abertas são reembolsados com segurança ao começar a guerra." % [votes, needed]
	vote_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vote_info.add_theme_font_size_override("font_size", 13)
	vote_info.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	_body.add_child(vote_info)

	if Game.is_mmorpg_active():
		_add_war_portal_button()

	var ready_btn := Button.new()
	var is_ready := Game.c_my_war_ready
	ready_btn.text = "Cancelar Prontidão" if is_ready else "Declarar Prontidão para Guerra"
	ready_btn.custom_minimum_size = Vector2(0, 42)
	ready_btn.focus_mode = Control.FOCUS_NONE
	ready_btn.disabled = Game.preview or Game.castle_lock
	MenuTheme.apply_button(ready_btn, MenuTheme.DANGER if is_ready else GOLD, 10, 14, 8)
	ready_btn.pressed.connect(func() -> void:
		Game.send_war_ready(not Game.c_my_war_ready)
		_hint_lbl.text = "Voto de prontidão enviado ao servidor."
	)
	_body.add_child(ready_btn)


func _fill_herald_castle_war() -> void:
	var cw: Dictionary = Game.c_castle_war
	var aw: Dictionary = cw.get("active_war", {})
	var champ: Dictionary = cw.get("champion", {})
	var champ_nat := str(champ.get("nation", ""))
	var champ_secs := Game.champion_seconds_left()

	# 1. Castle Box + Champion Banner card
	var econ_card := _info_card()
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 5)
	var box_lbl := Label.new()
	box_lbl.text = "Caixa do Castelo: %d Ouro  (20%% dos gastos de ouro + 100%% das inscrições de 500 Ouro)" % Game.c_castle_box
	box_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box_lbl.add_theme_font_size_override("font_size", 13)
	box_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	ev.add_child(box_lbl)

	var payout_hint := Label.new()
	payout_hint.text = "Recompensa: nação vencedora divide a Caixa por K/D + ganha +20%% HP, +20%% MP e +20%% ATK por 1 semana."
	payout_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	payout_hint.add_theme_font_size_override("font_size", 12)
	payout_hint.add_theme_color_override("font_color", Color(0.84, 0.88, 0.96))
	ev.add_child(payout_hint)

	var champ_lbl := Label.new()
	if CastleWarRules.valid_nation(champ_nat) and champ_secs > 0:
		champ_lbl.text = "Campeã atual do Castelo: %s (+20%% HP/MP/ATK · resta %dd %02dh)" % [Game.nation_name(champ_nat), champ_secs / 86400, (champ_secs % 86400) / 3600]
		champ_lbl.add_theme_color_override("font_color", Game.nation_color(champ_nat).lerp(Color.WHITE, 0.35))
	else:
		champ_lbl.text = "Campeã atual do Castelo: Nenhuma (aguardando próximo domingo 12:00 Brasília)"
		champ_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	champ_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	champ_lbl.add_theme_font_size_override("font_size", 12)
	ev.add_child(champ_lbl)
	econ_card.add_child(ev)
	_body.add_child(econ_card)

	# 2. Enlistment status, guild list by nation, and leader 500g CTA
	var enlist_card := _info_card()
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	var enlist_open := bool(cw.get("enlist_open", false))
	var roster_locked := bool(cw.get("roster_locked", false))
	var cutoff_in := int(cw.get("cutoff_in", 0))
	var win_lbl := Label.new()
	if bool(aw.get("active", false)):
		var rem := int(aw.get("seconds_left", 0))
		win_lbl.text = "GUERRA EM ANDAMENTO · %02d:%02d restantes · Elencos travados" % [rem / 60, rem % 60]
		win_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.65))
	elif roster_locked:
		win_lbl.text = "Inscrições encerradas (1h antes). Elencos travados — prepare-se para as 12:00!"
		win_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	elif enlist_open:
		win_lbl.text = "Inscrições ABERTAS (até dom. 11:00 Brasília · fecha em %dd %02dh %02dm)" % [cutoff_in / 86400, (cutoff_in % 86400) / 3600, (cutoff_in % 3600) / 60]
		win_lbl.add_theme_color_override("font_color", Color(0.62, 0.92, 1.0))
	else:
		win_lbl.text = "Aguardando próxima janela de inscrição."
		win_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	win_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_lbl.add_theme_font_size_override("font_size", 12)
	lv.add_child(win_lbl)

	var enlisted: Dictionary = cw.get("enlisted_guilds", {})
	var by_nat := {"drakhar": [], "aethor": [], "uni": []}
	for gid in enlisted.keys():
		var g: Dictionary = enlisted[gid]
		var nat := str(g.get("nation", "aethor"))
		if by_nat.has(nat):
			(by_nat[nat] as Array).append("[%s] %s (%d)" % [str(g.get("tag", "")), str(g.get("name", "")), int(g.get("member_count", 1))])
	for nat in ["drakhar", "aethor", "uni"]:
		var arr: Array = by_nat[nat]
		var row_lbl := Label.new()
		row_lbl.text = "%s (%d): %s" % [Game.nation_name(nat), arr.size(), (", ".join(arr) if not arr.is_empty() else "nenhuma guilda inscrita")]
		row_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row_lbl.add_theme_font_size_override("font_size", 12)
		row_lbl.add_theme_color_override("font_color", Game.nation_color(nat).lerp(Color.WHITE, 0.35))
		lv.add_child(row_lbl)

	var my_gid := str(cw.get("my_guild_id", ""))
	var my_enlisted := bool(cw.get("my_guild_enlisted", false))
	var my_leader := bool(cw.get("my_guild_is_leader", false))
	var my_treasury := int(cw.get("my_guild_treasury", 0))
	if my_enlisted:
		var ok_lbl := Label.new()
		ok_lbl.text = "Sua guilda está INSCRITA para a Guerra do Castelo! (500 Ouro na Caixa)"
		ok_lbl.add_theme_font_size_override("font_size", 12)
		ok_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.58))
		lv.add_child(ok_lbl)
	elif my_leader and enlist_open:
		var pay_row := HBoxContainer.new()
		pay_row.add_theme_constant_override("separation", 8)
		var src_btn := Button.new()
		var use_tr := _enlist_use_treasury
		src_btn.text = ("Pagar via: Cofre da Guilda (%dg)" % my_treasury) if use_tr else ("Pagar via: Minha Carteira (%dg)" % Game.gold)
		src_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		src_btn.custom_minimum_size = Vector2(0, 34)
		src_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(src_btn, Color(0.62, 0.86, 1.0), 8, 12, 6)
		src_btn.pressed.connect(func() -> void:
			_enlist_use_treasury = not _enlist_use_treasury
			_rebuild_body()
		)
		pay_row.add_child(src_btn)

		var enlist_btn := Button.new()
		enlist_btn.text = "Inscrever Guilda (500g)"
		enlist_btn.custom_minimum_size = Vector2(190, 34)
		enlist_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(enlist_btn, GOLD)
		enlist_btn.pressed.connect(func() -> void:
			Game.request_castle_war_enlist(_enlist_use_treasury)
			_hint_lbl.text = "Solicitação de inscrição (500 Ouro) enviada ao servidor."
		)
		pay_row.add_child(enlist_btn)
		lv.add_child(pay_row)
	else:
		var info_e := Label.new()
		if my_gid.is_empty():
			info_e.text = "Regra: entre em uma guilda e peça ao líder para inscrevê-la (500 Ouro, até 1h antes)."
		elif not my_leader:
			info_e.text = "Somente o líder da sua guilda pode inscrevê-la na Guerra do Castelo (500 Ouro)."
		else:
			info_e.text = "Janela de inscrição fechada para esta rodada."
		info_e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_e.add_theme_font_size_override("font_size", 12)
		info_e.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		lv.add_child(info_e)
	enlist_card.add_child(lv)
	_body.add_child(enlist_card)

	# 3. Last War Recap card (when available)
	var recap: Dictionary = cw.get("last_recap", {})
	if not recap.is_empty():
		var rc := _info_card()
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 4)
		var rwin := str(recap.get("winner", "draw"))
		var rscores: Dictionary = recap.get("scores", {})
		var rtitle := Label.new()
		var win_txt := Game.nation_name(rwin) if CastleWarRules.valid_nation(rwin) else "Empate / Sem vencedor"
		rtitle.text = "Última Guerra: %s  ·  Rocket %d · Arbone %d · Uni %d  ·  Pago: %dg" % [
			win_txt,
			int(rscores.get("drakhar", 0)),
			int(rscores.get("aethor", 0)),
			int(rscores.get("uni", 0)),
			int(recap.get("box_paid", 0)),
		]
		rtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtitle.add_theme_font_size_override("font_size", 12)
		rtitle.add_theme_color_override("font_color", GOLD)
		rv.add_child(rtitle)
		var top: Array = recap.get("top_fighters", [])
		for i in mini(3, top.size()):
			var f: Dictionary = top[i]
			var fl := Label.new()
			var tag := ("[%s] " % str(f.get("guild_tag", ""))) if not str(f.get("guild_tag", "")).is_empty() else ""
			fl.text = "#%d %s%s (%s) — %d/%d K/D · +%dg" % [
				i + 1, tag, str(f.get("name", "?")), Game.nation_name(str(f.get("nation", "aethor"))),
				int(f.get("kills", 0)), int(f.get("deaths", 0)), int(f.get("gold", 0))
			]
			fl.add_theme_font_size_override("font_size", 11)
			fl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
			rv.add_child(fl)
		rc.add_child(rv)
		_body.add_child(rc)

	# 4. Enter War Arena CTA with eligibility feedback (+ Solo sandbox controls)
	if Game.preview:
		var solo_row := HBoxContainer.new()
		solo_row.add_theme_constant_override("separation", 8)
		var start_btn := Button.new()
		start_btn.text = "Testar Guerra Agora (Solo)" if not bool(aw.get("active", false)) else "Voltar para a Arena da Guerra"
		start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		start_btn.custom_minimum_size = Vector2(0, 42)
		start_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(start_btn, GOLD)
		start_btn.pressed.connect(func() -> void:
			close_modal()
			if not Game.is_castle_war_active_now():
				Game.solo_start_castle_war()
			else:
				Game.request_zone_travel(ZoneRules.ZONE_WAR)
		)
		solo_row.add_child(start_btn)
		if bool(aw.get("active", false)):
			var end_btn := Button.new()
			end_btn.text = "Encerrar & Receber Buff +20%"
			end_btn.custom_minimum_size = Vector2(210, 42)
			end_btn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(end_btn, Color(0.50, 0.94, 0.62), 8, 12, 6)
			end_btn.pressed.connect(func() -> void:
				Game.solo_end_castle_war()
				_rebuild_body()
			)
			solo_row.add_child(end_btn)
		_body.add_child(solo_row)
		return

	_add_war_portal_button()
	if Game.c_war_open and not bool(cw.get("can_enter_ok", false)):
		var block_lbl := Label.new()
		var err := str(cw.get("can_enter_error", ""))
		match err:
			"need_guild":
				block_lbl.text = "Entrada bloqueada: você não pertence a uma guilda."
			"guild_not_enlisted":
				block_lbl.text = "Entrada bloqueada: sua guilda não foi inscrita antes das 11:00."
			"joined_after_cutoff":
				block_lbl.text = "Entrada bloqueada: você entrou na guilda após o fechamento do elenco (11:00)."
			_:
				block_lbl.text = "Entrada restrita a membros de guildas inscritas."
		block_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block_lbl.add_theme_font_size_override("font_size", 12)
		block_lbl.add_theme_color_override("font_color", MenuTheme.DANGER)
		_body.add_child(block_lbl)


func _add_war_portal_button() -> void:
	var war_portal_btn := Button.new()
	war_portal_btn.text = "Entrar na Arena da Guerra do Castelo"
	war_portal_btn.custom_minimum_size = Vector2(0, 42)
	war_portal_btn.focus_mode = Control.FOCUS_NONE
	var can_enter := Game.preview or (Game.c_war_open and bool(Game.c_castle_war.get("can_enter_ok", true)))
	war_portal_btn.disabled = not can_enter
	MenuTheme.apply_cta(war_portal_btn, GOLD)
	war_portal_btn.pressed.connect(func() -> void:
		close_modal()
		Game.request_zone_travel("war")
	)
	_body.add_child(war_portal_btn)


func _fill_tower_guardian() -> void:
	_title_lbl.text = Locale.line(Game.lang, "tower_guardian_title")
	_sub_lbl.text = Locale.line(Game.lang, "tower_guardian_sub")

	var card := _info_card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var intro := Label.new()
	intro.text = Locale.line(Game.lang, "tower_guardian_intro")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 13)
	intro.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	v.add_child(intro)
	for rules_key in ["tower_pve_rules", "tower_pvp_rules"]:
		var rules := Label.new()
		rules.text = Locale.line(Game.lang, rules_key)
		rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rules.add_theme_font_size_override("font_size", 12)
		rules.add_theme_color_override("font_color", Color(1.0, 0.62, 0.52) if rules_key == "tower_pvp_rules" else Color(0.62, 0.90, 1.0))
		v.add_child(rules)

	var entries := TowerRank.sorted_entries(Game.tower_records)
	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = Locale.line(Game.lang, "rank_empty")
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		v.add_child(empty_lbl)
	else:
		for i in mini(8, entries.size()):
			var row: Dictionary = entries[i]
			var line := Label.new()
			var pvp_tag := (Locale.line(Game.lang, "rank_pvp_badge") + " ") if bool(row.get("pvp", false)) else ""
			line.text = "#%d  %s%s  ·  %s  ·  %s %d" % [
				i + 1,
				pvp_tag,
				str(row.get("name", "?")),
				SkillData.display_name(str(row.get("class", "paladin"))),
				Locale.line(Game.lang, "floor"),
				int(row.get("floor", 1)),
			]
			line.add_theme_font_size_override("font_size", 13)
			line.add_theme_color_override("font_color", GOLD_BRIGHT if i == 0 else Color.WHITE)
			v.add_child(line)
	card.add_child(v)
	_body.add_child(card)

	var guide_card := _info_card()
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	var note := Label.new()
	note.text = Locale.line(Game.lang, "dungeon_guardian_note")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", GOLD_BRIGHT)
	gv.add_child(note)
	for did in DungeonRules.ORDER:
		var spec := DungeonRules.dungeon_spec(did)
		var dname := Locale.line(Game.lang, str(spec.get("name_key", "")))
		if dname.is_empty():
			dname = str(spec.get("name", did))
		var row_lbl := Label.new()
		row_lbl.text = "Tier %d · %s  (%s)" % [
			int(spec.get("tier", 1)),
			dname,
			DungeonRules.rec_level_label(did),
		]
		row_lbl.add_theme_font_size_override("font_size", 12)
		row_lbl.add_theme_color_override("font_color", (spec.get("color", Color.WHITE) as Color).lightened(0.35))
		gv.add_child(row_lbl)
	guide_card.add_child(gv)
	_body.add_child(guide_card)

	var row_btns := HBoxContainer.new()
	row_btns.add_theme_constant_override("separation", 10)
	var menu_btn := Button.new()
	menu_btn.text = Locale.line(Game.lang, "tower_back_menu")
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_btn.custom_minimum_size = Vector2(0, 40)
	menu_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(menu_btn, GOLD, 10, 12, 8)
	menu_btn.pressed.connect(func() -> void:
		close_modal()
		Game.close_peer()
		Game.preview = false
		Game.castle_preview = false
		get_tree().call_deferred("change_scene_to_file", "res://scenes/main.tscn")
	)
	row_btns.add_child(menu_btn)
	_body.add_child(row_btns)


func _is_near_warstone() -> bool:
	if Game.my_zone_id != ZoneRules.ZONE_CASTLE:
		return false
	var me := _local_pawn()
	if me == null or not me.alive:
		return false
	return DungeonRules.near_warstone(me.position)


func _fill_inspect() -> void:
	var target: CharacterBody3D = null
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p != null and p.owner_id == _inspect_peer_id:
			target = p
			break
	if target == null:
		_title_lbl.text = "Inspecionar Jogador"
		_sub_lbl.text = "Jogador não encontrado"
		return
	var p_name := str(target.info.get("name", "?"))
	var faction := str(target.info.get("faction", "aethor"))
	var cls := SkillData.display_name(str(target.class_code))
	_title_lbl.text = p_name
	_sub_lbl.text = "%s  ·  %s" % [Game.nation_name(faction), cls]

	var card := _info_card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var hp_lbl := Label.new()
	hp_lbl.text = "HP: %d / %d   ·   MP: %d / %d" % [
		int(target.state.get("hp", 0)),
		int(target.state.get("max_hp", 100)),
		int(target.state.get("mp", 0)),
		int(target.state.get("max_mp", 100)),
	]
	hp_lbl.add_theme_font_size_override("font_size", 14)
	hp_lbl.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(hp_lbl)

	var relic: Dictionary = target.eth_relic if target.get("eth_relic") is Dictionary else {}
	var r_lbl := Label.new()
	if EthRelicRules.has_relic(relic):
		var ref_lv := int(relic.get("refine", 0))
		var el := str(relic.get("element", ""))
		var el_txt := "" if el.is_empty() else " · %s" % el.capitalize()
		r_lbl.text = "Relíquia ETH Equipada: +%d%s" % [ref_lv, el_txt]
		r_lbl.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0))
	else:
		r_lbl.text = "Relíquia ETH Equipada: Nenhuma"
		r_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	r_lbl.add_theme_font_size_override("font_size", 14)
	v.add_child(r_lbl)
	card.add_child(v)
	_body.add_child(card)


func _info_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.082, 0.094, 0.142, 0.96),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.30),
		10, 1, 14, 12
	))
	return card


func _find_nearest_npc() -> Dictionary:
	var me := _local_pawn()
	if me == null:
		return {}
	var best: Dictionary = {}
	var best_d := CastleLayout.NPC_INTERACT_REACH
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p == null or str(p.info.get("faction", "")) != "npc":
			continue
		if absf(me.position.y - p.position.y) > 25.0:
			continue
		var spec := CastleLayout.npc_by_id(int(p.owner_id))
		if spec.is_empty():
			spec = ZoneRules.npc_by_id(int(p.owner_id))
		if spec.is_empty():
			continue
		var d := Vector2(me.position.x - p.position.x, me.position.z - p.position.z).length()
		if d <= best_d:
			best_d = d
			best = spec
	return best


func _find_nearest_portal() -> Dictionary:
	var me := _local_pawn()
	if me == null:
		return {}
	return ZoneRules.nearest_portal(Game.my_zone_id, me.position)


func _find_nearest_drop() -> Dictionary:
	var me := _local_pawn()
	if me == null:
		return {}
	var best: Dictionary = {}
	var best_d := LootRules.PICKUP_REACH
	for drop_v in Game.c_ground_drops.values():
		if not (drop_v is Dictionary):
			continue
		var drop: Dictionary = drop_v
		if str(drop.get("zone_id", "")) != Game.my_zone_id:
			continue
		var pos: Vector3 = drop.get("pos", Vector3.ZERO)
		if absf(me.position.y - pos.y) > 25.0:
			continue
		var d := Vector2(me.position.x - pos.x, me.position.z - pos.z).length()
		if d <= best_d:
			best_d = d
			best = drop
	return best


func _describe_drop(drop: Dictionary) -> String:
	match str(drop.get("kind", "")):
		"gear":
			return ItemRules.item_name(drop.get("gear", {}))
		"material":
			return "%s x%d" % [ItemRules.material_name(str(drop.get("material_id", ""))), int(drop.get("qty", 1))]
		"potion":
			return "Poção x%d" % int(drop.get("qty", 1))
		"eth_shard":
			return "Fragmento ETH x%d" % int(drop.get("qty", 1))
		_:
			return "Espólio"


func _local_pawn() -> CharacterBody3D:
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p != null and p.get("arm") != null:
			return p
	return null
