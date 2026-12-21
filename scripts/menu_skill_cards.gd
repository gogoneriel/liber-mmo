class_name MenuSkillCards
extends PanelContainer
## Class skill showcase. Lists the universal Golpe plus all 6 class skills
## from SkillData with their unlock levels, live evolved stat summaries, and
## click-to-preview triggers for the 3D stage. Preview only: evolutions are
## picked in game, so a branch chip here never changes the character.

signal skill_preview_requested(skill_key: String, skill: Dictionary)

var _class_code := "paladin"
var _lang := "pt-BR"
## Branches shown on the cards (a preview; starts at the character's picks).
var _evolution_picks := {}
## The saved character's own picks and level. Level 0: no saved character.
var _char_picks := {}
var _char_level := 0
var _active_skill_key := ""

var _title_lbl: Label
var _hint_lbl: Label
var _cards_box: VBoxContainer
var _card_panels := {}
var _card_emblems := {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(360, 0)
	add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 14, 1, 12, 12))
	_build_ui()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_title_lbl = MenuTheme.make_label("Habilidades & Evoluções", 16, MenuTheme.GOLD)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_lbl)
	_hint_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_SUBTLE, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_hint_lbl)
	root.add_child(header)

	var sep := ColorRect.new()
	sep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25)
	sep.custom_minimum_size = Vector2(0, 1)
	root.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_cards_box = VBoxContainer.new()
	_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_cards_box)


func set_language(lang: String) -> void:
	_lang = lang
	if _title_lbl != null:
		_title_lbl.text = Locale.line(_lang, "skills_title")
	if _hint_lbl != null:
		_hint_lbl.text = Locale.line(_lang, "skills_preview_hint")
	_rebuild_cards()


func set_class(class_code: String, clear_picks: bool = true) -> void:
	_class_code = SkillData.normalize_class(class_code)
	if clear_picks:
		_evolution_picks = _char_picks.duplicate()
		_active_skill_key = ""
	_rebuild_cards()


## Show a saved character's level and picks. Level 0 clears it (create form).
func set_character(evo_str: String, level: int) -> void:
	var picks := SkillData.parse_evolutions(SkillData.sanitize_evolutions(_class_code, evo_str))
	var lv := maxi(0, level)
	if picks == _char_picks and lv == _char_level:
		return
	_char_picks = picks
	_char_level = lv
	_evolution_picks = _char_picks.duplicate()
	_rebuild_cards()


func _rebuild_cards() -> void:
	if _cards_box == null:
		return
	for child in _cards_box.get_children():
		_cards_box.remove_child(child)
		child.queue_free()
	_card_panels.clear()
	_card_emblems.clear()

	# Slot 1: Universal Golpe (tailored to class delivery)
	var golpe := _golpe_descriptor()
	_cards_box.add_child(_make_skill_card("golpe", 1, golpe, false))

	# Slots 2..7: Class kit skills
	var kit: Array = SkillData.get_kit(_class_code)
	for i in kit.size():
		var base_skill: Dictionary = kit[i]
		var key := str(base_skill.get("key", ""))
		var picked := str(_evolution_picks.get(key, ""))
		var active_skill := SkillData.apply_evolution(base_skill, picked)
		_cards_box.add_child(_make_skill_card(key, i + 2, active_skill, i == kit.size() - 1))


func _golpe_descriptor() -> Dictionary:
	if _class_code == "archer":
		return SkillData.basic_arrow()
	if _class_code == "white_mage" or _class_code == "black_mage":
		return SkillData.basic_bolt(_class_code)
	var g := SkillData.get_slot(0)
	g["key"] = "golpe"
	g["mp"] = 0
	g["damage"] = Vector2i(SkillData.ATTACK_DAMAGE, SkillData.ATTACK_DAMAGE)
	g["damage_type"] = "physical"
	return g


