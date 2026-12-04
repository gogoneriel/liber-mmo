class_name StatusEffects
extends RefCounted
## Pure static status rules for milestone 3. A pawn's status dictionary maps
## a status key to an entry Dictionary with at least {"until": float,
## "at": float} plus per-key data. Applying the same key refreshes the
## duration and keeps the strongest magnitude; different keys coexist. No
## scene tree, no state.
##
## Keys: stun, root, slow{value}, polymorph, stealth{break_on_damage},
## haste{value}, evasion{value}, bless, guardian, vulnerability{value},
## provoke{by}, stance, absorb{pool}, mana_shield{rate}, dot{dps, dtype,
## interval, next_tick}, hot{amount, interval, next_tick},
## regen{amount, interval, next_tick}.

const STANCE_WINDOW := 5.0
const POLYMORPH_SPEED := 0.8

## Beneficial keys Dispel Shot can remove.
const BENEFICIAL := ["bless", "guardian", "haste", "evasion", "absorb", "mana_shield", "stance", "regen", "hot"]


static func has(statuses: Dictionary, key: String, now: float) -> bool:
	var entry: Variant = statuses.get(key)
	if not (entry is Dictionary):
		return false
	return float((entry as Dictionary).get("until", -1.0)) > now


## Apply a status for `duration` seconds from `now`. Re-application refreshes
## the remaining duration to the new full window and keeps the strongest
## float magnitude; dot/hot/regen restart their tick cycle.
static func apply(statuses: Dictionary, key: String, now: float, duration: float, data: Dictionary = {}) -> void:
	var entry: Dictionary = {"until": now + duration, "at": now}
	for field in data:
		entry[field] = data[field]
	var old: Variant = statuses.get(key)
	if old is Dictionary:
		var old_entry: Dictionary = old
		entry["until"] = maxf(float(entry["until"]), float(old_entry.get("until", -1.0)))
		for field in data:
			var old_value: Variant = old_entry.get(field)
			if typeof(old_value) == TYPE_FLOAT and typeof(entry[field]) == TYPE_FLOAT:
				entry[field] = maxf(float(old_value), float(entry[field]))
	if entry.has("interval"):
		entry["next_tick"] = float(entry["at"]) + float(entry["interval"])
	statuses[key] = entry


static func value(statuses: Dictionary, key: String, field: String) -> float:
	var entry: Variant = statuses.get(key)
	if entry is Dictionary:
		return float((entry as Dictionary).get(field, 0.0))
	return 0.0


## Stun or polymorph blocks skills and the Golpe.
static func can_act(statuses: Dictionary, now: float) -> bool:
	return not has(statuses, "stun", now) and not has(statuses, "polymorph", now)


## Stun and root block movement; polymorph only slows it.
static func can_move(statuses: Dictionary, now: float) -> bool:
	return not has(statuses, "stun", now) and not has(statuses, "root", now)


## Movement speed multiplier: haste stacks with slow; polymorph walks at 0.8;
## stun and root stop the pawn completely.
static func speed_factor(statuses: Dictionary, now: float) -> float:
	if not can_move(statuses, now):
		return 0.0
	var factor := 1.0
	if has(statuses, "haste", now):
		factor *= 1.0 + value(statuses, "haste", "value")
	if has(statuses, "slow", now):
		factor *= 1.0 - value(statuses, "slow", "value")
	if has(statuses, "polymorph", now):
		factor *= POLYMORPH_SPEED
	return maxf(0.0, factor)


## Evasion rolls once per direct hit.
static func evades(rng: RandomNumberGenerator, statuses: Dictionary, now: float) -> bool:
	if not has(statuses, "evasion", now):
		return false
	return rng.randf() < value(statuses, "evasion", "value")


static func stance_active(statuses: Dictionary, now: float) -> bool:
	return has(statuses, "stance", now)


