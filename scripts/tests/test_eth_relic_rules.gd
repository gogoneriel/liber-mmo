extends RefCounted
## Verifies the ETH Relic system rules: Ethereum Knowledge quest costs, hardcore
## drop rates, the +1% per level HP/MP/ATK/DEF curve, the +5 break line with
## SLETH protection, melting, +7 elemental awakening (Fire/Water/Air/Earth),
## legacy element migration, counter cycle, refine% attack/buff procs, and
## paraelemental combos.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Quest & timing constants
	if EthRelicRules.SHARDS_TO_FORGE != 10 or EthRelicRules.FORGE_GOLD != 20:
		failures.append("Ethereum Knowledge quest is not 10 shards + 20 gold")
	if EthRelicRules.MAX_REFINE != 20 or EthRelicRules.ELEMENTAL_MIN_REFINE != 7:
		failures.append("ETH Relic refine max is not 20 or elemental unlock is not +7")
	if not is_equal_approx(EthRelicRules.MARK_WINDOW, 2.0) \
			or not is_equal_approx(EthRelicRules.COMBO_TIME, 3.0) \
			or not is_equal_approx(EthRelicRules.COMBO_IMMUNE, 8.0) \
			or not is_equal_approx(EthRelicRules.BUFF_TIME, 5.0) \
			or not is_equal_approx(EthRelicRules.COMBAT_WINDOW, 10.0):
		failures.append("elemental timing constants do not match 2/3/8/5/10 s")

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

	# Unequipped baseline MUST be 1.0x
	var none := {}
	if EthRelicRules.has_relic(none):
		failures.append("empty dict is treated as an equipped relic")
	if not is_equal_approx(EthRelicRules.damage_multiplier(none, "fire"), 1.0) \
			or not is_equal_approx(EthRelicRules.hp_multiplier(none), 1.0) \
			or not is_equal_approx(EthRelicRules.mp_multiplier(none), 1.0) \
			or not is_equal_approx(EthRelicRules.def_multiplier(none), 1.0):
		failures.append("unequipped character receives non-zero ETH bonus")
	if EthRelicRules.scale_stat(100, none, false) != 100 \
			or EthRelicRules.scale_damage(25, none, "fire") != 25 \
			or EthRelicRules.scale_def(40, none) != 40:
		failures.append("unequipped stat/damage/def scaling changed baseline values")

	# +0..+20 stat curve: +1% HP, MP, ATK, DEF per refine level (+20% at +20).
	var r0 := EthRelicRules.new_relic()
	if EthRelicRules.refine_level(r0) != 0 or not is_equal_approx(EthRelicRules.hp_multiplier(r0), 1.0):
		failures.append("+0 relic does not start at 1.0x HP")
	var r10 := {"refine": 10, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r10), 1.10) \
			or not is_equal_approx(EthRelicRules.mp_multiplier(r10), 1.10) \
			or not is_equal_approx(EthRelicRules.damage_multiplier(r10, ""), 1.10) \
			or not is_equal_approx(EthRelicRules.def_multiplier(r10), 1.10):
		failures.append("+10 relic does not give +10% HP, MP, ATK and DEF")
	var r20 := {"refine": 20, "element": ""}
	if not is_equal_approx(EthRelicRules.hp_multiplier(r20), 1.20) \
			or not is_equal_approx(EthRelicRules.mp_multiplier(r20), 1.20) \
			or not is_equal_approx(EthRelicRules.damage_multiplier(r20, ""), 1.20) \
			or not is_equal_approx(EthRelicRules.def_multiplier(r20), 1.20):
		failures.append("+20 relic does not give +20% HP, MP, ATK and DEF")
	if EthRelicRules.scale_stat(200, r10, false) != 220:
		failures.append("relic HP scaling is not base x (1 + 0.01 x refine)")
	if EthRelicRules.scale_damage(100, {"refine": 7, "element": "fire"}, "") != 107:
		failures.append("+7 fire relic should not add flat elemental damage bonus (expected 107)")
	if EthRelicRules.scale_def(100, r20) != 120:
		failures.append("+20 relic does not scale DEF by 1.20")

	# Legacy element migration inside sanitize_relic and migrate_element
	if EthRelicRules.migrate_element("ice") != "water" \
			or EthRelicRules.migrate_element("lightning") != "air" \
			or EthRelicRules.migrate_element("ether") != "earth" \
			or EthRelicRules.migrate_element("fire") != "fire":
		failures.append("legacy element migration map failed")
	if EthRelicRules.relic_element(EthRelicRules.sanitize_relic({"refine": 9, "element": "ice"})) != "water" \
			or EthRelicRules.relic_element(EthRelicRules.sanitize_relic({"refine": 9, "element": "lightning"})) != "air" \
			or EthRelicRules.relic_element(EthRelicRules.sanitize_relic({"refine": 9, "element": "ether"})) != "earth":
		failures.append("sanitize_relic did not migrate legacy saved elements")

	# Elemental awakening & +25% floor weakness bonus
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
	if not is_equal_approx(base_dmg, 1.07):
		failures.append("+7 fire relic base multiplier is not 1.07")
	if not is_equal_approx(weak_dmg, 1.07 + EthRelicRules.FLOOR_WEAKNESS_BONUS):
		failures.append("matching floor elemental weakness did not apply exact +25% bonus")
	if EthRelicRules.element_tier(12) != 2 \
			or EthRelicRules.element_tier(16) != 3 \
			or EthRelicRules.element_tier(20) != 4:
		failures.append("element tiers at +12/+16/+20 do not match 2/3/4")

	# Counter cycle: Water beats Fire, Fire beats Air, Air beats Earth, Earth beats Water.
	if EthRelicRules.counter_of("fire") != "water" \
			or EthRelicRules.counter_of("air") != "fire" \
			or EthRelicRules.counter_of("earth") != "air" \
			or EthRelicRules.counter_of("water") != "earth" \
			or EthRelicRules.counter_of("") != "":
		failures.append("counter_of cycle does not match Water>Fire>Air>Earth>Water")
	# Floor specs derive weakness from element via counter_of.
	var f6 := TowerFloors.spec(6)
	if str(f6.get("element", "")).is_empty() \
			or str(f6.get("weakness", "")) != EthRelicRules.counter_of(str(f6.get("element", ""))):
		failures.append("TowerFloors floor 6 weakness is not derived from counter_of(element)")

	# Proc chance = refine%, attack proc spec & buff spec
	if not is_equal_approx(EthRelicRules.proc_chance({"refine": 6, "element": "fire"}), 0.0):
		failures.append("sub-+7 relic should have 0 proc chance")
	if not is_equal_approx(EthRelicRules.proc_chance({"refine": 7, "element": "fire"}), 0.07) \
			or not is_equal_approx(EthRelicRules.proc_chance({"refine": 20, "element": "water"}), 0.20):
		failures.append("proc_chance must equal refine level as a percent")
	for el in EthRelicRules.ELEMENTS:
		var ap := EthRelicRules.attack_proc_spec({"refine": 15, "element": el})
		if str(ap.get("element", "")) != el \
				or not is_equal_approx(float(ap.get("chance", 0.0)), 0.15) \
				or not is_equal_approx(float(ap.get("damage_ratio", 0.0)), 0.50):
			failures.append("element %s has invalid attack_proc_spec" % el)
		var bp := EthRelicRules.buff_spec({"refine": 15, "element": el})
		var want_val := 0.225 if el == "air" else 0.15
		if str(bp.get("element", "")) != el \
				or not is_equal_approx(float(bp.get("chance", 0.0)), 0.15) \
				or not is_equal_approx(float(bp.get("value", 0.0)), want_val) \
				or not is_equal_approx(float(bp.get("duration", 0.0)), 5.0) \
				or str(bp.get("status", "")) != "eth_" + el:
			failures.append("element %s has invalid buff_spec" % el)
	var air20 := EthRelicRules.buff_spec({"refine": 20, "element": "air"})
	if not is_equal_approx(float(air20.get("chance", 0.0)), 0.20) \
			or not is_equal_approx(float(air20.get("value", 0.0)), 0.30):
		failures.append("air +20 buff_spec must be 20% chance and 30% cooldown/speed value")

	# Paraelemental combos (order-independent, opposites & duplicates return {})
	var c_ice := EthRelicRules.combo_for("air", "water")
	var c_ice_rev := EthRelicRules.combo_for("water", "air")
	if str(c_ice.get("combo", "")) != "ice" or str(c_ice_rev.get("combo", "")) != "ice" \
			or not is_equal_approx(float(c_ice.get("immune", 0.0)), 8.0):
		failures.append("air + water did not form ice combo")
	var c_ooze := EthRelicRules.combo_for("water", "earth")
	if str(c_ooze.get("combo", "")) != "ooze" or not is_equal_approx(float(c_ooze.get("slow", 0.0)), 0.50):
		failures.append("water + earth did not form ooze combo with 50% slow")
	var c_magma := EthRelicRules.combo_for("earth", "fire")
	if str(c_magma.get("combo", "")) != "magma":
		failures.append("earth + fire did not form magma combo")
	var c_ash := EthRelicRules.combo_for("fire", "air")
	if str(c_ash.get("combo", "")) != "ash":
		failures.append("fire + air did not form ash combo")
	if not EthRelicRules.combo_for("fire", "water").is_empty() \
			or not EthRelicRules.combo_for("air", "earth").is_empty():
		failures.append("opposite elements must not form a combo")
	for el in EthRelicRules.ELEMENTS:
		if not EthRelicRules.combo_for(el, el).is_empty():
			failures.append("same element twice (%s) must not form a combo" % el)
	if not is_equal_approx(EthRelicRules.combo_duration(float(c_ice.get("duration", 3.0)), false), 3.0) \
			or not is_equal_approx(EthRelicRules.combo_duration(float(c_ice.get("duration", 3.0)), true), 1.5):
		failures.append("combo_duration must be 3.0 s normal and 1.5 s boss")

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
	var big := EthRelicRules.resolve_refine(EthRelicRules.new_relic(12, "water"), 0.02, false)
	if str(big["outcome"]) != "broken":
		failures.append("an unprotected failed +12 -> +13 did not break")

	# Awakening at +7
	var wake := EthRelicRules.resolve_refine(EthRelicRules.new_relic(6), 0.1, false)
	if not bool(wake["awakened"]) or EthRelicRules.refine_level(wake["relic"]) != 7:
		failures.append("+6 -> +7 did not awaken")

	# SLETH protection: 1 SLETH; a failure keeps 80 inside and 20 to the stakers.
	var prot_fail := EthRelicRules.resolve_refine(EthRelicRules.new_relic(8, "water"), 0.99, true)
	if str(prot_fail["outcome"]) != "protected" or EthRelicRules.refine_level(prot_fail["relic"]) != 8 \
			or not bool(prot_fail["safeguard_used"]) or EthRelicRules.stored_sleth(prot_fail["relic"]) != 80 \
			or int(prot_fail["to_pool"]) != 20:
		failures.append("a protected failure did not keep the level, store 80 and pay 20 to the stakers")
	var prot_win := EthRelicRules.resolve_refine(EthRelicRules.new_relic(8, "water"), 0.01, true)
	if str(prot_win["outcome"]) != "success" or EthRelicRules.refine_level(prot_win["relic"]) != 9 \
			or EthRelicRules.stored_sleth(prot_win["relic"]) != 20 or int(prot_win["to_pool"]) != 80:
		failures.append("a protected success did not store 20 and pay 80 to the stakers")
	var stacked := EthRelicRules.resolve_refine(prot_fail["relic"], 0.99, true)
	if EthRelicRules.stored_sleth(stacked["relic"]) != 160:
		failures.append("two protected failures did not store 160")
	var later := EthRelicRules.resolve_refine(stacked["relic"], 0.01, false)
	if EthRelicRules.stored_sleth(later["relic"]) != 160 or bool(later["safeguard_used"]):
		failures.append("an unprotected win lost the stored SLETH or spent SLETH")
	var safe_flag := EthRelicRules.resolve_refine(EthRelicRules.new_relic(2), 0.5, true)
	if bool(safe_flag["safeguard_used"]) or int(safe_flag["to_pool"]) != 0 or EthRelicRules.stored_sleth(safe_flag["relic"]) != 0:
		failures.append("protection was charged in the safe band")
	var held := EthRelicRules.new_relic(9, "", 240)
	var lost := EthRelicRules.resolve_refine(held, 0.99, false)
	if str(lost["outcome"]) != "broken" or int(lost["to_pool"]) != 240:
		failures.append("a broken relic did not pass its SLETH to the stakers")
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
