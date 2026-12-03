class_name MobData
extends RefCounted
## Training dummies for combat testing (milestone-3 mobs addendum; third
## owner override — PvE was out of the milestone-3 scope, the owner asked
## for test mobs). A dummy is a pawn with faction `mob`: the warrior look
## and stats, no steering, no skills; it only faces and Golpes players
## within reach. Not a nation. No scene tree, no state.

const FACTION := "mob"
const NAME := "Boneco"
const CLASS := "warrior"
const MOB_ID_BASE := 2000000000
## The same reach as the Golpe the dummies swing with.
const AGGRO_RANGE := SkillData.ATTACK_RANGE
## Three posts in the open field near the Rocket wall (the milestone-2 fight
## zone), outside the 8 m relic radius, clear of the plinth.
const POSTS := [
	Vector3(-15.0, 1.5, -40.0),
	Vector3(0.0, 1.5, -44.0),
	Vector3(15.0, 1.5, -40.0),
]


## Dummy ids stay far from the ENet peer range and never touch the roster.
static func mob_id(index: int) -> int:
	return MOB_ID_BASE + index
