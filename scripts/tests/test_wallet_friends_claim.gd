extends RefCounted
## Signed LiberWallet friends claim + FriendRules wallet seeding.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var secret := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	var owner := "0xabcdef0123456789abcdef0123456789abcdef01"
	var friend := "0x1111111111111111111111111111111111111111"
	var now := 1800000000

	var empty := WalletFriendsClaim.verify("", secret, owner, now)
	if not bool(empty.get("ok", false)) or not (empty.get("friends", []) as Array).is_empty():
		failures.append("empty claim should verify as ok with no friends")

	var tok := WalletFriendsClaim.sign_claim({
		"w": owner,
		"te": now + 3600,
		"friends": [{"w": friend, "n": "Bia"}, {"w": "bad", "n": "X"}],
		"blocks": [{"w": "0x2222222222222222222222222222222222222222", "n": "Zed"}],
	}, secret)
	var ok := WalletFriendsClaim.verify(tok, secret, owner, now)
	if not bool(ok.get("ok", false)):
		failures.append("valid claim failed: %s" % str(ok.get("error", "")))
	var friends: Array = ok.get("friends", [])
	if friends.size() != 1 or str((friends[0] as Dictionary).get("w", "")) != friend:
		failures.append("claim should keep one valid friend wallet")

	var mismatch := WalletFriendsClaim.verify(tok, secret, friend, now)
	if bool(mismatch.get("ok", false)) or str(mismatch.get("error", "")) != "friends_claim_mismatch":
		failures.append("owner mismatch must be friends_claim_mismatch")

	var books := {}
	var seeded := FriendRules.seed_wallet_friend(
		books, "a:c1", "b:c1", "Ana", "aethor", "paladin", "Bia", "uni", "archer"
	)
	if not bool(seeded.get("ok", false)):
		failures.append("seed_wallet_friend should succeed")
	books = seeded["books"]
	if not FriendRules.are_friends(books, "a:c1", "b:c1"):
		failures.append("seed must create mutual friendship")
	var row: Dictionary = ((books["a:c1"] as Dictionary)["friends"] as Dictionary)["b:c1"]
	if not FriendRules.is_wallet_origin(row):
		failures.append("seeded friend must be wallet origin")
	if FriendRules.can_remove(row):
		failures.append("wallet friends cannot be removed in-game")
	var rm := FriendRules.remove(books, "a:c1", "b:c1")
	if bool(rm.get("ok", false)) or str(rm.get("error", "")) != "friend_wallet_managed":
		failures.append("remove on wallet friend must be friend_wallet_managed")

	var note_ok := VoiceNoteRules.can_send("dm", 3.0, 1000)
	if not bool(note_ok.get("ok", false)):
		failures.append("dm voice note 3s should pass")
	var note_bad := VoiceNoteRules.can_send("all", 3.0, 1000)
	if bool(note_bad.get("ok", false)) or str(note_bad.get("error", "")) != "voice_note_channel":
		failures.append("geral channel must reject voice notes")
	var long := VoiceNoteRules.can_send("party", 20.0, 1000)
	if bool(long.get("ok", false)) or str(long.get("error", "")) != "voice_note_long":
		failures.append("over 15s must be voice_note_long")

	var party_ok := VoiceCallRules.can_join_party_voice(true)
	if not bool(party_ok.get("ok", false)):
		failures.append("party voice with party should be ok")
	var direct := VoiceCallRules.can_direct_call(true, true, false)
	if not bool(direct.get("ok", false)):
		failures.append("mutual online friends can direct-call")
	var flags := VoiceCallRules.ui_flags(true, false, true, false)
	if not bool(flags.get("party_voice", false)) or not bool(flags.get("voice_ui", false)):
		failures.append("ui flags must expose party_voice and voice_ui")

	return {"pass": failures.is_empty(), "failures": failures}
