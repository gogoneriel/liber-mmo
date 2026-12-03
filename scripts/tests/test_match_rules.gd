extends RefCounted
## Unit tests for MatchRules. Runs headless through run_tests.gd.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Start: both poles need at least one player.
	if MatchRules.can_start(0, 0):
		failures.append("start allowed with nobody connected")
	if MatchRules.can_start(1, 0) or MatchRules.can_start(0, 1):
		failures.append("start allowed with one pole empty")
	if not MatchRules.can_start(1, 1) or not MatchRules.can_start(4, 2):
		failures.append("start blocked with both poles present")

	# End by points at 15-0, even with 479 s left.
	var result := MatchRules.decide(15, 0, 479.0, "")
	if not bool(result["ended"]) or str(result["reason"]) != "points" or str(result["winner"]) != "aethor":
		failures.append("15-0 with time left did not end by points for aethor")
	result = MatchRules.decide(0, 15, 479.0, "")
	if str(result["winner"]) != "drakhar" or str(result["reason"]) != "points":
		failures.append("0-15 did not end by points for drakhar")

	# End by time with 3-1.
	result = MatchRules.decide(3, 1, 0.0, "")
	if not bool(result["ended"]) or str(result["winner"]) != "aethor" or str(result["reason"]) != "time":
		failures.append("3-1 at time did not end by time for aethor")
	result = MatchRules.decide(1, 3, 0.0, "")
	if str(result["winner"]) != "drakhar" or str(result["reason"]) != "time":
		failures.append("1-3 at time did not end by time for drakhar")

	# Tiebreak by holder at 5-5.
	result = MatchRules.decide(5, 5, 0.0, "drakhar")
	if not bool(result["ended"]) or str(result["winner"]) != "drakhar" or str(result["reason"]) != "relic":
		failures.append("5-5 with drakhar holding did not go to drakhar by relic")
	result = MatchRules.decide(5, 5, 0.0, "aethor")
	if str(result["winner"]) != "aethor" or str(result["reason"]) != "relic":
		failures.append("5-5 with aethor holding did not go to aethor by relic")

	# Draw at 5-5 with no holder.
	result = MatchRules.decide(5, 5, 0.0, "")
	if not bool(result["ended"]) or str(result["winner"]) != "draw" or str(result["reason"]) != "draw":
		failures.append("5-5 with no holder is not a draw")

	# 14-14 with time left never ends.
	result = MatchRules.decide(14, 14, 10.0, "aethor")
	if bool(result["ended"]):
		failures.append("14-14 with time left ended")
	result = MatchRules.decide(14, 0, 10.0, "")
	if bool(result["ended"]):
		failures.append("14-0 with time left ended")

	# Points beat the clock.
	result = MatchRules.decide(15, 14, 0.0, "drakhar")
	if str(result["reason"]) != "points":
		failures.append("points did not beat the clock")

	# Constants and reason strings.
	if MatchRules.MATCH_SECONDS != 480.0:
		failures.append("MATCH_SECONDS is not 480.0")
	if MatchRules.SCORE_TO_WIN != 15:
		failures.append("SCORE_TO_WIN is not 15")
	if MatchRules.END_BANNER_SECONDS != 10.0:
		failures.append("END_BANNER_SECONDS is not 10.0")

	return {"pass": failures.is_empty(), "failures": failures}
