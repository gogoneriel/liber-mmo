extends RefCounted
## Unit tests for the post-auth cinematic intro & Netheriel (-1500) Chronicle:
## 6-spread data contract, custom illustration assets, illuminated drop-cap
## formatter, 5-language Locale parity, docs/design/vision.md canon preservation,
## SettingsStore per-wallet & global intro persistence, and AudioCues.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Spreads contract & custom artwork presence
	var spreads := IntroLoreData.spreads()
	if spreads.size() != 6:
		failures.append("expected 6 lore spreads, got %d" % spreads.size())
	var expected_romans := ["I", "II", "III", "IV", "V", "VI"]
	for i in mini(spreads.size(), expected_romans.size()):
		var s: Dictionary = spreads[i]
		if str(s.get("roman", "")) != expected_romans[i]:
			failures.append("spread %d roman is %s (expected %s)" % [i, str(s.get("roman", "")), expected_romans[i]])
		for field in ["id", "title_key", "subtitle_key", "body_key", "caption_key", "art_path", "fallback_kind"]:
			if str(s.get(field, "")).is_empty():
				failures.append("spread %d missing field %s" % [i, field])
		var art_path := str(s.get("art_path", ""))
		if not ResourceLoader.exists(art_path):
			failures.append("spread %d illustration missing at %s" % [i, art_path])
		var badges: Variant = s.get("badge_keys", [])
		if typeof(badges) != TYPE_ARRAY or (badges as Array).size() != 3:
			failures.append("spread %d must have 3 badge_keys" % i)

	if IntroLoreData.preload_paths().is_empty():
		failures.append("preload_paths should not be empty")

	# Illuminated drop-cap BBCode formatter check
	var bb := IntroLoreData.format_illuminated_bbcode("An age [test]\n• Arbone")
	if not bb.contains("[b]A[/b]") or not bb.contains("[lb]test[rb]") or not bb.contains("✦"):
		failures.append("format_illuminated_bbcode produced unexpected output: %s" % bb)

	# 2. Five-language Locale parity & -1500 Netheriel / Castle Magnolia canon
	var all_keys := IntroLoreData.all_locale_keys()
	for code in Locale.CODES:
		for key in all_keys:
			if Locale.line(code, key).is_empty():
				failures.append("%s missing intro/lore locale key %s" % [code, key])
		var counter := Locale.line(code, "intro_page_counter")
		if not counter.contains("%s") or counter.count("%d") < 2:
			failures.append("%s intro_page_counter does not format roman + page/total" % code)

		var s1 := Locale.line(code, "lore_s1_title") + " " + Locale.line(code, "lore_s1_sub") + " " + Locale.line(code, "lore_s1_body")
		if not s1.contains("-1500") or not s1.contains("Netheriel") or not s1.contains("Ether") or not s1.contains("Mythallar"):
			failures.append("%s spread 1 drops -1500, Netheriel, Ether, or Mythallar" % code)
		if not s1.to_lower().contains("gnom"):
			failures.append("%s spread 1 drops post-gnome-freedom era nod" % code)

		var s2 := Locale.line(code, "lore_s2_sub") + " " + Locale.line(code, "lore_s2_body")
		for faction in ["Arbone", "Uni", "Rocket"]:
			if not s2.contains(faction):
				failures.append("%s spread 2 missing canon faction %s" % [code, faction])
		if s2.contains("Arbor ") or s2.contains("Arbor,") or s2.contains("Arbor.") or s2.contains("Arbor("):
			failures.append("%s spread 2 uses non-canon name Arbor instead of Arbone" % code)

		var s3 := Locale.line(code, "lore_s3_title") + " " + Locale.line(code, "lore_s3_sub") + " " + Locale.line(code, "lore_s3_body") + " " + Locale.line(code, "lore_s3_b3")
		if not s3.contains("Magnolia") or not s3.contains("Mythallar"):
			failures.append("%s spread 3 drops Castle Magnolia or Prime Mythallar" % code)
		if s3.contains("48h") or s3.contains("48 "):
			failures.append("%s spread 3 still references 48h instead of weekly Sunday war" % code)

		var s4 := Locale.line(code, "lore_s4_sub") + " " + Locale.line(code, "lore_s4_body")
		if not s4.contains("Mythallar") or not s4.contains("Ether"):
			failures.append("%s spread 4 drops pre-Mythallar origin or Ether" % code)
		var s4_lower := s4.to_lower()
		if not (s4_lower.contains("mine") or s4_lower.contains("mina") or s4_lower.contains("minen")):
			failures.append("%s spread 4 drops the Lower Mines opening of the Infinity Tower" % code)

		var s5 := Locale.line(code, "lore_s5_title") + " " + Locale.line(code, "lore_s5_body")
		for cls in ["Paladin", "Warrior", "Assassin", "Archer", "White Mage", "Black Mage"]:
			if not s5.contains(cls):
				failures.append("%s spread 5 missing canon class %s" % [code, cls])
		if not s5.contains("Ether") or not s5.contains("Mythallar"):
			failures.append("%s spread 5 drops Ether or Mythallar" % code)

		var s6 := Locale.line(code, "lore_s6_title") + " " + Locale.line(code, "lore_s6_body")
		if not s6.contains("Netheriel") or not s6.contains("Magnolia"):
			failures.append("%s spread 6 drops Netheriel or Magnolia" % code)

	# 3. SettingsStore persistence & per-wallet sanitization
	var def := SettingsStore.defaults()
	if bool(def.get("intro_seen", true)):
		failures.append("default intro_seen must be false")
	if typeof(def.get("intro_seen_wallets")) != TYPE_ARRAY or not (def["intro_seen_wallets"] as Array).is_empty():
		failures.append("default intro_seen_wallets must be empty Array")

	var wallet_a := "0x1111111111111111111111111111111111111111"
	var wallet_b := "0x2222222222222222222222222222222222222222"
	if SettingsStore.has_seen_intro(def, "") or SettingsStore.has_seen_intro(def, wallet_a):
		failures.append("fresh defaults should report intro unseen")
	if IntroLoreData.CHRONICLE_REV.is_empty():
		failures.append("CHRONICLE_REV must name the current opening story")

	var patch_global := SettingsStore.mark_intro_seen_patch(def, "", IntroLoreData.CHRONICLE_REV)
	var after_global := SettingsStore.sanitize(patch_global)
	if not SettingsStore.has_seen_intro(after_global, "", IntroLoreData.CHRONICLE_REV):
		failures.append("global intro_seen patch did not mark offline intro seen")
	if SettingsStore.has_seen_intro(after_global, wallet_a, IntroLoreData.CHRONICLE_REV):
		failures.append("global intro_seen alone should not mark an unseen LiberWallet seen")
	if SettingsStore.has_seen_intro(after_global, "", "older-chronicle"):
		failures.append("a new chronicle rev must replay the opening for returning players")

	var patch_a := SettingsStore.mark_intro_seen_patch(after_global, wallet_a.to_upper(), IntroLoreData.CHRONICLE_REV)
	var after_a := SettingsStore.sanitize(patch_a)
	if not SettingsStore.has_seen_intro(after_a, wallet_a, IntroLoreData.CHRONICLE_REV):
		failures.append("wallet_a should be marked seen after mark_intro_seen_patch")
	if SettingsStore.has_seen_intro(after_a, wallet_b, IntroLoreData.CHRONICLE_REV):
		failures.append("wallet_b should still be unseen when only wallet_a saw intro")
	if SettingsStore.has_seen_intro(after_a, wallet_a, "older-chronicle"):
		failures.append("wallet_a must see a new chronicle rev even after the previous opening")

	var dirty := SettingsStore.sanitize({
		"intro_seen": true,
		"intro_seen_wallets": [wallet_a.to_upper(), wallet_a, "not-a-wallet", "", "0x123"],
	})
	var clean_wallets: Array = dirty["intro_seen_wallets"]
	if clean_wallets.size() != 1 or str(clean_wallets[0]) != wallet_a:
		failures.append("intro_seen_wallets sanitization failed: %s" % str(clean_wallets))

	# 4. AudioCues registration & menu soundtrack availability
	if str(AudioCues.path_for("intro_epic")) != "res://assets/audio/intro_epic.ogg":
		failures.append("intro_epic cue path mismatch: %s" % AudioCues.path_for("intro_epic"))
	if not AudioCues.loops("intro_epic"):
		failures.append("intro_epic should be marked looping")
	if str(AudioCues.path_for("page_turn")) != "res://assets/audio/page_turn.ogg":
		failures.append("page_turn cue path mismatch: %s" % AudioCues.path_for("page_turn"))
	if not ResourceLoader.exists(AudioCues.path_for("menu")):
		failures.append("menu soundtrack missing at %s" % AudioCues.path_for("menu"))

	# 5. Official LiberEther logo (red Ethereum diamond) must ship and load.
	if not ResourceLoader.exists(MenuTheme.LOGO_PATH):
		failures.append("official logo missing at %s" % MenuTheme.LOGO_PATH)
	elif MenuTheme.logo_texture() == null:
		failures.append("official logo failed to load")

	return {"pass": failures.is_empty(), "failures": failures}
