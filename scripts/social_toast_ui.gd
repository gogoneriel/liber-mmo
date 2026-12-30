class_name SocialToastUI
extends Control
## Non-blocking bottom-right toast stack for live social alerts:
## incoming Friend Requests, Party Invites, and Party Tower Room Ready.
## Positioned above menu_row so it never overlaps TradeUI or DuelUI invite cards.

const MAX_CARDS := 3
const CARD_WIDTH := 316.0
const GOLD := Color(0.92, 0.78, 0.42, 1.0)
const TEAL := Color(0.38, 0.88, 0.82, 1.0)
const BG := Color(0.055, 0.064, 0.10, 0.96)

var _stack: VBoxContainer
var _items: Array = []   # Array[{id, kind, payload, expires_at}]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_stack = VBoxContainer.new()
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_theme_constant_override("separation", 8)
	_stack.alignment = BoxContainer.ALIGNMENT_END
	add_child(_stack)

	if not Game.social_toast_received.is_connected(_on_toast):
		Game.social_toast_received.connect(_on_toast)
	if not Game.social_changed.is_connected(_prune_resolved):
		Game.social_changed.connect(_prune_resolved)
	if not Game.voice_call_changed.is_connected(_prune_resolved):
		Game.voice_call_changed.connect(_prune_resolved)
	resized.connect(_layout)
	call_deferred("_layout")


func _exit_tree() -> void:
	if Game.social_toast_received.is_connected(_on_toast):
		Game.social_toast_received.disconnect(_on_toast)
	if Game.social_changed.is_connected(_prune_resolved):
		Game.social_changed.disconnect(_prune_resolved)
	if Game.voice_call_changed.is_connected(_prune_resolved):
		Game.voice_call_changed.disconnect(_prune_resolved)


func _process(_delta: float) -> void:
	if _items.is_empty():
		return
	var now := Time.get_unix_time_from_system()
	var changed := false
	for i in range(_items.size() - 1, -1, -1):
		var item: Dictionary = _items[i]
		if now >= float(item.get("expires_at", 0.0)):
			_items.remove_at(i)
			changed = true
	if changed:
		_rebuild()


func _on_toast(kind: String, payload: Dictionary) -> void:
	if Game.autotest:
		return
	var id := _toast_id(kind, payload)
	for i in range(_items.size() - 1, -1, -1):
		if str((_items[i] as Dictionary).get("id", "")) == id:
			_items.remove_at(i)
	var ttl := 45.0 if kind == "party_tower_ready" else (VoiceCallRules.RING_SECONDS if kind == "voice_call" else (35.0 if kind == "gm_notice" else (20.0 if kind == "wallet_friend_joined" else 30.0)))
	_items.append({
		"id": id,
		"kind": kind,
		"payload": payload.duplicate(true),
		"expires_at": Time.get_unix_time_from_system() + ttl,
	})
	while _items.size() > MAX_CARDS:
		_items.remove_at(0)
	AudioDirector.play_ui("ui_click")
	_rebuild()


func _prune_resolved() -> void:
	if _items.is_empty():
		return
	var in_keys := {}
	for row in Game.my_friend_incoming:
		if typeof(row) == TYPE_DICTIONARY:
			in_keys[str((row as Dictionary).get("key", ""))] = true
	var party_invs := {}
	for row in Game.my_party_invites:
		if typeof(row) == TYPE_DICTIONARY:
			party_invs[str((row as Dictionary).get("party_id", ""))] = true
	var room_port := int(Game.my_party.get("room_port", 0))
	var changed := false
	for i in range(_items.size() - 1, -1, -1):
		var item: Dictionary = _items[i]
		var kind := str(item.get("kind", ""))
		var p: Dictionary = item.get("payload", {})
		var keep := true
		if kind == "friend_request":
			keep = in_keys.has(str(p.get("key", "")))
		elif kind == "party_invite":
			keep = party_invs.has(str(p.get("party_id", "")))
		elif kind == "voice_call":
			keep = Game.voice_call_state == "in"
		elif kind == "party_tower_ready":
			var rp := int(p.get("room_port", 0))
			keep = rp > 0 and rp == room_port and not (Game.tower and Game.server_port == rp)
		if not keep:
			_items.remove_at(i)
			changed = true
	if changed:
		_rebuild()


func _dismiss(toast_id: String) -> void:
	for i in range(_items.size() - 1, -1, -1):
		if str((_items[i] as Dictionary).get("id", "")) == toast_id:
			_items.remove_at(i)
	_rebuild()


func _rebuild() -> void:
	if _stack == null:
		return
	for c in _stack.get_children():
		c.queue_free()
	for entry in _items:
		var item: Dictionary = entry
		_stack.add_child(_build_card(item))
	call_deferred("_layout")


