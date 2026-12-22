class_name TowerData
extends RefCounted
## Torre Infinita — one shared open climb. Party size still caps at 6 for
## invites and Perfect Party; the Tower server soft-caps around 40 climbers.
## A floor fields eight trash plus a boss. EXP, rising level cost, party
## scaling, and the 6-class Perfect Party bonus live here so war MobData
## stays untouched.


const MAX_PLAYERS := 6
const SERVER_CAP := 40
const PVE_PORT := 7778
const SHARED_PORT := PVE_PORT
const PVP_PORT := 7779
## PvP Tower rules (docs/design/tower-dungeon.md): mob and clear XP double,
## a player who dies to another player loses 1% of total XP and 50% of that
## loss goes to the killer. The Safe Zone is the ring around the Alquimista.
const PVP_XP_MULT := 2
const PVP_LOSS_RATE := 0.01
const PVP_KILLER_SHARE := 0.50
const SAFE_ZONE_RADIUS := 9.0
const ALQUIMISTA_ID_BASE := 1900000000
const ALQUIMISTA_FLOOR_ID_BASE := 1970000000
const PORTAL_SECONDS := 120.0
const MOB_RESPAWN_SECONDS := 120.0
const FLOOR_Y_GAP := 200.0
const TRASH_PER_FLOOR := 8
const KILL_EXP := 8
const CLEAR_EXP := 16
const PERFECT_PARTY_BONUS := 0.20
const PERFECT_PARTY_MULT := 1.20
## Solo starts tougher so grouping up is rewarded; each extra player adds
## sub-linear enemy HP so a full 6-player party has the best efficiency.
const SOLO_HP_MULT := 1.5
## Every floor above 1 adds this much of the floor 1 value to a mob's HP, MP
## and ATK and to the XP and gold it pays (docs/design/economy.md, section 2).
const FLOOR_STEP := 0.25
const PARTY_HP_STEP := 0.55
const SOLO_STRIKE_MULT := 1.5
const BOSS_HP_MULT := 2
const BOSS_STRIKE_MULT := 2
const BOSS_SKILL_MULT := 1.5
const BOSS_VISUAL := 1.5
const BOSS_VISUAL_MAX := 3.0
## Past floor 20, combat difficulty compounds per floor while XP stays linear
## so higher floors always pay more XP yet leveling keeps getting harder.
const ASCENSION_START_FLOOR := 20
const ASCENSION_COMBAT_STEP := 1.06
## Tower combat cadence & tactical AI tuning (leaves war MobData untouched).
const STRIKE_COOLDOWN := 2.6
const BOSS_STRIKE_COOLDOWN := 2.1
const BOSS_STRIKE_COOLDOWN_MIN := 1.25
const SKILL_INTERVAL := 5.2
const BOSS_SKILL_INTERVAL := 3.8
const BOSS_SKILL_INTERVAL_MIN := 2.1
const TOWER_CHASE_SPEED := 0.88
const KITE_MIN_DIST := 6.0
const RANGED_HOLD_DIST := 13.5
const ENEMY_NAME := "Enemy"
const BOSS_NAME := "Boss"
## East of the Relíquia Central, on the line that looks west at the camp.
## Far enough that sight plus wander cannot start a fight at the entrance.
const PLAYER_SPAWN := Vector3(11.0, 1.5, 0.0)
const ENTRANCE_OFFSETS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, -2.5),
	Vector3(0.0, 0.0, 2.5),
	Vector3(2.2, 0.0, -1.5),
	Vector3(2.2, 0.0, -4.0),
	Vector3(2.2, 0.0, 4.5),
]
const BOSS_POST := Vector3(-42.0, 1.5, 0.0)

