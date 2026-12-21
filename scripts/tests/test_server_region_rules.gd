extends RefCounted
## Unit tests for ServerRegionRules, SettingsStore server-region persistence,
## and 5-language locale parity for the staged game start UX.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Region catalog & Brazil live default
	var regions := ServerRegionRules.regions()
	if regions.size() < 3:
		failures.append("expected at least 3 regions (BR, NA, EU), got %d" % regions.size())
	if ServerRegionRules.default_region_id() != "br":
		failures.append("default region must be br, got %s" % ServerRegionRules.default_region_id())
	if not ServerRegionRules.is_online("br"):
		failures.append("br region must be online")
	if ServerRegionRules.is_online("na") or ServerRegionRules.is_online("eu"):
		failures.append("na and eu regions must be offline (Coming Soon) for now")

	# 2. Sanitization & host resolution
	if ServerRegionRules.sanitize_region_id("BR") != "br":
		failures.append("sanitize_region_id failed on uppercase BR")
	if ServerRegionRules.sanitize_region_id("na") != "br":
		failures.append("offline region na must fall back to default online region br")
	if ServerRegionRules.sanitize_region_id("unknown") != "br":
		failures.append("unknown region must fall back to br")
	if ServerRegionRules.host_for_region("br") != "play.liberether.com":
		failures.append("br host mismatch: %s" % ServerRegionRules.host_for_region("br"))
	if ServerRegionRules.host_for_region("eu", "custom.host") != "play.liberether.com":
		failures.append("offline region host should fall back to online default region host")

	# 3. SettingsStore persistence defaults & sanitization
	var def := SettingsStore.defaults()
	if str(def.get("server_region", "")) != "br":
		failures.append("SettingsStore default server_region must be br")
	if bool(def.get("server_region_confirmed", true)):
		failures.append("SettingsStore default server_region_confirmed must be false")

	var clean := SettingsStore.sanitize({"server_region": "eu", "server_region_confirmed": true})
	if str(clean.get("server_region", "")) != "br":
		failures.append("SettingsStore sanitize must coerce offline region eu to br")
	if not bool(clean.get("server_region_confirmed", false)):
		failures.append("SettingsStore sanitize dropped server_region_confirmed=true")

	# 4. Five-language Locale parity for Server Select + Staged Start UX
	var keys := ServerRegionRules.all_locale_keys()
	for extra in [
		"tab_map_short", "tab_rank_short", "btn_back", "btn_new_hero",
		"btn_full_skills", "btn_enter_world", "btn_create_hero",
		"new_hero_title", "new_hero_name_placeholder",
		"tab_overview", "tab_appearance", "hero_level_banner",
		"class_lore_paladin", "class_lore_warrior", "class_lore_assassin",
		"class_lore_archer", "class_lore_white_mage", "class_lore_black_mage",
	]:
		keys.append(str(extra))
	for code in Locale.CODES:
		for key in keys:
			var line := Locale.line(code, key)
			if line.is_empty():
				failures.append("%s missing start-UX locale key %s" % [code, key])
		var banner := Locale.line(code, "hero_level_banner")
		if not banner.contains("%d") or banner.count("%s") < 2:
			failures.append("%s hero_level_banner must format level, faction, and class" % code)

	return {"pass": failures.is_empty(), "failures": failures}
