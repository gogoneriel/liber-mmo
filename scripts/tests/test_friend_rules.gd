extends RefCounted
## Friend list: mutual request that can be accepted later, caps, and whisper parsing.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var books := {}

	var self_req := FriendRules.request(books, "a", "a", "Ana", "aethor", "paladin", "Ana", "aethor", "paladin")
	if bool(self_req["ok"]) or str(self_req["error"]) != "friend_self":
		failures.append("adding yourself must fail with friend_self")

	var unknown := FriendRules.resolve_name([], "Ana")
	if bool(unknown["ok"]) or str(unknown["error"]) != "friend_unknown":
		failures.append("an unknown name must fail with friend_unknown")
	var amb := FriendRules.resolve_name([
		{"key": "a", "name": "Ana", "nation": "aethor", "class": "paladin"},
		{"key": "b", "name": "ana", "nation": "uni", "class": "archer"},
	], "Ana")
	if bool(amb["ok"]) or str(amb["error"]) != "friend_ambiguous":
		failures.append("two characters with the same name must be friend_ambiguous")
	var one := FriendRules.resolve_name([
		{"key": "b", "name": "Bia", "nation": "drakhar", "class": "warrior"},
	], "bia")
	if not bool(one["ok"]) or str((one["profile"] as Dictionary).get("key", "")) != "b":
		failures.append("a unique name resolves case-insensitively")

	var sent := FriendRules.request(books, "a", "b", "Ana", "aethor", "paladin", "Bia", "uni", "archer")
	if not bool(sent["ok"]):
		failures.append("a cross-nation request should succeed: %s" % str(sent["error"]))
	books = sent["books"]
	var again := FriendRules.request(books, "a", "b", "Ana", "aethor", "paladin", "Bia", "uni", "archer")
	if bool(again["ok"]) or str(again["error"]) != "friend_pending":
		failures.append("a duplicate request must be friend_pending")

	# The target accepts later. Nothing here requires them to be online.
	var acc := FriendRules.accept(books, "b", "a", "Bia", "uni", "archer")
	if not bool(acc["ok"]):
		failures.append("accept should succeed while the requester is away")
	books = acc["books"]
	if not FriendRules.are_friends(books, "a", "b") or not FriendRules.are_friends(books, "b", "a"):
		failures.append("accept must make the friendship mutual")
	var dup_friend := FriendRules.request(books, "a", "b", "Ana", "aethor", "paladin", "Bia", "uni", "archer")
	if bool(dup_friend["ok"]) or str(dup_friend["error"]) != "friend_exists":
		failures.append("an existing friend must be friend_exists")

	var gone := FriendRules.remove(books, "a", "b")
	books = gone["books"]
	if FriendRules.are_friends(books, "a", "b") or FriendRules.are_friends(books, "b", "a"):
		failures.append("remove must drop both sides")

	var sent2 := FriendRules.request(books, "a", "b", "Ana", "aethor", "paladin", "Bia", "uni", "archer")
	books = sent2["books"]
	var declined := FriendRules.decline(books, "b", "a")
	books = declined["books"]
	if books.has("a") or books.has("b"):
		failures.append("decline must clear the pending request on both sides")

	books = {}
	for i in FriendRules.MAX_PENDING:
		var key := "o%d" % i
		var req := FriendRules.request(books, "a", key, "Ana", "aethor", "paladin", "N%d" % i, "drakhar", "warrior")
		if not bool(req["ok"]):
			failures.append("outgoing %d should fit under the cap" % i)
			break
		books = req["books"]
	var overflow := FriendRules.request(books, "a", "over", "Ana", "aethor", "paladin", "Over", "uni", "mage")
	if bool(overflow["ok"]) or str(overflow["error"]) != "friend_outbox_full":
		failures.append("the 11th outgoing request must be friend_outbox_full")

	books = {}
	for i in FriendRules.MAX_PENDING:
		var key := "i%d" % i
		var req := FriendRules.request(books, key, "b", "N%d" % i, "aethor", "paladin", "Bia", "uni", "archer")
		if not bool(req["ok"]):
			failures.append("incoming %d should fit under the cap" % i)
			break
		books = req["books"]
	var inbox := FriendRules.request(books, "extra", "b", "Extra", "drakhar", "warrior", "Bia", "uni", "archer")
	if bool(inbox["ok"]) or str(inbox["error"]) != "friend_inbox_full":
		failures.append("the 11th incoming request must be friend_inbox_full")

	books = {}
	for i in FriendRules.MAX_FRIENDS:
		var key := "f%d" % i
		var req := FriendRules.request(books, "a", key, "Ana", "aethor", "paladin", "N%d" % i, "uni", "archer")
		books = req["books"]
		var ok := FriendRules.accept(books, key, "a", "N%d" % i, "uni", "archer")
		if not bool(ok["ok"]):
			failures.append("friend %d should be accepted" % i)
			break
		books = ok["books"]
	var full := FriendRules.request(books, "a", "z", "Ana", "aethor", "paladin", "Zed", "drakhar", "warrior")
	if bool(full["ok"]) or str(full["error"]) != "friend_full":
		failures.append("the 51st friend must be friend_full")

	var whisper_friends: Array = [
		{"key": "a", "name": "Ana"},
		{"key": "am", "name": "Ana Maria"},
	]
	var long := FriendRules.split_whisper("Ana Maria ola", whisper_friends)
	if not bool(long["ok"]) or str(long["key"]) != "am" or str(long["message"]) != "ola":
		failures.append("the longest friend name must win the whisper prefix")
	var short := FriendRules.split_whisper("Ana ola", whisper_friends)
	if not bool(short["ok"]) or str(short["key"]) != "a" or str(short["message"]) != "ola":
		failures.append("a shorter friend name still matches when it is the whole prefix")
	var miss := FriendRules.split_whisper("Bia ola", whisper_friends)
	if bool(miss["ok"]) or str(miss["error"]) != "friend_unknown":
		failures.append("a whisper to a non-friend must be friend_unknown")
	var empty := FriendRules.split_whisper("Ana", whisper_friends)
	if bool(empty["ok"]) or str(empty["error"]) != "whisper_empty":
		failures.append("a whisper with no message must be whisper_empty")

	# Block list: clears mutual friendship & pending requests, blocks future requests, persists after sanitize
	books = {}
	var r_blk := FriendRules.request(books, "a", "b", "Ana", "aethor", "paladin", "Bia", "uni", "archer")
	books = r_blk["books"]
	books = FriendRules.accept(books, "b", "a", "Bia", "uni", "archer")["books"]
	var blocked := FriendRules.block(books, "a", "b", "Bia", "uni", "archer")
	if not bool(blocked["ok"]):
		failures.append("block should succeed")
	books = blocked["books"]
	if FriendRules.are_friends(books, "a", "b") or FriendRules.are_friends(books, "b", "a"):
		failures.append("block must remove mutual friendship")
	if not FriendRules.is_blocked(books, "a", "b") or not FriendRules.either_blocked(books, "b", "a"):
		failures.append("block status must be detected symmetrically via either_blocked")
	var req_blocked := FriendRules.request(books, "b", "a", "Bia", "uni", "archer", "Ana", "aethor", "paladin")
	if bool(req_blocked["ok"]) or str(req_blocked["error"]) != "friend_blocked":
		failures.append("a blocked player cannot send a friend request")
	var unblk := FriendRules.unblock(books, "a", "b")
	books = unblk["books"]
	if FriendRules.either_blocked(books, "a", "b"):
		failures.append("unblock must clear the block entry")
	var after_unblk := FriendRules.request(books, "b", "a", "Bia", "uni", "archer", "Ana", "aethor", "paladin")
	if not bool(after_unblk["ok"]):
		failures.append("after unblock, friend requests should work again")

	return {"pass": failures.is_empty(), "failures": failures}
