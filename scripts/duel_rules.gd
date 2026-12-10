class_name DuelRules
extends RefCounted
## Pure deterministic rules for 1v1 PvP duels in the Castle Main Square.
## Supports consensual invites, optional Ouro wager escrow, 3-2-1 countdown,
## East Duel Ring leash, non-lethal 1 HP finish, and atomic settlement/refund.

const COUNTDOWN_SECONDS := 3.0
const RING_OUT_GRACE_SECONDS := 5.0
const MAX_DUEL_SECONDS := 180.0
const INVITE_TTL_SECONDS := 30.0
const FINISH_HP := 1.0
const RING_CENTER := Vector3(28.0, 0.0, 0.0)
const RING_RADIUS := 14.0
const SPAWN_OFFSET := 6.5


static func clamp_wager(raw_wager: int, gold_cap: int = 99999) -> int:
	return clampi(raw_wager, 0, gold_cap)


static func validate_invite(
	challenger_id: int,
	target_id: int,
	wager: int,
	challenger_gold: int,
	in_peacetime: bool,
	challenger_busy: bool,
	target_busy: bool
) -> Dictionary:
	if not in_peacetime:
		return {"ok": false, "reason": "not_peacetime"}
	if challenger_id <= 0 or target_id <= 0 or challenger_id == target_id:
		return {"ok": false, "reason": "invalid_target"}
	if challenger_busy:
		return {"ok": false, "reason": "challenger_busy"}
	if target_busy:
		return {"ok": false, "reason": "target_busy"}
	if wager < 0:
		return {"ok": false, "reason": "invalid_wager"}
	if challenger_gold < wager:
		return {"ok": false, "reason": "insufficient_gold"}
	return {"ok": true, "reason": ""}


static func validate_accept(
	wager: int,
	challenger_gold: int,
	target_gold: int,
	in_peacetime: bool,
	challenger_busy: bool,
	target_busy: bool
) -> Dictionary:
	if not in_peacetime:
		return {"ok": false, "reason": "not_peacetime"}
	if challenger_busy or target_busy:
		return {"ok": false, "reason": "busy"}
	if wager < 0:
		return {"ok": false, "reason": "invalid_wager"}
	if challenger_gold < wager:
		return {"ok": false, "reason": "challenger_insufficient_gold"}
	if target_gold < wager:
		return {"ok": false, "reason": "target_insufficient_gold"}
	return {"ok": true, "reason": ""}


## Starting positions facing each other inside the East Courtyard Duel Ring.
static func ring_spawn_positions() -> Dictionary:
	return {
		"a_pos": Vector3(RING_CENTER.x - SPAWN_OFFSET, 1.5, RING_CENTER.z),
		"a_yaw": PI * 0.5,
		"b_pos": Vector3(RING_CENTER.x + SPAWN_OFFSET, 1.5, RING_CENTER.z),
		"b_yaw": -PI * 0.5,
	}


static func in_ring(pos: Vector3) -> bool:
	var dx := pos.x - RING_CENTER.x
	var dz := pos.z - RING_CENTER.z
	return dx * dx + dz * dz <= RING_RADIUS * RING_RADIUS


## Returns the Ouro payout dict for a duel resolution:
##   outcome == "win_a" -> A gets 2*wager
##   outcome == "win_b" -> B gets 2*wager
##   outcome == "refund" -> A gets wager, B gets wager (War start / draw / cancel)
static func settle_escrow(wager: int, outcome: String) -> Dictionary:
	var w := maxi(0, wager)
	match outcome:
		"win_a":
			return {"a_payout": w * 2, "b_payout": 0}
		"win_b":
			return {"a_payout": 0, "b_payout": w * 2}
		_:
			return {"a_payout": w, "b_payout": w}


## Advance one player's ring-out timer; returns {timer, forfeited}.
static func step_ring_out(current_timer: float, is_inside: bool, delta: float) -> Dictionary:
	if is_inside:
		return {"timer": 0.0, "forfeited": false}
	var next := current_timer + maxf(0.0, delta)
	return {"timer": next, "forfeited": next >= RING_OUT_GRACE_SECONDS}


## Apply lethal-clamp check for an active duelist taking damage.
## Returns {hp, finished}.
static func apply_nonlethal_hit(current_hp: float, damage: float) -> Dictionary:
	var next_hp := current_hp - maxf(0.0, damage)
	if next_hp <= FINISH_HP:
		return {"hp": FINISH_HP, "finished": true}
	return {"hp": next_hp, "finished": false}


## Record a 1v1 win/loss in the Arena Master's session leaderboard dict.
static func record_result(board: Dictionary, winner_name: String, loser_name: String, wager: int) -> void:
	var w_key := winner_name.strip_edges()
	var l_key := loser_name.strip_edges()
	if not w_key.is_empty():
		var w_row: Dictionary = board.get(w_key, {"name": w_key, "wins": 0, "losses": 0, "ouro_won": 0})
		w_row["wins"] = int(w_row.get("wins", 0)) + 1
		w_row["ouro_won"] = int(w_row.get("ouro_won", 0)) + maxi(0, wager)
		board[w_key] = w_row
	if not l_key.is_empty():
		var l_row: Dictionary = board.get(l_key, {"name": l_key, "wins": 0, "losses": 0, "ouro_won": 0})
		l_row["losses"] = int(l_row.get("losses", 0)) + 1
		board[l_key] = l_row


static func sorted_board(board: Dictionary, limit: int = 12) -> Array:
	var rows: Array = []
	for key in board:
		rows.append((board[key] as Dictionary).duplicate())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa := int(a.get("wins", 0))
		var wb := int(b.get("wins", 0))
		if wa != wb:
			return wa > wb
		var la := int(a.get("losses", 0))
		var lb := int(b.get("losses", 0))
		if la != lb:
			return la < lb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	if rows.size() > limit:
		rows.resize(limit)
	return rows
