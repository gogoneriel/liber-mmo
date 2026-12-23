class_name SkillTreeUI
extends Control
## Visual RPG Skill Tree modal opened by the 3 Class Master NPCs in Castle Main
## Square. Players preview any Master's two classes and learn base skills,
## choose evolution branches, or respec at their own Class Master for Gold.

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT
const EMERALD := Color(0.32, 0.90, 0.56)
const CYAN := Color(0.42, 0.86, 1.0)
const LOCKED_COL := Color(0.36, 0.40, 0.50, 0.85)


class _TreeCanvas extends Control:
	var edges: Array = [] # Array of {"a": Vector2, "b": Vector2, "color": Color, "width": float}

	func _draw() -> void:
		for e in edges:
			var a: Vector2 = e["a"]
			var b: Vector2 = e["b"]
			var col: Color = e["color"]
			var w: float = float(e.get("width", 2.5))
			if absf(a.x - b.x) < 1.0 or absf(a.y - b.y) < 1.0:
				draw_line(a, b, col, w, true)
			else:
				var mid_x := (a.x + b.x) * 0.5
				draw_line(a, Vector2(mid_x, a.y), col, w, true)
				draw_line(Vector2(mid_x, a.y), Vector2(mid_x, b.y), col, w, true)
				draw_line(Vector2(mid_x, b.y), b, col, w, true)


var _open := false
var _trainer_spec: Dictionary = {}
var _trainer_code := "mestre_guerra"
var _view_class := "paladin"
var _selected_kind := "skill" # "skill" | "evo"
var _selected_slot := 1
var _selected_branch := ""
var _confirm_id := ""

var _title_lbl: Label
var _sub_lbl: Label
var _tabs_row: HBoxContainer
var _gold_lbl: Label
var _level_lbl: Label
var _respec_btn: Button
var _preview_banner: PanelContainer
var _preview_lbl: Label
var _canvas: _TreeCanvas
var _inspector_box: VBoxContainer
var _feedback_lbl: Label


