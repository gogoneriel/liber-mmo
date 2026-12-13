extends RefCounted
## Unit tests for the build gate message the server sends and the menu reads.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# New clients get the server build; older ones keep the bare reason.
	var modern := ChangelogData.update_required_reason("20", "21")
	if modern != "update_required:21":
		failures.append("build 20 client should get the server build, got %s" % modern)
	if ChangelogData.update_required_reason("19", "21") != "update_required":
		failures.append("build 19 client must keep the bare update_required reason")
	if ChangelogData.update_required_reason("", "21") != "update_required":
		failures.append("a client without a build keeps the bare reason")
	if ChangelogData.update_required_server_build("update_required:21") != "21":
		failures.append("server build should parse out of the reason")
	if not ChangelogData.update_required_server_build("update_required").is_empty():
		failures.append("a bare reason has no server build")
	if not ChangelogData.update_required_server_build("tower_full").is_empty():
		failures.append("other reasons carry no server build")

	# The menu message has both lines in every language.
	for code in Locale.CODES:
		for key in ["update_builds", "update_builds_unknown"]:
			if Locale.line(code, key).is_empty():
				failures.append("%s is missing %s" % [code, key])
	if Locale.line("en", "update_builds") % ["20", "21"] != "Your game: Build 20 · Server: Build 21":
		failures.append("english build line is wrong")

	return {"pass": failures.is_empty(), "failures": failures}
