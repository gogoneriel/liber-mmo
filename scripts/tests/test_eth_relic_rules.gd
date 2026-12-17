extends RefCounted
## Verifies the ETH Relic system rules: Ethereum Knowledge quest costs, hardcore
## drop rates, the +10% per level stat curve, the +5 break line with SLETH
## protection, melting, and +7 elemental awakening.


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
			or not is_equal_approx(EthRelicRules.mp_multiplier(none), 1.0):
		failures.append("unequipped character receives non-zero ETH bonus")
	if EthRelicRules.scale_stat(100, none, false) != 100 or EthRelicRules.scale_damage(25, none, "fire") != 25:
		failures.append("unequipped stat/damage scaling changed baseline values")

	# +0..+20 stat curve
	var r0 := EthRelicRules.new_relic()
	if EthRelicRules.refine_level(r0) != 0 or not is_equal_approx(EthRelicRules.hp_multiplier(r0), 1.0):
		failures.append("+0 relic does not start at 1.0x HP")
	var r10 := {"refine": 10, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r10), 2.0) \
			or not is_equal_approx(EthRelicRules.mp_multiplier(r10), 2.0) \
			or not is_equal_approx(EthRelicRules.damage_multiplier(r10, ""), 2.0):
		failures.append("+10 relic does not give +100% HP, MP and ATK")
	var r20 := {"refine": 20, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r20), 3.0) \
			or not is_equal_approx(EthRelicRules.damage_multiplier(r20, ""), 3.0):
		failures.append("+20 relic does not give +200% HP and ATK")
	# Multiplicative: base plus level growth first, then the relic.
	if EthRelicRules.scale_stat(LevelRules.max_hp("warrior", 10), r10, false) != LevelRules.max_hp("warrior", 10) * 2:
		failures.append("relic HP is not (base + level growth) x (1 + 0.10 x refine)")
	if EthRelicRules.scale_damage(30, {"refine": 3, "element": ""}) != 39:
		failures.append("+3 relic does not scale ATK by 1.3")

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

	# Refine odds: +1..+4 safe, then 80, 50, 20, 10, 5 and a flat 1% to +20.
	var odds := {1: 1.0, 2: 1.0, 3: 1.0, 4: 1.0, 5: 0.80, 6: 0.50, 7: 0.20, 8: 0.10, 9: 0.05}
	for target in range(1, 21):
		var want: float = float(odds[target]) if odds.has(target) else 0.01
		if not is_equal_approx(EthRelicRules.refine_success_chance(target - 1), want):
			failures.append("+%d chance is not %.2f" % [target, want])
		var band_want := "safe" if target <= 4 else "break"
		if EthRelicRules.refine_band(target - 1) != band_want:
			failures.append("+%d is not in the %s band" % [target, band_want])
	if EthRelicRules.refine_band(20) != "max":
		failures.append("+20 is not max")

	# +1..+4 cannot fail, even on the worst roll.
	for lvl in range(0, 4):
		var sure := EthRelicRules.resolve_refine(EthRelicRules.new_relic(lvl), 0.999, false)
		if str(sure["outcome"]) != "success" or EthRelicRules.refine_level(sure["relic"]) != lvl + 1:
			failures.append("+%d -> +%d can fail" % [lvl, lvl + 1])

	# From +5 a failure destroys the item. There is no downgrade.
	var broke := EthRelicRules.resolve_refine(EthRelicRules.new_relic(4), 0.85, false)
	if str(broke["outcome"]) != "broken" or EthRelicRules.has_relic(broke["relic"]) or bool(broke["safeguard_used"]):
		failures.append("an unprotected failed +4 -> +5 did not destroy the relic")
	var got := EthRelicRules.resolve_refine(EthRelicRules.new_relic(4), 0.79, false)
	if str(got["outcome"]) != "success" or EthRelicRules.refine_level(got["relic"]) != 5 or not EthRelicRules.is_nft(got["relic"]):
		failures.append("+4 -> +5 at 79% did not succeed into an NFT")
	if EthRelicRules.is_nft(EthRelicRules.new_relic(4)) or not EthRelicRules.is_nft(EthRelicRules.new_relic(5)):
		failures.append("the NFT mark is not +5")
	var big := EthRelicRules.resolve_refine(EthRelicRules.new_relic(12, "ice"), 0.02, false)
	if str(big["outcome"]) != "broken":
		failures.append("an unprotected failed +12 -> +13 did not break")

	# Awakening at +7
	var wake := EthRelicRules.resolve_refine(EthRelicRules.new_relic(6), 0.1, false)
	if not bool(wake["awakened"]) or EthRelicRules.refine_level(wake["relic"]) != 7:
		failures.append("+6 -> +7 did not awaken")

	# SLETH protection: 1 SLETH; a failure keeps 80 inside and 20 to the stakers.
	var prot_fail := EthRelicRules.resolve_refine(EthRelicRules.new_relic(8, "ice"), 0.99, true)
	if str(prot_fail["outcome"]) != "protected" or EthRelicRules.refine_level(prot_fail["relic"]) != 8 \
			or not bool(prot_fail["safeguard_used"]) or EthRelicRules.stored_sleth(prot_fail["relic"]) != 80 \
			or int(prot_fail["to_pool"]) != 20:
		failures.append("a protected failure did not keep the level, store 80 and pay 20 to the stakers")
	var prot_win := EthRelicRules.resolve_refine(EthRelicRules.new_relic(8, "ice"), 0.01, true)
	if str(prot_win["outcome"]) != "success" or EthRelicRules.refine_level(prot_win["relic"]) != 9 \
			or EthRelicRules.stored_sleth(prot_win["relic"]) != 20 or int(prot_win["to_pool"]) != 80:
		failures.append("a protected success did not store 20 and pay 80 to the stakers")
	# SLETH adds up across attempts and survives a later unprotected win.
	var stacked := EthRelicRules.resolve_refine(prot_fail["relic"], 0.99, true)
	if EthRelicRules.stored_sleth(stacked["relic"]) != 160:
		failures.append("two protected failures did not store 160")
	var later := EthRelicRules.resolve_refine(stacked["relic"], 0.01, false)
	if EthRelicRules.stored_sleth(later["relic"]) != 160 or bool(later["safeguard_used"]):
		failures.append("an unprotected win lost the stored SLETH or spent SLETH")
	# Protection in the safe band is ignored: nothing is spent.
	var safe_flag := EthRelicRules.resolve_refine(EthRelicRules.new_relic(2), 0.5, true)
	if bool(safe_flag["safeguard_used"]) or int(safe_flag["to_pool"]) != 0 or EthRelicRules.stored_sleth(safe_flag["relic"]) != 0:
		failures.append("protection was charged in the safe band")
	# A broken relic sends the SLETH it held to the stakers.
	var held := EthRelicRules.new_relic(9, "", 240)
	var lost := EthRelicRules.resolve_refine(held, 0.99, false)
	if str(lost["outcome"]) != "broken" or int(lost["to_pool"]) != 240:
		failures.append("a broken relic did not pass its SLETH to the stakers")
	# Every protected attempt moves exactly 1 SLETH: nothing is created or lost.
	for roll in [0.0, 0.99]:
		var one := EthRelicRules.resolve_refine(EthRelicRules.new_relic(10), roll, true)
		if EthRelicRules.stored_sleth(one["relic"]) + int(one["to_pool"]) != 100:
			failures.append("a protected attempt did not move exactly 1 SLETH")

	# Melt: whole SLETH back, the part under 1 goes to the stakers.
	var melt_a := EthRelicRules.melt(EthRelicRules.new_relic(9, "", 340))
	if int(melt_a["sleth"]) != 3 or int(melt_a["to_pool"]) != 40:
		failures.append("melting 3.4 SLETH did not return 3 and pay 0.4 to the stakers")
	var melt_b := EthRelicRules.melt(EthRelicRules.new_relic(2))
	if int(melt_b["sleth"]) != 0 or int(melt_b["to_pool"]) != 0:
		failures.append("melting an empty relic returned SLETH")
	# The stored SLETH survives sanitizing, so saves and bags keep it.
	if EthRelicRules.stored_sleth(EthRelicRules.sanitize_relic(held)) != 240:
		failures.append("sanitize_relic dropped the stored SLETH")
	if EthRelicRules.new_relic(3).has("sleth"):
		failures.append("an empty relic carries a sleth key")

	# sLETH + USD formatting helpers
	if EthRelicRules.format_sleth(0) != "0" \
			or EthRelicRules.format_sleth(80) != "0.8" \
			or EthRelicRules.format_sleth(100) != "1" \
			or EthRelicRules.format_sleth(125) != "1.25":
		failures.append("format_sleth produced unexpected output")
	if EthRelicRules.format_sleth_usd(80, 0) != "0.8 sLETH" \
			or EthRelicRules.format_sleth_usd(80, 122) != "0.8 sLETH (~$0.98)" \
			or EthRelicRules.format_sleth_usd(100, 150) != "1 sLETH (~$1.50)" \
			or EthRelicRules.format_sleth_usd(0, 122) != "0 sLETH":
		failures.append("format_sleth_usd produced unexpected output")

	return {"pass": failures.is_empty(), "failures": failures}
