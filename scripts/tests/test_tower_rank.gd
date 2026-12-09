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

	return {"pass": failures.is_empty(), "failures": failures}
