class_name StatusEffects
extends RefCounted
## Pure static status rules for milestone 3. A pawn's status dictionary maps
## a status key to an entry Dictionary with at least {"until": float,
## "at": float} plus per-key data. Applying the same key refreshes the
## duration and keeps the strongest magnitude; different keys coexist. No
## scene tree, no state.
##
## Keys: stun, root, slow{value}, silence, blind, sleep, shrink{by},
## polymorph, stealth{break_on_damage, persist, exit, move_cap},
## haste{value}, evasion{value}, bless, guardian, vulnerability{value},
## provoke{by}, stance, absorb{pool}, mana_shield{rate, cost}, leech{ratio},
## aegis{charges, ratio, reflect, reflect_ready}, skill_ward{charges},
## crit_buff{chance, mult}, damage_buff{value},
## blade_storm{radius, amount, dtype, interval, next_tick},
## ground_pool{radius, amount, dtype, origin_x, origin_z, slow, interval, next_tick},
## sanctuary{radius, hp, mp, interval, next_tick}, trap{x, z, radius, damage},
## echo0..echoN{ox, oz, ratio},
## dot{dps, dtype, interval, next_tick}, hot{amount, interval, next_tick},
## regen{amount, interval, next_tick}.

const STANCE_WINDOW := 5.0
const POLYMORPH_SPEED := 0.8

## Beneficial keys Dispel Shot can remove.
## "unbreakable" is intentionally omitted so Dispel Shot cannot strip it.
const BENEFICIAL := [
	"bless", "guardian", "haste", "evasion", "absorb", "mana_shield",
	"stance", "regen", "hot", "leech", "aegis", "skill_ward", "blade_storm",
	"crit_buff", "damage_buff", "sanctuary",
	"eth_fire", "eth_water", "eth_earth", "eth_air",
]

## Harmful keys Cleanse removes, stun/freeze first so "the first debuff" can be hard CC.
const HARMFUL := ["stun", "freeze", "sleep", "polymorph", "root", "silence", "blind", "shrink", "slow", "vulnerability", "dot", "provoke"]

## Internal tracking keys omitted from HUD badge pills.
const INTERNAL_KEYS := ["eth_mark", "combo_immune"]


static func has(statuses: Dictionary, key: String, now: float) -> bool:
	var entry: Variant = statuses.get(key)
	if not (entry is Dictionary):
		return false
	return float((entry as Dictionary).get("until", -1.0)) > now


## Apply a status for `duration` seconds from `now`. Re-application refreshes
## the remaining duration to the new full window and keeps the strongest
## float magnitude; dot/hot/regen restart their tick cycle. Real-player
## statuses always override clone statuses, and clone statuses never weaken an
## active real-player status.
static func apply(statuses: Dictionary, key: String, now: float, duration: float, data: Dictionary = {}) -> void:
	if HARMFUL.has(key) and has(statuses, "unbreakable", now):
		return
	var entry: Dictionary = {"until": now + duration, "at": now}
	for field in data:
		entry[field] = data[field]
	var incoming_clone := bool(entry.get("from_clone", false))
	var old: Variant = statuses.get(key)
	if old is Dictionary:
		var old_entry: Dictionary = old
		var old_active := float(old_entry.get("until", -1.0)) > now
		var old_clone := bool(old_entry.get("from_clone", false))
		if old_active and not old_clone and incoming_clone:
			return
		if not (old_active and old_clone and not incoming_clone):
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


## Stun, freeze, sleep or polymorph blocks skills and the Golpe.
static func can_act(statuses: Dictionary, now: float) -> bool:
	return not has(statuses, "stun", now) and not has(statuses, "freeze", now) and not has(statuses, "polymorph", now) and not has(statuses, "sleep", now)


## Stun, freeze, sleep and root block movement; polymorph only slows it.
static func can_move(statuses: Dictionary, now: float) -> bool:
	return not has(statuses, "stun", now) and not has(statuses, "freeze", now) and not has(statuses, "root", now) and not has(statuses, "sleep", now)


