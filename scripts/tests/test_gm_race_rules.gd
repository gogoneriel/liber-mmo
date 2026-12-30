extends RefCounted
## GM tester race clock: wait, 100-day season, result.


static func run() -> Dictionary:
	var failures: Array[String] = []
	if GmRaceRules.START_UNIX != 1799254800:
		failures.append("season start unix drifted")
	if GmRaceRules.END_UNIX != 1807894800:
		failures.append("season end unix drifted")
	if GmRaceRules.END_UNIX - GmRaceRules.START_UNIX != 100 * 86400:
		failures.append("season is not 100 days")
	if GmRaceRules.phase_at(GmRaceRules.START_UNIX - 1) != "wait":
		failures.append("the second before start is not wait")
	if GmRaceRules.phase_at(GmRaceRules.START_UNIX) != "season":
		failures.append("start instant is not season")
	if GmRaceRules.phase_at(GmRaceRules.END_UNIX - 1) != "season":
		failures.append("the second before end is not season")
	if GmRaceRules.phase_at(GmRaceRules.END_UNIX) != "result":
		failures.append("end instant is not result")
	if GmRaceRules.season_day(GmRaceRules.START_UNIX) != 1:
		failures.append("season day at start is not 1")
	if GmRaceRules.season_day(GmRaceRules.START_UNIX + 86400) != 2:
		failures.append("season day 2 is wrong")
	if GmRaceRules.season_day(GmRaceRules.END_UNIX) != 100:
		failures.append("result season day is not 100")
	if GmRaceRules.toast_key(GmRaceRules.START_UNIX - 10) != "gm_race_toast_wait":
		failures.append("wait toast key is wrong")
	if GmRaceRules.toast_key(GmRaceRules.START_UNIX + 10) != "gm_race_toast_season":
		failures.append("season toast key is wrong")
	if GmRaceRules.toast_key(GmRaceRules.END_UNIX) != "gm_race_toast_result":
		failures.append("result toast key is wrong")
	for code in Locale.CODES:
		for key in ["gm_race_toast_title", "gm_race_toast_wait", "gm_race_toast_season", "gm_race_toast_result"]:
			if Locale.line(code, key).is_empty():
				failures.append("%s is missing %s" % [code, key])
	if not Locale.line("pt-BR", "gm_race_toast_season").contains("%d"):
		failures.append("pt-BR season toast does not take the day number")
	if not Locale.line("en", "gm_race_toast_season").contains("%d"):
		failures.append("en season toast does not take the day number")
	return {"pass": failures.is_empty(), "failures": failures}
