extends RefCounted
## Highest-floor user ranking for Torre Infinita.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var board := {}

	if TowerRank.record(board, "  ", 3, "paladin", 1, false):
		failures.append("blank name was recorded")
	if TowerRank.record(board, "Alice", 0, "paladin", 1, false):
		failures.append("floor 0 was recorded")

	if not TowerRank.record(board, "Alice", 3, "paladin", 1, false):
		failures.append("first valid record was ignored")
	if TowerRank.record(board, "alice", 2, "warrior", 1, false):
		failures.append("lower floor overwrote a player's higher record")
	if not TowerRank.record(board, "Alice", 5, "white_mage", 6, true):
		failures.append("higher floor did not update the player's record")

	TowerRank.record(board, "Bob", 5, "warrior", 4, false)
	TowerRank.record(board, "Cara", 8, "archer", 6, true)

	var entries := TowerRank.sorted_entries(board)
	if entries.size() != 3:
		failures.append("expected 3 unique players in ranking, got %d" % entries.size())
	else:
		if str(entries[0]["name"]) != "Cara" or int(entries[0]["floor"]) != 8:
			failures.append("#1 is not Cara on floor 8")
		if str(entries[1]["name"]) != "Alice" or not bool(entries[1]["perfect_party"]):
			failures.append("#2 did not break floor-5 tie in favor of Perfect Party")
		if str(entries[2]["name"]) != "Bob" or int(entries[2]["floor"]) != 5:
			failures.append("#3 is not Bob on floor 5")

	var other := {}
	TowerRank.record(other, "Bob", 9, "warrior", 6, false)
	if not TowerRank.merge(board, TowerRank.sorted_entries(other)):
		failures.append("merge did not accept Bob's higher floor 9")
	var after := TowerRank.sorted_entries(board)
	if str(after[0]["name"]) != "Bob" or int(after[0]["floor"]) != 9:
		failures.append("Bob did not move to #1 after merge")

	# PvP entries carry a flag, outrank a PvE tie, and survive a merge.
	var pvp_board := {}
	TowerRank.record(pvp_board, "Dina", 6, "archer", 1, false, false)
	TowerRank.record(pvp_board, "Edu", 6, "warrior", 1, false, true)
	var pvp_sorted := TowerRank.sorted_entries(pvp_board)
	if str(pvp_sorted[0]["name"]) != "Edu" or not bool(pvp_sorted[0]["pvp"]):
		failures.append("a PvP entry does not win a same-floor tie")
	if bool(pvp_sorted[1]["pvp"]):
		failures.append("a PvE entry carries the PvP flag")
	if TowerRank.record(pvp_board, "Dina", 6, "archer", 1, false, false):
		failures.append("an identical PvE record was accepted twice")
	if not TowerRank.record(pvp_board, "Dina", 6, "archer", 1, false, true):
		failures.append("a PvP clear of the same floor did not upgrade a PvE record")
	var carried := {}
	TowerRank.merge(carried, TowerRank.sorted_entries(pvp_board))
	if not bool((carried["edu"] as Dictionary)["pvp"]):
		failures.append("merge dropped the PvP flag")

	return {"pass": failures.is_empty(), "failures": failures}
