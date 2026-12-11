extends RefCounted
## Unit tests for ChangelogData release note parsing, build comparisons, and merge order.


static func run() -> Dictionary:
	var failures: Array[String] = []

	if not ChangelogData.is_newer_build("9", "10"):
		failures.append("expected 10 > 9")
	if ChangelogData.is_newer_build("10", "10"):
		failures.append("expected 10 not newer than 10")
	if ChangelogData.is_newer_build("10", "9"):
		failures.append("expected 9 not newer than 10")
	if ChangelogData.is_newer_build("10", ""):
		failures.append("empty remote build must not be newer")
	if not ChangelogData.is_newer_build("", "10"):
		failures.append("non-empty remote must be newer than empty local")

	# Built-in releases must include current Game.BUILD_ID and sort descending.
	var built := ChangelogData.merged_releases([], "pt-BR")
	if built.is_empty():
		failures.append("built-in releases must not be empty")
	else:
		var top: Dictionary = built[0]
		if str(top.get("build", "")) != "10":
			failures.append("expected top built-in build 10, got %s" % str(top.get("build", "")))
		if (top.get("highlights", []) as Array).is_empty():
			failures.append("build 10 must have highlights")

	# Remote newer build merges at index 0 and localizes cleanly.
	var remote := [
		{
			"build": "11",
			"date": "2026-12-12",
			"title": {"pt-BR": "Novo Mapa", "en": "New Map"},
			"summary": {"pt-BR": "Resumo", "en": "Summary"},
			"highlights": {"pt-BR": ["Item A"], "en": ["Item A EN"]},
		}
	]
	var merged_en := ChangelogData.merged_releases(remote, "en")
	if merged_en.size() != built.size() + 1:
		failures.append("expected merged size %d, got %d" % [built.size() + 1, merged_en.size()])
	elif str((merged_en[0] as Dictionary).get("build", "")) != "11":
		failures.append("expected build 11 sorted first")
	elif str((merged_en[0] as Dictionary).get("title", "")) != "New Map":
		failures.append("expected English title for build 11")

	# Fallback to EN when remote only ships pt-BR + en and user selected German.
	var merged_de := ChangelogData.merged_releases(remote, "de")
	if merged_de.is_empty() or str((merged_de[0] as Dictionary).get("title", "")) != "New Map":
		failures.append("expected EN fallback when DE missing on remote entry")

	# Built-in DE localization remains intact for build 10 even if remote omits DE.
	var remote_same := [
		{
			"build": "10",
			"date": "2026-12-11",
			"title": {"pt-BR": "PT", "en": "EN"},
			"highlights": {"pt-BR": ["a"], "en": ["b"]},
		}
	]
	var merged_keep_de := ChangelogData.merged_releases(remote_same, "de")
	if merged_keep_de.is_empty() or not str((merged_keep_de[0] as Dictionary).get("title", "")).contains("Turm"):
		failures.append("expected built-in DE localization preserved for build 10")

	return {
		"pass": failures.is_empty(),
		"failures": failures,
	}
