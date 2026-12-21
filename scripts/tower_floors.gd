class_name TowerFloors
extends RefCounted
## Twenty hand-crafted Infinity Tower floor blueprints across four atmospheric
## tiers (Crypt Galleries, Obsidian Vaults, Gilded Sanctum, Astral Abyss).
## Every floor arranges the seven tower environment GLBs into a distinct arena
## with real interior cover colliders, lighting/fog palette, elemental affinity,
## and custom mob formations drawn from all eight tower creatures. Floors 21+
## loop through the 20 layouts with rising tier scaling. No scene tree, no state.


const FLOOR_COUNT := 20
const STAIRS_POS := Vector3(-46.0, 0.0, 0.0)
const STAIRS_REACH := 4.2
const ALQUIMISTA_POS := Vector3(13.5, 1.5, 2.5)

const STONE_HALL_PIECES := [
	"tower_env_floor",
	"tower_env_wall",
	"tower_env_pillar",
	"tower_env_stairs",
	"tower_env_altar",
	"tower_env_brazier",
	"tower_env_statue",
]

const LOWER_MINES_PIECES := [
	"lower_mines/mine_wall",
	"lower_mines/mine_timber_support",
	"lower_mines/mine_stairs",
	"lower_mines/mine_ore_cart",
	"lower_mines/mine_rail",
	"lower_mines/mine_lantern_post",
	"lower_mines/mine_camp_rack",
	"lower_mines/mine_rubble",
]

const VALID_PIECES := [
	"tower_env_floor",
	"tower_env_wall",
	"tower_env_pillar",
	"tower_env_stairs",
	"tower_env_altar",
	"tower_env_brazier",
	"tower_env_statue",
	"lower_mines/mine_wall",
	"lower_mines/mine_timber_support",
	"lower_mines/mine_stairs",
	"lower_mines/mine_ore_cart",
	"lower_mines/mine_rail",
	"lower_mines/mine_lantern_post",
	"lower_mines/mine_camp_rack",
	"lower_mines/mine_rubble",
]

## Warm subterranean torchlit palette for Floors 1-5 (Lower Mines).
const LOWER_MINES_THEME := {
	"tier_key": "tower_tier_lower_mines",
	"ambient": Color(0.38, 0.30, 0.24),
	"ambient_energy": 0.62,
	"fog": Color(0.08, 0.06, 0.05),
	"fog_density": 0.0145,
	"moon_color": Color(0.96, 0.74, 0.48),
	"moon_energy": 0.46,
	"brazier_color": Color(1.0, 0.64, 0.24),
	"altar_color": Color(0.42, 0.90, 0.80),
	"sky_energy": 0.35,
}

const TIER_THEMES := {
	1: {
		"tier_key": "tower_tier_1",
		"ambient": Color(0.32, 0.40, 0.54),
		"ambient_energy": 0.58,
		"fog": Color(0.05, 0.08, 0.12),
		"fog_density": 0.013,
		"moon_color": Color(0.62, 0.74, 0.96),
		"moon_energy": 0.50,
		"brazier_color": Color(1.0, 0.68, 0.30),
		"altar_color": Color(0.35, 0.92, 0.85),
		"sky_energy": 0.85,
	},
	2: {
		"tier_key": "tower_tier_2",
		"ambient": Color(0.46, 0.28, 0.24),
		"ambient_energy": 0.56,
		"fog": Color(0.11, 0.05, 0.05),
		"fog_density": 0.014,
		"moon_color": Color(0.96, 0.56, 0.34),
		"moon_energy": 0.52,
		"brazier_color": Color(1.0, 0.44, 0.18),
		"altar_color": Color(1.0, 0.50, 0.22),
		"sky_energy": 0.70,
	},
	3: {
		"tier_key": "tower_tier_3",
		"ambient": Color(0.48, 0.44, 0.32),
		"ambient_energy": 0.62,
		"fog": Color(0.08, 0.08, 0.06),
		"fog_density": 0.011,
		"moon_color": Color(1.0, 0.92, 0.68),
		"moon_energy": 0.58,
		"brazier_color": Color(1.0, 0.84, 0.40),
		"altar_color": Color(0.46, 0.88, 1.0),
		"sky_energy": 0.94,
	},
	4: {
		"tier_key": "tower_tier_4",
		"ambient": Color(0.34, 0.24, 0.52),
		"ambient_energy": 0.58,
		"fog": Color(0.06, 0.03, 0.11),
		"fog_density": 0.015,
		"moon_color": Color(0.74, 0.58, 1.0),
		"moon_energy": 0.55,
		"brazier_color": Color(0.42, 0.98, 0.82),
		"altar_color": Color(0.86, 0.42, 1.0),
		"sky_energy": 0.78,
	},
}


static func blueprint_index(floor_n: int) -> int:
	return posmod(maxi(floor_n, 1) - 1, FLOOR_COUNT)


static func loop_count(floor_n: int) -> int:
	return int((maxi(floor_n, 1) - 1) / FLOOR_COUNT)


static func tier_for(floor_n: int) -> int:
	var idx := blueprint_index(floor_n)
	return clampi(int(idx / 5) + 1, 1, 4)


static func is_milestone(floor_n: int) -> bool:
	return (blueprint_index(floor_n) + 1) % 5 == 0


