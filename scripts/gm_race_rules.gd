class_name GmRaceRules
extends RefCounted
## Pinned GM tester race clock. Keep in sync with tools/gm-panel/gm_race.py
## and the portal constants. No disk, no HTTP.

const START_UNIX := 1799254800 ## 2027-01-06T17:00:00Z
const END_UNIX := 1807894800 ## 2027-04-16T17:00:00Z


static func phase_at(now_unix: int) -> String:
	if now_unix < START_UNIX:
		return "wait"
	if now_unix < END_UNIX:
		return "season"
	return "result"


static func season_day(now_unix: int) -> int:
	if now_unix < START_UNIX:
		return 0
	if now_unix >= END_UNIX:
		return 100
	return mini(100, int((now_unix - START_UNIX) / 86400) + 1)


static func days_until_start(now_unix: int) -> int:
	if now_unix >= START_UNIX:
		return 0
	return int(ceili(float(START_UNIX - now_unix) / 86400.0))


static func toast_key(now_unix: int) -> String:
	var phase := phase_at(now_unix)
	if phase == "wait":
		return "gm_race_toast_wait"
	if phase == "season":
		return "gm_race_toast_season"
	return "gm_race_toast_result"