## Tower creatures (docs/design/tower-dungeon.md). A body keeps its class
## code for every rule, HP, strike and AI; only the mesh and the name change.
const CREATURES := {
	"warrior": "crypt_brute",
	"assassin": "obsidian_stalker",
	"archer": "ether_fletcher",
	"black_mage": "ash_acolyte",
	"paladin": "seal_warden",
	"white_mage": "lumen_monk",
}
## The boss wears the elite of its role: a ranged class casts from the Eye.
const MELEE_BOSS := "floor_warden"
const RANGED_BOSS := "tower_eye"
const RANGED_CLASSES := ["archer", "white_mage", "black_mage"]
## Floors 1-5 host the -1500 Netheriel Lower Mines tier; Floors 6+ (including
## endless loop Floors 21-25) stay on the original class-echo roster.
const LOWER_MINES_MAX_FLOOR := 5
const LOWER_MINES_BOSS := "mine_warchief"
const LOWER_MINES_TRASH := ["mine_goblin", "mine_raider", "mine_ogre"]
## Visual size on top of the 2.2 m class body. Capsules never change.
const CREATURE_SCALE := {
	"crypt_brute": 1.15,
	"obsidian_stalker": 1.05,
	"ether_fletcher": 1.0,
	"ash_acolyte": 1.0,
	"seal_warden": 1.15,
	"lumen_monk": 1.0,
	"floor_warden": 1.0,
	"tower_eye": 1.0,
	"mine_goblin": 0.85,
	"mine_raider": 1.0,
	"mine_ogre": 1.2,
	"mine_warchief": 1.15,
	"ward_sentinel": 1.0,
	"ward_archer": 1.0,
	"ward_blade": 1.08,
	"ward_hound": 1.0,
	"ward_treant": 1.2,
	"forge_stitched": 1.05,
	"forge_artificer": 1.0,
	"forge_clay_golem": 1.15,
	"forge_colossus": 1.2,
	"breach_flayer": 1.05,
	"breach_hulk": 1.18,
	"breach_maw": 1.2,
	"vault_hammerer": 1.12,
	"vault_automaton": 1.1,
	"vault_maw_colossus": 1.2,
	"sanctum_shade": 1.0,
	"sanctum_fiend": 1.1,
	"sanctum_arcanist": 1.05,
	"sanctum_horror": 1.2,
}

## Index (floor - 1) % 6. The boss is the first class of the trio.
const TRIOS: Array = [
	["warrior", "archer", "black_mage"],
	["paladin", "assassin", "white_mage"],
	["warrior", "paladin", "assassin"],
	["archer", "white_mage", "black_mage"],
	["assassin", "black_mage", "paladin"],
	["white_mage", "warrior", "archer"],
]


static func trio(floor: int) -> Array:
	var index := (maxi(floor, 1) - 1) % TRIOS.size()
	return TRIOS[index]


static func boss_class(floor: int) -> String:
	return str(trio(floor)[0])


static func creature(class_code: String, boss: bool) -> String:
	if boss:
		return RANGED_BOSS if RANGED_CLASSES.has(class_code) else MELEE_BOSS
	return str(CREATURES.get(class_code, "crypt_brute"))


static func creature_mesh(code: String) -> String:
	return "tripo_" + code


## The level curve is global now (scripts/level_rules.gd).
static func xp_to_next(level: int) -> int:
	return LevelRules.xp_to_next(level)


static func party_hp_multiplier(party_size: int) -> float:
	var n := clampi(party_size, 1, MAX_PLAYERS)
	return SOLO_HP_MULT + PARTY_HP_STEP * float(n - 1)


## True only when a full 6-player party brings all six distinct classes.
static func is_perfect_party(class_codes: Array) -> bool:
	if class_codes.size() != MAX_PLAYERS:
		return false
	var seen := {}
	for raw in class_codes:
		var code := SkillData.normalize_class(str(raw))
		seen[code] = true
	return seen.size() == SkillData.CLASSES.size()


static func entrance_position(slot: int) -> Vector3:
	var idx := posmod(slot, ENTRANCE_OFFSETS.size())
	return PLAYER_SPAWN + ENTRANCE_OFFSETS[idx]


## Perfect Party on top of a stat that already carries the level growth.
static func scaled_stat(base: int, perfect_party: bool = false) -> int:
	var mult := PERFECT_PARTY_MULT if perfect_party else 1.0
	return maxi(1, int(round(float(base) * mult)))


static func port_for_mode(pvp: bool) -> int:
	return PVP_PORT if pvp else PVE_PORT


static func xp_multiplier(pvp: bool) -> int:
	return PVP_XP_MULT if pvp else 1


## Trash pays kill EXP (2x on the PvP Tower). The boss pays nothing here
## (clear EXP on portal open).
static func kill_exp(boss: bool, floor: int = 1, pvp: bool = false) -> int:
	if boss:
		return 0
	return maxi(1, int(round(float(KILL_EXP) * floor_factor(floor)))) * xp_multiplier(pvp)


