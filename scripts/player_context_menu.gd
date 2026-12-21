class_name PlayerContextMenu
extends Control
## Floating right-click player interaction menu (DM, Friend, Party, Trade,
## 1v1 Duel, Inspect, Guild Invite, Block/Unblock).
## Clamps inside viewport bounds, keeps unavailable actions visible with clear
## disabled tooltips, and dismisses cleanly on outside click, drag, or Esc.

const GOLD := Color(0.92, 0.78, 0.42, 1.0)
const BG := Color(0.055, 0.062, 0.095, 0.97)
const ROW_HOVER := Color(0.14, 0.16, 0.24, 0.96)
const DANGER := Color(0.95, 0.45, 0.42, 1.0)
const ONLINE := Color(0.42, 0.92, 0.56, 1.0)
const MENU_WIDTH := 248.0

var _backdrop: Control
var _panel: PanelContainer
var _stripe: ColorRect
var _name_lbl: Label
var _sub_lbl: Label
var _zone_lbl: Label
var _actions_box: VBoxContainer
var _target: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_backdrop = Control.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(MENU_WIDTH, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		BG,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.65),
		10, 1, 0, 0
	))
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_panel.add_child(root)

	_stripe = ColorRect.new()
	_stripe.custom_minimum_size = Vector2(0, 4)
	root.add_child(_stripe)

	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 12)
	header_margin.add_theme_constant_override("margin_right", 12)
	header_margin.add_theme_constant_override("margin_top", 9)
	header_margin.add_theme_constant_override("margin_bottom", 8)
	root.add_child(header_margin)

	var hbox := VBoxContainer.new()
	hbox.add_theme_constant_override("separation", 2)
	header_margin.add_child(hbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	hbox.add_child(top_row)

	_name_lbl = Label.new()
	_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_lbl.clip_text = true
	_name_lbl.add_theme_font_size_override("font_size", 14)
	_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	top_row.add_child(_name_lbl)

	_zone_lbl = Label.new()
	_zone_lbl.add_theme_font_size_override("font_size", 10)
	_zone_lbl.add_theme_color_override("font_color", ONLINE)
	top_row.add_child(_zone_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	hbox.add_child(_sub_lbl)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.22)
	root.add_child(sep)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 6)
	body_margin.add_theme_constant_override("margin_right", 6)
	body_margin.add_theme_constant_override("margin_top", 5)
	body_margin.add_theme_constant_override("margin_bottom", 6)
	root.add_child(body_margin)

	_actions_box = VBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 2)
	body_margin.add_child(_actions_box)


func is_open() -> bool:
	return visible


func close_menu() -> void:
	visible = false
	_target.clear()


func open_for_target(raw_info: Dictionary, screen_pos: Vector2) -> void:
	var info := _enrich_target(raw_info)
	var ctx := _build_ctx(info)
	var actions := PlayerMenuRules.build_actions(ctx)
	if actions.is_empty():
		close_menu()
		return
	_target = info
	var nation := str(info.get("nation", "aethor"))
	_stripe.color = _nation_color(nation)
	var p_name := str(info.get("name", "?"))
	var gtag := str(info.get("guild_tag", ""))
	_name_lbl.text = "%s [%s]" % [p_name, gtag] if not gtag.is_empty() else p_name
	_sub_lbl.text = "%s · %s" % [Game.nation_name(nation), SkillData.display_name(str(info.get("class", "paladin")))]

	var online := bool(info.get("online", false))
	if online:
		_zone_lbl.text = "● %s" % _zone_text(str(info.get("zone", "")), int(info.get("room", 0)))
		_zone_lbl.add_theme_color_override("font_color", ONLINE)
	else:
		_zone_lbl.text = "○ %s" % Locale.line(Game.lang, "social_offline")
		_zone_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)

	for child in _actions_box.get_children():
		child.queue_free()

	for row in actions:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var act: Dictionary = row
		if bool(act.get("separator_before", false)):
			var s := ColorRect.new()
			s.custom_minimum_size = Vector2(0, 1)
			s.color = Color(1.0, 1.0, 1.0, 0.10)
			_actions_box.add_child(s)
		_actions_box.add_child(_make_action_button(act))

	visible = true
	_panel.reset_size()
	call_deferred("_position_panel", screen_pos)


