class_name CombatText
extends Label3D
## Floating HP/MP numbers, gold drops, and block words over a pawn.
## Zoom-adaptive scaling keeps popups sleek when zoomed in, while spatial
## bucket staggering prevents simultaneous hits, gold drops, and dead-mob tags
## from overlapping.

const FLOAT_SPEED := 1.15
const BASE_Y := 2.65
const HP_RED := Color(1.0, 0.28, 0.24)
const CRIT_GOLD := Color(1.0, 0.85, 0.22)
const MP_BLUE := Color(0.42, 0.74, 1.0)
const HEAL_GREEN := Color(0.35, 0.96, 0.48)
const BLOCK_TEXT := Color(0.92, 0.94, 0.98)

## Spatial bucket -> {"t": float, "slot": int} for clean non-overlapping stagger.
static var _buckets: Dictionary = {}

var _duration := 0.95
var _age := 0.0
var _base_color := Color.WHITE
var _drift := Vector3.ZERO
var _pop_mult := 1.0


static func _next_slot(world_pos: Vector3, kind: String) -> int:
	var now := float(Time.get_ticks_msec()) * 0.001
	var key := "%d:%d:%s" % [int(round(world_pos.x * 0.5)), int(round(world_pos.z * 0.5)), kind]
	var prev: Variant = _buckets.get(key)
	var slot := 0
	if prev is Dictionary and now - float((prev as Dictionary).get("t", -9.0)) < 0.85:
		slot = (int((prev as Dictionary).get("slot", -1)) + 1) % 8
	_buckets[key] = {"t": now, "slot": slot}
	if _buckets.size() > 64:
		_buckets.clear()
	return slot


static func spawn_event(tree: SceneTree, world_pos: Vector3, ev: Dictionary) -> void:
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	if bool(ev.get("parried", false)):
		_spawn_one(world, world_pos, "Parry", BLOCK_TEXT, 42, 0.85, "block", 1.0)
		return
	if bool(ev.get("evaded", false)):
		_spawn_one(world, world_pos, "Evade", Color(0.62, 0.9, 1.0), 42, 0.85, "block", 1.0)
		return
	if bool(ev.get("invuln", false)):
		_spawn_one(world, world_pos, "Immune", Color(1.0, 0.92, 0.65), 42, 0.85, "block", 1.0)
		return
	var dealt := int(ev.get("dealt", 0))
	var crit := bool(ev.get("crit", false))
	if dealt > 0:
		var label_text := "✦ -%d!" % dealt if crit else "-%d" % dealt
		var color := CRIT_GOLD if crit else HP_RED
		var size := 66 if crit else 48
		var dur := 1.18 if crit else 0.92
		_spawn_one(world, world_pos, label_text, color, size, dur, "damage", 1.22 if crit else 1.0)
	var mp_burn := int(ev.get("mp_burn", 0))
	if mp_burn > 0:
		_spawn_one(world, world_pos, "-%d MP" % mp_burn, MP_BLUE, 40, 0.92, "damage", 0.95)
	var heal := int(ev.get("heal", 0))
	if heal > 0:
		_spawn_one(world, world_pos, "+%d" % heal, HEAL_GREEN, 46, 0.95, "heal", 1.05)
	var mp_restore := int(ev.get("mp_restore", 0))
	if mp_restore > 0:
		_spawn_one(world, world_pos, "+%d MP" % mp_restore, MP_BLUE, 40, 0.92, "heal", 0.95)
	if ev.has("eth_fx") and typeof(ev["eth_fx"]) == TYPE_DICTIONARY:
		var fx: Dictionary = ev["eth_fx"]
		var fx_kind := str(fx.get("kind", ""))
		if fx_kind == "combo":
			var cname := str(fx.get("combo", ""))
			var cpal := EthRelicRules.combo_palette(cname)
			var ccol: Color = cpal.get("core", CRIT_GOLD)
			var label := "✦ %s!" % cname.to_upper()
			match cname:
				"ice":
					label = "✦ ICE FREEZE!"
				"ooze":
					label = "✦ OOZE ROOT!"
				"magma":
					label = "✦ MAGMA BURN!"
				"ash":
					label = "✦ ASH BLIND!"
			_spawn_one(world, world_pos, label, ccol, 58, 1.35, "block", 1.25)
		elif fx_kind == "buff":
			var el := str(fx.get("element", ""))
			var epal := EthRelicRules.element_palette(el)
			var ecol: Color = epal.get("core", HEAL_GREEN)
			var pct := int(round(float(fx.get("value", 0.0)) * 100.0))
			var btag := "+%d%% %s" % [pct, el.to_upper()]
			_spawn_one(world, world_pos, btag, ecol, 46, 1.15, "heal", 1.12)


static func spawn_gold(tree: SceneTree, world_pos: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	var world := tree.get_first_node_in_group("world")
	if world == null:
		return
	_spawn_one(world, world_pos, "+%d ouro" % amount, Color(1.0, 0.88, 0.36), 44, 1.12, "gold", 1.05)


static func _spawn_one(parent: Node, world_pos: Vector3, label_text: String, color: Color, size: int, duration: float, kind: String, pop_mult: float) -> void:
	var popup := CombatText.new()
	popup.text = label_text
	popup.font_size = size
	popup.pixel_size = 0.008
	popup.outline_size = 13
	popup.outline_modulate = Color(0.03, 0.03, 0.05, 0.96)
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	popup.no_depth_test = true
	popup._base_color = color
	popup.modulate = color
	popup._duration = duration
	popup._pop_mult = pop_mult
	var slot := _next_slot(world_pos, kind)
	var off := UiScaleRules.stagger_offset(slot, kind)
	popup.position = Vector3(world_pos.x + off.x, world_pos.y + BASE_Y + off.y, world_pos.z + off.z)
	popup._drift = Vector3(off.x * 0.25, FLOAT_SPEED, 0.0)
	parent.add_child(popup)
	popup._sync_zoom_scale()


func _sync_zoom_scale() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var dist := cam.global_position.distance_to(global_position)
	var base_s := UiScaleRules.combat_text_scale(dist)
	var pop := 1.0
	if _age < 0.14:
		var u := _age / 0.14
		pop = lerpf(0.72, 1.14 * _pop_mult, sin(u * PI * 0.5))
	elif _age < 0.26:
		var u2 := (_age - 0.14) / 0.12
		pop = lerpf(1.14 * _pop_mult, _pop_mult, u2)
	else:
		pop = _pop_mult
	scale = Vector3.ONE * (base_s * pop)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	visible = not Game.ui_modal_open
	position += _drift * delta
	_sync_zoom_scale()
	var t := _age / _duration
	var alpha := clampf(1.0 - maxf(0.0, (t - 0.5) / 0.5), 0.0, 1.0)
	modulate = Color(_base_color.r, _base_color.g, _base_color.b, alpha)
