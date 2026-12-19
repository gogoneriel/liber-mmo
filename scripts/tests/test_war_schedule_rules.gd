extends RefCounted
## Unit tests for WarScheduleRules: Sunday 12:00 Brasilia (15:00 UTC) only.

## 2026-12-13 15:00:00 UTC, a Sunday.
const SUN := 1797174000
const NEXT_SUN := 1797778800


static func run() -> Dictionary:
	var failures: Array[String] = []
	if WarScheduleRules.weekday(SUN) != 0:
		failures.append("2026-12-13 must be a Sunday (weekday 0)")
	if WarScheduleRules.weekday(SUN + 86400) != 1:
		failures.append("the day after Sunday must be weekday 1")
	if WarScheduleRules.last_start(SUN) != SUN or WarScheduleRules.next_start(SUN) != NEXT_SUN:
		failures.append("at the exact start the slot is the current one")
	if not WarScheduleRules.is_open(SUN) or not WarScheduleRules.is_open(SUN + 1799):
		failures.append("the zone must be open during the window")
	if WarScheduleRules.is_open(SUN + WarScheduleRules.DURATION_SECONDS) or WarScheduleRules.is_open(SUN - 1):
		failures.append("the zone must be shut before and after the window")
	# Any other day is shut, even at the same hour.
	for d in range(1, 7):
		if WarScheduleRules.is_open(SUN + d * 86400):
			failures.append("weekday %d at 15:00 UTC must be shut" % d)
	# Sunday 11:59 Brasilia is shut, 12:00 is open.
	if WarScheduleRules.is_open(SUN - 60) or not WarScheduleRules.is_open(SUN):
		failures.append("the war opens at 12:00 Brasilia, not 11:59")
	if WarScheduleRules.seconds_until_open(SUN) != 0:
		failures.append("no wait while open")
	if WarScheduleRules.seconds_until_open(SUN + 1800) != WarScheduleRules.WEEK_SECONDS - 1800:
		failures.append("after the window the next war is a week away")
	if WarScheduleRules.seconds_until_open(SUN - 120) != 120:
		failures.append("two minutes before the start")
	if not WarScheduleRules.in_countdown(SUN - 120) or WarScheduleRules.in_countdown(SUN - 301) or WarScheduleRules.in_countdown(SUN):
		failures.append("countdown covers only the five minutes before the start")
	if WarScheduleRules.seconds_left_open(SUN + 600) != 1200 or WarScheduleRules.seconds_left_open(SUN - 5) != 0:
		failures.append("seconds_left_open is wrong")
	if WarScheduleRules.next_start(SUN + 3 * 86400) != NEXT_SUN:
		failures.append("mid-week the next start is the coming Sunday")
	if WarScheduleRules.describe(SUN - 7200).find("domingo") < 0 or WarScheduleRules.describe(SUN + 60).find("aberta") < 0:
		failures.append("describe lines are wrong")
	# 1-hour guild enlistment cutoff (11:00 Brasilia = SUN - 3600).
	if WarScheduleRules.enlist_deadline(SUN) != SUN - 3600:
		failures.append("enlist_deadline must be 1 hour before Sunday start")
	if not WarScheduleRules.is_enlistment_open(SUN - 3601) or WarScheduleRules.is_enlistment_open(SUN - 3600):
		failures.append("enlistment must stay open until 1h before war and close at exact cutoff")
	if WarScheduleRules.is_enlistment_open(SUN + 60):
		failures.append("enlistment must be closed while the war is open")
	if not WarScheduleRules.is_enlistment_open(SUN + WarScheduleRules.DURATION_SECONDS):
		failures.append("enlistment for next week must open as soon as the war closes")
	if WarScheduleRules.seconds_until_cutoff(SUN - 4000) != 400 or WarScheduleRules.seconds_until_cutoff(SUN - 100) != 0:
		failures.append("seconds_until_cutoff is wrong")
	if WarScheduleRules.current_slot_id(SUN + 60) != SUN or WarScheduleRules.current_slot_id(SUN - 100) != SUN:
		failures.append("current_slot_id must identify active or upcoming Sunday slot")
	if WarScheduleRules.next_war_start_after(SUN) != NEXT_SUN:
		failures.append("next_war_start_after must return next Sunday start")
	return {"pass": failures.is_empty(), "failures": failures}
