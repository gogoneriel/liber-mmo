extends Control
## First-person cinematic NPC dialogue view. The local pawn's camera dives to
## eye level, the player body hides, the NPC turns to face the player under a
## warm face light, and a bottom dialogue bar types the PT-BR line synced to
## the ElevenLabs voice when one ships. Quest accept / turn-in / abandon
## actions and the NPC's service panel live inside the bar (liber-vision:
## dialogue first, service a button away). Opened through CastleNpcUI.

const TYPE_CPS := 34.0
## Seconds the turn-in line holds before the next chain quest auto-offers.
const OFFER_DELAY := 1.5
const BAR_MAX_WIDTH := 920.0
const BAR_HEIGHT := 236.0
const QUEST_LIST_HEIGHT := 128.0

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT

var _spec: Dictionary = {}
var _npc_pawn: CharacterBody3D
var _local_pawn: CharacterBody3D
var _face_light: OmniLight3D
var _open := false

var _backdrop: ColorRect
var _bar: PanelContainer
var _name_lbl: Label
var _title_lbl: Label
var _text_lbl: Label
var _detail_lbl: Label
var _tip_lbl: Label
var _hint_lbl: Label
var _quest_scroll: ScrollContainer
var _quest_box: VBoxContainer
var _action_row: HBoxContainer
var _replay_btn: Button

var _full_text := ""
var _chars_shown := 0
var _voice_cue := ""
var _voice_dur := 0.0
var _last_turnin_qid := ""
var _offer_qid := ""
var _offer_at := 0.0
var _selected_qid := ""


