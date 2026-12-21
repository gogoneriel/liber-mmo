class_name PlayerMenuRules
extends RefCounted
## Pure static rules for the right-click player interaction context menu.
## Computes enabled/disabled states, label keys, and disabled reason tooltip keys
## for every MMO social action so unavailable actions stay visible with clear feedback.
## No scene tree, no disk I/O, no network.


static func build_actions(ctx: Dictionary) -> Array:
	var is_self := bool(ctx.get("is_self", false))
	var is_npc_or_mob := bool(ctx.get("is_npc_or_mob", false))
	if is_self or is_npc_or_mob:
		return []

	var online := bool(ctx.get("online", true))
	var in_world := bool(ctx.get("in_world", false))
	var peacetime_castle := bool(ctx.get("peacetime_castle", false))
	var is_friend := bool(ctx.get("is_friend", false))
	var pending_in := bool(ctx.get("pending_in", false))
	var pending_out := bool(ctx.get("pending_out", false))
	var i_blocked := bool(ctx.get("i_blocked", false))
	var blocked_by := bool(ctx.get("blocked_by", false))
	var either_blocked := i_blocked or blocked_by
	var in_party := bool(ctx.get("in_party", false))
	var target_in_my_party := bool(ctx.get("target_in_my_party", false))
	var am_party_leader := bool(ctx.get("am_party_leader", false))
	var party_full := bool(ctx.get("party_full", false))
	var my_guild_role := str(ctx.get("my_guild_role", ""))
	var same_nation := bool(ctx.get("same_nation", false))
	var target_has_guild := bool(ctx.get("target_has_guild", false))

	var actions: Array = []

	# 1. Whisper / DM (any online player unless blocked)
	var dm_enabled := online and not either_blocked
	var dm_reason := ""
	if either_blocked:
		dm_reason = "friend_blocked"
	elif not online:
		dm_reason = "friend_offline"
	actions.append(_item("whisper", "menu_action_whisper", dm_enabled, dm_reason, "gold", false))

	# 2. Friendship action
	if either_blocked:
		actions.append(_item("friend_add", "menu_action_friend_add", false, "friend_blocked", "default", false))
	elif is_friend:
		actions.append(_item("friend_remove", "menu_action_friend_remove", true, "", "default", false))
	elif pending_in:
		actions.append(_item("friend_accept", "menu_action_friend_accept", true, "", "gold", false))
	elif pending_out:
		actions.append(_item("friend_cancel", "menu_action_friend_cancel", true, "", "default", false))
	else:
		actions.append(_item("friend_add", "menu_action_friend_add", true, "", "default", false))

	# 3. Party actions
	if target_in_my_party:
		var can_manage := am_party_leader
		var perm_reason := "" if can_manage else "no_permission"
		actions.append(_item("party_promote", "menu_action_party_promote", can_manage, perm_reason, "gold", false))
		actions.append(_item("party_kick", "menu_action_party_kick", can_manage, perm_reason, "danger", false))
	else:
		var can_invite := true
		var inv_reason := ""
		if either_blocked:
			can_invite = false
			inv_reason = "friend_blocked"
		elif not online:
			can_invite = false
			inv_reason = "friend_offline"
		elif in_party and not am_party_leader:
			can_invite = false
			inv_reason = "no_permission"
		elif in_party and party_full:
			can_invite = false
			inv_reason = "party_full"
		actions.append(_item("party_invite", "menu_action_party_invite", can_invite, inv_reason, "default", false))

	# 4. Trade & 1v1 Duel (Castle peacetime + nearby in world)
	var castle_ok := peacetime_castle and in_world and not either_blocked
	var castle_reason := ""
	if either_blocked:
		castle_reason = "friend_blocked"
	elif not peacetime_castle:
		castle_reason = "menu_reason_castle_only"
	elif not in_world:
		castle_reason = "menu_reason_not_nearby"
	# Trade is open in Castle, Tower, and hunts. War stays shut. PvP
	# cross-nation trade needs both players in a Safe Zone (`trade_open`).
	var trade_open := bool(ctx.get("trade_open", peacetime_castle or bool(ctx.get("safe_zone", false))))
	var trade_ok := trade_open and in_world and not either_blocked
	var trade_reason := ""
	if either_blocked:
		trade_reason = "friend_blocked"
	elif not trade_open:
		trade_reason = "menu_reason_castle_only"
	elif not in_world:
		trade_reason = "menu_reason_not_nearby"
	actions.append(_item("trade", "menu_action_trade", trade_ok, trade_reason, "default", true))
	actions.append(_item("duel", "menu_action_duel", castle_ok, castle_reason, "default", false))

	# 5. Inspect (requires target in world)
	var inspect_ok := in_world
	var inspect_reason := "" if inspect_ok else "menu_reason_not_nearby"
	actions.append(_item("inspect", "menu_action_inspect", inspect_ok, inspect_reason, "default", false))

	# 6. Guild invite (Officer/Leader, same nation, target has no guild, in world)
	var guild_ok := false
	var guild_reason := ""
	var has_guild_perm := my_guild_role == "leader" or my_guild_role == "officer"
	if either_blocked:
		guild_reason = "friend_blocked"
	elif not has_guild_perm:
		guild_reason = "menu_reason_guild_perm"
	elif not same_nation:
		guild_reason = "menu_reason_wrong_nation"
	elif target_has_guild:
		guild_reason = "menu_reason_has_guild"
	elif not in_world:
		guild_reason = "menu_reason_not_nearby"
	else:
		guild_ok = true
	actions.append(_item("guild_invite", "menu_action_guild_invite", guild_ok, guild_reason, "default", false))

	# 7. Block / Unblock
	if i_blocked:
		actions.append(_item("unblock", "menu_action_unblock", true, "", "default", true))
	else:
		actions.append(_item("block", "menu_action_block", true, "", "danger", true))

	return actions


static func _item(
	id: String,
	label_key: String,
	enabled: bool,
	reason_key: String,
	accent: String,
	separator_before: bool
) -> Dictionary:
	return {
		"id": id,
		"label_key": label_key,
		"enabled": enabled,
		"reason_key": reason_key,
		"accent": accent,
		"separator_before": separator_before,
	}
