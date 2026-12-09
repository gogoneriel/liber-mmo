class_name ScreenFx
extends CanvasLayer
## Full-screen combat feedback: a red edge vignette when the local pawn is
## hit hard, and a crisp radial edge pulse on ultimates and kills that adds
## dramatic weight without ever obscuring the battlefield. The HUD attaches
## one instance. Headless and autotest runs never build it.

const LAYER_N := 90

static var _node: ScreenFx


## Build the layer once. Safe to call from every HUD that appears.
static func attach() -> void:
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	if _node != null and is_instance_valid(_node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_node = ScreenFx.new()
	tree.root.add_child(_node)


## A hit I took: red edges, stronger with the damage. 0.0 to 1.0.
static func hurt(strength: float) -> void:
	if _node == null or not is_instance_valid(_node):
		return
	_node._hurt(strength)


## A short radial edge burst + soft flash, tinted by the ultimate/moment.
static func flash(tint: Color) -> void:
	if _node == null or not is_instance_valid(_node):
		return
	_node._flash(tint)


var _vignette: ColorRect
var _flash_rect: ColorRect
var _vignette_mat: ShaderMaterial
var _flash_mat: ShaderMaterial


func _ready() -> void:
	layer = LAYER_N
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(1.0, 1.0, 1.0, 0.0)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(0.55, 0.02, 0.04, 1.0);
void fragment() {
	float d = distance(UV, vec2(0.5));
	float edge = smoothstep(0.32, 0.75, d) * strength;
	COLOR = vec4(edge_color.rgb, edge * 0.55);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = shader
	_vignette.material = _vignette_mat
	add_child(_vignette)

	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	var flash_shader := Shader.new()
	flash_shader.code = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 0.9, 0.65, 1.0);
void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p);
	float angle = atan(p.y, p.x);
	float rays = 0.8 + 0.2 * sin(angle * 16.0);
	// Stronger glowing edge frame + very light center wash so combat stays crisp.
	float edge = smoothstep(0.24, 0.72, d) * rays;
	float alpha = (edge * 0.42 + 0.06) * strength;
	COLOR = vec4(tint_color.rgb, clamp(alpha, 0.0, 0.48));
}
"""
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = flash_shader
	_flash_rect.material = _flash_mat
	add_child(_flash_rect)


func _hurt(strength: float) -> void:
	if _vignette_mat == null:
		return
	_vignette_mat.set_shader_parameter("strength", clampf(strength, 0.0, 1.0))
	var tween := create_tween()
	tween.tween_property(_vignette_mat, ^"shader_parameter/strength", 0.0, 0.5)


func _flash(tint: Color) -> void:
	if _flash_mat == null:
		return
	_flash_mat.set_shader_parameter("tint_color", Color(tint.r, tint.g, tint.b, 1.0))
	_flash_mat.set_shader_parameter("strength", 0.0)
	var tween := create_tween()
	tween.tween_property(_flash_mat, ^"shader_parameter/strength", 1.0, 0.06)
	tween.tween_property(_flash_mat, ^"shader_parameter/strength", 0.0, 0.34)
