class_name TowerCard
extends Control
## Full-screen tower card. The Ether Tower painting, a light shade, a gold
## title, and a nation-colored bar. Any key or click dismisses it. Waiting
## about 4 s does the same.


signal finished

const HOLD := 4.0
const GOLD := Color(1.0, 0.85, 0.4)
const PAINTING := preload("res://assets/ui/ether_tower.jpg")

var _open := false
var _ticking := false
var _left := 0.0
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


func open_enter() -> void:
	var lines: PackedStringArray = [
		"%s 1" % Locale.line(Game.lang, "floor"),
		"%s 1" % Locale.line(Game.lang, "level"),
		_class_line(TowerData.trio(1)),
	]
	_show(Locale.line(Game.lang, "enter"), lines)


func open_clear(floor_n: int, leveled: bool, level_n: int) -> void:
	var lines: PackedStringArray = [
		"%s %d" % [Locale.line(Game.lang, "floor"), floor_n],
		_class_line(TowerData.trio(floor_n)),
	]
	if leveled:
		lines.append("%s %d" % [Locale.line(Game.lang, "level"), level_n])
		lines.append(Locale.line(Game.lang, "bonus"))
	_show(Locale.line(Game.lang, "stair"), lines)


func open_death(floor_n: int, level_n: int) -> void:
	var lines: PackedStringArray = [
		"%s %d" % [Locale.line(Game.lang, "floor"), floor_n],
		"%s %d" % [Locale.line(Game.lang, "level"), level_n],
	]
	_show(Locale.line(Game.lang, "leave"), lines)


func _show(title: String, lines: PackedStringArray) -> void:
	_title.text = title
	if _bar != null:
		_bar.color = Game.nation_color(Game.my_faction)
	for child in _body.get_children():
		child.free()
	var first := true
	for line in lines:
		var label := Label.new()
		label.text = line
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if first:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size = Vector2(720, 0)
			first = false
		_body.add_child(label)
	_open = true
	_ticking = false
	_left = HOLD
	visible = true
	_fit()
	Game.tower_hold = true


func _fit() -> void:
	var rect := get_viewport().get_visible_rect()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	position = rect.position
	size = rect.size


func _process(delta: float) -> void:
	if not _open:
		return
	_fit()
	# The first frames after the splash can be a long hitch. A raw delta
	# would spend the whole hold before the painting is on screen.
	if not _ticking:
		_ticking = true
		return
	_left -= minf(delta, 0.05)
	if _left <= 0.0:
		_close()


func _input(event: InputEvent) -> void:
	if not _open:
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
	finished.emit()


func _class_line(codes: Array) -> String:
	var names: PackedStringArray = []
	for code in codes:
		names.append(SkillData.display_name(str(code)))
	return ", ".join(names)