## Advance dot/hot/regen timers. Returns the events due this frame:
## {"dot": [{"dps": float, "dtype": String}], "heal": [int]} — the caller
## applies the damage pipeline or the heal for each event.
static func tick(statuses: Dictionary, now: float) -> Dictionary:
	var events := {"dot": [], "heal": []}
	for key in ["dot", "hot", "regen"]:
		var entry: Variant = statuses.get(key)
		if not (entry is Dictionary):
			continue
		var e: Dictionary = entry
		var until := float(e.get("until", 0.0))
		var next_tick := float(e.get("next_tick", INF))
		# A tick instant inside the window pays, even when the frame that
		# reaches it overshot the deadline: 25/s for 6 s is six ticks.
		if next_tick > until:
			continue
		if now >= next_tick:
			if key == "dot":
				(events["dot"] as Array).append({"dps": float(e.get("dps", 0.0)), "dtype": str(e.get("dtype", "physical"))})
			else:
				(events["heal"] as Array).append(int(e.get("amount", 0)))
			e["next_tick"] = next_tick + float(e.get("interval", 1.0))
	return events


## Drop every entry whose window ended; returns the expired keys.
static func prune(statuses: Dictionary, now: float) -> Array:
	var expired: Array = []
	for key in statuses.keys():
		var entry: Variant = statuses[key]
		if entry is Dictionary and float((entry as Dictionary).get("until", -1.0)) <= now:
			statuses.erase(key)
			expired.append(key)
	return expired


## Remove the most recent beneficial status; returns its key or "".
static func dispel(statuses: Dictionary, now: float) -> String:
	var best_key := ""
	var best_at := -1.0
	for key in BENEFICIAL:
		var entry: Variant = statuses.get(key)
		if entry is Dictionary and float((entry as Dictionary).get("until", -1.0)) > now:
			var at := float((entry as Dictionary).get("at", -1.0))
			if at >= best_at:
				best_at = at
				best_key = key
	if not best_key.is_empty():
		statuses.erase(best_key)
	return best_key


## The four flags the clients see for tag words, mesh hiding and scale.
static func flags(statuses: Dictionary, now: float) -> Dictionary:
	return {
		"stun": has(statuses, "stun", now),
		"root": has(statuses, "root", now) and not has(statuses, "stun", now),
		"polymorph": has(statuses, "polymorph", now),
		"stealth": has(statuses, "stealth", now),
	}


## Short badge code and color for every status key, shared by overhead tags
## and the HUD status row.
const BADGES := {
	"stun": {"code": "STN", "color": Color(1.0, 0.85, 0.25), "debuff": true},
	"root": {"code": "ROT", "color": Color(0.85, 0.55, 0.25), "debuff": true},
	"slow": {"code": "SLW", "color": Color(0.45, 0.78, 1.0), "debuff": true},
	"polymorph": {"code": "PLY", "color": Color(0.95, 0.45, 0.85), "debuff": true},
	"vulnerability": {"code": "VUL", "color": Color(1.0, 0.32, 0.32), "debuff": true},
	"provoke": {"code": "PRV", "color": Color(1.0, 0.55, 0.22), "debuff": true},
	"dot": {"code": "DOT", "color": Color(0.75, 0.25, 0.95), "debuff": true},
	"stealth": {"code": "STL", "color": Color(0.72, 0.72, 0.85), "debuff": false},
	"haste": {"code": "HST", "color": Color(0.35, 0.95, 0.95), "debuff": false},
	"evasion": {"code": "EVA", "color": Color(0.45, 0.95, 0.65), "debuff": false},
	"bless": {"code": "BLS", "color": Color(1.0, 0.92, 0.45), "debuff": false},
	"guardian": {"code": "GRD", "color": Color(0.45, 0.68, 1.0), "debuff": false},
	"stance": {"code": "PRY", "color": Color(0.9, 0.92, 1.0), "debuff": false},
	"absorb": {"code": "SHD", "color": Color(0.55, 0.85, 1.0), "debuff": false},
	"mana_shield": {"code": "MSH", "color": Color(0.35, 0.55, 1.0), "debuff": false},
	"hot": {"code": "HOT", "color": Color(0.35, 0.95, 0.45), "debuff": false},
	"regen": {"code": "REG", "color": Color(0.3, 0.88, 0.55), "debuff": false},
}


## Every active status mapped to its expiry deadline on the simulation clock,
## so clients can render overhead badges and timed HUD pills without polling.
static func visible_statuses(statuses: Dictionary, now: float) -> Dictionary:
	var active := {}
	for key in statuses:
		var entry: Variant = statuses[key]
		if entry is Dictionary:
			var until := float((entry as Dictionary).get("until", -1.0))
			if until > now:
				active[str(key)] = until
	return active


static func badge(key: String) -> Dictionary:
	return BADGES.get(key, {"code": key.substr(0, 3).to_upper(), "color": Color.WHITE, "debuff": false})