func _ready() -> void:
	add_to_group("skill_tree_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	for sig in [Game.wallet_changed, Game.players_changed, Game.progression_changed, Game.quests_changed]:
		if not sig.is_connected(_refresh_if_open):
			sig.connect(_refresh_if_open)
	if not Game.mmorpg_feedback.is_connected(_on_feedback):
		Game.mmorpg_feedback.connect(_on_feedback)


func _exit_tree() -> void:
	if _open:
		Game.ui_modal_open = false
	for sig in [Game.wallet_changed, Game.players_changed, Game.progression_changed, Game.quests_changed]:
		if sig.is_connected(_refresh_if_open):
			sig.disconnect(_refresh_if_open)
	if Game.mmorpg_feedback.is_connected(_on_feedback):
		Game.mmorpg_feedback.disconnect(_on_feedback)


func is_open() -> bool:
	return _open


func _on_feedback(msg: String) -> void:
	if _open and _feedback_lbl != null:
		_feedback_lbl.text = msg


func open_for_trainer(spec: Dictionary) -> void:
	_trainer_spec = spec.duplicate(true)
	_trainer_code = str(spec.get("code", "mestre_guerra"))
	var classes := SkillProgressionRules.classes_for_trainer(_trainer_code)
	if classes.is_empty():
		classes = ["paladin", "warrior"]
	if classes.has(Game.my_class):
		_view_class = Game.my_class
	else:
		_view_class = str(classes[0])
	_selected_kind = "skill"
	_selected_slot = _first_actionable_slot(_view_class)
	_selected_branch = ""
	_confirm_id = ""
	_open = true
	visible = true
	Game.ui_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _feedback_lbl != null:
		_feedback_lbl.text = ""
	refresh()


func close_modal() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_confirm_id = ""
	Game.ui_modal_open = false


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func _refresh_if_open() -> void:
	if _open:
		refresh()


func _first_actionable_slot(cls: String) -> int:
	if cls == Game.my_class and SkillProgressionRules.trainer_teaches_class(_trainer_code, cls):
		var lv := Game.my_skill_level()
		for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
			if SkillProgressionRules.is_skill_unlocked(slot, lv) and not SkillProgressionRules.is_skill_learned(slot, Game.my_learned_skills, lv):
				return slot
	return 1


func _build_ui() -> void:
	var frame := MenuTheme.make_modal_frame(self, "Árvore de Habilidades", Vector2(930, 620), close_modal)
	var col: VBoxContainer = frame["col"]
	_title_lbl = frame["title"]

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(top_bar)

	_sub_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED)
	_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(_sub_lbl)

	_level_lbl = MenuTheme.make_label("Nv. 1", 12, CYAN)
	top_bar.add_child(_level_lbl)

	_gold_lbl = MenuTheme.make_label("Ouro: 0", 13, GOLD_BRIGHT)
	top_bar.add_child(_gold_lbl)

	_respec_btn = Button.new()
	_respec_btn.focus_mode = Control.FOCUS_NONE
	_respec_btn.custom_minimum_size = Vector2(180, 30)
	_respec_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_respec_btn, GOLD, 8, 10, 4)
	_respec_btn.pressed.connect(_on_respec_pressed)
	top_bar.add_child(_respec_btn)

	_tabs_row = HBoxContainer.new()
	_tabs_row.add_theme_constant_override("separation", 8)
	col.add_child(_tabs_row)

	_preview_banner = PanelContainer.new()
	_preview_banner.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.14, 0.11, 0.05, 0.92),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.55),
		8, 1, 12, 6
	))
	_preview_lbl = MenuTheme.make_label("", 12, GOLD_BRIGHT)
	_preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_banner.add_child(_preview_lbl)
	_preview_banner.visible = false
	col.add_child(_preview_banner)

	var body_split := HBoxContainer.new()
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_theme_constant_override("separation", 12)
	col.add_child(body_split)

	var tree_card := PanelContainer.new()
	tree_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.045, 0.052, 0.082, 0.96),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.30),
		10, 1, 8, 8
	))
	body_split.add_child(tree_card)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tree_card.add_child(scroll)

	_canvas = _TreeCanvas.new()
	_canvas.custom_minimum_size = Vector2(540, 620)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_canvas)

	var insp_card := PanelContainer.new()
	insp_card.custom_minimum_size = Vector2(310, 0)
	insp_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		MenuTheme.PANEL_INNER,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.40),
		10, 1, 14, 12
	))
	body_split.add_child(insp_card)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_card.add_child(insp_scroll)

	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 8)
	insp_scroll.add_child(_inspector_box)

	_feedback_lbl = MenuTheme.make_label("", 12, EMERALD)
	col.add_child(_feedback_lbl)


func _is_own_training_view() -> bool:
	return _view_class == Game.my_class and SkillProgressionRules.trainer_teaches_class(_trainer_code, Game.my_class)


func refresh() -> void:
	if _canvas == null:
		return
	var lang := Game.lang
	var tname := str(_trainer_spec.get("name", "Mestre de Classe"))
	var ttitle := str(_trainer_spec.get("title", "Árvore de Habilidades"))
	_title_lbl.text = "%s — %s" % [tname, Locale.line(lang, "skill_tree_title")]
	_sub_lbl.text = ttitle
	var lv := Game.my_skill_level()
	_level_lbl.text = "%s %d" % [Locale.line(lang, "level"), lv]
	_gold_lbl.text = "%s: %d" % ["Gold" if lang == "en" else "Ouro", Game.gold]

	var own_view := _is_own_training_view()
	var respec_err := SkillProgressionRules.respec_error(Game.my_evolutions, Game.gold, own_view and Game.can_respec_evolutions())
	_respec_btn.visible = own_view
	_respec_btn.text = Locale.line(lang, "hero_respec_confirm" if _confirm_id == "respec" else "hero_respec_btn") % SkillProgressionRules.RESPEC_GOLD_COST
	_respec_btn.disabled = not respec_err.is_empty()
	_respec_btn.tooltip_text = Locale.line(lang, respec_err) if not respec_err.is_empty() else Locale.line(lang, "hero_respec_tip")

	for c in _tabs_row.get_children():
		c.queue_free()
	var classes := SkillProgressionRules.classes_for_trainer(_trainer_code)
	for cls_v in classes:
		var cls := str(cls_v)
		var btn := Button.new()
		var suffix := " (Sua Classe)" if cls == Game.my_class else ""
		btn.text = SkillData.display_name(cls) + suffix
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34)
		btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_pill(btn, _view_class == cls, GOLD)
		btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_view_class = cls
			_selected_kind = "skill"
			_selected_slot = _first_actionable_slot(cls)
			_selected_branch = ""
			_confirm_id = ""
			refresh()
		)
		_tabs_row.add_child(btn)

	if not own_view:
		var my_tcode := SkillProgressionRules.trainer_for_class(Game.my_class)
		var my_tspec := CastleLayout.npc_by_code(my_tcode)
		var my_tname := str(my_tspec.get("name", "seu Mestre de Classe"))
		_preview_lbl.text = Locale.line(lang, "skill_tree_preview_hint") % [SkillData.display_name(Game.my_class), my_tname]
		_preview_banner.visible = true
	else:
		_preview_banner.visible = false

	_rebuild_tree_graph(own_view, lv)
	_rebuild_inspector(own_view, lv)


