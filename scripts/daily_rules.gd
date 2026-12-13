class_name DailyRules
extends RefCounted
## The daily Ethereum quest (docs/design/economy.md, section 3). Hand in 10
## pieces once per day for one +0 Ethereum, XP worth 10% of the current
## level's cost, and a 2 h +50% XP buff. The day turns at midnight Brasilia
## time, which is 03:00 UTC. Pure static rules over unix seconds; the caller
## supplies the clock and owns the saved state.


const PIECES_COST := 10
const XP_FRACTION := 0.10
const BUFF_SECONDS := 7200
const BUFF_MULT := 1.5
## Brasilia is UTC-3 all year, so the day starts 3 h after 00:00 UTC.
const RESET_OFFSET_SECONDS := 10800
const DAY_SECONDS := 86400


## Day number in Brasilia time. A saved day of 0 means never claimed.
static func day_index(unix_now: int) -> int:
	return int(floor(float(unix_now - RESET_OFFSET_SECONDS) / float(DAY_SECONDS)))


static func claimed_today(last_day: int, unix_now: int) -> bool:
	return last_day > 0 and last_day == day_index(unix_now)


## Seconds until the next reset.
static func seconds_to_reset(unix_now: int) -> int:
	var next_start := (day_index(unix_now) + 1) * DAY_SECONDS + RESET_OFFSET_SECONDS
	return maxi(0, next_start - unix_now)


## XP the claim pays: 10% of the cost of the current level (never below 1).
static func xp_reward(level: int) -> int:
	return maxi(1, int(round(float(LevelRules.xp_to_next(level)) * XP_FRACTION)))


static func buff_active(buff_until: int, unix_now: int) -> bool:
	return buff_until > unix_now


static func buff_seconds_left(buff_until: int, unix_now: int) -> int:
	return maxi(0, buff_until - unix_now)


## XP after the buff: +50% while it runs, the plain amount otherwise.
static func apply_buff(amount: int, buff_until: int, unix_now: int) -> int:
	if amount <= 0 or not buff_active(buff_until, unix_now):
		return amount
	return int(round(float(amount) * BUFF_MULT))


## "" when the quest can be handed in, else "claimed", "shards" or "bag_full".
static func check(last_day: int, unix_now: int, shards: int, bag_full: bool) -> String:
	if claimed_today(last_day, unix_now):
		return "claimed"
	if shards < PIECES_COST:
		return "shards"
	if bag_full:
		return "bag_full"
	return ""


## Resolve one claim. The buff timer is refreshed to a full 2 h from now and
## never stacks on the time already left. `ok` false leaves every value as it was.
static func claim(last_day: int, buff_until: int, unix_now: int, shards: int, level: int, bag_full: bool) -> Dictionary:
	var err := check(last_day, unix_now, shards, bag_full)
	if err != "":
		return {"ok": false, "error": err, "day": last_day, "buff_until": buff_until, "shards": shards, "xp": 0}
	return {
		"ok": true,
		"error": "",
		"day": day_index(unix_now),
		"buff_until": unix_now + BUFF_SECONDS,
		"shards": shards - PIECES_COST,
		"xp": xp_reward(level),
	}
