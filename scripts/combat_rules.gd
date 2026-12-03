class_name CombatRules
extends RefCounted
## Pure static melee-swing resolution for the authoritative server
## (milestone-2 combat rules). No scene tree, no state.

static func can_accept(now: float, next_allowed: float, alive: bool, phase_running: bool) -> bool:
	return alive and phase_running and now >= next_allowed


## The pawn's front on the XZ plane for a given yaw. Movement records yaw as
## atan2(dir.x, dir.z), so this vector is the movement direction itself.
static func facing(yaw: float) -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## XZ plane only, center to center. True when the distance is <= 2.5; a
## distance under 0.001 hits without the arc test; otherwise the target must
## also stand in the 120 degree arc in front (dot >= 0.5).
static func in_arc_and_range(attacker_pos: Vector3, attacker_yaw: float, target_pos: Vector3) -> bool:
	var flat := Vector2(target_pos.x - attacker_pos.x, target_pos.z - attacker_pos.z)
	var dist := flat.length()
	if dist > SkillData.ATTACK_RANGE:
		return false
	if dist < 0.001:
		return true
	return flat.normalized().dot(facing(attacker_yaw)) >= SkillData.ATTACK_ARC_DOT


static func apply_damage(hp: int) -> int:
	return maxi(0, hp - SkillData.ATTACK_DAMAGE)


## Every living, non-invulnerable, enemy target inside arc and range is hit
## (cleave). Returns the hit ids, ascending.
static func resolve(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float, attacker_faction: String, targets: Array) -> Array:
	var hit_ids: Array[int] = []
	for entry in targets:
		if not (entry is Dictionary):
			continue
		var target: Dictionary = entry
		if not bool(target.get("alive", false)) or bool(target.get("invuln", false)):
			continue
		if str(target.get("faction", "")) == attacker_faction:
			continue
		if in_arc_and_range(attacker_pos, attacker_yaw, target.get("pos", Vector3.ZERO)):
			hit_ids.append(int(target.get("id", 0)))
	hit_ids.sort()
	var ids: Array = []
	ids.assign(hit_ids)
	return ids