func _rebuild_tree_graph(own_view: bool, lv: int) -> void:
	for c in _canvas.get_children():
		c.queue_free()
	_canvas.edges.clear()

	var learned := Game.my_learned_skills if own_view else []
	var live_evos := SkillProgressionRules.filter_evolutions_for_level(_view_class, Game.my_evolutions, lv) if own_view else ""
	var parsed_evos := SkillData.parse_evolutions(live_evos)

	var row_h := 96.0
	var top_pad := 18.0
	var base_x := 16.0
	var base_w := 196.0
	var base_h := 66.0
	var evo_x := 272.0
	var evo_w := 248.0
	var evo_h := 30.0
	var evo_gap := 6.0
	_canvas.custom_minimum_size = Vector2(536.0, top_pad + float(SkillData.ULTIMATE_SLOT) * row_h + 16.0)

	var prev_center := Vector2.ZERO
	for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
		var sk := SkillData.get_class_slot(_view_class, slot, live_evos)
		if sk.is_empty():
			continue
		var sk_key := str(sk.get("key", ""))
		var sk_name := str(sk.get("name", sk_key))
		var unlock_lv := SkillProgressionRules.skill_unlock_level(slot)
		var sk_cost := SkillProgressionRules.skill_gold_cost(slot)
		var is_learned := own_view and SkillProgressionRules.is_skill_learned(slot, learned, lv)
		var can_learn := own_view and SkillProgressionRules.is_skill_unlocked(slot, lv) and not is_learned
		var y := top_pad + float(slot - 1) * row_h

		# Trunk line from previous tier to this skill node.
		var cur_top := Vector2(base_x + base_w * 0.5, y)
		if slot > 1:
			var line_col := GOLD if is_learned else (EMERALD if can_learn else LOCKED_COL)
			_canvas.edges.append({"a": prev_center, "b": cur_top, "color": line_col, "width": 3.0 if (is_learned or can_learn) else 2.0})
		prev_center = Vector2(base_x + base_w * 0.5, y + base_h)

		var bbtn := Button.new()
		bbtn.position = Vector2(base_x, y)
		bbtn.size = Vector2(base_w, base_h)
		bbtn.focus_mode = Control.FOCUS_NONE
		bbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bbtn.add_theme_font_size_override("font_size", 12)
		var status_tag := ""
		var accent := LOCKED_COL
		if not own_view:
			status_tag = "Nv.%d · %dg" % [unlock_lv, sk_cost] if sk_cost > 0 else "Nv.%d · Inicial" % unlock_lv
			accent = Color(0.56, 0.66, 0.84)
		elif is_learned:
			status_tag = "✓ Aprendida"
			accent = GOLD_BRIGHT
		elif can_learn:
			status_tag = "★ Aprender · %dg" % sk_cost
			accent = EMERALD
		else:
			status_tag = "Bloqueada · Nv.%d" % unlock_lv
			accent = LOCKED_COL
		var ult_tag := " [ULT]" if slot == SkillData.ULTIMATE_SLOT else ""
		bbtn.text = "[%d] %s%s\n%s" % [slot + 1, sk_name, ult_tag, status_tag]
		var selected := _selected_kind == "skill" and _selected_slot == slot
		_style_tree_node(bbtn, accent, selected, is_learned or can_learn or not own_view)
		bbtn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_selected_kind = "skill"
			_selected_slot = slot
			_selected_branch = ""
			_confirm_id = ""
			refresh()
		)
		_canvas.add_child(bbtn)

		# Evolution branches A & B
		var evos: Variant = sk.get("evolutions", {})
		if typeof(evos) == TYPE_DICTIONARY and not (evos as Dictionary).is_empty():
			var keys := (evos as Dictionary).keys()
			var evo_lv := SkillProgressionRules.evolution_unlock_level(slot)
			var evo_cost := SkillProgressionRules.evolution_gold_cost(slot)
			var chosen := str(parsed_evos.get(sk_key, ""))
			var src_pt := Vector2(base_x + base_w, y + base_h * 0.5)
			for idx in mini(2, keys.size()):
				var bcode := str(keys[idx])
				var patch: Variant = (evos as Dictionary)[keys[idx]]
				var blabel := bcode.to_upper()
				if typeof(patch) == TYPE_DICTIONARY and not str((patch as Dictionary).get("label", "")).is_empty():
					blabel = str((patch as Dictionary).get("label", bcode))
				var ey := y + float(idx) * (evo_h + evo_gap)
				var dst_pt := Vector2(evo_x, ey + evo_h * 0.5)

				var evo_open := own_view and is_learned and SkillProgressionRules.is_evolution_unlocked(slot, lv)
				var is_picked := own_view and chosen == bcode
				var can_pick := evo_open and chosen.is_empty()
				var e_accent := LOCKED_COL
				var e_tag := ""
				if not own_view:
					e_tag = "Nv.%d · %dg" % [evo_lv, evo_cost]
					e_accent = Color(0.52, 0.62, 0.80)
				elif is_picked:
					e_tag = "✓ Ativa"
					e_accent = GOLD_BRIGHT
				elif can_pick:
					e_tag = "★ %dg" % evo_cost
					e_accent = CYAN
				elif not chosen.is_empty():
					e_tag = "Outro ramo"
					e_accent = LOCKED_COL
				else:
					e_tag = "Nv.%d" % evo_lv
					e_accent = LOCKED_COL

				_canvas.edges.append({
					"a": src_pt,
					"b": dst_pt,
					"color": GOLD if is_picked else (CYAN if can_pick else LOCKED_COL),
					"width": 2.5 if (is_picked or can_pick) else 1.5,
				})

				var ebtn := Button.new()
				ebtn.position = Vector2(evo_x, ey)
				ebtn.size = Vector2(evo_w, evo_h)
				ebtn.focus_mode = Control.FOCUS_NONE
				ebtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				ebtn.add_theme_font_size_override("font_size", 11)
				ebtn.text = "↳ %s  (%s)" % [blabel, e_tag]
				var e_sel := _selected_kind == "evo" and _selected_slot == slot and _selected_branch == bcode
				_style_tree_node(ebtn, e_accent, e_sel, is_picked or can_pick or not own_view)
				ebtn.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					_selected_kind = "evo"
					_selected_slot = slot
					_selected_branch = bcode
					_confirm_id = ""
					refresh()
				)
				_canvas.add_child(ebtn)

	_canvas.queue_redraw()