func _build_card(item: Dictionary) -> PanelContainer:
	var id := str(item.get("id", ""))
	var kind := str(item.get("kind", ""))
	var p: Dictionary = item.get("payload", {})
	var lang := Game.lang

	var accent := TEAL if (kind == "party_tower_ready" or kind == "voice_call") else GOLD
	if kind == "friend_request" or kind == "wallet_friend_joined":
		accent = Game.nation_color(str(p.get("nation", "aethor")))

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		BG,
		Color(accent.r, accent.g, accent.b, 0.72),
		10, 1, 12, 10
	))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(4, 16)
	stripe.color = accent
	hdr.add_child(stripe)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", TEAL if (kind == "party_tower_ready" or kind == "voice_call") else GOLD)
	if kind == "friend_request":
		title.text = Locale.line(lang, "toast_friend_title")
	elif kind == "wallet_friend_joined":
		title.text = Locale.line(lang, "toast_wallet_friend_title")
	elif kind == "party_invite":
		title.text = Locale.line(lang, "toast_party_title")
	elif kind == "voice_call":
		title.text = Locale.line(lang, "voice_incoming_title")
	elif kind == "gm_notice":
		title.text = Locale.line(lang, "toast_gm_title")
	elif kind == "gm_race":
		title.text = Locale.line(lang, "gm_race_toast_title")
	else:
		title.text = Locale.line(lang, "toast_tower_title")
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(22, 22)
	close_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(close_btn)
	close_btn.pressed.connect(func() -> void: _dismiss(id))
	hdr.add_child(close_btn)
	box.add_child(hdr)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 12)
	body.add_theme_color_override("font_color", Color(0.93, 0.95, 0.98))
	if kind == "friend_request":
		body.text = "%s · %s (%s)" % [
			str(p.get("name", "?")),
			SkillData.display_name(str(p.get("class", "paladin"))),
			Game.nation_name(str(p.get("nation", "aethor"))),
		]
	elif kind == "wallet_friend_joined":
		body.text = Locale.line(lang, "toast_wallet_friend_body") % [
			str(p.get("name", "?")),
			SkillData.display_name(str(p.get("class", "paladin"))),
			Game.nation_name(str(p.get("nation", "aethor"))),
		]
	elif kind == "party_invite":
		body.text = Locale.line(lang, "toast_party_body") % str(p.get("from_name", "?"))
	elif kind == "voice_call":
		body.text = Locale.line(lang, "voice_incoming_body") % str(p.get("from_name", "?"))
	elif kind == "gm_notice" or kind == "gm_race":
		body.text = str(p.get("text", ""))
	else:
		body.text = Locale.line(lang, "party_tower_ready")
	box.add_child(body)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	if kind == "friend_request":
		var fk := str(p.get("key", ""))
		var acc := _card_button(Locale.line(lang, "social_accept"), true)
		acc.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			_dismiss(id)
			Game.request_friend_accept(fk)
		)
		var dec := _card_button(Locale.line(lang, "social_decline"), false)
		dec.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
			Game.request_friend_decline(fk)
		)
		btns.add_child(acc)
		btns.add_child(dec)
	elif kind == "wallet_friend_joined":
		var wname := str(p.get("name", ""))
		var dm_btn := _card_button(Locale.line(lang, "social_whisper"), true)
		dm_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
			Game.compose_whisper(wname)
		)
		var inv_btn := _card_button(Locale.line(lang, "social_invite"), false)
		inv_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
			Game.request_party_invite(wname)
		)
		btns.add_child(dm_btn)
		btns.add_child(inv_btn)
	elif kind == "party_invite":
		var pid := str(p.get("party_id", ""))
		var acc := _card_button(Locale.line(lang, "social_accept"), true)
		acc.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			_dismiss(id)
			Game.request_party_accept(pid)
		)
		var dec := _card_button(Locale.line(lang, "social_decline"), false)
		dec.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
			Game.request_party_decline(pid)
		)
		btns.add_child(acc)
		btns.add_child(dec)
	elif kind == "voice_call":
		var take := _card_button(Locale.line(lang, "voice_answer"), true)
		take.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			_dismiss(id)
			Game.voice_answer(true)
		)
		var refuse := _card_button(Locale.line(lang, "social_decline"), false)
		refuse.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
			Game.voice_answer(false)
		)
		btns.add_child(take)
		btns.add_child(refuse)
	elif kind == "gm_notice":
		var ack := _card_button(Locale.line(lang, "toast_gm_dismiss"), true)
		ack.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			_dismiss(id)
		)
		btns.add_child(ack)
	else:
		var join := _card_button(Locale.line(lang, "party_enter_room"), true)
		join.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			_dismiss(id)
			Game.follow_reserved_tower()
		)
		btns.add_child(join)
	box.add_child(btns)
	return card


func _card_button(text: String, gold: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(90, 26)
	btn.add_theme_font_size_override("font_size", 11)
	if gold:
		MenuTheme.apply_cta(btn, MenuTheme.GOLD)
	else:
		MenuTheme.apply_button(btn)
	return btn


func _toast_id(kind: String, payload: Dictionary) -> String:
	if kind == "friend_request":
		return "fr:%s" % str(payload.get("key", ""))
	if kind == "wallet_friend_joined":
		return "wf:%s" % str(payload.get("key", ""))
	if kind == "party_invite":
		return "pi:%s" % str(payload.get("party_id", ""))
	if kind == "voice_call":
		return "vc:%d" % int(payload.get("peer", 0))
	if kind == "gm_notice":
		return "gm:%s" % str(payload.get("id", str(Time.get_unix_time_from_system())))
	return "tr:%d" % int(payload.get("room_port", 0))


func _layout() -> void:
	if _stack == null:
		return
	var view := get_viewport_rect().size
	var sz := _stack.get_combined_minimum_size()
	var w := maxf(CARD_WIDTH, sz.x)
	var h := sz.y
	_stack.size = Vector2(w, h)
	_stack.position = Vector2(maxf(12.0, view.x - w - 16.0), maxf(12.0, view.y - h - 72.0))
