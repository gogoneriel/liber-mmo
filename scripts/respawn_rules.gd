class_name RespawnRules
extends RefCounted
## Pure static logic for death and rebirth (milestone-2 respawn rules).

const RESPAWN_DELAY := 5.0
const INVULN_SECONDS := 2.0


## Faction spawn points. Any unknown faction falls back to the Arbone spawn.
static func spawn_point(faction: String) -> Vector3:
	if faction == "drakhar":
		return Vector3(0.0, 1.5, -38.0)
	return Vector3(0.0, 1.5, 38.0)


## The respawn is due when 5.0 s have passed since the death instant.
static func respawn_due(died_at: float, now: float) -> bool:
	return now - died_at >= RESPAWN_DELAY


## The invulnerability window ends exactly 2.0 s after the respawn instant.
static func invuln_until(died_at: float) -> float:
	return died_at + RESPAWN_DELAY + INVULN_SECONDS


## An invulnerable pawn takes 0 damage; otherwise the caller applies the
## normal damage. 25 is the normal milestone-2 Golpe damage.
static func damage_taken(invulnerable: bool) -> int:
	return 0 if invulnerable else 25
