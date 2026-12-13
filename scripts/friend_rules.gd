class_name FriendRules
extends RefCounted
## Pure static rules for the friend list.
## Any nation. Mutual request. Remove drops both sides.
## No scene tree, no disk I/O, no network.

const MAX_FRIENDS := 50
const MAX_PENDING := 10
const MAX_BLOCKED := 50
const PRESENCE_TTL := 45
const NATIONS := ["aethor", "drakhar", "uni"]


const ORIGIN_GAME := "game"
const ORIGIN_WALLET := "wallet"


static func profile(key: String, p_name: String, nation: String, class_code: String, origin: String = ORIGIN_GAME) -> Dictionary:
	var clean_key := key.strip_edges()
	var clean_name := CharacterRosterRules.sanitize_name(p_name)
	if clean_name.length() < CharacterRosterRules.MIN_NAME_LEN:
		clean_name = "Hero"
	var clean_nation := nation if NATIONS.has(nation) else "aethor"
	var clean_origin := ORIGIN_WALLET if origin == ORIGIN_WALLET else ORIGIN_GAME
	return {
		"key": clean_key,
		"name": clean_name,
		"nation": clean_nation,
		"class": SkillData.normalize_class(class_code),
		"origin": clean_origin,
	}


static func is_wallet_origin(entry: Dictionary) -> bool:
	return str(entry.get("origin", ORIGIN_GAME)) == ORIGIN_WALLET


static func can_remove(entry: Dictionary) -> bool:
	## LiberWallet rows are managed in the wallet, not via in-game Remove.
	return not is_wallet_origin(entry)


