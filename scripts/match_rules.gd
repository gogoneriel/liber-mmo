class_name MatchRules
extends RefCounted
## Pure static logic for the round flow (milestone-2 match rules).
## Phases are the strings "aguardando", "em_jogo", "encerrada".

const MATCH_SECONDS := 480.0
const SCORE_TO_WIN := 15
const END_BANNER_SECONDS := 10.0


## The round only runs when both poles have at least one connected player.
static func can_start(aethor_connected: int, drakhar_connected: int) -> bool:
	return aethor_connected >= 1 and drakhar_connected >= 1


static func end_by_points(score_aethor: int, score_drakhar: int) -> bool:
	return score_aethor >= SCORE_TO_WIN or score_drakhar >= SCORE_TO_WIN


## Time is up. In order: higher score wins with reason "time"; equal score
## and a holder ("aethor" or "drakhar") wins with reason "relic"; equal and
## no holder is "draw". Called only when seconds_left <= 0.
static func end_by_time(seconds_left: float, score_aethor: int, score_drakhar: int, holder: String) -> Dictionary:
	if seconds_left > 0.0:
		return {"winner": "", "reason": ""}
	if score_aethor > score_drakhar:
		return {"winner": "aethor", "reason": "time"}
	if score_drakhar > score_aethor:
		return {"winner": "drakhar", "reason": "time"}
	if holder == "aethor" or holder == "drakhar":
		return {"winner": holder, "reason": "relic"}
	return {"winner": "draw", "reason": "draw"}


## Points beat the clock: the score is evaluated before the time is
## discounted. Winner for points is whoever reached the cap (evaluation
## order picks aethor on an impossible double-cap).
static func decide(score_aethor: int, score_drakhar: int, seconds_left: float, holder: String) -> Dictionary:
	if end_by_points(score_aethor, score_drakhar):
		var by_points := "aethor" if score_aethor >= score_drakhar else "drakhar"
		return {"ended": true, "winner": by_points, "reason": "points"}
	if seconds_left <= 0.0:
		var by_time := end_by_time(seconds_left, score_aethor, score_drakhar, holder)
		return {"ended": true, "winner": str(by_time["winner"]), "reason": str(by_time["reason"])}
	return {"ended": false, "winner": "", "reason": ""}
