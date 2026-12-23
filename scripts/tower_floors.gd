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
	"elven_ward/ward_wall",
	"elven_ward/ward_pillar",
	"elven_ward/ward_crystal_altar",
	"elven_ward/ward_lantern",
	"construct_forges/forge_wall",
	"construct_forges/forge_pillar",
	"construct_forges/forge_crucible_vat",
	"construct_forges/forge_brazier",
	"underdark_breach/breach_wall",
	"underdark_breach/breach_crystal_pillar",
	"underdark_breach/breach_mushroom_cluster",
	"underdark_breach/breach_lantern_spore",
	"scroll_vaults/vault_wall",
	"scroll_vaults/vault_bookshelf",
	"scroll_vaults/vault_scroll_pedestal",
	"scroll_vaults/vault_brazier",
	"mythallar_sanctum/sanctum_arch_wall",
	"mythallar_sanctum/sanctum_crystal_pillar",
	"mythallar_sanctum/sanctum_mythallar_dais",
	"mythallar_sanctum/sanctum_brazier",
]

## Biome modular piece replacements applied by spec_for_dungeon() for each kit.
## World._place_tower_piece gracefully falls back to stone hall pieces if a kit
## mesh has not been imported yet.
const ENV_KIT_PIECE_MAP := {
	"elven_ward": {
		"tower_env_wall": "elven_ward/ward_wall",
		"tower_env_pillar": "elven_ward/ward_pillar",
		"tower_env_altar": "elven_ward/ward_crystal_altar",
		"tower_env_statue": "elven_ward/ward_crystal_altar",
		"tower_env_brazier": "elven_ward/ward_lantern",
	},
	"construct_forges": {
		"tower_env_wall": "construct_forges/forge_wall",
		"tower_env_pillar": "construct_forges/forge_pillar",
		"tower_env_altar": "construct_forges/forge_crucible_vat",
		"tower_env_statue": "construct_forges/forge_crucible_vat",
		"tower_env_brazier": "construct_forges/forge_brazier",
	},
	"underdark_breach": {
		"tower_env_wall": "underdark_breach/breach_wall",
		"tower_env_pillar": "underdark_breach/breach_crystal_pillar",
		"tower_env_altar": "underdark_breach/breach_mushroom_cluster",
		"tower_env_statue": "underdark_breach/breach_mushroom_cluster",
		"tower_env_brazier": "underdark_breach/breach_lantern_spore",
	},
	"scroll_vaults": {
		"tower_env_wall": "scroll_vaults/vault_wall",
		"tower_env_pillar": "scroll_vaults/vault_bookshelf",
		"tower_env_altar": "scroll_vaults/vault_scroll_pedestal",
		"tower_env_statue": "scroll_vaults/vault_bookshelf",
		"tower_env_brazier": "scroll_vaults/vault_brazier",
	},
	"mythallar_sanctum": {
		"tower_env_wall": "mythallar_sanctum/sanctum_arch_wall",
		"tower_env_pillar": "mythallar_sanctum/sanctum_crystal_pillar",
		"tower_env_altar": "mythallar_sanctum/sanctum_mythallar_dais",
		"tower_env_statue": "mythallar_sanctum/sanctum_crystal_pillar",
		"tower_env_brazier": "mythallar_sanctum/sanctum_brazier",
	},
}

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
	var element := ""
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
			# Floor 6 (Tier II - Obsidian Vaults): Ember Crossing — Fire monsters, weak to Water.
			element = "fire"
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
			# Floor 7: Obsidian Chokepoint — Earth monsters, weak to Air.
			element = "earth"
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
			# Floor 8: Ash Catacomb — Air monsters, weak to Fire.
			element = "air"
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
			# Floor 9: Stalker's Labyrinth — Water monsters, weak to Earth.
			element = "water"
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
			# Floor 10 (Milestone II): Obsidian Council — Fire monsters, weak to Water.
			element = "fire"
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
			# Floor 11 (Tier III - Gilded Sanctum): Hall of Lumen — Air monsters, weak to Fire.
			element = "air"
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
			# Floor 12: Sunlit Bastion — Earth monsters, weak to Air.
			element = "earth"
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
			# Floor 13: Sanctuary of Mirrors — Water monsters, weak to Earth.
			element = "water"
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
			# Floor 14: Broken Nave — Fire monsters, weak to Water.
			element = "fire"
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
			# Floor 15 (Milestone III): Sanctum Wardens — Air monsters, weak to Fire.
			element = "air"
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
			# Floor 16 (Tier IV - Astral Abyss): Rift Pillars — Earth monsters, weak to Air.
			element = "earth"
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
			# Floor 17: Abyssal Gauntlet — Air monsters, weak to Fire.
			element = "air"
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
			# Floor 18: Void Reliquary — Water monsters, weak to Earth.
			element = "water"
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
			# Floor 19: Antechamber of the Spire — Fire monsters, weak to Water.
			element = "fire"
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
			# Floor 20 (Grand Finale): Crown of the Infinite Spire — Water monsters, weak to Earth.
			element = "water"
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

	enemies = _pad_trash(enemies, TowerData.TRASH_PER_FLOOR, obstacles)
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
		if element.is_empty():
			element = str(EthRelicRules.ELEMENTS[(clamped - 1) % EthRelicRules.ELEMENTS.size()])
		var tint_t := minf(0.32, float(loop) * 0.11)
		base_theme["ambient"] = (base_theme["ambient"] as Color).lerp(Color(0.36, 0.14, 0.42), tint_t)
		base_theme["fog"] = (base_theme["fog"] as Color).lerp(Color(0.08, 0.02, 0.10), tint_t)
	var weakness := EthRelicRules.counter_of(element)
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
		"element": element,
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


