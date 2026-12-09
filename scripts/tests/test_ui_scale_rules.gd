extends RefCounted
## Unit tests for zoom-adaptive overhead label & CombatText scaling curves and
## non-overlapping popup staggering.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var s_near := UiScaleRules.overhead_scale(3.5)
	var s_mid := UiScaleRules.overhead_scale(10.5)
	var s_far := UiScaleRules.overhead_scale(24.0)
	if not (s_near < s_mid and s_mid < s_far):
		failures.append("overhead_scale must grow smoothly from close to far zoom (%.2f, %.2f, %.2f)" % [s_near, s_mid, s_far])
	if s_near > 0.5:
		failures.append("close-zoom overhead_scale too large: %.2f" % s_near)

	var p_near := UiScaleRules.combat_text_scale(3.5)
	var p_mid := UiScaleRules.combat_text_scale(10.5)
	var p_far := UiScaleRules.combat_text_scale(24.0)
	if not (p_near < p_mid and p_mid < p_far):
		failures.append("combat_text_scale must grow smoothly with distance")

	var stack_near := UiScaleRules.overhead_stack_y(2.0, s_near)
	if not (float(stack_near["class_y"]) < float(stack_near["name_y"])
			and float(stack_near["name_y"]) < float(stack_near["bar_y"])
			and float(stack_near["bar_y"]) < float(stack_near["status_y"])):
		failures.append("overhead_stack_y ordering inverted")

	var o0 := UiScaleRules.stagger_offset(0, "damage")
	var o1 := UiScaleRules.stagger_offset(1, "damage")
	var og := UiScaleRules.stagger_offset(0, "gold")
	if o0.distance_to(o1) < 0.3:
		failures.append("consecutive damage popups did not stagger apart")
	if og.y <= o0.y + 0.3:
		failures.append("gold popup should sit cleanly above base damage popup")

	return {"pass": failures.is_empty(), "failures": failures}
