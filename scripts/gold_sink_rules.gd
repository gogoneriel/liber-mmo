class_name GoldSinkRules
extends RefCounted
## The gold sink and the castle box (docs/design/economy.md, section 6). Gold
## spent at an NPC or the system is split: 80% is destroyed and 20% goes to one
## castle box. When a War round ends the box pays the winning nation's citizens
## who were in the battle, weighted by kills and deaths. Player-to-player gold
## (trades, duel wagers, auction proceeds) is never taxed. Pure static rules.


const BURN_PERCENT := 80
const BOX_PERCENT := 20


## Gold of a spend that goes to the castle box (20%, rounded to the nearest).
static func box_share(amount: int) -> int:
	if amount <= 0:
		return 0
	return mini(amount, (amount * BOX_PERCENT + 50) / 100)


## {"burned", "box"}: the two parts always add up to the amount spent.
static func split(amount: int) -> Dictionary:
	var box := box_share(amount)
	return {"burned": maxi(0, amount) - box, "box": box}


## A citizen's weight in the payout: 1 plus kills minus deaths, never below 1.
static func weight(kills: int, deaths: int) -> int:
	return maxi(1, 1 + kills - deaths)


## Share the box among `entries`, each {"id": int, "kills": int, "deaths": int}.
## Returns {id: gold}. Shares follow the weights; the few gold left over by
## rounding go one each to the heaviest citizens, so the whole box is paid out.
static func payout(box: int, entries: Array) -> Dictionary:
	var out := {}
	if box <= 0 or entries.is_empty():
		return out
	var total := 0
	for e in entries:
		total += weight(int((e as Dictionary).get("kills", 0)), int((e as Dictionary).get("deaths", 0)))
	var paid := 0
	var order: Array = []
	for e in entries:
		var d: Dictionary = e
		var w := weight(int(d.get("kills", 0)), int(d.get("deaths", 0)))
		var share := box * w / total
		out[int(d["id"])] = share
		paid += share
		order.append({"id": int(d["id"]), "w": w, "i": order.size()})
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["w"]) > int(b["w"]) or (int(a["w"]) == int(b["w"]) and int(a["i"]) < int(b["i"])))
	var left := box - paid
	var k := 0
	while left > 0:
		var pid := int((order[k % order.size()] as Dictionary)["id"])
		out[pid] = int(out[pid]) + 1
		left -= 1
		k += 1
	return out