## Full floor specification for rendering, collision, spawning, and HUD.
static func spec(floor_n: int) -> Dictionary:
	var clamped := maxi(floor_n, 1)
	var idx := blueprint_index(clamped)
	var number := idx + 1
	var tier := tier_for(clamped)
	var base_theme: Dictionary = (TIER_THEMES[tier] as Dictionary).duplicate(true)
	var shift := float(idx % 5) * 0.035
	base_theme["ambient"] = (base_theme["ambient"] as Color).lerp(Color(0.55, 0.52, 0.62), shift * 0.6)
	base_theme["fog_density"] = float(base_theme["fog_density"]) + (float((idx % 5) - 2) * 0.0008)

	var pieces: Array = []
	var obstacles: Array = []
	var braziers: Array[Vector3] = []
	var altar_lights: Array[Vector3] = []
	var enemies: Array = []
	var weakness := ""
	var modifier := ""

	# Shared structural anchors: exit stairs in the west arch and entrance slab.
	_add_piece(pieces, "tower_env_stairs", Vector3(-49.5, 0.0, 0.0), 90.0, 10.0, "width")
	_add_piece(pieces, "tower_env_floor", Vector3(13.0, 0.008, 0.0), 0.0, 9.5, "slab")
	_add_brazier(pieces, braziers, Vector3(10.0, 0.0, -6.5))
	_add_brazier(pieces, braziers, Vector3(10.0, 0.0, 6.5))
	_add_brazier(pieces, braziers, Vector3(-42.5, 0.0, -6.8))
	_add_brazier(pieces, braziers, Vector3(-42.5, 0.0, 6.8))

	match number:
		1:
			# Floor 1: Crypt Threshold — classic open nave with flanking pillars.
			_add_piece(pieces, "tower_env_floor", Vector3(-34.0, 0.0, 0.0), 0.0, 24.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-4.0, 0.004, 0.0), 22.5, 16.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-4.0, 0.0, 0.0), 90.0)
			for x in [-34.0, -20.0, -8.0]:
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, -17.0), 0.0)
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, 17.0), 180.0)
			_add_statue(pieces, obstacles, Vector3(-42.0, 0.0, -24.0), 45.0, 3.8)
			_add_statue(pieces, obstacles, Vector3(-42.0, 0.0, 24.0), 135.0, 3.8)
			_add_brazier(pieces, braziers, Vector3(-22.0, 0.0, -13.0))
			_add_brazier(pieces, braziers, Vector3(-22.0, 0.0, 13.0))
			enemies = [
				_mob("warrior", false, Vector3(-26.0, 1.5, -10.0)),
				_mob("archer", false, Vector3(-32.0, 1.5, 0.0)),
				_mob("black_mage", false, Vector3(-26.0, 1.5, 10.0)),
				_mob("warrior", true, Vector3(-40.0, 1.5, 0.0)),
			]
		2:
			# Floor 2: Whispering Cloister — staggered stone pillars for kiting cover.
			_add_piece(pieces, "tower_env_floor", Vector3(-24.0, 0.0, 0.0), 45.0, 26.0, "slab")
			for pos in [Vector3(-12.0, 0.0, -8.0), Vector3(-12.0, 0.0, 8.0), Vector3(-26.0, 0.0, -14.0), Vector3(-26.0, 0.0, 14.0), Vector3(-26.0, 0.0, 0.0)]:
				_add_pillar(pieces, obstacles, pos, 0.0)
			_add_statue(pieces, obstacles, Vector3(-36.0, 0.0, -18.0), 30.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-36.0, 0.0, 18.0), 150.0, 4.0)
			_add_brazier(pieces, braziers, Vector3(-18.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, 10.0))
			enemies = [
				_mob("paladin", false, Vector3(-20.0, 1.5, -9.0)),
				_mob("assassin", false, Vector3(-18.0, 1.5, 9.0)),
				_mob("white_mage", false, Vector3(-33.0, 1.5, 0.0)),
				_mob("paladin", true, Vector3(-40.0, 1.5, 0.0)),
			]
		3:
			# Floor 3: Fallen Vanguard — collapsed statues form twin barricades.
			modifier = "ambush"
			_add_piece(pieces, "tower_env_floor", Vector3(-18.0, 0.0, -10.0), 0.0, 16.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-18.0, 0.004, 10.0), 0.0, 16.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-36.0, 0.008, 0.0), 22.5, 18.0, "slab")
			_add_statue(pieces, obstacles, Vector3(-14.0, 0.0, -6.0), 70.0, 3.8)
			_add_statue(pieces, obstacles, Vector3(-14.0, 0.0, 6.0), 110.0, 3.8)
			_add_statue(pieces, obstacles, Vector3(-28.0, 0.0, -16.0), 25.0, 4.2)
			_add_statue(pieces, obstacles, Vector3(-28.0, 0.0, 16.0), 155.0, 4.2)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, 0.0), 45.0)
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, -12.0))
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, 12.0))
			enemies = [
				_mob("assassin", false, Vector3(-18.0, 1.5, -14.0)),
				_mob("assassin", false, Vector3(-18.0, 1.5, 14.0)),
				_mob("warrior", false, Vector3(-29.0, 1.5, 0.0)),
				_mob("assassin", true, Vector3(-40.0, 1.5, 0.0)),
			]
		4:
			# Floor 4: Archer's Gallery — ruined interior wall arches create firing lanes.
			_add_piece(pieces, "tower_env_floor", Vector3(-30.0, 0.0, 0.0), 0.0, 28.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-15.0, 0.0, -12.0), 90.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-15.0, 0.0, 12.0), 90.0, 8.5)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, 0.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-34.0, 0.0, -14.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-34.0, 0.0, 14.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-12.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-30.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-30.0, 0.0, 10.0))
			enemies = [
				_mob("archer", false, Vector3(-24.0, 1.5, -14.0)),
				_mob("archer", false, Vector3(-24.0, 1.5, 14.0)),
				_mob("white_mage", false, Vector3(-33.0, 1.5, -6.0)),
				_mob("black_mage", true, Vector3(-40.0, 1.5, 0.0)),
			]
		5:
			# Floor 5 (Milestone I): Crypt Sovereign's Shrine — octagonal boss dais.
			modifier = "bastion"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 22.5, 30.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, -14.0), 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, 14.0), 180.0)
			for angle_i in 6:
				var ang := TAU * float(angle_i) / 6.0 + 0.35
				var px := -26.0 + cos(ang) * 16.0
				var pz := sin(ang) * 16.0
				if px < -8.0 and absf(pz) > 4.5:
					_add_pillar(pieces, obstacles, Vector3(px, 0.0, pz), rad_to_deg(ang))
			_add_statue(pieces, obstacles, Vector3(-10.0, 0.0, -16.0), -45.0, 4.2)
			_add_statue(pieces, obstacles, Vector3(-10.0, 0.0, 16.0), -135.0, 4.2)
			_add_brazier(pieces, braziers, Vector3(-18.0, 0.0, -8.0))
			_add_brazier(pieces, braziers, Vector3(-18.0, 0.0, 8.0))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, -8.0))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, 8.0))
			enemies = [
				_mob("seal_warden_echo", false, Vector3(-22.0, 1.5, -9.0)),
				_mob("lumen_monk_echo", false, Vector3(-22.0, 1.5, 9.0)),
				_mob("warrior", false, Vector3(-32.0, 1.5, -10.0)),
				_mob("warrior", true, Vector3(-38.0, 1.5, 0.0)),
			]
		6:
			# Floor 6 (Tier II - Obsidian Vaults): Ember Crossing — weak to Ice.
			weakness = "ice"
			_add_piece(pieces, "tower_env_floor", Vector3(-22.0, 0.0, 0.0), 0.0, 26.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-22.0, 0.0, 0.0), 0.0, 9.0)
			_add_pillar(pieces, obstacles, Vector3(-12.0, 0.0, -12.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-12.0, 0.0, 12.0), 180.0)
			_add_pillar(pieces, obstacles, Vector3(-34.0, 0.0, -12.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-34.0, 0.0, 12.0), 180.0)
			_add_statue(pieces, obstacles, Vector3(-36.0, 0.0, -24.0), 60.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-36.0, 0.0, 24.0), 120.0, 4.0)
			_add_brazier(pieces, braziers, Vector3(-22.0, 0.0, -8.0))
			_add_brazier(pieces, braziers, Vector3(-22.0, 0.0, 8.0))
			enemies = [
				_mob("black_mage", false, Vector3(-18.0, 1.5, -12.0)),
				_mob("warrior", false, Vector3(-20.0, 1.5, 11.0)),
				_mob("assassin", false, Vector3(-30.0, 1.5, -10.0)),
				_mob("archer", false, Vector3(-30.0, 1.5, 10.0)),
				_mob("black_mage", true, Vector3(-40.0, 1.5, 0.0)),
			]
		7:
			# Floor 7: Obsidian Chokepoint — narrow central bridge flanked by ruined walls.
			weakness = "lightning"
			_add_piece(pieces, "tower_env_floor", Vector3(-16.0, 0.0, 0.0), 0.0, 18.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-34.0, 0.004, 0.0), 0.0, 20.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-24.0, 0.0, -11.0), 90.0, 9.0)
			_add_interior_wall(pieces, obstacles, Vector3(-24.0, 0.0, 11.0), 90.0, 9.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-16.0, 0.0, -14.0), 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-16.0, 0.0, 14.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-24.0, 0.0, -5.0))
			_add_brazier(pieces, braziers, Vector3(-24.0, 0.0, 5.0))
			enemies = [
				_mob("paladin", false, Vector3(-19.0, 1.5, -4.0)),
				_mob("paladin", false, Vector3(-19.0, 1.5, 4.0)),
				_mob("archer", false, Vector3(-32.0, 1.5, -10.0)),
				_mob("black_mage", false, Vector3(-32.0, 1.5, 10.0)),
				_mob("paladin", true, Vector3(-40.0, 1.5, 0.0)),
			]
		8:
			# Floor 8: Ash Catacomb — four-altar ritual diamond.
			weakness = "fire"
			modifier = "arcane_surge"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 45.0, 28.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-15.0, 0.0, 0.0), 90.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, -12.0), 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, 12.0), 180.0)
			_add_pillar(pieces, obstacles, Vector3(-35.0, 0.0, -9.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-35.0, 0.0, 9.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-19.0, 0.0, -9.0))
			_add_brazier(pieces, braziers, Vector3(-19.0, 0.0, 9.0))
			_add_brazier(pieces, braziers, Vector3(-33.0, 0.0, 0.0))
			enemies = [
				_mob("black_mage", false, Vector3(-21.0, 1.5, -13.0)),
				_mob("black_mage", false, Vector3(-21.0, 1.5, 13.0)),
				_mob("assassin", false, Vector3(-26.0, 1.5, 0.0)),
				_mob("white_mage", false, Vector3(-34.0, 1.5, 0.0)),
				_mob("archer", true, Vector3(-41.0, 1.5, 0.0)),
			]
		9:
			# Floor 9: Stalker's Labyrinth — asymmetric pillars & fallen knights.
			weakness = "ether"
			modifier = "ambush"
			_add_piece(pieces, "tower_env_floor", Vector3(-20.0, 0.0, -8.0), 15.0, 18.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-32.0, 0.004, 8.0), 30.0, 18.0, "slab")
			for pos in [Vector3(-12.0, 0.0, -5.0), Vector3(-18.0, 0.0, 9.0), Vector3(-25.0, 0.0, -10.0), Vector3(-31.0, 0.0, 5.0), Vector3(-36.0, 0.0, -14.0)]:
				_add_pillar(pieces, obstacles, pos, 25.0)
			_add_statue(pieces, obstacles, Vector3(-15.0, 0.0, -18.0), 40.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-28.0, 0.0, 17.0), 140.0, 4.0)
			_add_brazier(pieces, braziers, Vector3(-16.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-30.0, 0.0, -5.0))
			enemies = [
				_mob("assassin", false, Vector3(-18.0, 1.5, -12.0)),
				_mob("assassin", false, Vector3(-22.0, 1.5, 13.0)),
				_mob("warrior", false, Vector3(-28.0, 1.5, -4.0)),
				_mob("archer", false, Vector3(-34.0, 1.5, 10.0)),
				_mob("assassin", true, Vector3(-40.0, 1.5, 0.0)),
			]
		10:
			# Floor 10 (Milestone II): Obsidian Council — Twin Bosses (Melee + Ranged)!
			weakness = "ice"
			modifier = "twin_wardens"
			_add_piece(pieces, "tower_env_floor", Vector3(-28.0, 0.0, 0.0), 0.0, 32.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-14.0, 0.0, -15.0), 45.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-14.0, 0.0, 15.0), -45.0, 8.5)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-28.0, 0.0, 0.0), 90.0)
			_add_statue(pieces, obstacles, Vector3(-38.0, 0.0, -20.0), 50.0, 4.3)
			_add_statue(pieces, obstacles, Vector3(-38.0, 0.0, 20.0), 130.0, 4.3)
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, 10.0))
			_add_brazier(pieces, braziers, Vector3(-35.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-35.0, 0.0, 10.0))
			enemies = [
				_mob("warrior", false, Vector3(-21.0, 1.5, -10.0)),
				_mob("assassin", false, Vector3(-21.0, 1.5, 10.0)),
				_mob("black_mage", false, Vector3(-32.0, 1.5, 0.0)),
				_mob("warrior", true, Vector3(-39.0, 1.5, -7.5)),
				_mob("black_mage", true, Vector3(-39.0, 1.5, 7.5)),
			]
		11:
			# Floor 11 (Tier III - Gilded Sanctum): Hall of Lumen — grand colonnade.
			weakness = "fire"
			_add_piece(pieces, "tower_env_floor", Vector3(-24.0, 0.0, 0.0), 22.5, 28.0, "slab")
			for x in [-10.0, -20.0, -30.0, -40.0]:
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, -11.0), 0.0)
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, 11.0), 180.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-25.0, 0.0, 0.0), 90.0)
			_add_brazier(pieces, braziers, Vector3(-15.0, 0.0, -7.0))
			_add_brazier(pieces, braziers, Vector3(-15.0, 0.0, 7.0))
			_add_brazier(pieces, braziers, Vector3(-35.0, 0.0, -7.0))
			_add_brazier(pieces, braziers, Vector3(-35.0, 0.0, 7.0))
			enemies = [
				_mob("paladin", false, Vector3(-18.0, 1.5, -6.0)),
				_mob("paladin", false, Vector3(-18.0, 1.5, 6.0)),
				_mob("white_mage", false, Vector3(-30.0, 1.5, -7.0)),
				_mob("white_mage", false, Vector3(-30.0, 1.5, 7.0)),
				_mob("white_mage", true, Vector3(-40.0, 1.5, 0.0)),
			]
		12:
			# Floor 12: Sunlit Bastion — twin shield walls with flanking archers.
			weakness = "lightning"
			modifier = "bastion"
			_add_piece(pieces, "tower_env_floor", Vector3(-28.0, 0.0, 0.0), 0.0, 28.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-18.0, 0.0, -7.0), 90.0, 7.5)
			_add_interior_wall(pieces, obstacles, Vector3(-18.0, 0.0, 7.0), 90.0, 7.5)
			_add_statue(pieces, obstacles, Vector3(-30.0, 0.0, -16.0), 0.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-30.0, 0.0, 16.0), 180.0, 4.0)
			_add_pillar(pieces, obstacles, Vector3(-34.0, 0.0, 0.0), 0.0)
			_add_brazier(pieces, braziers, Vector3(-13.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-28.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-28.0, 0.0, 10.0))
			enemies = [
				_mob("paladin", false, Vector3(-22.0, 1.5, 0.0)),
				_mob("warrior", false, Vector3(-23.0, 1.5, -13.0)),
				_mob("warrior", false, Vector3(-23.0, 1.5, 13.0)),
				_mob("archer", false, Vector3(-34.0, 1.5, -12.0)),
				_mob("archer", false, Vector3(-34.0, 1.5, 12.0)),
				_mob("paladin", true, Vector3(-41.0, 1.5, 0.0)),
			]
		13:
			# Floor 13: Sanctuary of Mirrors — triangular altar formation.
			weakness = "ether"
			modifier = "sanctum_trial"
			_add_piece(pieces, "tower_env_floor", Vector3(-24.0, 0.0, 0.0), 30.0, 30.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-14.0, 0.0, -9.0), 45.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-14.0, 0.0, 9.0), 135.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-33.0, 0.0, 0.0), 90.0)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, -16.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, 16.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-24.0, 0.0, -7.0))
			_add_brazier(pieces, braziers, Vector3(-24.0, 0.0, 7.0))
			enemies = [
				_mob("white_mage", false, Vector3(-18.0, 1.5, -11.0)),
				_mob("black_mage", false, Vector3(-18.0, 1.5, 11.0)),
				_mob("assassin", false, Vector3(-26.0, 1.5, -6.0)),
				_mob("assassin", false, Vector3(-26.0, 1.5, 6.0)),
				_mob("archer", true, Vector3(-40.0, 1.5, 0.0)),
			]
		14:
			# Floor 14: Broken Nave — ruined diagonal walls split north and south flanks.
			weakness = "ice"
			_add_piece(pieces, "tower_env_floor", Vector3(-18.0, 0.0, 0.0), 0.0, 20.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-34.0, 0.004, 0.0), 22.5, 22.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-16.0, 0.0, -8.0), 35.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-28.0, 0.0, 8.0), -35.0, 8.5)
			_add_statue(pieces, obstacles, Vector3(-22.0, 0.0, 16.0), 160.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-32.0, 0.0, -16.0), 20.0, 4.0)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, 0.0), 0.0)
			_add_brazier(pieces, braziers, Vector3(-14.0, 0.0, 10.0))
			_add_brazier(pieces, braziers, Vector3(-30.0, 0.0, -10.0))
			enemies = [
				_mob("warrior", false, Vector3(-19.0, 1.5, 10.0)),
				_mob("assassin", false, Vector3(-21.0, 1.5, -14.0)),
				_mob("archer", false, Vector3(-32.0, 1.5, 14.0)),
				_mob("black_mage", false, Vector3(-34.0, 1.5, -10.0)),
				_mob("white_mage", false, Vector3(-35.0, 1.5, 0.0)),
				_mob("warrior", true, Vector3(-41.0, 1.5, 0.0)),
			]
		15:
			# Floor 15 (Milestone III): Sanctum Wardens — Cathedral Square + Twin Bosses.
			weakness = "fire"
			modifier = "twin_wardens"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 0.0, 34.0, "slab")
			for pos in [Vector3(-14.0, 0.0, -12.0), Vector3(-14.0, 0.0, 12.0), Vector3(-26.0, 0.0, -16.0), Vector3(-26.0, 0.0, 16.0), Vector3(-38.0, 0.0, -12.0), Vector3(-38.0, 0.0, 12.0)]:
				_add_pillar(pieces, obstacles, pos, 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-24.0, 0.0, 0.0), 90.0)
			_add_statue(pieces, obstacles, Vector3(-10.0, 0.0, -22.0), -30.0, 4.2)
			_add_statue(pieces, obstacles, Vector3(-10.0, 0.0, 22.0), -150.0, 4.2)
			_add_brazier(pieces, braziers, Vector3(-18.0, 0.0, -6.0))
			_add_brazier(pieces, braziers, Vector3(-18.0, 0.0, 6.0))
			_add_brazier(pieces, braziers, Vector3(-32.0, 0.0, -6.0))
			_add_brazier(pieces, braziers, Vector3(-32.0, 0.0, 6.0))
			enemies = [
				_mob("paladin", false, Vector3(-20.0, 1.5, -9.0)),
				_mob("warrior", false, Vector3(-20.0, 1.5, 9.0)),
				_mob("white_mage", false, Vector3(-31.0, 1.5, -11.0)),
				_mob("archer", false, Vector3(-31.0, 1.5, 11.0)),
				_mob("paladin", true, Vector3(-39.0, 1.5, -6.5)),
				_mob("white_mage", true, Vector3(-39.0, 1.5, 6.5)),
			]
		16:
			# Floor 16 (Tier IV - Astral Abyss): Rift Pillars — arcane ambush ring.
			weakness = "lightning"
			modifier = "arcane_surge"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 22.5, 30.0, "slab")
			for i in 8:
				var a := TAU * float(i) / 8.0 + 0.2
				var pos := Vector3(-26.0 + cos(a) * 14.0, 0.0, sin(a) * 14.0)
				if pos.x < -8.0 and (pos.x > -39.0 or absf(pos.z) > 5.0):
					_add_pillar(pieces, obstacles, pos, rad_to_deg(a))
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, 0.0), 45.0)
			_add_brazier(pieces, braziers, Vector3(-16.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-16.0, 0.0, 10.0))
			_add_brazier(pieces, braziers, Vector3(-36.0, 0.0, -10.0))
			_add_brazier(pieces, braziers, Vector3(-36.0, 0.0, 10.0))
			enemies = [
				_mob("black_mage", false, Vector3(-20.0, 1.5, -10.0)),
				_mob("black_mage", false, Vector3(-20.0, 1.5, 10.0)),
				_mob("assassin", false, Vector3(-26.0, 1.5, -18.0)),
				_mob("assassin", false, Vector3(-26.0, 1.5, 18.0)),
				_mob("warrior", false, Vector3(-33.0, 1.5, 0.0)),
				_mob("black_mage", true, Vector3(-41.0, 1.5, 0.0)),
			]
		17:
			# Floor 17: Abyssal Gauntlet — staggered ruin walls and sniper pockets.
			weakness = "fire"
			_add_piece(pieces, "tower_env_floor", Vector3(-16.0, 0.0, 0.0), 0.0, 16.0, "slab")
			_add_piece(pieces, "tower_env_floor", Vector3(-34.0, 0.004, 0.0), 0.0, 24.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-14.0, 0.0, 0.0), 90.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-26.0, 0.0, -12.0), 90.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-26.0, 0.0, 12.0), 90.0, 8.5)
			_add_statue(pieces, obstacles, Vector3(-35.0, 0.0, -18.0), 40.0, 4.2)
			_add_statue(pieces, obstacles, Vector3(-35.0, 0.0, 18.0), 140.0, 4.2)
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, -9.0))
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, 9.0))
			enemies = [
				_mob("assassin", false, Vector3(-19.0, 1.5, -8.0)),
				_mob("assassin", false, Vector3(-19.0, 1.5, 8.0)),
				_mob("archer", false, Vector3(-31.0, 1.5, -14.0)),
				_mob("archer", false, Vector3(-31.0, 1.5, 14.0)),
				_mob("paladin", false, Vector3(-30.0, 1.5, 0.0)),
				_mob("archer", true, Vector3(-41.0, 1.5, 0.0)),
			]
		18:
			# Floor 18: Void Reliquary — triple altar corridor with heavy frontline.
			weakness = "ether"
			modifier = "bastion"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 45.0, 32.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-14.0, 0.0, 0.0), 90.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, -10.0), 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-26.0, 0.0, 10.0), 180.0)
			_add_pillar(pieces, obstacles, Vector3(-18.0, 0.0, -16.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-18.0, 0.0, 16.0), 180.0)
			_add_pillar(pieces, obstacles, Vector3(-35.0, 0.0, -14.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-35.0, 0.0, 14.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-20.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-33.0, 0.0, -7.0))
			_add_brazier(pieces, braziers, Vector3(-33.0, 0.0, 7.0))
			enemies = [
				_mob("paladin", false, Vector3(-20.0, 1.5, -7.0)),
				_mob("warrior", false, Vector3(-20.0, 1.5, 7.0)),
				_mob("white_mage", false, Vector3(-31.0, 1.5, -10.0)),
				_mob("black_mage", false, Vector3(-31.0, 1.5, 10.0)),
				_mob("assassin", false, Vector3(-32.0, 1.5, 0.0)),
				_mob("assassin", true, Vector3(-41.0, 1.5, 0.0)),
			]
		19:
			# Floor 19: Antechamber of the Spire — full six-class gauntlet.
			weakness = "ice"
			modifier = "sanctum_trial"
			_add_piece(pieces, "tower_env_floor", Vector3(-24.0, 0.0, 0.0), 0.0, 32.0, "slab")
			_add_interior_wall(pieces, obstacles, Vector3(-18.0, 0.0, -13.0), 60.0, 8.5)
			_add_interior_wall(pieces, obstacles, Vector3(-18.0, 0.0, 13.0), -60.0, 8.5)
			_add_statue(pieces, obstacles, Vector3(-28.0, 0.0, -18.0), 30.0, 4.2)
			_add_statue(pieces, obstacles, Vector3(-28.0, 0.0, 18.0), 150.0, 4.2)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, -6.0), 0.0)
			_add_pillar(pieces, obstacles, Vector3(-24.0, 0.0, 6.0), 180.0)
			_add_brazier(pieces, braziers, Vector3(-14.0, 0.0, 0.0))
			_add_brazier(pieces, braziers, Vector3(-33.0, 0.0, -9.0))
			_add_brazier(pieces, braziers, Vector3(-33.0, 0.0, 9.0))
			enemies = [
				_mob("warrior", false, Vector3(-19.0, 1.5, -5.0)),
				_mob("paladin", false, Vector3(-19.0, 1.5, 5.0)),
				_mob("assassin", false, Vector3(-27.0, 1.5, -12.0)),
				_mob("archer", false, Vector3(-27.0, 1.5, 12.0)),
				_mob("white_mage", false, Vector3(-35.0, 1.5, -6.0)),
				_mob("black_mage", false, Vector3(-35.0, 1.5, 6.0)),
				_mob("warrior", true, Vector3(-41.0, 1.5, 0.0)),
			]
		_:
			# Floor 20 (Grand Finale): Crown of the Infinite Spire — Twin Sovereigns!
			weakness = "ether"
			modifier = "abyss_finale"
			_add_piece(pieces, "tower_env_floor", Vector3(-26.0, 0.0, 0.0), 22.5, 36.0, "slab")
			_add_altar(pieces, obstacles, altar_lights, Vector3(-14.0, 0.0, -12.0), 45.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-14.0, 0.0, 12.0), 135.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-32.0, 0.0, -14.0), 0.0)
			_add_altar(pieces, obstacles, altar_lights, Vector3(-32.0, 0.0, 14.0), 180.0)
			for x in [-16.0, -28.0, -38.0]:
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, -22.0), 0.0)
				_add_pillar(pieces, obstacles, Vector3(x, 0.0, 22.0), 180.0)
			_add_statue(pieces, obstacles, Vector3(-22.0, 0.0, -8.0), 75.0, 4.0)
			_add_statue(pieces, obstacles, Vector3(-22.0, 0.0, 8.0), 105.0, 4.0)
			_add_brazier(pieces, braziers, Vector3(-14.0, 0.0, -5.5))
			_add_brazier(pieces, braziers, Vector3(-14.0, 0.0, 5.5))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, -8.0))
			_add_brazier(pieces, braziers, Vector3(-34.0, 0.0, 8.0))
			enemies = [
				_mob("paladin", false, Vector3(-19.0, 1.5, -13.0)),
				_mob("assassin", false, Vector3(-19.0, 1.5, 13.0)),
				_mob("white_mage", false, Vector3(-30.0, 1.5, -9.0)),
				_mob("archer", false, Vector3(-30.0, 1.5, 9.0)),
				_mob("warrior", true, Vector3(-39.0, 1.5, -6.5)),
				_mob("black_mage", true, Vector3(-39.0, 1.5, 6.5)),
			]

	enemies = _pad_trash(enemies, TowerData.TRASH_PER_FLOOR)
	var is_lower_mines := clamped <= TowerData.LOWER_MINES_MAX_FLOOR
	if is_lower_mines:
		enemies = _apply_lower_mines_roster(enemies, clamped)
		pieces = _dress_lower_mines(pieces, clamped)
		base_theme = LOWER_MINES_THEME.duplicate(true)
		var lm_shift := float(clamped - 1) * 0.04
		base_theme["ambient"] = (base_theme["ambient"] as Color).lerp(Color(0.32, 0.22, 0.16), lm_shift)
		base_theme["fog_density"] = float(base_theme["fog_density"]) + float(clamped - 1) * 0.0005
	var loop := loop_count(clamped)
	if loop >= 1:
		if weakness.is_empty():
			weakness = str(EthRelicRules.ELEMENTS[(clamped - 1) % EthRelicRules.ELEMENTS.size()])
		var tint_t := minf(0.32, float(loop) * 0.11)
		base_theme["ambient"] = (base_theme["ambient"] as Color).lerp(Color(0.36, 0.14, 0.42), tint_t)
		base_theme["fog"] = (base_theme["fog"] as Color).lerp(Color(0.08, 0.02, 0.10), tint_t)
	var tier_key := "tower_tier_lower_mines" if is_lower_mines else str(base_theme["tier_key"])
	var name_key := ("tower_lm_f%d" % clamped) if is_lower_mines else ("tower_f%d" % number)
	return {
		"floor": clamped,
		"number": number,
		"blueprint_index": idx,
		"loop": loop,
		"tier": tier,
		"tier_key": tier_key,
		"name_key": name_key,
		"modifier": modifier,
		"weakness": weakness,
		"milestone": is_milestone(clamped),
		"theme": base_theme,
		"pieces": pieces,
		"obstacles": obstacles,
		"braziers": braziers,
		"altar_lights": altar_lights,
		"enemies": enemies,
	}