## Ensure every floor has at least `want` non-boss posts far from the entrance
## and clear of obstacle colliders.
static func _pad_trash(enemies: Array, want: int, obstacles: Array = []) -> Array:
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
		Vector3(-14.0, 1.5, -18.0), Vector3(-14.0, 1.5, 18.0),
		Vector3(-26.0, 1.5, -8.0), Vector3(-26.0, 1.5, 8.0),
		Vector3(-19.0, 1.5, -7.0), Vector3(-19.0, 1.5, 7.0),
		Vector3(-33.0, 1.5, -15.0), Vector3(-33.0, 1.5, 15.0),
	]
	var classes := ["warrior", "archer", "assassin", "paladin", "white_mage", "black_mage"]
	var i := 0
	var guard := 0
	while trash.size() < want and guard < 96:
		guard += 1
		var pos: Vector3 = extras[i % extras.size()]
		if i >= extras.size():
			pos = Vector3(clampf(pos.x - float(i / extras.size()) * 2.0, -40.0, -8.0), pos.y, pos.z)
		var key := "%d,%d" % [int(round(pos.x)), int(round(pos.z))]
		i += 1
		if used.has(key):
			continue
		if Vector2(pos.x - TowerData.PLAYER_SPAWN.x, pos.z - TowerData.PLAYER_SPAWN.z).length() < 11.0:
			continue
		if not _pos_clear_of_obstacles(pos, obstacles, 0.9):
			continue
		used[key] = true
		trash.append(_mob(classes[(trash.size()) % classes.size()], false, pos))
	var out: Array = []
	out.append_array(trash)
	out.append_array(bosses)
	return out


static func _pos_clear_of_obstacles(pos: Vector3, obstacles: Array, pad: float = 0.9) -> bool:
	for ob in obstacles:
		var d: Dictionary = ob
		var p: Vector3 = d.get("pos", Vector3.ZERO)
		if str(d.get("shape", "box")) == "cylinder":
			var r := float(d.get("radius", 1.5)) + pad
			if Vector2(pos.x - p.x, pos.z - p.z).length() < r:
				return false
		else:
			var s: Vector3 = d.get("size", Vector3.ZERO)
			if absf(pos.x - p.x) < s.x * 0.5 + pad and absf(pos.z - p.z) < s.z * 0.5 + pad:
				return false
	return true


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


