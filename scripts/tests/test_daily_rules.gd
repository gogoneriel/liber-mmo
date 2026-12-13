extends RefCounted
## DailyRules: once per Brasilia day, 10 pieces, 10% level XP, a 2 h +50% buff.

## 2026-12-13 12:00:00 UTC, which is 09:00 in Brasilia.
const NOON := 1797163200


static func run() -> Dictionary:
	var failures: Array[String] = []

	if DailyRules.PIECES_COST != 10 or DailyRules.BUFF_SECONDS != 7200:
		failures.append("the quest is not 10 pieces and a 2 h buff")
	if DailyRules.RESET_OFFSET_SECONDS != 3 * 3600:
		failures.append("the day does not turn at 03:00 UTC")

	# 02:59:59 UTC and 03:00:00 UTC of the same UTC date are different Brasilia days.
	var utc_midnight := NOON - 12 * 3600
	if DailyRules.day_index(utc_midnight + 3 * 3600 - 1) + 1 != DailyRules.day_index(utc_midnight + 3 * 3600):
		failures.append("the day does not turn at 03:00 UTC")
	if DailyRules.day_index(NOON) != DailyRules.day_index(NOON + 3600):
		failures.append("two hours of the same day differ")
	if DailyRules.seconds_to_reset(utc_midnight + 3 * 3600) != 86400:
		failures.append("a full day is not left right at the reset")
	if DailyRules.seconds_to_reset(utc_midnight + 3 * 3600 - 1) != 1:
		failures.append("one second is not left before the reset")

	var today := DailyRules.day_index(NOON)
	if DailyRules.claimed_today(0, NOON):
		failures.append("a never-claimed character counts as claimed")
	if not DailyRules.claimed_today(today, NOON) or DailyRules.claimed_today(today - 1, NOON):
		failures.append("claimed_today does not compare the day")

	if DailyRules.xp_reward(1) != 5 or DailyRules.xp_reward(10) != 18 or DailyRules.xp_reward(20) != 71:
		failures.append("the XP is not 10%% of the level cost: %d %d %d" % [DailyRules.xp_reward(1), DailyRules.xp_reward(10), DailyRules.xp_reward(20)])
	# The quest alone takes about ten days to fill a level.
	if DailyRules.xp_reward(30) * 10 < LevelRules.xp_to_next(30) - 10 or DailyRules.xp_reward(30) * 10 > LevelRules.xp_to_next(30) + 10:
		failures.append("ten claims do not fill about one level")

	if DailyRules.apply_buff(100, 0, NOON) != 100 or DailyRules.apply_buff(100, NOON, NOON) != 100:
		failures.append("an expired buff changes XP")
	if DailyRules.apply_buff(100, NOON + 1, NOON) != 150 or DailyRules.apply_buff(7, NOON + 60, NOON) != 11:
		failures.append("a live buff is not +50%")
	if DailyRules.apply_buff(0, NOON + 60, NOON) != 0:
		failures.append("a zero grant grew")
	if DailyRules.buff_seconds_left(NOON + 90, NOON) != 90 or DailyRules.buff_seconds_left(NOON - 5, NOON) != 0:
		failures.append("buff seconds left is wrong")

	if DailyRules.check(0, NOON, 10, false) != "":
		failures.append("a fresh claim with 10 pieces is refused")
	if DailyRules.check(0, NOON, 9, false) != "shards":
		failures.append("9 pieces are accepted")
	if DailyRules.check(today, NOON, 50, false) != "claimed":
		failures.append("a second claim the same day is accepted")
	if DailyRules.check(today - 1, NOON, 10, true) != "bag_full":
		failures.append("a full bag is not refused")
	if DailyRules.check(today - 1, NOON, 10, false) != "":
		failures.append("the next day is not open")

	var res := DailyRules.claim(0, 0, NOON, 12, 10, false)
	if not bool(res["ok"]) or int(res["shards"]) != 2 or int(res["xp"]) != 18 \
			or int(res["day"]) != today or int(res["buff_until"]) != NOON + 7200:
		failures.append("a good claim returned %s" % str(res))
	# A second claim the next day refreshes the buff; it does not add to the time left.
	var next_day := NOON + 86400
	var again := DailyRules.claim(today, NOON + 7200, next_day, 10, 10, false)
	if not bool(again["ok"]) or int(again["buff_until"]) != next_day + 7200:
		failures.append("a re-claim stacked the buff")
	var bad := DailyRules.claim(today, 5, NOON, 40, 10, false)
	if bool(bad["ok"]) or int(bad["shards"]) != 40 or int(bad["buff_until"]) != 5 or int(bad["day"]) != today:
		failures.append("a refused claim changed the state")

	return {"pass": failures.is_empty(), "failures": failures}
