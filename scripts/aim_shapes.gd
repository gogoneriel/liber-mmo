class_name AimShapes
extends RefCounted
## Pure static mapping from a SkillData skill dictionary to the ground shape
## the aim indicator draws (battle-feel addendum). The numbers all come from
## the skill itself; this module only decides the geometry kind. No scene
## tree, no state.
##
## Shape kinds:
##   "sector" — a frontal Golpe arc: {"radius", "arc_dot"}
##   "lane"   — a projectile's flight lane: {"range", "width", "blast_radius"?}
##   "ring"   — a range ring around the caster: {"radius", "ally"?}
##   "circle" — a self-area circle: {"radius"}

## How wide the flight lane is drawn. A shot connects within AimRules'
## 0.9 m meeting radius; the lane is generous so the eye sees the path.
const LANE_WIDTH := 1.8
## The self skills without a radius of their own (stances, buffs, mana)
## still show a small circle at the caster's feet.
const SELF_RADIUS := 1.2


## True when the skill drops a circle on a ground point: a leap, a pool,
## a projectile burst, or an instant enemy area. Self areas stay on the caster.
static func places_on_ground(skill: Dictionary) -> bool:
	if skill.is_empty() or not bool(skill.get("active", false)):
		return false
	if bool(skill.get("leap", false)) or bool(skill.get("ground", false)):
		return true
	var delivery := str(skill.get("delivery", "instant"))
	if delivery == "projectile" and skill.has("blast_radius"):
		return true
	return str(skill.get("target", "")) == "enemy" and skill.has("radius") and delivery != "projectile"


static func shape_for(skill: Dictionary) -> Dictionary:
	var shape := _geometry(skill)
	if shape.is_empty() or not places_on_ground(skill):
		return shape
	# The range ring or lane stays. `place` is the circle that sits on the
	# ground point the click will release.
	shape["place"] = float(skill.get("radius", skill.get("blast_radius", 0.0)))
	shape["place_range"] = maxf(0.0, float(skill.get("range", 0.0)))
	shape["place_stop"] = float(skill.get("dash_stop", 0.0)) if bool(skill.get("leap", false)) else 0.0
	return shape


static func _geometry(skill: Dictionary) -> Dictionary:
	if skill.is_empty() or not bool(skill.get("active", false)):
		return {}
	var key := str(skill.get("key", "golpe"))
	var delivery := str(skill.get("delivery", "instant"))
	var target_kind := str(skill.get("target", "self"))
	if delivery == "projectile":
		var lane := {
			"kind": "lane",
			"range": maxf(0.0, float(skill.get("range", 0.0))),
			"width": LANE_WIDTH,
		}
		if skill.has("blast_radius"):
			lane["blast_radius"] = float(skill["blast_radius"])
		return lane
	if key == "golpe":
		return {
			"kind": "sector",
			"radius": float(skill.get("range", 0.0)),
			"arc_dot": float(skill.get("arc_dot", 0.5)),
		}
	if target_kind == "enemy" or target_kind == "dash":
		return {"kind": "ring", "radius": maxf(0.0, float(skill.get("range", 0.0)))}
	if target_kind == "ally":
		return {"kind": "ring", "radius": maxf(0.0, float(skill.get("range", 0.0))), "ally": true}
	# Self skills: Provoke and every radius-carrying self skill is a circle
	# of that radius; the rest get the small feet circle.
	if skill.has("radius"):
		return {"kind": "circle", "radius": maxf(0.0, float(skill["radius"]))}
	return {"kind": "circle", "radius": SELF_RADIUS}


## The half-angle of a sector, from the arc's facing dot.
static func sector_half_angle(arc_dot: float) -> float:
	return acos(clampf(arc_dot, -1.0, 1.0))
