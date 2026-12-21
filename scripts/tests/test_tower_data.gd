extends RefCounted
## Torre Infinita formulas: rotating trios, a 40 EXP floor, and a level cost
## that climbs by 50. War MobData stays the three warrior Bonecos.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var floor1: Array = TowerData.trio(1)
	if floor1.size() != 3 or str(floor1[0]) != "warrior" or str(floor1[1]) != "archer" or str(floor1[2]) != "black_mage":
		failures.append("floor 1 is not Warrior, Archer, Black Mage")
	if TowerData.boss_class(1) != "warrior":
		failures.append("floor 1 boss is not the warrior")

	var floor2: Array = TowerData.trio(2)
	if str(floor2[0]) != "paladin" or str(floor2[1]) != "assassin" or str(floor2[2]) != "white_mage":
		failures.append("floor 2 does not bring the other three classes")
	if TowerData.boss_class(2) != "paladin":
		failures.append("floor 2 boss is not the paladin")

	var wrapped: Array = TowerData.trio(7)
	if str(wrapped[0]) != "warrior" or str(wrapped[1]) != "archer" or str(wrapped[2]) != "black_mage":
		failures.append("floor 7 does not wrap to the floor 1 trio")

	var seen := {}
	for floor_n in 6:
		for code in TowerData.trio(floor_n + 1):
			seen[str(code)] = true
	if seen.size() != 6:
		failures.append("six floors do not cover all six classes")

	if TowerData.KILL_EXP != 8 or TowerData.CLEAR_EXP != 16:
		failures.append("the floor split is not 8 per enemy and 16 on the clear")
	if TowerData.KILL_EXP * TowerData.TRASH_PER_FLOOR + TowerData.CLEAR_EXP != 80:
		failures.append("an 8-trash floor does not pay 80 EXP")
	if TowerData.kill_exp(false) != 8 or TowerData.kill_exp(true) != 0:
		failures.append("the boss pays kill EXP")
	if TowerData.SERVER_CAP != 40 or TowerData.SHARED_PORT != 7778:
		failures.append("shared Tower host constants drifted")
	if not is_equal_approx(TowerData.PORTAL_SECONDS, 120.0) or not is_equal_approx(TowerData.MOB_RESPAWN_SECONDS, 120.0):
		failures.append("portal/mob respawn is not 120 s")
	if TowerData.tower_mob_id(1, 0) == TowerData.tower_mob_id(2, 0):
		failures.append("tower mob ids collide across floors")
	if TowerData.floor_y(1) != 0.0 or not is_equal_approx(TowerData.floor_y(2), TowerData.FLOOR_Y_GAP):
		failures.append("floor Y isolation gap drifted")
	for fl in range(1, 21):
		var fy := TowerData.floor_y(fl)
		if TowerData.floor_from_y(fy) != fl or TowerData.floor_from_y(fy + 1.5) != fl or TowerData.floor_from_y(fy + 35.0) != fl:
			failures.append("floor_from_y failed to map floor %d height %.1f back to %d" % [fl, fy, fl])
	if TowerData.floor_from_y(-20.0) != 1:
		failures.append("floor_from_y must clamp below-ground heights to floor 1")

	if TowerData.xp_to_next(1) != 50 or TowerData.xp_to_next(2) != 57 or TowerData.xp_to_next(10) != 176:
		failures.append("the tower level cost is not the global 15% curve")

	var after_floor := TowerData.grant(1, 0, 40)
	if int(after_floor["level"]) != 1 or int(after_floor["exp"]) != 40:
		failures.append("floor 1 does not leave level 1 at 40/50")
	var ding := TowerData.grant(1, 40, 40)
	if int(ding["level"]) != 2 or int(ding["exp"]) != 30:
		failures.append("floor 2 does not reach level 2 with 30 left")

	if TowerData.MAX_PLAYERS != 6:
		failures.append("tower cap is not 6 players")
	if not is_equal_approx(TowerData.PERFECT_PARTY_MULT, 1.20):
		failures.append("perfect party multiplier is not 1.20")
	if not TowerData.is_perfect_party(["paladin", "warrior", "assassin", "archer", "white_mage", "black_mage"]):
		failures.append("all 6 distinct classes did not trigger Perfect Party")
	if TowerData.is_perfect_party(["paladin", "warrior", "assassin", "archer", "white_mage", "paladin"]):
		failures.append("duplicate classes triggered Perfect Party")
	if TowerData.is_perfect_party(["paladin", "warrior", "assassin", "archer", "white_mage"]):
		failures.append("5 players triggered Perfect Party")
	if TowerData.scaled_stat(100) != 100 or TowerData.scaled_stat(100, true) != 120:
		failures.append("Perfect Party is not +20% on the level-grown stat")

	if not is_equal_approx(TowerData.party_hp_multiplier(1), 1.50):
		failures.append("solo HP multiplier is not 1.50")
	if not is_equal_approx(TowerData.party_hp_multiplier(6), 4.25):
		failures.append("6-player HP multiplier is not 4.25")
	if TowerData.party_hp_multiplier(6) / 6.0 >= TowerData.party_hp_multiplier(1):
		failures.append("6-player party is not more efficient per player than solo")

	if not is_equal_approx(TowerData.floor_factor(1), 1.0) or not is_equal_approx(TowerData.floor_factor(2), 1.25) \
			or not is_equal_approx(TowerData.floor_factor(21), 6.0):
		failures.append("the floor factor is not 1 + 0.25 per floor above 1")
	if TowerData.enemy_hp("warrior", 1) != 195 or TowerData.enemy_hp("warrior", 2) != 244 or TowerData.enemy_hp("warrior", 3) != 293:
		failures.append("solo warrior enemy HP is not 1.5x class HP times the floor factor")
	if TowerData.enemy_hp("archer", 1) != 135 or TowerData.enemy_hp("black_mage", 1) != 120:
		failures.append("floor 1 solo does not scale archer and black mage HP by 1.5x")
	if TowerData.enemy_hp("warrior", 1, 6) != 553:
		failures.append("6-player warrior enemy HP is not scaled by 4.25x")
	if TowerData.boss_hp("warrior", 1) != 390 or TowerData.boss_hp("warrior", 1, 6) != 1106:
		failures.append("the boss is not double the party-scaled enemy HP")
	if TowerData.enemy_mp("warrior", 1) != 50 or TowerData.enemy_mp("warrior", 3) != 75 or TowerData.enemy_mp("black_mage", 5) != 300:
		failures.append("enemy MP does not follow the floor factor")
	if TowerData.enemy_strike(1) != 3 or TowerData.enemy_strike(2) != 4 or TowerData.enemy_strike(3) != 5:
		failures.append("enemy strike is not 1.5x the training hit times the floor factor")
	if TowerData.boss_strike(1) != 6 or TowerData.boss_strike(2) != 8:
		failures.append("boss strike is not double the floor strike")
	if TowerData.scale_mob_damage(40, 1) != 40 or TowerData.scale_mob_damage(40, 5) != 80 or TowerData.scale_mob_damage(0, 5) != 0:
		failures.append("mob skill damage does not follow the floor factor")
	if TowerData.kill_exp(false, 1) != 8 or TowerData.kill_exp(false, 2) != 10 or TowerData.kill_exp(false, 5) != 16:
		failures.append("kill EXP does not follow the floor factor")
	if TowerData.clear_exp(1) != 16 or TowerData.clear_exp(2) != 20 or TowerData.clear_exp(5) != 32:
		failures.append("clear EXP does not follow the floor factor")

	if not is_equal_approx(TowerData.BOSS_VISUAL, 1.5):
		failures.append("the boss mesh scale is not 1.5")
	if TowerData.BOSS_POST != Vector3(-42.0, 1.5, 0.0):
		failures.append("the boss post moved")
	if TowerData.PLAYER_SPAWN != Vector3(11.0, 1.5, 0.0):
		failures.append("the tower spawn moved")
	var camp_reach := MobData.SIGHT_RANGE + MobData.WANDER_RADIUS
	for slot in TowerData.MAX_PLAYERS:
		var spot := TowerData.entrance_position(slot)
		if spot.distance_to(TowerData.BOSS_POST) <= camp_reach:
			failures.append("tower entrance slot %d is inside boss reach" % slot)
		for post in MobData.POSTS:
			if spot.distance_to(post) <= camp_reach:
				failures.append("tower entrance slot %d is inside a camp post" % slot)
	if TowerData.ENEMY_NAME != "Enemy" or TowerData.BOSS_NAME != "Boss":
		failures.append("tower names are not Enemy and Boss")

	var echoes := {
		"warrior": "crypt_brute", "assassin": "obsidian_stalker", "archer": "ether_fletcher",
		"black_mage": "ash_acolyte", "paladin": "seal_warden", "white_mage": "lumen_monk",
	}
	for code in echoes:
		if TowerData.creature(code, false) != echoes[code]:
			failures.append("%s does not wear %s" % [code, echoes[code]])
	for code in ["warrior", "paladin", "assassin"]:
		if TowerData.creature(code, true) != "floor_warden":
			failures.append("a %s boss is not the Floor Wraith" % code)
	for code in ["archer", "white_mage", "black_mage"]:
		if TowerData.creature(code, true) != "tower_eye":
			failures.append("a %s boss is not the Tower Eye" % code)
	for creature in TowerData.CREATURE_SCALE:
		if TowerData.creature_mesh(creature) != "tripo_" + creature:
			failures.append("%s has no tripo mesh id" % creature)
		for lang in Locale.CODES:
			if Locale.line(lang, "mob_" + creature).is_empty():
				failures.append("%s has no %s name" % [creature, lang])
		var grow := float(TowerData.CREATURE_SCALE[creature])
		var min_scale := 0.75 if creature == "mine_goblin" else 1.0
		if grow < min_scale or grow > 1.2:
			failures.append("%s visual scale %.2f is outside %.2f..1.2" % [creature, grow, min_scale])
	for lm_creature in ["mine_goblin", "mine_raider", "mine_ogre", "mine_warchief"]:
		if not TowerData.CREATURE_SCALE.has(lm_creature):
			failures.append("Lower Mines creature %s missing from CREATURE_SCALE" % lm_creature)
	if not is_equal_approx(float(TowerData.CREATURE_SCALE.get("mine_goblin", 0.0)), 0.85):
		failures.append("mine_goblin visual scale is not 0.85")

	if MobData.NAME != "Boneco" or MobData.CLASS != "warrior" or MobData.POSTS.size() != 3:
		failures.append("tower data changed the war mob contract")

	# Two servers: PvE on 7778, PvP on 7779.
	if TowerData.PVE_PORT != 7778 or TowerData.PVP_PORT != 7779:
		failures.append("tower ports are not 7778 (PvE) and 7779 (PvP)")
	if TowerData.port_for_mode(false) != 7778 or TowerData.port_for_mode(true) != 7779:
		failures.append("port_for_mode does not map PvE/PvP to 7778/7779")
	# PvP doubles mob and clear EXP; PvE stays 1x.
	if TowerData.kill_exp(false, 1, true) != 16 or TowerData.clear_exp(1, true) != 32:
		failures.append("PvP kill/clear EXP is not 2x (16/32)")
	if TowerData.kill_exp(false) != 8 or TowerData.clear_exp(1) != 16 or TowerData.kill_exp(true, 1, true) != 0:
		failures.append("PvE EXP changed or a boss pays kill EXP")
	# Cumulative EXP round-trips through levels.
	for lvl in [1, 2, 3, 7, 12]:
		for xp in [0, 1, TowerData.xp_to_next(lvl) - 1]:
			var back := TowerData.from_total_xp(TowerData.total_xp(lvl, xp))
			if int(back["level"]) != lvl or int(back["exp"]) != xp:
				failures.append("total_xp round trip broke at level %d exp %d" % [lvl, xp])
	# Dying to a player: lose 1% of total XP, killer gets half the loss.
	var pen := TowerData.pvp_death_penalty(10, 0)
	var total_10 := TowerData.total_xp(10, 0)
	var want_lost := int(round(float(total_10) * 0.01))
	if int(pen["lost"]) != want_lost or int(pen["killer_gain"]) != int(round(float(want_lost) * 0.5)):
		failures.append("PvP penalty is not 1%% lost / 50%% to the killer (%s)" % str(pen))
	if TowerData.total_xp(int(pen["level"]), int(pen["exp"])) != total_10 - int(pen["lost"]):
		failures.append("PvP penalty does not subtract exactly the lost EXP")
	# A level is lost when the bank is below the loss.
	var tiny := TowerData.pvp_death_penalty(30, 0)
	if int(tiny["level"]) != 29 or not bool(tiny["deleveled"]):
		failures.append("1%% of a high level with 0 bank does not delevel")
	var fresh := TowerData.pvp_death_penalty(1, 0)
	if int(fresh["lost"]) != 0 or int(fresh["level"]) != 1:
		failures.append("level 1 with no EXP loses EXP")
	var floor_one := TowerData.pvp_death_penalty(1, 3)
	if int(floor_one["level"]) != 1 or int(floor_one["lost"]) < 1:
		failures.append("level 1 never drops below level 1 and still loses EXP")
	# Dying to a mob: same 1% loss, killer_gain stays 0.
	var mob_pen := TowerData.mob_death_penalty(10, 0)
	if int(mob_pen["lost"]) != int(pen["lost"]) or int(mob_pen["killer_gain"]) != 0:
		failures.append("mob death must lose 1%% and give the mob nothing (%s)" % str(mob_pen))
	if int(mob_pen["level"]) != int(pen["level"]) or int(mob_pen["exp"]) != int(pen["exp"]):
		failures.append("mob death must leave the same level and bank as a PvP loss")
	# Safe Zone: 9 m around the Alquimista on the XZ plane, any floor.
	var keeper := TowerFloors.ALQUIMISTA_POS
	if not TowerData.is_in_safe_zone(keeper):
		failures.append("the Alquimista is not inside its Safe Zone")
	if not TowerData.is_in_safe_zone(keeper + Vector3(8.9, 0.0, 0.0)):
		failures.append("8.9 m from the Alquimista is outside the Safe Zone")
	if TowerData.is_in_safe_zone(keeper + Vector3(9.2, 0.0, 0.0)):
		failures.append("9.2 m from the Alquimista is inside the Safe Zone")
	if not TowerData.is_in_safe_zone(keeper + TowerData.floor_offset(7)):
		failures.append("the Safe Zone does not apply on every floor")
	for slot in TowerData.ENTRANCE_OFFSETS.size():
		if not TowerData.is_in_safe_zone(TowerData.entrance_position(slot)):
			failures.append("entrance slot %d spawns outside the Safe Zone" % slot)
	# Alquimista ids never reuse Castle NPC or clone ids.
	var alq_seen := {}
	for fl in range(1, 60):
		var aid := TowerData.alquimista_id(fl)
		if alq_seen.has(aid) or not TowerData.is_alquimista_id(aid):
			failures.append("Alquimista id for floor %d repeats or is not recognised" % fl)
		alq_seen[aid] = true
		if fl > 1 and (CastleLayout.is_castle_npc_id(aid) or aid >= CloneRules.CLONE_ID_BASE and aid < MobData.MOB_ID_BASE and aid < TowerData.ALQUIMISTA_FLOOR_ID_BASE):
			failures.append("Alquimista id %d collides with another pawn band" % aid)
	if TowerData.alquimista_id(1) != 1900000001:
		failures.append("Floor 1 Alquimista lost its original id")

	# Endless scaling past floor 20: bosses grow bigger, stronger, faster;
	# higher floors always pay more XP yet leveling always takes more clears.
	var check_floors := [1, 10, 20, 25, 40, 60]
	for i in range(check_floors.size() - 1):
		var fa: int = check_floors[i]
		var fb: int = check_floors[i + 1]
		if TowerData.enemy_hp("warrior", fb) <= TowerData.enemy_hp("warrior", fa):
			failures.append("enemy_hp did not increase from floor %d to %d" % [fa, fb])
		if TowerData.boss_hp("warrior", fb) <= TowerData.boss_hp("warrior", fa):
			failures.append("boss_hp did not increase from floor %d to %d" % [fa, fb])
		if TowerData.boss_strike(fb) <= TowerData.boss_strike(fa):
			failures.append("boss_strike did not increase from floor %d to %d" % [fa, fb])
		if TowerData.scale_mob_damage(40, fb, true) <= TowerData.scale_mob_damage(40, fa, true):
			failures.append("boss skill damage did not increase from floor %d to %d" % [fa, fb])
		if TowerData.floor_total_xp(fb) <= TowerData.floor_total_xp(fa):
			failures.append("floor_total_xp did not increase from floor %d to %d" % [fa, fb])
		if GoldRules.clear_gold(fb) <= GoldRules.clear_gold(fa):
			failures.append("clear_gold did not increase from floor %d to %d" % [fa, fb])
	if TowerData.scale_mob_damage(40, 10, true) <= TowerData.scale_mob_damage(40, 10, false):
		failures.append("boss skill damage must exceed trash mob skill damage")
	if TowerData.ascension_combat_mult(20) != 1.0 or TowerData.ascension_combat_mult(25) <= 1.0:
		failures.append("ascension_combat_mult must stay 1.0 through floor 20 and rise past 20")
	if TowerData.boss_strike_cooldown(40) >= TowerData.boss_strike_cooldown(10) \
			or TowerData.boss_strike_cooldown(10) >= TowerData.boss_strike_cooldown(1) \
			or TowerData.boss_strike_cooldown(999) < TowerData.BOSS_STRIKE_COOLDOWN_MIN - 0.001:
		failures.append("boss_strike_cooldown progression or minimum floor broke")
	if TowerData.boss_skill_interval(40) >= TowerData.boss_skill_interval(10) \
			or TowerData.boss_skill_interval(10) >= TowerData.boss_skill_interval(1) \
			or TowerData.boss_skill_interval(999) < TowerData.BOSS_SKILL_INTERVAL_MIN - 0.001:
		failures.append("boss_skill_interval progression or minimum floor broke")
	if not is_equal_approx(TowerData.boss_visual_scale(1), TowerData.BOSS_VISUAL):
		failures.append("floor 1 boss_visual_scale must stay at BOSS_VISUAL (1.5)")
	if TowerData.boss_visual_scale(25) <= TowerData.boss_visual_scale(10) \
			or TowerData.boss_visual_scale(10) <= TowerData.boss_visual_scale(1) \
			or TowerData.boss_visual_scale(200) > TowerData.BOSS_VISUAL_MAX + 0.001:
		failures.append("boss_visual_scale did not climb smoothly to BOSS_VISUAL_MAX (3.0)")
	if TowerData.mob_visual_scale("crypt_brute", 25, false) <= TowerData.mob_visual_scale("crypt_brute", 1, false):
		failures.append("Cycle 2 trash mob visual scale did not grow")
	for fl in range(10, 85):
		var xp_a := float(TowerData.floor_total_xp(fl))
		var xp_b := float(TowerData.floor_total_xp(fl + 1))
		if xp_b <= xp_a:
			failures.append("floor %d did not pay more XP than floor %d" % [fl + 1, fl])
			break
		if fl + 1 > LevelRules.MAX_LEVEL:
			continue
		var clears_a := float(LevelRules.xp_to_next(fl)) / xp_a
		var clears_b := float(LevelRules.xp_to_next(fl + 1)) / xp_b
		if clears_b <= clears_a:
			failures.append("leveling got easier from floor/level %d (%.2f clears) to %d (%.2f clears)" % [fl, clears_a, fl + 1, clears_b])
			break

	return {"pass": failures.is_empty(), "failures": failures}
