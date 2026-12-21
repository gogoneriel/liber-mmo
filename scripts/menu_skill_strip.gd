class_name MenuSkillStrip
extends VBoxContainer
## Compact clickable skill-icon showcase used inside the clean floating right
## panels on Character Select and New Hero creation. Shows Golpe + all 6 class
## skills as framed icons; clicking any icon triggers the live 3D animation/VFX
## preview and updates the concise 2-line skill readout below.

signal skill_preview_requested(skill_key: String, skill: Dictionary)

var _class_code := "paladin"
var _lang := "pt-BR"
var _active_key := ""
var _char_level := 0

var _hdr_lbl: Label
var _grid: GridContainer
var _detail_panel: PanelContainer
var _detail_title: Label
var _detail_meta: Label
var _detail_desc: Label
var _entries: Array[Dictionary] = []
var _buttons := {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_ui()


func _build_ui() -> void:
	_hdr_lbl = MenuTheme.make_label("Skills", 12, MenuTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_hdr_lbl)

	var grid_center := HBoxContainer.new()
	grid_center.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(grid_center)

	_grid = GridContainer.new()
	_grid.columns = 7
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	grid_center.add_child(_grid)

	_detail_panel = PanelContainer.new()
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.036, 0.046, 0.084, 0.90),
		Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.28),
		8,
		1,
		10,
		8
	))
	add_child(_detail_panel)

	var dcol := VBoxContainer.new()
	dcol.add_theme_constant_override("separation", 3)
	_detail_panel.add_child(dcol)

	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	_detail_title = MenuTheme.make_label("", 13, MenuTheme.GOLD_BRIGHT)
	_detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_meta = MenuTheme.make_label("", 11, Color(0.68, 0.85, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	drow.add_child(_detail_title)
	drow.add_child(_detail_meta)
	dcol.add_child(drow)

	_detail_desc = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dcol.add_child(_detail_desc)


func set_language(lang: String) -> void:
	_lang = lang
	if _hdr_lbl != null:
		_hdr_lbl.text = Locale.line(_lang, "panel_skills")
	_rebuild()


func set_class(class_code: String, char_level: int = 0) -> void:
	var normalized := SkillData.normalize_class(class_code)
	var changed := normalized != _class_code
	_class_code = normalized
	_char_level = maxi(0, char_level)
	if changed or _active_key.is_empty():
		var kit: Array = SkillData.get_kit(_class_code)
		_active_key = str((kit[0] as Dictionary).get("key", "golpe")) if not kit.is_empty() else "golpe"
	_rebuild()


func _rebuild() -> void:
	if _grid == null:
		return
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_entries.clear()

	# Slot 1: Golpe + Slots 2..7: Class skills
	_entries.append({"key": "golpe", "slot": 1, "skill": _golpe_descriptor(), "special": false})
	var kit: Array = SkillData.get_kit(_class_code)
	for i in kit.size():
		var s: Dictionary = kit[i]
		_entries.append({
			"key": str(s.get("key", "")),
			"slot": i + 2,
			"skill": s,
			"special": i == kit.size() - 1,
		})

	var active_entry: Dictionary = _entries[0]
	for entry in _entries:
		if str(entry["key"]) == _active_key:
			active_entry = entry
	for entry in _entries:
		var key := str(entry["key"])
		var skill: Dictionary = entry["skill"]
		var accent := MenuIcons.skill_accent(_class_code, skill)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(36, 36)
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = false
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# One uniform resting look: no per-skill accent borders, or idle icons
		# read as already selected. Only hover marks the button.
		var st := MenuTheme.flat_box(Color(0.05, 0.06, 0.10, 0.92), Color(0.75, 0.80, 0.94, 0.24), 7, 1, 2, 2)
		var hover := MenuTheme.flat_box(Color(accent.r * 0.18 + 0.08, accent.g * 0.18 + 0.08, accent.b * 0.18 + 0.12, 0.98), MenuTheme.GOLD, 7, 2, 2, 2)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("focus", st)
		btn.mouse_entered.connect(_show_detail.bind(key))
		btn.pressed.connect(_on_icon_pressed.bind(key, skill))

		var emblem := MenuIcons.SkillEmblem.new(key, skill, accent, 30.0)
		emblem.highlighted = false
		emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(emblem)

		_grid.add_child(btn)
		_buttons[key] = btn

	_render_detail(active_entry)


func _show_detail(key: String) -> void:
	for entry in _entries:
		if str(entry["key"]) == key:
			_active_key = key
			_render_detail(entry)
			return


func _on_icon_pressed(key: String, skill: Dictionary) -> void:
	_show_detail(key)
	skill_preview_requested.emit(key, skill)


func _render_detail(entry: Dictionary) -> void:
	var skill: Dictionary = entry["skill"]
	var slot_num := int(entry["slot"])
	var is_special := bool(entry["special"])
	var sname := str(skill.get("name", "Golpe"))
	if is_special:
		sname += "  ★"
	_detail_title.text = sname

	var bits: PackedStringArray = []
	var mp := int(skill.get("mp", 0))
	if mp > 0:
		bits.append("MP %d" % mp)
	var cd := float(skill.get("cooldown", 0.0))
	if cd > 0.0:
		bits.append("%ss" % _fmt_num(cd))
	var unlock_lv := SkillProgressionRules.skill_unlock_level(slot_num - 1)
	bits.append(Locale.line(_lang, "skill_unlock_at") % unlock_lv)
	_detail_meta.text = " · ".join(bits)
	_detail_desc.text = _describe_skill(skill)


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
		parts.append("%s %d%%" % [Locale.line(_lang, "stat_slow"), int(round(float(skill["slow"]) * 100.0))])
	if skill.has("aegis"):
		parts.append("-%d%% ×%d" % [int(round(float(skill["aegis"]) * 100.0)), int(skill.get("aegis_charges", 3))])
	if skill.has("leech"):
		parts.append("%d%% %s" % [int(round(float(skill["leech"]) * 100.0)), Locale.line(_lang, "stat_leech")])
	if skill.has("skill_ward"):
		parts.append("%d %s" % [int(skill["skill_ward"]), Locale.line(_lang, "stat_ward")])
	if skill.has("absorb"):
		parts.append("%s %d" % [Locale.line(_lang, "stat_absorb"), int(skill["absorb"])])
	if skill.has("pulse"):
		parts.append("%d/s × %ss" % [int(skill["pulse"]), _fmt_num(float(skill.get("pulse_time", 10.0)))])
	if skill.has("hot"):
		parts.append("+%d HP/s" % int(skill["hot"]))
	if skill.has("crit_chance"):
		parts.append("+%d%% Crit" % int(round(float(skill["crit_chance"]) * 100.0)))
	if skill.has("haste"):
		parts.append("+%d%% %s" % [int(round(float(skill["haste"]) * 100.0)), Locale.line(_lang, "stat_speed")])
	if skill.has("stealth"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_stealth"), _fmt_num(float(skill["stealth"]))])
	if skill.has("clones"):
		parts.append("%d %s" % [int(skill["clones"]), Locale.line(_lang, "stat_clones")])
	if skill.has("trap_damage"):
		parts.append("%s %d" % [Locale.line(_lang, "stat_trap"), int(skill["trap_damage"])])
	if skill.has("cleanse"):
		parts.append(Locale.line(_lang, "stat_cleanse_all") if int(skill["cleanse"]) > 1 else Locale.line(_lang, "stat_cleanse"))
	if skill.has("sanctuary_hp"):
		parts.append("+%d HP / +%d MP/s" % [int(skill["sanctuary_hp"]), int(skill.get("sanctuary_mp", 0))])
	if skill.has("mana_shield"):
		parts.append("%d%% MP %s" % [int(round(float(skill["mana_shield"]) * 100.0)), Locale.line(_lang, "stat_absorb")])
	if skill.has("shrink"):
		parts.append("%s %ss" % [Locale.line(_lang, "stat_shrink"), _fmt_num(float(skill["shrink"]))])
	return " · ".join(parts)


static func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(int(roundf(v)))
	return "%.1f" % v
