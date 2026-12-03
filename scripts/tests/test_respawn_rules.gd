extends RefCounted

static func run() -> Dictionary:
    var test_data = Dictionary()

    # Test spawn point
    var aethor_spawn := RespawnRules.spawn_point('aethor')
    test_data['aethor_spawn'] := aethor_spawn

    var drakhar_spawn := RespawnRules.spawn_point('drakhar')
    test_data['drakhar_spawn'] := drakhar_spawn

    # Test respawn due
    var died_at := 0.0
    var now := 5.0
    var due := RespawnRules.respawn_due(died_at, now)
    test_data['respawn_due'] = due

    now = 4.99
    due = RespawnRules.respawn_due(died_at, now)
    test_data['respawn_due_early'] = due

    # Test invuln window
    var invuln_start := RespawnRules.invuln_until(died_at)
    now = invuln_start
    var invuln_end := invuln_start + INVULN_SECONDS
    var is_invuln := RespawnRules.damage_taken(true)
    test_data['invuln_start'] = invuln_start
    test_data['invuln_end'] = invuln_end
    test_data['invuln'] = is_invuln

    # Test invalid faction
    var invalid_spawn := RespawnRules.spawn_point('unknown')
    test_data['invalid_spawn'] = invalid_spawn

    return test_data
