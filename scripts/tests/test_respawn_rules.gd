extends RefCounted

static func run() -> Dictionary:
    var results = Dictionary()

    # Test spawn points exact
    var aethor_spawn = RespawnRules.spawn_point('aethor')
    var drakhar_spawn = RespawnRules.spawn_point('drakhar')
    results['aethor_spawn'] = aethor_spawn
    results['drakhar_spawn'] = drakhar_spawn
    results['invalid_faction_spawn'] = RespawnRules.spawn_point('invalid_faction')

    # Test respawn due at exactly 5.0 s and not at 4.99 s
    var died_at = 10.0
    var now_at = 15.0
    var due_5 = RespawnRules.respawn_due(died_at, now_at)
    var due_4_99 = RespawnRules.respawn_due(died_at, now_at - 0.01)
    results['due_5'] = due_5
    results['due_4_99'] = due_4_99

    # Test invuln window is exactly 2.0 s after respawn
    var invuln_time = RespawnRules.invuln_until(died_at)
    results['invuln_time'] = invuln_time

    return results