## Per-dungeon atmospheric lighting palettes matching the 6 Chronicle isometric
## biomes plus the classic Obsidian Spire endgame theme.
const DUNGEON_THEMES := {
	DungeonRules.DUNGEON_LOWER_MINES: LOWER_MINES_THEME,
	DungeonRules.DUNGEON_ELVEN_WARD: {
		"tier_key": "dungeon_elven_ward",
		"ambient": Color(0.32, 0.48, 0.46),
		"ambient_energy": 0.66,
		"fog": Color(0.05, 0.11, 0.10),
		"fog_density": 0.011,
		"moon_color": Color(0.56, 0.94, 0.88),
		"moon_energy": 0.56,
		"brazier_color": Color(0.34, 0.92, 0.96),
		"altar_color": Color(0.40, 0.98, 0.78),
		"sky_energy": 0.72,
	},
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: {
		"tier_key": "dungeon_construct_forges",
		"ambient": Color(0.50, 0.36, 0.22),
		"ambient_energy": 0.62,
		"fog": Color(0.11, 0.07, 0.04),
		"fog_density": 0.013,
		"moon_color": Color(1.0, 0.76, 0.38),
		"moon_energy": 0.54,
		"brazier_color": Color(1.0, 0.58, 0.16),
		"altar_color": Color(1.0, 0.82, 0.30),
		"sky_energy": 0.55,
	},
	DungeonRules.DUNGEON_UNDERDARK_BREACH: {
		"tier_key": "dungeon_underdark_breach",
		"ambient": Color(0.24, 0.18, 0.36),
		"ambient_energy": 0.52,
		"fog": Color(0.04, 0.03, 0.08),
		"fog_density": 0.016,
		"moon_color": Color(0.68, 0.42, 0.98),
		"moon_energy": 0.48,
		"brazier_color": Color(0.76, 0.36, 1.0),
		"altar_color": Color(0.28, 0.88, 0.92),
		"sky_energy": 0.32,
	},
	DungeonRules.DUNGEON_SCROLL_VAULTS: {
		"tier_key": "dungeon_scroll_vaults",
		"ambient": Color(0.32, 0.28, 0.24),
		"ambient_energy": 0.56,
		"fog": Color(0.06, 0.05, 0.06),
		"fog_density": 0.0125,
		"moon_color": Color(0.96, 0.82, 0.46),
		"moon_energy": 0.52,
		"brazier_color": Color(1.0, 0.80, 0.34),
		"altar_color": Color(1.0, 0.88, 0.48),
		"sky_energy": 0.48,
	},
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: {
		"tier_key": "dungeon_mythallar_sanctum",
		"ambient": Color(0.48, 0.42, 0.32),
		"ambient_energy": 0.68,
		"fog": Color(0.09, 0.07, 0.05),
		"fog_density": 0.010,
		"moon_color": Color(1.0, 0.90, 0.56),
		"moon_energy": 0.64,
		"brazier_color": Color(1.0, 0.86, 0.36),
		"altar_color": Color(1.0, 0.94, 0.58),
		"sky_energy": 0.92,
	},
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: {
		"tier_key": "dungeon_obsidian_spire",
		"ambient": Color(0.30, 0.26, 0.48),
		"ambient_energy": 0.58,
		"fog": Color(0.05, 0.04, 0.11),
		"fog_density": 0.014,
		"moon_color": Color(0.68, 0.62, 1.0),
		"moon_energy": 0.56,
		"brazier_color": Color(0.42, 0.94, 0.88),
		"altar_color": Color(0.82, 0.46, 1.0),
		"sky_energy": 0.78,
	},
}

## Horizon & enclosure classification across all 7 Dungeons and Wars dungeons
## (5 floors each). Enclosed biomes stay sealed with biome rock/masonry/vault
## ceilings; outdoor-horizon biomes open to Netheriel sky, fog, distant vista
## rings, and visual-only blocked teases while keeping ±50m colliders untouched.
const ENV_MODE_ENCLOSED := "enclosed"
const ENV_MODE_OUTDOOR := "outdoor_horizon"

const DUNGEON_ENV_MODE := {
	DungeonRules.DUNGEON_LOWER_MINES: ENV_MODE_ENCLOSED,
	DungeonRules.DUNGEON_ELVEN_WARD: ENV_MODE_OUTDOOR,
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: ENV_MODE_ENCLOSED,
	DungeonRules.DUNGEON_UNDERDARK_BREACH: ENV_MODE_ENCLOSED,
	DungeonRules.DUNGEON_SCROLL_VAULTS: ENV_MODE_ENCLOSED,
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: ENV_MODE_OUTDOOR,
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: ENV_MODE_OUTDOOR,
}

