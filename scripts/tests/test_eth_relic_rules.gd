extends RefCounted
## Verifies the ETH Relic system rules: Ethereum Knowledge quest costs, hardcore
## rare shard drop rates, +0..+20 stat scaling, safe/downgrade/break refine
## bands with SLETH Safeguard protection, and +7 elemental awakening.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Quest constants
	if EthRelicRules.SHARDS_TO_FORGE != 10 or EthRelicRules.FORGE_GOLD != 20:
		failures.append("Ethereum Knowledge quest is not 10 shards + 20 gold")
	if EthRelicRules.MAX_REFINE != 20 or EthRelicRules.ELEMENTAL_MIN_REFINE != 7:
		failures.append("ETH Relic refine max is not 20 or elemental unlock is not +7")

	# Drop table: steps 1, 1, 2, 2, 3, 3 ... added up, capped at 100%.
	var expected_pct := [1, 2, 4, 6, 9, 12, 16, 20, 25, 30, 36, 42, 49, 56, 64, 72, 81, 90, 100]
	for i in expected_pct.size():
		if EthRelicRules.shard_drop_percent(i + 1) != int(expected_pct[i]):
			failures.append("floor %d trash drop is not %d%%" % [i + 1, int(expected_pct[i])])
	if not is_equal_approx(EthRelicRules.shard_drop_chance(4, false), 0.06):
		failures.append("floor 4 trash drop chance is not 6%")
	if not is_equal_approx(EthRelicRules.shard_drop_chance(19, false), 1.0) \
			or not is_equal_approx(EthRelicRules.shard_drop_chance(20, false), 1.0) \
			or not is_equal_approx(EthRelicRules.shard_drop_chance(500, false), 1.0):
		failures.append("trash drop chance does not stop at 100% from floor 19")
	if not is_equal_approx(EthRelicRules.shard_drop_chance(1, true), 0.02) \
			or not is_equal_approx(EthRelicRules.shard_drop_chance(10, true), 0.60):
		failures.append("the boss does not roll double the trash chance")
	if not is_equal_approx(EthRelicRules.shard_drop_chance(14, true), 1.0) \
			or not is_equal_approx(EthRelicRules.shard_drop_chance(15, true), 1.0):
		failures.append("the boss does not cap at 100% from floor 14")

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var drops := 0
	for _i in 2000:
		drops += EthRelicRules.roll_shard_drop(rng, 4, false)
	if drops < 80 or drops > 170:
		failures.append("2000 floor-4 rolls at 6%% produced out-of-range %d drops" % drops)
	if EthRelicRules.roll_shard_drop(rng, 19, false) != 1:
		failures.append("a 100% roll did not drop")

	# Unequipped baseline MUST be 1.0x (keeps M2/M3 scenarios bit-exact)
	var none := {}
	if EthRelicRules.has_relic(none):
		failures.append("empty dict is treated as an equipped relic")
	if not is_equal_approx(EthRelicRules.damage_multiplier(none, "fire"), 1.0) \
			or not is_equal_approx(EthRelicRules.hp_multiplier(none), 1.0) \
			or not is_equal_approx(EthRelicRules.crit_bonus(none), 0.0):
		failures.append("unequipped character receives non-zero ETH bonus")
	if EthRelicRules.scale_stat(100, none, false) != 100 or EthRelicRules.scale_damage(25, none, "fire") != 25:
		failures.append("unequipped stat/damage scaling changed baseline values")

	# +0..+20 stat curve
	var r0 := EthRelicRules.new_relic()
	if EthRelicRules.refine_level(r0) != 0 or not is_equal_approx(EthRelicRules.hp_multiplier(r0), 1.0):
		failures.append("+0 relic does not start at 1.0x HP")
	var r10 := {"refine": 10, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r10), 1.30) \
			or not is_equal_approx(EthRelicRules.crit_bonus(r10), 0.05):
		failures.append("+10 relic does not give +30% HP and +5% crit")
	var r20 := {"refine": 20, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r20), 1.60) \
			or not is_equal_approx(EthRelicRules.damage_multiplier(r20, ""), 1.60) \
			or not is_equal_approx(EthRelicRules.crit_bonus(r20), 0.10):
		failures.append("+20 relic does not give +60% HP/DMG and +10% crit")

	# Elemental awakening & floor weakness bonus
	var r6 := {"refine": 6, "element": "fire"}
	var clean6 := EthRelicRules.sanitize_relic(r6)
	if not str(clean6.get("element", "")).is_empty():
		failures.append("sanitize_relic allowed element below +7")
	if EthRelicRules.can_awaken_element(clean6):
		failures.append("+6 relic can awaken element")
	var r7_fire := EthRelicRules.sanitize_relic({"refine": 7, "element": "fire"})
	if not EthRelicRules.is_elemental(r7_fire) or EthRelicRules.element_tier(7) != 1:
		failures.append("+7 fire relic did not reach elemental tier 1")
	var base_dmg := EthRelicRules.damage_multiplier(r7_fire, "")
	var weak_dmg := EthRelicRules.damage_multiplier(r7_fire, "fire")
	if weak_dmg <= base_dmg:
		failures.append("matching floor elemental weakness did not increase damage")
	if EthRelicRules.element_tier(12) != 2 \
			or EthRelicRules.element_tier(16) != 3 \
			or EthRelicRules.element_tier(20) != 4:
		failures.append("element tiers at +12/+16/+20 do not match 2/3/4")
	for el in EthRelicRules.ELEMENTS:
		var proc := EthRelicRules.element_proc_spec({"refine": 12, "element": el})
		if str(proc.get("element", "")) != el or float(proc.get("chance", 0.0)) <= 0.0:
			failures.append("element %s has invalid proc spec" % el)

	# Refine bands: safe (+0..+2 -> +1..+3), downgrade (+3..+8 -> +4..+9), break (+9..+19 -> +10..+20 at 1%)
	for lvl in range(0, 3):
		if EthRelicRules.refine_band(lvl) != "safe" or not is_equal_approx(EthRelicRules.refine_success_chance(lvl), 1.0):
			failures.append("+%d -> +%d is not 100%% safe" % [lvl, lvl + 1])
	var expected_downgrade := {3: 0.70, 4: 0.55, 5: 0.40, 6: 0.25, 7: 0.12, 8: 0.05}
	for lvl in range(3, 9):
		if EthRelicRules.refine_band(lvl) != "downgrade":
			failures.append("+%d -> +%d is not downgrade band" % [lvl, lvl + 1])
		if not is_equal_approx(EthRelicRules.refine_success_chance(lvl), float(expected_downgrade[lvl])):
			failures.append("+%d -> +%d chance is not %.2f" % [lvl, lvl + 1, float(expected_downgrade[lvl])])
	for lvl in range(9, 20):
		if EthRelicRules.refine_band(lvl) != "break":
			failures.append("+%d -> +%d is not break band" % [lvl, lvl + 1])
		if not is_equal_approx(EthRelicRules.refine_success_chance(lvl), 0.01):
			failures.append("+%d -> +%d chance is not 1%%" % [lvl, lvl + 1])

	# Resolve refine outcomes deterministically
	var ok_res := EthRelicRules.resolve_refine(EthRelicRules.new_relic(2), 0.99, false)
	if str(ok_res["outcome"]) != "success" or EthRelicRules.refine_level(ok_res["relic"]) != 3:
		failures.append("+2 -> +3 did not succeed at 100%")

	var down_res := EthRelicRules.resolve_refine(EthRelicRules.new_relic(8, "fire"), 0.99, false)
	if str(down_res["outcome"]) != "downgrade" or EthRelicRules.refine_level(down_res["relic"]) != 7:
		failures.append("failed +8 -> +9 refine did not downgrade to +7")

	var break_10 := EthRelicRules.resolve_refine(EthRelicRules.new_relic(9, "ice"), 0.02, false)
	if str(break_10["outcome"]) != "broken" or EthRelicRules.has_relic(break_10["relic"]):
		failures.append("unprotected failed +9 -> +10 refine (roll 2% vs 1%) did not break")

	var pass_10 := EthRelicRules.resolve_refine(EthRelicRules.new_relic(9, "ice"), 0.005, false)
	if str(pass_10["outcome"]) != "success" or EthRelicRules.refine_level(pass_10["relic"]) != 10:
		failures.append("+9 -> +10 refine with roll 0.5% did not succeed")

	var safe_res := EthRelicRules.resolve_refine(EthRelicRules.new_relic(15, "ice"), 0.99, true)
	if str(safe_res["outcome"]) != "protected" or EthRelicRules.refine_level(safe_res["relic"]) != 15 \
			or not bool(safe_res["safeguard_used"]):
		failures.append("SLETH Safeguard did not preserve +15 with 0 downgrade on fail")

	var safe_pass := EthRelicRules.resolve_refine(EthRelicRules.new_relic(15, "ice"), 0.005, true)
	if str(safe_pass["outcome"]) != "success" or EthRelicRules.refine_level(safe_pass["relic"]) != 16:
		failures.append("successful protected +15 -> +16 refine did not advance to +16")

	return {"pass": failures.is_empty(), "failures": failures}
