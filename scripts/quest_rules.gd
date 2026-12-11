class_name QuestRules
extends RefCounted
## Pure static quest catalog, progress tracking, reward calculation, and
## HUD pinning rules (up to 3 pinned quests). Covers the real gameplay loops:
## Ethereum Knowledge / ETH Relics, Praça Duels, Torre Infinita, and War of Nations.
## No scene tree, no disk I/O, no network.

const MAX_PINNED := 3

const ORDER := [
	"eth_shards_1",
	"eth_forge_1",
	"eth_refine_3",
	"eth_awaken_7",
	"duel_first",
	"duel_wins_3",
	"tower_floor_3",
	"tower_floor_6",
	"tower_floor_10",
	"war_skills_15",
	"war_kills_3",
	"war_relic_1",
]

## mode: "inc" adds amount cumulatively, "max" keeps highest milestone reached.
const CATALOG := {
	"eth_shards_1": {
		"category": "eth",
		"event": "eth_shards",
		"mode": "inc",
		"target": 10,
		"reward_gold": 40,
		"reward_shards": 0,
		"reward_exp": 50,
		"title_key": "q_eth_shards_1_title",
		"desc_key": "q_eth_shards_1_desc",
	},
	"eth_forge_1": {
		"category": "eth",
		"event": "eth_forge",
		"mode": "inc",
		"target": 1,
		"reward_gold": 60,
		"reward_shards": 2,
		"reward_exp": 80,
		"title_key": "q_eth_forge_1_title",
		"desc_key": "q_eth_forge_1_desc",
	},
	"eth_refine_3": {
		"category": "eth",
		"event": "eth_refine",
		"mode": "max",
		"target": 3,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 120,
		"title_key": "q_eth_refine_3_title",
		"desc_key": "q_eth_refine_3_desc",
	},
	"eth_awaken_7": {
		"category": "eth",
		"event": "eth_refine",
		"mode": "max",
		"target": 7,
		"reward_gold": 300,
		"reward_shards": 10,
		"reward_exp": 250,
		"title_key": "q_eth_awaken_7_title",
		"desc_key": "q_eth_awaken_7_desc",
	},
	"duel_first": {
		"category": "duel",
		"event": "duel_complete",
		"mode": "inc",
		"target": 1,
		"reward_gold": 35,
		"reward_shards": 0,
		"reward_exp": 40,
		"title_key": "q_duel_first_title",
		"desc_key": "q_duel_first_desc",
	},
	"duel_wins_3": {
		"category": "duel",
		"event": "duel_win",
		"mode": "inc",
		"target": 3,
		"reward_gold": 110,
		"reward_shards": 3,
		"reward_exp": 100,
		"title_key": "q_duel_wins_3_title",
		"desc_key": "q_duel_wins_3_desc",
	},
	"tower_floor_3": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 3,
		"reward_gold": 50,
		"reward_shards": 2,
		"reward_exp": 60,
		"title_key": "q_tower_floor_3_title",
		"desc_key": "q_tower_floor_3_desc",
	},
	"tower_floor_6": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 6,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 140,
		"title_key": "q_tower_floor_6_title",
		"desc_key": "q_tower_floor_6_desc",
	},
	"tower_floor_10": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 10,
		"reward_gold": 260,
		"reward_shards": 8,
		"reward_exp": 260,
		"title_key": "q_tower_floor_10_title",
		"desc_key": "q_tower_floor_10_desc",
	},
	"war_skills_15": {
		"category": "war",
		"event": "war_skill_hit",
		"mode": "inc",
		"target": 15,
		"reward_gold": 60,
		"reward_shards": 2,
		"reward_exp": 70,
		"title_key": "q_war_skills_15_title",
		"desc_key": "q_war_skills_15_desc",
	},
	"war_kills_3": {
		"category": "war",
		"event": "war_kill",
		"mode": "inc",
		"target": 3,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 120,
		"title_key": "q_war_kills_3_title",
		"desc_key": "q_war_kills_3_desc",
	},
	"war_relic_1": {
		"category": "war",
		"event": "war_relic",
		"mode": "inc",
		"target": 1,
		"reward_gold": 150,
		"reward_shards": 5,
		"reward_exp": 160,
		"title_key": "q_war_relic_1_title",
		"desc_key": "q_war_relic_1_desc",
	},
}


