extends RefCounted

# Constants
const RESPAWN_DELAY := 5.0
const INVULN_SECONDS := 2.0

# Static functions
static func spawn_point(faction: String) -> Vector3:
    match faction:
        'aethor': Vector3(0, 1.5, 38)
        'drakhar': Vector3(0, 1.5, -38)
        _: Vector3(0, 1.5, 38)

static func respawn_due(died_at: float, now: float) -> bool:
    now - died_at >= RESPAWN_DELAY

static func invuln_until(died_at: float) -> float:
    died_at + RESPAWN_DELAY + INVULN_SECONDS

static func damage_taken(invulnerable: bool) -> int:
    if invulnerable:
        return 0
    else:
        return 1