## Progressive Lower Mines trash mix on Floors 1-5 (clamped <= 5 only).
## Preserves every enemy's underlying class code, boss flag, and camp post so
## HP, skills, and MobAI behavior remain unchanged.
const LOWER_MINES_TRASH_MIX := {
	1: ["mine_goblin", "mine_raider", "mine_ogre", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin"],
	2: ["mine_goblin", "mine_raider", "mine_ogre", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin"],
	3: ["mine_goblin", "mine_raider", "mine_ogre", "mine_raider", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin"],
	4: ["mine_goblin", "mine_raider", "mine_ogre", "mine_ogre", "mine_goblin", "mine_goblin", "mine_goblin", "mine_goblin"],
	5: ["mine_goblin", "mine_raider", "mine_ogre", "mine_raider", "mine_ogre", "mine_goblin", "mine_goblin", "mine_goblin"],
}


static func _apply_lower_mines_roster(enemies: Array, floor_n: int) -> Array:
	var mix: Array = LOWER_MINES_TRASH_MIX.get(floor_n, LOWER_MINES_TRASH_MIX[1])
	var out: Array = []
	var trash_idx := 0
	for e in enemies:
		var d: Dictionary = (e as Dictionary).duplicate()
		if bool(d.get("boss", false)):
			d["creature"] = TowerData.LOWER_MINES_BOSS
		else:
			d["creature"] = str(mix[trash_idx % mix.size()])
			trash_idx += 1
		out.append(d)
	return out


## Swap Floors 1-5 visual props to the Lower Mines modular kit and add
## collision-free mine rail lines, camp racks, and wall rubble without
## touching any obstacle collider, spawn, camp post, boss post, or stairs.
static func _dress_lower_mines(pieces: Array, floor_n: int) -> Array:
	var out: Array = []
	for p in pieces:
		var d: Dictionary = p
		var code := str(d.get("code", ""))
		var pos: Vector3 = d.get("pos", Vector3.ZERO)
		var yaw := float(d.get("yaw", 0.0))
		var size := float(d.get("size", 1.0))
		match code:
			"tower_env_floor":
				continue
			"tower_env_stairs":
				_add_piece(out, "lower_mines/mine_stairs", pos, yaw, 10.6, "width")
			"tower_env_pillar":
				_add_piece(out, "lower_mines/mine_timber_support", pos, yaw, 7.4, "height")
			"tower_env_altar":
				_add_piece(out, "lower_mines/mine_ore_cart", pos, yaw, 2.3, "height")
			"tower_env_statue":
				_add_piece(out, "lower_mines/mine_rubble", pos, yaw, 3.9, "width")
			"tower_env_wall":
				_add_piece(out, "lower_mines/mine_wall", pos, yaw, size, "width")
			"tower_env_brazier":
				_add_piece(out, "lower_mines/mine_lantern_post", pos, yaw, 2.8, "height")
			_:
				out.append(d.duplicate())

	# Collision-free mine rails tailored to each floor's obstacle layout.
	match floor_n:
		1:
			_add_rail_line(out, Vector3(4.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0), 0.0)
			_add_rail_line(out, Vector3(-14.0, 0.0, -10.0), Vector3(-36.0, 0.0, -10.0), 0.0)
		2:
			_add_rail_line(out, Vector3(2.0, 0.0, -4.5), Vector3(-38.0, 0.0, -4.5), 0.0)
			_add_rail_line(out, Vector3(2.0, 0.0, 4.5), Vector3(-38.0, 0.0, 4.5), 0.0)
		3:
			_add_rail_line(out, Vector3(-2.0, 0.0, -11.0), Vector3(-38.0, 0.0, -11.0), 0.0)
			_add_rail_line(out, Vector3(-2.0, 0.0, 11.0), Vector3(-38.0, 0.0, 11.0), 0.0)
		4:
			_add_rail_line(out, Vector3(3.0, 0.0, -5.0), Vector3(-39.0, 0.0, -5.0), 0.0)
			_add_rail_line(out, Vector3(-26.0, 0.0, -9.0), Vector3(-26.0, 0.0, 9.0), 90.0)
		5:
			_add_rail_line(out, Vector3(4.0, 0.0, 0.0), Vector3(-41.0, 0.0, 0.0), 0.0)
			_add_rail_line(out, Vector3(-26.0, 0.0, -21.0), Vector3(-26.0, 0.0, -7.0), 90.0)
			_add_rail_line(out, Vector3(-26.0, 0.0, 7.0), Vector3(-26.0, 0.0, 21.0), 90.0)

	# Collision-free goblin camp racks near camp flanks.
	var camp_sets := {
		1: [[Vector3(-18.0, 0.0, -24.0), 18.0], [Vector3(-18.0, 0.0, 24.0), 162.0], [Vector3(-34.0, 0.0, -26.0), 35.0], [Vector3(-34.0, 0.0, 26.0), 145.0]],
		2: [[Vector3(-16.0, 0.0, -22.0), 12.0], [Vector3(-16.0, 0.0, 22.0), 168.0], [Vector3(-32.0, 0.0, -24.0), 42.0]],
		3: [[Vector3(-10.0, 0.0, -22.0), 25.0], [Vector3(-10.0, 0.0, 22.0), 155.0], [Vector3(-34.0, 0.0, -23.0), 15.0], [Vector3(-34.0, 0.0, 23.0), 165.0]],
		4: [[Vector3(-22.0, 0.0, -24.0), 10.0], [Vector3(-22.0, 0.0, 24.0), 170.0], [Vector3(-39.0, 0.0, -20.0), 55.0], [Vector3(-39.0, 0.0, 20.0), 125.0]],
		5: [[Vector3(-16.0, 0.0, -26.0), 20.0], [Vector3(-16.0, 0.0, 26.0), 160.0], [Vector3(-36.0, 0.0, -24.0), 40.0], [Vector3(-36.0, 0.0, 24.0), 140.0]],
	}
	for entry in camp_sets.get(floor_n, camp_sets[1]):
		var arr: Array = entry
		_add_piece(out, "lower_mines/mine_camp_rack", arr[0] as Vector3, float(arr[1]), 1.9, "height")

	# Collision-free cavern rockfall piles grounding the perimeter walls.
	for rb in [
		[Vector3(-43.5, 0.0, -34.0), 28.0, 5.2],
		[Vector3(-43.5, 0.0, 34.0), 142.0, 5.2],
		[Vector3(-24.0, 0.0, -44.0), 12.0, 5.6],
		[Vector3(-24.0, 0.0, 44.0), 192.0, 5.6],
		[Vector3(6.0, 0.0, -44.0), -18.0, 4.8],
		[Vector3(6.0, 0.0, 44.0), 168.0, 4.8],
		[Vector3(42.5, 0.0, -22.0), -75.0, 5.0],
		[Vector3(42.5, 0.0, 22.0), -105.0, 5.0],
	]:
		var ra: Array = rb
		_add_piece(out, "lower_mines/mine_rubble", ra[0] as Vector3, float(ra[1]), float(ra[2]), "width")

	return out


static func _add_rail_line(pieces: Array, start_pos: Vector3, end_pos: Vector3, yaw_deg: float) -> void:
	var span := start_pos.distance_to(end_pos)
	var step := 2.5
	var count := maxi(1, int(round(span / step)))
	for i in count + 1:
		var t := float(i) / float(maxi(count, 1))
		var pos := start_pos.lerp(end_pos, t)
		_add_piece(pieces, "lower_mines/mine_rail", pos, yaw_deg, 2.65, "width")


## Ensure every floor has at least `want` non-boss posts far from the entrance.
static func _pad_trash(enemies: Array, want: int) -> Array:
	var trash: Array = []
	var bosses: Array = []
	var used: Dictionary = {}
	for e in enemies:
		var d: Dictionary = e
		var pos: Vector3 = d.get("pos", Vector3.ZERO)
		used["%d,%d" % [int(round(pos.x)), int(round(pos.z))]] = true
		if bool(d.get("boss", false)):
			bosses.append(d)
		else:
			trash.append(d)
	var extras: Array[Vector3] = [
		Vector3(-22.0, 1.5, -16.0), Vector3(-22.0, 1.5, 16.0),
		Vector3(-28.0, 1.5, -14.0), Vector3(-28.0, 1.5, 14.0),
		Vector3(-16.0, 1.5, -12.0), Vector3(-16.0, 1.5, 12.0),
		Vector3(-34.0, 1.5, -8.0), Vector3(-34.0, 1.5, 8.0),
		Vector3(-30.0, 1.5, -16.0), Vector3(-30.0, 1.5, 16.0),
		Vector3(-18.0, 1.5, -15.0), Vector3(-18.0, 1.5, 15.0),
		Vector3(-36.0, 1.5, -12.0), Vector3(-36.0, 1.5, 12.0),
		Vector3(-24.0, 1.5, -18.0), Vector3(-24.0, 1.5, 18.0),
	]
	var classes := ["warrior", "archer", "assassin", "paladin", "white_mage", "black_mage"]
	var i := 0
	var guard := 0
	while trash.size() < want and guard < 64:
		guard += 1
		var pos: Vector3 = extras[i % extras.size()]
		if i >= extras.size():
			pos = Vector3(pos.x - float(i / extras.size()) * 1.5, pos.y, pos.z)
		var key := "%d,%d" % [int(round(pos.x)), int(round(pos.z))]
		i += 1
		if used.has(key):
			continue
		if Vector2(pos.x - TowerData.PLAYER_SPAWN.x, pos.z - TowerData.PLAYER_SPAWN.z).length() < 11.0:
			continue
		used[key] = true
		trash.append(_mob(classes[(trash.size()) % classes.size()], false, pos))
	var out: Array = []
	out.append_array(trash)
	out.append_array(bosses)
	return out


static func _mob(class_code: String, is_boss: bool, pos: Vector3) -> Dictionary:
	var clean := class_code
	if clean == "seal_warden_echo":
		clean = "paladin"
	elif clean == "lumen_monk_echo":
		clean = "white_mage"
	clean = SkillData.normalize_class(clean)
	return {
		"class": clean,
		"boss": is_boss,
		"creature": TowerData.creature(clean, is_boss),
		"pos": pos,
	}


static func _add_piece(pieces: Array, code: String, pos: Vector3, yaw: float, size: float, fit: String) -> void:
	pieces.append({"code": code, "pos": pos, "yaw": yaw, "size": size, "fit": fit})


static func _add_pillar(pieces: Array, obstacles: Array, pos: Vector3, yaw: float) -> void:
	_add_piece(pieces, "tower_env_pillar", pos, yaw, 7.5, "height")
	obstacles.append({"shape": "cylinder", "pos": Vector3(pos.x, 3.0, pos.z), "radius": 1.25, "height": 6.0})


static func _add_altar(pieces: Array, obstacles: Array, lights: Array[Vector3], pos: Vector3, yaw: float) -> void:
	_add_piece(pieces, "tower_env_altar", pos, yaw, 2.2, "height")
	obstacles.append({"shape": "cylinder", "pos": Vector3(pos.x, 1.0, pos.z), "radius": 1.65, "height": 2.0})
	lights.append(pos + Vector3(0.0, 2.6, 0.0))


static func _add_statue(pieces: Array, obstacles: Array, pos: Vector3, yaw: float, height: float) -> void:
	_add_piece(pieces, "tower_env_statue", pos, yaw, height, "height")
	obstacles.append({"shape": "cylinder", "pos": Vector3(pos.x, 1.4, pos.z), "radius": 1.85, "height": 2.8})


static func _add_interior_wall(pieces: Array, obstacles: Array, pos: Vector3, yaw: float, width: float) -> void:
	_add_piece(pieces, "tower_env_wall", pos, yaw, width, "width")
	var rad := deg_to_rad(yaw)
	var sx := absf(cos(rad)) * width + absf(sin(rad)) * 1.4
	var sz := absf(sin(rad)) * width + absf(cos(rad)) * 1.4
	obstacles.append({"shape": "box", "pos": Vector3(pos.x, 2.5, pos.z), "size": Vector3(sx, 5.0, sz)})


static func _add_brazier(pieces: Array, braziers: Array[Vector3], pos: Vector3) -> void:
	_add_piece(pieces, "tower_env_brazier", pos, 0.0, 1.7, "height")
	braziers.append(pos)


## Distinct creature list for a floor card summary (regulars first, bosses last).
static func foe_summary_creatures(floor_n: int) -> Array[String]:
	var s := spec(floor_n)
	var regulars: Array[String] = []
	var bosses: Array[String] = []
	for e in s["enemies"]:
		var d: Dictionary = e
		var c := str(d["creature"])
		if bool(d["boss"]):
			if not bosses.has(c):
				bosses.append(c)
		else:
			if not regulars.has(c):
				regulars.append(c)
	var out: Array[String] = []
	out.append_array(regulars)
	out.append_array(bosses)
	return out