## Movement speed multiplier: haste and eth_air stack with slow; polymorph
## walks at 0.8; stun, freeze and root stop the pawn completely.
static func speed_factor(statuses: Dictionary, now: float) -> float:
	if not can_move(statuses, now):
		return 0.0
	var factor := 1.0
	if has(statuses, "haste", now):
		factor *= 1.0 + value(statuses, "haste", "value")
	if has(statuses, "eth_air", now):
		factor *= 1.0 + value(statuses, "eth_air", "value")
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


## Advance dot/hot/regen/pulse/sanctuary timers. Returns the events due
## this frame. The caller applies damage, healing, or the ally pulse.
static func tick(statuses: Dictionary, now: float) -> Dictionary:
	var events := {"dot": [], "heal": [], "pulse": [], "aid": []}
	for key in ["dot", "hot", "regen", "blade_storm", "ground_pool", "sanctuary"]:
		var entry: Variant = statuses.get(key)
		if not (entry is Dictionary):
			continue
		var e: Dictionary = entry
		var until := float(e.get("until", 0.0))
		var next_tick := float(e.get("next_tick", INF))
		# A tick instant inside the window pays, even when the frame that
		# reaches it overshot the deadline: 25/s for 6 s is six ticks.
		# Blade Storm at 1 s for 30 s is thirty pulses, the last on the deadline.
		if next_tick > until:
			continue
		if now >= next_tick:
			if key == "dot":
				(events["dot"] as Array).append({
					"dps": float(e.get("dps", 0.0)),
					"dtype": str(e.get("dtype", "physical")),
					"by": int(e.get("by", -1)),
					"by_name": str(e.get("by_name", "")),
				})
			elif key == "blade_storm" or key == "ground_pool":
				var pulse := {
					"radius": float(e.get("radius", 0.0)),
					"amount": float(e.get("amount", 0.0)),
					"dtype": str(e.get("dtype", "physical")),
				}
				if e.has("origin_x"):
					pulse["origin_x"] = float(e.get("origin_x", 0.0))
					pulse["origin_z"] = float(e.get("origin_z", 0.0))
				if float(e.get("slow", 0.0)) > 0.0:
					pulse["slow"] = float(e.get("slow", 0.0))
					pulse["slow_time"] = float(e.get("slow_time", 0.0))
				(events["pulse"] as Array).append(pulse)
			elif key == "sanctuary":
				(events["aid"] as Array).append({
					"radius": float(e.get("radius", 0.0)),
					"hp": int(e.get("hp", 0)),
					"mp": int(e.get("mp", 0)),
				})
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


## Remove the first harmful status, or every harmful status. Returns how
## many were removed. Stun is first in the list, so a single cleanse can
## take a stun.
static func cleanse(statuses: Dictionary, now: float, all_of_them: bool) -> int:
	var removed := 0
	for key in HARMFUL:
		if has(statuses, key, now):
			statuses.erase(key)
			removed += 1
			if not all_of_them:
				return removed
	return removed


## An action breaks stealth unless the status persists (Predator). The
## returned exit rides on the hit that broke it.
static func release_on_action(statuses: Dictionary) -> Dictionary:
	var info := {"broke": false, "exit": "", "exit_stun": 0.0}
	if not statuses.has("stealth"):
		return info
	var entry: Dictionary = statuses["stealth"]
	if bool(entry.get("persist", false)):
		return info
	info["broke"] = true
	info["exit"] = str(entry.get("exit", ""))
	info["exit_stun"] = float(entry.get("exit_stun", 0.0))
	statuses.erase("stealth")
	return info


## Living echoes. Each one adds `ratio` of a landed hit, and one enemy hit
## that reaches an echo erases that echo.
static func echo_count(statuses: Dictionary, now: float) -> int:
	var count := 0
	for key in statuses:
		if str(key).begins_with("echo") and has(statuses, str(key), now):
			count += 1
	return count


static func echo_damage(dealt: int, statuses: Dictionary, now: float) -> int:
	if dealt < 1:
		return 0
	var extra := 0
	for key in statuses:
		if str(key).begins_with("echo") and has(statuses, str(key), now):
			extra += int(round(float(dealt) * value(statuses, str(key), "ratio")))
	return extra


