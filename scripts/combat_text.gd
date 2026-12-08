class_name CombatText
extends Label3D
## Floating HP/MP numbers and block words over a pawn (battle-feel addendum).
## Client-only visual: spawned from server hit events (sent only to the
## attacker and the victim) or directly in solo preview.

const FLOAT_SPEED := 1.25
const BASE_Y := 2.35
const HP_RED := Color(1.0, 0.25, 0.22)
const CRIT_GOLD := Color(1.0, 0.82, 0.2)
const MP_BLUE := Color(0.38, 0.7, 1.0)
const HEAL_GREEN := Color(0.32, 0.95, 0.45)
const BLOCK_TEXT := Color(0.92, 0.92, 0.98)

var _duration := 0.95
var _age := 0.0
var _base_color := Color.WHITE
var _drift := Vector3.ZERO


static func spawn_event(tree: SceneTree, world_pos: Vector3, ev: Dictionary) -> void:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	var offset_y := 0.0
	if bool(ev.get("parried", false)):
		_spawn_one(world, world_pos, "Parry", BLOCK_TEXT, 54, 0.9, offset_y)
		return
	if bool(ev.get("evaded", false)):
		_spawn_one(world, world_pos, "Evade", Color(0.6, 0.88, 1.0), 54, 0.9, offset_y)
		return
	if bool(ev.get("invuln", false)):
		_spawn_one(world, world_pos, "Immune", Color(1.0, 0.92, 0.65), 54, 0.9, offset_y)
		return
	var dealt := int(ev.get("dealt", 0))
	var crit := bool(ev.get("crit", false))
	if dealt > 0:
		var label_text := "-%d!" % dealt if crit else "-%d" % dealt
		var color := CRIT_GOLD if crit else HP_RED
		var size := 84 if crit else 60
		var dur := 1.15 if crit else 0.95
		_spawn_one(world, world_pos, label_text, color, size, dur, offset_y)
		offset_y += 0.42
	var mp_burn := int(ev.get("mp_burn", 0))
	if mp_burn > 0:
		_spawn_one(world, world_pos, "-%d MP" % mp_burn, MP_BLUE, 50, 0.95, offset_y)
		offset_y += 0.38
	var heal := int(ev.get("heal", 0))
	if heal > 0:
		_spawn_one(world, world_pos, "+%d" % heal, HEAL_GREEN, 58, 0.95, offset_y)
		offset_y += 0.38
	var mp_restore := int(ev.get("mp_restore", 0))
	if mp_restore > 0:
		_spawn_one(world, world_pos, "+%d MP" % mp_restore, MP_BLUE, 50, 0.95, offset_y)


static func spawn_gold(tree: SceneTree, world_pos: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	_spawn_one(world, world_pos, "+%d ouro" % amount, Color(1.0, 0.86, 0.35), 64, 1.15, 0.55)


static func _spawn_one(parent: Node, world_pos: Vector3, label_text: String, color: Color, size: int, duration: float, extra_y: float) -> void:
	var popup := CombatText.new()
	popup.text = label_text
	popup.font_size = size
	popup.pixel_size = 0.0085
	popup.outline_size = 14
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	popup.no_depth_test = true
	popup._base_color = color
	popup.modulate = color
	popup._duration = duration
	var jitter_x := randf_range(-0.35, 0.35)
	var jitter_z := randf_range(-0.2, 0.2)
	popup.position = Vector3(world_pos.x + jitter_x, world_pos.y + BASE_Y + extra_y, world_pos.z + jitter_z)
	popup._drift = Vector3(jitter_x * 0.4, FLOAT_SPEED, jitter_z * 0.4)
	parent.add_child(popup)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	position += _drift * delta
	var t := _age / _duration
	var alpha := clampf(1.0 - maxf(0.0, (t - 0.45) / 0.55), 0.0, 1.0)
	modulate = Color(_base_color.r, _base_color.g, _base_color.b, alpha)