func _make_skill_card(key: String, slot_num: int, skill: Dictionary, is_special: bool) -> PanelContainer:
	var accent := MenuIcons.skill_accent(_class_code, skill)
	var is_selected := key == _active_skill_key

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := Color(accent.r * 0.14 + 0.05, accent.g * 0.14 + 0.055, accent.b * 0.14 + 0.085, 0.96) if is_selected else MenuTheme.PANEL_INNER
	var border := MenuTheme.GOLD if is_selected else (Color(accent.r, accent.g, accent.b, 0.55) if is_special else Color(0.75, 0.80, 0.94, 0.16))
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(bg, border, 9, 2 if is_selected else 1, 9, 5))
	_card_panels[key] = card

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(outer)

	# Clickable header area (triggers 3D preview animation)
	var header_btn := Button.new()
	header_btn.flat = true
	header_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	header_btn.custom_minimum_size = Vector2(0, 40)
	header_btn.pressed.connect(_on_skill_clicked.bind(key, skill))
	var empty_style := StyleBoxEmpty.new()
	var hover_style := MenuTheme.flat_box(Color(1.0, 1.0, 1.0, 0.05), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25), 7, 1, 4, 2)
	header_btn.add_theme_stylebox_override("normal", empty_style)
	header_btn.add_theme_stylebox_override("hover", hover_style)
	header_btn.add_theme_stylebox_override("pressed", hover_style)
	header_btn.add_theme_stylebox_override("focus", empty_style)
	outer.add_child(header_btn)

	var top_row := HBoxContainer.new()
	top_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 9)
	header_btn.add_child(top_row)

	# Framed icon + hotkey number overlay
	var icon_wrap := Control.new()
	icon_wrap.custom_minimum_size = Vector2(38, 38)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var emblem := MenuIcons.SkillEmblem.new(key, skill, accent, 38.0)
	emblem.highlighted = is_selected
	emblem.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_wrap.add_child(emblem)
	_card_emblems[key] = emblem

	var key_badge := PanelContainer.new()
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_badge.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.03, 0.04, 0.07, 0.92), MenuTheme.GOLD_DIM, 4, 1, 4, 0))
	key_badge.position = Vector2(2, 2)
	key_badge.add_child(MenuTheme.make_label(str(slot_num), 10, MenuTheme.GOLD_BRIGHT))
	icon_wrap.add_child(key_badge)
	top_row.add_child(icon_wrap)

	# Title, stats & effect text
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	top_row.add_child(info)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 6)
	var name_col := MenuTheme.GOLD_BRIGHT if is_special else MenuTheme.TEXT_PRIMARY
	var title_text := str(skill.get("name", "Golpe"))
	if is_special:
		title_text += "  ★"
	var name_lbl := MenuTheme.make_label(title_text, 14, name_col)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(name_lbl)

	# Compact stat chips
	var mp := int(skill.get("mp", 0))
	var cd := float(skill.get("cooldown", 0.0))
	var stat_bits: PackedStringArray = []
	if mp > 0:
		stat_bits.append("MP %d" % mp)
	if int(skill.get("shards", 0)) > 0:
		stat_bits.append("%d ETH" % int(skill["shards"]))
	if cd > 0.0:
		stat_bits.append("%ss" % _fmt_num(cd))
	var rng := float(skill.get("range", 0.0))
	if rng > 0.0:
		stat_bits.append("%sm" % _fmt_num(rng))
	var stat_lbl := MenuTheme.make_label(" · ".join(stat_bits), 11, Color(0.66, 0.84, 1.0))
	title_row.add_child(stat_lbl)
	var bar_slot := slot_num - 1
	var unlock_lv := SkillProgressionRules.skill_unlock_level(bar_slot)
	var open := _char_level > 0 and _char_level >= unlock_lv
	var lv_col := Color(0.45, 0.92, 0.62) if open else (MenuTheme.TEXT_MUTED if _char_level > 0 else MenuTheme.GOLD)
	title_row.add_child(MenuTheme.make_label(Locale.line(_lang, "skill_unlock_at") % unlock_lv, 11, lv_col))
	info.add_child(title_row)

	var desc_lbl := MenuTheme.make_label(_describe_skill(skill), 11, MenuTheme.TEXT_MUTED)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc_lbl)

	# Inline Evolution branch toggles
	var evos: Variant = skill.get("evolutions", {})
	if evos is Dictionary and not (evos as Dictionary).is_empty():
		var evo_row := HBoxContainer.new()
		evo_row.add_theme_constant_override("separation", 6)
		var evo_lv := SkillProgressionRules.evolution_unlock_level(slot_num - 1)
		var evo_tag := MenuTheme.make_label("%s %s" % [Locale.line(_lang, "evo_tag"), Locale.line(_lang, "skill_unlock_at") % evo_lv], 10, MenuTheme.GOLD)
		evo_tag.custom_minimum_size = Vector2(54, 0)
		evo_row.add_child(evo_tag)
		var picked := str(_evolution_picks.get(key, ""))
		var owned := str(_char_picks.get(key, ""))
		for branch_id in (evos as Dictionary):
			var patch: Dictionary = (evos as Dictionary)[branch_id]
			var b_id := str(branch_id)
			var is_picked := b_id == picked
			var pill := Button.new()
			pill.text = str(patch.get("label", b_id)) + ("  ✓" if b_id == owned else "")
			pill.tooltip_text = Locale.line(_lang, "skills_preview_hint")
			pill.toggle_mode = true
			pill.button_pressed = is_picked
			pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pill.add_theme_font_size_override("font_size", 11)
			MenuTheme.apply_pill(pill, is_picked, accent)
			pill.pressed.connect(_on_evolution_toggled.bind(key, b_id))
			evo_row.add_child(pill)
		outer.add_child(evo_row)

	return card