func _ready() -> void:
	add_to_group("npc_dialogue_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	if not Game.quests_changed.is_connected(_on_quests_changed):
		Game.quests_changed.connect(_on_quests_changed)
	if not Game.wallet_changed.is_connected(_on_quests_changed):
		Game.wallet_changed.connect(_on_quests_changed)


func _exit_tree() -> void:
	if Game.quests_changed.is_connected(_on_quests_changed):
		Game.quests_changed.disconnect(_on_quests_changed)
	if Game.wallet_changed.is_connected(_on_quests_changed):
		Game.wallet_changed.disconnect(_on_quests_changed)
	if _open:
		_force_close()


func is_open() -> bool:
	return _open


func open_dialogue(spec: Dictionary) -> void:
	if spec.is_empty():
		return
	if _open:
		close_dialogue()
	_spec = spec
	_local_pawn = _find_local_pawn()
	_npc_pawn = _find_npc_pawn(int(spec.get("id", 0)))
	if _local_pawn == null:
		return
	_close_sibling_modals()
	_open = true
	visible = true
	_last_turnin_qid = ""
	_offer_qid = ""
	_chars_shown = 0
	Game.dialogue_active = true
	Game.dialogue_changed.emit(true)
	Game.ui_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_local_pawn.start_dialogue_camera(_npc_pawn.global_position if _npc_pawn != null else Vector3.ZERO)
	if _npc_pawn != null:
		_npc_pawn.npc_face_toward(_local_pawn.global_position)
		_attach_face_light()
	if Game.my_zone_id == ZoneRules.ZONE_CASTLE:
		AudioDirector.play_hum("mythallar_hum")
	_selected_qid = ""
	_speak_contextual_open()
	_rebuild()
	_layout()


## Pick the highest-priority contextual line when greeting this NPC:
## 1) ready_to_turn_in -> "ready"
## 2) available non-repeatable campaign quest -> "intro" (voiced!)
## 3) active quest -> "active"
## 4) fallback -> NPC greeting ("greet")
func _speak_contextual_open() -> void:
	var code := _npc_code()
	var qids := QuestRules.npc_quests_for_giver(code)
	for qid in qids:
		var q := str(qid)
		if QuestRules.npc_quest_status(Game.my_npc_quests, q, Game.my_level, Game.my_materials) == "ready_to_turn_in":
			_selected_qid = q
			_speak(NpcDialogue.quest_line(code, q, "ready"), "%s_ready" % q)
			return
	for qid in qids:
		var q := str(qid)
		var def: Dictionary = QuestRules.NPC_CATALOG.get(q, {})
		if bool(def.get("repeatable", false)):
			continue
		if QuestRules.npc_quest_status(Game.my_npc_quests, q, Game.my_level, Game.my_materials) == "available":
			_selected_qid = q
			_speak(NpcDialogue.quest_line(code, q, "intro"), "%s_intro" % q)
			return
	for qid in qids:
		var q := str(qid)
		if QuestRules.npc_quest_status(Game.my_npc_quests, q, Game.my_level, Game.my_materials) == "active":
			_selected_qid = q
			_speak(NpcDialogue.quest_line(code, q, "active"), "%s_active" % q)
			return
	_speak(NpcDialogue.greeting(code), "greet")


func _preview_quest(qid: String) -> void:
	if not QuestRules.NPC_CATALOG.has(qid):
		return
	_selected_qid = qid
	var code := _npc_code()
	var st := QuestRules.npc_quest_status(Game.my_npc_quests, qid, Game.my_level, Game.my_materials)
	var line_state := "intro"
	match st:
		"ready_to_turn_in":
			line_state = "ready"
		"active":
			line_state = "active"
		"completed":
			line_state = "done"
		_:
			line_state = "intro"
	_speak(NpcDialogue.quest_line(code, qid, line_state), "%s_%s" % [qid, line_state])
	_rebuild()
	_layout()


func close_dialogue() -> void:
	if not _open:
		return
	_force_close()


func _force_close() -> void:
	_open = false
	AudioDirector.stop_voice()
	AudioDirector.stop_hum()
	if _local_pawn != null and is_instance_valid(_local_pawn):
		_local_pawn.stop_dialogue_camera()
	if _npc_pawn != null and is_instance_valid(_npc_pawn):
		_npc_pawn.npc_face_reset()
	_free_face_light()
	_spec = {}
	_npc_pawn = null
	_local_pawn = null
	visible = false
	Game.dialogue_active = false
	Game.dialogue_changed.emit(false)
	Game.ui_modal_open = false


func _process(delta: float) -> void:
	if not _open:
		return
	# Typewriter reveal, paced by the voice duration when a line is voiced.
	if _chars_shown < _full_text.length():
		var cps := TYPE_CPS
		if _voice_cue != "" and _voice_dur > 0.0:
			cps = maxf(12.0, float(_full_text.length()) / _voice_dur)
		_chars_shown = mini(_full_text.length(), _chars_shown + int(ceil(cps * delta)))
		_text_lbl.text = _full_text.substr(0, _chars_shown)
		_hint_lbl.text = "Clique para acelerar"
	else:
		_hint_lbl.text = ""
	# Keep every talk NPC looking at the local player for the whole conversation.
	if _npc_pawn != null and is_instance_valid(_npc_pawn) \
			and _local_pawn != null and is_instance_valid(_local_pawn):
		_npc_pawn.npc_face_toward(_local_pawn.global_position)
	# Auto-offer the next chain quest a beat after a turn-in.
	if not _offer_qid.is_empty() and Game.clock() >= _offer_at:
		var qid := _offer_qid
		_offer_qid = ""
		if QuestRules.npc_quest_status(Game.my_npc_quests, qid, Game.my_level, Game.my_materials) == "available":
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "intro"), "%s_intro" % qid)
			_rebuild()
	_layout()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			close_dialogue()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
			_complete_typewriter()
			get_viewport().set_input_as_handled()


# --- speech -----------------------------------------------------------------

## Speaks one line: types it out and plays the matching voice asset when it
## ships (assets/audio/voices/<npc>/<key>.ogg). The voice ducks the music.
func _speak(text: String, voice_key: String = "") -> void:
	_full_text = text
	_chars_shown = 0
	_text_lbl.text = ""
	_voice_cue = NpcDialogue.voice_cue(_npc_code(), voice_key)
	_voice_dur = 0.0
	var has_voice := false
	if not _voice_cue.is_empty():
		_voice_dur = AudioDirector.play_voice(_voice_cue)
		has_voice = _voice_dur > 0.0
	_replay_btn.visible = has_voice
	if not has_voice:
		_voice_cue = ""
		_voice_dur = 0.0