static func kill_echo(statuses: Dictionary, now: float) -> bool:
	for key in statuses.keys():
		if str(key).begins_with("echo") and has(statuses, str(key), now):
			statuses.erase(key)
			return true
	return false


## The flags the clients see for tag words, mesh hiding and scale.
static func flags(statuses: Dictionary, now: float) -> Dictionary:
	return {
		"stun": has(statuses, "stun", now),
		"freeze": has(statuses, "freeze", now),
		"root": has(statuses, "root", now) and not has(statuses, "stun", now) and not has(statuses, "freeze", now),
		"polymorph": has(statuses, "polymorph", now),
		"stealth": has(statuses, "stealth", now),
		"sleep": has(statuses, "sleep", now),
		"shrink": has(statuses, "shrink", now),
	}


## Short badge code and color for every status key, shared by overhead tags
## and the HUD status row.
const BADGES := {
	"stun": {"code": "STN", "color": Color(1.0, 0.85, 0.25), "debuff": true},
	"freeze": {"code": "FRZ", "color": Color(0.52, 0.90, 1.0), "debuff": true},
	"root": {"code": "ROT", "color": Color(0.85, 0.55, 0.25), "debuff": true},
	"silence": {"code": "SIL", "color": Color(0.75, 0.75, 0.85), "debuff": true},
	"blind": {"code": "BLD", "color": Color(0.55, 0.55, 0.6), "debuff": true},
	"sleep": {"code": "SLP", "color": Color(0.62, 0.55, 0.95), "debuff": true},
	"shrink": {"code": "SHR", "color": Color(0.75, 0.45, 0.95), "debuff": true},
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
	"leech": {"code": "LCH", "color": Color(0.85, 0.25, 0.35), "debuff": false},
	"aegis": {"code": "AEG", "color": Color(0.95, 0.85, 0.45), "debuff": false},
	"skill_ward": {"code": "WAD", "color": Color(0.65, 0.85, 1.0), "debuff": false},
	"blade_storm": {"code": "STM", "color": Color(1.0, 0.55, 0.25), "debuff": false},
	"ground_pool": {"code": "RAIN", "color": Color(0.45, 0.25, 0.7), "debuff": false},
	"sanctuary": {"code": "SNC", "color": Color(0.85, 0.95, 0.55), "debuff": false},
	"crit_buff": {"code": "CRT", "color": Color(1.0, 0.75, 0.3), "debuff": false},
	"unbreakable": {"code": "IMM", "color": Color(0.95, 0.35, 0.22), "debuff": false},
	"damage_buff": {"code": "DMG", "color": Color(1.0, 0.55, 0.35), "debuff": false},
	"trap": {"code": "TRP", "color": Color(0.9, 0.45, 0.2), "debuff": false},
	"eth_fire": {"code": "EF+", "color": Color(1.0, 0.48, 0.18), "debuff": false},
	"eth_water": {"code": "EW+", "color": Color(0.28, 0.78, 1.0), "debuff": false},
	"eth_earth": {"code": "EE+", "color": Color(0.84, 0.62, 0.30), "debuff": false},
	"eth_air": {"code": "EA+", "color": Color(0.70, 0.96, 0.98), "debuff": false},
}


## Every active status mapped to its expiry deadline on the simulation clock,
## so clients can render overhead badges and timed HUD pills without polling.
static func visible_statuses(statuses: Dictionary, now: float) -> Dictionary:
	var active := {}
	for key in statuses:
		if INTERNAL_KEYS.has(str(key)):
			continue
		var entry: Variant = statuses[key]
		if entry is Dictionary:
			var until := float((entry as Dictionary).get("until", -1.0))
			if until > now:
				active[str(key)] = until
	return active


static func badge(key: String) -> Dictionary:
	if str(key).begins_with("echo"):
		return {"code": "CLN", "color": Color(0.55, 0.45, 0.75), "debuff": false}
	return BADGES.get(key, {"code": key.substr(0, 3).to_upper(), "color": Color.WHITE, "debuff": false})
