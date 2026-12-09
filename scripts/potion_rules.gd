class_name PotionRules
extends RefCounted
## The Alquimista's potions: three HP tiers (5%, 20%, 30%) and three MP tiers
## (5%, 20%, 30%). Restores a percent of the drinker's own max HP/MP, shares
## one cooldown, and refuses a drink that would do nothing. No scene tree, no wallet.


const COOLDOWN := 5.0
const SHORTCUTS := 4
const SKUS := {
	"hp5": {"kind": "hp", "pct": 5, "price": 4, "tier": 1, "name_key": "potion_hp5"},
	"hp20": {"kind": "hp", "pct": 20, "price": 12, "tier": 2, "name_key": "potion_hp20"},
	"hp30": {"kind": "hp", "pct": 30, "price": 22, "tier": 3, "name_key": "potion_hp30"},
	"mp5": {"kind": "mp", "pct": 5, "price": 4, "tier": 1, "name_key": "potion_mp5"},
	"mp20": {"kind": "mp", "pct": 20, "price": 12, "tier": 2, "name_key": "potion_mp20"},
	"mp30": {"kind": "mp", "pct": 30, "price": 22, "tier": 3, "name_key": "potion_mp30"},
}
const ORDER := ["hp5", "hp20", "hp30", "mp5", "mp20", "mp30"]


static func sku(id: String) -> Dictionary:
	var row: Dictionary = SKUS.get(id, {})
	return row


static func known(id: String) -> bool:
	return SKUS.has(id)


## Points restored, before the bar clamps them. Zero for an unknown sku.
static func amount_for(state: Dictionary, id: String) -> int:
	var row := sku(id)
	if row.is_empty():
		return 0
	var cap_key := "max_hp" if str(row["kind"]) == "hp" else "max_mp"
	var cap := maxi(0, int(state.get(cap_key, 0)))
	return int(round(float(cap) * float(row["pct"]) / 100.0))


## Apply one drink. Returns the points actually gained, which is 0 when the
## bar is already full or the pawn is dead.
static func restore(state: Dictionary, id: String) -> int:
	if not bool(state.get("alive", true)):
		return 0
	var row := sku(id)
	if row.is_empty():
		return 0
	var amount := amount_for(state, id)
	if str(row["kind"]) == "hp":
		return SkillEngine.heal(state, amount)
	return SkillEngine.restore_mp(state, amount)


## "" means the drink is allowed. "cooldown", "full", and "empty" refuse it
## before the wallet spends a potion.
static func can_drink(state: Dictionary, id: String, now: float, ready_at: float) -> String:
	var row := sku(id)
	if row.is_empty():
		return "empty"
	if now < ready_at:
		return "cooldown"
	if not bool(state.get("alive", false)):
		return "empty"
	var kind := str(row["kind"])
	var current := float(state.get("hp" if kind == "hp" else "mp", 0.0))
	var cap := float(state.get("max_hp" if kind == "hp" else "max_mp", 0.0))
	if current >= cap:
		return "full"
	return ""


## First free shortcut, or the slot that already holds this sku. -1 when
## every shortcut is taken by something else.
static func auto_slot(slots: Array, id: String) -> int:
	var first_free := -1
	for i in mini(slots.size(), SHORTCUTS):
		var held := str(slots[i])
		if held == id:
			return i
		if held.is_empty() and first_free < 0:
			first_free = i
	return first_free


static func empty_slots() -> Array:
	var slots: Array = []
	for _i in SHORTCUTS:
		slots.append("")
	return slots
