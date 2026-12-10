extends RefCounted
## Unit tests for DuelRules (1v1 PvP duels with Ouro wager escrow).


static func run() -> Dictionary:
	var failures: Array = []

	var v_bad := DuelRules.validate_invite(1, 2, 50, 100, false, false, false)
	if bool(v_bad["ok"]) or str(v_bad["reason"]) != "not_peacetime":
		failures.append("invite outside peacetime must fail")

	var v_poor := DuelRules.validate_invite(1, 2, 150, 100, true, false, false)
	if bool(v_poor["ok"]) or str(v_poor["reason"]) != "insufficient_gold":
		failures.append("invite with wager > gold must fail")

	var v_ok := DuelRules.validate_invite(1, 2, 50, 100, true, false, false)
	if not bool(v_ok["ok"]):
		failures.append("valid peacetime invite should pass")

	var acc_poor := DuelRules.validate_accept(50, 100, 20, true, false, false)
	if bool(acc_poor["ok"]) or str(acc_poor["reason"]) != "target_insufficient_gold":
		failures.append("accept must reject underfunded target")

	var pay_win := DuelRules.settle_escrow(75, "win_a")
	if int(pay_win["a_payout"]) != 150 or int(pay_win["b_payout"]) != 0:
		failures.append("win_a must pay 2*wager to A")

	var pay_ref := DuelRules.settle_escrow(75, "refund")
	if int(pay_ref["a_payout"]) != 75 or int(pay_ref["b_payout"]) != 75:
		failures.append("refund must return wager to both")

	var hit_safe := DuelRules.apply_nonlethal_hit(50.0, 20.0)
	if not is_equal_approx(float(hit_safe["hp"]), 30.0) or bool(hit_safe["finished"]):
		failures.append("non-lethal hit should reduce HP without finishing")

	var hit_end := DuelRules.apply_nonlethal_hit(15.0, 40.0)
	if not is_equal_approx(float(hit_end["hp"]), DuelRules.FINISH_HP) or not bool(hit_end["finished"]):
		failures.append("lethal hit in duel must clamp to 1 HP and finish duel")

	if not DuelRules.in_ring(DuelRules.RING_CENTER):
		failures.append("ring center must be inside ring")
	if DuelRules.in_ring(DuelRules.RING_CENTER + Vector3(DuelRules.RING_RADIUS + 2.0, 0.0, 0.0)):
		failures.append("point past radius must be outside ring")

	var ro := DuelRules.step_ring_out(4.5, false, 0.6)
	if not bool(ro["forfeited"]):
		failures.append("ring out past grace seconds must forfeit")
	var ro_reset := DuelRules.step_ring_out(4.5, true, 0.1)
	if float(ro_reset["timer"]) != 0.0 or bool(ro_reset["forfeited"]):
		failures.append("re-entering ring must reset ring-out timer")

	var board := {}
	DuelRules.record_result(board, "Arb1", "Roc1", 50)
	DuelRules.record_result(board, "Arb1", "Roc1", 25)
	var rows := DuelRules.sorted_board(board)
	if rows.size() != 2 or str(rows[0]["name"]) != "Arb1" or int(rows[0]["wins"]) != 2 or int(rows[0]["ouro_won"]) != 75:
		failures.append("duel leaderboard sorting/aggregation mismatch")

	return {"pass": failures.is_empty(), "failures": failures}
