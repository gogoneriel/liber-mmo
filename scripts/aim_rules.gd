class_name AimRules
extends RefCounted
## Pure static aim geometry for the milestone-3 crosshair addendum: the
## swept hit test a flying shot uses each flight step, the range window
## every marked-target skill accepts, the basic-arrow window that turns
## an archer's Golpe into a flying arrow, and the Auto chase window that
## stops a ranged Golpe before the bodies meet. No scene tree, no state.

## The pawn capsule and the projectile sphere of docs/design/milestone-3.md:
## a shot connects with a capsule (radius 0.4) when its sphere (radius 0.5)
## touches it, so the meeting distance on the XZ plane is the sum.
const PAWN_RADIUS := 0.4
const SHOT_RADIUS := 0.5
const HIT_RADIUS := PAWN_RADIUS + SHOT_RADIUS
## Melee Auto stops inside the 2.5 m arc so the bodies do not stack.
const CHASE_MELEE_STOP := 1.9
## Archer and mage Auto stop once the basic shot can fly, inside its 20 m
## reach, and do not walk the rest of the way in.
const CHASE_ARROW_STOP := 16.0


## The point of the segment [seg_from, seg_to] closest to `point`, clamped
## to the segment ends. A zero-length segment is its own start.
static func closest_point_on_segment(seg_from: Vector2, seg_to: Vector2, point: Vector2) -> Vector2:
	var span := seg_to - seg_from
	var span_sq := span.length_squared()
	if span_sq <= 0.000001:
		return seg_from
	var t := clampf((point - seg_from).dot(span) / span_sq, 0.0, 1.0)
	return seg_from + span * t


## True when the flight step [seg_from, seg_to] passes close enough to the
## pawn center to touch its capsule. The whole segment tests, so a 3 m
## arrow step cannot fly between two frames and skip the body it was
## aimed at.
static func segment_hits_pawn(seg_from: Vector2, seg_to: Vector2, pawn: Vector2) -> bool:
	return pawn.distance_to(closest_point_on_segment(seg_from, seg_to, pawn)) <= HIT_RADIUS


## A marked target at `dist` is inside a skill's range: at or under the
## range itself, never on top of the shooter.
static func in_skill_range(dist: float, skill_range: float) -> bool:
	return dist > 0.001 and dist <= skill_range


## The basic attack of a class against a marked enemy at `dist`: "bolt"
## for a mage at every distance up to the longest shot (point blank
## included), "arrow" for an archer between the Golpe reach and that
## same shot, "melee" otherwise (the frontal Golpe arc, which only
## connects inside its own reach).
static func basic_attack_mode(class_code: String, dist: float) -> String:
	var code := SkillData.normalize_class(class_code)
	if (code == "white_mage" or code == "black_mage") and dist <= SkillData.BASIC_ARROW_RANGE:
		return "bolt"
	if code == "archer" \
			and dist > SkillData.ATTACK_RANGE \
			and dist <= SkillData.BASIC_ARROW_RANGE:
		return "arrow"
	return "melee"


## Auto's walk window for a class: x is the outer edge, where a chase
## starts, and y is the stop. Archer and both mages share the 20 m shot
## and stop at 16 m. Every other class uses the melee arc and stops at
## 1.9 m. The pawn never walks itself into the pocket inside that stop.
static func chase_window(class_code: String) -> Vector2:
	var code := SkillData.normalize_class(class_code)
	if code == "archer" or code == "white_mage" or code == "black_mage":
		return Vector2(SkillData.BASIC_ARROW_RANGE, CHASE_ARROW_STOP)
	return Vector2(SkillData.ATTACK_RANGE, CHASE_MELEE_STOP)


## Ground marker height on the floor under `world_y`. The War field stays at
## `ground_y`. Tower floors and the unified MMORPG dungeon, hunt and war bands
## sit at distinct Y planes, and a pawn's origin is about 0.9 m above that
## surface. `tower` and `mmorpg` are the running mode, passed in so the rule
## needs no scene state.
static func floor_ground_y(world_y: float, tower: bool, mmorpg: bool, ground_y: float) -> float:
	if tower:
		var n := maxi(1, int(floor((world_y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
		return TowerData.floor_y(n) + ground_y
	if mmorpg or absf(world_y) >= 50.0:
		var dec := DungeonRules.decode_y(world_y)
		if bool(dec.get("ok", false)):
			return DungeonRules.band_y(str(dec["dungeon_id"]), bool(dec["pvp"]), int(dec["floor"])) + ground_y
		var zid := ZoneRules.zone_for_y(world_y)
		if zid == ZoneRules.ZONE_TOWER:
			var tn := maxi(1, int(floor((world_y + 1.0) / TowerData.FLOOR_Y_GAP)) + 1)
			return TowerData.floor_y(tn) + ground_y
		return ZoneRules.zone_y(zid) + ground_y
	return ground_y