static func sanitize(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var src: Dictionary = raw
	for k in src.keys():
		var key := str(k).strip_edges()
		if key.is_empty() or typeof(src[k]) != TYPE_DICTIONARY:
			continue
		out[key] = _sanitize_book(src[k])
	_repair_links(out)
	_prune(out)
	return out


static func resolve_name(index: Array, raw_name: String) -> Dictionary:
	var want := CharacterRosterRules.sanitize_name(raw_name).to_lower()
	if want.length() < CharacterRosterRules.MIN_NAME_LEN:
		return {"ok": false, "error": "friend_unknown", "profile": {}}
	var hits: Array = []
	for row in index:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		var nm := CharacterRosterRules.sanitize_name(str(d.get("name", ""))).to_lower()
		if nm == want:
			hits.append(profile(
				str(d.get("key", "")),
				str(d.get("name", "")),
				str(d.get("nation", "aethor")),
				str(d.get("class", "paladin"))
			))
	if hits.is_empty():
		return {"ok": false, "error": "friend_unknown", "profile": {}}
	if hits.size() > 1:
		return {"ok": false, "error": "friend_ambiguous", "profile": {}}
	return {"ok": true, "error": "", "profile": hits[0]}


static func request(
	books: Dictionary,
	from_key: String,
	to_key: String,
	from_name: String,
	from_nation: String,
	from_class: String,
	to_name: String,
	to_nation: String,
	to_class: String
) -> Dictionary:
	var copy := sanitize(books)
	var fk := from_key.strip_edges()
	var tk := to_key.strip_edges()
	if fk.is_empty() or tk.is_empty():
		return _fail(copy, "friend_unknown")
	if fk == tk:
		return _fail(copy, "friend_self")
	if either_blocked(copy, fk, tk):
		return _fail(copy, "friend_blocked")
	var from_book := _ensure(copy, fk)
	var to_book := _ensure(copy, tk)
	var from_friends: Dictionary = from_book["friends"]
	var from_out: Dictionary = from_book["outgoing"]
	var from_in: Dictionary = from_book["incoming"]
	var to_in: Dictionary = to_book["incoming"]
	if from_friends.has(tk):
		return _fail(copy, "friend_exists")
	if from_out.has(tk) or from_in.has(tk):
		return _fail(copy, "friend_pending")
	if from_friends.size() >= MAX_FRIENDS:
		return _fail(copy, "friend_full")
	if from_out.size() >= MAX_PENDING:
		return _fail(copy, "friend_outbox_full")
	if to_in.size() >= MAX_PENDING:
		return _fail(copy, "friend_inbox_full")
	from_out[tk] = profile(tk, to_name, to_nation, to_class)
	to_in[fk] = profile(fk, from_name, from_nation, from_class)
	return {"ok": true, "error": "", "books": copy}


static func accept(
	books: Dictionary,
	actor_key: String,
	from_key: String,
	actor_name: String,
	actor_nation: String,
	actor_class: String
) -> Dictionary:
	var copy := sanitize(books)
	var ak := actor_key.strip_edges()
	var fk := from_key.strip_edges()
	if ak.is_empty() or fk.is_empty() or ak == fk:
		return _fail(copy, "friend_unknown")
	if either_blocked(copy, ak, fk):
		return _fail(copy, "friend_blocked")
	var actor := _ensure(copy, ak)
	var sender := _ensure(copy, fk)
	var incoming: Dictionary = actor["incoming"]
	if not incoming.has(fk):
		return _fail(copy, "friend_unknown")
	var actor_friends: Dictionary = actor["friends"]
	var sender_friends: Dictionary = sender["friends"]
	if actor_friends.size() >= MAX_FRIENDS or sender_friends.size() >= MAX_FRIENDS:
		return _fail(copy, "friend_full")
	var from_profile: Dictionary = (incoming[fk] as Dictionary).duplicate(true)
	var outgoing: Dictionary = sender["outgoing"]
	incoming.erase(fk)
	outgoing.erase(ak)
	var actor_out: Dictionary = actor["outgoing"]
	var sender_in: Dictionary = sender["incoming"]
	actor_out.erase(fk)
	sender_in.erase(ak)
	actor_friends[fk] = from_profile
	sender_friends[ak] = profile(ak, actor_name, actor_nation, actor_class)
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


static func decline(books: Dictionary, actor_key: String, from_key: String) -> Dictionary:
	var copy := sanitize(books)
	_drop_pending(copy, from_key.strip_edges(), actor_key.strip_edges())
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


static func cancel(books: Dictionary, actor_key: String, to_key: String) -> Dictionary:
	var copy := sanitize(books)
	_drop_pending(copy, actor_key.strip_edges(), to_key.strip_edges())
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


static func remove(books: Dictionary, actor_key: String, other_key: String) -> Dictionary:
	var copy := sanitize(books)
	var ak := actor_key.strip_edges()
	var ok := other_key.strip_edges()
	if copy.has(ak):
		var actor: Dictionary = copy[ak]
		var friends: Dictionary = actor["friends"]
		if friends.has(ok) and is_wallet_origin(friends[ok] as Dictionary):
			return _fail(copy, "friend_wallet_managed")
		friends.erase(ok)
		(actor["incoming"] as Dictionary).erase(ok)
		(actor["outgoing"] as Dictionary).erase(ok)
	if copy.has(ok):
		var other: Dictionary = copy[ok]
		(other["friends"] as Dictionary).erase(ak)
		(other["incoming"] as Dictionary).erase(ak)
		(other["outgoing"] as Dictionary).erase(ak)
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


## Seed a mutual LiberWallet friendship when both characters exist on roster.
## Idempotent. Skips if either side blocked. Caps still apply for brand-new links.
static func seed_wallet_friend(
	books: Dictionary,
	key_a: String,
	key_b: String,
	name_a: String,
	nation_a: String,
	class_a: String,
	name_b: String,
	nation_b: String,
	class_b: String
) -> Dictionary:
	var copy := sanitize(books)
	var ak := key_a.strip_edges()
	var bk := key_b.strip_edges()
	if ak.is_empty() or bk.is_empty() or ak == bk:
		return _fail(copy, "friend_unknown")
	if either_blocked(copy, ak, bk):
		return _fail(copy, "friend_blocked")
	var book_a := _ensure(copy, ak)
	var book_b := _ensure(copy, bk)
	_drop_pending(copy, ak, bk)
	_drop_pending(copy, bk, ak)
	var friends_a: Dictionary = book_a["friends"]
	var friends_b: Dictionary = book_b["friends"]
	var already := friends_a.has(bk) and friends_b.has(ak)
	if not already:
		if friends_a.size() >= MAX_FRIENDS or friends_b.size() >= MAX_FRIENDS:
			return _fail(copy, "friend_full")
	friends_a[bk] = profile(bk, name_b, nation_b, class_b, ORIGIN_WALLET)
	friends_b[ak] = profile(ak, name_a, nation_a, class_a, ORIGIN_WALLET)
	_prune(copy)
	return {"ok": true, "error": "", "books": copy, "changed": not already}


static func are_friends(books: Dictionary, key_a: String, key_b: String) -> bool:
	var copy := sanitize(books)
	if not copy.has(key_a):
		return false
	var friends: Dictionary = (copy[key_a] as Dictionary).get("friends", {})
	return friends.has(key_b)


static func is_blocked(books: Dictionary, actor_key: String, target_key: String) -> bool:
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	if ak.is_empty() or tk.is_empty() or not books.has(ak):
		return false
	var book: Variant = books[ak]
	if typeof(book) != TYPE_DICTIONARY:
		return false
	var blocked: Variant = (book as Dictionary).get("blocked", {})
	return typeof(blocked) == TYPE_DICTIONARY and (blocked as Dictionary).has(tk)


static func either_blocked(books: Dictionary, key_a: String, key_b: String) -> bool:
	return is_blocked(books, key_a, key_b) or is_blocked(books, key_b, key_a)


static func block(
	books: Dictionary,
	actor_key: String,
	target_key: String,
	target_name: String,
	target_nation: String,
	target_class: String
) -> Dictionary:
	var copy := sanitize(books)
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	if ak.is_empty() or tk.is_empty():
		return _fail(copy, "friend_unknown")
	if ak == tk:
		return _fail(copy, "friend_self")
	var actor := _ensure(copy, ak)
	var blocked: Dictionary = actor["blocked"]
	if blocked.has(tk):
		return {"ok": true, "error": "", "books": copy}
	if blocked.size() >= MAX_BLOCKED:
		return _fail(copy, "block_full")
	(actor["friends"] as Dictionary).erase(tk)
	(actor["incoming"] as Dictionary).erase(tk)
	(actor["outgoing"] as Dictionary).erase(tk)
	if copy.has(tk):
		var other: Dictionary = copy[tk]
		(other["friends"] as Dictionary).erase(ak)
		(other["incoming"] as Dictionary).erase(ak)
		(other["outgoing"] as Dictionary).erase(ak)
	blocked[tk] = profile(tk, target_name, target_nation, target_class)
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


static func unblock(books: Dictionary, actor_key: String, target_key: String) -> Dictionary:
	var copy := sanitize(books)
	var ak := actor_key.strip_edges()
	var tk := target_key.strip_edges()
	if copy.has(ak):
		var actor: Dictionary = copy[ak]
		(actor["blocked"] as Dictionary).erase(tk)
	_prune(copy)
	return {"ok": true, "error": "", "books": copy}


## `rest` is the text after `/w`. Longest friend-name prefix wins.
static func split_whisper(rest: String, friends: Array) -> Dictionary:
	var text := rest.strip_edges()
	var best_len := -1
	var best := {}
	for row in friends:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		var nm := CharacterRosterRules.sanitize_name(str(d.get("name", "")))
		if nm.length() < CharacterRosterRules.MIN_NAME_LEN:
			continue
		var lower_text := text.to_lower()
		var lower_name := nm.to_lower()
		var matched := false
		if lower_text == lower_name:
			matched = true
		elif lower_text.begins_with(lower_name + " "):
			matched = true
		if matched and nm.length() > best_len:
			best_len = nm.length()
			best = {"key": str(d.get("key", "")), "name": nm}
	if best.is_empty():
		return {"ok": false, "error": "friend_unknown", "key": "", "name": "", "message": ""}
	var message := ""
	if text.length() > best_len:
		message = text.substr(best_len).strip_edges()
	if message.is_empty():
		return {"ok": false, "error": "whisper_empty", "key": str(best["key"]), "name": str(best["name"]), "message": ""}
	return {
		"ok": true,
		"error": "",
		"key": str(best["key"]),
		"name": str(best["name"]),
		"message": message.substr(0, 200),
	}


static func _sanitize_book(raw: Dictionary) -> Dictionary:
	return {
		"friends": _sanitize_entries(raw.get("friends", {}), MAX_FRIENDS),
		"incoming": _sanitize_entries(raw.get("incoming", {}), MAX_PENDING),
		"outgoing": _sanitize_entries(raw.get("outgoing", {}), MAX_PENDING),
		"blocked": _sanitize_entries(raw.get("blocked", {}), MAX_BLOCKED),
	}


static func _sanitize_entries(raw: Variant, cap: int) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in (raw as Dictionary).keys():
		if out.size() >= cap:
			break
		var key := str(k).strip_edges()
		var val: Variant = (raw as Dictionary)[k]
		if key.is_empty() or typeof(val) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = val
		out[key] = profile(
			key,
			str(d.get("name", "Hero")),
			str(d.get("nation", "aethor")),
			str(d.get("class", "paladin")),
			str(d.get("origin", ORIGIN_GAME))
		)
	return out


static func _ensure(books: Dictionary, key: String) -> Dictionary:
	if not books.has(key):
		books[key] = {"friends": {}, "incoming": {}, "outgoing": {}, "blocked": {}}
	return books[key]


static func _drop_pending(books: Dictionary, from_key: String, to_key: String) -> void:
	if books.has(from_key):
		var sender: Dictionary = books[from_key]
		(sender["outgoing"] as Dictionary).erase(to_key)
	if books.has(to_key):
		var target: Dictionary = books[to_key]
		(target["incoming"] as Dictionary).erase(from_key)


static func _repair_links(books: Dictionary) -> void:
	var friend_adds: Array = []
	var friend_drops: Array = []
	for ak in books.keys():
		var friends: Dictionary = (books[ak] as Dictionary)["friends"]
		for bk in friends.keys():
			_ensure(books, str(bk))
			var back: Dictionary = (books[str(bk)] as Dictionary)["friends"]
			if back.has(str(ak)):
				continue
			if back.size() >= MAX_FRIENDS or friends.size() > MAX_FRIENDS:
				friend_drops.append([str(ak), str(bk)])
			else:
				friend_adds.append([str(bk), str(ak)])
	for pair in friend_drops:
		var owner: Dictionary = books[pair[0]]
		(owner["friends"] as Dictionary).erase(pair[1])
	for pair in friend_adds:
		var owner: Dictionary = books[pair[0]]
		var friends: Dictionary = owner["friends"]
		if friends.size() < MAX_FRIENDS and not friends.has(pair[1]):
			friends[pair[1]] = _known_profile(books, pair[1])
	var pending_drops: Array = []
	for ak in books.keys():
		var outgoing: Dictionary = (books[ak] as Dictionary)["outgoing"]
		for bk in outgoing.keys():
			_ensure(books, str(bk))
			var incoming: Dictionary = (books[str(bk)] as Dictionary)["incoming"]
			if incoming.has(str(ak)):
				continue
			if incoming.size() >= MAX_PENDING:
				pending_drops.append([str(ak), str(bk)])
			else:
				incoming[str(ak)] = _known_profile(books, str(ak))
	for pair in pending_drops:
		var owner: Dictionary = books[pair[0]]
		(owner["outgoing"] as Dictionary).erase(pair[1])


static func _known_profile(books: Dictionary, key: String) -> Dictionary:
	for owner_key in books.keys():
		var book: Dictionary = books[owner_key]
		for bucket in ["friends", "incoming", "outgoing"]:
			var entries: Dictionary = book[bucket]
			if entries.has(key):
				return (entries[key] as Dictionary).duplicate(true)
	return profile(key, "Hero", "aethor", "paladin")


static func _fail(books: Dictionary, err: String) -> Dictionary:
	_prune(books)
	return {"ok": false, "error": err, "books": books}


static func _prune(books: Dictionary) -> void:
	var drop: Array = []
	for k in books.keys():
		var book: Dictionary = books[k]
		var friends: Dictionary = book["friends"]
		var incoming: Dictionary = book["incoming"]
		var outgoing: Dictionary = book["outgoing"]
		var blocked: Dictionary = book.get("blocked", {})
		if friends.is_empty() and incoming.is_empty() and outgoing.is_empty() and blocked.is_empty():
			drop.append(k)
	for k in drop:
		books.erase(k)