const DUNGEON_BIOME_PROFILES := {
	DungeonRules.DUNGEON_LOWER_MINES: {
		"env_mode": ENV_MODE_ENCLOSED,
		"ceiling_style": "mine_cavern",
		"ceiling_height": 11.8,
		"ceiling_color": Color(0.11, 0.085, 0.07),
		"ceiling_beam_color": Color(0.24, 0.16, 0.10),
		"ceiling_accent": Color(1.0, 0.62, 0.24),
		"sky_top": Color(0.035, 0.028, 0.024),
		"sky_horizon": Color(0.08, 0.06, 0.048),
		"sky_ground": Color(0.04, 0.03, 0.025),
		"sun_color": Color(0.96, 0.72, 0.44),
		"sun_energy": 0.42,
		"sun_pitch": -62.0,
		"sun_yaw": 25.0,
		"fog_density": 0.014,
		"minimap_ground": Color(0.15, 0.115, 0.09, 0.96),
		"minimap_border": Color(0.86, 0.56, 0.28, 0.85),
		"minimap_accent": Color(0.98, 0.64, 0.26, 0.90),
		"horizon_landmarks": [],
		"blocked_teases": ["sealed_mine_shaft", "collapsed_ore_drift"],
	},
	DungeonRules.DUNGEON_ELVEN_WARD: {
		"env_mode": ENV_MODE_OUTDOOR,
		"ceiling_style": "none",
		"ceiling_height": 0.0,
		"ceiling_color": Color(0.0, 0.0, 0.0),
		"ceiling_beam_color": Color(0.0, 0.0, 0.0),
		"ceiling_accent": Color(0.32, 0.92, 0.86),
		"sky_top": Color(0.06, 0.16, 0.22),
		"sky_horizon": Color(0.20, 0.44, 0.46),
		"sky_ground": Color(0.07, 0.14, 0.14),
		"sun_color": Color(0.68, 0.96, 0.92),
		"sun_energy": 0.95,
		"sun_pitch": -34.0,
		"sun_yaw": 42.0,
		"fog_density": 0.0046,
		"minimap_ground": Color(0.085, 0.155, 0.145, 0.96),
		"minimap_border": Color(0.34, 0.88, 0.76, 0.88),
		"minimap_accent": Color(0.42, 0.96, 0.86, 0.92),
		"horizon_landmarks": [
			"horizon/horizon_netheriel_peak",
			"horizon/horizon_ruined_bridge_gate",
			"elven_ward/ward_wall",
			"elven_ward/ward_pillar",
		],
		"blocked_teases": ["sealed_ward_gate", "collapsed_causeway", "distant_watch_lights"],
	},
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: {
		"env_mode": ENV_MODE_ENCLOSED,
		"ceiling_style": "foundry_truss",
		"ceiling_height": 13.5,
		"ceiling_color": Color(0.10, 0.075, 0.065),
		"ceiling_beam_color": Color(0.20, 0.15, 0.12),
		"ceiling_accent": Color(1.0, 0.50, 0.14),
		"sky_top": Color(0.04, 0.025, 0.02),
		"sky_horizon": Color(0.11, 0.06, 0.035),
		"sky_ground": Color(0.045, 0.028, 0.02),
		"sun_color": Color(1.0, 0.74, 0.36),
		"sun_energy": 0.48,
		"sun_pitch": -58.0,
		"sun_yaw": -28.0,
		"fog_density": 0.0125,
		"minimap_ground": Color(0.16, 0.11, 0.075, 0.96),
		"minimap_border": Color(0.98, 0.72, 0.28, 0.88),
		"minimap_accent": Color(1.0, 0.62, 0.20, 0.92),
		"horizon_landmarks": [],
		"blocked_teases": ["foundry_grate_alcove", "sealed_furnace_bay"],
	},
	DungeonRules.DUNGEON_UNDERDARK_BREACH: {
		"env_mode": ENV_MODE_ENCLOSED,
		"ceiling_style": "breach_cavern",
		"ceiling_height": 12.6,
		"ceiling_color": Color(0.055, 0.042, 0.095),
		"ceiling_beam_color": Color(0.11, 0.08, 0.19),
		"ceiling_accent": Color(0.68, 0.36, 1.0),
		"sky_top": Color(0.025, 0.018, 0.055),
		"sky_horizon": Color(0.065, 0.045, 0.12),
		"sky_ground": Color(0.03, 0.02, 0.06),
		"sun_color": Color(0.70, 0.46, 0.98),
		"sun_energy": 0.44,
		"sun_pitch": -66.0,
		"sun_yaw": 12.0,
		"fog_density": 0.015,
		"minimap_ground": Color(0.10, 0.075, 0.16, 0.96),
		"minimap_border": Color(0.68, 0.38, 0.98, 0.88),
		"minimap_accent": Color(0.36, 0.90, 0.96, 0.92),
		"horizon_landmarks": [],
		"blocked_teases": ["breach_fissure_niche", "crystalline_chasm_seal"],
	},
	DungeonRules.DUNGEON_SCROLL_VAULTS: {
		"env_mode": ENV_MODE_ENCLOSED,
		"ceiling_style": "archive_vault",
		"ceiling_height": 13.2,
		"ceiling_color": Color(0.115, 0.095, 0.08),
		"ceiling_beam_color": Color(0.24, 0.19, 0.13),
		"ceiling_accent": Color(1.0, 0.82, 0.38),
		"sky_top": Color(0.04, 0.035, 0.03),
		"sky_horizon": Color(0.085, 0.072, 0.055),
		"sky_ground": Color(0.045, 0.038, 0.032),
		"sun_color": Color(0.98, 0.84, 0.50),
		"sun_energy": 0.48,
		"sun_pitch": -60.0,
		"sun_yaw": 18.0,
		"fog_density": 0.0115,
		"minimap_ground": Color(0.145, 0.125, 0.095, 0.96),
		"minimap_border": Color(0.88, 0.76, 0.44, 0.88),
		"minimap_accent": Color(1.0, 0.86, 0.48, 0.92),
		"horizon_landmarks": [],
		"blocked_teases": ["locked_archive_gate", "sealed_scriptorium_wing"],
	},
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: {
		"env_mode": ENV_MODE_OUTDOOR,
		"ceiling_style": "none",
		"ceiling_height": 0.0,
		"ceiling_color": Color(0.0, 0.0, 0.0),
		"ceiling_beam_color": Color(0.0, 0.0, 0.0),
		"ceiling_accent": Color(1.0, 0.88, 0.42),
		"sky_top": Color(0.14, 0.18, 0.34),
		"sky_horizon": Color(0.76, 0.58, 0.32),
		"sky_ground": Color(0.18, 0.14, 0.12),
		"sun_color": Color(1.0, 0.90, 0.62),
		"sun_energy": 1.15,
		"sun_pitch": -28.0,
		"sun_yaw": -48.0,
		"fog_density": 0.0038,
		"minimap_ground": Color(0.165, 0.145, 0.105, 0.96),
		"minimap_border": Color(1.0, 0.86, 0.40, 0.92),
		"minimap_accent": Color(1.0, 0.92, 0.58, 0.96),
		"horizon_landmarks": [
			"horizon/horizon_netheriel_peak",
			"horizon/horizon_obsidian_monolith",
			"mythallar_sanctum/sanctum_arch_wall",
			"mythallar_sanctum/sanctum_crystal_pillar",
		],
		"blocked_teases": ["floating_stairs_fog", "broken_ether_bridge", "distant_mythallar_beacon"],
	},
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: {
		"env_mode": ENV_MODE_OUTDOOR,
		"ceiling_style": "none",
		"ceiling_height": 0.0,
		"ceiling_color": Color(0.0, 0.0, 0.0),
		"ceiling_beam_color": Color(0.0, 0.0, 0.0),
		"ceiling_accent": Color(0.46, 0.88, 1.0),
		"sky_top": Color(0.045, 0.042, 0.125),
		"sky_horizon": Color(0.22, 0.16, 0.38),
		"sky_ground": Color(0.05, 0.035, 0.095),
		"sun_color": Color(0.72, 0.70, 1.0),
		"sun_energy": 0.92,
		"sun_pitch": -30.0,
		"sun_yaw": 54.0,
		"fog_density": 0.0044,
		"minimap_ground": Color(0.095, 0.095, 0.165, 0.96),
		"minimap_border": Color(0.50, 0.74, 1.0, 0.90),
		"minimap_accent": Color(0.68, 0.54, 1.0, 0.94),
		"horizon_landmarks": [
			"horizon/horizon_obsidian_monolith",
			"horizon/horizon_ruined_bridge_gate",
			"tower_env_wall",
			"tower_env_pillar",
		],
		"blocked_teases": ["shattered_sky_bridge", "chained_titanic_gate", "ruined_rim_stairs"],
	},
}


