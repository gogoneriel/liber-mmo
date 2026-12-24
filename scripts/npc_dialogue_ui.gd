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
const QUEST_LIST_HEIGHT := 108.0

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
	_speak(NpcDialogue.greeting(_npc_code()), "greet")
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
	close_btn.text = "Encerrar conversa (Esc)"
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
	var border := Color(0.45, 0.92, 0.58, 0.9) if st == "ready_to_turn_in" else Color(GOLD.r, GOLD.g, GOLD.b, 0.55 if st == "available" else 0.25)
	if st == "completed":
		border = Color(0.45, 0.90, 0.58, 0.35)
	elif repeatable and st == "available":
		border = Color(0.38, 0.82, 1.0, 0.7)
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, border, 8, 1, 10, 6))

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
	title_row.add_child(MenuTheme.make_label(str(def.get("title", qid)) + rep_tag, 13, MenuTheme.TEXT_PRIMARY))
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
	var reward_item := str(def.get("reward_item", ""))
	if not reward_item.is_empty() and ItemRules.known_gear(reward_item):
		rw_parts.append("Item: " + ItemRules.item_name(ItemRules.make_item(reward_item)))
	info.add_child(MenuTheme.make_label(" · ".join(rw_parts), 10, MenuTheme.TEXT_SUBTLE))
	row.add_child(info)

	match st:
		"available":
			row.add_child(_action_button(qid, "Aceitar", GOLD, 96, 30))
		"ready_to_turn_in":
			row.add_child(_action_button(qid, "Entregar", Color(0.32, 0.85, 0.50), 110, 30))
		"active":
			row.add_child(_action_button(qid, "Abandonar", MenuTheme.DANGER, 96, 26))
		"locked":
			var pre := str(def.get("prereq", ""))
			var lock_txt := "Bloqueada (Nv.%d)" % int(def.get("min_level", 1))
			if Game.my_level >= int(def.get("min_level", 1)) and QuestRules.NPC_CATALOG.has(pre):
				lock_txt = "Após: %s" % str((QuestRules.NPC_CATALOG[pre] as Dictionary).get("title", pre))
			var lock_lbl := MenuTheme.make_label(lock_txt, 10, MenuTheme.TEXT_SUBTLE)
			lock_lbl.custom_minimum_size = Vector2(120, 0)
			row.add_child(lock_lbl)
	return card


func _action_button(qid: String, label: String, accent: Color, w: float, h: float) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(w, h)
	btn.focus_mode = Control.FOCUS_NONE
	if accent == MenuTheme.DANGER:
		MenuTheme.apply_button(btn, accent, 6, 10, 4)
	else:
		MenuTheme.apply_cta(btn, accent)
	btn.pressed.connect(func() -> void:
		_use_quest_action(qid, label)
	)
	return btn


func _use_quest_action(qid: String, action: String) -> void:
	match action:
		"Aceitar":
			AudioDirector.play_ui("quest_accept")
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "accept"), "%s_accept" % qid)
			Game.accept_npc_quest(qid)
		"Entregar":
			AudioDirector.play_ui("quest_complete")
			_speak(NpcDialogue.quest_line(_npc_code(), qid, "done"), "%s_done" % qid)
			_last_turnin_qid = qid
			Game.turnin_npc_quest(qid)
		"Abandonar":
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
	_text_lbl.custom_minimum_size = Vector2(0, 66)
	_text_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	col.add_child(_text_lbl)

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
	var view := get_viewport().get_visible_rect().size
	var bw := minf(BAR_MAX_WIDTH, view.x - 40.0)
	# The quest list is the flexible part of the bar: it scrolls, so when the
	# full content would run past the bottom edge the list shrinks (down to a
	# two-card minimum) and the whole bar, footer included, stays on screen.
	var max_bh := view.y - 110.0
	var ps := _bar.get_combined_minimum_size()
	if ps.y > max_bh:
		var shrink_by := ps.y - max_bh
		var qh := maxf(56.0, QUEST_LIST_HEIGHT - shrink_by)
		_quest_scroll.custom_minimum_size = Vector2(0, qh)
		ps = _bar.get_combined_minimum_size()
	elif _quest_scroll.custom_minimum_size.y < QUEST_LIST_HEIGHT:
		_quest_scroll.custom_minimum_size = Vector2(0, QUEST_LIST_HEIGHT)
		ps = _bar.get_combined_minimum_size()
	var bh := maxf(150.0, ps.y)
	_bar.size = Vector2(bw, bh)
	_bar.position = Vector2((view.x - bw) * 0.5, view.y - bh - 26.0)
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