func _style_tree_node(btn: Button, accent: Color, selected: bool, bright: bool) -> void:
	var bg := Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.96) if selected else Color(0.08, 0.095, 0.145, 0.94 if bright else 0.65)
	var border := GOLD_BRIGHT if selected else accent
	var bw := 2 if selected else 1
	var normal := MenuTheme.flat_box(bg, border, 8, bw, 10, 4)
	var hover := MenuTheme.flat_box(bg.lightened(0.08), border.lightened(0.18), 8, bw, 10, 4)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_color_override("font_color", Color.WHITE if bright or selected else Color(0.62, 0.65, 0.74))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


func _rebuild_inspector(own_view: bool, lv: int) -> void:
	for c in _inspector_box.get_children():
		c.queue_free()
	var lang := Game.lang
	var live_evos := SkillProgressionRules.filter_evolutions_for_level(_view_class, Game.my_evolutions, lv) if own_view else ""
	var sk := SkillData.get_class_slot(_view_class, _selected_slot, live_evos)
	if sk.is_empty():
		_inspector_box.add_child(MenuTheme.make_label("Selecione um nó na árvore.", 13, MenuTheme.TEXT_MUTED))
		return

	var sk_key := str(sk.get("key", ""))
	var sk_name := str(sk.get("name", sk_key))
	var parsed_evos := SkillData.parse_evolutions(live_evos)

	if _selected_kind == "evo" and not _selected_branch.is_empty():
		var evos: Dictionary = sk.get("evolutions", {}) as Dictionary
		var patch: Dictionary = evos.get(_selected_branch, {}) as Dictionary
		var blabel := str(patch.get("label", _selected_branch.capitalize()))
		_inspector_box.add_child(MenuTheme.make_label("EVOLUÇÃO · %s" % sk_name, 11, CYAN))
		_inspector_box.add_child(MenuTheme.make_label(blabel, 18, GOLD_BRIGHT))
		var evo_lv := SkillProgressionRules.evolution_unlock_level(_selected_slot)
		var evo_cost := SkillProgressionRules.evolution_gold_cost(_selected_slot)
		_inspector_box.add_child(MenuTheme.make_label("Requisito: Nível %d · Habilidade base aprendida" % evo_lv, 12, MenuTheme.TEXT_PRIMARY))
		_inspector_box.add_child(MenuTheme.make_label("Custo de Treino: %d Ouro" % evo_cost, 12, GOLD))

		# Preview evolved stats by applying this branch temporarily.
		var preview_sk := SkillData.get_class_slot(_view_class, _selected_slot, "%s=%s" % [sk_key, _selected_branch])
		_append_skill_stats(_inspector_box, preview_sk)

		var note := MenuTheme.make_label(Locale.line(lang, "hero_evo_pick_tip"), 11, MenuTheme.TEXT_MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(note)

		if own_view:
			var chosen := str(parsed_evos.get(sk_key, ""))
			if chosen == _selected_branch:
				_inspector_box.add_child(MenuTheme.make_label("✓ Evolução ativa neste personagem.", 13, EMERALD))
			elif not chosen.is_empty():
				_inspector_box.add_child(MenuTheme.make_label("Outro ramo já escolhido. Use Redistribuir (100g) para trocar.", 12, Color(1.0, 0.72, 0.45)))
			else:
				var err := SkillProgressionRules.pick_evolution_error(
					Game.my_class, Game.my_evolutions, Game.my_learned_skills,
					sk_key, _selected_branch, lv, Game.gold, Game.is_near_my_class_trainer()
				)
				var pick_id := "evo:%s=%s" % [sk_key, _selected_branch]
				var act := Button.new()
				act.custom_minimum_size = Vector2(0, 40)
				act.focus_mode = Control.FOCUS_NONE
				act.disabled = not err.is_empty()
				if _confirm_id == pick_id:
					act.text = "Confirmar Evolução (-%d Ouro)" % evo_cost
				else:
					act.text = "Desbloquear Evolução (%d Ouro)" % evo_cost
				MenuTheme.apply_cta(act, CYAN if err.is_empty() else LOCKED_COL)
				act.pressed.connect(func() -> void:
					AudioDirector.play_ui("ui_click")
					if _confirm_id != pick_id:
						_confirm_id = pick_id
						refresh()
						return
					_confirm_id = ""
					Game.pick_my_evolution(sk_key, _selected_branch)
					refresh()
				)
				_inspector_box.add_child(act)
				if not err.is_empty():
					var elbl := MenuTheme.make_label(Locale.line(lang, err), 11, Color(1.0, 0.62, 0.48))
					elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					_inspector_box.add_child(elbl)
		else:
			var plbl := MenuTheme.make_label("Modo visualização. Fale com o Mestre da sua classe para treinar.", 12, MenuTheme.TEXT_MUTED)
			plbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_inspector_box.add_child(plbl)
		return

	# Base Skill Inspector
	var tier_lbl := "ULTIMATE · TECLA %d" % (_selected_slot + 1) if _selected_slot == SkillData.ULTIMATE_SLOT else "HABILIDADE · TECLA %d" % (_selected_slot + 1)
	_inspector_box.add_child(MenuTheme.make_label(tier_lbl, 11, GOLD))
	_inspector_box.add_child(MenuTheme.make_label(sk_name, 19, GOLD_BRIGHT))
	var desc := str(sk.get("desc", ""))
	if not desc.is_empty():
		var dlbl := MenuTheme.make_label(desc, 12, MenuTheme.TEXT_PRIMARY)
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(dlbl)

	_append_skill_stats(_inspector_box, sk)

	var unlock_lv := SkillProgressionRules.skill_unlock_level(_selected_slot)
	var sk_cost := SkillProgressionRules.skill_gold_cost(_selected_slot)
	_inspector_box.add_child(MenuTheme.make_label("Nível Necessário: %d" % unlock_lv, 12, CYAN))
	_inspector_box.add_child(MenuTheme.make_label("Custo de Treino: %s" % ("%d Ouro" % sk_cost if sk_cost > 0 else "Grátis (Inicial)"), 12, GOLD))

	if own_view:
		var is_learned := SkillProgressionRules.is_skill_learned(_selected_slot, Game.my_learned_skills, lv)
		if is_learned:
			_inspector_box.add_child(MenuTheme.make_label("✓ Habilidade aprendida e ativa na barra!", 13, EMERALD))
		else:
			var err := SkillProgressionRules.learn_skill_error(
				_selected_slot, Game.my_learned_skills, lv, Game.gold, Game.is_near_my_class_trainer()
			)
			var lbtn := Button.new()
			lbtn.text = "Aprender Habilidade (%d Ouro)" % sk_cost
			lbtn.custom_minimum_size = Vector2(0, 42)
			lbtn.focus_mode = Control.FOCUS_NONE
			lbtn.disabled = not err.is_empty()
			MenuTheme.apply_cta(lbtn, EMERALD if err.is_empty() else LOCKED_COL)
			lbtn.pressed.connect(func() -> void:
				AudioDirector.play_ui("ui_confirm")
				Game.learn_my_skill(_selected_slot)
				refresh()
			)
			_inspector_box.add_child(lbtn)
			if not err.is_empty():
				var elbl := MenuTheme.make_label(Locale.line(lang, err), 11, Color(1.0, 0.62, 0.48))
				elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_inspector_box.add_child(elbl)
	else:
		var plbl := MenuTheme.make_label("Modo visualização. Fale com o Mestre da sua classe para aprender.", 12, MenuTheme.TEXT_MUTED)
		plbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(plbl)


func _append_skill_stats(box: VBoxContainer, sk: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.055, 0.064, 0.102, 0.92),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.22),
		8, 1, 10, 8
	))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.add_child(MenuTheme.make_label("MP: %d  ·  Recarga: %.0fs" % [int(sk.get("mp", 0)), float(sk.get("cooldown", 0.0))], 12, MenuTheme.TEXT_PRIMARY))
	if sk.has("damage"):
		var b: Vector2i = sk["damage"]
		var kind := " mágico" if str(sk.get("damage_type", "physical")) == "magic" else ""
		v.add_child(MenuTheme.make_label("Dano%s: %d–%d" % [kind, b.x, b.y], 12, Color(1.0, 0.78, 0.48)))
	if sk.has("heal"):
		var h: Vector2i = sk["heal"]
		v.add_child(MenuTheme.make_label("Cura: %d–%d" % [h.x, h.y], 12, EMERALD))
	if float(sk.get("range", 0.0)) > 0.0:
		v.add_child(MenuTheme.make_label("Alcance: %.0f m" % float(sk["range"]), 12, MenuTheme.TEXT_MUTED))
	if sk.has("radius"):
		v.add_child(MenuTheme.make_label("Raio de Área: %.0f m" % float(sk["radius"]), 12, MenuTheme.TEXT_MUTED))
	if sk.has("stun"):
		v.add_child(MenuTheme.make_label("Atordoamento: %.1f s" % float(sk["stun"]), 12, CYAN))
	if sk.has("root"):
		v.add_child(MenuTheme.make_label("Enraizamento: %.1f s" % float(sk["root"]), 12, CYAN))
	if sk.has("silence"):
		v.add_child(MenuTheme.make_label("Silêncio: %.1f s" % float(sk["silence"]), 12, CYAN))
	if sk.has("slow"):
		v.add_child(MenuTheme.make_label("Lentidão: %d%% (%.1f s)" % [int(round(float(sk["slow"]) * 100.0)), float(sk.get("slow_time", 0.0))], 12, CYAN))
	if sk.has("dot"):
		v.add_child(MenuTheme.make_label("Dano contínuo: %.0f/s (%.1f s)" % [float(sk["dot"]), float(sk.get("dot_time", 0.0))], 12, Color(1.0, 0.62, 0.48)))
	card.add_child(v)
	box.add_child(card)


func _on_respec_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if _confirm_id != "respec":
		_confirm_id = "respec"
		refresh()
		return
	_confirm_id = ""
	Game.respec_my_evolutions()
	refresh()
