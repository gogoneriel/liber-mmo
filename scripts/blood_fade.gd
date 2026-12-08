extends Node
## Fades a blood disc, and grows a death pool. Attached at runtime by BloodFx.
## No class_name: it is not a content type the rest of the game names.

var grow := false
var _age := 0.0


func _process(delta: float) -> void:
	var disc := get_parent() as MeshInstance3D
	if disc == null:
		return
	_age += delta
	var life := float(disc.get_meta("life", 6.0)) if not grow else 2.4
	if grow:
		var spread := clampf(_age / 0.7, 0.0, 1.0)
		disc.scale = Vector3(lerpf(0.5, 3.2, spread), 1.0, lerpf(0.5, 3.2, spread))
	var mat := disc.material_override as StandardMaterial3D
	if mat != null:
		var fade := clampf(1.0 - maxf(0.0, (_age - life * 0.45) / (life * 0.55)), 0.0, 1.0)
		var base := mat.albedo_color
		mat.albedo_color = Color(base.r, base.g, base.b, fade * (0.9 if grow else 0.85))
	if _age >= life:
		if disc in BloodFx._splats:
			BloodFx._splats.erase(disc)
		disc.queue_free()
