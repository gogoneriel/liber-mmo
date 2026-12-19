class_name WarScheduleRules
extends RefCounted
## When the War of Nations opens on the unified MMORPG server: every Sunday at
## 12:00 Brasilia time, which is 15:00 UTC (Brazil has no daylight saving time).
## The war zone stays shut at any other hour. Pure static rules: the caller
## passes the unix time, nothing here reads a clock or a disk.


const WEEK_SECONDS := 604800
const DAY_SECONDS := 86400
## 0 is Sunday, as in Time.get_datetime_dict_from_unix_time.
const WAR_WEEKDAY := 0
const START_HOUR_UTC := 15
## How long the war zone stays open.
const DURATION_SECONDS := 1800
## The notice window before the start, for the HUD and the chat call.
const COUNTDOWN_SECONDS := 300
## Guild enlistment closes 1 hour before Sunday 12:00 Brasilia (11:00 Brasilia).
const ENLIST_CUTOFF_SECONDS := 3600


## Day of the week for a unix time: 0 is Sunday. 1970-01-01 was a Thursday.
static func weekday(unix: int) -> int:
	return ((unix / DAY_SECONDS) + 4) % 7


## Start of the latest slot at or before `unix`.
static func last_start(unix: int) -> int:
	var day := unix / DAY_SECONDS
	var start := (day - ((weekday(unix) - WAR_WEEKDAY + 7) % 7)) * DAY_SECONDS + START_HOUR_UTC * 3600
	if start > unix:
		start -= WEEK_SECONDS
	return start


## Start of the first slot strictly after `unix`.
static func next_start(unix: int) -> int:
	return last_start(unix) + WEEK_SECONDS


## Slot identifier (Sunday 15:00 UTC unix timestamp) for the currently active
## war if open, or the upcoming Sunday war otherwise.
static func current_slot_id(unix: int) -> int:
	if is_open(unix):
		return last_start(unix)
	return next_start(unix)


## Unix timestamp when guild enlistment closes for `slot_start` (1h before).
static func enlist_deadline(slot_start: int) -> int:
	return slot_start - ENLIST_CUTOFF_SECONDS


## Next Sunday's war start strictly after `slot_start` (weekly buff expiry).
static func next_war_start_after(slot_start: int) -> int:
	return slot_start + WEEK_SECONDS


## True while guild leaders can still enlist for the upcoming Sunday war.
## Opens immediately after the previous war closes and locks 1h before start.
static func is_enlistment_open(unix: int) -> bool:
	if is_open(unix):
		return false
	var slot := next_start(unix)
	return unix < enlist_deadline(slot)


## Seconds until the 1-hour enlistment cutoff for the upcoming war. 0 once
## closed or while the war is running.
static func seconds_until_cutoff(unix: int) -> int:
	if not is_enlistment_open(unix):
		return 0
	return maxi(0, enlist_deadline(next_start(unix)) - unix)


static func is_open(unix: int) -> bool:
	return unix - last_start(unix) < DURATION_SECONDS


## Seconds until the war zone opens. 0 while it is open.
static func seconds_until_open(unix: int) -> int:
	if is_open(unix):
		return 0
	return next_start(unix) - unix


## Seconds left of the open window. 0 while it is shut.
static func seconds_left_open(unix: int) -> int:
	if not is_open(unix):
		return 0
	return last_start(unix) + DURATION_SECONDS - unix


## True in the notice window before the start.
static func in_countdown(unix: int) -> bool:
	var left := seconds_until_open(unix)
	return left > 0 and left <= COUNTDOWN_SECONDS


## "domingo 12:00 (Brasilia) em 2d 03h 10m" style line for the Arauto.
static func describe(unix: int, lang: String = "pt") -> String:
	var open := is_open(unix)
	if open:
		var m := seconds_left_open(unix) / 60
		return "A Guerra das Nações está aberta: %d min restantes." % m if lang != "en" else "The War of Nations is open: %d min left." % m
	var left := seconds_until_open(unix)
	var d := left / DAY_SECONDS
	var h := (left % DAY_SECONDS) / 3600
	var mi := (left % 3600) / 60
	if lang == "en":
		return "Next War of Nations: Sunday 12:00 (Brasilia) in %dd %02dh %02dm." % [d, h, mi]
	return "Próxima Guerra das Nações: domingo 12:00 (Brasília) em %dd %02dh %02dm." % [d, h, mi]