## XP for clearing a floor (2x on the PvP Tower).
static func clear_exp(floor: int, pvp: bool = false) -> int:
	return maxi(1, int(round(float(CLEAR_EXP) * floor_factor(floor)))) * xp_multiplier(pvp)


## Total XP earned across every finished level plus the current bank.
static func total_xp(level: int, exp: int) -> int:
	var total := maxi(exp, 0)
	for lv in range(1, LevelRules.clamp_level(level)):
		total += LevelRules.xp_to_next(lv)
	return total


## Turn a total back into {level, exp}, flooring at level 1 with 0 XP.
static func from_total_xp(total: int) -> Dictionary:
	return LevelRules.grant(1, 0, maxi(total, 0))


## Mob or hazard death: same 1% total-XP loss as a PvP kill, but nobody
## banks the loss. The mob never receives XP.
static func mob_death_penalty(level: int, exp: int) -> Dictionary:
	var res := pvp_death_penalty(level, exp)
	res["killer_gain"] = 0
	return res


## PvP Tower death penalty: the victim loses 1% of total XP (this can cost a
## level) and the killer gets 50% of the XP actually lost.
static func pvp_death_penalty(level: int, exp: int) -> Dictionary:
	var cur_lvl := LevelRules.clamp_level(level)
	var cur_exp := maxi(exp, 0)
	var tot := total_xp(cur_lvl, cur_exp)
	if tot <= 0:
		return {"lost": 0, "killer_gain": 0, "level": cur_lvl, "exp": cur_exp, "deleveled": false}
	var lost := clampi(maxi(1, int(floor(float(tot) * PVP_LOSS_RATE + 0.5))), 1, tot)
	var killer_gain := maxi(1, int(floor(float(lost) * PVP_KILLER_SHARE + 0.5)))
	var after := from_total_xp(tot - lost)
	var next_lvl := int(after["level"])
	return {
		"lost": lost,
		"killer_gain": killer_gain,
		"level": next_lvl,
		"exp": int(after["exp"]),
		"deleveled": next_lvl < cur_lvl,
	}


## True when `pos` stands inside the Alquimista sanctuary ring (XZ plane, any floor).
static func is_in_safe_zone(pos: Vector3) -> bool:
	var dx := pos.x - TowerFloors.ALQUIMISTA_POS.x
	var dz := pos.z - TowerFloors.ALQUIMISTA_POS.z
	return (dx * dx + dz * dz) <= (SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS)


## Deterministic NPC id for the per-floor Alquimista. Floor 1 keeps the
## original 1900000001; floors 2+ get their own band so they never reuse a
## Castle NPC id (1900000001..1900000005) or a Shadow Clone id.
static func alquimista_id(floor_n: int) -> int:
	var f := maxi(floor_n, 1)
	if f == 1:
		return ALQUIMISTA_ID_BASE + 1
	return ALQUIMISTA_FLOOR_ID_BASE + f


static func is_alquimista_id(pawn_id: int) -> bool:
	if pawn_id == ALQUIMISTA_ID_BASE + 1:
		return true
	if DungeonRules.is_dungeon_alquimista_id(pawn_id):
		return true
	return pawn_id > ALQUIMISTA_FLOOR_ID_BASE and pawn_id < ALQUIMISTA_FLOOR_ID_BASE + 1000000


## World Y for floor N so multiple floors coexist in one process.
static func floor_y(floor_n: int) -> float:
	return float(maxi(floor_n, 1) - 1) * FLOOR_Y_GAP


## Recover the 1-based floor index from a pawn's world Y coordinate.
static func floor_from_y(y: float) -> int:
	return maxi(1, int(floor((y + FLOOR_Y_GAP * 0.25) / FLOOR_Y_GAP)) + 1)


static func floor_offset(floor_n: int) -> Vector3:
	return Vector3(0.0, floor_y(floor_n), 0.0)


## Mob ids stay far from ENet peers; floor bands avoid collisions across zones.
static func tower_mob_id(floor_n: int, index: int) -> int:
	return MobData.MOB_ID_BASE + maxi(floor_n, 1) * 100 + index


static func entrance_on_floor(slot: int, floor_n: int) -> Vector3:
	return entrance_position(slot) + floor_offset(floor_n)


## 1.0 on floor 1, then +0.25 per floor, linear and without a ceiling.
## XP keeps this linear pace so higher floors always pay more XP while
## LevelRules.xp_to_next (1.15^(L-1)) keeps every level harder to earn.
static func floor_factor(floor: int) -> float:
	return 1.0 + FLOOR_STEP * float(maxi(floor, 1) - 1)