static func dungeon_env_mode(dungeon_id: String, _local_floor: int = 1) -> String:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	return str(DUNGEON_ENV_MODE.get(did, ENV_MODE_ENCLOSED))


static func is_outdoor_horizon(dungeon_id: String, local_floor: int = 1) -> bool:
	return dungeon_env_mode(dungeon_id, local_floor) == ENV_MODE_OUTDOOR


static func biome_profile(dungeon_id: String) -> Dictionary:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	return (DUNGEON_BIOME_PROFILES.get(did, DUNGEON_BIOME_PROFILES[DungeonRules.DUNGEON_LOWER_MINES]) as Dictionary).duplicate(true)


## Base obstacle blueprint floor (1..20) used for each dungeon's 5 floors.
const DUNGEON_LAYOUT_MAP := {
	DungeonRules.DUNGEON_LOWER_MINES: [1, 2, 3, 4, 5],
	DungeonRules.DUNGEON_ELVEN_WARD: [6, 7, 8, 9, 10],
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: [11, 12, 13, 14, 15],
	DungeonRules.DUNGEON_UNDERDARK_BREACH: [16, 17, 18, 19, 20],
	DungeonRules.DUNGEON_SCROLL_VAULTS: [2, 7, 13, 18, 15],
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: [4, 8, 11, 19, 20],
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: [16, 17, 18, 19, 20],
}