func _complete_typewriter() -> void:
	if _chars_shown < _full_text.length():
		_chars_shown = _full_text.length()
		_text_lbl.text = _full_text


func _replay_voice() -> void:
	if _voice_cue.is_empty():
		return
	AudioDirector.play_voice(_voice_cue)


# --- content ----------------------------------------------------------------

func _npc_code() -> String:
	return str(_spec.get("code", _spec.get("key", "")))


func _on_quests_changed() -> void:
	if not _open:
		return
	_rebuild()
	# After a turn-in, look for the next chain quest to auto-offer.
	if not _last_turnin_qid.is_empty():
		var turned := _last_turnin_qid
		_last_turnin_qid = ""
		for qid in QuestRules.npc_quests_for_giver(_npc_code()):
			var def: Dictionary = QuestRules.NPC_CATALOG[qid]
			if str(def.get("prereq", "")) == turned \
					and QuestRules.npc_quest_status(Game.my_npc_quests, qid, Game.my_level, Game.my_materials) == "available":
				_offer_qid = str(qid)
				_offer_at = Game.clock() + OFFER_DELAY
				break


func _rebuild() -> void:
	_name_lbl.text = str(_spec.get("name", "NPC"))
	var title := str(_spec.get("title", ""))
	_title_lbl.text = title if not title.is_empty() else _npc_subtitle()
	for c in _quest_box.get_children():
		c.queue_free()
	var qids := QuestRules.npc_quests_for_giver(_npc_code())
	_quest_scroll.visible = not qids.is_empty()
	if not _selected_qid.is_empty() and not qids.has(_selected_qid):
		_selected_qid = ""
	if _detail_lbl != null and _tip_lbl != null:
		if not _selected_qid.is_empty() and QuestRules.NPC_CATALOG.has(_selected_qid):
			var d_txt := QuestRules.quest_desc(_selected_qid, Game.lang)
			_detail_lbl.text = d_txt
			_detail_lbl.visible = not d_txt.is_empty()
			var t_txt := QuestRules.quest_tip(_selected_qid, Game.lang)
			if not t_txt.is_empty():
				var tip_fmt := Locale.line(Game.lang, "quest_tip_prefix")
				_tip_lbl.text = (tip_fmt % t_txt) if not tip_fmt.is_empty() else ("Dica: " + t_txt)
				_tip_lbl.visible = true
			else:
				_tip_lbl.visible = false
		else:
			_detail_lbl.visible = false
			_tip_lbl.visible = false
	for qid in qids:
		_quest_box.add_child(_make_quest_row(str(qid)))
	# Action row: service panel + replay + close.
	for c in _action_row.get_children():
		c.queue_free()
	var svc := NpcDialogue.service_label(_npc_code())
	if not svc.is_empty():
		var svc_btn := Button.new()
		svc_btn.text = svc
		svc_btn.custom_minimum_size = Vector2(0, 34)
		svc_btn.focus_mode = Control.FOCUS_NONE
		svc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuTheme.apply_button(svc_btn, Color(0.62, 0.86, 1.0), 8, 14, 6)
		svc_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_open_service()
		)
		_action_row.add_child(svc_btn)
	var close_btn := Button.new()
	var close_lbl := Locale.line(Game.lang, "quest_talk_close")
	close_btn.text = close_lbl if not close_lbl.is_empty() else "Encerrar conversa (Esc)"
	close_btn.custom_minimum_size = Vector2(190, 34)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn, GOLD, 8, 14, 6)
	close_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		close_dialogue()
	)
	_action_row.add_child(close_btn)


func _npc_subtitle() -> String:
	var role := str(_spec.get("role", ""))
	match role:
		"quest_giver":
			return "Missões de Netheriel"
		"shop":
			return "Mercado Oeste · Alquimia e Relíquias ETH"
		"auction":
			return "Casa de Lances"
		"arena":
			return "Arena das Três Nações"
		"war":
			return "Guerra de Facções · Castelo Magnolia"
		"tower":
			return "Crônicas das Masmorras"
		"skill_trainer":
			return "Pátio de Treino · Praça Sul"
	return "Castelo Magnolia"


