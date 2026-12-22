class_name LoadingScreen
extends CanvasLayer
## Full-screen LiberEther loading overlay owned by the Game autoload so it
## stays visible across scene changes while the world builds and the server
## sends the initial realm + player spawn.

var _root: Control
var _title: Label
var _status: Label
var _bar_fill: ColorRect
var _bar_track: ColorRect
var _pulse := 0.0


func _ready() -> void:
	layer = 120
	visible = false
	if DisplayServer.get_name() == "headless":
		return
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.055, 0.062, 0.09, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(440.0, 0.0)
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title_box := VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 4)
	vbox.add_child(title_box)

	_title = Label.new()
	_title.text = "Dungeons and Wars"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 36)
	_title.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
	title_box.add_child(_title)

	var studio := Label.new()
	studio.text = "LiberEther"
	studio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	studio.add_theme_font_size_override("font_size", 14)
	studio.add_theme_color_override("font_color", Color(0.72, 0.66, 0.48))
	title_box.add_child(studio)

	var bar_box := Control.new()
	bar_box.custom_minimum_size = Vector2(360.0, 6.0)
	bar_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(bar_box)

	_bar_track = ColorRect.new()
	_bar_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_track.color = Color(0.18, 0.20, 0.28, 1.0)
	bar_box.add_child(_bar_track)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.95, 0.78, 0.36, 1.0)
	_bar_fill.size = Vector2(110.0, 6.0)
	bar_box.add_child(_bar_fill)

	_status = Label.new()
	_status.text = ""
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", Color(0.86, 0.88, 0.94))
	vbox.add_child(_status)


func _process(delta: float) -> void:
	if not visible or _bar_fill == null or _bar_track == null:
		return
	_pulse += delta * 1.4
	var span := maxf(1.0, _bar_track.size.x - _bar_fill.size.x)
	var t := 0.5 - 0.5 * cos(_pulse * PI)
	_bar_fill.position.x = span * t


func show_loading(message: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _root == null:
		_build_ui()
	_status.text = message
	visible = true


func set_status(message: String) -> void:
	if _status != null:
		_status.text = message


func hide_loading() -> void:
	visible = false


func is_showing() -> bool:
	return visible