static func default_state() -> Dictionary:
	var out := {}
	for qid in ORDER:
		out[qid] = {"progress": 0, "claimed": false}
	return out


static func default_pinned() -> Array:
	return ["eth_shards_1", "duel_first", "tower_floor_3"]


static func sanitize_state(raw: Variant) -> Dictionary:
	var out := default_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for qid in ORDER:
		var def: Dictionary = CATALOG[qid]
		var target := int(def["target"])
		var row: Variant = d.get(qid, {})
		if typeof(row) == TYPE_DICTIONARY:
			var prog := clampi(int((row as Dictionary).get("progress", 0)), 0, target)
			var claimed := bool((row as Dictionary).get("claimed", false))
			if claimed:
				prog = target
			out[qid] = {"progress": prog, "claimed": claimed}
	return out


static func sanitize_pinned(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return default_pinned()
	for item in (raw as Array):
		var qid := str(item)
		if CATALOG.has(qid) and not out.has(qid):
			out.append(qid)
			if out.size() >= MAX_PINNED:
				break
	return out


static func toggle_pin(pinned: Array, qid: String) -> Array:
	var out := sanitize_pinned(pinned)
	if not CATALOG.has(qid):
		return out
	var idx := out.find(qid)
	if idx >= 0:
		out.remove_at(idx)
		return out
	if out.size() >= MAX_PINNED:
		out.pop_front()
	out.append(qid)
	return out


static func progress_of(state: Dictionary, qid: String) -> int:
	if not CATALOG.has(qid):
		return 0
	var row: Dictionary = state.get(qid, {})
	return clampi(int(row.get("progress", 0)), 0, int(CATALOG[qid]["target"]))


static func target_of(qid: String) -> int:
	if not CATALOG.has(qid):
		return 1
	return int(CATALOG[qid]["target"])


static func is_complete(state: Dictionary, qid: String) -> bool:
	if not CATALOG.has(qid):
		return false
	return progress_of(state, qid) >= target_of(qid)


static func is_claimed(state: Dictionary, qid: String) -> bool:
	if not CATALOG.has(qid):
		return false
	var row: Dictionary = state.get(qid, {})
	return bool(row.get("claimed", false))


static func can_claim(state: Dictionary, qid: String) -> bool:
	return is_complete(state, qid) and not is_claimed(state, qid)


## Applies one gameplay event across all matching unclaimed quests.
## Returns {"changed": bool, "newly_completed": Array, "state": Dictionary}.
static func record_event(state: Dictionary, event_kind: String, amount: int = 1) -> Dictionary:
	var next := sanitize_state(state)
	var changed := false
	var newly_completed: Array = []
	if amount <= 0 or event_kind.is_empty():
		return {"changed": false, "newly_completed": newly_completed, "state": next}
	for qid in ORDER:
		var def: Dictionary = CATALOG[qid]
		if str(def["event"]) != event_kind:
			continue
		var row: Dictionary = next[qid]
		if bool(row["claimed"]):
			continue
		var target := int(def["target"])
		var prev := int(row["progress"])
		var updated := prev
		if str(def["mode"]) == "max":
			updated = clampi(maxi(prev, amount), 0, target)
		else:
			updated = clampi(prev + amount, 0, target)
		if updated != prev:
			row["progress"] = updated
			next[qid] = row
			changed = true
			if prev < target and updated >= target:
				newly_completed.append(qid)
	return {"changed": changed, "newly_completed": newly_completed, "state": next}


static func claim(state: Dictionary, qid: String) -> Dictionary:
	var next := sanitize_state(state)
	if not CATALOG.has(qid):
		return {"ok": false, "error": "unknown_quest", "state": next, "reward": {}}
	if is_claimed(next, qid):
		return {"ok": false, "error": "already_claimed", "state": next, "reward": {}}
	if not is_complete(next, qid):
		return {"ok": false, "error": "not_complete", "state": next, "reward": {}}
	var def: Dictionary = CATALOG[qid]
	next[qid] = {"progress": int(def["target"]), "claimed": true}
	return {
		"ok": true,
		"error": "",
		"state": next,
		"reward": {
			"gold": int(def["reward_gold"]),
			"shards": int(def["reward_shards"]),
			"exp": int(def["reward_exp"]),
		},
	}