## Extra combat difficulty compounding past floor 20 (1.0 on floors 1..20).
static func ascension_combat_mult(floor: int) -> float:
	var over := maxi(floor, 1) - ASCENSION_START_FLOOR
	if over <= 0:
		return 1.0
	return pow(ASCENSION_COMBAT_STEP, float(over))


## Combined enemy combat multiplier (HP, MP, strikes, skills).
static func combat_factor(floor: int) -> float:
	return floor_factor(floor) * ascension_combat_mult(floor)


## Bosses escalate further per floor and spike on every 5th-floor milestone.
## Floors 1..2 stay at 1.0 to preserve the entry baseline.
static func boss_power_mult(floor: int) -> float:
	var f := maxi(floor, 1)
	if f <= 2:
		return 1.0
	var milestone_bonus := 0.15 if (f % 5 == 0) else 0.0
	return 1.0 + 0.03 * float(f - 2) + milestone_bonus


## Progressive visual scale for Tower bosses (1.5x at floor 1 up to 3.0x),
## reusing existing Tripo creature meshes. Gameplay capsules never change.
static func boss_visual_scale(floor: int) -> float:
	var f := maxi(floor, 1)
	var milestone_bonus := 0.15 if (f % 5 == 0) else 0.0
	return minf(BOSS_VISUAL + 0.04 * float(f - 1) + milestone_bonus, BOSS_VISUAL_MAX)


## Full visual mesh multiplier for a Tower creature on `floor`.
static func mob_visual_scale(creature_code: String, floor: int, boss: bool) -> float:
	var base := float(CREATURE_SCALE.get(creature_code, 1.0))
	if boss:
		return base * boss_visual_scale(floor)
	var loop := int((maxi(floor, 1) - 1) / ASCENSION_START_FLOOR)
	return base * minf(1.0 + 0.08 * float(loop), 1.35)


## Boss strike and skill intervals tighten gradually on deeper floors.
static func boss_strike_cooldown(floor: int) -> float:
	var f := maxi(floor, 1)
	return maxf(BOSS_STRIKE_COOLDOWN_MIN, BOSS_STRIKE_COOLDOWN - 0.025 * float(f - 1))


static func boss_skill_interval(floor: int) -> float:
	var f := maxi(floor, 1)
	return maxf(BOSS_SKILL_INTERVAL_MIN, BOSS_SKILL_INTERVAL - 0.045 * float(f - 1))


## Total XP from clearing one full floor (8 trash + clear bonus).
static func floor_total_xp(floor: int, pvp: bool = false) -> int:
	return kill_exp(false, floor, pvp) * TRASH_PER_FLOOR + clear_exp(floor, pvp)


static func enemy_hp(class_code: String, floor: int, party_size: int = 1) -> int:
	var base := float(ClassData.max_hp(class_code)) * combat_factor(floor)
	return maxi(1, int(round(base * party_hp_multiplier(party_size))))


static func enemy_mp(class_code: String, floor: int) -> int:
	return maxi(1, int(round(float(ClassData.max_mp(class_code)) * combat_factor(floor))))


## Mob skill damage follows the floor's combat factor; bosses hit harder.
static func scale_mob_damage(amount: int, floor: int, boss: bool = false) -> int:
	if amount <= 0:
		return amount
	var mult := combat_factor(floor)
	if boss:
		mult *= BOSS_SKILL_MULT * boss_power_mult(floor)
	return maxi(1, int(round(float(amount) * mult)))


static func boss_hp(class_code: String, floor: int, party_size: int = 1) -> int:
	var base := float(enemy_hp(class_code, floor, party_size) * BOSS_HP_MULT)
	return maxi(1, int(round(base * boss_power_mult(floor))))


static func enemy_strike(floor: int) -> int:
	return maxi(1, int(ceil(float(MobData.STRIKE_DAMAGE) * combat_factor(floor) * SOLO_STRIKE_MULT)))


static func boss_strike(floor: int) -> int:
	var base := float(enemy_strike(floor) * BOSS_STRIKE_MULT)
	return maxi(1, int(round(base * boss_power_mult(floor))))


## Bank EXP and climb while the bank covers the current level's cost.
static func grant(level: int, exp: int, amount: int) -> Dictionary:
	return LevelRules.grant(level, exp, amount)