## Escalating 8-trash creature compositions across Floors 1..5 per dungeon.
const DUNGEON_TRASH_MIXES := {
	DungeonRules.DUNGEON_ELVEN_WARD: {
		1: ["ward_sentinel", "ward_sentinel", "ward_archer", "ward_hound", "ward_sentinel", "ward_archer", "ward_hound", "ward_blade"],
		2: ["ward_sentinel", "ward_archer", "ward_blade", "ward_hound", "ward_sentinel", "ward_archer", "ward_hound", "ward_blade"],
		3: ["ward_blade", "ward_archer", "ward_hound", "ward_sentinel", "ward_blade", "ward_archer", "ward_hound", "ward_sentinel"],
		4: ["ward_blade", "ward_blade", "ward_archer", "ward_archer", "ward_hound", "ward_hound", "ward_sentinel", "ward_blade"],
		5: ["ward_blade", "ward_blade", "ward_archer", "ward_archer", "ward_hound", "ward_hound", "ward_blade", "ward_sentinel"],
	},
	DungeonRules.DUNGEON_CONSTRUCT_FORGES: {
		1: ["forge_stitched", "forge_stitched", "forge_artificer", "forge_clay_golem", "forge_stitched", "forge_stitched", "forge_artificer", "forge_clay_golem"],
		2: ["forge_stitched", "forge_artificer", "forge_clay_golem", "forge_stitched", "forge_artificer", "forge_clay_golem", "forge_stitched", "forge_clay_golem"],
		3: ["forge_clay_golem", "forge_artificer", "forge_stitched", "forge_clay_golem", "forge_artificer", "forge_stitched", "forge_clay_golem", "forge_artificer"],
		4: ["forge_clay_golem", "forge_clay_golem", "forge_artificer", "forge_artificer", "forge_stitched", "forge_clay_golem", "forge_artificer", "forge_stitched"],
		5: ["forge_clay_golem", "forge_clay_golem", "forge_artificer", "forge_artificer", "forge_clay_golem", "forge_stitched", "forge_artificer", "forge_clay_golem"],
	},
	DungeonRules.DUNGEON_UNDERDARK_BREACH: {
		1: ["breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk", "breach_hulk", "breach_flayer", "breach_hulk"],
		2: ["breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer"],
		3: ["breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk"],
		4: ["breach_flayer", "breach_flayer", "breach_hulk", "breach_hulk", "breach_flayer", "breach_hulk", "breach_flayer", "breach_hulk"],
		5: ["breach_flayer", "breach_flayer", "breach_hulk", "breach_hulk", "breach_flayer", "breach_flayer", "breach_hulk", "breach_hulk"],
	},
	DungeonRules.DUNGEON_SCROLL_VAULTS: {
		1: ["vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_automaton", "vault_hammerer", "vault_automaton"],
		2: ["vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer"],
		3: ["vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton"],
		4: ["vault_hammerer", "vault_hammerer", "vault_automaton", "vault_automaton", "vault_hammerer", "vault_automaton", "vault_hammerer", "vault_automaton"],
		5: ["vault_hammerer", "vault_hammerer", "vault_automaton", "vault_automaton", "vault_hammerer", "vault_hammerer", "vault_automaton", "vault_automaton"],
	},
	DungeonRules.DUNGEON_MYTHALLAR_SANCTUM: {
		1: ["sanctum_shade", "sanctum_shade", "sanctum_fiend", "sanctum_arcanist", "sanctum_shade", "sanctum_fiend", "sanctum_shade", "sanctum_arcanist"],
		2: ["sanctum_shade", "sanctum_fiend", "sanctum_arcanist", "sanctum_shade", "sanctum_fiend", "sanctum_arcanist", "sanctum_shade", "sanctum_fiend"],
		3: ["sanctum_fiend", "sanctum_arcanist", "sanctum_shade", "sanctum_fiend", "sanctum_arcanist", "sanctum_shade", "sanctum_fiend", "sanctum_arcanist"],
		4: ["sanctum_fiend", "sanctum_arcanist", "sanctum_arcanist", "sanctum_fiend", "sanctum_shade", "sanctum_arcanist", "sanctum_fiend", "sanctum_shade"],
		5: ["sanctum_arcanist", "sanctum_arcanist", "sanctum_fiend", "sanctum_fiend", "sanctum_arcanist", "sanctum_fiend", "sanctum_shade", "sanctum_shade"],
	},
	DungeonRules.DUNGEON_OBSIDIAN_SPIRE: {
		1: ["crypt_brute", "ether_fletcher", "ash_acolyte", "obsidian_stalker", "seal_warden", "lumen_monk", "crypt_brute", "ether_fletcher"],
		2: ["seal_warden", "obsidian_stalker", "lumen_monk", "crypt_brute", "ash_acolyte", "ether_fletcher", "seal_warden", "obsidian_stalker"],
		3: ["crypt_brute", "seal_warden", "obsidian_stalker", "ether_fletcher", "lumen_monk", "ash_acolyte", "obsidian_stalker", "ash_acolyte"],
		4: ["seal_warden", "crypt_brute", "lumen_monk", "ash_acolyte", "obsidian_stalker", "ether_fletcher", "lumen_monk", "ash_acolyte"],
		5: ["seal_warden", "crypt_brute", "obsidian_stalker", "ether_fletcher", "lumen_monk", "ash_acolyte", "seal_warden", "ash_acolyte"],
	},
}