func _position_panel(screen_pos: Vector2) -> void:
	if not visible:
		return
	var vp := get_viewport_rect().size
	var sz := _panel.get_combined_minimum_size()
	var x := clampf(screen_pos.x + 6.0, 10.0, maxf(10.0, vp.x - sz.x - 10.0))
	var y := clampf(screen_pos.y + 6.0, 10.0, maxf(10.0, vp.y - sz.y - 10.0))
	_panel.position = Vector2(x, y)


func _make_action_button(act: Dictionary) -> Button:
	var aid := str(act.get("id", ""))
	var enabled := bool(act.get("enabled", false))
	var label_key := str(act.get("label_key", ""))
	var reason_key := str(act.get("reason_key", ""))
	var accent := str(act.get("accent", "default"))

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(MENU_WIDTH - 14.0, 28)
	btn.text = "  %s" % Locale.line(Game.lang, label_key)
	btn.add_theme_font_size_override("font_size", 12)
	btn.disabled = not enabled
	if not enabled and not reason_key.is_empty():
		btn.tooltip_text = Locale.line(Game.lang, reason_key)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal.corner_radius_top_left = 6
	normal.corner_radius_top_right = 6
	normal.corner_radius_bottom_left = 6
	normal.corner_radius_bottom_right = 6
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROW_HOVER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.20, 0.22, 0.32, 0.98)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)

	var col := Color(0.92, 0.94, 0.98)
	if accent == "gold":
		col = GOLD
	elif accent == "danger":
		col = DANGER
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if accent != "danger" else DANGER)
	btn.add_theme_color_override("font_disabled_color", Color(0.46, 0.49, 0.56, 0.72))

	if enabled:
		btn.pressed.connect(func() -> void: _trigger(aid))
	return btn


func _trigger(action_id: String) -> void:
	var info := _target.duplicate(true)
	close_menu()
	var t_name := str(info.get("name", ""))
	var t_key := str(info.get("social_key", ""))
	var peer_id := int(info.get("peer_id", 0))
	match action_id:
		"whisper":
			Game.compose_whisper(t_name)
		"friend_add":
			Game.request_friend(t_name)
		"friend_accept":
			Game.request_friend_accept(t_key)
		"friend_cancel":
			Game.request_friend_cancel(t_key)
		"friend_remove":
			Game.request_friend_remove(t_key)
		"party_invite":
			Game.request_party_invite(t_name)
		"party_promote":
			Game.request_party_promote(t_key)
		"party_kick":
			Game.request_party_kick(t_key)
		"trade":
			if peer_id > 0:
				Game.send_trade_request(peer_id)
		"duel":
			if peer_id > 0:
				var dui := get_tree().get_first_node_in_group("duel_ui")
				if dui != null and dui.has_method("open_challenge"):
					dui.open_challenge(peer_id, t_name)
		"inspect":
			if peer_id > 0:
				var npc_ui := get_tree().get_first_node_in_group("castle_npc_ui")
				if npc_ui != null and npc_ui.has_method("open_inspect"):
					npc_ui.open_inspect(peer_id)
		"guild_invite":
			Game.request_guild_invite(t_name)
		"block":
			if not t_key.is_empty():
				Game.request_block(t_key, true)
			else:
				Game.request_block(t_name, false)
		"unblock":
			Game.request_unblock(t_key)


func _enrich_target(raw: Dictionary) -> Dictionary:
	var info := raw.duplicate(true)
	var peer_id := int(info.get("peer_id", 0))
	var skey := str(info.get("social_key", info.get("key", "")))
	var p_name := str(info.get("name", ""))
	# Cross-reference synced world players by social_key or peer_id so Party rows find nearby pawns
	if peer_id <= 0 and not skey.is_empty():
		for pid in Game.players.keys():
			var d: Dictionary = Game.players[pid]
			if str(d.get("social_key", "")) == skey:
				peer_id = int(pid)
				break
	if peer_id > 0 and Game.players.has(peer_id):
		var d: Dictionary = Game.players[peer_id]
		info["peer_id"] = peer_id
		if skey.is_empty():
			skey = str(d.get("social_key", ""))
		info["name"] = str(d.get("name", p_name))
		info["nation"] = str(d.get("faction", info.get("nation", "aethor")))
		info["class"] = str(d.get("class", info.get("class", "paladin")))
		info["guild_id"] = str(d.get("guild_id", info.get("guild_id", "")))
		info["guild_tag"] = str(d.get("guild_tag", info.get("guild_tag", "")))
		info["in_world"] = true
		info["online"] = true
		if str(info.get("zone", "")).is_empty():
			info["zone"] = "tower" if Game.tower else ("castle" if Game.match_phase == "aguardando" else "war")
			info["room"] = PartyRules.room_number(Game.server_port) if Game.tower else 0
	info["social_key"] = skey
	return info