## One compact quest row inside the dialogue bar: status marker, title,
## progress and the single action the state allows.
func _make_quest_row(qid: String) -> PanelContainer:
	var def: Dictionary = QuestRules.NPC_CATALOG[qid]
	var st := QuestRules.npc_quest_status(Game.my_npc_quests, qid, Game.my_level, Game.my_materials)
	var prog := QuestRules.npc_quest_progress(Game.my_npc_quests, qid, Game.my_materials)
	var target := int(def.get("target", 1))
	var repeatable := bool(def.get("repeatable", false))

	var card := PanelContainer.new()
	var is_sel := (_selected_qid == qid)
	var border := Color(0.45, 0.92, 0.58, 0.9) if st == "ready_to_turn_in" else Color(GOLD.r, GOLD.g, GOLD.b, 0.55 if st == "available" else 0.25)
	if is_sel:
		border = GOLD_BRIGHT
	elif st == "completed":
		border = Color(0.45, 0.90, 0.58, 0.35)
	elif repeatable and st == "available":
		border = Color(0.38, 0.82, 1.0, 0.7)
	var bg := Color(0.11, 0.125, 0.20, 0.96) if is_sel else MenuTheme.PANEL_INNER
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(bg, border, 8, 2 if is_sel else 1, 10, 6))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			AudioDirector.play_ui("ui_click")
			_preview_quest(qid)
			get_viewport().set_input_as_handled()
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var marker := "?"
	var marker_col := GOLD_BRIGHT
	match st:
		"ready_to_turn_in":
			marker = "?"
		"available":
			marker = "!"
			marker_col = Color(0.38, 0.82, 1.0) if repeatable else GOLD_BRIGHT
		"active":
			marker = "•"
			marker_col = Color(0.75, 0.88, 1.0)
		"completed":
			marker = "✓"
			marker_col = Color(0.45, 0.90, 0.58)
		_:
			marker = "✕"
			marker_col = MenuTheme.TEXT_SUBTLE
	row.add_child(MenuTheme.make_label(marker, 16, marker_col))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	var rep_tag := " · Repetível" if repeatable else ""
	title_row.add_child(MenuTheme.make_label(QuestRules.quest_title(qid, Game.lang) + rep_tag, 13, MenuTheme.TEXT_PRIMARY))
	if st == "active" or st == "ready_to_turn_in":
		title_row.add_child(MenuTheme.make_label("(%d/%d)" % [prog, target], 11, GOLD))
	info.add_child(title_row)
	var rw_parts: Array[String] = []
	if int(def.get("reward_exp", 0)) > 0:
		rw_parts.append("+%d EXP" % int(def["reward_exp"]))
	if int(def.get("reward_gold", 0)) > 0:
		rw_parts.append("+%d Ouro" % int(def["reward_gold"]))
	if int(def.get("reward_shards", 0)) > 0:
		rw_parts.append("+%d ETH" % int(def["reward_shards"]))
	var reward_item := QuestRules.reward_gear_for_class(qid, Game.my_class)
	if not reward_item.is_empty() and ItemRules.known_gear(reward_item):
		rw_parts.append("Item: " + ItemRules.item_name(ItemRules.make_item(reward_item, str(def.get("reward_rarity", "uncommon")))))
	info.add_child(MenuTheme.make_label(" · ".join(rw_parts), 10, MenuTheme.TEXT_SUBTLE))
	row.add_child(info)

	var accept_txt := Locale.line(Game.lang, "quest_accept")
	var turnin_txt := Locale.line(Game.lang, "quest_turnin")
	var abandon_txt := Locale.line(Game.lang, "quest_abandon")
	match st:
		"available":
			row.add_child(_action_button(qid, "accept", accept_txt if not accept_txt.is_empty() else "Aceitar", GOLD, 96, 30))
		"ready_to_turn_in":
			row.add_child(_action_button(qid, "turnin", turnin_txt if not turnin_txt.is_empty() else "Entregar", Color(0.32, 0.85, 0.50), 110, 30))
		"active":
			row.add_child(_action_button(qid, "abandon", abandon_txt if not abandon_txt.is_empty() else "Abandonar", MenuTheme.DANGER, 96, 26))
		"locked":
			var pre := str(def.get("prereq", ""))
			var lock_txt := "Bloqueada (Nv.%d)" % int(def.get("min_level", 1))
			if Game.my_level >= int(def.get("min_level", 1)) and QuestRules.NPC_CATALOG.has(pre):
				lock_txt = "Após: %s" % QuestRules.quest_title(pre, Game.lang)
			var lock_lbl := MenuTheme.make_label(lock_txt, 10, MenuTheme.TEXT_SUBTLE)
			lock_lbl.custom_minimum_size = Vector2(120, 0)
			row.add_child(lock_lbl)
	return card