## Full blueprint for one floor (1..5) of any of the 7 named dungeons.
static func spec_for_dungeon(dungeon_id: String, local_floor: int) -> Dictionary:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	var dspec := DungeonRules.dungeon_spec(did)
	var eff := DungeonRules.effective_floor(did, fl)
	var layout_list: Array = DUNGEON_LAYOUT_MAP.get(did, [1, 2, 3, 4, 5])
	var layout_floor := int(layout_list[fl - 1])

	# Lower Mines already uses spec(1..5) directly with its modular mine kit.
	if did == DungeonRules.DUNGEON_LOWER_MINES:
		var lm := spec(fl)
		var lm_prof := biome_profile(did)
		lm["dungeon_id"] = did
		lm["local_floor"] = fl
		lm["effective_floor"] = eff
		lm["env_kit"] = "lower_mines"
		lm["env_mode"] = str(lm_prof["env_mode"])
		lm["is_outdoor"] = (str(lm_prof["env_mode"]) == ENV_MODE_OUTDOOR)
		lm["biome_profile"] = lm_prof
		lm["blocked_teases"] = lm_prof["blocked_teases"]
		lm["is_final_floor"] = (fl >= DungeonRules.FLOORS_PER_DUNGEON)
		lm["tier"] = int(dspec["tier"])
		lm["tier_key"] = str(dspec["name_key"])
		lm["element"] = str(dspec.get("element", ""))
		lm["weakness"] = str(dspec.get("weakness", ""))
		return lm

	# Build base structural arena from the chosen stone blueprint (6..20 or 2..20
	# forced to stone hall pieces so Lower Mines props never leak into Tiers 2-7).
	var base := spec(layout_floor if layout_floor >= 6 else (layout_floor + 20))
	var theme: Dictionary = (DUNGEON_THEMES.get(did, TIER_THEMES[1]) as Dictionary).duplicate(true)
	var shift := float(fl - 1) * 0.035
	theme["ambient"] = (theme["ambient"] as Color).lerp(Color(0.55, 0.52, 0.62), shift * 0.45)
	theme["fog_density"] = float(theme["fog_density"]) + float(fl - 3) * 0.0005

	var trash_mixes: Dictionary = DUNGEON_TRASH_MIXES.get(did, {})
	var mix: Array = trash_mixes.get(fl, dspec.get("trash", ["crypt_brute"]))
	var boss_code := str(dspec.get("boss", "floor_warden"))
	var boss_alt := str(dspec.get("boss_alt", boss_code))

	var enemies: Array = []
	var trash_idx := 0
	var boss_idx := 0
	for raw_e in base["enemies"]:
		var e: Dictionary = (raw_e as Dictionary).duplicate()
		var is_boss := bool(e.get("boss", false))
		if is_boss:
			# Keep 1 boss on Floors 1-4; Obsidian Spire Floor 5 keeps Twin Sovereigns.
			if boss_idx >= 1 and not (did == DungeonRules.DUNGEON_OBSIDIAN_SPIRE and fl == DungeonRules.FLOORS_PER_DUNGEON):
				continue
			var bcode := boss_alt if (boss_idx >= 1 and not boss_alt.is_empty()) else boss_code
			e["creature"] = bcode
			e["class"] = DungeonRules.creature_class(bcode)
			boss_idx += 1
		else:
			var tcode := str(mix[trash_idx % mix.size()])
			e["creature"] = tcode
			e["class"] = DungeonRules.creature_class(tcode)
			trash_idx += 1
		enemies.append(e)

	var kit_id := str(dspec.get("env_kit", "obsidian_spire"))
	var kit_map: Dictionary = ENV_KIT_PIECE_MAP.get(kit_id, {})
	if not kit_map.is_empty():
		var remapped_pieces: Array = []
		for raw_p in base["pieces"]:
			var pd: Dictionary = (raw_p as Dictionary).duplicate()
			var c := str(pd.get("code", ""))
			if kit_map.has(c):
				pd["fallback"] = c
				pd["code"] = str(kit_map[c])
			remapped_pieces.append(pd)
		base["pieces"] = remapped_pieces

	var prof := biome_profile(did)
	base["floor"] = fl
	base["local_floor"] = fl
	base["effective_floor"] = eff
	base["dungeon_id"] = did
	base["env_kit"] = kit_id
	base["env_mode"] = str(prof["env_mode"])
	base["is_outdoor"] = (str(prof["env_mode"]) == ENV_MODE_OUTDOOR)
	base["biome_profile"] = prof
	base["blocked_teases"] = prof["blocked_teases"]
	base["is_final_floor"] = (fl >= DungeonRules.FLOORS_PER_DUNGEON)
	base["tier"] = int(dspec["tier"])
	base["tier_key"] = str(dspec["name_key"])
	base["name_key"] = str(dspec["name_key"])
	base["element"] = str(dspec.get("element", ""))
	base["weakness"] = str(dspec.get("weakness", ""))
	base["milestone"] = (fl == DungeonRules.FLOORS_PER_DUNGEON)
	base["theme"] = theme
	base["enemies"] = enemies
	return base