func _on_skill_clicked(key: String, skill: Dictionary) -> void:
	_active_skill_key = key
	_rebuild_cards()
	skill_preview_requested.emit(key, skill)


## A preview of the branch on the cards and the stage. The character keeps its picks.
func _on_evolution_toggled(skill_key: String, branch_id: String) -> void:
	AudioDirector.play_ui("ui_click")
	if str(_evolution_picks.get(skill_key, "")) == branch_id:
		_evolution_picks.erase(skill_key)
	else:
		_evolution_picks[skill_key] = branch_id
	_active_skill_key = skill_key
	_rebuild_cards()
	for skill in SkillData.get_kit(_class_code):
		if str(skill.get("key", "")) == skill_key:
			var evolved := SkillData.apply_evolution(skill, str(_evolution_picks.get(skill_key, "")))
			skill_preview_requested.emit(skill_key, evolved)
			break


func _describe_skill(skill: Dictionary) -> String:
	var parts: PackedStringArray = []
	if skill.has("damage"):
		var d: Vector2i = skill["damage"]
		var dtype := Locale.line(_lang, "stat_magic") if str(skill.get("damage_type", "physical")) == "magic" else Locale.line(_lang, "stat_phys")
		parts.append("%s %d (%s)" % [Locale.line(_lang, "stat_dmg"), d.x, dtype])
	if skill.has("heal"):
		var h: Vector2i = skill["heal"]
		parts.append("%s %d" % [Locale.line(_lang, "stat_heal"), h.x])
	if skill.has("radius"):
		parts.append("%s %sm" % [Locale.line(_lang, "stat_radius"), _fmt_num(float(skill["radius"]))])
	if skill.has("pull"):
		parts.append(Locale.line(_lang, "stat_pull"))
	if skill.has("root"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_root"), _fmt_num(float(skill["root"]))])
	if skill.has("stun"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_stun"), _fmt_num(float(skill["stun"]))])
	if skill.has("silence"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_silence"), _fmt_num(float(skill["silence"]))])
	if skill.has("blind"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_blind"), _fmt_num(float(skill["blind"]))])
	if skill.has("sleep"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_sleep"), _fmt_num(float(skill["sleep"]))])
	if skill.has("slow"):
		parts.append("%s %d%% (%ss)" % [Locale.line(_lang, "stat_slow"), int(round(float(skill["slow"]) * 100.0)), _fmt_num(float(skill.get("slow_time", 0.0)))])
	if skill.has("aegis"):
		parts.append("-%d%% ×%d (%ss)" % [int(round(float(skill["aegis"]) * 100.0)), int(skill.get("aegis_charges", 3)), _fmt_num(float(skill.get("aegis_time", 10.0)))])
	if skill.has("leech"):
		parts.append("%d%% %s (%ss)" % [int(round(float(skill["leech"]) * 100.0)), Locale.line(_lang, "stat_leech"), _fmt_num(float(skill.get("leech_time", 60.0)))])
	if skill.has("skill_ward"):
		parts.append("%d %s" % [int(skill["skill_ward"]), Locale.line(_lang, "stat_ward")])
	if skill.has("absorb"):
		parts.append("%s %d" % [Locale.line(_lang, "stat_absorb"), int(skill["absorb"])])
	if skill.has("pulse"):
		parts.append("%d/s × %ss" % [int(skill["pulse"]), _fmt_num(float(skill.get("pulse_time", 10.0)))])
	if skill.has("regen"):
		parts.append("+%d%% HP/s (%ss)" % [int(round(float(skill["regen"]) * 100.0)), _fmt_num(float(skill.get("regen_time", 60.0)))])
	if skill.has("hot"):
		parts.append("+%d HP/s (%ss)" % [int(skill["hot"]), _fmt_num(float(skill.get("hot_time", 60.0)))])
	if skill.has("crit_chance"):
		parts.append("+%d%% Crit ×%s" % [int(round(float(skill["crit_chance"]) * 100.0)), _fmt_num(float(skill.get("crit_mult", 1.5)))])
	if skill.has("haste"):
		parts.append("+%d%% %s" % [int(round(float(skill["haste"]) * 100.0)), Locale.line(_lang, "stat_speed")])
	if skill.has("damage_bonus"):
		parts.append("+%d%% %s" % [int(round(float(skill["damage_bonus"]) * 100.0)), Locale.line(_lang, "stat_dmg")])
	if skill.has("stealth"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_stealth"), _fmt_num(float(skill["stealth"]))])
	if skill.has("clones"):
		parts.append("%d %s (%ss)" % [int(skill["clones"]), Locale.line(_lang, "stat_clones"), _fmt_num(float(skill.get("clone_time", 30.0)))])
	if skill.has("trap_damage"):
		parts.append("%s %d (%sm)" % [Locale.line(_lang, "stat_trap"), int(skill["trap_damage"]), _fmt_num(float(skill.get("trap_radius", 3.0)))])
	if bool(skill.get("cast_under_cc", false)):
		parts.append(Locale.line(_lang, "stat_cc_break"))
	if skill.has("cleanse"):
		parts.append(Locale.line(_lang, "stat_cleanse_all") if int(skill["cleanse"]) > 1 else Locale.line(_lang, "stat_cleanse"))
	if skill.has("immune_time"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_immune"), _fmt_num(float(skill["immune_time"]))])
	if skill.has("sanctuary_hp"):
		parts.append("+%d HP / +%d MP/s (%ss)" % [int(skill["sanctuary_hp"]), int(skill.get("sanctuary_mp", 0)), _fmt_num(float(skill.get("sanctuary_time", 5.0)))])
	if skill.has("mana_shield"):
		parts.append("%d%% MP %s (%ss)" % [int(round(float(skill["mana_shield"]) * 100.0)), Locale.line(_lang, "stat_absorb"), _fmt_num(float(skill.get("mana_shield_time", 120.0)))])
	if skill.has("shrink"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_shrink"), _fmt_num(float(skill["shrink"]))])
	if skill.has("dot"):
		parts.append("%d/s × %ss" % [int(skill["dot"]), _fmt_num(float(skill.get("dot_time", 4.0)))])
	return " · ".join(parts)


static func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(int(roundf(v)))
	return "%.1f" % v
