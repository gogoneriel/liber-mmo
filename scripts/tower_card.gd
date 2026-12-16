class_name TowerCard
extends Control
## Full-screen tower card. The Ether Tower painting, a light shade, a gold
## title, and a nation-colored bar. The hold is wall-clock time and starts
## only when the camp underneath is ready, so a load hitch cannot flash the
## painting. A click or key still skips it after a short grace.


signal finished

const HOLD := 4.0
const SKIP_GRACE := 0.6
const GOLD := Color(1.0, 0.85, 0.4)
const PAINTING := preload("res://assets/ui/ether_tower.jpg")

var _open := false
var _armed := false
var _arm_ms := 0
var _hold_duration := HOLD
var _skippable := true
var _locked_hold := false
var _title: Label
var _body: VBoxContainer
var _bar: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var art := TextureRect.new()
	art.texture = PAINTING
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.4)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_bar = ColorRect.new()
	_bar.color = Game.nation_color(Game.my_faction)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar.offset_bottom = 8.0
	add_child(_bar)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(900, 0)
	_title.add_theme_font_size_override("font_size", 42)
	_title.add_theme_color_override("font_color", GOLD)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_title)
	_body = VBoxContainer.new()
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_theme_constant_override("separation", 8)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_body)


func open_enter(perfect_party: bool = false, hold_seconds: float = HOLD, skippable: bool = true, lock_hold: bool = true) -> void:
	var floor_n := maxi(1, Game.tower_floor)
	var lines: PackedStringArray = _floor_header_lines(floor_n)
	lines.append("%s %d" % [Locale.line(Game.lang, "level"), maxi(1, Game.tower_level)])
	lines.append(_foe_line(floor_n))
	if perfect_party:
		lines.append(Locale.line(Game.lang, "perfect_party_bonus"))
	_show(Locale.line(Game.lang, "enter"), lines, hold_seconds, skippable, lock_hold)


func open_clear(floor_n: int, leveled: bool, level_n: int, gold_gain: int = 0, perfect_party: bool = false, hold_seconds: float = HOLD, skippable: bool = true, lock_hold: bool = true) -> void:
	var lines: PackedStringArray = _floor_header_lines(floor_n)
	lines.append(_foe_line(floor_n))
	if gold_gain > 0:
		lines.append("+%d %s" % [gold_gain, Locale.line(Game.lang, "gold_name")])
	if leveled:
		lines.append("%s %d" % [Locale.line(Game.lang, "level"), level_n])
		lines.append(Locale.line(Game.lang, "bonus"))
	if perfect_party:
		lines.append(Locale.line(Game.lang, "perfect_party_bonus"))
	_show(Locale.line(Game.lang, "stair"), lines, hold_seconds, skippable, lock_hold)


func open_death(floor_n: int, level_n: int, hold_seconds: float = HOLD, skippable: bool = true) -> void:
	var lines: PackedStringArray = [
		"%s %d" % [Locale.line(Game.lang, "floor"), floor_n],
		"%s %d" % [Locale.line(Game.lang, "level"), level_n],
	]
	_show(Locale.line(Game.lang, "leave"), lines, hold_seconds, skippable, true)


func _show(title: String, lines: PackedStringArray, hold_seconds: float = HOLD, skippable: bool = true, lock_hold: bool = true) -> void:
	_title.text = title
	_hold_duration = maxf(0.5, hold_seconds)
	_skippable = skippable
	if _bar != null:
		_bar.color = Game.nation_color(Game.my_faction)
	for child in _body.get_children():
		child.free()
	var perfect_text := Locale.line(Game.lang, "perfect_party_bonus")
	var first := true
	for line in lines:
		var label := Label.new()
		label.text = line
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		var is_perfect := (not perfect_text.is_empty()) and line == perfect_text
		label.add_theme_color_override("font_color", GOLD if is_perfect else Color(0.92, 0.92, 0.95))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if first:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size = Vector2(720, 0)
			first = false
		_body.add_child(label)
	_open = true
	_armed = false
	_arm_ms = 0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP if lock_hold else Control.MOUSE_FILTER_IGNORE
	_fit()
	_locked_hold = lock_hold
	if lock_hold:
		Game.tower_hold = true


## The painting is already on screen. Four seconds of real time from here.
func arm() -> void:
	if not _open:
		return
	_armed = true
	_arm_ms = Time.get_ticks_msec()


func _fit() -> void:
	var rect := get_viewport().get_visible_rect()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	position = rect.position
	size = rect.size


func _process(_delta: float) -> void:
	if not _open:
		return
	_fit()
	if not _armed:
		return
	var elapsed := float(Time.get_ticks_msec() - _arm_ms) / 1000.0
	if elapsed >= _hold_duration:
		_close()


func _input(event: InputEvent) -> void:
	if not _open or not _locked_hold:
		return
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	# Multiplayer synced cards hold until the server timer finishes.
	if not _skippable:
		get_viewport().set_input_as_handled()
		return
	# The click that left the menu, and any click while the meshes load,
	# must not dismiss the painting. Skip stays available once it is up.
	if not _armed or float(Time.get_ticks_msec() - _arm_ms) / 1000.0 < SKIP_GRACE:
		get_viewport().set_input_as_handled()
		return
	var skip := false
	if event is InputEventKey and event.pressed and not event.echo:
		skip = true
	elif event is InputEventMouseButton and event.pressed:
		skip = true
	if not skip:
		return
	get_viewport().set_input_as_handled()
	_close()


func _close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if _locked_hold:
		_locked_hold = false
		Game.tower_hold = false
	finished.emit()


func _floor_header_lines(floor_n: int) -> PackedStringArray:
	var spec := TowerFloors.spec(floor_n)
	var fname := Locale.line(Game.lang, str(spec["name_key"]))
	var tier_name := Locale.line(Game.lang, str(spec["tier_key"]))
	var loop_n := int(spec.get("loop", 0))
	var lines: PackedStringArray = [
		"%s %d / ∞  ·  %s" % [Locale.line(Game.lang, "floor"), floor_n, fname],
	]
	var sub_parts: PackedStringArray = [tier_name]
	if loop_n >= 1:
		sub_parts.append(Locale.line(Game.lang, "tower_cycle") % (loop_n + 1))
	var mod := str(spec.get("modifier", ""))
	if not mod.is_empty():
		var mod_txt := Locale.line(Game.lang, "mod_" + mod)
		if not mod_txt.is_empty():
			sub_parts.append(mod_txt)
	var weak := str(spec.get("weakness", ""))
	if not weak.is_empty():
		var el_txt := Locale.line(Game.lang, "eth_elem_" + weak)
		if not el_txt.is_empty():
			sub_parts.append("%s: %s" % [Locale.line(Game.lang, "weakness_prefix"), el_txt])
	lines.append("  ·  ".join(sub_parts))
	return lines


## Distinct creatures inhabiting this floor (regulars first, elite bosses last).
func _foe_line(floor_n: int) -> String:
	var names: PackedStringArray = []
	for creature in TowerFloors.foe_summary_creatures(floor_n):
		var lbl := Locale.line(Game.lang, "mob_" + creature)
		if not lbl.is_empty():
			names.append(lbl)
	return "  ·  ".join(names)
