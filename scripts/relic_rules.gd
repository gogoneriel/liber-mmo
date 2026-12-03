class_name RelicRules
extends RefCounted
## Pure static logic for the Relíquia Central (milestone-2 relic rules).
## One control float in [-100, 100]: positive is Arbone pressure, negative
## is Rocket pressure. No scene tree, no state.

const RELIC_RADIUS := 8.0
const SPEEDS := [10.0, 15.0, 18.0, 20.0]


## XZ distance from the origin <= 8.0.
static func in_radius(pos: Vector3) -> bool:
	return Vector2(pos.x, pos.z).length() <= RELIC_RADIUS


## Both factions present freezes; an empty radius also freezes. Only one
## faction present moves the control toward that faction's sign at the
## speed for min(count, 4) bodies, clamped to [-100, 100].
static func integrate(control: float, aethor_count: int, drakhar_count: int, delta: float) -> float:
	if (aethor_count > 0 and drakhar_count > 0) or (aethor_count <= 0 and drakhar_count <= 0):
		return control
	if aethor_count > 0:
		var speed: float = SPEEDS[mini(aethor_count, 4) - 1]
		return clampf(control + speed * delta, -100.0, 100.0)
	var speed_drakhar: float = SPEEDS[mini(drakhar_count, 4) - 1]
	return clampf(control - speed_drakhar * delta, -100.0, 100.0)


## Possession exists only at the exact extreme: +100 is Arbone, -100 Rocket.
static func owns(control: float, faction: String) -> bool:
	if faction == "aethor":
		return control >= 100.0
	if faction == "drakhar":
		return control <= -100.0
	return false


## Capture is crossing into an extreme when the round's last owner is not
## already that faction: +5, once. Re-entering the same extreme with the
## same last owner awards 0. Partial values award 0 and keep the owner.
static func capture_award(control_before: float, control_after: float, last_owner: String) -> Dictionary:
	if control_after >= 100.0 and control_before < 100.0:
		if last_owner == "aethor":
			return {"award": 0, "last_owner": "aethor"}
		return {"award": 5, "last_owner": "aethor"}
	if control_after <= -100.0 and control_before > -100.0:
		if last_owner == "drakhar":
			return {"award": 0, "last_owner": "drakhar"}
		return {"award": 5, "last_owner": "drakhar"}
	return {"award": 0, "last_owner": last_owner}


## Hold pulse: while a faction holds the extreme and the radius is not
## contested, the accumulator grows by delta; every full 10.0 pays 1 point
## and the remainder stays. Contested pauses without zeroing. Not holding
## returns 0 points and a zeroed accumulator (the caller also zeroes its
## own copy when the faction loses the extreme).
static func hold_tick(accumulator: float, delta: float, holding: bool, contested: bool) -> Dictionary:
	if not holding:
		return {"points": 0, "accumulator": 0.0}
	if contested:
		return {"points": 0, "accumulator": accumulator}
	var next := accumulator + delta
	var points := int(next / 10.0)
	return {"points": points, "accumulator": next - points * 10.0}
