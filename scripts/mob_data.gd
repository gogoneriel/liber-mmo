class_name MobData
extends RefCounted
## Training mobs for combat testing (milestone-3 mobs + battle-feel addendum).
## A mob is a pawn with faction `mob`, the warrior look and stats, posted in
## a neutral camp on the west side of the field so none of the three nation
## spawns sit inside its sight. It wanders near its post, chases players it
## sees or gets hit by, telegraphs a Golpe before swinging, and walks home
## past its leash. Not a nation. No scene tree, no state.

const FACTION := "mob"
const NAME := "Boneco"
const CLASS := "warrior"
const MOB_ID_BASE := 2000000000
## Melee strike reach (matches Golpe).
const AGGRO_RANGE := SkillData.ATTACK_RANGE
## Vision radius that starts a chase from wander.
const SIGHT_RANGE := 10.0
## Max distance from the post before the mob drops aggro and walks home.
const LEASH_RANGE := 20.0
## Wander circle radius around each mob's own post.
const WANDER_RADIUS := 4.0
## Movement speed multipliers (relative to player base SPEED).
const WANDER_SPEED := 0.35
const CHASE_SPEED := 0.9
const RETURN_SPEED := 0.85
## Locked-facing telegraph window before a mob's Golpe resolves.
const WINDUP_TIME := 0.6
## Training strike. The player's Golpe stays 25 damage and 0.8 s. A Boneco
## hits for 2 and waits 8 s, so a class can stand in the camp and read a
## skill without the bar emptying. One point still breaks Vanish, ticks a
## shield, and drops the mob scenario's HP below 80.
const STRIKE_DAMAGE := 2
const STRIKE_COOLDOWN := 8.0
## Three posts in a neutral camp on the west side of the arena: staggered so
## their lines do not stack under a south approach, clear of the central
## relic radius (even at full leash), clear of the plinth crossing, and
## > 40 m from every nation spawn.
const POSTS := [
	Vector3(-36.0, 1.5, -12.0),
	Vector3(-29.0, 1.5, 0.0),
	Vector3(-38.0, 1.5, 12.0),
]


## Mob ids stay far from the ENet peer range and never touch the roster.
static func mob_id(index: int) -> int:
	return MOB_ID_BASE + index