func _build_ctx(info: Dictionary) -> Dictionary:
	var my_peer := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var peer_id := int(info.get("peer_id", 0))
	var skey := str(info.get("social_key", ""))
	var is_self := (peer_id > 0 and peer_id == my_peer) or (not skey.is_empty() and skey == Game.my_social_key)
	var is_npc_or_mob := peer_id > 0 and Game.npcs.has(peer_id)

	var is_friend := _list_has_key(Game.my_friends, skey)
	var pending_in := _list_has_key(Game.my_friend_incoming, skey)
	var pending_out := _list_has_key(Game.my_friend_outgoing, skey)
	var i_blocked := Game.is_player_blocked(skey)
	var blocked_by := Game.is_blocked_by(skey)

	var party: Dictionary = Game.my_party
	var in_party := not party.is_empty()
	var my_key := str(party.get("my_key", Game.my_social_key))
	var am_party_leader := in_party and str(party.get("leader_key", "")) == my_key
	var party_members: Array = party.get("members", []) if typeof(party.get("members")) == TYPE_ARRAY else []
	var party_full := party_members.size() >= PartyRules.MAX_MEMBERS
	var target_in_my_party := in_party and _list_has_key(party_members, skey)

	var my_guild_role := ""
	if not Game.my_guild.is_empty():
		var gmembers: Dictionary = Game.my_guild.get("members", {})
		if gmembers.has(Game.my_social_key) and typeof(gmembers[Game.my_social_key]) == TYPE_DICTIONARY:
			my_guild_role = str((gmembers[Game.my_social_key] as Dictionary).get("role", ""))
		elif str(Game.my_guild.get("leader_key", "")) == Game.my_social_key:
			my_guild_role = "leader"

	return {
		"is_self": is_self,
		"is_npc_or_mob": is_npc_or_mob,
		"online": bool(info.get("online", false)),
		"in_world": bool(info.get("in_world", false)),
		"peacetime_castle": Game.is_peacetime_castle(),
		"safe_zone": Game.local_can_trade(),
		"trade_open": Game.local_can_trade_with(peer_id) if peer_id > 0 else Game.local_can_trade(),
		"is_friend": is_friend,
		"pending_in": pending_in,
		"pending_out": pending_out,
		"i_blocked": i_blocked,
		"blocked_by": blocked_by,
		"in_party": in_party,
		"target_in_my_party": target_in_my_party,
		"am_party_leader": am_party_leader,
		"party_full": party_full,
		"my_guild_role": my_guild_role,
		"same_nation": str(info.get("nation", "")) == Game.my_faction,
		"target_has_guild": not str(info.get("guild_id", "")).is_empty(),
	}


func _list_has_key(rows: Array, key: String) -> bool:
	if key.is_empty():
		return false
	for row in rows:
		if typeof(row) == TYPE_DICTIONARY and str((row as Dictionary).get("key", "")) == key:
			return true
	return false


func _zone_text(zone: String, room: int) -> String:
	match zone:
		"castle":
			return Locale.line(Game.lang, "zone_castle")
		"war":
			return Locale.line(Game.lang, "zone_war")
		"tower":
			if room > 0:
				return Locale.line(Game.lang, "zone_tower_room") % room
			return Locale.line(Game.lang, "zone_tower")
		_:
			return Locale.line(Game.lang, "social_online")


func _nation_color(nation: String) -> Color:
	var row: Dictionary = Game.NATIONS.get(nation, {})
	var col: Variant = row.get("color", Color.WHITE)
	return col if col is Color else Color.WHITE


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close_menu()
		get_viewport().set_input_as_handled()
