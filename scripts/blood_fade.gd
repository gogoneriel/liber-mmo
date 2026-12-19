extends Node
## Fades a pooled blood disc via per-instance GeometryInstance3D.transparency
## (sharing one material with zero runtime allocations), and grows a death pool.
## No class_name: it is not a content type the rest of the game names.

var grow := false
var _age := 0.0
var _life := 6.0
var _active := false


func _ready() -> void:
	set_process(false)


func arm(life_sec: float, is_grow: bool) -> void:
	_age = 0.0
	_life = maxf(0.1, life_sec)
	grow = is_grow
	_active = true
	set_process(true)


func _process(delta: float) -> void:
	if not _active:
		set_process(false)
		return
	var disc := get_parent() as MeshInstance3D
	if disc == null:
		_active = false
		set_process(false)
		return
	_age += delta
	if grow:
		var spread := clampf(_age / 0.7, 0.0, 1.0)
		disc.scale = Vector3(lerpf(0.5, 3.2, spread), 1.0, lerpf(0.5, 3.2, spread))
	var fade := clampf(1.0 - maxf(0.0, (_age - _life * 0.45) / (_life * 0.55)), 0.0, 1.0)
	disc.transparency = 1.0 - fade
	if _age >= _life:
		_active = false
		disc.visible = false
		set_process(false)