func _action_button(qid: String, action_id: String, label: String, accent: Color, w: float, h: float) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(w, h)
	btn.focus_mode = Control.FOCUS_NONE
	if accent == MenuTheme.DANGER:
		MenuTheme.apply_button(btn, accent, 6, 10, 4)
	else:
		MenuTheme.apply_cta(btn, accent)
	btn.pressed.connect(func() -> void:
		_use_quest_action(qid, action_id)
	)
	return btn


func _use_quest_action(qid: String, action_id: String) -> void:
	_selected_qid = qid
	match action_id:
		"accept":
			AudioDirector.play_ui("quest_accept")
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "accept"), "%s_accept" % qid)
			Game.accept_npc_quest(qid)
		"turnin":
			AudioDirector.play_ui("quest_complete")
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "done"), "%s_done" % qid)
			_last_turnin_qid = qid
			Game.turnin_npc_quest(qid)
		"abandon":
			AudioDirector.play_ui("ui_click")
			Game.abandon_npc_quest(qid)
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "intro"), "%s_intro" % qid)
	_rebuild()


## Closes the talk and opens the NPC's service panel (shop, arena, war,
## tower, skill tree) through CastleNpcUI's role router.
func _open_service() -> void:
	var role := str(_spec.get("role", ""))
	close_dialogue()
	var npc_ui := get_tree().get_first_node_in_group("castle_npc_ui")
	if npc_ui != null and npc_ui.has_method("open_npc_by_role"):
		npc_ui.open_npc_by_role(role)


# --- scene helpers ------------------------------------------------------------

func _find_local_pawn() -> CharacterBody3D:
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p != null and p.get("arm") != null:
			return p
	return null


func _find_npc_pawn(pawn_id: int) -> CharacterBody3D:
	if pawn_id <= 0:
		return null
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as CharacterBody3D
		if p != null and p.owner_id == pawn_id:
			return p
	return null


## Warm key light on the NPC's face so the close-up reads well day or night.
func _attach_face_light() -> void:
	if _npc_pawn == null:
		return
	_free_face_light()
	_face_light = OmniLight3D.new()
	_face_light.light_color = Color(1.0, 0.86, 0.64)
	_face_light.light_energy = 1.5
	_face_light.omni_range = 5.5
	_face_light.shadow_enabled = false
	_face_light.position = _npc_pawn.global_position + Vector3(0.0, 1.0, 0.0) \
			+ (_local_pawn.global_position - _npc_pawn.global_position).normalized() * 1.1
	_npc_pawn.add_child(_face_light)


func _free_face_light() -> void:
	if _face_light != null and is_instance_valid(_face_light):
		if _face_light.get_parent() != null:
			_face_light.get_parent().remove_child(_face_light)
		_face_light.queue_free()
	_face_light = null


func _close_sibling_modals() -> void:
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


# --- layout -------------------------------------------------------------------

func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.01, 0.012, 0.025, 0.28)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(_ev: InputEvent) -> void:
		if _ev is InputEventMouseButton and (_ev as InputEventMouseButton).pressed:
			_complete_typewriter()
	)
	add_child(_backdrop)

	_bar = PanelContainer.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.045, 0.052, 0.085, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.85),
		12, 2, 22, 16
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.75)
	frame.shadow_size = 26
	frame.shadow_offset = Vector2(0, -6)
	_bar.add_theme_stylebox_override("panel", frame)
	add_child(_bar)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_bar.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.add_theme_constant_override("separation", 1)
	_name_lbl = Label.new()
	_name_lbl.add_theme_font_size_override("font_size", 21)
	_name_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	tcol.add_child(_name_lbl)
	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	tcol.add_child(_title_lbl)
	hdr.add_child(tcol)
	_replay_btn = Button.new()
	_replay_btn.text = "Ouvir novamente"
	_replay_btn.custom_minimum_size = Vector2(128, 30)
	_replay_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_replay_btn, Color(0.62, 0.86, 1.0), 8, 10, 5)
	_replay_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_replay_voice()
	)
	_replay_btn.visible = false
	hdr.add_child(_replay_btn)
	col.add_child(hdr)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.28)
	col.add_child(div)

	_text_lbl = Label.new()
	_text_lbl.add_theme_font_size_override("font_size", 16)
	_text_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_PRIMARY)
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.custom_minimum_size = Vector2(0, 56)
	_text_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	col.add_child(_text_lbl)

	_detail_lbl = Label.new()
	_detail_lbl.add_theme_font_size_override("font_size", 12)
	_detail_lbl.add_theme_color_override("font_color", Color(0.84, 0.87, 0.96))
	_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_lbl.visible = false
	col.add_child(_detail_lbl)

	_tip_lbl = Label.new()
	_tip_lbl.add_theme_font_size_override("font_size", 11)
	_tip_lbl.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.visible = false
	col.add_child(_tip_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.add_theme_font_size_override("font_size", 10)
	_hint_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_SUBTLE)
	col.add_child(_hint_lbl)

	_quest_scroll = ScrollContainer.new()
	_quest_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quest_scroll.custom_minimum_size = Vector2(0, QUEST_LIST_HEIGHT)
	col.add_child(_quest_scroll)
	_quest_box = VBoxContainer.new()
	_quest_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_box.add_theme_constant_override("separation", 5)
	_quest_scroll.add_child(_quest_box)

	_action_row = HBoxContainer.new()
	_action_row.add_theme_constant_override("separation", 8)
	col.add_child(_action_row)


func _layout() -> void:
	# Layout against this overlay's own rect. The viewport size can disagree
	# with the HUD after a window resize, and that mismatch parked the bar
	# past the bottom edge.
	if size.x < 32.0 or size.y < 32.0:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := size
	if view.x < 32.0 or view.y < 32.0:
		view = get_viewport().get_visible_rect().size
	var margin := 16.0
	var bw := minf(BAR_MAX_WIDTH, view.x - margin * 2.0)
	# Width first: wrapped dialogue text reports a real height only after
	# the bar has a usable width.
	_bar.size = Vector2(bw, maxf(_bar.size.y, 150.0))
	var max_bh := maxf(168.0, view.y - margin * 2.0 - 48.0)
	var ps := _bar.get_combined_minimum_size()
	if ps.y > max_bh:
		var shrink_by := ps.y - max_bh
		var qh := maxf(48.0, _quest_scroll.custom_minimum_size.y - shrink_by)
		_quest_scroll.custom_minimum_size = Vector2(0, qh)
		ps = _bar.get_combined_minimum_size()
	elif _quest_scroll.visible and _quest_scroll.custom_minimum_size.y < QUEST_LIST_HEIGHT:
		_quest_scroll.custom_minimum_size = Vector2(0, QUEST_LIST_HEIGHT)
		ps = _bar.get_combined_minimum_size()
	var bh := minf(max_bh, maxf(150.0, ps.y))
	_bar.size = Vector2(bw, bh)
	_bar.position = Vector2((view.x - bw) * 0.5, view.y - bh - margin)
