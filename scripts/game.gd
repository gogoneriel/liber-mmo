extends Node
## Autoload "Game": owns the multiplayer peer, the room roster, chat and the
## authoritative match state — the simulation clock, the phases, the scores,
## the Relíquia Central and the round flow (milestone 2), plus the shared
## frame that drives pawn combat and statuses (milestone 3). Clients mirror
## the synced state and never simulate damage, capture or time.
##
## All pawn and projectile lifecycle/state RPCs route through this autoload so
## a disconnecting, rejected, or still-loading peer can never trigger
## "Node not found: World/Players/..." or receive an RPC after disconnect.

const PORT := 7777
const DEFAULT_SERVER_HOST := "play.liberether.com"
const TOWER_PORT_START := 7778
const TOWER_PORT_COUNT := 1
const WAR_DEMO_PORT := 7780
const MAX_PLAYERS := 32
## Bump this, export again, and publish the same value in version.json.
const BUILD_ID := "42"
## The title / character menu scene every "leave" path returns to.
const MAIN_MENU_SCENE := "res://scenes/main.tscn"
## Exit codes the launcher watches:
## 86 = forced update from "Atualizar agora", 87 = user-initiated update check.
const UPDATE_EXIT := 86
const CHECK_UPDATE_EXIT := 87
## Batched server pawn-state sync cadence (30 Hz).
const PAWN_SYNC_INTERVAL := 1.0 / 30.0
## Display names and colors live in docs/design/vision.md. These codes stay.
const NATIONS := {
	"aethor": {"name": "Arbone", "color": Color(0.25, 0.5, 1.0)},
	"drakhar": {"name": "Rocket", "color": Color(0.95, 0.48, 0.12)},
	"uni": {"name": "Uni", "color": Color(0.96, 0.45, 0.7)},
	## Training dummies: a color and a tag name, not a nation — never in
	## FACTIONS, never selectable, never a relic pole or a banner winner.
	"mob": {"name": "Boneco", "color": Color(0.55, 0.15, 0.15)},
	## The tower shopkeeper. A tag color only, never a nation and never a target.
	"npc": {"name": "Alquimista", "color": Color(0.62, 0.48, 0.82)},
}
const FACTIONS := ["aethor", "drakhar", "uni"]
const REASON_TEXT := {
	"points": "limite de pontos",
	"time": "tempo esgotado",
	"relic": "relíquia na mão",
	"draw": "placar igual, relíquia neutra",
}

signal players_changed
signal appearance_changed(peer_id: int)
signal chat_received(sender_name: String, faction: String, text: String, to_nation: bool)
signal tower_state_changed
signal tower_rank_changed
signal join_accepted
signal join_rejected(reason: String)
signal eth_refine_feedback(outcome: String, from_refine: int, to_refine: int)
signal eth_shard_looted(amount: int)
signal castle_state_changed
signal duel_state_changed
signal duel_invite_received(challenger_id: int, challenger_name: String, challenger_class: String, wager: int)
signal duel_feedback(message: String)
signal trade_state_changed
signal trade_invite_received(from_id: int, from_name: String)
signal trade_feedback(message: String)
signal auction_state_changed
signal auction_feedback(message: String)
signal settings_changed
signal roster_changed
signal roster_feedback(message: String)
signal quests_changed
signal quest_feedback(message: String)
signal dialogue_changed(active: bool)
signal guild_changed
signal trade_chat_received(sender_name: String, faction: String, text: String)
signal guild_feedback(message: String)
signal guild_chat_received(sender_name: String, guild_tag: String, text: String)
signal social_changed
signal social_feedback(message: String)
signal social_toast_received(kind: String, payload: Dictionary)
signal party_chat_received(sender_name: String, text: String)
signal whisper_received(sender_name: String, text: String, outgoing: bool)
signal progression_changed
signal zone_changed(zone_id: String)
signal dungeon_mode_changed(pvp: bool)
signal dungeon_floor_changed(dungeon_id: String, local_floor: int, pvp: bool, portal_until: float)
signal ground_drops_changed
signal mmorpg_feedback(message: String)
signal celebration_toast(kind: String, title: String, subtitle: String)
signal bug_report_result(ok: bool, ticket_id: String, error: String)
signal bug_report_progress(sent: int, total: int)
signal activity_log_received(entries: Array)

var my_activity_log: Array = []
var _gm_poll_accum := 0.0
var _presence_accum := 0.0
var _bug_last_submit := {}
var _next_bug_seq := 1
var _bug_clip_uploads := {}
var _next_clip_upload_seq := 1
var _recent_bug_feedback: Array[String] = []

var is_server := false
var autotest := false
## Unified single-process MMORPG server mode (--mmorpg): hosts Castle Hub,
## 3 tiered Hunting Zones, Infinity Tower, and War Arena in one ENet process.
var mmorpg := false
var c_server_mmorpg := false
var _store: ServerStore = null
## Solo battlefield view from the menu. No peer, so the window always has a camera.
var preview := false
## Solo Castle Main Square preview (--castle --preview).
var castle_preview := false
## Dedicated Castle War Demo Waiting Room server/client (UDP 7780, --war-demo).
var war_demo := false
var _war_demo_room: Dictionary = WarDemoRoomRules.create_state()
var c_war_demo_room: Dictionary = WarDemoRoomRules.create_state()
var _relic_carry: Dictionary = RelicCarryRules.create_state(0.0)
var c_relic_carry: Dictionary = RelicCarryRules.create_state(0.0)
var _relic_carry_sync_accum := 0.0
var _war_demo_sync_accum := 0.0
## Server flag (--castle) keeping the War server permanently in peacetime Castle Square.
var castle_lock := false
var peacetime_seconds := CastleLayout.PEACETIME_DEFAULT_SECONDS
var peacetime_left := CastleLayout.PEACETIME_DEFAULT_SECONDS
var _war_ready_peers := {}
var _castle_sync_accum := 0.0
var _castle_sync_dirty := true
## Server-authoritative 1v1 PvP duels, 2-step trades, and timed Auction House.
var _duel_invites := {}     # target_id -> {from, wager, expires_at}
var _active_duels := {}     # duel_id -> {id, a, b, wager, state, starts_at, ends_at, ring_out_a, ring_out_b}
var _peer_duel := {}        # peer_id -> duel_id
var _next_duel_id := 1
var _duel_board := {}       # name -> {name, wins, losses, ouro_won}
var _trade_invites := {}    # target_id -> {from, expires_at}
var _active_trades := {}    # trade_id -> {id, a, b, offer_a, offer_b, locked_a, locked_b, confirmed_a, confirmed_b}
var _peer_trade := {}       # peer_id -> trade_id
var _next_trade_id := 1
var _auction_state: Dictionary = AuctionRules.create_state()
var _auction_tick_accum := 0.0
## Torre Infinita: solo (preview=true) or dedicated co-op server/client (up to 6).
var tower := false
var tower_floor := 1
var tower_level := 1
var tower_exp := 0
## True on the PvP Tower server (UDP 7779) and on its clients. Nations fight
## outside the Alquimista Safe Zone, mobs and floor clears pay 2x EXP.
var tower_pvp := false
var tower_perfect_party := false
var tower_stairs_open := false
var tower_portal_until := 0.0
## Highest-floor leaderboard kept in memory across visits and synced over ENet.
var tower_records := {}
var tower_join_error := ""
var _tower_sync_accum := 0.0
var _tower_sync_dirty := false
var _peer_tower_floors := {}
var _tower_proj_floors := {}
var _pawn_last_sync := {}
const PAWN_REST_RESEND_SECONDS := 0.35
## Session Ouro & ETH Relic bag. Kept across menu, tower death, and war joins.
## The server copy for a match lives in _wallets; this is the local mirror.
signal wallet_changed
signal wallet_nft_synced(event: Dictionary)
signal castle_war_state_changed
signal war_party_changed
signal war_superchat_received(sender_name: String, nation: String, guild_tag: String, text: String)
signal war_demo_room_changed
signal relic_carry_changed
const GOLD_CAP := 99999
const POTION_CAP := 999
var gold := 0
var potions := {}
var potion_slots: Array = ["", "", "", ""]
var potion_ready_at := 0.0
var eth_shards := 0
var eth_equipped: Dictionary = {}
var eth_spares: Array = []
## SLETH the player holds. It is a counter inside the game, nothing more.
var safeguards := 0
## SLETH the stakers (the nodes) received in this server run, in hundredths. A
## simulated counter; nothing leaves the game.
var sleth_staker_pool := 0
## The castle box: 20% of the gold spent at NPCs and the system, in this War
## server run. Paid to the winning nation at the end of a round.
var castle_box := 0
## War of Nations on the unified server (WarScheduleRules): the war zone opens on
## Sunday 12:00 Brasilia only. The kills of the round decide who gets the box.
## Round robin cursor of the party loot, by the lowest peer id of the group.
var _party_loot_cursor := {}
## Server: per sender spam history for ChatRules.
var _chat_history := {}
## Client: the last 30 chat lines (BBCode), kept across zone changes and scene reloads.
var chat_scrollback: Array = []
var _mmo_war_active := false
var _mmo_war_kills := {"aethor": 0, "drakhar": 0, "uni": 0}
var _mmo_war_notice_slot := 0
var _mmo_war_accum := 0.0
var _castle_war: Dictionary = CastleWarRules.create_state()
var _castle_war_dirty := false
var _castle_war_save_accum := 0.0
var _war_party_sync_accum := 0.0
var _war_superchat_last := {}
var _castle_war_gm_override := false
var _castle_war_cutoff_slot := 0
## Client copy of the schedule and full Sunday Castle War state.
var c_war_open := false
var c_war_next_in := 0
var c_castle_box := 0
var c_castle_war: Dictionary = CastleWarRules.create_state()
var c_war_party: Array = []
var c_war_am_leader := false
var c_war_am_muted := false
var c_champion_nation := ""
var c_champion_expires_at := 0
## peer id -> {"kills", "deaths"} for the round in play.
var _war_stats := {}
## Daily Ethereum quest: the Brasilia day number of the last claim (0 = never)
## and the unix second the +50% XP buff runs out.
var daily_day := 0
var xp_buff_until := 0
var _wallets := {}
var _eth_rng := RandomNumberGenerator.new()
## True while a tower card covers the fight. Pawns do not move or swing.
var tower_hold := false
## Language of this visit. Not written to disk. Default is Brazilian Portuguese.
var lang := "pt-BR"
var _tower_closing := false
var my_name := "Ralph"
var my_faction := "aethor"
var my_class := "paladin"
## Paladin evolution picks, "key=branch,key=branch". Empty is every base effect.
var my_evolutions := ""
## Bar slots (1..6) learned at the character's Class Master NPC. Slot 1 starts learned.
var my_learned_skills: Array = SkillProgressionRules.default_learned_skills()
## Customized character appearance (gender, face, hair, palettes, height, weight, hide_helmet).
var my_appearance: Dictionary = CharacterAppearance.defaults()
var server_address := DEFAULT_SERVER_HOST
var server_region := ServerRegionRules.DEFAULT_REGION_ID
var _env_server_host_override := false
var server_port := PORT
## LiberWallet + LiberPass HMAC ticket injected by the Launcher via env var.
const WALLET_FORGE_URL := "https://wallet.liberether.com/dashboard/game-items"
var auth_ticket := ""
var auth_friends_claim := ""
var auth_nfts_claim := ""
var auth_wallet := ""
var auth_display_name := ""
var auth_pass_exp := 0
var auth_ticket_exp := 0
## Verified onchain Arbitrum sLETH balance (hundredths) and LiberEtherItems NFTs.
var wallet_sleth_cents := 0
var wallet_sleth_price_cents := 0
var wallet_nfts: Array = []
var wallet_nfts_synced_at := 0
var wallet_sync_pending := false
var _wallet_sync_requested_at_ms := 0
var _wallet_sync_timeout_ms := 0
## Launcher-provided update metadata (LIBER_LAUNCHER_ACTIVE / LIBER_UPDATE_STATE).
var launched_via_launcher := false
var remote_build_id := ""
var remote_update_available := false
var remote_releases: Array = []
var remote_checked_at := 0
## Server-side auth enforcement (--require-auth or LIBER_MMO_AUTH_SECRET set).
var require_auth := false
var _auth_secret := ""
var _peer_wallets := {}
var _wallet_peers := {}
var _account_wallets := {}
var _peer_wallet_nfts := {}
var _peer_wallet_nfts_synced_at := {}
var _peer_wallet_sync_req_at := {}
var _wallet_nfts_poll_accum := 0.0
## peer id -> { "name": String, "faction": String, "class": String }
var players := {}
## Server-known NPC identities (training dummies), same shape as a roster
## entry. The server registers them and every client mirrors them here.
var npcs := {}
## Server only: peers that passed register AND have World mounted.
var ready_peers := {}
## Server only: peers that reported world_ready before server's World mounted.
var _pending_ready_peers := {}
## Server only: rejected peers scheduled for forced ENet disconnect after flush.
var _pending_kicks := {}
## Server only: connect timestamp and delayed WAN-timeout tightening per peer.
var _peer_connect_clock := {}
var _peer_timeout_due := {}
const PEER_READY_GRACE_SEC := 10.0
var _pawn_sync_accum := 0.0
var _next_proj_id := 1
var _next_clone_id := CloneRules.CLONE_ID_BASE
## True while a centered modal (Alquimista shop, Tower card) is open so 3D
## world nameplates do not bleed behind the panel.
var ui_modal_open := false
## True while the first-person NPC dialogue view owns the camera and the
## movement keys, so the pawn stands still for the talk.
var dialogue_active := false
## Client only: single-shot registration/world-ready guards and net clock offset.
var _registered_self := false
var _world_ready_sent := false
var _gm_race_toast_shown := false
var _net_clock_offset := 0.0
var _net_clock_has := false
var _net_clock_state: Dictionary = NetInterp.new_clock_state()
var _sim_wall_usec := 0
var _client_wall_usec := 0

## --- Server match state (milestone 2 + 3) -----------------------------------
var match_seconds := MatchRules.MATCH_SECONDS
var sim_clock := 0.0
var match_phase := "aguardando"
var score := {"aethor": 0, "drakhar": 0}
var seconds_left := MatchRules.MATCH_SECONDS
var end_winner := ""
var end_reason := ""
var banner_left := 0.0
## Relic: control in [-100, +100], positive is Arbone pressure.
var control := 0.0
var contested := false
var holder := ""
var last_owner := ""
var hold_accum := 0.0
var pending_blasts: Array = []

## --- Sync bookkeeping (server) ----------------------------------------------
var _match_sync_accum := 0.0
var _relic_sync_accum := 0.0
var _relic_dirty := true
var _match_dirty := true

## --- Client mirror -----------------------------------------------------------
var c_score := {"aethor": 0, "drakhar": 0}
var c_seconds_left := MatchRules.MATCH_SECONDS
var c_phase := "aguardando"
var c_end_winner := ""
var c_end_reason := ""
var c_sim_clock := 0.0
var c_control := 0.0
var c_contested := false
var c_holder := ""
var c_banner_left := 0.0
var c_peacetime_left := 0.0
var c_war_ready_count := 0
var c_my_war_ready := false
var c_castle_active := false
var c_castle_known := false
var c_war_counting := false
var _loading_screen: LoadingScreen
var last_disconnect_error := ""
var _join_reconnect_used := false
var _join_last_host := ""
var _join_last_port := PORT
var _join_last_tower := false
var _join_was_rejected := false
var c_my_duel := {}
var c_duel_leaderboard: Array = []
var c_my_trade := {}
var c_auction_listings: Array = []
var c_auction_mail: Array = []
## Persistent user settings (user://settings.cfg)
var settings: Dictionary = SettingsStore.defaults()
## 6-character account roster state (synced with server when online, local fallback offline)
const SERVER_ROSTER_PATH := "user://server_roster.cfg"
const SERVER_GUILDS_PATH := "user://server_guilds.cfg"
const SERVER_FRIENDS_PATH := "user://server_friends.cfg"
const SERVER_WALLET_LINKS_PATH := "user://server_wallet_links.cfg"
const SERVER_PARTIES_PATH := "user://server_parties.cfg"
const SERVER_PRESENCE_PATH := "user://server_presence.cfg"
const SERVER_WHISPER_PATH := "user://server_whispers.cfg"
const CLIENT_SOCIAL_PATH := "user://social_client.cfg"
const SOCIAL_PRESENCE_SEC := 10.0
const SOCIAL_POLL_SEC := 2.0
const LOCAL_ROSTER_PATH := "user://roster_local.cfg"
var my_char_id := ""
var my_best_floor := 0
var my_duel_wins := 0
var my_duel_losses := 0
var my_guild_id := ""
var my_guild_tag := ""
var account_roster: Array = []
var roster_synced_online := false
var _roster_mode := false
var _roster_pending_op := {}
## Server-side per-peer account/character bindings, quests, and guilds
var _peer_account_keys := {}   # peer_id -> account_key
var _peer_char_ids := {}       # peer_id -> char_id
var _peer_quests := {}         # peer_id -> quest state dict
var _peer_pinned := {}         # peer_id -> Array[String]
var _peer_best_floor := {}     # peer_id -> int
var _peer_levels := {}         # peer_id -> {level, exp}; the server's own copy per player
var _peer_duel_stats := {}     # peer_id -> {wins, losses}
var _guilds := {}              # guild_id -> guild dict (persisted in SERVER_GUILDS_PATH)
var _guild_invites := {}       # peer_id -> Array[{guild_id, guild_name, guild_tag, nation, from_name}]
var _guilds_loaded := false
var _guilds_dirty := false
## Client mirror of quests & guild
var my_quests: Dictionary = QuestRules.default_state()
var my_pinned_quests: Array = QuestRules.default_pinned()
var my_guild := {}
var my_guild_invites: Array = []
var _friend_books := {}
var _wallet_links := {}
var _parties := {}
var _presence := {}
var _social_presence_accum := 0.0
var _social_poll_accum := 0.0
var _social_whisper_accum := 0.0
var _social_snap_hash := {}
var _social_synced_once := false
var _leader_follow_tower := false
var _social_switching := false
var my_social_key := ""
var my_friends: Array = []
var my_friend_incoming: Array = []
var my_friend_outgoing: Array = []
var my_blocked: Array = []
var my_blocked_by: Array = []
var my_party: Dictionary = {}
var my_party_invites: Array = []
var last_whisper_name := ""
## Unified MMORPG progression, RPG gear, materials, NPC quests, zones & ground loot
var my_level := 1
var my_exp := 0
var my_equipment: Dictionary = ItemRules.empty_equipment()
var my_inventory: Array = []
var my_materials: Dictionary = {}
var my_npc_quests: Dictionary = QuestRules.default_npc_state()
var focused_npc_quest_id := ""
var my_zone_id := ZoneRules.ZONE_CASTLE
var my_dungeon_pvp := false
var my_dungeon_floor := 1
var my_dungeon_portal_until := 0.0
## Zone the menu Map wants after the next join (paid fast travel). Cleared
## by the world once the request fires.
var pending_fast_travel_zone := ""
var auto_loot := true
var c_ground_drops := {}       # drop_id -> drop dict visible in my current zone
## Server-side per-peer MMORPG state
var _peer_npc_quests := {}     # peer_id -> npc_quests state dict
var _peer_zones := {}          # peer_id -> zone_id
var _peer_dungeon_pvp := {}    # peer_id -> bool
var _peer_dungeon_travel_at := {} # peer_id -> {key, t} duplicate-travel guard
var _peer_dungeon_floor := {}  # peer_id -> int (1..5)
var _ground_drops := {}        # drop_id -> ground drop dict
var _next_drop_id := 1
var _loot_rng := RandomNumberGenerator.new()
var _loot_tick_accum := 0.0


func _init() -> void:
	_mount_assets_pack()


func _mount_assets_pack() -> void:
	if not OS.has_feature("template"):
		return
	var assets_pck := OS.get_environment("LIBER_ASSETS_PCK").strip_edges()
	if assets_pck.is_empty():
		var exe_dir := OS.get_executable_path().get_base_dir()
		assets_pck = exe_dir.path_join("liber-mmo_assets.pck")
	if not assets_pck.is_empty():
		# replace_files=false ensures small code/UI overrides in the main .pck win.
		ProjectSettings.load_resource_pack(assets_pck, false)


func _ready() -> void:
	_release_tab_from_menus()
	_eth_rng.randomize()
	if DisplayServer.get_name() != "headless":
		_migrate_legacy_userdata()
	_load_client_auth_from_env()
	settings = SettingsStore.load_settings()
	server_region = ServerRegionRules.sanitize_region_id(settings.get("server_region", ServerRegionRules.DEFAULT_REGION_ID))
	if not _env_server_host_override:
		server_address = ServerRegionRules.host_for_region(server_region, DEFAULT_SERVER_HOST)
	_voice_setup()
	mmorpg_feedback.connect(_note_bug_feedback)
	quest_feedback.connect(_note_bug_feedback)
	if not ("--lang=" in " ".join(OS.get_cmdline_user_args())):
		lang = str(settings.get("lang", Locale.DEFAULT))
	if DisplayServer.get_name() != "headless":
		SettingsStore.apply_audio_to_engine(settings)
		call_deferred("_apply_initial_video_settings")
		_loading_screen = LoadingScreen.new()
		_loading_screen.name = "LoadingScreen"
		add_child(_loading_screen)
		load_local_roster()


func _apply_initial_video_settings() -> void:
	SettingsStore.apply_video_to_engine(settings, get_viewport())


## One-time migration from legacy user:// app directory ("LiberEther MMO")
## into the current app directory ("Dungeons and Wars") so players keep local
## characters, session, and settings across the Build 36+ rename without
## clobbering any characters already created under the new name.
func _migrate_legacy_userdata() -> void:
	var cur_dir := OS.get_user_data_dir()
	var legacy_dir := cur_dir.get_base_dir().path_join("LiberEther MMO")
	if legacy_dir == cur_dir:
		return
	var marker_path := "user://legacy_migrated.cfg"
	var marker := ConfigFile.new()
	if marker.load(marker_path) == OK and bool(marker.get_value("migration", "done", false)):
		return
	# Copy simple config files only if absent in the current user:// folder.
	for fname in ["settings.cfg", "session.cfg"]:
		var cur_cfg := ConfigFile.new()
		if cur_cfg.load("user://" + fname) == OK:
			continue
		var old_cfg := ConfigFile.new()
		if old_cfg.load(legacy_dir.path_join(fname)) == OK:
			old_cfg.save("user://" + fname)
	# Merge local character roster: keep all current slots and append missing
	# legacy slots (by char_id) up to the roster cap.
	var old_roster := ConfigFile.new()
	if old_roster.load(legacy_dir.path_join("roster_local.cfg")) == OK:
		var new_roster := ConfigFile.new()
		new_roster.load(LOCAL_ROSTER_PATH)
		var changed := false
		for sec in old_roster.get_sections():
			if not old_roster.has_section_key(sec, "slots"):
				continue
			var old_slots := CharacterRosterRules.sanitize_roster(old_roster.get_value(sec, "slots", []))
			if old_slots.is_empty():
				continue
			var cur_slots := CharacterRosterRules.sanitize_roster(new_roster.get_value(sec, "slots", []))
			var seen := {}
			for s in cur_slots:
				seen[str((s as Dictionary).get("id", ""))] = true
			var sec_changed := false
			for s in old_slots:
				var sid := str((s as Dictionary).get("id", ""))
				if sid.is_empty() or seen.has(sid):
					continue
				if cur_slots.size() >= CharacterRosterRules.MAX_SLOTS:
					break
				cur_slots.append(s)
				seen[sid] = true
				sec_changed = true
			if sec_changed:
				new_roster.set_value(sec, "slots", CharacterRosterRules.sanitize_roster(cur_slots))
				changed = true
		if changed:
			new_roster.save(LOCAL_ROSTER_PATH)
	marker.set_value("migration", "done", true)
	marker.save(marker_path)


func update_settings(patch: Dictionary, save_disk: bool = true) -> void:
	var merged := settings.duplicate(true)
	for k in patch.keys():
		merged[k] = patch[k]
	settings = SettingsStore.sanitize(merged)
	lang = str(settings["lang"])
	voice_apply_settings()
	if DisplayServer.get_name() != "headless":
		SettingsStore.apply_audio_to_engine(settings)
		SettingsStore.apply_video_to_engine(settings, get_viewport())
		if AudioDirector != null and AudioDirector.has_method("apply_settings"):
			AudioDirector.apply_settings(settings)
	if save_disk and DisplayServer.get_name() != "headless":
		SettingsStore.save_settings(settings)
	settings_changed.emit()


func reset_settings() -> void:
	update_settings(SettingsStore.defaults(), true)


func has_seen_intro() -> bool:
	return SettingsStore.has_seen_intro(settings, auth_wallet, IntroLoreData.CHRONICLE_REV)


func mark_intro_seen() -> void:
	update_settings(SettingsStore.mark_intro_seen_patch(settings, auth_wallet, IntroLoreData.CHRONICLE_REV), true)


func has_confirmed_server_region() -> bool:
	return bool(settings.get("server_region_confirmed", false))


func select_server_region(region_id: String, custom_host: String = "") -> void:
	server_region = ServerRegionRules.sanitize_region_id(region_id)
	var clean_custom := custom_host.strip_edges()
	if not clean_custom.is_empty() and not is_strict_online_build():
		server_address = clean_custom
	elif not _env_server_host_override:
		server_address = ServerRegionRules.host_for_region(server_region, DEFAULT_SERVER_HOST)
	update_settings({
		"server_region": server_region,
		"server_region_confirmed": true,
	}, true)


func show_loading(message: String) -> void:
	if _loading_screen != null:
		_loading_screen.show_loading(message)


func set_loading_status(message: String) -> void:
	if _loading_screen != null:
		_loading_screen.set_status(message)


func hide_loading() -> void:
	if _loading_screen != null:
		_loading_screen.hide_loading()


func is_loading() -> bool:
	return _loading_screen != null and _loading_screen.is_showing()


## Tab and Shift+Tab are battle target keys. The engine's focus walk uses
## the same keys, which is what lights up menu and HUD buttons.
func _release_tab_from_menus() -> void:
	for action in ["ui_focus_next", "ui_focus_prev"]:
		if not InputMap.has_action(action):
			continue
		var drop: Array[InputEvent] = []
		for event in InputMap.action_get_events(action):
			if not (event is InputEventKey):
				continue
			var key := event as InputEventKey
			if key.keycode == KEY_TAB or key.physical_keycode == KEY_TAB:
				drop.append(event)
		for event in drop:
			InputMap.action_erase_event(action, event)


func _load_client_auth_from_env() -> void:
	var host_override := OS.get_environment("LIBER_MMO_SERVER_HOST").strip_edges()
	if not host_override.is_empty():
		server_address = host_override
		_env_server_host_override = true
	var launcher_flag := OS.get_environment("LIBER_LAUNCHER_ACTIVE").strip_edges()
	if launcher_flag == "1" or launcher_flag.to_lower() == "true":
		launched_via_launcher = true
	var raw_update := OS.get_environment("LIBER_UPDATE_STATE").strip_edges()
	if not raw_update.is_empty():
		OS.set_environment("LIBER_UPDATE_STATE", "")
		_apply_update_state_json(raw_update)
	var raw_friends := OS.get_environment("LIBER_WALLET_FRIENDS").strip_edges()
	if not raw_friends.is_empty():
		auth_friends_claim = raw_friends
		OS.set_environment("LIBER_WALLET_FRIENDS", "")
	var raw_nfts := OS.get_environment("LIBER_WALLET_NFTS").strip_edges()
	if not raw_nfts.is_empty():
		auth_nfts_claim = raw_nfts
		OS.set_environment("LIBER_WALLET_NFTS", "")
	var raw_ticket := OS.get_environment("LIBER_AUTH_TICKET").strip_edges()
	if raw_ticket.is_empty():
		return
	auth_ticket = raw_ticket
	# Clear from process environment once loaded into memory so child processes
	# or diagnostics cannot read the ticket out of env.
	OS.set_environment("LIBER_AUTH_TICKET", "")
	var meta := AuthTicket.peek_payload(auth_ticket)
	var w := str(meta.get("w", "")).strip_edges().to_lower()
	if AuthTicket.is_valid_wallet(w):
		auth_wallet = w
		auth_display_name = AuthTicket.sanitize_name(str(meta.get("n", "")), w)
		auth_pass_exp = int(meta.get("pe", 0))
		auth_ticket_exp = int(meta.get("te", 0))
		my_name = auth_display_name


func _apply_update_state_json(raw_json: String) -> void:
	var parsed: Variant = JSON.parse_string(raw_json)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	remote_build_id = str(data.get("remote_build", "")).strip_edges()
	remote_update_available = bool(data.get("update_available", false))
	if not remote_build_id.is_empty() and remote_build_id != BUILD_ID:
		remote_update_available = true
	remote_checked_at = int(data.get("checked_at", 0))
	var rels: Variant = data.get("releases", [])
	if typeof(rels) == TYPE_ARRAY:
		remote_releases = (rels as Array).duplicate(true)


func request_check_updates() -> bool:
	if not launched_via_launcher:
		return false
	close_peer()
	get_tree().quit(CHECK_UPDATE_EXIT)
	return true


func has_client_auth() -> bool:
	if auth_ticket.is_empty() or not AuthTicket.is_valid_wallet(auth_wallet):
		return false
	var now := int(Time.get_unix_time_from_system())
	return auth_pass_exp > now and auth_ticket_exp > now


func is_strict_online_build() -> bool:
	# Exported Mac/Windows builds, and any client that already holds a live
	# LiberPass ticket, join the public host. Editor runs with no ticket stay local.
	return not autotest and (OS.has_feature("template") or has_client_auth())


func get_ping_ms() -> int:
	if preview or is_server or not is_client_connected():
		return -1
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		var enet_peer := (peer as ENetMultiplayerPeer).get_peer(1)
		if enet_peer != null:
			return int(round(enet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	return -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		close_peer()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if not is_server and not preview and not autotest and is_client_connected() and not auth_wallet.is_empty():
			request_wallet_sync(false)


func wallet_unlocked_nfts() -> Array:
	var out: Array = []
	for n in wallet_nfts:
		if typeof(n) == TYPE_DICTIONARY and not bool((n as Dictionary).get("locked", false)):
			out.append(n)
	return out


func request_wallet_sync(force: bool = false) -> bool:
	if preview or is_server or autotest or not is_client_connected() or auth_wallet.is_empty():
		return false
	var now_ms := Time.get_ticks_msec()
	var cooldown_ms := 1500 if force else 3000
	if _wallet_sync_requested_at_ms > 0 and (now_ms - _wallet_sync_requested_at_ms) < cooldown_ms:
		return false
	_wallet_sync_requested_at_ms = now_ms
	_wallet_sync_timeout_ms = now_ms + 7000
	wallet_sync_pending = true
	wallet_changed.emit()
	server_request_wallet_sync.rpc_id(1)
	return true


func _exit_tree() -> void:
	close_peer()


func _local_time() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0


func _advance_sim_clock(capped: float) -> void:
	var now_usec := Time.get_ticks_usec()
	if _sim_wall_usec <= 0 or now_usec < _sim_wall_usec:
		_sim_wall_usec = now_usec
		sim_clock += capped
		return
	var real_dt := clampf(float(now_usec - _sim_wall_usec) / 1000000.0, 0.0, 1.0)
	_sim_wall_usec = now_usec
	sim_clock += real_dt


func _advance_client_clock(capped: float) -> void:
	var now_usec := Time.get_ticks_usec()
	if _client_wall_usec <= 0 or now_usec < _client_wall_usec:
		_client_wall_usec = now_usec
		c_sim_clock += capped
		return
	var real_dt := clampf(float(now_usec - _client_wall_usec) / 1000000.0, 0.0, 1.0)
	_client_wall_usec = now_usec
	c_sim_clock += real_dt


func _sync_client_server_clock(server_t: float) -> void:
	var res := NetInterp.sync_clock_monotonic(_net_clock_state, _local_time(), server_t)
	_net_clock_has = bool(_net_clock_state.get("has", false))
	_net_clock_offset = float(_net_clock_state.get("offset", 0.0))
	c_sim_clock = maxf(c_sim_clock, float(res.get("clock", c_sim_clock)))


func net_server_clock() -> float:
	if _net_clock_has:
		return _local_time() - _net_clock_offset
	return c_sim_clock


func close_peer() -> void:
	if is_server and _store != null:
		for pid in players.keys():
			_srv_persist_peer_character(int(pid), false)
		_store.flush(true)
		_store.wait_pending_io()
	_pawn_last_sync.clear()
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	multiplayer.multiplayer_peer = null
	_voice_reset_client()
	ready_peers.clear()
	_pending_ready_peers.clear()
	_pending_kicks.clear()
	_peer_connect_clock.clear()
	_peer_timeout_due.clear()
	_peer_wallet_nfts_synced_at.clear()
	_peer_wallet_sync_req_at.clear()
	wallet_sync_pending = false
	_registered_self = false
	_world_ready_sent = false
	_gm_race_toast_shown = false
	_net_clock_has = false
	_net_clock_offset = 0.0
	_net_clock_state = NetInterp.new_clock_state()
	_sim_wall_usec = 0
	_client_wall_usec = 0
	c_sim_clock = 0.0
	_tower_proj_floors.clear()
	c_castle_known = false
	c_server_mmorpg = false
	c_ground_drops.clear()
	_roster_mode = false
	_roster_pending_op = {}
	war_demo = false
	_war_demo_room = WarDemoRoomRules.create_state()
	c_war_demo_room = WarDemoRoomRules.create_state()
	_relic_carry = RelicCarryRules.create_state(0.0)
	c_relic_carry = RelicCarryRules.create_state(0.0)


func is_peer_connected(peer_id: int) -> bool:
	if not (is_server and multiplayer.is_server()) or multiplayer.multiplayer_peer == null:
		return false
	if peer_id <= 1:
		return false
	return peer_id in multiplayer.get_peers()


func is_peer_live(peer_id: int) -> bool:
	return is_peer_connected(peer_id) and players.has(peer_id) and ready_peers.has(peer_id)


func live_peers() -> Array[int]:
	var out: Array[int] = []
	if not (is_server and multiplayer.is_server()) or multiplayer.multiplayer_peer == null:
		return out
	var connected := multiplayer.get_peers()
	for id in ready_peers.keys():
		var pid := int(id)
		if pid > 1 and players.has(pid) and pid in connected:
			out.append(pid)
	return out


func is_client_connected() -> bool:
	if preview or is_server:
		return false
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _world_node() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("world")


func _pawn_node(pawn_id: int) -> CharacterBody3D:
	var world := _world_node()
	if world == null:
		return null
	var root: Node = world.get("players_root")
	if root == null:
		return null
	var node := root.get_node_or_null(str(pawn_id))
	if node == null and preview and pawn_id == 1:
		node = root.get_node_or_null("preview")
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return null
	return node as CharacterBody3D


func start_server(tower_mode: bool = false, port: int = PORT, force_auth: bool = false, pvp_mode: bool = false, mmorpg_mode: bool = false, war_demo_mode: bool = false) -> Error:
	close_peer()
	preview = false
	war_demo = war_demo_mode and not tower_mode
	mmorpg = mmorpg_mode and not tower_mode and not war_demo
	tower = tower_mode
	tower_pvp = tower_mode and pvp_mode
	if mmorpg:
		castle_lock = true
	if war_demo:
		castle_lock = false
		_war_demo_room = WarDemoRoomRules.create_state()
		c_war_demo_room = WarDemoRoomRules.create_state()
		_relic_carry = RelicCarryRules.create_state(0.0)
		c_relic_carry = RelicCarryRules.create_state(0.0)
		_relic_carry_sync_accum = 0.0
		_war_demo_sync_accum = 0.0
	else:
		_relic_carry = RelicCarryRules.create_state(ZoneRules.zone_y(ZoneRules.ZONE_WAR) if mmorpg else 0.0)
		c_relic_carry = _relic_carry.duplicate(true)
	_peer_levels.clear()
	_peer_npc_quests.clear()
	_peer_zones.clear()
	_ground_drops.clear()
	_next_drop_id = 1
	_loot_rng.randomize()
	is_server = true
	_tower_closing = false
	server_port = port
	_auth_secret = OS.get_environment("LIBER_MMO_AUTH_SECRET").strip_edges()
	require_auth = force_auth or not _auth_secret.is_empty()
	if require_auth and _auth_secret.is_empty():
		print("[game] auth required but LIBER_MMO_AUTH_SECRET is not set")
		is_server = false
		return ERR_UNAUTHORIZED
	_store = ServerStore.new(
		ServerStore.DEFAULT_ROSTER_PATH,
		ServerStore.DEFAULT_AUCTION_PATH,
		ServerStore.DEFAULT_NAMES_PATH,
		not autotest,
		ServerStore.DEFAULT_ECONOMY_PATH if not tower else "user://server_economy_tower.cfg"
	)
	_store.load_all()
	var saved_economy := _store.get_economy()
	castle_box = int(saved_economy["castle_box"])
	sleth_staker_pool = int(saved_economy["sleth_staker_pool"])
	_castle_war = _store.get_castle_war_state()
	_mmo_war_active = false
	_castle_war_gm_override = false
	_war_superchat_last.clear()
	_castle_war_dirty = false
	if mmorpg:
		_srv_init_castle_war_on_boot()
	players.clear()
	npcs.clear()
	_wallets.clear()
	_peer_wallets.clear()
	_wallet_peers.clear()
	_account_wallets.clear()
	_war_ready_peers.clear()
	_duel_invites.clear()
	_active_duels.clear()
	_peer_duel.clear()
	_duel_board.clear()
	_trade_invites.clear()
	_active_trades.clear()
	_peer_trade.clear()
	_auction_state = _store.get_auction_state()
	peacetime_left = peacetime_seconds
	_castle_sync_dirty = true
	_next_proj_id = 1
	_pawn_sync_accum = 0.0
	if tower_mode:
		tower_floor = 1
		tower_hold = false
		tower_stairs_open = false
		tower_perfect_party = false
		_tower_sync_dirty = true
		match_phase = "em_jogo"
	var peer := ENetMultiplayerPeer.new()
	# Leave a couple of handshake slots above MAX_PLAYERS in Tower mode so a
	# 7th player receives an explicit "tower_full" message instead of a timeout.
	# Shared Tower & Unified MMORPG soft-cap around SERVER_CAP; War keeps MAX_PLAYERS.
	var cap := TowerData.SERVER_CAP if (tower_mode or mmorpg) else MAX_PLAYERS
	var err := peer.create_server(port, cap)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var mode_tag := ""
	if war_demo:
		mode_tag = " (war-demo)"
	elif mmorpg:
		mode_tag = " (mmorpg)"
	elif tower_mode:
		mode_tag = " (tower pvp)" if tower_pvp else " (tower)"
	print("[game] server listening on port %d%s%s" % [port, mode_tag, " (auth)" if require_auth else ""])
	return OK


func start_tower_server(port: int = PORT, force_auth: bool = false, pvp_mode: bool = false) -> Error:
	return start_server(true, port, force_auth, pvp_mode)


func start_war_demo_server(port: int = WAR_DEMO_PORT, force_auth: bool = false) -> Error:
	return start_server(false, port, force_auth, false, false, true)


func start_client(address: String, tower_mode: bool = false, port: int = PORT, is_reconnect: bool = false, roster_mode: bool = false, war_demo_mode: bool = false) -> Error:
	close_peer()
	_roster_mode = roster_mode
	preview = false
	war_demo = war_demo_mode and not tower_mode
	tower = tower_mode
	tower_pvp = tower_mode and port == TowerData.PVP_PORT
	is_server = false
	_tower_closing = false
	tower_join_error = ""
	tower_hold = false
	tower_stairs_open = false
	tower_perfect_party = false
	players.clear()
	npcs.clear()
	castle_preview = false
	_war_demo_room = WarDemoRoomRules.create_state()
	c_war_demo_room = WarDemoRoomRules.create_state()
	_relic_carry = RelicCarryRules.create_state(0.0)
	c_relic_carry = RelicCarryRules.create_state(0.0)
	c_my_duel.clear()
	c_my_trade.clear()
	c_duel_leaderboard.clear()
	c_auction_listings.clear()
	c_auction_mail.clear()
	c_war_ready_count = 0
	c_my_war_ready = false
	c_castle_active = false
	c_castle_known = false
	c_war_counting = false
	my_social_key = ""
	my_friends.clear()
	my_friend_incoming.clear()
	my_friend_outgoing.clear()
	my_blocked.clear()
	my_blocked_by.clear()
	my_party.clear()
	my_party_invites.clear()
	last_whisper_name = ""
	_social_synced_once = false
	server_address = address
	server_port = port
	if not is_reconnect:
		_join_last_host = address
		_join_last_port = port
		_join_last_tower = tower_mode
		_join_reconnect_used = false
		_join_was_rejected = false
		last_disconnect_error = ""
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	var srv_peer := peer.get_peer(1)
	if srv_peer != null:
		# Give the client plenty of breathing room while loading shaders/assets on entry.
		srv_peer.set_timeout(64, 30000, 60000)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	print("[game] connecting to %s:%d%s" % [address, port, " (tower)" if tower_mode else ""])
	return OK


func start_tower_client(address: String, port: int = PORT) -> Error:
	return start_client(address, true, port)


func start_war_demo_client(address: String, port: int = WAR_DEMO_PORT) -> Error:
	return start_client(address, false, port, false, false, true)


func _release_peer_auth(peer_id: int) -> void:
	_peer_wallet_nfts.erase(peer_id)
	_peer_wallet_nfts_synced_at.erase(peer_id)
	_peer_wallet_sync_req_at.erase(peer_id)
	if not _peer_wallets.has(peer_id):
		return
	var w := str(_peer_wallets[peer_id])
	_peer_wallets.erase(peer_id)
	if _wallets.has(peer_id) and not w.is_empty():
		_account_wallets[w] = (_wallets[peer_id] as Dictionary).duplicate(true)
	if int(_wallet_peers.get(w, 0)) == peer_id:
		_wallet_peers.erase(w)


func _on_peer_connected(id: int) -> void:
	# Log the remote address and give the joining peer a patient loading timeout
	# until a short grace period after world_ready; _process_peer_timeouts tightens after.
	_peer_connect_clock[id] = sim_clock
	if is_server and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var enet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
		if enet_peer != null:
			enet_peer.set_timeout(64, 30000, 60000)
			var remote := str(enet_peer.get_remote_address())
			var remote_port := int(enet_peer.get_remote_port())
			print("[game] peer %d from %s:%d" % [id, remote, remote_port])


func _apply_peer_wan_timeout(peer_id: int) -> void:
	# WAN-friendly timeout once the peer is fully in-world and past entry grace.
	if not (is_server and multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		return
	var enet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer_id)
	if enet_peer != null:
		enet_peer.set_timeout(32, 10000, 30000)


func _process_peer_timeouts() -> void:
	if _peer_timeout_due.is_empty():
		return
	var due: Array = []
	for pid in _peer_timeout_due:
		if float(_peer_timeout_due[pid]) <= sim_clock:
			due.append(int(pid))
	for pid in due:
		_peer_timeout_due.erase(pid)
		if is_peer_live(pid):
			_apply_peer_wan_timeout(pid)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var age := maxf(0.0, sim_clock - float(_peer_connect_clock.get(id, sim_clock)))
	var was_ready := ready_peers.has(id)
	var was_registered := players.has(id)
	var disc_acc := str(_peer_account_keys.get(id, ""))
	var disc_cid := str(_peer_char_ids.get(id, ""))
	var disc_name := str((players.get(id, {}) as Dictionary).get("name", ""))
	if was_registered:
		_srv_persist_peer_character(id, true)
		if not autotest and not disc_acc.is_empty() and not disc_cid.is_empty():
			_srv_emit_audit(disc_acc, disc_cid, disc_name, "char_lifecycle", "logout", {}, {}, false)
	var left_key := _guild_member_key(id) if _peer_account_keys.has(id) or _peer_char_ids.has(id) else ""
	_peer_connect_clock.erase(id)
	_peer_timeout_due.erase(id)
	_peer_account_keys.erase(id)
	_peer_char_ids.erase(id)
	_peer_quests.erase(id)
	_peer_pinned.erase(id)
	_peer_best_floor.erase(id)
	_peer_levels.erase(id)
	_peer_npc_quests.erase(id)
	_peer_zones.erase(id)
	_peer_dungeon_pvp.erase(id)
	_peer_dungeon_travel_at.erase(id)
	_peer_dungeon_floor.erase(id)
	_peer_duel_stats.erase(id)
	_guild_invites.erase(id)
	_chat_history.erase(id)
	_voice_peer_left(id)
	_social_snap_hash.erase(id)
	_on_peer_left_castle_systems(id)
	_pending_kicks.erase(id)
	_pending_ready_peers.erase(id)
	ready_peers.erase(id)
	_war_ready_peers.erase(id)
	_castle_sync_dirty = true
	_release_peer_auth(id)
	var had := players.has(id)
	if had:
		players.erase(id)
	if war_demo:
		_srv_on_war_demo_peer_left(id)
	_wallets.erase(id)
	print("[game] peer %d disconnected after %.1fs (registered=%s ready=%s players=%d)" % [id, age, str(was_registered), str(was_ready), players.size()])
	if had:
		_sync_players()
	if not autotest and was_registered:
		_srv_write_presence_heartbeat()
		_broadcast_guild_updates_for_online()
		_match_dirty = true
	var world := _world_node()
	if world != null and world.has_method("despawn_player"):
		world.despawn_player(id)
	if world != null and world.has_method("prune_empty_mmorpg_dungeons"):
		world.prune_empty_mmorpg_dungeons()
	if not left_key.is_empty() and not autotest:
		_srv_drop_presence(left_key)
	if tower and had:
		recompute_perfect_party()
		_tower_sync_dirty = true
		if world != null and world.has_method("on_tower_player_left"):
			world.on_tower_player_left(id)
		if players.is_empty() and not autotest:
			_srv_reload_parties()
			_parties = PartyRules.release_port(_parties, server_port)
			_srv_save_parties()


func _on_connected_to_server() -> void:
	_social_switching = false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var srv_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		if srv_peer != null:
			srv_peer.set_timeout(64, 30000, 60000)
	if _roster_mode:
		_dispatch_pending_roster_op()
		return
	if _registered_self:
		return
	_registered_self = true
	var world_in_tree := _world_node() != null
	if world_in_tree:
		_world_ready_sent = true
		_maybe_gm_race_toast()
	register.rpc_id(1, my_name, my_faction, my_class, my_evolutions, wallet_payload(), tower, BUILD_ID, world_in_tree, auth_ticket, CharacterAppearance.sanitize(my_appearance), my_char_id, auth_friends_claim, auth_nfts_claim)


## Called from World._ready() on a connected client once the scene is mounted.
func notify_world_ready() -> void:
	if preview or is_server or _world_ready_sent:
		return
	if not is_client_connected():
		return
	if not _registered_self:
		_registered_self = true
		_world_ready_sent = true
		register.rpc_id(1, my_name, my_faction, my_class, my_evolutions, wallet_payload(), tower, BUILD_ID, true, auth_ticket, CharacterAppearance.sanitize(my_appearance), my_char_id, auth_friends_claim, auth_nfts_claim)
		_maybe_gm_race_toast()
		return
	_world_ready_sent = true
	client_world_ready.rpc_id(1)
	_maybe_gm_race_toast()


func _on_connection_failed() -> void:
	if _social_switching:
		_social_switching = false
		hide_loading()
		close_peer()
		get_tree().call_group("world", "connection_lost")
		return
	if _roster_mode:
		_finish_roster_offline_fallback()
		return
	print("[game] connection failed")
	close_peer()
	get_tree().call_group("world", "connection_lost")


func _on_server_disconnected() -> void:
	if _social_switching:
		return
	if _roster_mode:
		_roster_mode = false
		_roster_pending_op = {}
		close_peer()
		return
	print("[game] server disconnected")
	close_peer()
	players.clear()
	npcs.clear()
	tower_perfect_party = false
	players_changed.emit()
	get_tree().call_group("world", "connection_lost")


func _reject_peer(sender: int, reason: String) -> void:
	ready_peers.erase(sender)
	_release_peer_auth(sender)
	var had := players.has(sender)
	players.erase(sender)
	_wallets.erase(sender)
	if had:
		_sync_players()
		var world := _world_node()
		if world != null and world.has_method("despawn_player"):
			world.despawn_player(sender)
	if is_peer_connected(sender):
		reject_join.rpc_id(sender, reason)
		_pending_kicks[sender] = sim_clock + 0.35


@rpc("authority", "call_remote", "reliable")
func join_accepted_rpc() -> void:
	join_accepted.emit()


@rpc("authority", "call_remote", "reliable")
func reject_join(reason: String) -> void:
	print("[game] join rejected: %s" % reason)
	_join_was_rejected = true
	hide_loading()
	tower_join_error = reason
	tower = false
	tower_pvp = false
	tower_hold = false
	tower_perfect_party = false
	close_peer()
	players.clear()
	npcs.clear()
	join_rejected.emit(reason)
	get_tree().call_group("world", "connection_lost")


@rpc("any_peer", "call_remote", "reliable")
func register(p_name: String, p_faction: String, p_class: String, p_evolutions: String, p_wallet: Dictionary = {}, expect_tower: bool = false, p_build: String = "", world_ready: bool = false, p_auth_ticket: String = "", p_appearance: Dictionary = {}, p_char_id: String = "", p_friends_claim: String = "", p_nfts_claim: String = "") -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender):
		return
	if p_build != BUILD_ID:
		_reject_peer(sender, ChangelogData.update_required_reason(p_build, BUILD_ID))
		return
	if expect_tower != tower:
		_reject_peer(sender, "tower_wrong_mode" if expect_tower else "war_wrong_mode")
		return
	var auth_wallet_addr := ""
	var enforced_name := p_name
	if require_auth:
		# LiberPass proves the wallet. The build check above is what blocks an old client.
		# The ticket's own build stamp comes from the wallet and can lag this server.
		var auth_res := AuthTicket.verify(p_auth_ticket, _auth_secret)
		if not bool(auth_res.get("ok", false)):
			_reject_peer(sender, str(auth_res.get("error", "auth_invalid")))
			return
		auth_wallet_addr = str(auth_res.get("wallet", ""))
		enforced_name = str(auth_res.get("name", ""))
		var existing_peer := int(_wallet_peers.get(auth_wallet_addr, 0))
		if existing_peer > 0 and existing_peer != sender and is_peer_connected(existing_peer):
			_reject_peer(sender, "already_online")
			return
	if tower and players.size() >= TowerData.SERVER_CAP and not players.has(sender):
		_reject_peer(sender, "tower_full")
		return
	var acc_key := CharacterRosterRules.account_key(auth_wallet_addr, p_name)
	var saved_slot := {}
	# Always refresh this account from disk so characters created or leveled on
	# another process (Castle 7777 <-> Tower 7778/7779) are immediately visible.
	var srv_roster := _srv_load_account_roster(acc_key, true)
	if not p_char_id.is_empty():
		saved_slot = CharacterRosterRules.find_slot(srv_roster, p_char_id)
		if saved_slot.is_empty() and srv_roster.size() < CharacterRosterRules.MAX_SLOTS:
			var auto_name := p_name if not p_name.strip_edges().is_empty() else enforced_name
			var created := _srv_create_character_slot(acc_key, auto_name, p_faction, p_class, p_appearance)
			if bool(created.get("ok", false)):
				saved_slot = created["slot"]
			else:
				srv_roster = _srv_load_account_roster(acc_key, true)
				saved_slot = CharacterRosterRules.find_slot(srv_roster, p_char_id)
				if saved_slot.is_empty():
					var lower_auto := CharacterRosterRules.sanitize_name(auto_name).to_lower()
					for s in srv_roster:
						if typeof(s) == TYPE_DICTIONARY and str((s as Dictionary).get("name", "")).to_lower() == lower_auto:
							saved_slot = s
							break
	elif not srv_roster.is_empty():
		var lower_req := CharacterRosterRules.sanitize_name(p_name).to_lower()
		for s in srv_roster:
			if typeof(s) == TYPE_DICTIONARY and str((s as Dictionary).get("name", "")).to_lower() == lower_req:
				saved_slot = s
				break
	var clean_name := (str(saved_slot.get("name", "")) if not saved_slot.is_empty() else enforced_name).strip_edges().substr(0, 16)
	if clean_name.is_empty():
		clean_name = "Player%d" % sender
	var faction := str(saved_slot.get("faction", p_faction)) if not saved_slot.is_empty() else p_faction
	if not FACTIONS.has(faction):
		faction = "aethor"
	var class_code := SkillData.normalize_class(str(saved_slot.get("class", p_class)) if not saved_slot.is_empty() else p_class)
	var start_level := clampi(int(saved_slot.get("level", saved_slot.get("tower_level", 1))), 1, LevelRules.MAX_LEVEL)
	var start_exp := maxi(0, int(saved_slot.get("exp", saved_slot.get("tower_exp", 0))))
	if start_level >= LevelRules.MAX_LEVEL:
		start_exp = 0
	# A saved character keeps the picks the server stored, never the client's.
	var raw_evo := str(saved_slot.get("evolutions", "")) if not saved_slot.is_empty() else p_evolutions
	var evo_str := SkillData.sanitize_evolutions(class_code, raw_evo)
	if skill_progression_enforced():
		evo_str = SkillProgressionRules.filter_evolutions_for_level(class_code, evo_str, start_level)
	var app_dict := CharacterRosterRules.merge_locked_appearance(saved_slot.get("appearance", {}), p_appearance) if not saved_slot.is_empty() else CharacterAppearance.sanitize(p_appearance)
	if require_auth and not auth_wallet_addr.is_empty():
		_peer_wallets[sender] = auth_wallet_addr
		_wallet_peers[auth_wallet_addr] = sender
	_peer_account_keys[sender] = acc_key
	var bound_char_id := str(saved_slot.get("id", p_char_id))
	_peer_char_ids[sender] = bound_char_id
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	if tower and not autotest:
		_srv_reload_parties()
		var gate := PartyRules.admission(_parties, server_port, mkey)
		if not bool(gate.get("ok", false)):
			_reject_peer(sender, str(gate.get("error", "tower_party_reserved")))
			return
		if bool(gate.get("claim", false)):
			_parties = gate.get("parties", _parties)
			_srv_save_parties()
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var gtag := str((_guilds.get(gid, {}) as Dictionary).get("tag", "")) if not gid.is_empty() else ""
	var start_zone := ZoneRules.playable_zone(str(saved_slot.get("zone_id", ZoneRules.ZONE_CASTLE))) if mmorpg else ZoneRules.ZONE_CASTLE
	if start_zone == ZoneRules.ZONE_WAR or start_zone == ZoneRules.ZONE_TOWER or DungeonRules.is_dungeon_zone(start_zone):
		start_zone = ZoneRules.ZONE_CASTLE
	var start_learned := SkillProgressionRules.default_learned_skills()
	if not saved_slot.is_empty():
		if saved_slot.has("learned_skills"):
			start_learned = SkillProgressionRules.sanitize_learned_skills(saved_slot.get("learned_skills", []), start_level)
		else:
			start_learned = SkillProgressionRules.default_learned_skills_for_level(start_level)
	players[sender] = {
		"name": clean_name,
		"faction": faction,
		"class": class_code,
		"evolutions": evo_str,
		"learned_skills": start_learned,
		"appearance": app_dict,
		"guild_id": gid,
		"guild_tag": gtag,
		"social_key": mkey,
		"zone_id": start_zone,
		"level": start_level,
	}
	if war_demo:
		_srv_on_war_demo_peer_joined(sender, clean_name, class_code)
	_peer_quests[sender] = QuestRules.sanitize_state(saved_slot.get("quests", {}))
	_peer_npc_quests[sender] = QuestRules.sanitize_npc_state(saved_slot.get("npc_quests", {}))
	_peer_pinned[sender] = QuestRules.sanitize_pinned(saved_slot.get("pinned_quests", QuestRules.default_pinned()))
	_peer_best_floor[sender] = int(saved_slot.get("best_floor", 0))
	_peer_levels[sender] = {"level": start_level, "exp": start_exp}
	_peer_zones[sender] = start_zone
	_peer_duel_stats[sender] = {
		"wins": int(saved_slot.get("duel_wins", 0)),
		"losses": int(saved_slot.get("duel_losses", 0)),
	}
	if not saved_slot.is_empty():
		_wallets[sender] = _sanitize_wallet({
			"gold": int(saved_slot.get("gold", 0)),
			"potions": saved_slot.get("potions", {}),
			"slots": saved_slot.get("potion_slots", PotionRules.empty_slots()),
			"eth_shards": int(saved_slot.get("eth_shards", 0)),
			"eth_equipped": saved_slot.get("eth_equipped", {}),
			"eth_spares": saved_slot.get("eth_spares", []),
			"safeguards": int(saved_slot.get("safeguards", 0)),
			"equipment": saved_slot.get("equipment", {}),
			"inventory": saved_slot.get("inventory", []),
			"materials": saved_slot.get("materials", {}),
			"daily_day": int(saved_slot.get("daily_day", 0)),
			"xp_buff_until": int(saved_slot.get("xp_buff_until", 0)),
		})
		_srv_sync_npc_retroactive(sender)
		if is_peer_live(sender):
			_push_wallet(sender)
	elif require_auth:
		var saved: Dictionary = _account_wallets.get(auth_wallet_addr, {})
		_wallets[sender] = _sanitize_wallet(saved)
		if is_peer_live(sender):
			_push_wallet(sender)
	else:
		_adopt_wallet(sender, p_wallet)
	if require_auth and AuthTicket.is_valid_wallet(auth_wallet_addr):
		_srv_sync_wallet_friends(auth_wallet_addr, p_friends_claim)
		_srv_sync_wallet_nfts(sender, auth_wallet_addr, p_nfts_claim)
	if is_peer_connected(sender):
		join_accepted_rpc.rpc_id(sender)
	if world_ready:
		_finish_peer_ready(sender)


@rpc("any_peer", "call_remote", "reliable")
func client_world_ready() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_finish_peer_ready(sender)


func flush_pending_ready_peers() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var queued := _pending_ready_peers.keys()
	_pending_ready_peers.clear()
	for id in queued:
		_finish_peer_ready(int(id))


func _finish_peer_ready(sender: int) -> void:
	if not is_peer_connected(sender) or not players.has(sender):
		return
	var world := _world_node()
	if world == null:
		_pending_ready_peers[sender] = true
		return
	_pending_ready_peers.erase(sender)
	if ready_peers.has(sender):
		return
	ready_peers[sender] = true
	_sync_players()
	for npc_id in npcs:
		var npc: Dictionary = npcs[npc_id]
		sync_npc.rpc_id(sender, int(npc_id), str(npc["name"]), str(npc["faction"]), str(npc["class"]), npc.get("extra", {}))
	_server_wallet(sender)
	_push_wallet(sender)
	_push_quests(sender)
	_push_guild_to_peer(sender)
	_broadcast_guild_updates_for_online()
	if not autotest:
		_srv_touch_presence()
		_push_social_to_peer(sender)
		_srv_on_peer_ready_audit_and_notices(sender)
	print("[game] peer %d world_ready players=%d" % [sender, players.size()])
	_peer_timeout_due[sender] = sim_clock + PEER_READY_GRACE_SEC
	if world.has_method("on_peer_world_ready"):
		world.on_peer_world_ready(sender)
	if tower:
		recompute_perfect_party()
		var entry: Dictionary = players.get(sender, {})
		record_tower_floor(str(entry.get("name", "")), tower_floor, str(entry.get("class", "paladin")), players.size(), tower_perfect_party)
		push_tower_state()
		if is_peer_live(sender):
			sync_tower_rank.rpc_id(sender, TowerRank.sorted_entries(tower_records))
		if world.has_method("on_tower_player_joined"):
			world.on_tower_player_joined(sender)
	elif war_demo:
		_srv_broadcast_war_demo_state()
		_srv_broadcast_relic_carry_state()
	else:
		if is_peer_live(sender):
			sync_match.rpc_id(sender, score["aethor"], score["drakhar"], seconds_left, match_phase,
				end_winner, end_reason, sim_clock)
			sync_relic.rpc_id(sender, control, contested, holder)
			_push_castle_state(sender)
			_push_duel_board(sender)
			_push_auction_snapshot(sender)
			if mmorpg:
				sync_relic_carry_state.rpc_id(sender, _relic_carry)


## Server only: push the roster to every ready client.
func _sync_players() -> void:
	if not multiplayer.is_server():
		return
	for peer_id in live_peers():
		sync_players.rpc_id(peer_id, players)


@rpc("authority", "call_remote", "reliable")
func sync_players(roster: Dictionary) -> void:
	players = roster
	_adopt_server_character()
	players_changed.emit()


## The server plays the class and nation saved on the character slot. A stale
## local cache or a menu click must not leave the HUD on another class than
## the pawn, so the client takes the server's word for who it is.
func _adopt_server_character() -> void:
	if preview or multiplayer.multiplayer_peer == null:
		return
	var entry: Variant = players.get(multiplayer.get_unique_id())
	if typeof(entry) != TYPE_DICTIONARY:
		return
	var served: Dictionary = entry
	var nm := str(served.get("name", "")).strip_edges().substr(0, 16)
	var cls := SkillData.normalize_class(str(served.get("class", my_class)))
	var fac := str(served.get("faction", my_faction))
	var changed := false
	if not nm.is_empty() and nm != my_name:
		my_name = nm
		changed = true
	if cls != my_class:
		# Evolutions belong to a class: take the server's set with it.
		my_class = cls
		my_evolutions = SkillData.sanitize_evolutions(cls, str(served.get("evolutions", "")))
		changed = true
	if FACTIONS.has(fac) and fac != my_faction:
		my_faction = fac
		changed = true
	var served_evo := SkillData.sanitize_evolutions(cls, str(served.get("evolutions", my_evolutions)))
	if served_evo != my_evolutions:
		my_evolutions = served_evo
		changed = true
	if served.has("learned_skills"):
		var sl := SkillProgressionRules.sanitize_learned_skills(served.get("learned_skills", []), clampi(int(served.get("level", my_level)), 1, LevelRules.MAX_LEVEL))
		if sl != my_learned_skills:
			my_learned_skills = sl
			changed = true
	if served.has("level"):
		var slv := clampi(int(served.get("level", my_level)), 1, LevelRules.MAX_LEVEL)
		if slv != my_level or slv != tower_level:
			my_level = slv
			tower_level = slv
			changed = true
	if changed:
		_save_active_to_local_roster()
		wallet_changed.emit()
		progression_changed.emit()


## 1-click local helmet / face toggle from the in-game HUD or hotkey H.
## Works offline in Campo Solo / solo Tower and syncs live over ENet online.
func toggle_local_helmet() -> bool:
	my_appearance = CharacterAppearance.sanitize(my_appearance)
	var next_hidden := not bool(my_appearance["hide_helmet"])
	my_appearance["hide_helmet"] = next_hidden
	var my_id := 1 if preview else (multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1)
	if players.has(my_id):
		var entry: Dictionary = players[my_id]
		var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", my_appearance))
		app["hide_helmet"] = next_hidden
		entry["appearance"] = app
		players[my_id] = entry
	_apply_helmet_to_pawns(my_id, next_hidden)
	if not preview and is_client_connected():
		request_toggle_helmet.rpc_id(1, next_hidden)
	appearance_changed.emit(my_id)
	return next_hidden


@rpc("any_peer", "call_remote", "reliable")
func request_toggle_helmet(hide_helmet: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender) or not players.has(sender):
		return
	var clean_hide := bool(hide_helmet)
	var entry: Dictionary = players[sender]
	var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", {}))
	app["hide_helmet"] = clean_hide
	entry["appearance"] = app
	players[sender] = entry
	_srv_persist_peer_character(sender)
	_apply_helmet_to_pawns(sender, clean_hide)
	for peer_id in live_peers():
		sync_player_helmet.rpc_id(peer_id, sender, clean_hide)


@rpc("authority", "call_remote", "reliable")
func sync_player_helmet(peer_id: int, hide_helmet: bool) -> void:
	var clean_hide := bool(hide_helmet)
	if players.has(peer_id):
		var entry: Dictionary = players[peer_id]
		var app: Dictionary = CharacterAppearance.sanitize(entry.get("appearance", {}))
		app["hide_helmet"] = clean_hide
		entry["appearance"] = app
		players[peer_id] = entry
	if not is_server and multiplayer.multiplayer_peer != null and peer_id == multiplayer.get_unique_id():
		my_appearance = CharacterAppearance.sanitize(my_appearance)
		my_appearance["hide_helmet"] = clean_hide
	_apply_helmet_to_pawns(peer_id, clean_hide)
	appearance_changed.emit(peer_id)


func _apply_helmet_to_pawns(peer_id: int, hide_helmet: bool) -> void:
	for node in get_tree().get_nodes_in_group("players"):
		if node == null or not is_instance_valid(node):
			continue
		var is_owner := (preview and not bool(node.get("is_mob")) and not bool(node.get("is_clone"))) \
			or (int(node.get("owner_id")) == peer_id) \
			or (bool(node.get("is_clone")) and int(node.get("clone_owner_id")) == peer_id)
		if is_owner and node.has_method("set_helmet_hidden"):
			node.set_helmet_hidden(hide_helmet)


## --- Safe pawn & projectile lifecycle + state RPCs --------------------------

func _tower_spec_floor(spec: Dictionary) -> int:
	var inf: Variant = spec.get("info", {})
	if inf is Dictionary:
		var d: Dictionary = inf
		var fn := int(d.get("tower_floor", d.get("floor", 0)))
		if fn > 0:
			return fn
	var pos: Variant = spec.get("pos", null)
	if pos is Vector3:
		return TowerData.floor_from_y((pos as Vector3).y)
	return maxi(1, tower_floor)


func _is_tower_floor_scoped_spec(spec: Dictionary) -> bool:
	return bool(spec.get("is_mob", false)) \
		or bool(spec.get("is_clone", false)) \
		or TowerData.is_alquimista_id(int(spec.get("id", 0)))


func _is_tower_floor_scoped_pawn(pawn: Node) -> bool:
	if pawn == null:
		return false
	return bool(pawn.get("is_mob")) \
		or bool(pawn.get("is_clone")) \
		or TowerData.is_alquimista_id(int(pawn.get("owner_id")))


func _tower_pawn_floor(pawn: Node) -> int:
	if pawn == null:
		return maxi(1, tower_floor)
	var pid := int(pawn.get("owner_id"))
	if players.has(pid):
		return player_tower_floor(pid)
	var inf: Variant = pawn.get("info")
	if inf is Dictionary:
		var d: Dictionary = inf
		var fn := int(d.get("tower_floor", d.get("floor", 0)))
		if fn > 0:
			return fn
	if pawn is Node3D:
		return TowerData.floor_from_y((pawn as Node3D).position.y)
	return maxi(1, tower_floor)


func _tower_peers_for_floor(floor_n: int, include_peer: int = 0) -> Array[int]:
	var target := maxi(1, floor_n)
	var out: Array[int] = []
	for pid in live_peers():
		if pid == include_peer or player_tower_floor(pid) == target:
			out.append(pid)
	return out


func _zone_recipients_for_pos(pos: Vector3, include_peer: int = 0) -> Array:
	if tower:
		return _tower_peers_for_floor(TowerData.floor_from_y(pos.y), include_peer)
	if not mmorpg:
		return live_peers()
	var out: Array = []
	for pid in live_peers():
		if pid == include_peer:
			out.append(pid)
			continue
		var peer_pawn := _pawn_node(pid)
		if peer_pawn == null or absf(peer_pawn.position.y - pos.y) < 55.0:
			out.append(pid)
	return out


func _tower_recipients_for_pawn(pawn_id: int, include_all_for_human: bool = false, floor_hint: int = 0) -> Array:
	if tower:
		if include_all_for_human and players.has(pawn_id):
			return live_peers()
		var fn := floor_hint
		if fn <= 0:
			if players.has(pawn_id):
				fn = player_tower_floor(pawn_id)
			else:
				fn = _tower_pawn_floor(_pawn_node(pawn_id))
		return _tower_peers_for_floor(fn, pawn_id if players.has(pawn_id) else 0)
	if mmorpg:
		if include_all_for_human and players.has(pawn_id):
			return live_peers()
		var pawn := _pawn_node(pawn_id)
		if pawn != null:
			return _zone_recipients_for_pos(pawn.position, pawn_id if players.has(pawn_id) else 0)
	return live_peers()


## Peers that must hear a change of a pawn's lasting state (health, death,
## statuses, teleports). Outside the Tower that is everyone: a peer in
## another zone keeps the pawn and walks back to it later, and these changes
## are sent once.
func _state_recipients_for_pawn(pawn_id: int, include_all_for_human: bool = false) -> Array:
	if tower:
		return _tower_recipients_for_pawn(pawn_id, include_all_for_human)
	return live_peers()


func broadcast_spawn_pawn(spec: Dictionary, target_peer: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	if target_peer > 0:
		if is_peer_live(target_peer):
			sync_spawn_pawn.rpc_id(target_peer, spec)
		return
	var recipients: Array = live_peers()
	if tower and _is_tower_floor_scoped_spec(spec):
		recipients = _tower_peers_for_floor(_tower_spec_floor(spec))
	for peer_id in recipients:
		sync_spawn_pawn.rpc_id(peer_id, spec)


@rpc("authority", "call_remote", "reliable")
func sync_spawn_pawn(spec: Dictionary) -> void:
	var world := _world_node()
	if world != null and world.has_method("spawn_remote_pawn"):
		world.spawn_remote_pawn(spec)


func broadcast_despawn_pawn(pawn_id: int, tower_floor_hint: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	_pawn_last_sync.erase(pawn_id)
	var recipients: Array = _tower_peers_for_floor(tower_floor_hint) if (tower and tower_floor_hint > 0) else live_peers()
	for peer_id in recipients:
		sync_despawn_pawn.rpc_id(peer_id, pawn_id)


@rpc("authority", "call_remote", "reliable")
func sync_despawn_pawn(pawn_id: int) -> void:
	var world := _world_node()
	if world != null and world.has_method("despawn_remote_pawn"):
		world.despawn_remote_pawn(pawn_id)


func broadcast_pawn_snap(pawn_id: int, pos: Vector3, yaw: float, travel_kind: String = "") -> void:
	if not (is_server and multiplayer.is_server()):
		return
	# Outside the Tower every peer hears a teleport, or a player who travels to
	# another zone would stay standing where the others last saw them.
	var recipients: Array = _tower_peers_for_floor(TowerData.floor_from_y(pos.y), pawn_id if players.has(pawn_id) else 0) if tower else live_peers()
	for peer_id in recipients:
		sync_pawn_snap.rpc_id(peer_id, pawn_id, sim_clock, pos, yaw, travel_kind)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_snap(pawn_id: int, server_t: float, pos: Vector3, yaw: float, travel_kind: String = "") -> void:
	_sync_client_server_clock(server_t)
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_net_state(server_t, pos, yaw, Vector3.ZERO, false, true, travel_kind)


## A pawn that stands still is sent once a second. Each entry of
## `_pawn_last_sync` is [position, yaw, time last sent, time last moved].
func _pawn_should_sync_now(pawn: CharacterBody3D) -> bool:
	var pid := int(pawn.owner_id)
	# Human players always sync at 30 Hz so CSP acks stay low-latency.
	if players.has(pid):
		return true
	var pos := pawn.position
	var yaw := float(pawn.rotation.y)
	var prev: Variant = _pawn_last_sync.get(pid)
	var moved := pawn.velocity.length_squared() > 0.0004 or not (prev is Array)
	var moved_at := sim_clock
	if not moved:
		var pa: Array = prev
		moved = pos.distance_squared_to(pa[0] as Vector3) >= 0.0001 \
				or absf(wrapf(yaw - float(pa[1]), -PI, PI)) >= 0.005
		if not moved:
			moved_at = float(pa[3])
			# The rest state repeats for a moment after the stop: the channel
			# is unreliable and one lost packet must not leave the pawn adrift.
			if (sim_clock - moved_at) >= PAWN_REST_RESEND_SECONDS and (sim_clock - float(pa[2])) < 1.0:
				return false
	_pawn_last_sync[pid] = [pos, yaw, sim_clock, moved_at]
	return true


func _broadcast_pawn_states() -> void:
	var peers := live_peers()
	if peers.is_empty():
		return
	var pawns: Array[CharacterBody3D] = []
	for node in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var pawn := node as CharacterBody3D
		if pawn != null:
			pawns.append(pawn)
	if pawns.is_empty():
		return
	if tower:
		var by_floor := {}
		var self_rows := {}
		for pawn in pawns:
			if not _pawn_should_sync_now(pawn):
				continue
			var row := [int(pawn.owner_id), pawn.position, float(pawn.rotation.y), pawn.velocity, bool(pawn.sprint_intent), int(pawn.last_input_seq), int(pawn.input_age_ticks)]
			var fn := _tower_pawn_floor(pawn)
			if not by_floor.has(fn):
				by_floor[fn] = []
			(by_floor[fn] as Array).append(row)
			if players.has(int(pawn.owner_id)):
				self_rows[int(pawn.owner_id)] = row
		for peer_id in peers:
			var pfloor := player_tower_floor(peer_id)
			var peer_batch: Array = by_floor.get(pfloor, [])
			if peer_batch.is_empty() and self_rows.has(peer_id):
				peer_batch = [self_rows[peer_id]]
			if not peer_batch.is_empty():
				sync_pawn_states.rpc_id(peer_id, sim_clock, peer_batch)
		return
	if mmorpg:
		# Pre-bucket pawns by 100 m Y-band once per tick (O(P + N) instead of O(P * N)).
		var by_band := {}
		var self_rows := {}
		for pawn in pawns:
			if not _pawn_should_sync_now(pawn):
				continue
			var row := [int(pawn.owner_id), pawn.position, float(pawn.rotation.y), pawn.velocity, bool(pawn.sprint_intent), int(pawn.last_input_seq), int(pawn.input_age_ticks)]
			var band := int(round(pawn.position.y / 100.0))
			if not by_band.has(band):
				by_band[band] = []
			(by_band[band] as Array).append(row)
			if players.has(int(pawn.owner_id)):
				self_rows[int(pawn.owner_id)] = row
		for peer_id in peers:
			var peer_pawn := _pawn_node(peer_id)
			var peer_band := int(round((peer_pawn.position.y if peer_pawn != null else 0.0) / 100.0))
			var peer_batch: Array = by_band.get(peer_band, [])
			if peer_batch.is_empty() and self_rows.has(peer_id):
				peer_batch = [self_rows[peer_id]]
			if not peer_batch.is_empty():
				sync_pawn_states.rpc_id(peer_id, sim_clock, peer_batch)
		return
	var batch: Array = []
	for pawn in pawns:
		if not _pawn_should_sync_now(pawn):
			continue
		batch.append([int(pawn.owner_id), pawn.position, float(pawn.rotation.y), pawn.velocity, bool(pawn.sprint_intent), int(pawn.last_input_seq), int(pawn.input_age_ticks)])
	if batch.is_empty():
		return
	for peer_id in peers:
		sync_pawn_states.rpc_id(peer_id, sim_clock, batch)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func sync_pawn_states(server_t: float, batch: Array) -> void:
	_sync_client_server_clock(server_t)
	var world := _world_node()
	if world == null:
		return
	var root: Node = world.get("players_root")
	if root == null:
		return
	for row in batch:
		if not (row is Array) or (row as Array).size() < 5:
			continue
		var entry: Array = row
		var ack_seq := int(entry[5]) if entry.size() >= 6 else 0
		var ack_age := int(entry[6]) if entry.size() >= 7 else 0
		var pawn := root.get_node_or_null(str(int(entry[0]))) as CharacterBody3D
		if pawn != null and is_instance_valid(pawn) and not pawn.is_queued_for_deletion():
			pawn.apply_net_state(server_t, entry[1], float(entry[2]), entry[3], bool(entry[4]), false, "", ack_seq, ack_age)


func broadcast_pawn_vitals(pawn_id: int, hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _state_recipients_for_pawn(pawn_id, true):
		sync_pawn_vitals.rpc_id(peer_id, pawn_id, hp, mp, is_alive, invuln_until, max_hp, max_mp)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_vitals(pawn_id: int, hp: float, mp: float, is_alive: bool, invuln_until: float, max_hp: int, max_mp: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_vitals(hp, mp, is_alive, invuln_until, max_hp, max_mp)


func broadcast_pawn_status(pawn_id: int, flags: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _state_recipients_for_pawn(pawn_id):
		sync_pawn_status.rpc_id(peer_id, pawn_id, flags)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_status(pawn_id: int, flags: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_status(flags)


func broadcast_pawn_statuses(pawn_id: int, active: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _state_recipients_for_pawn(pawn_id):
		sync_pawn_statuses.rpc_id(peer_id, pawn_id, active)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_statuses(pawn_id: int, active: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_statuses(active)


func broadcast_pawn_swing(attacker_id: int, hit_ids: Array, hps: Dictionary, swing_pos: Vector3, swing_yaw: float, variant: int, bleeds: Array, crits: Array, killeds: Array) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	# A swing carries the health and deaths of what it hit, so it follows the
	# same rule as vitals.
	var recipients: Array = _tower_peers_for_floor(TowerData.floor_from_y(swing_pos.y), attacker_id if players.has(attacker_id) else 0) if tower else live_peers()
	for peer_id in recipients:
		sync_pawn_swing.rpc_id(peer_id, attacker_id, hit_ids, hps, swing_pos, swing_yaw, variant, bleeds, crits, killeds)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_swing(attacker_id: int, hit_ids: Array, hps: Dictionary, swing_pos: Vector3, swing_yaw: float, variant: int, bleeds: Array, crits: Array, killeds: Array) -> void:
	var atk := _pawn_node(attacker_id)
	if atk != null:
		atk.apply_sync_swing(hit_ids, hps, swing_pos, swing_yaw, variant, bleeds, crits, killeds)


func broadcast_pawn_cast_anim(caster_id: int, slot: int, fx_ctx: Dictionary = {}) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _tower_recipients_for_pawn(caster_id, false):
		sync_pawn_cast_anim.rpc_id(peer_id, caster_id, slot, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_cast_anim(caster_id: int, slot: int, fx_ctx: Dictionary = {}) -> void:
	var caster := _pawn_node(caster_id)
	if caster != null:
		caster._play_cast_anim(slot, fx_ctx)


func broadcast_pawn_jump(pawn_id: int, grounded: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _tower_recipients_for_pawn(pawn_id, false):
		sync_pawn_jump.rpc_id(peer_id, pawn_id, grounded)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_jump(pawn_id: int, grounded: bool) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_jump(grounded)


func broadcast_pawn_land(pawn_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in _tower_recipients_for_pawn(pawn_id, false):
		sync_pawn_land.rpc_id(peer_id, pawn_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_land(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._cut_jump_anim()


func broadcast_pawn_blood(at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var recipients: Array = _zone_recipients_for_pos(at)
	for peer_id in recipients:
		sync_pawn_blood.rpc_id(peer_id, at, direction, crit, killed)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_blood(at: Vector3, direction: Vector3, crit: bool, killed: bool) -> void:
	BloodFx.spurt(get_tree(), at, direction, crit, killed)


func send_pawn_hit_event(peer_id: int, pawn_id: int, ev: Dictionary) -> void:
	if is_server and multiplayer.is_server() and not tower and not is_peacetime_castle():
		if players.has(peer_id) and int(ev.get("damage", 0)) > 0 and str(ev.get("kind", "")) != "heal":
			record_quest_event(peer_id, "war_skill_hit", 1)
	if is_peer_live(peer_id):
		sync_pawn_hit_event.rpc_id(peer_id, pawn_id, ev)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_hit_event(pawn_id: int, ev: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._on_hit_event(ev)


func broadcast_pawn_telegraph(pawn_id: int, active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var floor_hint := TowerData.floor_from_y(at.y) if (tower and at.is_finite()) else 0
	for peer_id in _tower_recipients_for_pawn(pawn_id, false, floor_hint):
		sync_pawn_telegraph.rpc_id(peer_id, pawn_id, active, yaw, kind, radius, length, duration, at)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_telegraph(pawn_id: int, active: bool, yaw: float, kind: String = "sector", radius: float = SkillData.ATTACK_RANGE, length: float = 0.0, duration: float = MobData.WINDUP_TIME, at: Vector3 = Vector3.INF) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._set_telegraph(active, yaw, kind, radius, length, duration, at)


func send_pawn_cast(peer_id: int, pawn_id: int, slot: int, ready_at: float) -> void:
	if is_peer_live(peer_id):
		sync_pawn_cast.rpc_id(peer_id, pawn_id, slot, ready_at)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_cast(pawn_id: int, slot: int, ready_at: float) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_cast(slot, ready_at)


func send_pawn_tower_entrance(peer_id: int) -> void:
	if is_peer_live(peer_id):
		sync_pawn_tower_entrance.rpc_id(peer_id, peer_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_tower_entrance(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn.apply_sync_tower_entrance()


func send_pawn_potion_refused(peer_id: int, reason: String, sku: String) -> void:
	if is_peer_live(peer_id):
		sync_pawn_potion_refused.rpc_id(peer_id, peer_id, reason, sku)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_potion_refused(pawn_id: int, reason: String, sku: String) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		pawn._potion_hint(reason, sku)


func send_pawn_potion_drank(peer_id: int) -> void:
	if is_peer_live(peer_id):
		sync_pawn_potion_drank.rpc_id(peer_id, peer_id)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_potion_drank(pawn_id: int) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null:
		AudioDirector.play_pawn("potion_drink", pawn)


## --- Projectile lifecycle + position RPCs -----------------------------------

func next_projectile_id() -> int:
	var id := _next_proj_id
	_next_proj_id += 1
	return id


func next_clone_id() -> int:
	var id := _next_clone_id
	_next_clone_id += 1
	return id


func broadcast_spawn_projectile(proj_id: int, caster_id: int, pos: Vector3, dir: Vector3, speed: float, skill: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var recipients: Array
	if tower:
		var fn := TowerData.floor_from_y(pos.y)
		_tower_proj_floors[proj_id] = fn
		recipients = _tower_peers_for_floor(fn, caster_id if players.has(caster_id) else 0)
	else:
		recipients = _zone_recipients_for_pos(pos, caster_id if players.has(caster_id) else 0)
	for peer_id in recipients:
		sync_spawn_projectile.rpc_id(peer_id, proj_id, caster_id, pos, dir, speed, skill)


@rpc("authority", "call_remote", "reliable")
func sync_spawn_projectile(proj_id: int, caster_id: int, pos: Vector3, dir: Vector3, speed: float, skill: Dictionary) -> void:
	var world := _world_node()
	if world != null and world.has_method("spawn_remote_projectile"):
		world.spawn_remote_projectile(proj_id, caster_id, pos, dir, speed, skill)


func broadcast_projectile_pos(proj_id: int, pos: Vector3) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var recipients: Array = _tower_peers_for_floor(int(_tower_proj_floors.get(proj_id, TowerData.floor_from_y(pos.y)))) if tower else _zone_recipients_for_pos(pos)
	for peer_id in recipients:
		sync_projectile_pos.rpc_id(peer_id, proj_id, pos)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func sync_projectile_pos(proj_id: int, pos: Vector3) -> void:
	var world := _world_node()
	if world == null:
		return
	var root: Node = world.get("projectiles_root")
	if root == null:
		return
	var proj := root.get_node_or_null(str(proj_id))
	if proj != null and is_instance_valid(proj) and proj.has_method("apply_sync_pos"):
		proj.apply_sync_pos(pos)


func broadcast_despawn_projectile(proj_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var recipients: Array = live_peers()
	if tower:
		var fn := int(_tower_proj_floors.get(proj_id, 0))
		_tower_proj_floors.erase(proj_id)
		if fn > 0:
			recipients = _tower_peers_for_floor(fn)
	for peer_id in recipients:
		sync_despawn_projectile.rpc_id(peer_id, proj_id)


@rpc("authority", "call_remote", "reliable")
func sync_despawn_projectile(proj_id: int) -> void:
	var world := _world_node()
	if world != null and world.has_method("despawn_remote_projectile"):
		world.despawn_remote_projectile(proj_id)


## --- Client -> Server input RPCs (routed through Game) ----------------------

func send_move(dir: Vector2, sprint: bool, face_id: int, seq: int = 0) -> void:
	if is_client_connected():
		client_move.rpc_id(1, dir, sprint, face_id, seq)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func client_move(dir: Vector2, sprint: bool = false, face_id: int = 0, seq: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_move(dir, sprint, face_id, seq)


func send_attack(aim_target: int, from_auto: bool) -> void:
	if is_client_connected():
		client_attack.rpc_id(1, aim_target, from_auto)


@rpc("any_peer", "call_remote", "reliable")
func client_attack(aim_target: int = 0, from_auto: bool = false) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_attack(aim_target, from_auto)


func send_cast(slot: int, aim_target: int, aim_yaw: float, aim_x: float, aim_z: float, has_point: bool) -> void:
	if is_client_connected():
		client_cast.rpc_id(1, slot, aim_target, aim_yaw, aim_x, aim_z, has_point)


@rpc("any_peer", "call_remote", "reliable")
func client_cast(slot: int, aim_target: int, aim_yaw: float, aim_x: float = 0.0, aim_z: float = 0.0, has_point: bool = false) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_cast(slot, aim_target, aim_yaw, aim_x, aim_z, has_point)


func send_jump() -> void:
	if is_client_connected():
		client_jump.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func client_jump() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_jump()


func send_potion(index: int) -> void:
	if is_client_connected():
		client_potion.rpc_id(1, index)


@rpc("any_peer", "call_remote", "reliable")
func client_potion(index: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pawn := _pawn_node(sender)
	if pawn != null:
		pawn.apply_client_potion(index)


## Client side: send a chat line through the server. Supports "/g <msg>" for Guild chat.
func send_chat(text: String, to_nation: bool) -> void:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return
	if trimmed.begins_with("/g ") or trimmed.begins_with("/G "):
		send_guild_chat(trimmed.substr(3).strip_edges())
		return
	if trimmed.begins_with("/war ") or trimmed.begins_with("/WAR ") or trimmed.begins_with("/sc ") or trimmed.begins_with("/SC "):
		var cut := 5 if (trimmed.begins_with("/war ") or trimmed.begins_with("/WAR ")) else 4
		request_war_superchat(trimmed.substr(cut).strip_edges())
		return
	if trimmed.begins_with("/p ") or trimmed.begins_with("/P "):
		send_party_chat(trimmed.substr(3).strip_edges())
		return
	if trimmed.begins_with("/w ") or trimmed.begins_with("/W "):
		send_whisper(trimmed.substr(3))
		return
	if trimmed.begins_with("/r ") or trimmed.begins_with("/R "):
		send_reply_whisper(trimmed.substr(3))
		return
	if preview:
		chat_received.emit(my_name, my_faction, trimmed.substr(0, 200), to_nation)
		return
	if not is_client_connected():
		return
	submit_chat.rpc_id(1, trimmed.substr(0, 200), to_nation)


@rpc("any_peer", "call_remote", "reliable", 3)
func submit_chat(text: String, to_nation: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or text.strip_edges().is_empty():
		return
	if not _chat_allowed(sender, text):
		return
	text = ChatRules.clean_line(text)
	if text.is_empty():
		return
	var info: Dictionary = players[sender]
	var sender_key := _guild_member_key(sender)
	for id in live_peers():
		if to_nation and players[id]["faction"] != info["faction"]:
			continue
		if int(id) != sender and FriendRules.is_blocked(_friend_books, _guild_member_key(int(id)), sender_key):
			continue
		receive_chat.rpc_id(id, str(info["name"]), str(info["faction"]), text.strip_edges(), to_nation)


## Server: spam limit shared by every chat line of a sender. Tells the sender
## when a line is dropped.
func _chat_allowed(sender: int, text: String) -> bool:
	var res := ChatRules.check_rate(_chat_history.get(sender, []), text, Time.get_ticks_msec() / 1000.0)
	_chat_history[sender] = res["history"]
	if bool(res["ok"]):
		return true
	if is_peer_live(sender):
		var why := "Você está enviando mensagens rápido demais." if str(res["reason"]) == "too_fast" else "Mensagem repetida: aguarde um instante."
		receive_chat.rpc_id(sender, "", "", why, false)
	return false


## Client: send a line to the Trade/LFG channel, heard in every zone.
func send_trade_chat(text: String) -> void:
	var clean := ChatRules.clean_line(text)
	if clean.is_empty():
		return
	if preview:
		trade_chat_received.emit(my_name, my_faction, clean)
		return
	if is_client_connected():
		submit_trade_chat.rpc_id(1, clean)


@rpc("any_peer", "call_remote", "reliable", 3)
func submit_trade_chat(text: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not _chat_allowed(sender, text):
		return
	var clean := ChatRules.clean_line(text)
	if clean.is_empty():
		return
	var info: Dictionary = players[sender]
	var sender_key := _guild_member_key(sender)
	for id in live_peers():
		if int(id) != sender and FriendRules.is_blocked(_friend_books, _guild_member_key(int(id)), sender_key):
			continue
		receive_trade_chat.rpc_id(id, str(info["name"]), str(info["faction"]), clean)


@rpc("authority", "call_remote", "reliable", 3)
func receive_trade_chat(sender_name: String, faction: String, text: String) -> void:
	trade_chat_received.emit(sender_name, faction, text)


@rpc("authority", "call_remote", "reliable", 3)
func receive_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	chat_received.emit(sender_name, faction, text, to_nation)


## Server only: one system line in the Geral chat. An empty sender marks it.
func system_chat(text: String) -> void:
	if not multiplayer.is_server():
		return
	for id in live_peers():
		receive_chat.rpc_id(id, "", "", text, false)


## Server only: register an NPC identity and tell every ready client.
func register_npc(id: int, p_name: String, p_faction: String, p_class: String, extra: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var entry := {"name": p_name, "faction": p_faction, "class": p_class, "extra": extra.duplicate(true)}
	for key in extra:
		entry[key] = extra[key]
	npcs[id] = entry
	for peer in live_peers():
		sync_npc.rpc_id(peer, id, p_name, p_faction, p_class, extra)


func unregister_npc(id: int) -> void:
	if not multiplayer.is_server():
		return
	if npcs.has(id):
		npcs.erase(id)
	for peer in live_peers():
		sync_remove_npc.rpc_id(peer, id)


@rpc("authority", "call_remote", "reliable")
func sync_npc(id: int, p_name: String, p_faction: String, p_class: String, extra: Dictionary = {}) -> void:
	var entry := {"name": p_name, "faction": p_faction, "class": p_class, "extra": extra.duplicate(true)}
	for key in extra:
		entry[key] = extra[key]
	npcs[id] = entry
	var pawn := _pawn_node(id)
	if pawn != null and pawn.has_method("_refresh_info"):
		pawn._refresh_info()


@rpc("authority", "call_remote", "reliable")
func sync_remove_npc(id: int) -> void:
	npcs.erase(id)


## Combat side for a faction. Inside Torre Infinita, all player nations share
## one co-op side so heals/buffs work across nations with no friendly fire.
## On the PvP Tower the nations stay separate sides instead.
func combat_faction(faction: String) -> String:
	if tower and not tower_pvp and FACTIONS.has(faction):
		return "tower_party"
	return faction


func are_allies(faction_a: String, faction_b: String) -> bool:
	return combat_faction(faction_a) == combat_faction(faction_b)


## True while the War realm is in peacetime ("aguardando") showing the Castle
## Main Square, or during solo --castle --preview inspection.
func is_peacetime_castle() -> bool:
	if tower:
		return false
	if autotest and not castle_lock:
		return false
	if preview:
		return (castle_preview or mmorpg) and my_zone_id == ZoneRules.ZONE_CASTLE
	if is_server and multiplayer.is_server():
		return mmorpg or match_phase == "aguardando"
	if c_server_mmorpg:
		return my_zone_id == "castle"
	return c_castle_active and c_phase == "aguardando"


func _owner_for_combat(pawn_id: int) -> int:
	var pawn := _pawn_node(pawn_id)
	if pawn != null and bool(pawn.get("is_clone")) and int(pawn.get("clone_owner_id")) > 0:
		return int(pawn.get("clone_owner_id"))
	return pawn_id


func is_active_duel_participant(peer_id: int) -> bool:
	var eff := _owner_for_combat(peer_id)
	if is_server and multiplayer.is_server():
		var did := int(_peer_duel.get(eff, 0))
		if did == 0 or not _active_duels.has(did):
			return false
		return str((_active_duels[did] as Dictionary).get("state", "")) == "active"
	if not c_my_duel.is_empty() and str(c_my_duel.get("state", "")) == "active":
		var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
		var opp_id := int(c_my_duel.get("opponent_id", 0))
		return eff == my_id or eff == opp_id
	return false


func are_active_duel_opponents(id_a: int, id_b: int) -> bool:
	var ea := _owner_for_combat(id_a)
	var eb := _owner_for_combat(id_b)
	if ea <= 0 or eb <= 0 or ea == eb:
		return false
	if is_server and multiplayer.is_server():
		var did := int(_peer_duel.get(ea, 0))
		if did == 0 or did != int(_peer_duel.get(eb, 0)) or not _active_duels.has(did):
			return false
		return str((_active_duels[did] as Dictionary).get("state", "")) == "active"
	if not c_my_duel.is_empty() and str(c_my_duel.get("state", "")) == "active":
		var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
		var opp_id := int(c_my_duel.get("opponent_id", 0))
		return (ea == my_id and eb == opp_id) or (ea == opp_id and eb == my_id)
	return false


## Authoritative hostility gate across War, Torre Infinita, and Castle Main Square.
## During peacetime Castle Main Square, players across Rocket/Arbone/Uni cannot
## harm each other unless they are paired in an active 1v1 duel (zero mobs spawn
## in the Castle; NPCs are never attackable).
func can_pawns_harm(attacker_id: int, attacker_faction: String, victim_id: int, victim_faction: String) -> bool:
	if attacker_id == victim_id:
		return false
	if attacker_faction == "npc" or victim_faction == "npc":
		return false
	var ea := _owner_for_combat(attacker_id)
	var ev := _owner_for_combat(victim_id)
	if ea == ev:
		return false
	if is_mmorpg_active():
		var pa := _pawn_node(attacker_id)
		var pb := _pawn_node(victim_id)
		if pa != null and pb != null and absf(pa.position.y - pb.position.y) > 50.0:
			return false
		var zid := "castle"
		if pa != null:
			zid = str(pa.info.get("zone_id", ZoneRules.zone_for_y(pa.position.y)))
		elif pb != null:
			zid = str(pb.info.get("zone_id", ZoneRules.zone_for_y(pb.position.y)))
		if zid == "castle":
			return are_active_duel_opponents(ea, ev)
		var a_mob := attacker_faction == MobData.FACTION
		var b_mob := victim_faction == MobData.FACTION
		if a_mob and b_mob:
			return false
		if a_mob or b_mob:
			var player_pawn := pb if a_mob else pa
			if player_pawn != null and ZoneRules.in_safe_zone(zid, player_pawn.position):
				return false
			return true
		if are_active_duel_opponents(ea, ev):
			return true
		if are_allies(attacker_faction, victim_faction):
			return false
		if zid == "war":
			return true
		var is_dpvp := false
		if DungeonRules.is_dungeon_zone(zid):
			var ref_pawn := pa if pa != null else pb
			if ref_pawn != null:
				is_dpvp = bool(DungeonRules.decode_y(ref_pawn.position.y).get("pvp", false))
		if ZoneRules.allows_pvp(zid, is_dpvp):
			if pa != null and ZoneRules.in_safe_zone(zid, pa.position):
				return false
			if pb != null and ZoneRules.in_safe_zone(zid, pb.position):
				return false
			return true
		return false
	if war_demo:
		if not is_war_demo_running():
			return false
		return not are_allies(attacker_faction, victim_faction)
	if preview and castle_preview:
		return not are_allies(attacker_faction, victim_faction)
	if is_peacetime_castle():
		return are_active_duel_opponents(ea, ev)
	if are_allies(attacker_faction, victim_faction):
		return false
	# PvP Tower: nations fight each other, never around the Alquimista.
	if tower and tower_pvp and FACTIONS.has(attacker_faction) and FACTIONS.has(victim_faction):
		return not (_pawn_in_safe_zone(ea) or _pawn_in_safe_zone(ev))
	return true


## True when that pawn stands inside the Alquimista Safe Zone of its floor.
func _pawn_in_safe_zone(pawn_id: int) -> bool:
	var pawn := _pawn_node(pawn_id)
	if pawn == null:
		return false
	return TowerData.is_in_safe_zone(pawn.position)


func nation_name(code: String) -> String:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return str(row["name"])


func nation_color(code: String) -> Color:
	var row: Dictionary = NATIONS.get(code, NATIONS["aethor"])
	return row["color"]


## --- Per-frame authority ------------------------------------------------------

func _physics_process(delta: float) -> void:
	var capped := minf(delta, 0.1)
	if preview:
		# Solo preview is its own authority: the clock runs monotonically from
		# real wall time so cooldowns never stretch when frame rate drops.
		_advance_sim_clock(capped)
		_resolve_blasts()
		if mmorpg:
			_step_preview_ground_drops(capped)
		if castle_preview:
			_step_solo_war_castle(capped)
		return
	if is_server and multiplayer.is_server():
		_voice_server_tick()
		_server_frame(capped)
	else:
		_client_frame(capped)


func _process_pending_kicks() -> void:
	if _pending_kicks.is_empty():
		return
	var due: Array = []
	for pid in _pending_kicks:
		if float(_pending_kicks[pid]) <= sim_clock:
			due.append(int(pid))
	for pid in due:
		_pending_kicks.erase(pid)
		if is_peer_connected(pid):
			multiplayer.multiplayer_peer.disconnect_peer(pid, false)


func _live_pawns() -> Array:
	var out: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			out.append(node)
	return out


## The milestone-2 frame order: movement, swings, casts (M3), respawns,
## statuses (M3), relic, points, time, banner.
func _server_frame(capped: float) -> void:
	_advance_sim_clock(capped)
	if _store != null:
		_store.tick(capped)
	if not autotest:
		_srv_tick_gm_and_presence(capped)
	_social_tick(capped)
	_process_pending_kicks()
	_process_peer_timeouts()
	if mmorpg:
		_step_ground_drops(capped)
	if war_demo:
		_step_war_demo_server(capped)
		return
	if tower:
		var tower_pawns := _live_pawns()
		var active := not tower_hold
		if active:
			for pawn in tower_pawns:
				pawn._server_move_step(capped, sim_clock, "em_jogo")
		for pawn in tower_pawns:
			pawn._server_swing_step(sim_clock, active)
		for pawn in tower_pawns:
			pawn._server_cast_step(sim_clock, active)
		# Deaths are individual in the open Tower: players stand up at their
		# floor entrance and mobs come back, even while a floor card holds.
		for pawn in tower_pawns:
			pawn._server_respawn_step(sim_clock)
		var pawns_by_floor: Dictionary = {}
		for pawn in tower_pawns:
			var fn := _tower_pawn_floor(pawn)
			if not pawns_by_floor.has(fn):
				pawns_by_floor[fn] = []
			(pawns_by_floor[fn] as Array).append(pawn)
		for pawn in tower_pawns:
			if pawn.is_mob:
				var fn := _tower_pawn_floor(pawn)
				pawn._mob_ai_step(sim_clock, active, pawns_by_floor.get(fn, []))
			else:
				pawn._clone_ai_step(sim_clock, active)
		if active:
			for pawn in tower_pawns:
				pawn._server_status_step(capped, sim_clock)
		_resolve_projectiles(capped)
		_resolve_blasts()
		_pawn_sync_accum += capped
		if _pawn_sync_accum >= PAWN_SYNC_INTERVAL:
			_pawn_sync_accum = 0.0
			_broadcast_pawn_states()
		_tower_sync_accum += capped
		if _tower_sync_dirty or _tower_sync_accum >= 1.0:
			_tower_sync_accum = 0.0
			_tower_sync_dirty = false
			push_tower_state()
		_step_trade_invites()
		return
	if match_phase == "aguardando":
		_step_castle_systems(capped)
		if mmorpg:
			_step_mmo_war(capped)
		if _should_start_war_from_peacetime(capped):
			_begin_war_round()
	else:
		_step_auction_expiries(capped)
		if mmorpg:
			_step_trade_invites()
	var pawns := _live_pawns()
	var phase_running := match_phase != "encerrada"

	# 1. Movement of the living, never in the encerrada phase.
	if phase_running:
		for pawn in pawns:
			pawn._server_move_step(capped, sim_clock, match_phase)

	# 2. At most one queued swing per pawn, then at most one queued cast.
	for pawn in pawns:
		pawn._server_swing_step(sim_clock, phase_running)
	for pawn in pawns:
		pawn._server_cast_step(sim_clock, phase_running)

	# 3. Respawns whose deadline arrived (the encerrada phase keeps the dead dead).
	if phase_running:
		for pawn in pawns:
			pawn._server_respawn_step(sim_clock)

	# 3b. Unified MMORPG Sunday Castle War 3-nation Central Relic & War Party.
	if mmorpg and _mmo_war_active:
		_step_mmo_war_relic(pawns, capped)

	# 3.6 Milestone-3 mobs and Assassin Shadow Clones.
	for pawn in pawns:
		pawn._mob_ai_step(sim_clock, phase_running)
		pawn._clone_ai_step(sim_clock, phase_running)

	# 3.5 Milestone-3 statuses: MP regen, DoT/HoT ticks, expiries.
	for pawn in pawns:
		pawn._server_status_step(capped, sim_clock)

	# 4. In em_jogo: integrate the relic, pay capture and pulse.
	if match_phase == "em_jogo":
		_relic_frame(pawns, capped)

	# 5 + 6. Points beat the clock; otherwise discount the time and re-check.
	if match_phase == "em_jogo":
		var decision := MatchRules.decide(score["aethor"], score["drakhar"], seconds_left, holder)
		if bool(decision["ended"]):
			_end_round(str(decision["winner"]), str(decision["reason"]))
		else:
			seconds_left = maxf(0.0, seconds_left - capped)
			decision = MatchRules.decide(score["aethor"], score["drakhar"], seconds_left, holder)
			if bool(decision["ended"]):
				_end_round(str(decision["winner"]), str(decision["reason"]))

	# 7. The encerrada banner counts down to the next round.
	if match_phase == "encerrada":
		banner_left = maxf(0.0, banner_left - capped)
		if banner_left <= 0.0:
			_reset_round()

	_resolve_projectiles(capped)
	_resolve_blasts()
	_pawn_sync_accum += capped
	if _pawn_sync_accum >= PAWN_SYNC_INTERVAL:
		_pawn_sync_accum = 0.0
		_broadcast_pawn_states()
	_sync_frame(capped)


func _both_poles_present() -> bool:
	var aethor := 0
	var drakhar := 0
	for id in players:
		var faction := str(players[id]["faction"])
		if faction == "aethor":
			aethor += 1
		elif faction == "drakhar":
			drakhar += 1
	return MatchRules.can_start(aethor, drakhar)


func _relic_frame(pawns: Array, capped: float) -> void:
	var aethor_count := 0
	var drakhar_count := 0
	for pawn in pawns:
		if not pawn.alive or pawn.is_clone:
			continue
		if not RelicRules.in_radius(pawn.position):
			continue
		var faction: String = pawn.info.get("faction", "aethor")
		if faction == "aethor":
			aethor_count += 1
		elif faction == "drakhar":
			drakhar_count += 1
	var before := control
	var was_contested := contested
	var was_holder := holder
	control = RelicRules.integrate(control, aethor_count, drakhar_count, capped)
	contested = aethor_count > 0 and drakhar_count > 0
	holder = ""
	if control >= 100.0:
		holder = "aethor"
	elif control <= -100.0:
		holder = "drakhar"
	var award := RelicRules.capture_award(before, control, last_owner)
	last_owner = str(award["last_owner"])
	if int(award["award"]) > 0:
		score[holder] += int(award["award"])
		hold_accum = 0.0
		_match_dirty = true
		system_chat("Relíquia Central capturada pelo %s." % nation_name(holder))
		_relic_dirty = true
		for pawn in pawns:
			if pawn.alive and not pawn.is_clone and RelicRules.in_radius(pawn.position):
				if str(pawn.info.get("faction", "")) == holder and players.has(int(pawn.owner_id)):
					record_quest_event(int(pawn.owner_id), "war_relic", 1)
	else:
		var tick := RelicRules.hold_tick(hold_accum, capped, holder != "", contested)
		if int(tick["points"]) > 0:
			score[holder] += int(tick["points"])
			_match_dirty = true
		hold_accum = float(tick["accumulator"])
	if not is_equal_approx(before, control) or was_contested != contested or was_holder != holder:
		_relic_dirty = true


func _end_round(winner: String, reason: String) -> void:
	match_phase = "encerrada"
	end_winner = winner
	end_reason = reason
	banner_left = MatchRules.END_BANNER_SECONDS
	print("match: end winner=%s reason=%s score=%d-%d"
		% [winner, reason, score["aethor"], score["drakhar"]])
	if winner == "draw" or reason == "draw":
		system_chat("Fim de rodada: empate.")
	else:
		system_chat("Fim de rodada: vitória do %s (%s)."
			% [nation_name(winner), REASON_TEXT.get(reason, reason)])
		_pay_castle_box(winner)
	_match_dirty = true


func _reset_round() -> void:
	score = {"aethor": 0, "drakhar": 0}
	control = 0.0
	contested = false
	holder = ""
	last_owner = ""
	hold_accum = 0.0
	seconds_left = match_seconds
	end_winner = ""
	end_reason = ""
	pending_blasts.clear()
	for node in get_tree().get_nodes_in_group("projectiles"):
		var pid := int(node.get("proj_id"))
		if pid > 0:
			broadcast_despawn_projectile(pid)
		node.queue_free()
	for pawn in _live_pawns():
		pawn._server_round_reset(sim_clock)
	system_chat("Nova rodada.")
	if autotest and not castle_lock and _both_poles_present():
		match_phase = "em_jogo"
		print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
	else:
		match_phase = "aguardando"
		peacetime_left = peacetime_seconds
		_war_ready_peers.clear()
		_castle_sync_dirty = true
		var world := _world_node()
		if world != null and world.has_method("on_match_phase_changed"):
			world.on_match_phase_changed("aguardando")
	_match_dirty = true
	_relic_dirty = true


## What this process carries into a war or tower. Cooldown crosses the process
## boundary as seconds left, because the two clocks are not the same.
func wallet_payload() -> Dictionary:
	return {
		"gold": gold,
		"potions": potions.duplicate(true),
		"slots": potion_slots.duplicate(),
		"cooldown": maxf(0.0, potion_ready_at - clock()),
		"eth_shards": eth_shards,
		"eth_equipped": eth_equipped.duplicate(true),
		"eth_spares": eth_spares.duplicate(true),
		"safeguards": safeguards,
		"equipment": my_equipment.duplicate(true),
		"inventory": my_inventory.duplicate(true),
		"materials": my_materials.duplicate(true),
		"daily_day": daily_day,
		"xp_buff_until": xp_buff_until,
	}


func _sanitize_wallet(raw: Dictionary) -> Dictionary:
	var pots := {}
	var incoming: Variant = raw.get("potions", {})
	if incoming is Dictionary:
		for id in PotionRules.ORDER:
			var count := clampi(int((incoming as Dictionary).get(id, 0)), 0, POTION_CAP)
			if count > 0:
				pots[id] = count
	var slots := PotionRules.empty_slots()
	var raw_slots: Variant = raw.get("slots", raw.get("potion_slots", []))
	if raw_slots is Array:
		for i in mini(PotionRules.SHORTCUTS, (raw_slots as Array).size()):
			var id := str((raw_slots as Array)[i])
			if PotionRules.known(id):
				slots[i] = id
	var spares: Array = []
	var raw_spares: Variant = raw.get("eth_spares", [])
	if raw_spares is Array:
		for item in (raw_spares as Array):
			var clean := EthRelicRules.sanitize_relic(item)
			if EthRelicRules.has_relic(clean) and spares.size() < EthRelicRules.MAX_SPARES:
				spares.append(clean)
	return {
		"gold": clampi(int(raw.get("gold", 0)), 0, GOLD_CAP),
		"potions": pots,
		"slots": slots,
		"ready_at": sim_clock + clampf(float(raw.get("cooldown", 0.0)), 0.0, PotionRules.COOLDOWN),
		"eth_shards": clampi(int(raw.get("eth_shards", 0)), 0, EthRelicRules.SHARDS_CAP),
		"eth_equipped": EthRelicRules.sanitize_relic(raw.get("eth_equipped", {})),
		"eth_spares": spares,
		"safeguards": clampi(int(raw.get("safeguards", 0)), 0, EthRelicRules.SAFEGUARD_CAP),
		"equipment": ItemRules.sanitize_equipment(raw.get("equipment", {})),
		"inventory": ItemRules.sanitize_inventory(raw.get("inventory", [])),
		"materials": ItemRules.sanitize_materials(raw.get("materials", {})),
		"daily_day": maxi(0, int(raw.get("daily_day", 0))),
		"xp_buff_until": maxi(0, int(raw.get("xp_buff_until", 0))),
	}


func _adopt_wallet(peer_id: int, raw: Dictionary) -> void:
	var src := raw
	if autotest and castle_lock and int(raw.get("gold", 0)) == 0:
		src = {
			"gold": 500,
			"potions": {"hp5": 3, "mp5": 2},
			"eth_shards": 5,
			"safeguards": 2,
			"eth_spares": [EthRelicRules.new_relic(3, "fire")],
		}
	_wallets[peer_id] = _sanitize_wallet(src)
	if is_peer_live(peer_id):
		_push_wallet(peer_id)


func _server_wallet(peer_id: int) -> Dictionary:
	if not _wallets.has(peer_id):
		if autotest and castle_lock:
			_wallets[peer_id] = _sanitize_wallet({
				"gold": 500,
				"potions": {"hp5": 3, "mp5": 2},
				"eth_shards": 5,
				"safeguards": 2,
				"eth_spares": [EthRelicRules.new_relic(3, "fire")],
			})
		else:
			_wallets[peer_id] = _sanitize_wallet({})
	return _wallets[peer_id]


func _push_wallet(peer_id: int) -> void:
	if not is_peer_live(peer_id) or not _wallets.has(peer_id):
		return
	var w: Dictionary = _wallets[peer_id]
	var left := maxf(0.0, float(w["ready_at"]) - sim_clock)
	var eth_bag := {
		"shards": int(w.get("eth_shards", 0)),
		"equipped": (w.get("eth_equipped", {}) as Dictionary).duplicate(true),
		"spares": (w.get("eth_spares", []) as Array).duplicate(true),
		"safeguards": int(w.get("safeguards", 0)),
		"equipment": ItemRules.sanitize_equipment(w.get("equipment", {})),
		"inventory": ItemRules.sanitize_inventory(w.get("inventory", [])),
		"materials": ItemRules.sanitize_materials(w.get("materials", {})),
		"level": player_level(peer_id),
		"exp": player_exp(peer_id),
		"learned_skills": pawn_learned_skills(peer_id),
		"zone_id": player_zone(peer_id),
		"npc_quests": QuestRules.sanitize_npc_state(_peer_npc_quests.get(peer_id, {})),
		"mmorpg": mmorpg,
		"daily_day": int(w.get("daily_day", 0)),
		"xp_buff_until": int(w.get("xp_buff_until", 0)),
		"wallet_sleth_cents": int((_peer_wallet_nfts.get(peer_id, {}) as Dictionary).get("sleth", 0)),
		"wallet_sleth_price_cents": int((_peer_wallet_nfts.get(peer_id, {}) as Dictionary).get("sleth_price_cents", 0)),
		"wallet_nfts": ((_peer_wallet_nfts.get(peer_id, {}) as Dictionary).get("nfts", []) as Array).duplicate(true),
		"wallet_synced_at": int((_peer_wallet_nfts.get(peer_id, {}) as Dictionary).get("synced_at", 0)),
	}
	sync_wallet.rpc_id(peer_id, int(w["gold"]), (w["potions"] as Dictionary).duplicate(true), (w["slots"] as Array).duplicate(), left, eth_bag)


@rpc("authority", "call_remote", "reliable")
func sync_wallet(p_gold: int, p_potions: Dictionary, p_slots: Array, cooldown_left: float, eth_bag: Dictionary = {}) -> void:
	gold = clampi(p_gold, 0, GOLD_CAP)
	potions = p_potions.duplicate(true)
	potion_slots = PotionRules.empty_slots()
	for i in mini(PotionRules.SHORTCUTS, p_slots.size()):
		var id := str(p_slots[i])
		potion_slots[i] = id if PotionRules.known(id) else ""
	potion_ready_at = clock() + maxf(0.0, cooldown_left)
	if not eth_bag.is_empty():
		eth_shards = clampi(int(eth_bag.get("shards", eth_shards)), 0, EthRelicRules.SHARDS_CAP)
		eth_equipped = EthRelicRules.sanitize_relic(eth_bag.get("equipped", {}))
		var clean_spares: Array = []
		var raw_spares: Variant = eth_bag.get("spares", [])
		if raw_spares is Array:
			for item in (raw_spares as Array):
				var clean := EthRelicRules.sanitize_relic(item)
				if EthRelicRules.has_relic(clean) and clean_spares.size() < EthRelicRules.MAX_SPARES:
					clean_spares.append(clean)
		eth_spares = clean_spares
		safeguards = clampi(int(eth_bag.get("safeguards", safeguards)), 0, EthRelicRules.SAFEGUARD_CAP)
		if eth_bag.has("equipment"):
			my_equipment = ItemRules.sanitize_equipment(eth_bag["equipment"])
		if eth_bag.has("inventory"):
			my_inventory = ItemRules.sanitize_inventory(eth_bag["inventory"])
		if eth_bag.has("materials"):
			my_materials = ItemRules.sanitize_materials(eth_bag["materials"])
		if eth_bag.has("level"):
			my_level = clampi(int(eth_bag["level"]), 1, LevelRules.MAX_LEVEL)
			tower_level = my_level
		if eth_bag.has("learned_skills"):
			my_learned_skills = SkillProgressionRules.sanitize_learned_skills(eth_bag["learned_skills"], my_level)
		if eth_bag.has("exp"):
			my_exp = maxi(0, int(eth_bag["exp"]))
			tower_exp = my_exp
		if eth_bag.has("npc_quests"):
			my_npc_quests = QuestRules.sanitize_npc_state(eth_bag["npc_quests"])
		if eth_bag.has("mmorpg"):
			c_server_mmorpg = bool(eth_bag["mmorpg"])
		if eth_bag.has("zone_id"):
			var z := ZoneRules.normalize_zone(str(eth_bag["zone_id"]))
			if z != my_zone_id:
				my_zone_id = z
				zone_changed.emit(z)
		progression_changed.emit()
		quests_changed.emit()
		daily_day = maxi(0, int(eth_bag.get("daily_day", daily_day)))
		xp_buff_until = maxi(0, int(eth_bag.get("xp_buff_until", xp_buff_until)))
		if eth_bag.has("wallet_sleth_cents"):
			wallet_sleth_cents = maxi(0, int(eth_bag["wallet_sleth_cents"]))
		if eth_bag.has("wallet_sleth_price_cents"):
			wallet_sleth_price_cents = maxi(0, int(eth_bag["wallet_sleth_price_cents"]))
		if eth_bag.has("wallet_nfts") and eth_bag["wallet_nfts"] is Array:
			wallet_nfts = (eth_bag["wallet_nfts"] as Array).duplicate(true)
		if eth_bag.has("wallet_synced_at"):
			var next_synced := maxi(0, int(eth_bag["wallet_synced_at"]))
			if next_synced > wallet_nfts_synced_at:
				wallet_nfts_synced_at = next_synced
				wallet_sync_pending = false
	wallet_changed.emit()


## Current equipped ETH Relic for a player pawn (active across Tower, Field, and War).
func pawn_eth_relic(pawn_id: int) -> Dictionary:
	if preview:
		return eth_equipped.duplicate(true) if pawn_id == 1 else {}
	if is_server and multiplayer.is_server():
		if _wallets.has(pawn_id):
			return (_wallets[pawn_id].get("eth_equipped", {}) as Dictionary).duplicate(true)
		return {}
	if multiplayer.multiplayer_peer != null and pawn_id == multiplayer.get_unique_id():
		return eth_equipped.duplicate(true)
	return {}


func broadcast_pawn_eth(pawn_id: int, relic: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	for peer_id in live_peers():
		sync_pawn_eth.rpc_id(peer_id, pawn_id, relic.duplicate(true))


@rpc("authority", "call_remote", "reliable")
func sync_pawn_eth(pawn_id: int, relic: Dictionary) -> void:
	var pawn := _pawn_node(pawn_id)
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(EthRelicRules.sanitize_relic(relic), false)


func _refresh_local_pawn_eth() -> void:
	var pawn := _pawn_with_camera()
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(eth_equipped, true)


func _refresh_server_pawn_eth(peer_id: int, relic: Dictionary) -> void:
	var pawn := _pawn_node(peer_id)
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(relic, true)
	broadcast_pawn_eth(peer_id, relic)


## Ethereum Knowledge Quest: forge a +0 ETH Relic from 10 ETH Shards + 20 Gold.
func forge_eth_relic() -> String:
	if eth_shards < EthRelicRules.SHARDS_TO_FORGE:
		return "shards"
	if gold < EthRelicRules.FORGE_GOLD:
		return "gold"
	if EthRelicRules.has_relic(eth_equipped) and eth_spares.size() >= EthRelicRules.MAX_SPARES:
		return "bag_full"
	if preview:
		eth_shards -= EthRelicRules.SHARDS_TO_FORGE
		gold -= EthRelicRules.FORGE_GOLD
		var forged := EthRelicRules.new_relic(0, "")
		if not EthRelicRules.has_relic(eth_equipped):
			eth_equipped = forged
			_refresh_local_pawn_eth()
		else:
			eth_spares.append(forged)
		wallet_changed.emit()
		_record_npc_action_for(1, "forge_or_potion", "forge")
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_forge_eth.rpc_id(1)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_forge_eth() -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	if int(w["eth_shards"]) < EthRelicRules.SHARDS_TO_FORGE or int(w["gold"]) < EthRelicRules.FORGE_GOLD:
		_push_wallet(sender)
		return
	if EthRelicRules.has_relic(eq) and sp.size() >= EthRelicRules.MAX_SPARES:
		_push_wallet(sender)
		return
	w["eth_shards"] = int(w["eth_shards"]) - EthRelicRules.SHARDS_TO_FORGE
	_sink_gold(w, EthRelicRules.FORGE_GOLD)
	var forged := EthRelicRules.new_relic(0, "")
	if not EthRelicRules.has_relic(eq):
		w["eth_equipped"] = forged
		_refresh_server_pawn_eth(sender, forged)
	else:
		sp.append(forged)
	_push_wallet(sender)
	record_quest_event(sender, "eth_forge", 1)
	_record_npc_action_for(sender, "forge_or_potion", "forge")
	_srv_persist_peer_character(sender)


## ETH Shards this peer holds. The server reads the wallet; a preview or a
## client reads its own bag.
func shards_of(peer_id: int) -> int:
	if not preview and is_server and multiplayer.is_server():
		return int(_server_wallet(peer_id)["eth_shards"])
	return eth_shards


## Take shards for an ultimate cast. The caller checked `shards_of` first.
func spend_shards(peer_id: int, amount: int) -> void:
	if amount <= 0:
		return
	if not preview and is_server and multiplayer.is_server():
		var w := _server_wallet(peer_id)
		w["eth_shards"] = maxi(0, int(w["eth_shards"]) - amount)
		_push_wallet(peer_id)
		_srv_persist_peer_character(peer_id)
		return
	eth_shards = maxi(0, eth_shards - amount)
	wallet_changed.emit()
	if preview:
		_save_active_to_local_roster()


## Wall clock in unix seconds. The daily quest and its buff run on real time.
func unix_now() -> int:
	return int(Time.get_unix_time_from_system())


func daily_claimed_today() -> bool:
	return DailyRules.claimed_today(daily_day, unix_now())


## Daily Ethereum quest: hand in 10 pieces for one +0 Ethereum, level XP and
## the 2 h +50% XP buff. Returns "" when sent or done, else the refusal.
func claim_daily_quest() -> String:
	var bag_full := EthRelicRules.has_relic(eth_equipped) and eth_spares.size() >= EthRelicRules.MAX_SPARES
	var res := DailyRules.claim(daily_day, xp_buff_until, unix_now(), eth_shards, tower_level, bag_full)
	if not bool(res["ok"]):
		return str(res["error"])
	if preview:
		eth_shards = int(res["shards"])
		daily_day = int(res["day"])
		xp_buff_until = int(res["buff_until"])
		var forged := EthRelicRules.new_relic(0, "")
		if not EthRelicRules.has_relic(eth_equipped):
			eth_equipped = forged
			_refresh_local_pawn_eth()
		else:
			eth_spares.append(forged)
		add_tower_exp(int(res["xp"]), false)
		wallet_changed.emit()
		_save_active_to_local_roster()
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_claim_daily.rpc_id(1)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_claim_daily() -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	var bag_full := EthRelicRules.has_relic(eq) and sp.size() >= EthRelicRules.MAX_SPARES
	var res := DailyRules.claim(int(w.get("daily_day", 0)), int(w.get("xp_buff_until", 0)), unix_now(), int(w["eth_shards"]), pawn_level(sender), bag_full)
	if not bool(res["ok"]):
		_push_wallet(sender)
		return
	w["eth_shards"] = int(res["shards"])
	w["daily_day"] = int(res["day"])
	w["xp_buff_until"] = int(res["buff_until"])
	var forged := EthRelicRules.new_relic(0, "")
	if not EthRelicRules.has_relic(eq):
		w["eth_equipped"] = forged
		_refresh_server_pawn_eth(sender, forged)
	else:
		sp.append(forged)
	_push_wallet(sender)
	add_exp_for_peer(sender, int(res["xp"]), false)
	_srv_persist_peer_character(sender)


## Equip a spare ETH Relic by index, or pass -1 to unequip into spares.
func equip_eth_relic(spare_index: int) -> String:
	if preview:
		if spare_index < 0:
			if not EthRelicRules.has_relic(eth_equipped):
				return "none"
			if eth_spares.size() >= EthRelicRules.MAX_SPARES:
				return "bag_full"
			eth_spares.append(eth_equipped.duplicate(true))
			eth_equipped = {}
		else:
			if spare_index >= eth_spares.size():
				return "index"
			var chosen: Dictionary = eth_spares[spare_index]
			eth_spares.remove_at(spare_index)
			if EthRelicRules.has_relic(eth_equipped):
				eth_spares.append(eth_equipped.duplicate(true))
			eth_equipped = chosen.duplicate(true)
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_equip_eth.rpc_id(1, spare_index)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_equip_eth(spare_index: int) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	if spare_index < 0:
		if not EthRelicRules.has_relic(eq) or sp.size() >= EthRelicRules.MAX_SPARES:
			_push_wallet(sender)
			return
		sp.append(eq.duplicate(true))
		w["eth_equipped"] = {}
	else:
		if spare_index >= sp.size():
			_push_wallet(sender)
			return
		var chosen: Dictionary = sp[spare_index]
		sp.remove_at(spare_index)
		if EthRelicRules.has_relic(eq):
			sp.append(eq.duplicate(true))
		w["eth_equipped"] = chosen.duplicate(true)
	_refresh_server_pawn_eth(sender, w["eth_equipped"])
	_push_wallet(sender)


## Simulated gold SLETH purchase is retired: real sLETH lives in LiberWallet on Arbitrum One.
func buy_safeguard() -> String:
	return "wallet_only"


@rpc("any_peer", "call_remote", "reliable")
func server_buy_safeguard() -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if players.has(sender):
		_push_wallet(sender)


## Attempt to refine the currently equipped ETH Relic by +1.
## Levels +0..+4 -> +5 happen in-game; at +5 the relic becomes an Arbitrum NFT
## refined onchain with real 1 sLETH in LiberWallet.
func refine_eth_relic(use_safeguard: bool = false) -> String:
	if not EthRelicRules.has_relic(eth_equipped):
		return "none"
	var cur := EthRelicRules.refine_level(eth_equipped)
	if cur >= EthRelicRules.MAX_REFINE:
		return "max"
	if cur >= EthRelicRules.NFT_MIN_REFINE or EthRelicRules.is_onchain_nft(eth_equipped):
		return "wallet_only"
	var g_cost := EthRelicRules.refine_gold_cost(cur)
	var s_cost := EthRelicRules.refine_shard_cost(cur)
	if gold < g_cost:
		return "gold"
	if eth_shards < s_cost:
		return "shards"
	if preview:
		gold -= g_cost
		eth_shards -= s_cost
		var res := EthRelicRules.resolve_refine(eth_equipped, _eth_rng.randf(), false)
		eth_equipped = res["relic"]
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		var outcome := str(res["outcome"])
		eth_refine_feedback.emit(outcome, cur, EthRelicRules.refine_level(eth_equipped))
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_refine_eth.rpc_id(1, false)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_refine_eth(_use_safeguard: bool = false) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	if not EthRelicRules.has_relic(eq):
		_push_wallet(sender)
		return
	var cur := EthRelicRules.refine_level(eq)
	if cur >= EthRelicRules.NFT_MIN_REFINE or EthRelicRules.is_onchain_nft(eq):
		_push_wallet(sender)
		return
	var g_cost := EthRelicRules.refine_gold_cost(cur)
	var s_cost := EthRelicRules.refine_shard_cost(cur)
	if int(w["gold"]) < g_cost or int(w["eth_shards"]) < s_cost:
		_push_wallet(sender)
		return
	_sink_gold(w, g_cost)
	w["eth_shards"] = int(w["eth_shards"]) - s_cost
	var res := EthRelicRules.resolve_refine(eq, _eth_rng.randf(), false)
	var next_relic: Dictionary = res["relic"]
	var new_refine := EthRelicRules.refine_level(next_relic)
	# At +5 the relic qualifies to mint as an Arbitrum NFT in LiberWallet.
	if str(res["outcome"]) == "success" and cur < EthRelicRules.NFT_MIN_REFINE and new_refine >= EthRelicRules.NFT_MIN_REFINE:
		var owner_wallet := str(_peer_wallets.get(sender, "")).strip_edges().to_lower()
		var char_id := str(_peer_char_ids.get(sender, ""))
		if AuthTicket.is_valid_wallet(owner_wallet):
			var grant_key := "%s:%s:%d:%d" % [owner_wallet, char_id, int(Time.get_unix_time_from_system()), _eth_rng.randi()]
			next_relic["mint_item_id"] = grant_key
			if _store != null:
				_store.append_mint_grant(owner_wallet, grant_key, char_id, "Ethereum +5")
	w["eth_equipped"] = next_relic
	_refresh_server_pawn_eth(sender, w["eth_equipped"])
	_push_wallet(sender)
	if new_refine > 0:
		record_quest_event(sender, "eth_refine", new_refine)
	_srv_persist_peer_character(sender)
	var outcome := str(res["outcome"])
	if bool(res["awakened"]):
		outcome = "awakened"
	if is_peer_live(sender):
		sync_eth_refine_result.rpc_id(sender, outcome, cur, new_refine)


## Melt an off-chain ETH Relic (onchain NFTs melt directly in LiberWallet for real sLETH).
func melt_eth_relic(spare_index: int = -1) -> String:
	if spare_index >= eth_spares.size() or (spare_index < 0 and not EthRelicRules.has_relic(eth_equipped)):
		return "none"
	var src: Dictionary = eth_equipped if spare_index < 0 else eth_spares[spare_index]
	if EthRelicRules.is_onchain_nft(src) or EthRelicRules.is_nft(src):
		return "wallet_only"
	if preview:
		if spare_index < 0:
			eth_equipped = EthRelicRules.empty_relic()
			_refresh_local_pawn_eth()
		else:
			eth_spares.remove_at(spare_index)
		wallet_changed.emit()
		_save_active_to_local_roster()
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_melt_eth.rpc_id(1, spare_index)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_melt_eth(spare_index: int) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	var sp: Array = w.get("eth_spares", [])
	if spare_index >= sp.size() or (spare_index < 0 and not EthRelicRules.has_relic(eq)):
		_push_wallet(sender)
		return
	var src: Dictionary = eq if spare_index < 0 else sp[spare_index]
	if EthRelicRules.is_onchain_nft(src) or EthRelicRules.is_nft(src):
		_push_wallet(sender)
		return
	if spare_index < 0:
		w["eth_equipped"] = EthRelicRules.empty_relic()
		_refresh_server_pawn_eth(sender, w["eth_equipped"])
	else:
		sp.remove_at(spare_index)
	_push_wallet(sender)
	_srv_persist_peer_character(sender)


@rpc("authority", "call_remote", "reliable")
func sync_eth_refine_result(outcome: String, from_refine: int, to_refine: int) -> void:
	eth_refine_feedback.emit(outcome, from_refine, to_refine)


## Choose or reroll the Element on an awakened (+7+) ETH Relic.
## Onchain Arbitrum NFTs have their element fixed permanently onchain at +7.
func set_eth_element(element: String) -> String:
	if not EthRelicRules.is_valid_element(element):
		return "element"
	if not EthRelicRules.can_awaken_element(eth_equipped):
		return "locked"
	if EthRelicRules.is_onchain_nft(eth_equipped):
		return "onchain_fixed"
	var current_el := EthRelicRules.relic_element(eth_equipped)
	if current_el == element:
		return "same"
	var is_reroll := not current_el.is_empty()
	if is_reroll:
		if gold < EthRelicRules.REROLL_GOLD:
			return "gold"
		if eth_shards < EthRelicRules.REROLL_SHARDS:
			return "shards"
	if preview:
		if is_reroll:
			gold -= EthRelicRules.REROLL_GOLD
			eth_shards -= EthRelicRules.REROLL_SHARDS
		eth_equipped["element"] = element
		_refresh_local_pawn_eth()
		wallet_changed.emit()
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_set_eth_element.rpc_id(1, element)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_set_eth_element(element: String) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not EthRelicRules.is_valid_element(element):
		return
	var w := _server_wallet(sender)
	var eq: Dictionary = w.get("eth_equipped", {})
	if not EthRelicRules.can_awaken_element(eq) or EthRelicRules.is_onchain_nft(eq):
		_push_wallet(sender)
		return
	var current_el := EthRelicRules.relic_element(eq)
	if current_el == element:
		_push_wallet(sender)
		return
	var is_reroll := not current_el.is_empty()
	if is_reroll:
		if int(w["gold"]) < EthRelicRules.REROLL_GOLD or int(w["eth_shards"]) < EthRelicRules.REROLL_SHARDS:
			_push_wallet(sender)
			return
		_sink_gold(w, EthRelicRules.REROLL_GOLD)
		w["eth_shards"] = int(w["eth_shards"]) - EthRelicRules.REROLL_SHARDS
	eq["element"] = element
	w["eth_equipped"] = eq
	_refresh_server_pawn_eth(sender, eq)
	_push_wallet(sender)


## Rare ETH Shard drop from a slain Infinity Tower mob.
func grant_eth_shard(at: Vector3, amount: int, winner_id: int, killer_name: String = "") -> void:
	var winner := GoldRules.winner(winner_id)
	if amount <= 0 or winner == 0:
		return
	if preview:
		if winner == 1:
			eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + amount)
			wallet_changed.emit()
			eth_shard_looted.emit(amount)
			record_quest_event(1, "eth_shards", amount)
			var who := killer_name if not killer_name.is_empty() else my_name
			chat_received.emit("", "", Locale.line(lang, "eth_drop_chat") % who, false)
		_present_eth_shard_drop(at, amount, winner)
		return
	if is_server and multiplayer.is_server():
		if players.has(winner):
			var w := _server_wallet(winner)
			w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w["eth_shards"]) + amount)
			_push_wallet(winner)
			record_quest_event(winner, "eth_shards", amount)
			var who := str((players[winner] as Dictionary).get("name", killer_name))
			system_chat(Locale.line(lang, "eth_drop_chat") % who)
		for peer_id in live_peers():
			sync_eth_shard_drop.rpc_id(peer_id, at, amount, winner)


@rpc("authority", "call_remote", "reliable")
func sync_eth_shard_drop(at: Vector3, amount: int, winner_id: int) -> void:
	if _drop_is_mine(winner_id):
		eth_shard_looted.emit(amount)
	_present_eth_shard_drop(at, amount, winner_id)


func _present_eth_shard_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var home: Node3D = null
	if _drop_is_mine(winner_id):
		home = _pawn_with_camera()
	LootFx.shard_beam(get_tree(), at, amount, home)
	AudioDirector.play_at("floor_reward", at)


func request_tower_ascend() -> void:
	if tower and is_client_connected():
		client_ascend_tower.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func client_ascend_tower() -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var world := _world_node()
	if world != null and world.has_method("server_try_ascend_tower"):
		world.server_try_ascend_tower(sender)


## Hand the castle box and the staker pool to the store. It writes them on its
## next flush (15 s), or at once when `flush_now` is set.
func _srv_sync_economy(flush_now: bool = false) -> void:
	if is_server and _store != null:
		_store.set_economy(castle_box, sleth_staker_pool, flush_now)


## Gold spent at an NPC or the system: the wallet pays it, 80% is destroyed and
## 20% goes to the castle box. The box lives on the War server; the Tower is a
## separate process with no box to pay into, so there the whole spend is destroyed.
func _sink_gold(w: Dictionary, amount: int) -> void:
	var paid := clampi(amount, 0, int(w["gold"]))
	w["gold"] = int(w["gold"]) - paid
	if not tower:
		castle_box += int(GoldSinkRules.split(paid)["box"])
		_srv_sync_economy()


## Count a death and a kill for the War round payout. Names are how the
## kill feed identifies players, as it does for the quest events.
func _record_war_kill(killer_name: String, victim_name: String) -> void:
	if mmorpg:
		if _mmo_war_active:
			_record_mmo_war_kill(killer_name, victim_name)
		return
	if tower or is_peacetime_castle() or match_phase != "em_jogo":
		return
	var killer := -1
	var victim := -1
	for pid in players.keys():
		var pname := str((players[pid] as Dictionary).get("name", ""))
		if killer < 0 and pname == killer_name:
			killer = int(pid)
		if victim < 0 and pname == victim_name:
			victim = int(pid)
	if victim > 0:
		var v: Dictionary = _war_stats.get(victim, {"kills": 0, "deaths": 0})
		v["deaths"] = int(v["deaths"]) + 1
		_war_stats[victim] = v
	if killer > 0 and killer != victim:
		var k: Dictionary = _war_stats.get(killer, {"kills": 0, "deaths": 0})
		k["kills"] = int(k["kills"]) + 1
		_war_stats[killer] = k


func _record_mmo_war_kill(killer_name: String, victim_name: String) -> void:
	var killer := -1
	var victim := -1
	for pid in players.keys():
		var pname := str((players[pid] as Dictionary).get("name", ""))
		if killer < 0 and pname == killer_name:
			killer = int(pid)
		if victim < 0 and pname == victim_name:
			victim = int(pid)
	if killer < 0 or victim < 0 or killer == victim:
		return
	if player_zone(killer) != ZoneRules.ZONE_WAR or player_zone(victim) != ZoneRules.ZONE_WAR:
		return
	var v: Dictionary = _war_stats.get(victim, {"kills": 0, "deaths": 0})
	v["deaths"] = int(v["deaths"]) + 1
	_war_stats[victim] = v
	var k: Dictionary = _war_stats.get(killer, {"kills": 0, "deaths": 0})
	k["kills"] = int(k["kills"]) + 1
	_war_stats[killer] = k
	var kf := str((players[killer] as Dictionary).get("faction", ""))
	if _mmo_war_kills.has(kf):
		_mmo_war_kills[kf] = int(_mmo_war_kills[kf]) + 1
	var aw: Dictionary = _castle_war["active_war"]
	var k_part := _srv_ensure_war_participant(killer)
	var v_part := _srv_ensure_war_participant(victim)
	if not k_part.is_empty():
		k_part["kills"] = int(k_part["kills"]) + 1
	if not v_part.is_empty():
		v_part["deaths"] = int(v_part["deaths"]) + 1
	var kills_map: Dictionary = aw["kills"]
	var scores_map: Dictionary = aw["scores"]
	if kills_map.has(kf):
		kills_map[kf] = int(kills_map[kf]) + 1
	if scores_map.has(kf):
		scores_map[kf] = int(scores_map[kf]) + CastleWarRules.KILL_POINTS
	_castle_war_dirty = true
	_castle_sync_dirty = true
	_srv_ensure_guilds_loaded()
	var kgid := GuildRules.find_member_guild_id(_guilds, _guild_member_key(killer))
	if not kgid.is_empty():
		_guilds = GuildRules.add_war_kills(_guilds, kgid, 1)
		_guilds_dirty = true


## War round over: the castle box goes to the winning nation's citizens who are
## in the battle, by kills and deaths. A draw or an empty side keeps the box for
## the next round.
func _pay_castle_box(winner: String, fought_only: bool = false) -> void:
	if castle_box <= 0 or not score.has(winner):
		return
	var entries: Array = []
	for pid in players.keys():
		if str((players[pid] as Dictionary).get("faction", "")) != winner:
			continue
		if fought_only and not _war_stats.has(int(pid)):
			continue
		var st: Dictionary = _war_stats.get(int(pid), {})
		entries.append({"id": int(pid), "kills": int(st.get("kills", 0)), "deaths": int(st.get("deaths", 0))})
	if entries.is_empty():
		return
	var total := castle_box
	var shares := GoldSinkRules.payout(total, entries)
	castle_box = 0
	_srv_sync_economy(true)
	for pid in shares:
		var w := _server_wallet(int(pid))
		w["gold"] = mini(GOLD_CAP, int(w["gold"]) + int(shares[pid]))
		_push_wallet(int(pid))
		_srv_persist_peer_character(int(pid))
	system_chat("Cofre do castelo: %d de ouro dividido entre %d cidadãos do %s."
		% [total, entries.size(), nation_name(winner)])


## Preview spends locally; multiplayer Tower routes through the server.
func buy_potion(sku: String, count: int) -> String:
	if not PotionRules.known(sku) or not (count in GoldRules.BUNDLE_COUNTS):
		return "sku"
	var price := GoldRules.bundle_price(int(PotionRules.sku(sku)["price"]), count)
	if preview:
		if gold < price:
			return "gold"
		gold -= price
		potions[sku] = mini(POTION_CAP, int(potions.get(sku, 0)) + count)
		var slot := PotionRules.auto_slot(potion_slots, sku)
		if slot >= 0 and str(potion_slots[slot]).is_empty():
			potion_slots[slot] = sku
		wallet_changed.emit()
		return ""
	if (tower or is_peacetime_castle()) and is_client_connected():
		if gold < price:
			return "gold"
		server_buy_potion.rpc_id(1, sku, count)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_buy_potion(sku: String, count: int) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if not PotionRules.known(sku) or not (count in GoldRules.BUNDLE_COUNTS):
		return
	var wallet := _server_wallet(sender)
	var price := GoldRules.bundle_price(int(PotionRules.sku(sku)["price"]), count)
	if int(wallet["gold"]) < price:
		_push_wallet(sender)
		return
	_sink_gold(wallet, price)
	var pots: Dictionary = wallet["potions"]
	pots[sku] = mini(POTION_CAP, int(pots.get(sku, 0)) + count)
	var slots: Array = wallet["slots"]
	var slot := PotionRules.auto_slot(slots, sku)
	if slot >= 0 and str(slots[slot]).is_empty():
		slots[slot] = sku
	_push_wallet(sender)


## Put a sku on a shortcut, or clear it. The same sku leaves its old key.
func assign_potion(index: int, sku: String) -> void:
	if index < 0 or index >= PotionRules.SHORTCUTS:
		return
	if not sku.is_empty() and not PotionRules.known(sku):
		return
	if preview:
		for i in potion_slots.size():
			if str(potion_slots[i]) == sku and not sku.is_empty():
				potion_slots[i] = ""
		potion_slots[index] = sku
		wallet_changed.emit()
		return
	if (tower or is_peacetime_castle()) and is_client_connected():
		server_assign_potion.rpc_id(1, index, sku)


@rpc("any_peer", "call_remote", "reliable")
func server_assign_potion(index: int, sku: String) -> void:
	if not (is_server and multiplayer.is_server() and (tower or is_peacetime_castle())):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or index < 0 or index >= PotionRules.SHORTCUTS:
		return
	if not sku.is_empty() and not PotionRules.known(sku):
		return
	var wallet := _server_wallet(sender)
	var slots: Array = wallet["slots"]
	for i in slots.size():
		if str(slots[i]) == sku and not sku.is_empty():
			slots[i] = ""
	slots[index] = sku
	_push_wallet(sender)


func drink_local(pawn: Node, index: int) -> String:
	var wallet := {
		"potions": potions,
		"slots": potion_slots,
		"ready_at": potion_ready_at,
	}
	var reason := _drink_wallet(wallet, pawn, index, clock(), false)
	potion_ready_at = float(wallet["ready_at"])
	if reason == "":
		wallet_changed.emit()
		AudioDirector.play_pawn("potion_drink", pawn)
		_record_npc_action_for(1, "forge_or_potion", "potion")
	return reason


func drink_authoritative(peer_id: int, pawn: Node, index: int) -> String:
	if not (is_server and multiplayer.is_server()):
		return "closed"
	var wallet := _server_wallet(peer_id)
	var reason := _drink_wallet(wallet, pawn, index, sim_clock, true)
	if reason == "":
		_push_wallet(peer_id)
		send_pawn_potion_drank(peer_id)
		_record_npc_action_for(peer_id, "forge_or_potion", "potion")
	return reason


func _drink_wallet(wallet: Dictionary, pawn: Node, index: int, now: float, _syncing: bool) -> String:
	var slots: Array = wallet["slots"]
	if index < 0 or index >= slots.size():
		return "empty"
	var sku := str(slots[index])
	var pots: Dictionary = wallet["potions"]
	var count := int(pots.get(sku, 0))
	if sku.is_empty() or count <= 0:
		return "empty"
	var reason := PotionRules.can_drink(pawn.state, sku, now, float(wallet.get("ready_at", 0.0)))
	if reason != "":
		return reason
	var gained := PotionRules.restore(pawn.state, sku)
	if gained <= 0:
		return "full"
	if count <= 1:
		pots.erase(sku)
	else:
		pots[sku] = count - 1
	wallet["ready_at"] = now + PotionRules.COOLDOWN
	var kind := str(PotionRules.sku(sku).get("kind", "hp"))
	if kind == "mp":
		pawn._emit_hit_event(int(pawn.owner_id), {"mp_restore": gained, "attacker_id": int(pawn.owner_id), "direct": false})
	else:
		pawn._emit_hit_event(int(pawn.owner_id), {"heal": gained, "attacker_id": int(pawn.owner_id), "direct": false})
	if pawn.has_method("_sync_vitals"):
		pawn._sync_vitals(now)
	return ""


## Last-hit gold. Preview credits the solo pawn. A war server credits the
## killer's wallet and tells every screen to play the burst.
func grant_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var winner := GoldRules.winner(winner_id)
	if amount <= 0 or winner == 0:
		return
	if preview:
		if winner == 1:
			gold = mini(GOLD_CAP, gold + amount)
			wallet_changed.emit()
		_present_drop(at, amount, winner)
		return
	if is_server and multiplayer.is_server():
		if players.has(winner):
			var wallet := _server_wallet(winner)
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + amount)
			_push_wallet(winner)
		for peer_id in live_peers():
			sync_gold_drop.rpc_id(peer_id, at, amount, winner)


@rpc("authority", "call_remote", "reliable")
func sync_gold_drop(at: Vector3, amount: int, winner_id: int) -> void:
	_present_drop(at, amount, winner_id)


func _present_drop(at: Vector3, amount: int, winner_id: int) -> void:
	var home: Node3D = null
	if _drop_is_mine(winner_id):
		home = _pawn_with_camera()
	CoinFx.burst(get_tree(), at, amount, home)
	AudioDirector.play_at("coin_pickup", at)


func _drop_is_mine(winner_id: int) -> bool:
	if preview:
		return winner_id == 1
	if multiplayer.multiplayer_peer == null:
		return false
	return winner_id == multiplayer.get_unique_id()


func _pawn_with_camera() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("players"):
		if node.get("arm") != null:
			return node
	return null


## Floor-clear gold: solo pays local pawn, multiplayer Tower pays every player inside.
func grant_tower_clear_gold(at: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	if preview:
		grant_drop(at, amount, 1)
		return
	if is_server and multiplayer.is_server():
		for id in players:
			var wallet := _server_wallet(int(id))
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + amount)
			_push_wallet(int(id))
		for peer_id in live_peers():
			sync_tower_clear_gold.rpc_id(peer_id, at, amount)


@rpc("authority", "call_remote", "reliable")
func sync_tower_clear_gold(at: Vector3, amount: int) -> void:
	var home := _pawn_with_camera()
	CoinFx.burst(get_tree(), at, amount, home)
	AudioDirector.play_at("coin_pickup", at)


func player_tower_floor(peer_id: int) -> int:
	return maxi(1, int(_peer_tower_floors.get(peer_id, tower_floor)))


func set_player_tower_floor(peer_id: int, floor_n: int) -> void:
	var n := maxi(1, floor_n)
	_peer_tower_floors[peer_id] = n
	if players.has(peer_id) and typeof(players[peer_id]) == TYPE_DICTIONARY:
		(players[peer_id] as Dictionary)["tower_floor"] = n


func broadcast_peer_tower_floor(peer_id: int, floor_n: int) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	var n := maxi(1, floor_n)
	for pid in live_peers():
		sync_pawn_tower_floor.rpc_id(pid, peer_id, n)


@rpc("authority", "call_remote", "reliable")
func sync_pawn_tower_floor(peer_id: int, floor_n: int) -> void:
	var n := maxi(1, floor_n)
	if players.has(peer_id) and typeof(players[peer_id]) == TYPE_DICTIONARY:
		(players[peer_id] as Dictionary)["tower_floor"] = n
	var pawn := _pawn_node(peer_id)
	if pawn != null and pawn.has_method("apply_tower_floor_update"):
		pawn.apply_tower_floor_update(n)


func clear_player_tower_floor(peer_id: int) -> void:
	_peer_tower_floors.erase(peer_id)


func peer_party_size(peer_id: int) -> int:
	_srv_reload_parties()
	var key := _guild_member_key(peer_id)
	var pid := PartyRules.find_member_party_id(_parties, key)
	if pid.is_empty():
		return 1
	var members: Dictionary = (_parties[pid] as Dictionary).get("members", {})
	return clampi(members.size(), 1, TowerData.MAX_PLAYERS)


## Peer ids (including the asked peer) that share a party with `peer_id`.
func peer_party_members(peer_id: int) -> Array:
	var out: Array = [peer_id]
	_srv_reload_parties()
	var pid := PartyRules.find_member_party_id(_parties, _guild_member_key(peer_id))
	if pid.is_empty():
		return out
	for other in players.keys():
		var oid := int(other)
		if oid == peer_id:
			continue
		if PartyRules.find_member_party_id(_parties, _guild_member_key(oid)) == pid:
			out.append(oid)
	return out


func local_peer_id() -> int:
	if preview or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func _pawn_by_id(pawn_id: int) -> CharacterBody3D:
	return _pawn_node(pawn_id)


## Clear EXP/gold to damagers on that floor and their party mates on the floor.
func grant_tower_clear_to_floor(floor_n: int, exp_amount: int, gold_amount: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var rewarded := {}
	var world := _world_node()
	if world != null and world.get("players_root") != null:
		for child in world.players_root.get_children():
			if child.is_queued_for_deletion() or not child.is_mob:
				continue
			if int(child.info.get("floor", 0)) != floor_n or not bool(child.info.get("boss", false)):
				continue
			var hitters: Dictionary = child.tower_hitters if child.get("tower_hitters") != null else {}
			if typeof(hitters) != TYPE_DICTIONARY:
				hitters = {}
			for hid in hitters.keys():
				rewarded[int(hid)] = true
			var last := int(child.last_hitter_id) if child.get("last_hitter_id") != null else 0
			if last > 0:
				rewarded[last] = true
	if rewarded.is_empty():
		for id in players:
			if player_tower_floor(int(id)) == floor_n:
				rewarded[int(id)] = true
	var party_expand := rewarded.keys()
	for hid in party_expand:
		var key := _guild_member_key(int(hid))
		var pid := PartyRules.find_member_party_id(_parties, key)
		if pid.is_empty():
			continue
		for mk in ((_parties[pid] as Dictionary).get("members", {}) as Dictionary).keys():
			for peer in players:
				if _guild_member_key(int(peer)) == str(mk) and player_tower_floor(int(peer)) == floor_n:
					rewarded[int(peer)] = true
	for peer in rewarded.keys():
		var pid := int(peer)
		if not players.has(pid):
			continue
		add_tower_exp_for_peer(pid, exp_amount)
		if gold_amount > 0:
			var wallet := _server_wallet(pid)
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + gold_amount)
			_push_wallet(pid)
			sync_tower_clear_gold.rpc_id(pid, TowerData.entrance_on_floor(0, floor_n), gold_amount)


## Server: bank EXP for one climber. A level change rescales that climber's
## pawn, pushes their new state and saves the slot.
func add_tower_exp_for_peer(peer_id: int, amount: int) -> void:
	add_exp_for_peer(peer_id, amount)


## Party members who hit this mob and stand within 40 m. A solo killer with
## no party is included when they hit and are in range.
func srv_eligible_kill_party(mob_pawn: CharacterBody3D, killer_id: int) -> Array:
	if mob_pawn == null or killer_id <= 0:
		return []
	var hitters: Dictionary = {}
	if mob_pawn.get("tower_hitters") != null and typeof(mob_pawn.tower_hitters) == TYPE_DICTIONARY:
		hitters = (mob_pawn.tower_hitters as Dictionary).duplicate()
	hitters[killer_id] = true
	var party: Array = peer_party_members(killer_id)
	var positions := {}
	for pid_v in party:
		var pid := int(pid_v)
		var pawn := _pawn_by_id(pid)
		if pawn != null and absf(pawn.global_position.y - mob_pawn.global_position.y) <= 50.0:
			positions[pid] = pawn.global_position
	return LootRules.eligible_share_members(hitters, party, positions, mob_pawn.global_position)


## Tower trash/boss kill: eligible party members get full kill XP, split gold,
## and one random member receives the ETH piece stack.
func grant_tower_mob_kill(mob_pawn: CharacterBody3D, killer_id: int, killer_name: String = "") -> void:
	if mob_pawn == null or not (is_server and multiplayer.is_server() and tower):
		return
	var eligible: Array = srv_eligible_kill_party(mob_pawn, killer_id)
	if eligible.is_empty():
		return
	var is_boss := bool(mob_pawn.info.get("boss", false))
	var floor_n := int(mob_pawn.info.get("floor", tower_floor))
	var kill_xp := TowerData.kill_exp(is_boss, floor_n, tower_pvp)
	var gold_total := GoldRules.kill_gold(is_boss, floor_n)
	var gold_shares := LootRules.split_gold(gold_total, eligible.size())
	for i in eligible.size():
		var pid := int(eligible[i])
		if kill_xp > 0:
			add_tower_exp_for_peer(pid, kill_xp)
		var share := int(gold_shares[i]) if i < gold_shares.size() else 0
		if share > 0 and players.has(pid):
			var wallet := _server_wallet(pid)
			wallet["gold"] = mini(GOLD_CAP, int(wallet["gold"]) + share)
			_push_wallet(pid)
			for peer_id in live_peers():
				sync_gold_drop.rpc_id(peer_id, mob_pawn.global_position, share, pid)
	var shard_count := EthRelicRules.roll_shard_drop(_loot_rng, floor_n, is_boss)
	if shard_count > 0:
		var owner := LootRules.random_owner(eligible, _loot_rng)
		if owner > 0:
			grant_eth_shard(mob_pawn.global_position, shard_count, owner, killer_name)


## Server: death in the Abismo do Olho, the PvP hunting zone. Same rule as the
## PvP Tower: the victim loses 1% of total XP (it can cost a level) and the
## killer banks half of what was lost. Nothing else drops: no gold, no items.
func apply_abyss_pvp_death(victim_id: int, killer_id: int) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg) or preview:
		return
	if victim_id == killer_id or not players.has(victim_id) or not players.has(killer_id):
		return
	var cur := peer_level_state(victim_id)
	var res := TowerData.pvp_death_penalty(int(cur["level"]), int(cur["exp"]))
	var lost := int(res["lost"])
	if lost <= 0:
		return
	_peer_levels[victim_id] = {"level": int(res["level"]), "exp": int(res["exp"])}
	players[victim_id]["level"] = int(res["level"])
	if bool(res["deleveled"]):
		_refresh_peer_pawn_growth(victim_id, false)
		_sync_players()
	_push_wallet(victim_id)
	_srv_persist_peer_character(victim_id, true)
	var killer_name := str((players[killer_id] as Dictionary).get("name", "?"))
	var victim_name := str((players[victim_id] as Dictionary).get("name", "?"))
	var vz := player_zone(victim_id)
	var vloc := ZoneRules.zone_name(vz)
	_send_mmorpg_feedback(victim_id, "Derrotado por %s (%s): -%d EXP" % [killer_name, vloc, lost])
	grant_character_exp(killer_id, int(res["killer_gain"]), "PvP: %s" % victim_name, false)


## Server: PvP Tower death. The victim loses 1% of their total XP (this can
## cost a level) and the killer banks half of what was lost. The transfer
## skips the daily XP buff so the killer never gets more than half the loss.
func apply_tower_pvp_death(victim_id: int, killer_id: int) -> void:
	if not (is_server and multiplayer.is_server() and tower and tower_pvp) or preview:
		return
	if victim_id == killer_id or not players.has(victim_id) or not players.has(killer_id):
		return
	var cur: Dictionary = peer_level_state(victim_id)
	var res := TowerData.pvp_death_penalty(int(cur["level"]), int(cur["exp"]))
	var lost := int(res["lost"])
	if lost <= 0:
		return
	_peer_levels[victim_id] = {"level": int(res["level"]), "exp": int(res["exp"])}
	players[victim_id]["level"] = int(res["level"])
	_tower_sync_dirty = true
	if bool(res["deleveled"]):
		_sync_players()
		var world := _world_node()
		if world != null and world.has_method("refresh_tower_player"):
			world.refresh_tower_player()
	push_hero_level(victim_id)
	_srv_persist_peer_character(victim_id, bool(res["deleveled"]))
	var gain := int(res["killer_gain"])
	add_exp_for_peer(killer_id, gain, false)
	_srv_persist_peer_character(killer_id, true)
	var victim_name := str((players[victim_id] as Dictionary).get("name", "?"))
	var killer_name := str((players[killer_id] as Dictionary).get("name", "?"))
	if is_peer_live(victim_id):
		sync_tower_pvp_xp.rpc_id(victim_id, "lost", lost, killer_name)
	if is_peer_live(killer_id):
		sync_tower_pvp_xp.rpc_id(killer_id, "gain", gain, victim_name)


## Server: player died to a mob or a hazard. Lose 1% of total XP. Nobody
## banks the loss. Preview and autotest skip this.
func apply_mob_death_xp(victim_id: int, killer_name: String) -> void:
	if preview or autotest:
		return
	if not (is_server and multiplayer.is_server()):
		return
	if not players.has(victim_id):
		return
	var cur: Dictionary = peer_level_state(victim_id)
	var res := TowerData.mob_death_penalty(int(cur["level"]), int(cur["exp"]))
	var lost := int(res["lost"])
	if lost <= 0:
		return
	_peer_levels[victim_id] = {"level": int(res["level"]), "exp": int(res["exp"])}
	players[victim_id]["level"] = int(res["level"])
	_tower_sync_dirty = true
	if bool(res["deleveled"]):
		_refresh_peer_pawn_growth(victim_id, false)
		_sync_players()
		var world := _world_node()
		if world != null and world.has_method("refresh_tower_player"):
			world.refresh_tower_player()
	push_hero_level(victim_id)
	_push_wallet(victim_id)
	_srv_persist_peer_character(victim_id, bool(res["deleveled"]))
	var shown := killer_name if not killer_name.is_empty() else "?"
	if tower:
		if is_peer_live(victim_id):
			sync_tower_pvp_xp.rpc_id(victim_id, "mob", lost, shown)
	else:
		_send_mmorpg_feedback(victim_id, Locale.line(lang, "tower_mob_xp_lost") % [lost, shown])


@rpc("authority", "call_remote", "reliable")
func sync_tower_pvp_xp(kind: String, amount: int, other_name: String) -> void:
	var key := "tower_pvp_xp_lost"
	if kind == "gain":
		key = "tower_pvp_xp_gain"
	elif kind == "mob":
		key = "tower_mob_xp_lost"
	var fmt := Locale.line(lang, key)
	if fmt.is_empty() or not fmt.contains("%"):
		return
	chat_received.emit("", "", fmt % [amount, other_name], false)


func record_peer_tower_floor(peer_id: int, floor_n: int) -> void:
	if not players.has(peer_id):
		return
	var entry: Dictionary = players[peer_id]
	record_tower_floor(str(entry.get("name", "")), floor_n, str(entry.get("class", "paladin")), peer_party_size(peer_id), tower_perfect_party)
	# The Tower is its own process: re-read the guild file before writing so
	# the War server's changes are not overwritten.
	_guilds_loaded = false
	_srv_ensure_guilds_loaded()
	var tgid := GuildRules.find_member_guild_id(_guilds, _guild_member_key(peer_id))
	if not tgid.is_empty() and floor_n > int((_guilds[tgid] as Dictionary).get("tower_floor", 0)):
		_guilds = GuildRules.record_tower_floor(_guilds, tgid, floor_n)
		_srv_save_guilds()


@rpc("authority", "call_remote", "reliable")
func sync_peer_tower_floor(p_floor: int, portal_until: float = 0.0, p_clock: float = -1.0) -> void:
	if p_clock >= 0.0:
		_sync_client_server_clock(p_clock)
	tower_floor = maxi(1, p_floor)
	tower_portal_until = portal_until
	tower_stairs_open = portal_until > 0.0 and clock() < portal_until
	_tag_local_tower_floor(tower_floor)
	tower_state_changed.emit()


## Kill credit: the chat line for a death, by name.
## A fresh solo tower visit: floor 1, level 1, empty EXP.
func begin_tower() -> void:
	tower = true
	tower_pvp = false
	preview = true
	is_server = false
	_sim_wall_usec = 0
	_client_wall_usec = 0
	_tower_closing = false
	tower_hold = true
	tower_stairs_open = false
	tower_portal_until = 0.0
	tower_floor = 1
	tower_perfect_party = false
	_peer_tower_floors.clear()
	record_party_floor()


## Death ends the visit. The highest floor stays on the session leaderboard.
func end_tower() -> void:
	if _tower_closing:
		return
	_tower_closing = true
	if preview and tower:
		record_party_floor()
	if not preview and not is_server and multiplayer.multiplayer_peer != null:
		close_peer()
		players.clear()
		npcs.clear()
	tower = false
	tower_pvp = false
	preview = false
	tower_hold = false
	tower_stairs_open = false
	tower_portal_until = 0.0
	tower_floor = 1
	tower_perfect_party = false
	_peer_tower_floors.clear()
	var tree := get_tree()
	if tree != null:
		tree.call_deferred("change_scene_to_file", "res://scenes/main.tscn")


## Recompute the 6-class Perfect Party (+20% HP & MP) flag.
func recompute_perfect_party() -> bool:
	var classes: Array = []
	if preview:
		classes.append(my_class)
	else:
		for id in players:
			classes.append(str(players[id].get("class", "paladin")))
	var next := tower and TowerData.is_perfect_party(classes)
	if next == tower_perfect_party:
		return false
	tower_perfect_party = next
	_tower_sync_dirty = true
	tower_state_changed.emit()
	var world := _world_node()
	if world != null and world.has_method("refresh_tower_player"):
		world.call_deferred("refresh_tower_player")
	if next:
		record_party_floor()
	if is_server and multiplayer.is_server():
		push_tower_state()
	return true


## Record one player's reached floor and broadcast when on a server.
func record_tower_floor(p_name: String, floor_n: int, class_code: String, party_size: int = 1, perfect: bool = false) -> void:
	if is_server and multiplayer.is_server():
		for pid in players.keys():
			if str((players[pid] as Dictionary).get("name", "")) == p_name:
				_peer_best_floor[int(pid)] = maxi(int(_peer_best_floor.get(int(pid), 0)), floor_n)
				record_quest_event(int(pid), "tower_floor", floor_n)
	if not TowerRank.record(tower_records, p_name, floor_n, class_code, party_size, perfect, tower_pvp):
		return
	tower_rank_changed.emit()
	if is_server and multiplayer.is_server():
		var entries := TowerRank.sorted_entries(tower_records)
		for peer_id in live_peers():
			sync_tower_rank.rpc_id(peer_id, entries)


## Record every active party member's reached floor.
func record_party_floor() -> void:
	if not tower:
		return
	if preview:
		record_tower_floor(my_name, tower_floor, my_class, 1, false)
		return
	if not (is_server and multiplayer.is_server()) or players.is_empty():
		return
	var changed := false
	var count := players.size()
	for id in players:
		var entry: Dictionary = players[id]
		if TowerRank.record(tower_records, str(entry.get("name", "")), tower_floor, str(entry.get("class", "paladin")), count, tower_perfect_party, tower_pvp):
			changed = true
	if changed:
		tower_rank_changed.emit()
		var entries := TowerRank.sorted_entries(tower_records)
		for peer_id in live_peers():
			sync_tower_rank.rpc_id(peer_id, entries)


func push_tower_state(peer_id: int = 0) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	if peer_id > 0:
		_push_tower_state_to(peer_id)
		return
	for pid in live_peers():
		_push_tower_state_to(int(pid))


## Each climber keeps their own floor. The server's tower_floor stays on 1
## for the shared process, so a broadcast of that value would yank a climber
## who already walked the portal back down to the first hall.
func _push_tower_state_to(pid: int) -> void:
	if not is_peer_live(pid):
		return
	var floor_n := player_tower_floor(pid)
	var until := 0.0
	var world := _world_node()
	if world != null and world.has_method("floor_portal_deadline"):
		until = float(world.floor_portal_deadline(floor_n))
	var open := sim_clock < until
	var lv := peer_level_state(pid)
	sync_tower_state.rpc_id(pid, floor_n, int(lv["level"]), int(lv["exp"]), tower_hold, tower_perfect_party, sim_clock, open, until, tower_pvp)


@rpc("authority", "call_remote", "reliable")
func sync_tower_state(p_floor: int, p_level: int, p_exp: int, p_hold: bool, p_perfect: bool, p_clock: float, p_stairs_open: bool = false, p_portal_until: float = 0.0, p_pvp: bool = false) -> void:
	tower = true
	tower_pvp = p_pvp
	tower_floor = maxi(1, p_floor)
	tower_level = clampi(p_level, 1, LevelRules.MAX_LEVEL)
	tower_exp = maxi(0, p_exp)
	my_level = tower_level
	my_exp = tower_exp
	tower_hold = p_hold
	_sync_client_server_clock(p_clock)
	tower_portal_until = p_portal_until
	tower_stairs_open = p_stairs_open and (p_portal_until <= 0.0 or clock() < p_portal_until)
	tower_perfect_party = p_perfect
	c_phase = "em_jogo"
	_tag_local_tower_floor(tower_floor)
	progression_changed.emit()
	tower_state_changed.emit()


func _tag_local_tower_floor(floor_n: int) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	var pawn := _pawn_node(multiplayer.get_unique_id())
	if pawn == null or not ("info" in pawn) or typeof(pawn.info) != TYPE_DICTIONARY:
		return
	pawn.info["tower_floor"] = maxi(1, floor_n)


func broadcast_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float, peer_id: int = 0) -> void:
	if not (is_server and multiplayer.is_server() and tower):
		return
	if peer_id > 0:
		if is_peer_live(peer_id):
			sync_tower_card.rpc_id(peer_id, mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)
	else:
		for pid in live_peers():
			sync_tower_card.rpc_id(pid, mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)


@rpc("authority", "call_remote", "reliable")
func sync_tower_card(mode: String, floor_n: int, leveled: bool, level_n: int, gold_gain: int, perfect: bool, hold_seconds: float) -> void:
	get_tree().call_group("world", "apply_remote_tower_card", mode, floor_n, leveled, level_n, gold_gain, perfect, hold_seconds)


@rpc("authority", "call_remote", "reliable")
func sync_tower_rank(entries: Array) -> void:
	if TowerRank.merge(tower_records, entries):
		tower_rank_changed.emit()


## Level and XP of one peer. The server keeps its own copy per player; a
## client or the solo field reads the local fields.
func peer_level_state(peer_id: int) -> Dictionary:
	if is_server and _peer_levels.has(peer_id):
		return _peer_levels[peer_id]
	return {"level": tower_level, "exp": tower_exp}


## The level a pawn fights with. Server: that player's own level. Anything
## else (client, solo field, a mob id): the local level.
func pawn_level(peer_id: int) -> int:
	return int(peer_level_state(peer_id)["level"])


## Bank EXP locally (solo field, preview, a connected client's own mirror).
## A level-up rescales every player pawn and leaves the remainder.
func add_tower_exp(amount: int, buffed: bool = true) -> void:
	if amount <= 0 or (is_server and multiplayer.is_server()):
		return
	if buffed:
		amount = DailyRules.apply_buff(amount, xp_buff_until, unix_now())
	var before := tower_level
	var granted := LevelRules.grant(tower_level, tower_exp, amount)
	tower_level = int(granted["level"])
	tower_exp = int(granted["exp"])
	my_level = tower_level
	my_exp = tower_exp
	_tower_sync_dirty = true
	if preview:
		_save_active_to_local_roster()
	progression_changed.emit()
	if tower_level == before:
		return
	var world := _world_node()
	if world != null and world.has_method("refresh_tower_player"):
		world.refresh_tower_player()


## Server: bank EXP on one player's own level, rescale, persist, and push it to them.
func add_exp_for_peer(peer_id: int, amount: int, buffed: bool = true) -> void:
	if amount <= 0 or not players.has(peer_id):
		return
	if buffed:
		amount = DailyRules.apply_buff(amount, int(_server_wallet(peer_id).get("xp_buff_until", 0)), unix_now())
	var cur: Dictionary = peer_level_state(peer_id)
	var granted := LevelRules.grant(int(cur["level"]), int(cur["exp"]), amount)
	var new_lv := int(granted["level"])
	var new_xp := int(granted["exp"])
	var leveled := new_lv != int(cur["level"])
	_peer_levels[peer_id] = {"level": new_lv, "exp": new_xp}
	players[peer_id]["level"] = new_lv
	_tower_sync_dirty = true
	if leveled:
		_sync_players()
		var world := _world_node()
		if world != null and world.has_method("refresh_tower_player"):
			world.refresh_tower_player()
		for line in _unlock_notices(str((players[peer_id] as Dictionary).get("class", "paladin")), int(cur["level"]), new_lv):
			_send_mmorpg_feedback(peer_id, str(line))
	_srv_persist_peer_character(peer_id, leveled)
	push_hero_level(peer_id)


## Server: tell one client its own level and XP.
func push_hero_level(peer_id: int) -> void:
	if not (is_server and multiplayer.is_server()) or not is_peer_live(peer_id):
		return
	if tower:
		_push_tower_state_to(peer_id)
		return
	var lv := peer_level_state(peer_id)
	sync_hero_level.rpc_id(peer_id, int(lv["level"]), int(lv["exp"]))


@rpc("authority", "call_remote", "reliable")
func sync_hero_level(p_level: int, p_exp: int) -> void:
	var before := tower_level
	tower_level = LevelRules.clamp_level(p_level)
	tower_exp = maxi(0, p_exp)
	my_level = tower_level
	my_exp = tower_exp
	if tower_level != before:
		var world := _world_node()
		if world != null and world.has_method("refresh_tower_player"):
			world.refresh_tower_player()
	wallet_changed.emit()
	progression_changed.emit()
	tower_state_changed.emit()


func report_kill(killer_name: String, victim_name: String) -> void:
	if preview:
		chat_received.emit("", "", "%s abateu %s." % [killer_name, victim_name], false)
		return
	if not multiplayer.is_server():
		return
	_record_war_kill(killer_name, victim_name)
	if not tower and not is_peacetime_castle():
		for pid in players.keys():
			if str((players[pid] as Dictionary).get("name", "")) == killer_name:
				record_quest_event(int(pid), "war_kill", 1)
				break
	for id in live_peers():
		receive_chat.rpc_id(id, "", "", "%s abateu %s." % [killer_name, victim_name], false)


## --- Projectiles and blasts (milestone 3) -----------------------------------

func _resolve_projectiles(capped: float) -> void:
	for node in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node._server_flight(capped, sim_clock)


func _resolve_blasts() -> void:
	if pending_blasts.is_empty():
		return
	var due: Array = []
	for blast in pending_blasts:
		if float(blast["at"]) <= sim_clock:
			due.append(blast)
	for blast in due:
		pending_blasts.erase(blast)
		_detonate_blast(blast)


func _detonate_blast(blast: Dictionary) -> void:
	var center: Vector3 = blast["pos"]
	var caster_id := int(blast["caster_id"])
	var caster_name := str(blast.get("caster_name", "?"))
	var caster_faction := str(blast.get("caster_faction", "aethor"))
	for pawn in _live_pawns():
		if pawn.owner_id == caster_id or not pawn.alive or pawn._is_bystander():
			continue
		if not can_pawns_harm(caster_id, caster_faction, pawn.owner_id, str(pawn.info.get("faction", "aethor"))):
			continue
		if absf(pawn.position.y - center.y) > 50.0:
			continue
		if Vector2(pawn.position.x - center.x, pawn.position.z - center.z).length() > float(blast["radius"]):
			continue
		var amount := SkillEngine.roll_int(pawn.rng, blast["bounds"])
		for node in _live_pawns():
			if int(node.owner_id) == caster_id and node.has_method("tower_outgoing"):
				amount = node.tower_outgoing(amount)
				break
		var result: Dictionary = SkillEngine.damage(pawn.rng, {}, caster_id, pawn.state, amount, "physical", sim_clock, true)
		pawn.after_damage(caster_name, result, caster_id, center)


## Announce a pending Explosive Arrow blast so every viewer sees its pulsing
## ground circle during the delay window.
func announce_blast(pos: Vector3, radius: float, delay: float) -> void:
	if preview:
		AimIndicator.spawn_blast_pending(get_tree(), pos, radius, delay)
	elif multiplayer.is_server():
		for peer_id in _zone_recipients_for_pos(pos):
			sync_blast_pending.rpc_id(peer_id, pos, radius, delay)


@rpc("authority", "call_remote", "reliable")
func sync_blast_pending(pos: Vector3, radius: float, delay: float) -> void:
	AimIndicator.spawn_blast_pending(get_tree(), pos, radius, delay)


## The ground circle an area skill leaves at its resolution point. A tag
## replaces the previous mark of that name (the armed trap).
func announce_area(pos: Vector3, radius: float, seconds: float, tag := "", skill_key := "", fx_ctx: Dictionary = {}) -> void:
	if radius <= 0.0 or seconds <= 0.0:
		return
	if preview:
		_apply_area_fx(pos, radius, seconds, tag, skill_key, fx_ctx)
	elif multiplayer.is_server():
		for peer_id in _zone_recipients_for_pos(pos):
			sync_area_mark.rpc_id(peer_id, pos, radius, seconds, tag, skill_key, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_area_mark(pos: Vector3, radius: float, seconds: float, tag: String, skill_key: String = "", fx_ctx: Dictionary = {}) -> void:
	_apply_area_fx(pos, radius, seconds, tag, skill_key, fx_ctx)


func _apply_area_fx(pos: Vector3, radius: float, seconds: float, tag: String, skill_key: String, fx_ctx: Dictionary) -> void:
	AimIndicator.spawn_area_mark(get_tree(), pos, radius, seconds, tag)
	var ctx := fx_ctx.duplicate()
	ctx["duration"] = seconds
	ctx["tag"] = tag
	var cf := str(ctx.get("caster_faction", ""))
	if not cf.is_empty():
		ctx["hostile"] = not are_allies(cf, my_faction)
	FxLibrary.spawn_zone(get_tree(), skill_key, pos, radius, ctx)


## Visual-only impact announcement (explosive trap detonation, placed ground blasts).
func announce_impact(pos: Vector3, skill_key: String, fx_ctx: Dictionary = {}) -> void:
	if preview:
		FxLibrary.spawn_impact(get_tree(), skill_key, pos, fx_ctx)
	elif multiplayer.is_server():
		for peer_id in _zone_recipients_for_pos(pos):
			sync_impact_fx.rpc_id(peer_id, pos, skill_key, fx_ctx)


@rpc("authority", "call_remote", "reliable")
func sync_impact_fx(pos: Vector3, skill_key: String, fx_ctx: Dictionary = {}) -> void:
	FxLibrary.spawn_impact(get_tree(), skill_key, pos, fx_ctx)


func clear_area(tag: String) -> void:
	if tag.is_empty():
		return
	if preview:
		AimIndicator.clear_area_mark(get_tree(), tag)
	elif multiplayer.is_server():
		for peer_id in live_peers():
			sync_clear_area.rpc_id(peer_id, tag)


@rpc("authority", "call_remote", "reliable")
func sync_clear_area(tag: String) -> void:
	AimIndicator.clear_area_mark(get_tree(), tag)


## --- Sync ---------------------------------------------------------------------

func _sync_frame(capped: float) -> void:
	var peers := live_peers()
	_match_sync_accum += capped
	if _match_sync_accum >= 1.0 or _match_dirty:
		_match_sync_accum = 0.0
		_match_dirty = false
		for peer_id in peers:
			sync_match.rpc_id(peer_id, score["aethor"], score["drakhar"], seconds_left, match_phase,
				end_winner, end_reason, sim_clock)
	_relic_sync_accum += capped
	if _relic_dirty or _relic_sync_accum >= 0.1:
		_relic_sync_accum = 0.0
		_relic_dirty = false
		for peer_id in peers:
			sync_relic.rpc_id(peer_id, control, contested, holder)


@rpc("authority", "call_remote", "reliable")
func sync_match(p_aethor: int, p_drakhar: int, p_seconds_left: float, p_phase: String,
		p_winner: String, p_reason: String, p_clock: float) -> void:
	var phase_before := c_phase
	c_score = {"aethor": p_aethor, "drakhar": p_drakhar}
	c_seconds_left = p_seconds_left
	c_phase = p_phase
	c_end_winner = p_winner
	c_end_reason = p_reason
	_sync_client_server_clock(p_clock)
	if phase_before != p_phase:
		if p_phase == "encerrada":
			c_banner_left = MatchRules.END_BANNER_SECONDS
		if p_phase != "aguardando":
			c_castle_active = false
			c_war_counting = false
			c_my_duel.clear()
			c_my_trade.clear()
			duel_state_changed.emit()
			trade_state_changed.emit()
		var world := _world_node()
		if world != null and world.has_method("on_match_phase_changed"):
			world.on_match_phase_changed(p_phase)
		castle_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_relic(p_control: float, p_contested: bool, p_holder: String) -> void:
	c_control = p_control
	c_contested = p_contested
	c_holder = p_holder


## Client-side clock and banner extrapolation between sync packets.
func _client_frame(capped: float) -> void:
	_advance_client_clock(capped)
	if c_phase == "em_jogo":
		c_seconds_left = maxf(0.0, c_seconds_left - capped)
	elif c_phase == "encerrada":
		c_banner_left = maxf(0.0, c_banner_left - capped)
	if wallet_sync_pending and _wallet_sync_timeout_ms > 0 and Time.get_ticks_msec() >= _wallet_sync_timeout_ms:
		wallet_sync_pending = false
		_wallet_sync_timeout_ms = 0
		wallet_changed.emit()


## The clock every cooldown bar and the HUD use on a client.
func clock() -> float:
	if preview or (is_server and multiplayer.is_server()):
		return sim_clock
	if _net_clock_has:
		c_sim_clock = maxf(c_sim_clock, NetInterp.sample_monotonic_clock(_net_clock_state, _local_time(), c_sim_clock))
	return c_sim_clock


## ============================================================================
## Castle Main Square (Peacetime Hub): War Trigger, 1v1 Duels, Trade & Auction
## ============================================================================

func _account_key(peer_id: int) -> String:
	var w := str(_peer_wallets.get(peer_id, "")).strip_edges()
	if not w.is_empty():
		return "wallet:" + w
	return "peer:%d" % peer_id


func _peer_for_account_key(key: String) -> int:
	for pid in players:
		if _account_key(int(pid)) == key:
			return int(pid)
	return 0


func _should_start_war_from_peacetime(capped: float) -> bool:
	if castle_lock:
		return false
	if not _both_poles_present():
		peacetime_left = peacetime_seconds
		return false
	if autotest:
		return true
	if _war_ready_quorum_met():
		return true
	peacetime_left = maxf(0.0, peacetime_left - capped)
	if peacetime_left <= 0.0:
		return true
	return false


func _war_ready_quorum_met() -> bool:
	var aethor_r := 0
	var drakhar_r := 0
	for pid in _war_ready_peers:
		if not players.has(pid):
			continue
		var f := str((players[pid] as Dictionary).get("faction", ""))
		if f == "aethor":
			aethor_r += 1
		elif f == "drakhar":
			drakhar_r += 1
	return aethor_r >= 1 and drakhar_r >= 1


## --- Weekly Sunday Castle War (3-Nation Relic + Guild Enlistment + Buff) ---

func is_castle_war_active_now() -> bool:
	if is_server and multiplayer.is_server():
		return _mmo_war_active
	return c_war_open and bool((c_castle_war.get("active_war", {}) as Dictionary).get("active", false))


## Multiplicative stat bonus (+20% HP, +20% MP, +20% ATK) for the reigning
## Castle Champion nation. Cleanly returns 1.0 during an active Castle War so
## every Sunday battle is a fair fight.
func champion_stat_multiplier(nation: String) -> float:
	if preview:
		return 1.0
	if is_server and multiplayer.is_server():
		if not mmorpg:
			return 1.0
		var champ: Dictionary = _castle_war.get("champion", {})
		return CastleWarRules.stat_multiplier(champ, nation, unix_now(), _mmo_war_active)
	if c_champion_nation.is_empty() or c_champion_nation != nation:
		return 1.0
	if is_castle_war_active_now():
		return 1.0
	var champ_c := {"nation": c_champion_nation, "expires_at": c_champion_expires_at}
	return CastleWarRules.stat_multiplier(champ_c, nation, unix_now(), false)


func champion_seconds_left() -> int:
	var champ: Dictionary = _castle_war.get("champion", {}) if (is_server and multiplayer.is_server()) else {"nation": c_champion_nation, "expires_at": c_champion_expires_at}
	return CastleWarRules.seconds_left_champion(champ, unix_now())


func _srv_init_castle_war_on_boot() -> void:
	var now := unix_now()
	var slot := WarScheduleRules.current_slot_id(now)
	var aw: Dictionary = _castle_war.get("active_war", CastleWarRules.create_active_war(slot))
	if bool(aw.get("active", false)):
		var ends_at := int(aw.get("ends_at", 0))
		if ends_at > 0 and now >= ends_at:
			# VPS restarted after the scheduled battle end: finalize payout & buff now.
			_mmo_war_active = true
			_mmo_end_war()
			return
		# Mid-war restart: resume cleanly with persisted scores, relic, and K/D!
		_mmo_war_active = true
		_castle_war_gm_override = not WarScheduleRules.is_open(now)
		_mmo_war_kills = (aw.get("kills", CastleWarRules.empty_nation_ints()) as Dictionary).duplicate(true)
		_castle_sync_dirty = true
		return
	var saved_slot := int(_castle_war.get("slot_start", 0))
	if saved_slot <= 0:
		_castle_war["slot_start"] = slot
		_srv_save_castle_war(true)
	elif saved_slot < slot and not WarScheduleRules.is_open(now):
		# A previous Sunday passed while the server was offline: reset enlistments for the new week.
		_castle_war["slot_start"] = slot
		_castle_war["enlisted_guilds"] = {}
		_castle_war["roster_locked"] = false
		_castle_war["locked_rosters"] = {}
		_srv_save_castle_war(true)


func _srv_save_castle_war(flush_now: bool = false) -> void:
	if _store != null:
		_store.set_castle_war_state(_castle_war, flush_now)


## True while players may enter the war zone.
func _mmo_war_open_now() -> bool:
	return autotest or _mmo_war_active or WarScheduleRules.is_open(unix_now())


func _srv_refresh_all_pawn_growth() -> void:
	for pawn in _live_pawns():
		if not pawn.is_mob and not pawn.is_clone and not pawn._is_bystander():
			pawn.apply_hero_growth(true)


func _srv_ensure_war_participant(peer_id: int) -> Dictionary:
	if not players.has(peer_id):
		return {}
	var aw: Dictionary = _castle_war["active_war"]
	var parts: Dictionary = aw["participants"]
	var mkey := _guild_member_key(peer_id)
	if not parts.has(mkey):
		var info: Dictionary = players[peer_id]
		var nat := str(info.get("faction", "aethor"))
		_srv_ensure_guilds_loaded()
		var gid := GuildRules.find_member_guild_id(_guilds, mkey)
		var gtag := str((_guilds.get(gid, {}) as Dictionary).get("tag", "")) if not gid.is_empty() else ""
		parts[mkey] = {
			"char_key": mkey,
			"account_key": str(_peer_account_keys.get(peer_id, "")),
			"char_id": str(_peer_char_ids.get(peer_id, "")),
			"name": str(info.get("name", "Hero")),
			"nation": nat,
			"guild_id": gid,
			"guild_tag": gtag,
			"kills": 0,
			"deaths": 0,
			"entered": true,
		}
		aw["participants"] = parts
	else:
		(parts[mkey] as Dictionary)["entered"] = true
		(parts[mkey] as Dictionary)["name"] = str((players[peer_id] as Dictionary).get("name", "Hero"))
	return parts[mkey]


## Open, lock rosters at 1h cutoff, persist mid-war, and close the Sunday war window.
func _step_mmo_war(capped: float) -> void:
	if _mmo_war_active:
		_castle_war_save_accum += capped
		if _castle_war_dirty and _castle_war_save_accum >= 10.0:
			_castle_war_save_accum = 0.0
			_castle_war_dirty = false
			_srv_save_castle_war(false)
		_war_party_sync_accum += capped
		if _war_party_sync_accum >= 0.5:
			_war_party_sync_accum = 0.0
			_srv_sync_war_parties()
	_mmo_war_accum += capped
	if _mmo_war_accum < 1.0:
		return
	_mmo_war_accum = 0.0
	var now := unix_now()
	if _mmo_war_active:
		var ends_at := int((_castle_war["active_war"] as Dictionary).get("ends_at", 0))
		if ends_at > 0 and now >= ends_at:
			_mmo_end_war()
		return
	if autotest:
		return
	var slot := WarScheduleRules.current_slot_id(now)
	if int(_castle_war.get("slot_start", 0)) != slot:
		_castle_war["slot_start"] = slot
		_castle_war["enlisted_guilds"] = {}
		_castle_war["roster_locked"] = false
		_castle_war["locked_rosters"] = {}
		_srv_save_castle_war(true)
		_castle_sync_dirty = true
	# 1-hour before war: lock guild rosters so no post-cutoff guild hopping can occur.
	var deadline := WarScheduleRules.enlist_deadline(slot)
	if now >= deadline and not bool(_castle_war.get("roster_locked", false)):
		_srv_ensure_guilds_loaded()
		_castle_war = CastleWarRules.lock_rosters(_castle_war, _guilds)
		_srv_save_castle_war(true)
		_castle_sync_dirty = true
		if _castle_war_cutoff_slot != slot:
			_castle_war_cutoff_slot = slot
			var count := (_castle_war["enlisted_guilds"] as Dictionary).size()
			system_chat("Inscrições da Guerra do Castelo encerradas (%d guildas inscritas). Elencos travados! A batalha começa em 1 hora." % count)
	var open := WarScheduleRules.is_open(now)
	if open:
		_mmo_begin_war(false, WarScheduleRules.DURATION_SECONDS)
	elif WarScheduleRules.in_countdown(now):
		var next_slot := WarScheduleRules.next_start(now)
		if next_slot != _mmo_war_notice_slot:
			_mmo_war_notice_slot = next_slot
			system_chat("A Guerra do Castelo começa em %d minutos! Guildas inscritas: preparem-se no Arauto do Castelo." % (WarScheduleRules.seconds_until_open(now) / 60 + 1))


func _mmo_begin_war(dry_run: bool = false, duration_sec: int = WarScheduleRules.DURATION_SECONDS, gm_triggered: bool = false) -> void:
	var now := unix_now()
	var slot := WarScheduleRules.current_slot_id(now)
	_srv_ensure_guilds_loaded()
	if not bool(_castle_war.get("roster_locked", false)):
		_castle_war = CastleWarRules.lock_rosters(_castle_war, _guilds)
	var ends_at := (now + maxi(30, duration_sec)) if gm_triggered else (slot + WarScheduleRules.DURATION_SECONDS)
	var aw := CastleWarRules.create_active_war(slot, dry_run, ends_at)
	aw["active"] = true
	_castle_war["slot_start"] = slot
	_castle_war["active_war"] = aw
	_mmo_war_active = true
	_castle_war_gm_override = gm_triggered
	_war_stats.clear()
	_mmo_war_kills = CastleWarRules.empty_nation_ints()
	_war_superchat_last.clear()
	_castle_war_dirty = false
	_castle_war_save_accum = 0.0
	_relic_carry = RelicCarryRules.create_state(ZoneRules.zone_y(ZoneRules.ZONE_WAR))
	c_relic_carry = _relic_carry.duplicate(true)
	_srv_broadcast_relic_carry_state()
	_srv_save_castle_war(true)
	# Expiring / pausing the previous champion buff cleanly at battle start.
	_srv_refresh_all_pawn_growth()
	var mins := maxi(1, int(ceil(float(ends_at - now) / 60.0)))
	var mode_tag := " [SIMULAÇÃO GM]" if dry_run else ""
	system_chat("A Guerra do Castelo começou%s! Arena aberta por %d min. Guildas inscritas: entrem pelo Arauto!" % [mode_tag, mins])
	_castle_sync_dirty = true


func _step_mmo_war_relic(pawns: Array, capped: float) -> void:
	var snaps: Array = []
	for pawn in pawns:
		if pawn.is_mob or pawn.is_clone:
			continue
		if player_zone(int(pawn.owner_id)) != ZoneRules.ZONE_WAR:
			continue
		snaps.append({
			"id": int(pawn.owner_id),
			"name": str(pawn.info.get("name", "Hero")),
			"nation": str(pawn.info.get("faction", "")),
			"pos": pawn.position,
			"alive": bool(pawn.alive),
		})
	var res := RelicCarryRules.step(_relic_carry, snaps, capped)
	_relic_carry = res["state"]
	var ev := str(res["event"])
	var aw: Dictionary = _castle_war["active_war"]
	aw["scores"] = (_relic_carry["scores"] as Dictionary).duplicate(true)
	if not ev.is_empty():
		_announce_relic_carry_event(ev, str(res["event_nation"]), str(res["event_actor"]))
		_castle_war_dirty = true
		_castle_sync_dirty = true
		if ev == "delivered" or ev == "won":
			_srv_save_castle_war(false)
			for pawn in pawns:
				if pawn.alive and not pawn.is_mob and not pawn.is_clone and player_zone(int(pawn.owner_id)) == ZoneRules.ZONE_WAR:
					if str(pawn.info.get("faction", "")) == str(res["event_nation"]) and players.has(int(pawn.owner_id)):
						record_quest_event(int(pawn.owner_id), "war_relic", 1)
	_relic_carry_sync_accum += capped
	if bool(res["changed"]) and (not ev.is_empty() or _relic_carry_sync_accum >= 0.15):
		_relic_carry_sync_accum = 0.0
		_srv_broadcast_relic_carry_state()
		_castle_sync_dirty = true


## Resolve the Sunday Castle War, distribute Castle Box gold by K/D (online +
## offline), grant the weekly +20% HP/MP/ATK nation buff, and return fighters
## to Castle Square.
func _mmo_end_war() -> void:
	if not _mmo_war_active:
		return
	var now := unix_now()
	var aw: Dictionary = _castle_war["active_war"]
	var dry_run := bool(aw.get("dry_run", false))
	var slot_start := int(aw.get("slot_start", _castle_war.get("slot_start", WarScheduleRules.last_start(now))))
	var scores_map: Dictionary = aw.get("scores", CastleWarRules.empty_nation_ints())
	var kills_map: Dictionary = aw.get("kills", CastleWarRules.empty_nation_ints())
	var relic_owner := str((aw.get("relic", {}) as Dictionary).get("owner", ""))
	var participants: Dictionary = aw.get("participants", {})

	var enlisted_by_nation := CastleWarRules.enlisted_counts_by_nation(_castle_war)
	var entered_by_nation := CastleWarRules.empty_nation_ints()
	for ck in participants.keys():
		var p: Dictionary = participants[ck]
		if bool(p.get("entered", false)):
			var nat := str(p.get("nation", ""))
			if entered_by_nation.has(nat):
				entered_by_nation[nat] = int(entered_by_nation[nat]) + 1

	var decision := CastleWarRules.resolve_winner(scores_map, kills_map, relic_owner, enlisted_by_nation, entered_by_nation)
	var winner := str(decision["winner"])
	var reason := str(decision["reason"])
	var total_paid := 0
	var payout_by_char := {}

	if dry_run:
		system_chat("Simulação da Guerra do Castelo encerrada (vencedor: %s | R:%d A:%d U:%d). Sem alteração de caixa ou buff."
			% [nation_name(winner) if CastleWarRules.valid_nation(winner) else winner,
			int(scores_map.get("drakhar", 0)), int(scores_map.get("aethor", 0)), int(scores_map.get("uni", 0))])
	elif CastleWarRules.valid_nation(winner):
		var paid_res := _srv_pay_castle_war_box(winner, participants, now)
		total_paid = int(paid_res["total_paid"])
		payout_by_char = paid_res["payout_by_char"]
		var next_war := WarScheduleRules.next_war_start_after(slot_start)
		_castle_war["champion"] = {
			"nation": winner,
			"won_at": now,
			"expires_at": next_war,
			"slot_start": slot_start,
		}
		_castle_war["last_recap"] = CastleWarRules.build_recap(
			slot_start, now, winner, reason, scores_map, kills_map, total_paid, participants, payout_by_char
		)
		system_chat("GUERRA DO CASTELO: %s venceu! (Rocket %d · Arbone %d · Uni %d). Caixa paga: %d Ouro. Bônus semanal +20%% HP/MP/ATK ativo para %s!"
			% [nation_name(winner), int(scores_map.get("drakhar", 0)), int(scores_map.get("aethor", 0)), int(scores_map.get("uni", 0)), total_paid, nation_name(winner)])
	else:
		_castle_war["last_recap"] = CastleWarRules.build_recap(
			slot_start, now, winner, reason, scores_map, kills_map, 0, participants, {}
		)
		if reason == "no_enlistments" or reason == "no_show":
			system_chat("Guerra do Castelo encerrada sem combate. A caixa de %d Ouro acumula para o próximo domingo." % castle_box)
		else:
			system_chat("Guerra do Castelo terminou empatada (Rocket %d · Arbone %d · Uni %d). A caixa de %d Ouro acumula para o próximo domingo!"
				% [int(scores_map.get("drakhar", 0)), int(scores_map.get("aethor", 0)), int(scores_map.get("uni", 0)), castle_box])

	_mmo_war_active = false
	_castle_war_gm_override = false
	var next_slot := WarScheduleRules.next_start(now)
	_castle_war["active_war"] = CastleWarRules.create_active_war(next_slot)
	if not dry_run:
		_castle_war["slot_start"] = next_slot
		_castle_war["enlisted_guilds"] = {}
		_castle_war["roster_locked"] = false
		_castle_war["locked_rosters"] = {}
	_srv_save_castle_war(true)

	for pid in players.keys():
		if player_zone(int(pid)) == ZoneRules.ZONE_WAR:
			_srv_travel_peer(int(pid), ZoneRules.ZONE_CASTLE, 1)
	if _guilds_dirty:
		_guilds_dirty = false
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
	_war_stats.clear()
	_srv_refresh_all_pawn_growth()
	_castle_sync_dirty = true
	_push_castle_state()


## Pay the Castle Box to all winning-nation fighters who entered the battle
## (both currently online peers AND disconnected fighters via ServerStore).
func _srv_pay_castle_war_box(winner: String, participants: Dictionary, now: int) -> Dictionary:
	var out := {"total_paid": 0, "payout_by_char": {}}
	if castle_box <= 0:
		return out
	var entries: Array = []
	var idx_to_ck := {}
	var seq := 1
	for ck in participants.keys():
		var p: Dictionary = participants[ck]
		if not bool(p.get("entered", false)) or str(p.get("nation", "")) != winner:
			continue
		idx_to_ck[seq] = str(ck)
		entries.append({
			"id": seq,
			"kills": int(p.get("kills", 0)),
			"deaths": int(p.get("deaths", 0)),
		})
		seq += 1
	if entries.is_empty():
		return out
	var total := castle_box
	var shares := GoldSinkRules.payout(total, entries)
	castle_box = 0
	_srv_sync_economy(true)
	var store := _srv_ensure_store()
	var payout_by_char := {}
	for sid_v in shares.keys():
		var sid := int(sid_v)
		var share := int(shares[sid_v])
		if share <= 0:
			continue
		var ck := str(idx_to_ck.get(sid, ""))
		if ck.is_empty() or not participants.has(ck):
			continue
		var p: Dictionary = participants[ck]
		payout_by_char[ck] = share
		var acc_key := str(p.get("account_key", ""))
		var cid := str(p.get("char_id", ""))
		var online_pid := _srv_find_online_peer(acc_key, cid) if (not acc_key.is_empty() and not cid.is_empty()) else 0
		if online_pid <= 0:
			# Fallback for autotest / non-account peers keyed by peer_id.
			for pid in players.keys():
				if _guild_member_key(int(pid)) == ck:
					online_pid = int(pid)
					break
		var msg := "Guerra do Castelo: sua nação (%s) venceu! Você recebeu %d Ouro (K/D %d/%d) da Caixa do Castelo." % [nation_name(winner), share, int(p.get("kills", 0)), int(p.get("deaths", 0))]
		var notice := {
			"id": "cw_%d_%s" % [now, ck],
			"ts": now,
			"text": msg,
			"gm_actor": "Guerra do Castelo",
			"action_id": "castle_war_payout",
		}
		if online_pid > 0:
			var w := _server_wallet(online_pid)
			w["gold"] = mini(GOLD_CAP, int(w["gold"]) + share)
			_push_wallet(online_pid)
			_srv_persist_peer_character(online_pid, true)
			if is_peer_live(online_pid):
				gm_notice_received.rpc_id(online_pid, notice)
		elif not acc_key.is_empty() and not cid.is_empty():
			store.credit_character_gold(acc_key, cid, share, GOLD_CAP, true)
			store.queue_gm_notice(acc_key, cid, notice)
		if not acc_key.is_empty() and not cid.is_empty():
			_srv_emit_audit(acc_key, cid, str(p.get("name", "")), "gold_change", "castle_war_payout", {
				"delta": share,
				"winner": winner,
				"kills": int(p.get("kills", 0)),
				"deaths": int(p.get("deaths", 0)),
			}, {}, true, "Guerra do Castelo: +%d Ouro" % share)
	out["total_paid"] = total
	out["payout_by_char"] = payout_by_char
	return out


## Client -> Server: guild leader enlists their guild for 500g (100% into castle_box).
func request_castle_war_enlist(prefer_treasury: bool = true) -> void:
	if preview:
		_solo_castle_war_enlist(prefer_treasury)
		return
	if is_client_connected():
		server_castle_war_enlist.rpc_id(1, prefer_treasury)


func _emit_war_feedback(msg: String) -> void:
	system_chat(msg)


@rpc("any_peer", "call_remote", "reliable")
func server_castle_war_enlist(prefer_treasury: bool = true) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var guild: Dictionary = _guilds.get(gid, {}) if not gid.is_empty() else {}
	var wallet := _server_wallet(sender)
	var now := unix_now()
	var check := CastleWarRules.enlist_guild(_castle_war, guild, mkey, int(wallet["gold"]), prefer_treasury, now, autotest)
	if not bool(check["ok"]):
		var err := str(check["error"])
		var msg := "Não foi possível inscrever a guilda na Guerra do Castelo."
		match err:
			"no_guild":
				msg = "Você precisa pertencer a uma guilda para participar da Guerra do Castelo."
			"leader_only":
				msg = "Apenas o líder da guilda pode inscrevê-la na Guerra do Castelo."
			"war_in_progress":
				msg = "A Guerra do Castelo já está em andamento."
			"enlistment_closed":
				msg = "As inscrições encerraram 1 hora antes da Guerra do Castelo (domingo 11:00 Brasília)."
			"already_enlisted":
				msg = "Sua guilda já está inscrita na Guerra do Castelo desta semana!"
			"insufficient_gold":
				msg = "Ouro insuficiente: são necessários %d Ouro (%s)." % [CastleWarRules.ENLIST_FEE, "Cofre ou carteira" if prefer_treasury else "Carteira pessoal"]
		_send_mmorpg_feedback(sender, msg)
		return
	var paid_from := str(check["paid_from"])
	if paid_from == "treasury":
		var wd := GuildRules.withdraw(_guilds, gid, mkey, CastleWarRules.ENLIST_FEE, now)
		if not bool(wd["ok"]):
			_send_mmorpg_feedback(sender, "Cofre da guilda insuficiente para pagar 500 Ouro.")
			return
		_guilds = wd["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
	else:
		wallet["gold"] = maxi(0, int(wallet["gold"]) - CastleWarRules.ENLIST_FEE)
		_push_wallet(sender)
		_srv_persist_peer_character(sender, true)
	# 100% of the 500g enlistment fee goes straight into the Castle Box.
	castle_box += CastleWarRules.ENLIST_FEE
	_srv_sync_economy(true)
	_castle_war = check["state"]
	_srv_save_castle_war(true)
	var entry: Dictionary = check["entry"]
	var src_label := "Cofre da Guilda" if paid_from == "treasury" else "Carteira do Líder"
	system_chat("Guilda [%s] %s (%s) inscrita na Guerra do Castelo! +500 Ouro na Caixa do Castelo (%d Ouro total)."
		% [str(entry["tag"]), str(entry["name"]), nation_name(str(entry["nation"])), castle_box])
	_send_mmorpg_feedback(sender, "Guilda inscrita na Guerra do Castelo! 500 Ouro pagos via %s (100%% na Caixa do Castelo)." % src_label)
	_castle_sync_dirty = true
	_push_castle_state()


## --- Nation-Wide War Party, Leader Voice Mute/Unmute & War Superchat -------

func request_war_voice_mute(target_char_key: String, muted: bool) -> void:
	if preview:
		if castle_preview and mmorpg and bool((_castle_war.get("active_war", {}) as Dictionary).get("active", false)):
			_castle_war["active_war"] = CastleWarRules.set_voice_muted(_castle_war["active_war"], target_char_key, muted)
			_sync_solo_castle_war_ui()
			var act := "silenciou a voz de" if muted else "reativou a voz de"
			system_chat("[Guerra Solo] Líder %s %s %s." % [my_name, act, target_char_key])
		return
	if not is_client_connected():
		return
	server_war_set_voice_mute.rpc_id(1, target_char_key, muted)


@rpc("any_peer", "call_remote", "reliable")
func server_war_set_voice_mute(target_char_key: String, muted: bool) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg and _mmo_war_active):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or player_zone(sender) != ZoneRules.ZONE_WAR:
		return
	_srv_ensure_guilds_loaded()
	var actor_key := _guild_member_key(sender)
	var actor_nat := str((players[sender] as Dictionary).get("faction", ""))
	var target_pid := 0
	var target_nat := ""
	var target_name := ""
	for pid in players.keys():
		if _guild_member_key(int(pid)) == target_char_key:
			target_pid = int(pid)
			target_nat = str((players[pid] as Dictionary).get("faction", ""))
			target_name = str((players[pid] as Dictionary).get("name", ""))
			break
	if target_pid <= 0:
		var parts: Dictionary = (_castle_war["active_war"] as Dictionary).get("participants", {})
		if parts.has(target_char_key):
			target_nat = str((parts[target_char_key] as Dictionary).get("nation", ""))
			target_name = str((parts[target_char_key] as Dictionary).get("name", ""))
	var check := CastleWarRules.can_moderate_voice(_castle_war, _guilds, actor_key, actor_nat, target_char_key, target_nat)
	if not bool(check["ok"]):
		_send_mmorpg_feedback(sender, "Apenas líderes de guildas inscritas podem silenciar/ativar voz da própria nação.")
		return
	_castle_war["active_war"] = CastleWarRules.set_voice_muted(_castle_war["active_war"], target_char_key, muted)
	_castle_war_dirty = true
	_voice_members_at = -1000
	var actor_name := str((players[sender] as Dictionary).get("name", ""))
	var action_pt := "silenciou a voz de" if muted else "reativou a voz de"
	for pid in live_peers():
		if player_zone(int(pid)) == ZoneRules.ZONE_WAR and str((players[pid] as Dictionary).get("faction", "")) == actor_nat:
			receive_chat.rpc_id(int(pid), "", "", "[Guerra] Líder %s %s %s." % [actor_name, action_pt, target_name], true)
	_srv_sync_war_parties()


func request_war_superchat(text: String) -> void:
	var clean := ChatRules.clean_line(text)
	if clean.is_empty():
		return
	if preview:
		var gid := GuildRules.find_member_guild_id(_solo_guilds, "local")
		var gtag := str((_solo_guilds.get(gid, {}) as Dictionary).get("tag", "SOLO")) if not gid.is_empty() else "SOLO"
		war_superchat_received.emit(my_name, my_faction, gtag, clean)
		return
	if is_client_connected():
		server_war_superchat.rpc_id(1, clean)


## ============================================================================
## Solo Castle & Castle War Sandbox (offline testing anytime, outside Sunday)
## ============================================================================
var _solo_guilds := {}
var _solo_war_sync_accum := 0.0


func init_solo_castle_war_sandbox() -> void:
	var now := unix_now()
	var slot := WarScheduleRules.current_slot_id(now)
	_castle_war = CastleWarRules.create_state(slot)
	castle_box = maxi(castle_box, 1000)
	c_castle_box = castle_box
	c_war_open = true
	c_war_next_in = WarScheduleRules.seconds_until_open(now)
	# Ensure the local player leads a practice guild so 500g enlistment,
	# leader voice mute/unmute, and Superchat work immediately offline.
	_solo_guilds.clear()
	var res := GuildRules.create_guild(
		_solo_guilds, "Guarda Real", "SOLO", my_faction,
		"local", my_name if not my_name.is_empty() else "Ralph", my_class,
		maxi(gold, GuildRules.CREATE_FEE), now
	)
	if bool(res.get("ok", false)):
		_solo_guilds = res["guilds"]
		var gid := str((res.get("guild", {}) as Dictionary).get("id", ""))
		if not gid.is_empty() and _solo_guilds.has(gid):
			var g: Dictionary = _solo_guilds[gid]
			g["treasury"] = 600
			_solo_guilds[gid] = g
			my_guild = g.duplicate(true)
			guild_changed.emit()
	_solo_war_sync_accum = 0.0
	_sync_solo_castle_war_ui()


func _solo_castle_war_enlist(prefer_treasury: bool) -> void:
	var now := unix_now()
	var gid := GuildRules.find_member_guild_id(_solo_guilds, "local")
	var guild: Dictionary = _solo_guilds.get(gid, {}) if not gid.is_empty() else {}
	var check := CastleWarRules.enlist_guild(_castle_war, guild, "local", gold, prefer_treasury, now, true)
	if not bool(check["ok"]):
		system_chat("[Guerra Solo] Não foi possível inscrever (%s)." % str(check.get("error", "")))
		return
	var paid_from := str(check["paid_from"])
	if paid_from == "treasury":
		var wd := GuildRules.withdraw(_solo_guilds, gid, "local", CastleWarRules.ENLIST_FEE, now)
		if bool(wd.get("ok", false)):
			_solo_guilds = wd["guilds"]
			my_guild = (_solo_guilds.get(gid, {}) as Dictionary).duplicate(true)
			guild_changed.emit()
	else:
		gold = maxi(0, gold - CastleWarRules.ENLIST_FEE)
		wallet_changed.emit()
	castle_box += CastleWarRules.ENLIST_FEE
	c_castle_box = castle_box
	_castle_war = check["state"]
	var entry: Dictionary = check["entry"]
	var src_lbl := "Cofre da Guilda" if paid_from == "treasury" else "Carteira do Líder"
	system_chat("[Guerra Solo] Guilda [%s] %s inscrita! 500 Ouro via %s → Caixa do Castelo: %d Ouro." % [
		str(entry["tag"]), str(entry["name"]), src_lbl, c_castle_box
	])
	_sync_solo_castle_war_ui()


func solo_start_castle_war() -> void:
	if not preview:
		return
	var now := unix_now()
	var gid := GuildRules.find_member_guild_id(_solo_guilds, "local")
	if not gid.is_empty() and not (_castle_war.get("enlisted_guilds", {}) as Dictionary).has(gid):
		_solo_castle_war_enlist(true)
	_castle_war = CastleWarRules.lock_rosters(_castle_war, _solo_guilds)
	var slot := int(_castle_war.get("slot_start", WarScheduleRules.current_slot_id(now)))
	var aw := CastleWarRules.create_active_war(slot, false, now + WarScheduleRules.DURATION_SECONDS)
	aw["active"] = true
	aw["started_at"] = now
	aw["seconds_left"] = float(WarScheduleRules.DURATION_SECONDS)
	var parts: Dictionary = aw["participants"]
	parts["local"] = {
		"acc_key": "local",
		"char_id": "local",
		"name": my_name if not my_name.is_empty() else "Ralph",
		"nation": my_faction,
		"guild_id": gid,
		"guild_tag": str((_solo_guilds.get(gid, {}) as Dictionary).get("tag", "SOLO")),
		"kills": 0,
		"deaths": 0,
		"entered": true,
	}
	aw["participants"] = parts
	_castle_war["active_war"] = aw
	c_champion_nation = ""
	c_champion_expires_at = 0
	_apply_solo_hero_buff_refresh()
	_sync_solo_castle_war_ui()
	system_chat("[Guerra Solo] Guerra do Castelo iniciada! Capture a Relíquia Central (+5 pts, +1/10s) e teste Superchat/Voz.")
	request_zone_travel(ZoneRules.ZONE_WAR)


func solo_end_castle_war() -> void:
	if not preview:
		return
	var aw: Dictionary = _castle_war.get("active_war", {})
	if not bool(aw.get("active", false)):
		return
	var now := unix_now()
	var enlisted_by := CastleWarRules.enlisted_counts_by_nation(_castle_war)
	var entered_by := CastleWarRules.empty_nation_ints()
	var parts: Dictionary = aw.get("participants", {})
	for ck in parts.keys():
		var p: Dictionary = parts[ck]
		var pn := str(p.get("nation", ""))
		if bool(p.get("entered", false)) and entered_by.has(pn):
			entered_by[pn] = int(entered_by[pn]) + 1
	var scores: Dictionary = aw.get("scores", CastleWarRules.empty_nation_ints())
	var kills: Dictionary = aw.get("kills", CastleWarRules.empty_nation_ints())
	var relic_owner := str((aw.get("relic", {}) as Dictionary).get("owner", ""))
	var res := CastleWarRules.resolve_winner(scores, kills, relic_owner, enlisted_by, entered_by)
	var winner := str(res["winner"])
	if not CastleWarRules.valid_nation(winner):
		winner = my_faction
	var paid := 0
	var payout_by_char := {}
	if c_castle_box > 0:
		paid = c_castle_box
		payout_by_char["local"] = paid
		gold = mini(GOLD_CAP, gold + paid)
		castle_box = 0
		c_castle_box = 0
		wallet_changed.emit()
	var slot := int(_castle_war.get("slot_start", WarScheduleRules.current_slot_id(now)))
	var next_slot := WarScheduleRules.next_war_start_after(slot)
	var champ := {"nation": winner, "won_at": now, "expires_at": next_slot, "slot_start": slot}
	_castle_war["champion"] = champ
	c_champion_nation = winner
	c_champion_expires_at = next_slot
	_castle_war["last_recap"] = CastleWarRules.build_recap(
		slot, now, winner, str(res["reason"]),
		scores, kills, paid, parts, payout_by_char
	)
	_castle_war["active_war"] = CastleWarRules.create_active_war(next_slot, false, 0)
	_castle_war["enlisted_guilds"] = {}
	_castle_war["roster_locked"] = false
	_castle_war["locked_rosters"] = {}
	_apply_solo_hero_buff_refresh()
	var world := _world_node()
	if world != null and world.has_method("update_champion_banners"):
		world.update_champion_banners(c_champion_nation)
	_sync_solo_castle_war_ui()
	system_chat("[Guerra Solo] %s venceu! +%d Ouro da Caixa do Castelo e Buff Campeão +20%% HP/MP/ATK ativado!" % [nation_name(winner), paid])
	if my_zone_id == ZoneRules.ZONE_WAR:
		request_zone_travel(ZoneRules.ZONE_CASTLE)


func _apply_solo_hero_buff_refresh() -> void:
	var pawn := _pawn_node(1)
	if pawn != null and pawn.has_method("apply_hero_growth"):
		pawn.apply_hero_growth(true)


func _step_solo_castle_war(delta: float) -> void:
	var aw: Dictionary = _castle_war.get("active_war", {})
	if not bool(aw.get("active", false)):
		return
	aw["seconds_left"] = maxf(0.0, float(aw.get("seconds_left", 0.0)) - delta)
	if my_zone_id == ZoneRules.ZONE_WAR:
		var counts := {"aethor": 0, "drakhar": 0, "uni": 0}
		var pawn := _pawn_node(1)
		if pawn != null and pawn.alive:
			var d := Vector2(pawn.position.x, pawn.position.z).length()
			if d <= RelicRules.RELIC_RADIUS:
				counts[my_faction] = 1
		var step := CastleWarRules.step_relic(aw.get("relic", {}), counts, delta)
		aw["relic"] = step["relic"]
		var scores: Dictionary = aw.get("scores", CastleWarRules.empty_nation_ints())
		var cap_nat := str(step["captured_by"])
		if not cap_nat.is_empty():
			scores[cap_nat] = int(scores.get(cap_nat, 0)) + int(step["capture_points"])
			system_chat("[Guerra Solo] %s capturou a Relíquia Central! (+%d pts)" % [nation_name(cap_nat), int(step["capture_points"])])
		var hold_nat := str(step["hold_by"])
		if not hold_nat.is_empty():
			scores[hold_nat] = int(scores.get(hold_nat, 0)) + int(step["hold_points"])
		aw["scores"] = scores
	_castle_war["active_war"] = aw
	_solo_war_sync_accum += delta
	if _solo_war_sync_accum >= 0.25:
		_solo_war_sync_accum = 0.0
		_sync_solo_castle_war_ui()
	if float(aw.get("seconds_left", 0.0)) <= 0.0:
		solo_end_castle_war()


func _sync_solo_castle_war_ui() -> void:
	var now := unix_now()
	var aw: Dictionary = _castle_war.get("active_war", {})
	var gid := GuildRules.find_member_guild_id(_solo_guilds, "local")
	var enlisted: Dictionary = _castle_war.get("enlisted_guilds", {})
	var g_dict: Dictionary = _solo_guilds.get(gid, {}) if not gid.is_empty() else {}
	var gtag := str(g_dict.get("tag", "SOLO"))
	var champ: Dictionary = _castle_war.get("champion", {})
	var parts: Dictionary = aw.get("participants", {})
	var me_p: Dictionary = parts.get("local", {})
	c_castle_war = {
		"slot_start": int(_castle_war.get("slot_start", WarScheduleRules.current_slot_id(now))),
		"enlist_open": not bool(aw.get("active", false)),
		"roster_locked": bool(_castle_war.get("roster_locked", false)),
		"cutoff_in": WarScheduleRules.seconds_until_cutoff(now),
		"enlisted_guilds": enlisted.duplicate(true),
		"active_war": aw.duplicate(true),
		"champion": champ.duplicate(true),
		"last_recap": (_castle_war.get("last_recap", {}) as Dictionary).duplicate(true),
		"my_guild_id": gid,
		"my_guild_enlisted": not gid.is_empty() and enlisted.has(gid),
		"my_guild_is_leader": not gid.is_empty(),
		"my_guild_treasury": int(g_dict.get("treasury", 0)),
		"can_enter_ok": true,
		"can_enter_error": "",
		"my_kills": int(me_p.get("kills", 0)),
		"my_deaths": int(me_p.get("deaths", 0)),
		"my_est_share": c_castle_box,
	}
	c_war_am_leader = true
	c_war_am_muted = CastleWarRules.is_voice_muted(aw, "local")
	var pawn := _pawn_node(1)
	var hp := int(pawn.state.get("hp", 100)) if pawn != null else 100
	var mhp := maxi(1, int(pawn.state.get("max_hp", 100))) if pawn != null else 100
	var mp := int(pawn.state.get("mp", 50)) if pawn != null else 50
	var mmp := maxi(1, int(pawn.state.get("max_mp", 50))) if pawn != null else 50
	c_war_party = [
		{
			"peer_id": 1,
			"char_key": "local",
			"name": my_name if not my_name.is_empty() else "Ralph",
			"guild_tag": gtag,
			"is_leader": true,
			"hp": hp,
			"max_hp": mhp,
			"mp": mp,
			"max_mp": mmp,
			"alive": true,
			"voice_muted": c_war_am_muted,
		},
		{
			"peer_id": 9001,
			"char_key": "bot_vanguard",
			"name": "Lyra (Simulado)",
			"guild_tag": gtag,
			"is_leader": false,
			"hp": 110,
			"max_hp": 130,
			"mp": 45,
			"max_mp": 50,
			"alive": true,
			"voice_muted": CastleWarRules.is_voice_muted(aw, "bot_vanguard"),
		},
		{
			"peer_id": 9002,
			"char_key": "bot_archer",
			"name": "Kael (Simulado)",
			"guild_tag": gtag,
			"is_leader": false,
			"hp": 90,
			"max_hp": 90,
			"mp": 60,
			"max_mp": 70,
			"alive": true,
			"voice_muted": CastleWarRules.is_voice_muted(aw, "bot_archer"),
		},
	]
	castle_war_state_changed.emit()
	war_party_changed.emit()


@rpc("any_peer", "call_remote", "reliable", 3)
func server_war_superchat(text: String) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg and _mmo_war_active):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or player_zone(sender) != ZoneRules.ZONE_WAR:
		return
	_srv_ensure_guilds_loaded()
	var actor_key := _guild_member_key(sender)
	var actor_nat := str((players[sender] as Dictionary).get("faction", ""))
	var now_sec := float(Time.get_ticks_msec()) / 1000.0
	var last_at := float(_war_superchat_last.get(actor_key, 0.0))
	var check := CastleWarRules.can_send_superchat(_castle_war, _guilds, actor_key, actor_nat, text, last_at, now_sec)
	if not bool(check["ok"]):
		var err := str(check["error"])
		if err == "leader_only":
			_send_mmorpg_feedback(sender, "Apenas líderes de guildas inscritas podem usar o Superchat de Guerra.")
		elif err == "cooldown":
			_send_mmorpg_feedback(sender, "Aguarde %ds para enviar outro Superchat de Guerra." % int(ceil(float(check["wait_sec"]))))
		return
	_war_superchat_last[actor_key] = now_sec
	var clean := str(check["text"])
	var gid := GuildRules.find_member_guild_id(_guilds, actor_key)
	var gtag := str((_guilds.get(gid, {}) as Dictionary).get("tag", "")) if not gid.is_empty() else ""
	var sname := str((players[sender] as Dictionary).get("name", "Líder"))
	for pid in live_peers():
		if player_zone(int(pid)) == ZoneRules.ZONE_WAR and str((players[pid] as Dictionary).get("faction", "")) == actor_nat:
			receive_war_superchat.rpc_id(int(pid), sname, actor_nat, gtag, clean)


@rpc("authority", "call_remote", "reliable", 3)
func receive_war_superchat(sender_name: String, nation: String, guild_tag: String, text: String) -> void:
	war_superchat_received.emit(sender_name, nation, guild_tag, text)


func _srv_sync_war_parties() -> void:
	if not (is_server and multiplayer.is_server() and mmorpg and _mmo_war_active):
		return
	_srv_ensure_guilds_loaded()
	var aw: Dictionary = _castle_war["active_war"]
	var by_nation := {"aethor": [], "drakhar": [], "uni": []}
	var peers_by_nation := {"aethor": [], "drakhar": [], "uni": []}
	for pid in live_peers():
		var p := int(pid)
		if player_zone(p) != ZoneRules.ZONE_WAR:
			continue
		var info: Dictionary = players.get(p, {})
		var nat := str(info.get("faction", ""))
		if not by_nation.has(nat):
			continue
		var mkey := _guild_member_key(p)
		var gid := GuildRules.find_member_guild_id(_guilds, mkey)
		var gtag := str((_guilds.get(gid, {}) as Dictionary).get("tag", "")) if not gid.is_empty() else ""
		var is_ldr := CastleWarRules.is_enlisted_leader(_castle_war, _guilds, mkey, nat)
		var pawn := _pawn_node(p)
		var hp := int(pawn.state.get("hp", 100)) if pawn != null else 100
		var mhp := maxi(1, int(pawn.state.get("max_hp", 100))) if pawn != null else 100
		var mp := int(pawn.state.get("mp", 50)) if pawn != null else 50
		var mmp := maxi(1, int(pawn.state.get("max_mp", 50))) if pawn != null else 50
		var alive_now := bool(pawn.alive) if pawn != null else true
		(by_nation[nat] as Array).append({
			"peer_id": p,
			"char_key": mkey,
			"name": str(info.get("name", "Hero")),
			"guild_tag": gtag,
			"is_leader": is_ldr,
			"hp": hp,
			"max_hp": mhp,
			"mp": mp,
			"max_mp": mmp,
			"alive": alive_now,
			"voice_muted": CastleWarRules.is_voice_muted(aw, mkey),
		})
		(peers_by_nation[nat] as Array).append(p)
	for nat in CastleWarRules.NATIONS:
		var roster: Array = by_nation[nat]
		roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a["is_leader"]) != bool(b["is_leader"]):
				return bool(a["is_leader"])
			return str(a["name"]).to_lower() < str(b["name"]).to_lower())
		for p in peers_by_nation[nat]:
			var mkey := _guild_member_key(int(p))
			var am_ldr := CastleWarRules.is_enlisted_leader(_castle_war, _guilds, mkey, nat)
			var am_muted := CastleWarRules.is_voice_muted(aw, mkey)
			sync_war_party.rpc_id(int(p), roster, am_ldr, am_muted)


@rpc("authority", "call_remote", "reliable")
func sync_war_party(members: Array, am_leader: bool, am_muted: bool) -> void:
	c_war_party = members.duplicate(true)
	c_war_am_leader = am_leader
	c_war_am_muted = am_muted
	war_party_changed.emit()


func _srv_build_castle_war_payload_for_peer(pid: int) -> Dictionary:
	var now := unix_now()
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(pid)
	var nat := str((players.get(pid, {}) as Dictionary).get("faction", "aethor"))
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var guild: Dictionary = _guilds.get(gid, {}) if not gid.is_empty() else {}
	var aw: Dictionary = _castle_war.get("active_war", CastleWarRules.create_active_war())
	var parts: Dictionary = aw.get("participants", {})
	var my_part: Dictionary = parts.get(mkey, {})
	var my_kills := int(my_part.get("kills", 0))
	var my_deaths := int(my_part.get("deaths", 0))
	var my_est_share := 0
	if _mmo_war_active and castle_box > 0:
		var nation_entries: Array = []
		var my_seq := 0
		var seq := 1
		for ck in parts.keys():
			var p: Dictionary = parts[ck]
			if bool(p.get("entered", false)) and str(p.get("nation", "")) == nat:
				if str(ck) == mkey:
					my_seq = seq
				nation_entries.append({"id": seq, "kills": int(p.get("kills", 0)), "deaths": int(p.get("deaths", 0))})
				seq += 1
		if my_seq > 0:
			var est := GoldSinkRules.payout(castle_box, nation_entries)
			my_est_share = int(est.get(my_seq, 0))
	var enlisted: Dictionary = _castle_war.get("enlisted_guilds", {})
	var champ: Dictionary = _castle_war.get("champion", CastleWarRules.create_champion_state())
	var can_enter_res := CastleWarRules.can_enter_war(_castle_war, _guilds, mkey, nat)
	return {
		"slot_start": int(_castle_war.get("slot_start", WarScheduleRules.current_slot_id(now))),
		"enlisted_guilds": enlisted.duplicate(true),
		"roster_locked": bool(_castle_war.get("roster_locked", false)),
		"enlist_open": WarScheduleRules.is_enlistment_open(now) and not bool(_castle_war.get("roster_locked", false)),
		"cutoff_in": WarScheduleRules.seconds_until_cutoff(now),
		"active_war": {
			"active": _mmo_war_active,
			"dry_run": bool(aw.get("dry_run", false)),
			"ends_at": int(aw.get("ends_at", 0)),
			"seconds_left": maxi(0, int(aw.get("ends_at", 0)) - now) if _mmo_war_active else 0,
			"scores": (aw.get("scores", CastleWarRules.empty_nation_ints()) as Dictionary).duplicate(true),
			"kills": (aw.get("kills", CastleWarRules.empty_nation_ints()) as Dictionary).duplicate(true),
			"relic": (aw.get("relic", CastleWarRules.create_relic_state()) as Dictionary).duplicate(true),
		},
		"champion": champ.duplicate(true),
		"last_recap": (_castle_war.get("last_recap", {}) as Dictionary).duplicate(true),
		"my_guild_id": gid,
		"my_guild_enlisted": not gid.is_empty() and enlisted.has(gid),
		"my_guild_is_leader": not guild.is_empty() and str(guild.get("leader_key", "")) == mkey,
		"my_guild_treasury": int(guild.get("treasury", 0)),
		"can_enter_ok": bool(can_enter_res["ok"]),
		"can_enter_error": str(can_enter_res["error"]),
		"my_kills": my_kills,
		"my_deaths": my_deaths,
		"my_est_share": my_est_share,
	}


@rpc("authority", "call_remote", "reliable")
func sync_castle_war_state(payload: Dictionary) -> void:
	c_castle_war = payload.duplicate(true)
	var champ: Dictionary = c_castle_war.get("champion", {})
	var prev_champ := c_champion_nation
	var prev_exp := c_champion_expires_at
	c_champion_nation = str(champ.get("nation", ""))
	c_champion_expires_at = int(champ.get("expires_at", 0))
	if prev_champ != c_champion_nation or prev_exp != c_champion_expires_at:
		var world := _world_node()
		if world != null and world.has_method("update_champion_banners"):
			world.update_champion_banners(c_champion_nation)
	castle_war_state_changed.emit()


func _begin_war_round() -> void:
	_cancel_all_trades("Guerra iniciada: troca cancelada com segurança.")
	_refund_all_duels("Guerra iniciada: duelos encerrados e apostas reembolsadas.")
	_war_ready_peers.clear()
	match_phase = "em_jogo"
	_war_stats.clear()
	print("match: start seconds=%d score_cap=%d" % [int(match_seconds), MatchRules.SCORE_TO_WIN])
	system_chat("A guerra começou! Todos os guerreiros foram convocados ao campo.")
	var world := _world_node()
	if world != null and world.has_method("on_match_phase_changed"):
		world.on_match_phase_changed("em_jogo")
	for pawn in _live_pawns():
		if not pawn.is_mob and not pawn._is_bystander():
			pawn._server_round_reset(sim_clock)
	_match_dirty = true
	_castle_sync_dirty = true


func _step_castle_systems(capped: float) -> void:
	_step_duels(capped)
	_step_trade_invites()
	_step_auction_expiries(capped)
	_castle_sync_accum += capped
	if _castle_sync_dirty or _castle_sync_accum >= 1.0:
		_castle_sync_accum = 0.0
		_castle_sync_dirty = false
		_push_castle_state()


func _push_castle_state(target_peer: int = 0) -> void:
	if not (is_server and multiplayer.is_server()) or tower:
		return
	var ready_count := 0
	for pid in _war_ready_peers:
		if players.has(pid):
			ready_count += 1
	var war_counting := (not castle_lock and _both_poles_present()) or ready_count > 0
	var peers := [target_peer] if target_peer > 0 else live_peers()
	for pid in peers:
		if is_peer_live(int(pid)):
			sync_castle_state.rpc_id(int(pid), peacetime_left, ready_count, _war_ready_peers.has(int(pid)), castle_lock, is_peacetime_castle(), war_counting)
			if mmorpg:
				sync_war_schedule.rpc_id(int(pid), WarScheduleRules.seconds_until_open(unix_now()), _mmo_war_open_now(), castle_box)
				sync_castle_war_state.rpc_id(int(pid), _srv_build_castle_war_payload_for_peer(int(pid)))


@rpc("authority", "call_remote", "reliable")
func sync_castle_state(p_peacetime_left: float, p_ready_count: int, p_my_ready: bool, p_lock: bool, p_active: bool = false, p_war_counting: bool = false) -> void:
	c_peacetime_left = p_peacetime_left
	c_war_ready_count = p_ready_count
	c_my_war_ready = p_my_ready
	castle_lock = p_lock
	c_castle_active = p_active
	c_castle_known = true
	c_war_counting = p_war_counting
	castle_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_war_schedule(p_next_in: int, p_open: bool, p_box: int) -> void:
	c_war_next_in = p_next_in
	c_war_open = p_open
	c_castle_box = p_box
	castle_state_changed.emit()


func send_war_ready(ready: bool) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_set_war_ready.rpc_id(1, ready)


@rpc("any_peer", "call_remote", "reliable")
func server_set_war_ready(ready: bool) -> void:
	if not (is_server and multiplayer.is_server() and is_peacetime_castle()):
		return
	if mmorpg:
		return  # The unified server opens the war on its Sunday schedule, no votes.
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if ready:
		_war_ready_peers[sender] = true
	else:
		_war_ready_peers.erase(sender)
	_castle_sync_dirty = true
	_push_castle_state()


func _on_peer_left_castle_systems(peer_id: int) -> void:
	# Forfeit active duel if disconnecting.
	if _peer_duel.has(peer_id):
		var did := int(_peer_duel[peer_id])
		if _active_duels.has(did):
			var d: Dictionary = _active_duels[did]
			var winner_id := int(d["b"]) if int(d["a"]) == peer_id else int(d["a"])
			_finish_duel(did, winner_id, "disconnect")
	_duel_invites.erase(peer_id)
	for tid in _duel_invites.keys():
		if int((_duel_invites[tid] as Dictionary).get("from", 0)) == peer_id:
			_duel_invites.erase(tid)
	# Cancel active trade cleanly.
	if _peer_trade.has(peer_id):
		var tid_active := int(_peer_trade[peer_id])
		_cancel_trade(tid_active, "Parceiro desconectou. Troca cancelada.")
	_trade_invites.erase(peer_id)
	for tid in _trade_invites.keys():
		if int((_trade_invites[tid] as Dictionary).get("from", 0)) == peer_id:
			_trade_invites.erase(tid)


## --- 1v1 PvP Duels (Phase 2) ------------------------------------------------

func send_duel_request(target_id: int, wager: int) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_request_duel.rpc_id(1, target_id, maxi(0, wager))


@rpc("any_peer", "call_remote", "reliable")
func server_request_duel(target_id: int, raw_wager: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not players.has(target_id):
		return
	if FriendRules.either_blocked(_friend_books, _guild_member_key(sender), _guild_member_key(target_id)):
		_send_duel_feedback(sender, Locale.line(lang, "friend_blocked"))
		return
	var wager := DuelRules.clamp_wager(raw_wager, GOLD_CAP)
	var sw := _server_wallet(sender)
	var check := DuelRules.validate_invite(
		sender, target_id, wager, int(sw.get("gold", 0)),
		is_peacetime_castle(),
		_peer_duel.has(sender) or _peer_trade.has(sender),
		_peer_duel.has(target_id) or _peer_trade.has(target_id)
	)
	if not bool(check["ok"]):
		_send_duel_feedback(sender, "Não foi possível desafiar (%s)." % str(check["reason"]))
		return
	_duel_invites[target_id] = {"from": sender, "wager": wager, "expires_at": sim_clock + DuelRules.INVITE_TTL_SECONDS}
	var s_info: Dictionary = players[sender]
	if is_peer_live(target_id):
		sync_duel_invite.rpc_id(target_id, sender, str(s_info.get("name", "?")), str(s_info.get("class", "paladin")), wager)
	_send_duel_feedback(sender, "Desafio 1x1 enviado para %s!" % str((players[target_id] as Dictionary).get("name", "?")))


@rpc("authority", "call_remote", "reliable")
func sync_duel_invite(challenger_id: int, challenger_name: String, challenger_class: String, wager: int) -> void:
	duel_invite_received.emit(challenger_id, challenger_name, challenger_class, wager)


func send_duel_response(challenger_id: int, accept: bool) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_respond_duel.rpc_id(1, challenger_id, accept)


@rpc("any_peer", "call_remote", "reliable")
func server_respond_duel(challenger_id: int, accept: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var target := multiplayer.get_remote_sender_id()
	if not _duel_invites.has(target):
		return
	var inv: Dictionary = _duel_invites[target]
	if int(inv.get("from", 0)) != challenger_id:
		return
	_duel_invites.erase(target)
	if not accept:
		_send_duel_feedback(challenger_id, "Desafio 1x1 recusado.")
		return
	if not players.has(challenger_id) or not players.has(target):
		return
	var wager := int(inv.get("wager", 0))
	var wa := _server_wallet(challenger_id)
	var wb := _server_wallet(target)
	var check := DuelRules.validate_accept(
		wager, int(wa.get("gold", 0)), int(wb.get("gold", 0)),
		is_peacetime_castle(),
		_peer_duel.has(challenger_id) or _peer_trade.has(challenger_id),
		_peer_duel.has(target) or _peer_trade.has(target)
	)
	if not bool(check["ok"]):
		_send_duel_feedback(target, "Duelo cancelado (%s)." % str(check["reason"]))
		_send_duel_feedback(challenger_id, "Duelo cancelado (%s)." % str(check["reason"]))
		return

	# Escrow wager from both wallets.
	if wager > 0:
		wa["gold"] = int(wa["gold"]) - wager
		wb["gold"] = int(wb["gold"]) - wager
		_push_wallet(challenger_id)
		_push_wallet(target)

	var did := _next_duel_id
	_next_duel_id += 1
	var duel := {
		"id": did,
		"a": challenger_id,
		"b": target,
		"wager": wager,
		"state": "countdown",
		"starts_at": sim_clock + DuelRules.COUNTDOWN_SECONDS,
		"ends_at": sim_clock + DuelRules.COUNTDOWN_SECONDS + DuelRules.MAX_DUEL_SECONDS,
		"ring_out_a": 0.0,
		"ring_out_b": 0.0,
	}
	_active_duels[did] = duel
	_peer_duel[challenger_id] = did
	_peer_duel[target] = did

	# Position both duelists inside the East Courtyard Duel Ring with fresh vitals.
	var spawns := DuelRules.ring_spawn_positions()
	var pa := _pawn_node(challenger_id)
	var pb := _pawn_node(target)
	if pa != null:
		pa._server_duel_prepare(spawns["a_pos"], float(spawns["a_yaw"]), sim_clock)
	if pb != null:
		pb._server_duel_prepare(spawns["b_pos"], float(spawns["b_yaw"]), sim_clock)
	_push_duel_state_pair(duel)
	var na := str((players[challenger_id] as Dictionary).get("name", "?"))
	var nb := str((players[target] as Dictionary).get("name", "?"))
	system_chat("Duelo 1x1 iniciado no Ringue Leste: %s vs %s%s" % [na, nb, " (%d Ouro)" % wager if wager > 0 else ""])


func send_duel_forfeit() -> void:
	if is_client_connected():
		server_forfeit_duel.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_forfeit_duel() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peer_duel.has(sender):
		return
	var did := int(_peer_duel[sender])
	if not _active_duels.has(did):
		return
	var d: Dictionary = _active_duels[did]
	var winner_id := int(d["b"]) if int(d["a"]) == sender else int(d["a"])
	_finish_duel(did, winner_id, "forfeit")


func finish_duel_by_ko(loser_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	if not _peer_duel.has(loser_id):
		return
	var did := int(_peer_duel[loser_id])
	if not _active_duels.has(did):
		return
	var d: Dictionary = _active_duels[did]
	if str(d.get("state", "")) != "active":
		return
	var winner_id := int(d["b"]) if int(d["a"]) == loser_id else int(d["a"])
	_finish_duel(did, winner_id, "ko")


func _step_duels(capped: float) -> void:
	for tid in _duel_invites.keys():
		if float((_duel_invites[tid] as Dictionary).get("expires_at", 0.0)) <= sim_clock:
			_duel_invites.erase(tid)
	for did in _active_duels.keys():
		if not _active_duels.has(did):
			continue
		var d: Dictionary = _active_duels[did]
		var st := str(d["state"])
		if st == "countdown":
			if sim_clock >= float(d["starts_at"]):
				d["state"] = "active"
				_push_duel_state_pair(d)
			continue
		if st != "active":
			continue
		if sim_clock >= float(d["ends_at"]):
			_finish_duel(did, 0, "timeout")
			continue
		var pa := _pawn_node(int(d["a"]))
		var pb := _pawn_node(int(d["b"]))
		if pa != null:
			var ra := DuelRules.step_ring_out(float(d["ring_out_a"]), DuelRules.in_ring(pa.position), capped)
			d["ring_out_a"] = float(ra["timer"])
			if bool(ra["forfeited"]):
				_finish_duel(did, int(d["b"]), "ring_out")
				continue
		if pb != null:
			var rb := DuelRules.step_ring_out(float(d["ring_out_b"]), DuelRules.in_ring(pb.position), capped)
			d["ring_out_b"] = float(rb["timer"])
			if bool(rb["forfeited"]):
				_finish_duel(did, int(d["a"]), "ring_out")
				continue


func _finish_duel(duel_id: int, winner_id: int, reason: String) -> void:
	if not _active_duels.has(duel_id):
		return
	var d: Dictionary = _active_duels[duel_id]
	_active_duels.erase(duel_id)
	var id_a := int(d["a"])
	var id_b := int(d["b"])
	var wager := int(d["wager"])
	_peer_duel.erase(id_a)
	_peer_duel.erase(id_b)

	var outcome := "refund"
	if winner_id == id_a:
		outcome = "win_a"
	elif winner_id == id_b:
		outcome = "win_b"
	var payouts := DuelRules.settle_escrow(wager, outcome)
	if int(payouts["a_payout"]) > 0 and players.has(id_a):
		var wa := _server_wallet(id_a)
		wa["gold"] = mini(GOLD_CAP, int(wa["gold"]) + int(payouts["a_payout"]))
		_push_wallet(id_a)
	if int(payouts["b_payout"]) > 0 and players.has(id_b):
		var wb := _server_wallet(id_b)
		wb["gold"] = mini(GOLD_CAP, int(wb["gold"]) + int(payouts["b_payout"]))
		_push_wallet(id_b)

	# Non-lethal restore for both duelists.
	var pa := _pawn_node(id_a)
	var pb := _pawn_node(id_b)
	if pa != null:
		pa._server_duel_restore(sim_clock)
	if pb != null:
		pb._server_duel_restore(sim_clock)

	if is_peer_live(id_a):
		sync_my_duel.rpc_id(id_a, {})
	if is_peer_live(id_b):
		sync_my_duel.rpc_id(id_b, {})

	var na := str((players.get(id_a, {}) as Dictionary).get("name", "Player%d" % id_a))
	var nb := str((players.get(id_b, {}) as Dictionary).get("name", "Player%d" % id_b))
	if winner_id == id_a or winner_id == id_b:
		var w_name := na if winner_id == id_a else nb
		var l_name := nb if winner_id == id_a else na
		DuelRules.record_result(_duel_board, w_name, l_name, wager)
		_push_duel_board()
		var wager_msg := " (+%d Ouro)" % wager if wager > 0 else ""
		system_chat("Duelo 1x1: %s venceu %s%s!" % [w_name, l_name, wager_msg])
		_send_duel_feedback(winner_id, "Vitória no Duelo 1x1!%s" % wager_msg)
		var loser_id := id_b if winner_id == id_a else id_a
		_send_duel_feedback(loser_id, "Derrota no Duelo 1x1 contra %s." % w_name)
		_record_duel_outcome(winner_id, loser_id)
	else:
		system_chat("Duelo 1x1 entre %s e %s encerrado (%s) — apostas devolvidas." % [na, nb, reason])


func _refund_all_duels(chat_msg: String) -> void:
	_duel_invites.clear()
	var ids := _active_duels.keys()
	for did in ids:
		_finish_duel(int(did), 0, "war_start")
	if not ids.is_empty():
		system_chat(chat_msg)


func _push_duel_state_pair(d: Dictionary) -> void:
	var id_a := int(d["a"])
	var id_b := int(d["b"])
	var na := str((players.get(id_a, {}) as Dictionary).get("name", "?"))
	var nb := str((players.get(id_b, {}) as Dictionary).get("name", "?"))
	if is_peer_live(id_a):
		sync_my_duel.rpc_id(id_a, {
			"duel_id": int(d["id"]), "opponent_id": id_b, "opponent_name": nb,
			"wager": int(d["wager"]), "state": str(d["state"]), "starts_at": float(d["starts_at"]),
		})
	if is_peer_live(id_b):
		sync_my_duel.rpc_id(id_b, {
			"duel_id": int(d["id"]), "opponent_id": id_a, "opponent_name": na,
			"wager": int(d["wager"]), "state": str(d["state"]), "starts_at": float(d["starts_at"]),
		})


func _push_duel_board(target_peer: int = 0) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var rows := DuelRules.sorted_board(_duel_board)
	var peers := [target_peer] if target_peer > 0 else live_peers()
	for pid in peers:
		if is_peer_live(int(pid)):
			sync_duel_board.rpc_id(int(pid), rows)


func _send_duel_feedback(peer_id: int, msg: String) -> void:
	if is_peer_live(peer_id):
		sync_duel_feedback.rpc_id(peer_id, msg)


@rpc("authority", "call_remote", "reliable")
func sync_my_duel(state_dict: Dictionary) -> void:
	c_my_duel = state_dict.duplicate(true)
	duel_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_duel_board(rows: Array) -> void:
	c_duel_leaderboard = rows.duplicate(true)
	duel_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_duel_feedback(msg: String) -> void:
	duel_feedback.emit(msg)


## --- 2-Step Player Trade (Phase 3) ------------------------------------------

## Trade is open in the Castle, the Infinity Tower, and live hunt zones.
## The War of Nations still blocks it. PvP cross-nation trade is a pair check.
func local_can_trade() -> bool:
	var me := _pawn_by_id(local_peer_id())
	if me != null and not me.alive:
		return false
	if tower:
		return me != null
	if is_peacetime_castle() and not c_server_mmorpg and not mmorpg:
		return true
	if not (mmorpg or c_server_mmorpg):
		return false
	if my_zone_id == ZoneRules.ZONE_WAR:
		return false
	return me != null


func local_can_trade_with(target_id: int) -> bool:
	if not local_can_trade() or target_id <= 0 or target_id == local_peer_id():
		return false
	var target := _pawn_by_id(target_id)
	if target == null or target.is_mob or not target.alive:
		return false
	if not _pvp_trade_pair_ok_local(target_id):
		return false
	if tower:
		return true
	if mmorpg or c_server_mmorpg:
		return player_zone(local_peer_id()) == my_zone_id
	return is_peacetime_castle()


func _pvp_trade_area_local() -> bool:
	if tower and tower_pvp:
		return true
	if (mmorpg or c_server_mmorpg) and (my_zone_id == ZoneRules.ZONE_HUNT_ABYSS or (DungeonRules.is_dungeon_zone(my_zone_id) and my_dungeon_pvp)):
		return true
	return false


func _pawn_in_trade_safe_local(pawn: Node) -> bool:
	if pawn == null:
		return false
	if tower:
		return TowerData.is_in_safe_zone(pawn.position)
	if mmorpg or c_server_mmorpg:
		return ZoneRules.in_safe_zone(my_zone_id, pawn.position)
	return true


func _pvp_trade_pair_ok_local(target_id: int) -> bool:
	if not _pvp_trade_area_local():
		return true
	var target := _pawn_by_id(target_id)
	var me := _pawn_by_id(local_peer_id())
	var their_nation := ""
	if players.has(target_id):
		their_nation = str((players[target_id] as Dictionary).get("faction", ""))
	elif target != null:
		their_nation = str(target.get("faction"))
	var same := not their_nation.is_empty() and their_nation == my_faction
	return TradeRules.pvp_cross_nation_allowed(same, _pawn_in_trade_safe_local(me), _pawn_in_trade_safe_local(target))


func _srv_trade_session_ok() -> bool:
	if not (is_server and multiplayer.is_server()):
		return false
	if tower or mmorpg:
		return true
	return is_peacetime_castle()


func _srv_peer_can_trade(peer_id: int) -> bool:
	var pawn := _pawn_by_id(peer_id)
	if pawn == null or not pawn.alive:
		return false
	if tower:
		return true
	if mmorpg:
		return player_zone(peer_id) != ZoneRules.ZONE_WAR
	return is_peacetime_castle()


func _srv_peer_in_trade_safe(peer_id: int) -> bool:
	var pawn := _pawn_by_id(peer_id)
	if pawn == null:
		return false
	if tower:
		return TowerData.is_in_safe_zone(pawn.position)
	if mmorpg:
		return ZoneRules.in_safe_zone(player_zone(peer_id), pawn.position)
	return true


func _srv_pair_can_trade(a: int, b: int) -> Dictionary:
	if not (_srv_peer_can_trade(a) and _srv_peer_can_trade(b)):
		return {"ok": false, "reason": "closed"}
	if tower and player_tower_floor(a) != player_tower_floor(b):
		return {"ok": false, "reason": "zone"}
	var za := player_zone(a)
	var zb := player_zone(b)
	if mmorpg and za != zb:
		return {"ok": false, "reason": "zone"}
	if mmorpg and DungeonRules.is_dungeon_zone(za):
		if player_dungeon_floor(a) != player_dungeon_floor(b) or player_dungeon_pvp(a) != player_dungeon_pvp(b):
			return {"ok": false, "reason": "zone"}
	var pvp_area := (tower and tower_pvp) or (mmorpg and (za == ZoneRules.ZONE_HUNT_ABYSS or (DungeonRules.is_dungeon_zone(za) and player_dungeon_pvp(a))))
	if pvp_area:
		var fa := str((players.get(a, {}) as Dictionary).get("faction", ""))
		var fb := str((players.get(b, {}) as Dictionary).get("faction", ""))
		var same_nation := not fa.is_empty() and fa == fb
		if not TradeRules.pvp_cross_nation_allowed(same_nation, _srv_peer_in_trade_safe(a), _srv_peer_in_trade_safe(b)):
			return {"ok": false, "reason": "nation"}
	return {"ok": true, "reason": ""}


func send_trade_request(target_id: int) -> void:
	if is_client_connected() and local_can_trade_with(target_id):
		server_request_trade.rpc_id(1, target_id)


@rpc("any_peer", "call_remote", "reliable")
func server_request_trade(target_id: int) -> void:
	if not _srv_trade_session_ok():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == target_id or not players.has(sender) or not players.has(target_id):
		return
	var pair := _srv_pair_can_trade(sender, target_id)
	if not bool(pair["ok"]):
		var why := str(pair.get("reason", "closed"))
		if why == "nation":
			_send_trade_feedback(sender, Locale.line(lang, "trade_pvp_nation"))
		elif why == "zone":
			_send_trade_feedback(sender, "O jogador está em outra zona.")
		else:
			_send_trade_feedback(sender, Locale.line(lang, "trade_closed"))
		return
	if FriendRules.either_blocked(_friend_books, _guild_member_key(sender), _guild_member_key(target_id)):
		_send_trade_feedback(sender, Locale.line(lang, "friend_blocked"))
		return
	if _peer_trade.has(sender) or _peer_duel.has(sender) or _peer_trade.has(target_id) or _peer_duel.has(target_id):
		_send_trade_feedback(sender, "Jogador ocupado em duelo ou outra troca.")
		return
	_trade_invites[target_id] = {"from": sender, "expires_at": sim_clock + TradeRules.INVITE_TTL_SECONDS}
	var s_name := str((players[sender] as Dictionary).get("name", "?"))
	if is_peer_live(target_id):
		sync_trade_invite.rpc_id(target_id, sender, s_name)
	_send_trade_feedback(sender, "Convite de troca enviado para %s." % str((players[target_id] as Dictionary).get("name", "?")))


@rpc("authority", "call_remote", "reliable")
func sync_trade_invite(from_id: int, from_name: String) -> void:
	trade_invite_received.emit(from_id, from_name)


func send_trade_response(from_id: int, accept: bool) -> void:
	if is_client_connected() and local_can_trade():
		server_respond_trade.rpc_id(1, from_id, accept)


@rpc("any_peer", "call_remote", "reliable")
func server_respond_trade(from_id: int, accept: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var target := multiplayer.get_remote_sender_id()
	if not _trade_invites.has(target):
		return
	var inv: Dictionary = _trade_invites[target]
	if int(inv.get("from", 0)) != from_id:
		return
	_trade_invites.erase(target)
	if not accept:
		_send_trade_feedback(from_id, "Pedido de troca recusado.")
		return
	if not _srv_trade_session_ok() or not players.has(from_id) or not players.has(target):
		return
	var pair := _srv_pair_can_trade(from_id, target)
	if not bool(pair["ok"]):
		_send_trade_feedback(from_id, Locale.line(lang, "trade_pair_cancel"))
		return
	if _peer_trade.has(from_id) or _peer_trade.has(target) or _peer_duel.has(from_id) or _peer_duel.has(target):
		return
	var tid := _next_trade_id
	_next_trade_id += 1
	var tr := {
		"id": tid, "a": from_id, "b": target,
		"offer_a": TradeRules.empty_offer(), "offer_b": TradeRules.empty_offer(),
		"locked_a": false, "locked_b": false,
		"confirmed_a": false, "confirmed_b": false,
	}
	_active_trades[tid] = tr
	_peer_trade[from_id] = tid
	_peer_trade[target] = tid
	_push_trade_state(tr)


func send_trade_offer(offer: Dictionary) -> void:
	if is_client_connected() and local_can_trade():
		server_trade_set_offer.rpc_id(1, offer)


@rpc("any_peer", "call_remote", "reliable")
func server_trade_set_offer(raw_offer: Dictionary) -> void:
	if not _srv_trade_session_ok():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peer_trade.has(sender):
		return
	var tr: Dictionary = _active_trades.get(int(_peer_trade[sender]), {})
	if tr.is_empty():
		return
	var clean := TradeRules.sanitize_offer(raw_offer, _server_wallet(sender))
	if int(tr["a"]) == sender:
		tr["offer_a"] = clean
	else:
		tr["offer_b"] = clean
	# Anti-scam: any edit clears lock and confirm on BOTH sides.
	tr["locked_a"] = false
	tr["locked_b"] = false
	tr["confirmed_a"] = false
	tr["confirmed_b"] = false
	_push_trade_state(tr)


func send_trade_lock(locked: bool) -> void:
	if is_client_connected() and local_can_trade():
		server_trade_lock.rpc_id(1, locked)


@rpc("any_peer", "call_remote", "reliable")
func server_trade_lock(locked: bool) -> void:
	if not _srv_trade_session_ok():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peer_trade.has(sender):
		return
	var tr: Dictionary = _active_trades.get(int(_peer_trade[sender]), {})
	if tr.is_empty():
		return
	if int(tr["a"]) == sender:
		tr["locked_a"] = locked
	else:
		tr["locked_b"] = locked
	if not locked:
		tr["confirmed_a"] = false
		tr["confirmed_b"] = false
	_push_trade_state(tr)


func send_trade_confirm() -> void:
	if is_client_connected() and local_can_trade():
		server_trade_confirm.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_trade_confirm() -> void:
	if not _srv_trade_session_ok():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peer_trade.has(sender):
		return
	var tid := int(_peer_trade[sender])
	var tr: Dictionary = _active_trades.get(tid, {})
	if tr.is_empty() or not (bool(tr["locked_a"]) and bool(tr["locked_b"])):
		return
	if int(tr["a"]) == sender:
		tr["confirmed_a"] = true
	else:
		tr["confirmed_b"] = true
	if not (bool(tr["confirmed_a"]) and bool(tr["confirmed_b"])):
		_push_trade_state(tr)
		return
	var id_a := int(tr["a"])
	var id_b := int(tr["b"])
	if not bool(_srv_pair_can_trade(id_a, id_b)["ok"]):
		_cancel_trade(tid, Locale.line(lang, "trade_pair_cancel"))
		return
	var res := TradeRules.execute_swap(_server_wallet(id_a), tr["offer_a"], _server_wallet(id_b), tr["offer_b"])
	_active_trades.erase(tid)
	_peer_trade.erase(id_a)
	_peer_trade.erase(id_b)
	if is_peer_live(id_a):
		sync_my_trade.rpc_id(id_a, {})
	if is_peer_live(id_b):
		sync_my_trade.rpc_id(id_b, {})
	if bool(res["ok"]):
		_push_wallet(id_a)
		_push_wallet(id_b)
		_send_trade_feedback(id_a, "Troca concluída com sucesso!")
		_send_trade_feedback(id_b, "Troca concluída com sucesso!")
	else:
		var reason := str(res.get("reason", "failed"))
		_send_trade_feedback(id_a, "Troca cancelada (%s)." % reason)
		_send_trade_feedback(id_b, "Troca cancelada (%s)." % reason)


func send_trade_cancel() -> void:
	if is_client_connected():
		server_trade_cancel.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_trade_cancel() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if _peer_trade.has(sender):
		_cancel_trade(int(_peer_trade[sender]), "Troca cancelada.")


func _step_trade_invites() -> void:
	for tid in _trade_invites.keys():
		if float((_trade_invites[tid] as Dictionary).get("expires_at", 0.0)) <= sim_clock:
			_trade_invites.erase(tid)
	if not mmorpg and not tower:
		return
	# A trade ends when a side dies, enters the War, or a PvP pair leaves the Safe Zone.
	for tid in _active_trades.keys():
		var tr: Dictionary = _active_trades[tid]
		if not bool(_srv_pair_can_trade(int(tr["a"]), int(tr["b"]))["ok"]):
			_cancel_trade(int(tid), Locale.line(lang, "trade_pair_cancel"))


func _cancel_trade(trade_id: int, msg: String) -> void:
	if not _active_trades.has(trade_id):
		return
	var tr: Dictionary = _active_trades[trade_id]
	_active_trades.erase(trade_id)
	var id_a := int(tr["a"])
	var id_b := int(tr["b"])
	_peer_trade.erase(id_a)
	_peer_trade.erase(id_b)
	if is_peer_live(id_a):
		sync_my_trade.rpc_id(id_a, {})
		sync_trade_feedback.rpc_id(id_a, msg)
	if is_peer_live(id_b):
		sync_my_trade.rpc_id(id_b, {})
		sync_trade_feedback.rpc_id(id_b, msg)


func _cancel_all_trades(msg: String) -> void:
	_trade_invites.clear()
	for tid in _active_trades.keys():
		_cancel_trade(int(tid), msg)


func _push_trade_state(tr: Dictionary) -> void:
	var id_a := int(tr["a"])
	var id_b := int(tr["b"])
	var desc_a := TradeRules.describe_offer(tr["offer_a"], _server_wallet(id_a))
	var desc_b := TradeRules.describe_offer(tr["offer_b"], _server_wallet(id_b))
	var na := str((players.get(id_a, {}) as Dictionary).get("name", "?"))
	var nb := str((players.get(id_b, {}) as Dictionary).get("name", "?"))
	if is_peer_live(id_a):
		sync_my_trade.rpc_id(id_a, {
			"trade_id": int(tr["id"]), "partner_id": id_b, "partner_name": nb,
			"my_offer": desc_a, "other_offer": desc_b,
			"my_locked": bool(tr["locked_a"]), "other_locked": bool(tr["locked_b"]),
			"my_confirmed": bool(tr["confirmed_a"]), "other_confirmed": bool(tr["confirmed_b"]),
		})
	if is_peer_live(id_b):
		sync_my_trade.rpc_id(id_b, {
			"trade_id": int(tr["id"]), "partner_id": id_a, "partner_name": na,
			"my_offer": desc_b, "other_offer": desc_a,
			"my_locked": bool(tr["locked_b"]), "other_locked": bool(tr["locked_a"]),
			"my_confirmed": bool(tr["confirmed_b"]), "other_confirmed": bool(tr["confirmed_a"]),
		})


func _send_trade_feedback(peer_id: int, msg: String) -> void:
	if is_peer_live(peer_id):
		sync_trade_feedback.rpc_id(peer_id, msg)


@rpc("authority", "call_remote", "reliable")
func sync_my_trade(state_dict: Dictionary) -> void:
	c_my_trade = state_dict.duplicate(true)
	trade_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_trade_feedback(msg: String) -> void:
	trade_feedback.emit(msg)


## --- Timed Auction House (Phase 3 · Leiloeiro) ------------------------------

func request_auction_refresh() -> void:
	if is_client_connected():
		server_auction_refresh.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_refresh() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if players.has(sender):
		_push_auction_snapshot(sender)


func send_auction_list(item_spec: Dictionary, start_bid: int, buyout: int, duration_sec: int) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_auction_list.rpc_id(1, item_spec, start_bid, buyout, duration_sec)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_list(item_spec: Dictionary, start_bid: int, buyout: int, duration_sec: int) -> void:
	if not (is_server and multiplayer.is_server() and is_peacetime_castle()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var info: Dictionary = players[sender]
	var res := AuctionRules.create_listing(
		_auction_state, _account_key(sender),
		str(info.get("name", "?")), str(info.get("class", "paladin")),
		_server_wallet(sender), item_spec, start_bid, buyout, duration_sec, sim_clock
	)
	if bool(res["ok"]):
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_srv_persist_peer_character(sender, true)
		_push_wallet(sender)
		_broadcast_auction_snapshots()
		_send_auction_feedback(sender, "Item anunciado! Taxa de 5%% paga: %d Ouro." % int(res["fee"]))
	else:
		_send_auction_feedback(sender, "Falha ao anunciar (%s)." % str(res.get("reason", "")))


func send_auction_bid(listing_id: int, amount: int) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_auction_bid.rpc_id(1, listing_id, amount)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_bid(listing_id: int, amount: int) -> void:
	if not (is_server and multiplayer.is_server() and is_peacetime_castle()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var info: Dictionary = players[sender]
	var res := AuctionRules.place_bid(
		_auction_state, listing_id, _account_key(sender), str(info.get("name", "?")),
		_server_wallet(sender), amount, sim_clock
	)
	if bool(res["ok"]):
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_srv_persist_peer_character(sender, true)
		_push_wallet(sender)
		_broadcast_auction_snapshots()
		_send_auction_feedback(sender, "Lance registrado com sucesso!")
		var outbid_key := str(res.get("outbid_key", ""))
		if not outbid_key.is_empty():
			var op := _peer_for_account_key(outbid_key)
			if op > 0:
				_send_auction_feedback(op, "Seu lance no leilão #%d foi superado — reembolso no Correio." % listing_id)
	else:
		_send_auction_feedback(sender, "Lance recusado (%s)." % str(res.get("reason", "")))


func send_auction_buyout(listing_id: int) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_auction_buyout.rpc_id(1, listing_id)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_buyout(listing_id: int) -> void:
	if not (is_server and multiplayer.is_server() and is_peacetime_castle()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var info: Dictionary = players[sender]
	var res := AuctionRules.buyout_listing(
		_auction_state, listing_id, _account_key(sender), str(info.get("name", "?")),
		_server_wallet(sender), sim_clock
	)
	if bool(res["ok"]):
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_srv_persist_peer_character(sender, true)
		_push_wallet(sender)
		_broadcast_auction_snapshots()
		_send_auction_feedback(sender, "Compra imediata concluída! Retire o item no Correio.")
		var seller_peer := _peer_for_account_key(str(res.get("seller_key", "")))
		if seller_peer > 0:
			_send_auction_feedback(seller_peer, "Seu leilão #%d foi vendido por %d Ouro! Retire no Correio." % [listing_id, int(res["price"])])
	else:
		_send_auction_feedback(sender, "Compra recusada (%s)." % str(res.get("reason", "")))


func send_auction_cancel(listing_id: int) -> void:
	if is_client_connected() and is_peacetime_castle():
		server_auction_cancel.rpc_id(1, listing_id)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_cancel(listing_id: int) -> void:
	if not (is_server and multiplayer.is_server() and is_peacetime_castle()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var res := AuctionRules.cancel_listing(_auction_state, listing_id, _account_key(sender))
	if bool(res["ok"]):
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_broadcast_auction_snapshots()
		_send_auction_feedback(sender, "Leilão cancelado — item devolvido ao Correio.")
	else:
		_send_auction_feedback(sender, "Não foi possível cancelar (%s)." % str(res.get("reason", "")))


func send_auction_claim() -> void:
	if is_client_connected():
		server_auction_claim.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_auction_claim() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var res := AuctionRules.claim_mailbox(_auction_state, _account_key(sender), _server_wallet(sender))
	if bool(res["ok"]):
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_srv_persist_peer_character(sender, true)
		_push_wallet(sender)
		_push_auction_snapshot(sender)
		_send_auction_feedback(sender, "Retirado do Correio (%d itens/pagamentos)!" % int(res["claimed"]))
	else:
		_send_auction_feedback(sender, "Nada disponível para retirar (ou bolsa cheia).")


func _step_auction_expiries(capped: float) -> void:
	_auction_tick_accum += capped
	if _auction_tick_accum < 1.0:
		return
	_auction_tick_accum = 0.0
	var touched := AuctionRules.settle_expired(_auction_state, sim_clock)
	if not touched.is_empty():
		if _store != null:
			_store.mark_auction_dirty(_auction_state, true)
		_broadcast_auction_snapshots()
		for k in touched:
			var p := _peer_for_account_key(k)
			if p > 0:
				_send_auction_feedback(p, "Um leilão expirou — verifique seu Correio no Leiloeiro.")


func _push_auction_snapshot(peer_id: int) -> void:
	if not is_peer_live(peer_id):
		return
	var snap := AuctionRules.snapshot_for(_auction_state, _account_key(peer_id), sim_clock)
	sync_auction_state.rpc_id(peer_id, snap["listings"], snap["mail"])


func _broadcast_auction_snapshots() -> void:
	for pid in live_peers():
		_push_auction_snapshot(int(pid))


func _send_auction_feedback(peer_id: int, msg: String) -> void:
	if is_peer_live(peer_id):
		sync_auction_feedback.rpc_id(peer_id, msg)


@rpc("authority", "call_remote", "reliable")
func sync_auction_state(listings: Array, mail: Array) -> void:
	c_auction_listings = listings.duplicate(true)
	c_auction_mail = mail.duplicate(true)
	auction_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_auction_feedback(msg: String) -> void:
	auction_feedback.emit(msg)


## ============================================================================
## Safe Leave-to-Menu & Activity Detection (ESC Menu)
## ============================================================================

func is_in_active_activity() -> bool:
	if not c_my_duel.is_empty():
		return true
	if tower:
		return true
	if not preview and not is_peacetime_castle() and c_phase == "combate":
		return true
	return false


func leave_to_menu() -> void:
	if preview:
		_save_active_to_local_roster()
	ui_modal_open = false
	hide_loading()
	_roster_mode = false
	_roster_pending_op = {}
	close_peer()
	players.clear()
	npcs.clear()
	tower = false
	tower_pvp = false
	preview = false
	castle_preview = false
	tower_hold = false
	tower_perfect_party = false
	c_castle_known = false
	c_castle_active = false
	c_my_duel = {}
	c_my_trade = {}
	_tower_closing = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().call_deferred("change_scene_to_file", MAIN_MENU_SCENE)


## ============================================================================
## 6-Character Account Roster (Server ConfigFile + Local Offline Fallback)
## ============================================================================

func _client_account_key() -> String:
	return CharacterRosterRules.account_key(auth_wallet, auth_display_name if not auth_display_name.is_empty() else my_name)


func _local_roster_section() -> String:
	return _client_account_key()


func load_local_roster() -> void:
	var cfg := ConfigFile.new()
	var loaded: Array = []
	if cfg.load(LOCAL_ROSTER_PATH) == OK:
		var sec := _local_roster_section()
		if cfg.has_section_key(sec, "slots"):
			loaded = CharacterRosterRules.sanitize_roster(cfg.get_value(sec, "slots", []))
	account_roster = loaded
	if not account_roster.is_empty():
		var idx := CharacterRosterRules.find_index(account_roster, my_char_id)
		apply_character_slot(account_roster[idx if idx >= 0 else 0])
	roster_changed.emit()


func save_local_roster() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.load(LOCAL_ROSTER_PATH)
	cfg.set_value(_local_roster_section(), "slots", CharacterRosterRules.sanitize_roster(account_roster))
	cfg.save(LOCAL_ROSTER_PATH)


func _save_active_to_local_roster() -> void:
	if my_char_id.is_empty():
		return
	var idx := CharacterRosterRules.find_index(account_roster, my_char_id)
	if idx < 0:
		return
	var slot: Dictionary = (account_roster[idx] as Dictionary).duplicate(true)
	slot["name"] = my_name
	slot["faction"] = my_faction
	slot["class"] = my_class
	slot["appearance"] = CharacterAppearance.sanitize(my_appearance)
	slot["evolutions"] = my_evolutions
	slot["learned_skills"] = SkillProgressionRules.sanitize_learned_skills(my_learned_skills, tower_level if tower else my_level)
	var unified_lvl := tower_level if tower else my_level
	var unified_exp := tower_exp if tower else my_exp
	slot["tower_level"] = unified_lvl
	slot["tower_exp"] = unified_exp
	slot["level"] = unified_lvl
	slot["exp"] = unified_exp
	slot["equipment"] = ItemRules.sanitize_equipment(my_equipment)
	slot["inventory"] = ItemRules.sanitize_inventory(my_inventory)
	slot["materials"] = ItemRules.sanitize_materials(my_materials)
	slot["best_floor"] = maxi(my_best_floor, int(slot.get("best_floor", 0)))
	slot["gold"] = gold
	slot["potions"] = potions.duplicate(true)
	slot["potion_slots"] = potion_slots.duplicate()
	slot["eth_shards"] = eth_shards
	slot["eth_equipped"] = eth_equipped.duplicate(true)
	slot["eth_spares"] = eth_spares.duplicate(true)
	slot["safeguards"] = safeguards
	slot["daily_day"] = daily_day
	slot["xp_buff_until"] = xp_buff_until
	slot["quests"] = my_quests.duplicate(true)
	slot["npc_quests"] = QuestRules.sanitize_npc_state(my_npc_quests)
	slot["pinned_quests"] = my_pinned_quests.duplicate()
	slot["zone_id"] = ZoneRules.ZONE_CASTLE if DungeonRules.is_dungeon_zone(my_zone_id) else ZoneRules.normalize_zone(my_zone_id)
	slot["guild_id"] = my_guild_id
	slot["duel_wins"] = my_duel_wins
	slot["duel_losses"] = my_duel_losses
	account_roster[idx] = CharacterRosterRules.sanitize_slot(slot, my_char_id)
	save_local_roster()


func apply_character_slot(slot: Dictionary) -> void:
	var clean := CharacterRosterRules.sanitize_slot(slot)
	my_char_id = str(clean["id"])
	my_name = str(clean["name"])
	my_faction = str(clean["faction"])
	my_class = str(clean["class"])
	my_appearance = CharacterAppearance.sanitize(clean["appearance"])
	my_evolutions = str(clean["evolutions"])
	my_level = int(clean["level"])
	my_learned_skills = SkillProgressionRules.sanitize_learned_skills(clean.get("learned_skills", []), my_level)
	my_exp = int(clean["exp"])
	my_equipment = ItemRules.sanitize_equipment(clean["equipment"])
	my_inventory = ItemRules.sanitize_inventory(clean["inventory"])
	my_materials = ItemRules.sanitize_materials(clean["materials"])
	tower_level = int(clean["tower_level"])
	tower_exp = int(clean["tower_exp"])
	my_best_floor = int(clean["best_floor"])
	gold = int(clean["gold"])
	potions = (clean["potions"] as Dictionary).duplicate(true)
	potion_slots = (clean["potion_slots"] as Array).duplicate()
	eth_shards = int(clean["eth_shards"])
	eth_equipped = (clean["eth_equipped"] as Dictionary).duplicate(true)
	eth_spares = (clean["eth_spares"] as Array).duplicate(true)
	safeguards = int(clean["safeguards"])
	daily_day = int(clean["daily_day"])
	xp_buff_until = int(clean["xp_buff_until"])
	my_quests = QuestRules.sanitize_state(clean["quests"])
	my_npc_quests = QuestRules.sanitize_npc_state(clean["npc_quests"])
	_sync_npc_retroactive_local()
	my_pinned_quests = QuestRules.sanitize_pinned(clean["pinned_quests"])
	my_zone_id = ZoneRules.playable_zone(str(clean["zone_id"]))
	my_guild_id = str(clean["guild_id"])
	my_duel_wins = int(clean["duel_wins"])
	my_duel_losses = int(clean["duel_losses"])
	wallet_changed.emit()
	progression_changed.emit()
	quests_changed.emit()


## Server-side structured ConfigFile persistence via ServerStore (Gate-1 clean).
func _srv_ensure_store() -> ServerStore:
	if _store == null:
		_store = ServerStore.new(
			ServerStore.DEFAULT_ROSTER_PATH,
			ServerStore.DEFAULT_AUCTION_PATH,
			ServerStore.DEFAULT_NAMES_PATH,
			not autotest
		)
		_store.load_all()
	return _store


func _srv_load_account_roster(acc_key: String, refresh: bool = false) -> Array:
	return _srv_ensure_store().get_roster(acc_key, refresh)


func _srv_save_account_roster(acc_key: String, roster: Array, flush_now: bool = false) -> void:
	_srv_ensure_store().set_roster(acc_key, roster, flush_now and not autotest)


func _srv_create_character_slot(acc_key: String, p_name: String, p_faction: String, p_class: String, p_appearance: Dictionary) -> Dictionary:
	return _srv_ensure_store().create_character(
		acc_key, p_name, p_faction, p_class, p_appearance, int(Time.get_unix_time_from_system())
	)


func _srv_resolve_roster_account(p_auth_ticket: String, p_fallback_name: String) -> Dictionary:
	if require_auth:
		var auth_res := AuthTicket.verify(p_auth_ticket, _auth_secret)
		if not bool(auth_res.get("ok", false)):
			return {"ok": false, "error": str(auth_res.get("error", "auth_invalid")), "key": "", "wallet": ""}
		var wallet := str(auth_res.get("wallet", ""))
		return {"ok": true, "error": "", "key": CharacterRosterRules.account_key(wallet, str(auth_res.get("name", ""))), "wallet": wallet}
	return {"ok": true, "error": "", "key": CharacterRosterRules.account_key("", p_fallback_name), "wallet": ""}


func _srv_persist_peer_character(peer_id: int, flush_now: bool = false) -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var acc_key := str(_peer_account_keys.get(peer_id, ""))
	var cid := str(_peer_char_ids.get(peer_id, ""))
	if acc_key.is_empty() or cid.is_empty() or not players.has(peer_id):
		return
	var roster := _srv_load_account_roster(acc_key, true)
	var idx := CharacterRosterRules.find_index(roster, cid)
	if idx < 0:
		return
	var prev_slot: Dictionary = (roster[idx] as Dictionary).duplicate(true)
	var prev_summary := AuditRules.slot_summary(prev_slot)
	var slot: Dictionary = prev_slot.duplicate(true)
	var pinfo: Dictionary = players[peer_id]
	slot["name"] = str(pinfo.get("name", slot.get("name", "Hero")))
	slot["faction"] = str(pinfo.get("faction", slot.get("faction", "aethor")))
	slot["class"] = str(pinfo.get("class", slot.get("class", "paladin")))
	slot["evolutions"] = str(pinfo.get("evolutions", slot.get("evolutions", "")))
	slot["learned_skills"] = SkillProgressionRules.sanitize_learned_skills(
		pinfo.get("learned_skills", slot.get("learned_skills", [])),
		player_level(peer_id)
	)
	slot["appearance"] = CharacterAppearance.sanitize(pinfo.get("appearance", slot.get("appearance", {})))
	slot["guild_id"] = str(pinfo.get("guild_id", slot.get("guild_id", "")))
	if _wallets.has(peer_id):
		var w: Dictionary = _wallets[peer_id]
		slot["gold"] = int(w.get("gold", 0))
		slot["potions"] = (w.get("potions", {}) as Dictionary).duplicate(true)
		slot["potion_slots"] = (w.get("slots", PotionRules.empty_slots()) as Array).duplicate()
		slot["eth_shards"] = int(w.get("eth_shards", 0))
		slot["eth_equipped"] = (w.get("eth_equipped", {}) as Dictionary).duplicate(true)
		slot["eth_spares"] = (w.get("eth_spares", []) as Array).duplicate(true)
		slot["safeguards"] = int(w.get("safeguards", 0))
		slot["daily_day"] = int(w.get("daily_day", 0))
		slot["xp_buff_until"] = int(w.get("xp_buff_until", 0))
		slot["equipment"] = ItemRules.sanitize_equipment(w.get("equipment", {}))
		slot["inventory"] = ItemRules.sanitize_inventory(w.get("inventory", []))
		slot["materials"] = ItemRules.sanitize_materials(w.get("materials", {}))
	if _peer_quests.has(peer_id):
		slot["quests"] = QuestRules.sanitize_state(_peer_quests[peer_id])
	if _peer_npc_quests.has(peer_id):
		slot["npc_quests"] = QuestRules.sanitize_npc_state(_peer_npc_quests[peer_id])
	if _peer_pinned.has(peer_id):
		slot["pinned_quests"] = QuestRules.sanitize_pinned(_peer_pinned[peer_id])
	slot["best_floor"] = maxi(int(slot.get("best_floor", 0)), int(_peer_best_floor.get(peer_id, 0)))
	if _peer_levels.has(peer_id):
		var lvl_state := peer_level_state(peer_id)
		slot["tower_level"] = int(lvl_state["level"])
		slot["tower_exp"] = int(lvl_state["exp"])
		slot["level"] = slot["tower_level"]
		slot["exp"] = slot["tower_exp"]
	if _peer_zones.has(peer_id):
		var pz := ZoneRules.normalize_zone(str(_peer_zones[peer_id]))
		if DungeonRules.is_dungeon_zone(pz):
			pz = ZoneRules.ZONE_CASTLE
		slot["zone_id"] = pz
	var ds: Dictionary = _peer_duel_stats.get(peer_id, {})
	if not ds.is_empty():
		slot["duel_wins"] = int(ds.get("wins", slot.get("duel_wins", 0)))
		slot["duel_losses"] = int(ds.get("losses", slot.get("duel_losses", 0)))
	_srv_ensure_store().update_slot(acc_key, cid, slot, flush_now and not autotest)
	_srv_audit_slot_diff(acc_key, cid, str(slot.get("name", "")), prev_summary, AuditRules.slot_summary(slot))


## Client-side pre-join ENet roster operations (talks to port 7777; falls back offline).
func _start_roster_op(host: String, op: Dictionary) -> void:
	if is_client_connected() and _roster_mode:
		_roster_pending_op = op
		_dispatch_pending_roster_op()
		return
	var target := host if not host.is_empty() else DEFAULT_SERVER_HOST
	var err := start_client(target, false, PORT, false, true)
	if err != OK:
		_roster_pending_op = op
		_finish_roster_offline_fallback()
		return
	_roster_pending_op = op


func request_roster_sync(host: String) -> void:
	_start_roster_op(host, {"kind": "sync"})


func request_roster_create(host: String, p_name: String, p_faction: String, p_class: String, p_appearance: Dictionary) -> void:
	_start_roster_op(host, {
		"kind": "create",
		"name": p_name,
		"faction": p_faction,
		"class": p_class,
		"appearance": CharacterAppearance.sanitize(p_appearance),
	})


func request_roster_delete(host: String, char_id: String, confirm_name: String) -> void:
	_start_roster_op(host, {
		"kind": "delete",
		"char_id": char_id,
		"confirm_name": confirm_name,
	})


func request_roster_save_slot(host: String, char_id: String, p_evolutions: String, p_appearance: Dictionary) -> void:
	var idx := CharacterRosterRules.find_index(account_roster, char_id)
	if idx >= 0:
		account_roster[idx]["evolutions"] = p_evolutions
		account_roster[idx]["appearance"] = CharacterAppearance.sanitize(p_appearance)
		save_local_roster()
	if not roster_synced_online:
		return
	_start_roster_op(host, {
		"kind": "update",
		"char_id": char_id,
		"evolutions": p_evolutions,
		"appearance": CharacterAppearance.sanitize(p_appearance),
	})


func _dispatch_pending_roster_op() -> void:
	if _roster_pending_op.is_empty() or not is_client_connected():
		return
	var kind := str(_roster_pending_op.get("kind", ""))
	var fb := auth_display_name if not auth_display_name.is_empty() else my_name
	if kind == "sync":
		roster_sync_request.rpc_id(1, auth_ticket, fb, auth_friends_claim)
	elif kind == "create":
		roster_create_request.rpc_id(
			1,
			auth_ticket,
			fb,
			str(_roster_pending_op.get("name", "")),
			str(_roster_pending_op.get("faction", "aethor")),
			str(_roster_pending_op.get("class", "paladin")),
			_roster_pending_op.get("appearance", {}),
			auth_friends_claim
		)
	elif kind == "delete":
		roster_delete_request.rpc_id(
			1,
			auth_ticket,
			fb,
			str(_roster_pending_op.get("char_id", "")),
			str(_roster_pending_op.get("confirm_name", ""))
		)
	elif kind == "update":
		roster_update_request.rpc_id(
			1,
			auth_ticket,
			fb,
			str(_roster_pending_op.get("char_id", "")),
			str(_roster_pending_op.get("evolutions", "")),
			_roster_pending_op.get("appearance", {})
		)
	elif kind == "bug_report":
		var r_clip_json := str(_roster_pending_op.get("clip_json", ""))
		var r_upload_id := ""
		if not r_clip_json.is_empty():
			var chunks := BugClipRules.split_chunks(r_clip_json)
			if not chunks.is_empty():
				r_upload_id = "rc_%d_%d" % [Time.get_ticks_msec(), _next_clip_upload_seq]
				_next_clip_upload_seq += 1
				var total := chunks.size()
				for i in total:
					roster_bug_clip_chunk.rpc_id(1, r_upload_id, i, total, str(chunks[i]))
					bug_report_progress.emit(i + 1, total)
		var r_diag: Variant = _roster_pending_op.get("extra_diag", {})
		roster_bug_report_request.rpc_id(
			1,
			auth_ticket,
			fb,
			str(_roster_pending_op.get("char_id", my_char_id)),
			str(_roster_pending_op.get("category", "ui_other")),
			str(_roster_pending_op.get("title", "")),
			str(_roster_pending_op.get("body", "")),
			str(_roster_pending_op.get("screenshot_b64", "")),
			r_upload_id,
			r_diag if typeof(r_diag) == TYPE_DICTIONARY else {}
		)


func _finish_roster_offline_fallback() -> void:
	var op := _roster_pending_op.duplicate(true)
	_roster_mode = false
	_roster_pending_op = {}
	close_peer()
	var kind := str(op.get("kind", ""))
	if kind == "create":
		var res := CharacterRosterRules.create_slot(
			account_roster,
			str(op.get("name", "")),
			str(op.get("faction", "aethor")),
			str(op.get("class", "paladin")),
			op.get("appearance", {}),
			int(Time.get_unix_time_from_system())
		)
		if bool(res["ok"]):
			account_roster = res["roster"]
			apply_character_slot(res["slot"])
			save_local_roster()
			roster_changed.emit()
		else:
			roster_feedback.emit(str(res["error"]))
	elif kind == "delete":
		var res := CharacterRosterRules.delete_slot(
			account_roster,
			str(op.get("char_id", "")),
			str(op.get("confirm_name", ""))
		)
		if bool(res["ok"]):
			account_roster = res["roster"]
			if account_roster.is_empty():
				my_char_id = ""
			else:
				apply_character_slot(account_roster[0])
			save_local_roster()
			roster_changed.emit()
		else:
			roster_feedback.emit(str(res["error"]))
	elif kind == "bug_report":
		bug_report_result.emit(false, "", "server_unreachable")
	else:
		load_local_roster()


@rpc("any_peer", "call_remote", "reliable")
func roster_sync_request(p_auth_ticket: String, p_fallback_name: String, p_friends_claim: String = "") -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var acc := _srv_resolve_roster_account(p_auth_ticket, p_fallback_name)
	if not bool(acc["ok"]):
		roster_op_reply.rpc_id(sender, false, str(acc["error"]), [], "")
		return
	var key := str(acc["key"])
	var wallet := str(acc.get("wallet", ""))
	var roster := _srv_load_account_roster(key, true)
	if require_auth and AuthTicket.is_valid_wallet(wallet):
		_srv_sync_wallet_friends(wallet, p_friends_claim)
	roster_op_reply.rpc_id(sender, true, "", roster, "")


@rpc("any_peer", "call_remote", "reliable")
func roster_create_request(p_auth_ticket: String, p_fallback_name: String, p_name: String, p_faction: String, p_class: String, p_appearance: Dictionary, p_friends_claim: String = "") -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var acc := _srv_resolve_roster_account(p_auth_ticket, p_fallback_name)
	if not bool(acc["ok"]):
		roster_op_reply.rpc_id(sender, false, str(acc["error"]), [], "")
		return
	var key := str(acc["key"])
	var wallet := str(acc.get("wallet", ""))
	var res := _srv_create_character_slot(key, p_name, p_faction, p_class, p_appearance)
	if not bool(res["ok"]):
		roster_op_reply.rpc_id(sender, false, str(res["error"]), res["roster"], "")
		return
	if require_auth and AuthTicket.is_valid_wallet(wallet):
		_srv_sync_wallet_friends(wallet, p_friends_claim)
	var created_slot: Dictionary = res["slot"]
	if not autotest:
		_srv_emit_audit(key, str(created_slot.get("id", "")), str(created_slot.get("name", "")), "char_lifecycle", "create", {"class": str(created_slot.get("class", "")), "faction": str(created_slot.get("faction", ""))}, AuditRules.slot_summary(created_slot), true, "Character created (%s)" % str(created_slot.get("class", "")))
	roster_op_reply.rpc_id(sender, true, "", res["roster"], str(created_slot["id"]))


@rpc("any_peer", "call_remote", "reliable")
func roster_delete_request(p_auth_ticket: String, p_fallback_name: String, char_id: String, confirm_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var acc := _srv_resolve_roster_account(p_auth_ticket, p_fallback_name)
	if not bool(acc["ok"]):
		roster_op_reply.rpc_id(sender, false, str(acc["error"]), [], "")
		return
	var key := str(acc["key"])
	var res := _srv_ensure_store().delete_character(key, char_id, confirm_name)
	if not bool(res["ok"]):
		roster_op_reply.rpc_id(sender, false, str(res["error"]), res["roster"], "")
		return
	if not autotest:
		_srv_emit_audit(key, char_id, confirm_name, "char_lifecycle", "delete", {}, {}, false)
	roster_op_reply.rpc_id(sender, true, "", res["roster"], "")


@rpc("any_peer", "call_remote", "reliable")
func roster_update_request(p_auth_ticket: String, p_fallback_name: String, char_id: String, p_evolutions: String, p_appearance: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var acc := _srv_resolve_roster_account(p_auth_ticket, p_fallback_name)
	if not bool(acc["ok"]):
		roster_op_reply.rpc_id(sender, false, str(acc["error"]), [], "")
		return
	var key := str(acc["key"])
	var roster := _srv_load_account_roster(key, true)
	var idx := CharacterRosterRules.find_index(roster, char_id)
	if idx >= 0:
		# Evolutions are picked in game; the look was fixed at creation.
		# Only Hide Helmet can change from the menu.
		var slot: Dictionary = (roster[idx] as Dictionary).duplicate(true)
		slot["appearance"] = CharacterRosterRules.merge_locked_appearance(slot.get("appearance", {}), p_appearance)
		_srv_ensure_store().update_slot(key, char_id, slot, not autotest)
		roster = _srv_load_account_roster(key, false)
	roster_op_reply.rpc_id(sender, true, "", roster, char_id)


@rpc("authority", "call_remote", "reliable")
func roster_op_reply(ok: bool, err_code: String, roster: Array, selected_id: String) -> void:
	_roster_mode = false
	_roster_pending_op = {}
	close_peer()
	if ok:
		roster_synced_online = true
		account_roster = CharacterRosterRules.sanitize_roster(roster)
		save_local_roster()
		if not selected_id.is_empty():
			var found := CharacterRosterRules.find_slot(account_roster, selected_id)
			if not found.is_empty():
				apply_character_slot(found)
		elif not account_roster.is_empty():
			var existing := CharacterRosterRules.find_slot(account_roster, my_char_id)
			apply_character_slot(existing if not existing.is_empty() else account_roster[0])
		else:
			my_char_id = ""
		roster_changed.emit()
	else:
		if not roster.is_empty():
			account_roster = CharacterRosterRules.sanitize_roster(roster)
			roster_changed.emit()
		roster_feedback.emit(err_code)


## ============================================================================
## Bag: Discard Spare ETH Relic & Live Peacetime Evolution Switching
## ============================================================================

func discard_eth_relic(spare_index: int) -> String:
	if spare_index < 0 or spare_index >= eth_spares.size():
		return "index"
	if preview:
		eth_spares.remove_at(spare_index)
		_save_active_to_local_roster()
		wallet_changed.emit()
		return ""
	if is_client_connected():
		server_discard_eth.rpc_id(1, spare_index)
		return ""
	return "closed"


@rpc("any_peer", "call_remote", "reliable")
func server_discard_eth(spare_index: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var sp: Array = w.get("eth_spares", [])
	if spare_index < 0 or spare_index >= sp.size():
		_push_wallet(sender)
		return
	sp.remove_at(spare_index)
	w["eth_spares"] = sp
	_push_wallet(sender)
	_srv_persist_peer_character(sender)


## Level gates on skills and evolutions. The War demo and the autotest and
## scenario runs keep the whole kit so their fixed rows still play. A client
## that skips the gate gains nothing: the server gates every cast again.
func skill_progression_enforced() -> bool:
	return not autotest and not war_demo and not _scenario_run


var _scenario_run := " --scenario=" in " " + " ".join(OS.get_cmdline_user_args())


## The level the skill bar and the Hero sheet read for the local character.
func my_skill_level() -> int:
	if not skill_progression_enforced():
		return LevelRules.MAX_LEVEL
	return LevelRules.clamp_level(tower_level if tower else my_level)


## Learned bar slots (1..6) for a player pawn.
func pawn_learned_skills(pawn_id: int) -> Array:
	if not skill_progression_enforced():
		return SkillProgressionRules.default_learned_skills_for_level(LevelRules.MAX_LEVEL)
	if preview:
		return SkillProgressionRules.sanitize_learned_skills(my_learned_skills, my_skill_level())
	if is_server and multiplayer.is_server():
		if players.has(pawn_id):
			var pinfo: Dictionary = players[pawn_id]
			var lv := player_level(pawn_id)
			if pinfo.has("learned_skills"):
				return SkillProgressionRules.sanitize_learned_skills(pinfo["learned_skills"], lv)
			return SkillProgressionRules.default_learned_skills_for_level(lv)
		return SkillProgressionRules.default_learned_skills()
	if pawn_id == local_peer_id():
		return SkillProgressionRules.sanitize_learned_skills(my_learned_skills, my_skill_level())
	if players.has(pawn_id) and (players[pawn_id] as Dictionary).has("learned_skills"):
		return SkillProgressionRules.sanitize_learned_skills((players[pawn_id] as Dictionary)["learned_skills"], LevelRules.MAX_LEVEL)
	return SkillProgressionRules.default_learned_skills()


## True when the player is in Castle Square near their own Class Master NPC.
func is_near_my_class_trainer(peer_id: int = -1) -> bool:
	var pid := peer_id
	var cls := my_class
	var in_castle := is_peacetime_castle()
	if is_server and multiplayer.is_server() and pid > 0:
		if not players.has(pid):
			return false
		cls = str((players[pid] as Dictionary).get("class", "paladin"))
		in_castle = (not mmorpg and match_phase == "aguardando") or (mmorpg and player_zone(pid) == ZoneRules.ZONE_CASTLE)
	else:
		pid = 1 if preview else local_peer_id()
	if not in_castle:
		return false
	var tcode := SkillProgressionRules.trainer_for_class(cls)
	var tspec := CastleLayout.npc_by_code(tcode)
	if tspec.is_empty():
		return false
	var pawn := _pawn_by_id(pid)
	if pawn == null:
		return preview
	var tpos: Vector3 = tspec["pos"]
	return absf(pawn.position.y - tpos.y) <= 25.0 and Vector2(pawn.position.x - tpos.x, pawn.position.z - tpos.z).length() <= CastleLayout.NPC_INTERACT_REACH + 2.0


func _emit_toast(peer_id: int, kind: String, title: String, subtitle: String = "") -> void:
	if preview or (peer_id == local_peer_id() and not (is_server and multiplayer.is_server())):
		_play_quest_toast_cue(kind)
		celebration_toast.emit(kind, title, subtitle)
		return
	if is_server and multiplayer.is_server() and is_peer_live(peer_id):
		sync_celebration_toast.rpc_id(peer_id, kind, title, subtitle)


@rpc("authority", "call_remote", "reliable")
func sync_celebration_toast(kind: String, title: String, subtitle: String) -> void:
	_play_quest_toast_cue(kind)
	celebration_toast.emit(kind, title, subtitle)


## The crystal chime that rings when a quest objective completes.
func _play_quest_toast_cue(kind: String) -> void:
	if kind == "quest_ready":
		AudioDirector.play_ui("quest_update")


## A respec clears every pick. It runs only at the player's Class Master in the peacetime Castle.
func can_respec_evolutions() -> bool:
	return is_near_my_class_trainer()


## Learn a base skill slot (2..6) at the player's Class Master NPC for gold.
func learn_my_skill(slot: int) -> bool:
	var lv := my_skill_level()
	var err := SkillProgressionRules.learn_skill_error(slot, my_learned_skills, lv, gold, is_near_my_class_trainer())
	if not err.is_empty():
		mmorpg_feedback.emit(Locale.line(lang, err))
		return false
	var cost := SkillProgressionRules.skill_gold_cost(slot)
	var sk := SkillData.get_class_slot(my_class, slot, my_evolutions)
	var sk_name := str(sk.get("name", "Habilidade"))
	if preview:
		gold -= cost
		my_learned_skills = SkillProgressionRules.apply_learn_skill(my_learned_skills, slot, lv)
		if players.has(1):
			players[1]["learned_skills"] = my_learned_skills.duplicate()
		var ares := QuestRules.record_npc_action(my_npc_quests, "learn_skill", str(slot))
		if bool(ares["changed"]):
			my_npc_quests = ares["state"]
			quests_changed.emit()
			for rqid in ares.get("newly_ready", []):
				_emit_toast(1, "quest_ready", "Missão Pronta!", str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary)["title"]))
		_save_active_to_local_roster()
		wallet_changed.emit()
		progression_changed.emit()
		players_changed.emit()
		_emit_toast(1, "skill_learned", "Habilidade Aprendida!", "%s (Tecla %d)" % [sk_name, slot + 1])
		return true
	if is_client_connected():
		server_learn_skill.rpc_id(1, slot)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func server_learn_skill(slot: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pinfo: Dictionary = players[sender]
	var cls := str(pinfo.get("class", "paladin"))
	var lv := LevelRules.MAX_LEVEL if not skill_progression_enforced() else player_level(sender)
	var cur_learned := pawn_learned_skills(sender)
	var w := _server_wallet(sender)
	var err := SkillProgressionRules.learn_skill_error(slot, cur_learned, lv, int(w.get("gold", 0)), is_near_my_class_trainer(sender))
	if not err.is_empty():
		_send_mmorpg_feedback(sender, Locale.line("pt-BR", err))
		return
	var cost := SkillProgressionRules.skill_gold_cost(slot)
	if cost > 0:
		_sink_gold(w, cost)
	var next_learned := SkillProgressionRules.apply_learn_skill(cur_learned, slot, lv)
	players[sender]["learned_skills"] = next_learned
	var cur_q: Dictionary = _peer_npc_quests.get(sender, QuestRules.default_npc_state())
	var ares := QuestRules.record_npc_action(cur_q, "learn_skill", str(slot))
	if bool(ares["changed"]):
		_peer_npc_quests[sender] = ares["state"]
		for rqid in ares.get("newly_ready", []):
			_emit_toast(sender, "quest_ready", "Missão Pronta!", str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary)["title"]))
	_push_wallet(sender)
	_sync_players()
	_srv_persist_peer_character(sender, true)
	var sk := SkillData.get_class_slot(cls, slot, str(pinfo.get("evolutions", "")))
	var sk_name := str(sk.get("name", "Habilidade"))
	_emit_toast(sender, "skill_learned", "Habilidade Aprendida!", "%s (Tecla %d)" % [sk_name, slot + 1])
	_srv_emit_audit(
		str(_peer_account_keys.get(sender, "")), str(_peer_char_ids.get(sender, "")), str(pinfo.get("name", "")),
		"skill_tree", "learn", {"slot": slot, "skill": sk_name, "gold": cost, "level": lv}, {}, true,
		"Learned %s (-%d gold)" % [sk_name, cost]
	)


## Pick one evolution branch at the player's Class Master. It stays until a paid respec.
func pick_my_evolution(skill_key: String, branch: String) -> bool:
	var lv := my_skill_level()
	var err := SkillProgressionRules.pick_evolution_error(
		my_class, my_evolutions, my_learned_skills, skill_key, branch, lv, gold, is_near_my_class_trainer()
	)
	if not err.is_empty():
		mmorpg_feedback.emit(Locale.line(lang, err))
		return false
	var slot := SkillProgressionRules.slot_of(my_class, skill_key)
	var cost := SkillProgressionRules.evolution_gold_cost(slot)
	if preview:
		gold -= cost
		my_evolutions = SkillProgressionRules.apply_pick(my_class, my_evolutions, skill_key, branch, lv)
		if players.has(1):
			players[1]["evolutions"] = my_evolutions
		_save_active_to_local_roster()
		wallet_changed.emit()
		progression_changed.emit()
		players_changed.emit()
		var sk := SkillData.get_class_slot(my_class, slot, my_evolutions)
		_emit_toast(1, "skill_learned", "Evolução Desbloqueada!", str(sk.get("name", skill_key)))
		return true
	if is_client_connected():
		server_pick_evolution.rpc_id(1, skill_key, branch)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func server_pick_evolution(skill_key: String, branch: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var pinfo: Dictionary = players[sender]
	var cls := str(pinfo.get("class", "paladin"))
	var cur := str(pinfo.get("evolutions", ""))
	var lv := LevelRules.MAX_LEVEL if not skill_progression_enforced() else player_level(sender)
	var cur_learned := pawn_learned_skills(sender)
	var w := _server_wallet(sender)
	var err := SkillProgressionRules.pick_evolution_error(
		cls, cur, cur_learned, skill_key, branch, lv, int(w.get("gold", 0)), is_near_my_class_trainer(sender)
	)
	if not err.is_empty():
		_send_mmorpg_feedback(sender, Locale.line("pt-BR", err))
		return
	var slot := SkillProgressionRules.slot_of(cls, skill_key)
	var cost := SkillProgressionRules.evolution_gold_cost(slot)
	if cost > 0:
		_sink_gold(w, cost)
	players[sender]["evolutions"] = SkillProgressionRules.apply_pick(cls, cur, skill_key, branch, lv)
	_push_wallet(sender)
	_sync_players()
	_srv_persist_peer_character(sender, true)
	var sk := SkillData.get_class_slot(cls, slot, str(players[sender]["evolutions"]))
	_emit_toast(sender, "skill_learned", "Evolução Desbloqueada!", str(sk.get("name", skill_key)))
	_srv_emit_audit(
		str(_peer_account_keys.get(sender, "")), str(_peer_char_ids.get(sender, "")), str(pinfo.get("name", "")),
		"skill_evolution", "pick", {"skill": skill_key, "branch": branch, "gold": cost, "level": lv}, {}, true,
		"Evolution %s = %s (-%d gold)" % [skill_key, branch, cost]
	)


## Clear every evolution pick for RESPEC_GOLD_COST gold (a system spend).
func respec_my_evolutions() -> bool:
	var err := SkillProgressionRules.respec_error(my_evolutions, gold, can_respec_evolutions())
	if not err.is_empty():
		mmorpg_feedback.emit(Locale.line(lang, err))
		return false
	if preview:
		gold -= SkillProgressionRules.RESPEC_GOLD_COST
		my_evolutions = ""
		if players.has(1):
			players[1]["evolutions"] = ""
		_save_active_to_local_roster()
		wallet_changed.emit()
		progression_changed.emit()
		players_changed.emit()
		_emit_toast(1, "skill_learned", "Evoluções Redistribuídas", "Escolha novos ramos na Árvore")
		return true
	if is_client_connected():
		server_respec_evolutions.rpc_id(1)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func server_respec_evolutions() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var cur := str((players[sender] as Dictionary).get("evolutions", ""))
	var err := SkillProgressionRules.respec_error(cur, int(w.get("gold", 0)), is_near_my_class_trainer(sender))
	if not err.is_empty():
		_send_mmorpg_feedback(sender, Locale.line("pt-BR", err))
		return
	_sink_gold(w, SkillProgressionRules.RESPEC_GOLD_COST)
	players[sender]["evolutions"] = ""
	_push_wallet(sender)
	_sync_players()
	_srv_persist_peer_character(sender, true)
	_emit_toast(sender, "skill_learned", "Evoluções Redistribuídas", "Escolha novos ramos na Árvore")
	_srv_emit_audit(
		str(_peer_account_keys.get(sender, "")), str(_peer_char_ids.get(sender, "")), str((players[sender] as Dictionary).get("name", "")),
		"skill_evolution", "respec", {"cleared": cur, "gold": SkillProgressionRules.RESPEC_GOLD_COST}, {}, true,
		"Evolutions reset (-%d gold)" % SkillProgressionRules.RESPEC_GOLD_COST
	)


## Feedback lines for the skills and evolutions a level-up opened.
func _unlock_notices(class_code: String, from_level: int, to_level: int) -> Array:
	var out: Array = []
	if not skill_progression_enforced():
		return out
	var tspec := CastleLayout.npc_by_code(SkillProgressionRules.trainer_for_class(class_code))
	var tname := str(tspec.get("name", "Mestre de Classe"))
	for slot in range(1, SkillData.ULTIMATE_SLOT + 1):
		var sk := SkillData.get_class_slot(class_code, slot)
		var nm := str(sk.get("name", ""))
		var s_lv := SkillProgressionRules.skill_unlock_level(slot)
		if s_lv > from_level and s_lv <= to_level:
			out.append("Nova habilidade disponível: %s! Visite %s na Praça Sul." % [nm, tname])
		var e_lv := SkillProgressionRules.evolution_unlock_level(slot)
		if e_lv > from_level and e_lv <= to_level:
			out.append("Evolução de %s liberada! Visite %s na Praça Sul." % [nm, tname])
	return out


## ============================================================================
## Quests (Server-Authoritative Progress, Claim Rewards, and Pinned Tracker)
## ============================================================================

func _record_duel_outcome(winner_id: int, loser_id: int) -> void:
	if players.has(winner_id):
		var ws: Dictionary = _peer_duel_stats.get(winner_id, {"wins": 0, "losses": 0})
		ws["wins"] = int(ws.get("wins", 0)) + 1
		_peer_duel_stats[winner_id] = ws
		record_quest_event(winner_id, "duel_complete", 1)
		record_quest_event(winner_id, "duel_win", 1)
		_record_npc_action_for(winner_id, "arena_action", "duel")
		_srv_persist_peer_character(winner_id)
	if players.has(loser_id):
		var ls: Dictionary = _peer_duel_stats.get(loser_id, {"wins": 0, "losses": 0})
		ls["losses"] = int(ls.get("losses", 0)) + 1
		_peer_duel_stats[loser_id] = ls
		record_quest_event(loser_id, "duel_complete", 1)
		_record_npc_action_for(loser_id, "arena_action", "duel")
		_srv_persist_peer_character(loser_id)


func record_quest_event(peer_id: int, event_kind: String, amount: int = 1) -> void:
	if preview:
		var res := QuestRules.record_event(my_quests, event_kind, amount)
		if bool(res["changed"]):
			my_quests = res["state"]
			_save_active_to_local_roster()
			quests_changed.emit()
		return
	if not (is_server and multiplayer.is_server()) or not players.has(peer_id):
		return
	var cur: Dictionary = _peer_quests.get(peer_id, QuestRules.default_state())
	var res := QuestRules.record_event(cur, event_kind, amount)
	if not bool(res["changed"]):
		return
	_peer_quests[peer_id] = res["state"]
	_push_quests(peer_id)
	_srv_persist_peer_character(peer_id)


func _push_quests(peer_id: int) -> void:
	if not is_peer_live(peer_id):
		return
	var q: Dictionary = _peer_quests.get(peer_id, QuestRules.default_state())
	var pinned: Array = _peer_pinned.get(peer_id, QuestRules.default_pinned())
	var bf := int(_peer_best_floor.get(peer_id, 0))
	var ds: Dictionary = _peer_duel_stats.get(peer_id, {"wins": 0, "losses": 0})
	sync_quests_rpc.rpc_id(peer_id, q, pinned, bf, int(ds.get("wins", 0)), int(ds.get("losses", 0)))


@rpc("authority", "call_remote", "reliable")
func sync_quests_rpc(q_state: Dictionary, pinned: Array, best_floor: int, duel_wins: int, duel_losses: int) -> void:
	my_quests = QuestRules.sanitize_state(q_state)
	my_pinned_quests = QuestRules.sanitize_pinned(pinned)
	my_best_floor = best_floor
	my_duel_wins = duel_wins
	my_duel_losses = duel_losses
	quests_changed.emit()


func claim_quest(qid: String) -> void:
	if preview:
		var res := QuestRules.claim(my_quests, qid)
		if bool(res["ok"]):
			my_quests = res["state"]
			var rw: Dictionary = res["reward"]
			gold = mini(GOLD_CAP, gold + int(rw.get("gold", 0)))
			eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + int(rw.get("shards", 0)))
			add_tower_exp(int(rw.get("exp", 0)))
			_save_active_to_local_roster()
			wallet_changed.emit()
			quests_changed.emit()
			quest_feedback.emit("+%d Ouro  +%d ETH  +%d EXP" % [int(rw["gold"]), int(rw["shards"]), int(rw["exp"])])
		return
	if is_client_connected():
		server_claim_quest.rpc_id(1, qid)


@rpc("any_peer", "call_remote", "reliable")
func server_claim_quest(qid: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var cur: Dictionary = _peer_quests.get(sender, QuestRules.default_state())
	var res := QuestRules.claim(cur, qid)
	if not bool(res["ok"]):
		return
	_peer_quests[sender] = res["state"]
	var rw: Dictionary = res["reward"]
	var w := _server_wallet(sender)
	w["gold"] = mini(GOLD_CAP, int(w["gold"]) + int(rw.get("gold", 0)))
	w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w["eth_shards"]) + int(rw.get("shards", 0)))
	_push_wallet(sender)
	_push_quests(sender)
	add_exp_for_peer(sender, int(rw.get("exp", 0)))
	_srv_persist_peer_character(sender)
	if is_peer_live(sender):
		sync_quest_feedback.rpc_id(sender, "+%d Ouro  +%d ETH  +%d EXP" % [int(rw["gold"]), int(rw["shards"]), int(rw["exp"])])


@rpc("authority", "call_remote", "reliable")
func sync_quest_feedback(msg: String) -> void:
	quest_feedback.emit(msg)


func toggle_pin_quest(qid: String) -> void:
	my_pinned_quests = QuestRules.toggle_pin(my_pinned_quests, qid)
	quests_changed.emit()
	if preview:
		_save_active_to_local_roster()
		return
	if is_client_connected():
		server_set_pinned_quests.rpc_id(1, my_pinned_quests)


@rpc("any_peer", "call_remote", "reliable")
func server_set_pinned_quests(pinned: Array) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_peer_pinned[sender] = QuestRules.sanitize_pinned(pinned)
	_push_quests(sender)
	_srv_persist_peer_character(sender)


## ============================================================================
## Single-Nation Guilds & /g Guild Chat
## ============================================================================

func _srv_ensure_guilds_loaded() -> void:
	if _guilds_loaded:
		return
	_guilds_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SERVER_GUILDS_PATH) == OK and cfg.has_section_key("guilds", "data"):
		_guilds = GuildRules.sanitize_guilds(cfg.get_value("guilds", "data", {}))


func _srv_save_guilds() -> void:
	if autotest:
		return
	# The Tower process writes tower_floor into this file too: never lower it.
	var disk := ConfigFile.new()
	if disk.load(SERVER_GUILDS_PATH) == OK and disk.has_section_key("guilds", "data"):
		var on_disk := GuildRules.sanitize_guilds(disk.get_value("guilds", "data", {}))
		for gid in on_disk.keys():
			if _guilds.has(gid):
				(_guilds[gid] as Dictionary)["tower_floor"] = maxi(int((_guilds[gid] as Dictionary).get("tower_floor", 0)), int((on_disk[gid] as Dictionary).get("tower_floor", 0)))
	var cfg := ConfigFile.new()
	cfg.set_value("guilds", "data", GuildRules.sanitize_guilds(_guilds))
	cfg.save(SERVER_GUILDS_PATH)


func _guild_member_key(peer_id: int) -> String:
	var acc := str(_peer_account_keys.get(peer_id, "p_%d" % peer_id))
	var cid := str(_peer_char_ids.get(peer_id, ""))
	return "%s:%s" % [acc, cid] if not cid.is_empty() else acc


func _guild_snapshot_for_peer(peer_id: int) -> Dictionary:
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(peer_id)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	if gid.is_empty() or not _guilds.has(gid):
		return {}
	var g: Dictionary = (_guilds[gid] as Dictionary).duplicate(true)
	var online_keys := {}
	for pid in players.keys():
		online_keys[_guild_member_key(int(pid))] = true
	var enriched := {}
	for mk in (g["members"] as Dictionary).keys():
		var m: Dictionary = ((g["members"] as Dictionary)[mk] as Dictionary).duplicate(true)
		m["online"] = online_keys.has(str(mk))
		enriched[mk] = m
	g["members"] = enriched
	g["my_key"] = mkey
	g["leaderboard"] = GuildRules.leaderboard(_guilds, 10)
	return g


func _push_guild_to_peer(peer_id: int) -> void:
	if not is_peer_live(peer_id):
		return
	var snap := _guild_snapshot_for_peer(peer_id)
	var invs: Array = _guild_invites.get(peer_id, [])
	sync_guild_rpc.rpc_id(peer_id, snap, invs)


func _broadcast_guild_updates_for_online() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	_srv_ensure_guilds_loaded()
	var tag_changed := false
	for pid in players.keys():
		var p := int(pid)
		var mkey := _guild_member_key(p)
		var gid := GuildRules.find_member_guild_id(_guilds, mkey)
		var gtag := str((_guilds.get(gid, {}) as Dictionary).get("tag", "")) if not gid.is_empty() else ""
		if str(players[p].get("guild_id", "")) != gid or str(players[p].get("guild_tag", "")) != gtag:
			players[p]["guild_id"] = gid
			players[p]["guild_tag"] = gtag
			tag_changed = true
		_push_guild_to_peer(p)
	if tag_changed:
		_sync_players()


@rpc("authority", "call_remote", "reliable")
func sync_guild_rpc(guild_snap: Dictionary, invites: Array) -> void:
	my_guild = guild_snap.duplicate(true)
	my_guild_invites = invites.duplicate(true)
	my_guild_id = str(my_guild.get("id", ""))
	my_guild_tag = str(my_guild.get("tag", ""))
	guild_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_guild_feedback(msg: String) -> void:
	guild_feedback.emit(msg)


func request_guild_create(gname: String, gtag: String) -> void:
	if preview:
		var local_guilds := {}
		if not my_guild.is_empty():
			local_guilds[str(my_guild["id"])] = my_guild
		var res := GuildRules.create_guild(local_guilds, gname, gtag, my_faction, "local", my_name, my_class, gold, int(Time.get_unix_time_from_system()))
		if bool(res["ok"]):
			gold = maxi(0, gold - GuildRules.CREATE_FEE)
			my_guild = (res["guild"] as Dictionary).duplicate(true)
			my_guild["my_key"] = "local"
			(my_guild["members"]["local"] as Dictionary)["online"] = true
			my_guild_id = str(my_guild["id"])
			my_guild_tag = str(my_guild["tag"])
			wallet_changed.emit()
			guild_changed.emit()
			guild_feedback.emit("Guilda criada!")
		else:
			guild_feedback.emit(str(res["error"]))
		return
	if is_client_connected():
		server_guild_create.rpc_id(1, gname, gtag)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_create(gname: String, gtag: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var w := _server_wallet(sender)
	var pinfo: Dictionary = players[sender]
	var res := GuildRules.create_guild(
		_guilds,
		gname,
		gtag,
		str(pinfo.get("faction", "aethor")),
		_guild_member_key(sender),
		str(pinfo.get("name", "Hero")),
		str(pinfo.get("class", "paladin")),
		int(w.get("gold", 0)),
		int(Time.get_unix_time_from_system())
	)
	if not bool(res["ok"]):
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, str(res["error"]))
		return
	_sink_gold(w, GuildRules.CREATE_FEE)
	_guilds = res["guilds"]
	_srv_save_guilds()
	_push_wallet(sender)
	_broadcast_guild_updates_for_online()
	_srv_persist_peer_character(sender)
	if is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, "Guilda [%s] criada!" % str((res["guild"] as Dictionary)["tag"]))


func request_guild_invite(target_name: String) -> void:
	if is_client_connected():
		server_guild_invite.rpc_id(1, target_name.strip_edges().substr(0, 16))


@rpc("any_peer", "call_remote", "reliable")
func server_guild_invite(target_name: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	if gid.is_empty():
		return
	var target_peer := 0
	var want := target_name.strip_edges().to_lower()
	for pid in players.keys():
		if int(pid) != sender and str((players[pid] as Dictionary).get("name", "")).to_lower() == want:
			target_peer = int(pid)
			break
	if target_peer == 0:
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, "Jogador não encontrado online.")
		return
	if FriendRules.either_blocked(_friend_books, mkey, _guild_member_key(target_peer)):
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, Locale.line(lang, "friend_blocked"))
		return
	var target_nation := str((players[target_peer] as Dictionary).get("faction", ""))
	var chk := GuildRules.can_invite(_guilds[gid], mkey, target_nation)
	if not bool(chk["ok"]):
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, str(chk["error"]))
		return
	if not GuildRules.find_member_guild_id(_guilds, _guild_member_key(target_peer)).is_empty():
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, "already_in_guild")
		return
	var invs: Array = _guild_invites.get(target_peer, [])
	for existing in invs:
		if str((existing as Dictionary).get("guild_id", "")) == gid:
			return
	var g: Dictionary = _guilds[gid]
	invs.append({
		"guild_id": gid,
		"guild_name": str(g["name"]),
		"guild_tag": str(g["tag"]),
		"nation": str(g["nation"]),
		"from_name": str((players[sender] as Dictionary).get("name", "")),
	})
	_guild_invites[target_peer] = invs
	_push_guild_to_peer(target_peer)
	if is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, "Convite enviado para %s." % str((players[target_peer] as Dictionary).get("name", "")))
	if is_peer_live(target_peer):
		sync_guild_feedback.rpc_id(target_peer, "Convite de guilda recebido: [%s] %s" % [str(g["tag"]), str(g["name"])])


func request_guild_respond(guild_id: String, accept: bool) -> void:
	if is_client_connected():
		server_guild_respond.rpc_id(1, guild_id, accept)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_respond(guild_id: String, accept: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var invs: Array = _guild_invites.get(sender, [])
	var found := false
	for i in range(invs.size() - 1, -1, -1):
		if str((invs[i] as Dictionary).get("guild_id", "")) == guild_id:
			invs.remove_at(i)
			found = true
	_guild_invites[sender] = invs
	if not found or not accept:
		_push_guild_to_peer(sender)
		return
	_srv_ensure_guilds_loaded()
	var pinfo: Dictionary = players[sender]
	var res := GuildRules.add_member(
		_guilds,
		guild_id,
		_guild_member_key(sender),
		str(pinfo.get("name", "Hero")),
		str(pinfo.get("class", "paladin")),
		str(pinfo.get("faction", "aethor")),
		int(Time.get_unix_time_from_system())
	)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
		_srv_persist_peer_character(sender)
	elif is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, str(res["error"]))
		_push_guild_to_peer(sender)


func request_guild_set_role(target_key: String, new_role: String) -> void:
	if is_client_connected():
		server_guild_set_role.rpc_id(1, target_key, new_role)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_set_role(target_key: String, new_role: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var res := GuildRules.set_role(_guilds, gid, mkey, target_key, new_role)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
	elif is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, str(res["error"]))


func request_guild_motd(text: String) -> void:
	if is_client_connected():
		server_guild_motd.rpc_id(1, text.substr(0, GuildRules.MAX_MOTD_LEN))


@rpc("any_peer", "call_remote", "reliable")
func server_guild_motd(text: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var res := GuildRules.set_motd(_guilds, gid, mkey, text)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
	elif is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, str(res["error"]))


func request_guild_treasury(amount: int, deposit: bool) -> void:
	if is_client_connected():
		server_guild_treasury.rpc_id(1, clampi(amount, 1, GOLD_CAP), deposit)


## Deposit or withdraw guild gold. Gold between a player and the guild is never taxed.
@rpc("any_peer", "call_remote", "reliable")
func server_guild_treasury(amount: int, deposit: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	if gid.is_empty():
		return
	var w := _server_wallet(sender)
	var amt := clampi(amount, 0, GOLD_CAP)
	var now := unix_now()
	if deposit:
		amt = mini(amt, int(w.get("gold", 0)))
	else:
		amt = mini(amt, GOLD_CAP - int(w.get("gold", 0)))
	var res := GuildRules.deposit(_guilds, gid, mkey, amt, now) if deposit else GuildRules.withdraw(_guilds, gid, mkey, amt, now)
	if not bool(res["ok"]):
		if is_peer_live(sender):
			sync_guild_feedback.rpc_id(sender, str(res["error"]))
		return
	_guilds = res["guilds"]
	w["gold"] = int(w.get("gold", 0)) + (-amt if deposit else amt)
	_srv_save_guilds()
	_push_wallet(sender)
	_srv_persist_peer_character(sender)
	_broadcast_guild_updates_for_online()
	if is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, ("Depositado %d Ouro no tesouro." if deposit else "Retirado %d Ouro do tesouro.") % amt)


func request_guild_kick(target_key: String) -> void:
	if is_client_connected():
		server_guild_kick.rpc_id(1, target_key)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_kick(target_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var res := GuildRules.kick_member(_guilds, gid, mkey, target_key)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
	elif is_peer_live(sender):
		sync_guild_feedback.rpc_id(sender, str(res["error"]))


func request_guild_leave() -> void:
	if preview:
		my_guild = {}
		my_guild_id = ""
		my_guild_tag = ""
		guild_changed.emit()
		return
	if is_client_connected():
		server_guild_leave.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_leave() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var res := GuildRules.leave_guild(_guilds, gid, mkey)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
		_srv_persist_peer_character(sender)


func request_guild_disband() -> void:
	if preview:
		my_guild = {}
		my_guild_id = ""
		my_guild_tag = ""
		guild_changed.emit()
		return
	if is_client_connected():
		server_guild_disband.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_guild_disband() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_ensure_guilds_loaded()
	var mkey := _guild_member_key(sender)
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	var res := GuildRules.disband_guild(_guilds, gid, mkey)
	if bool(res["ok"]):
		_guilds = res["guilds"]
		_srv_save_guilds()
		_broadcast_guild_updates_for_online()
		_srv_persist_peer_character(sender)


func send_guild_chat(text: String) -> void:
	var clean := text.strip_edges().substr(0, 200)
	if clean.is_empty():
		return
	if preview:
		if not my_guild.is_empty():
			guild_chat_received.emit(my_name, str(my_guild.get("tag", "")), clean)
		return
	if is_client_connected():
		submit_guild_chat.rpc_id(1, clean)


@rpc("any_peer", "call_remote", "reliable")
func submit_guild_chat(text: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var clean := text.strip_edges().substr(0, 200)
	if clean.is_empty() or not _chat_allowed(sender, clean):
		return
	var gid := str((players[sender] as Dictionary).get("guild_id", ""))
	if gid.is_empty():
		return
	var sname := str((players[sender] as Dictionary).get("name", ""))
	var stag := str((players[sender] as Dictionary).get("guild_tag", ""))
	var sender_key := _guild_member_key(sender)
	for pid in live_peers():
		if str((players.get(pid, {}) as Dictionary).get("guild_id", "")) == gid:
			if int(pid) != sender and FriendRules.is_blocked(_friend_books, _guild_member_key(int(pid)), sender_key):
				continue
			receive_guild_chat.rpc_id(pid, sname, stag, clean)


@rpc("authority", "call_remote", "reliable")
func receive_guild_chat(sender_name: String, guild_tag: String, text: String) -> void:
	guild_chat_received.emit(sender_name, guild_tag, text)


## ============================================================================
## Friends, parties, presence, whisper, and the shared tower room
## ============================================================================

func _social_cache_section() -> String:
	var cid := my_char_id.strip_edges()
	return "social_%s" % cid if not cid.is_empty() else "social"


func social_client_cache() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(CLIENT_SOCIAL_PATH) != OK:
		return {"in_party": false, "is_leader": false, "room_port": 0}
	var sec := _social_cache_section()
	if not cfg.has_section(sec):
		return {"in_party": false, "is_leader": false, "room_port": 0}
	return {
		"in_party": bool(cfg.get_value(sec, "in_party", false)),
		"is_leader": bool(cfg.get_value(sec, "is_leader", false)),
		"room_port": int(cfg.get_value(sec, "room_port", 0)),
	}


func _save_social_client_cache() -> void:
	if autotest or is_server:
		return
	var cfg := ConfigFile.new()
	cfg.load(CLIENT_SOCIAL_PATH)
	var sec := _social_cache_section()
	var in_party := not my_party.is_empty()
	var leader := in_party and str(my_party.get("leader_key", "")) == str(my_party.get("my_key", my_social_key))
	cfg.set_value(sec, "in_party", in_party)
	cfg.set_value(sec, "is_leader", leader)
	cfg.set_value(sec, "room_port", int(my_party.get("room_port", 0)))
	cfg.save(CLIENT_SOCIAL_PATH)


func compose_whisper(p_name: String) -> void:
	var clean := p_name.strip_edges()
	if clean.is_empty():
		return
	get_tree().call_group("hud", "focus_whisper", clean)


func open_player_menu(info: Dictionary, screen_pos: Vector2) -> void:
	get_tree().call_group("hud", "show_player_context_menu", info, screen_pos)


func close_player_menu() -> void:
	get_tree().call_group("hud", "hide_player_context_menu")


func is_player_blocked(social_key: String) -> bool:
	if social_key.is_empty():
		return false
	for row in my_blocked:
		if typeof(row) == TYPE_DICTIONARY and str((row as Dictionary).get("key", "")) == social_key:
			return true
	return false


func is_blocked_by(social_key: String) -> bool:
	return not social_key.is_empty() and my_blocked_by.has(social_key)


func follow_reserved_tower() -> void:
	var port := int(my_party.get("room_port", 0))
	if not PartyRules.valid_port(port):
		port = TowerData.SHARED_PORT
	travel_to_tower_port(port)


## Leave the current server and join the Tower on `port` at the same host.
## `pvp` picks 7779 over 7778 for the Castle Guardian and the Social panel.
func enter_tower_server(pvp: bool) -> void:
	travel_to_tower_port(TowerData.port_for_mode(pvp))


func travel_to_tower_port(port: int) -> void:
	if tower and server_port == port:
		return
	var host := server_address.strip_edges()
	if host.is_empty():
		host = DEFAULT_SERVER_HOST
	var world := _world_node()
	if world != null:
		world._leaving = true
	_social_switching = true
	show_loading(Locale.line(lang, "loading_tower"))
	var err := start_tower_client(host, port)
	if err != OK:
		_social_switching = false
		hide_loading()
		social_feedback.emit("status_no_server")
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _social_tick(capped: float) -> void:
	if autotest or not (is_server and multiplayer.is_server()):
		return
	_social_whisper_accum += capped
	if _social_whisper_accum >= 1.0:
		_social_whisper_accum = 0.0
		_srv_drain_whispers()
	_social_presence_accum += capped
	var wrote_presence := false
	if _social_presence_accum >= SOCIAL_PRESENCE_SEC:
		_social_presence_accum = 0.0
		_srv_touch_presence()
		wrote_presence = true
	_social_poll_accum += capped
	if _social_poll_accum >= SOCIAL_POLL_SEC:
		_social_poll_accum = 0.0
		_srv_reload_friends()
		_srv_reload_parties()
		if not wrote_presence:
			_srv_reload_presence()
		for pid in players.keys():
			_emit_social_if_changed(int(pid))


func _srv_load_section(path: String, section: String, key: String) -> Variant:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err == ERR_FILE_NOT_FOUND:
		return null
	if err != OK:
		return false
	if not cfg.has_section_key(section, key):
		return {}
	return cfg.get_value(section, key, {})


func _srv_reload_friends() -> void:
	var raw: Variant = _srv_load_section(SERVER_FRIENDS_PATH, "friends", "data")
	if typeof(raw) == TYPE_BOOL:
		return
	_friend_books = FriendRules.sanitize(raw if typeof(raw) == TYPE_DICTIONARY else {})


func _srv_save_friends() -> void:
	if autotest:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("friends", "data", FriendRules.sanitize(_friend_books))
	cfg.save(SERVER_FRIENDS_PATH)


func _srv_reload_wallet_links() -> void:
	var raw: Variant = _srv_load_section(SERVER_WALLET_LINKS_PATH, "wallet_links", "data")
	if typeof(raw) == TYPE_BOOL:
		return
	_wallet_links = WalletFriendsClaim.sanitize_links(raw if typeof(raw) == TYPE_DICTIONARY else {})


func _srv_save_wallet_links() -> void:
	if autotest:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("wallet_links", "data", WalletFriendsClaim.sanitize_links(_wallet_links))
	cfg.save(SERVER_WALLET_LINKS_PATH)


## Verify a signed LiberWallet friends claim (if present), persist wallet links
## across server processes, and auto-seed mutual `origin: wallet` friendships
## whenever a LiberWallet friend has or creates a character on this server.
## Verify the signed `LIBER_WALLET_NFTS` claim (from login OR live VPS sidecar
## snapshot in `server_wallet_nfts.cfg`) and reconcile locked Arbitrum
## `LiberEtherItems` NFTs into the peer's live relic bag.
func _srv_sync_wallet_nfts(peer_id: int, wallet: String, p_nfts_claim: String = "", from_live_poll: bool = false, preloaded_snap: Dictionary = {}) -> void:
	if autotest or not is_server or _auth_secret.is_empty():
		return
	var owner := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return
	var store := _srv_ensure_store()
	var snap: Dictionary = preloaded_snap if not preloaded_snap.is_empty() else store.read_wallet_nft_snapshot(owner)
	var snap_claim := str(snap.get("claim", "")).strip_edges()
	var snap_synced_at := int(snap.get("synced_at", 0))
	var minted_keys: Array = snap.get("minted_keys", []) if typeof(snap.get("minted_keys", [])) == TYPE_ARRAY else []

	var verified := {}
	var effective_synced_at := 0

	if from_live_poll:
		var last_applied := int(_peer_wallet_nfts_synced_at.get(peer_id, 0))
		if snap_claim.is_empty() or snap_synced_at <= last_applied:
			return
		var snap_ver := WalletNftClaim.verify(snap_claim, _auth_secret, owner)
		if not bool(snap_ver.get("ok", false)):
			return
		verified = snap_ver
		effective_synced_at = snap_synced_at
	else:
		# On login, request a fresh sidecar sync right away so stale/missing
		# login claims catch up within ~1-2 seconds.
		store.request_wallet_nft_sync(owner, unix_now())
		var snap_ver := WalletNftClaim.verify(snap_claim, _auth_secret, owner) if not snap_claim.is_empty() else {"ok": false}
		var login_str := p_nfts_claim.strip_edges()
		var login_ver := WalletNftClaim.verify(login_str, _auth_secret, owner) if not login_str.is_empty() else {"ok": false}
		if bool(snap_ver.get("ok", false)):
			verified = snap_ver
			effective_synced_at = snap_synced_at if snap_synced_at > 0 else unix_now()
		elif bool(login_ver.get("ok", false)):
			verified = login_ver
			effective_synced_at = maxi(1, unix_now() - 1)
		else:
			return

	var sleth_cents := int(verified.get("sleth", 0))
	var sleth_price_cents := int(verified.get("sleth_price_cents", 0))
	var all_nfts: Array = verified.get("nfts", [])
	_peer_wallet_nfts[peer_id] = {
		"sleth": sleth_cents,
		"sleth_price_cents": sleth_price_cents,
		"nfts": all_nfts.duplicate(true),
		"synced_at": effective_synced_at,
	}
	_peer_wallet_nfts_synced_at[peer_id] = effective_synced_at

	if not _wallets.has(peer_id):
		return
	var w: Dictionary = _wallets[peer_id]
	var rec := WalletNftSyncRules.reconcile_relic_bag(
		w.get("eth_equipped", {}) as Dictionary,
		w.get("eth_spares", []) as Array,
		verified,
		minted_keys
	)
	var bag_changed := bool(rec.get("changed", false))
	if bag_changed:
		w["eth_equipped"] = (rec.get("equipped", {}) as Dictionary).duplicate(true)
		w["eth_spares"] = (rec.get("spares", []) as Array).duplicate(true)
		_refresh_server_pawn_eth(peer_id, w["eth_equipped"])
		_srv_persist_peer_character(peer_id)
	elif not from_live_poll:
		_refresh_server_pawn_eth(peer_id, w.get("eth_equipped", {}))

	if is_peer_live(peer_id):
		_push_wallet(peer_id)
		var ev_kind := str(rec.get("event_kind", ""))
		if not ev_kind.is_empty() and (from_live_poll or bag_changed):
			sync_wallet_nft_event.rpc_id(peer_id, {
				"kind": ev_kind,
				"old_refine": int(rec.get("old_refine", 0)),
				"new_refine": int(rec.get("new_refine", 0)),
				"element": str(rec.get("new_element", "")),
				"token_id": str(rec.get("token_id", "")),
				"stored_sleth": int(rec.get("stored_sleth", 0)),
				"sleth_cents": sleth_cents,
				"synced_at": effective_synced_at,
			})


func _srv_poll_wallet_nfts() -> void:
	if autotest or not is_server or _auth_secret.is_empty() or _peer_wallets.is_empty():
		return
	var wallets: Array = []
	for pid in _peer_wallets.keys():
		var p := int(pid)
		if players.has(p):
			var owner := str(_peer_wallets[p]).strip_edges().to_lower()
			if not owner.is_empty():
				wallets.append(owner)
	if not wallets.is_empty():
		_srv_ensure_store().request_wallet_nfts_poll_async(wallets)


func _srv_apply_wallet_nfts_poll_results() -> void:
	if autotest or not is_server or _auth_secret.is_empty() or _store == null:
		return
	var polled := _store.consume_wallet_nfts_poll()
	if not bool(polled.get("ready", false)):
		return
	var snaps: Dictionary = polled.get("snaps", {})
	if snaps.is_empty():
		return
	for pid in _peer_wallets.keys():
		var p := int(pid)
		if not players.has(p):
			continue
		var owner := str(_peer_wallets[p]).strip_edges().to_lower()
		if snaps.has(owner):
			_srv_sync_wallet_nfts(p, owner, "", true, snaps[owner] as Dictionary)


@rpc("any_peer", "call_remote", "reliable")
func server_request_wallet_sync() -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not _peer_wallets.has(sender):
		return
	var owner := str(_peer_wallets[sender]).strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return
	var now := unix_now()
	var prev_req := int(_peer_wallet_sync_req_at.get(sender, 0))
	if prev_req > 0 and (now - prev_req) < 3:
		if is_peer_live(sender):
			_push_wallet(sender)
		return
	_peer_wallet_sync_req_at[sender] = now
	_srv_ensure_store().request_wallet_nft_sync(owner, now)
	_srv_sync_wallet_nfts(sender, owner, "", true)


@rpc("authority", "call_remote", "reliable")
func sync_wallet_nft_event(ev: Dictionary) -> void:
	wallet_sync_pending = false
	_wallet_sync_timeout_ms = 0
	var synced_ts := maxi(0, int(ev.get("synced_at", 0)))
	if synced_ts > wallet_nfts_synced_at:
		wallet_nfts_synced_at = synced_ts
	var pawn := _pawn_with_camera()
	if pawn != null and pawn.has_method("apply_eth_relic"):
		pawn.apply_eth_relic(eth_equipped, false)
	var kind := str(ev.get("kind", ""))
	if pawn != null and pawn.has_method("pulse_eth_companion") and (kind == "awakened" or kind == "upgraded" or kind == "equipped"):
		pawn.pulse_eth_companion()
	wallet_nft_synced.emit(ev)
	wallet_changed.emit()


func _srv_sync_wallet_friends(wallet: String, p_friends_claim: String = "") -> void:
	if autotest or not is_server:
		return
	var owner := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(owner):
		return
	_srv_reload_wallet_links()
	var claim_str := p_friends_claim.strip_edges()
	if not claim_str.is_empty() and not _auth_secret.is_empty():
		var verified := WalletFriendsClaim.verify(claim_str, _auth_secret, owner)
		if bool(verified.get("ok", false)):
			_wallet_links = WalletFriendsClaim.merge_links(
				_wallet_links,
				owner,
				verified.get("friends", []),
				verified.get("blocks", [])
			)
			_srv_save_wallet_links()
	var wallets_to_load: Array = [owner]
	for fw in WalletFriendsClaim.linked_friend_wallets(_wallet_links, owner):
		var s := str(fw)
		if not wallets_to_load.has(s):
			wallets_to_load.append(s)
	for bw in WalletFriendsClaim.blocked_wallets(_wallet_links, owner):
		var s := str(bw)
		if not wallets_to_load.has(s):
			wallets_to_load.append(s)
	if wallets_to_load.size() <= 1:
		return
	var rosters := {}
	for w in wallets_to_load:
		rosters[str(w)] = _srv_load_account_roster(str(w), true)
	_srv_reload_friends()
	var seeded := WalletFriendsClaim.seed_links_into_books(_friend_books, _wallet_links, rosters, owner)
	if bool(seeded.get("changed", false)):
		_friend_books = seeded["books"]
		_srv_save_friends()
		var affected: Array = seeded.get("affected_keys", [])
		if not affected.is_empty():
			_emit_keys(affected)


func _srv_reload_parties() -> void:
	var raw: Variant = _srv_load_section(SERVER_PARTIES_PATH, "parties", "data")
	if typeof(raw) == TYPE_BOOL:
		return
	_parties = PartyRules.sanitize(raw if typeof(raw) == TYPE_DICTIONARY else {})
	_voice_members_at = -1000


func _srv_save_parties() -> void:
	_voice_members_at = -1000
	if autotest:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("parties", "data", PartyRules.sanitize(_parties))
	cfg.save(SERVER_PARTIES_PATH)


func _srv_reload_presence() -> void:
	var raw: Variant = _srv_load_section(SERVER_PRESENCE_PATH, "presence", "data")
	if typeof(raw) == TYPE_BOOL:
		return
	_presence = raw if typeof(raw) == TYPE_DICTIONARY else {}


func _srv_save_presence() -> void:
	if autotest:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("presence", "data", _presence)
	cfg.save(SERVER_PRESENCE_PATH)


func _current_zone_info() -> Dictionary:
	if tower:
		return {"zone": "tower", "room": PartyRules.room_number(server_port)}
	if match_phase == "aguardando":
		return {"zone": "castle", "room": 0}
	return {"zone": "war", "room": 0}


func _srv_touch_presence() -> void:
	if autotest or not is_server:
		return
	_srv_reload_presence()
	var now := int(Time.get_unix_time_from_system())
	var zone_info := _current_zone_info()
	var keep := {}
	for k in _presence.keys():
		var row: Variant = _presence[k]
		if typeof(row) != TYPE_DICTIONARY:
			continue
		if now - int((row as Dictionary).get("seen_at", 0)) <= FriendRules.PRESENCE_TTL:
			keep[str(k)] = row
	for pid in players.keys():
		var info: Dictionary = players[pid]
		var mkey := _guild_member_key(int(pid))
		keep[mkey] = {
			"name": str(info.get("name", "")),
			"nation": str(info.get("faction", "aethor")),
			"class": str(info.get("class", "paladin")),
			"port": server_port,
			"zone": str(zone_info.get("zone", "castle")),
			"room": int(zone_info.get("room", 0)),
			"seen_at": now,
		}
	_presence = keep
	_srv_save_presence()


func _srv_drop_presence(mkey: String) -> void:
	if autotest or mkey.is_empty():
		return
	_srv_reload_presence()
	if _presence.has(mkey):
		_presence.erase(mkey)
		_srv_save_presence()


func _peer_for_key(mkey: String) -> int:
	if mkey.is_empty():
		return 0
	for pid in players.keys():
		if _guild_member_key(int(pid)) == mkey:
			return int(pid)
	return 0


func _online_meta() -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	var out := {}
	for k in _presence.keys():
		var row: Variant = _presence[k]
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		if now - int(d.get("seen_at", 0)) <= FriendRules.PRESENCE_TTL:
			out[str(k)] = {
				"zone": str(d.get("zone", "castle")),
				"room": int(d.get("room", 0)),
				"port": int(d.get("port", PORT)),
				"name": str(d.get("name", "")),
				"nation": str(d.get("nation", "aethor")),
				"class": str(d.get("class", "paladin")),
			}
	var zone_info := _current_zone_info()
	for pid in players.keys():
		var info: Dictionary = players[pid]
		var mkey := _guild_member_key(int(pid))
		out[mkey] = {
			"zone": str(zone_info.get("zone", "castle")),
			"room": int(zone_info.get("room", 0)),
			"port": server_port,
			"name": str(info.get("name", "")),
			"nation": str(info.get("faction", "aethor")),
			"class": str(info.get("class", "paladin")),
		}
	return out


func _online_keys() -> Dictionary:
	return _online_meta()


func _social_rows(entries: Dictionary, online_meta: Dictionary) -> Array:
	var rows: Array = []
	for k in entries.keys():
		if typeof(entries[k]) != TYPE_DICTIONARY:
			continue
		var key := str(k)
		var row: Dictionary = (entries[k] as Dictionary).duplicate(true)
		var meta: Dictionary = online_meta.get(key, {}) if online_meta.has(key) else {}
		row["online"] = not meta.is_empty()
		row["zone"] = str(meta.get("zone", "")) if not meta.is_empty() else ""
		row["room"] = int(meta.get("room", 0)) if not meta.is_empty() else 0
		rows.append(row)
	rows.sort_custom(func(a, b):
		var oa := 0 if bool(a.get("online", false)) else 1
		var ob := 0 if bool(b.get("online", false)) else 1
		if oa != ob:
			return oa < ob
		return str(a.get("name", "")).nocasecmp_to(str(b.get("name", ""))) < 0
	)
	return rows


func _srv_character_index() -> Array:
	var out: Array = []
	var seen := {}
	var cfg := ConfigFile.new()
	if cfg.load(SERVER_ROSTER_PATH) == OK:
		for section in cfg.get_sections():
			var slots: Array = CharacterRosterRules.sanitize_roster(cfg.get_value(section, "slots", []))
			for slot in slots:
				if typeof(slot) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = slot
				var key := "%s:%s" % [str(section), str(d.get("id", ""))]
				if key.ends_with(":") or seen.has(key):
					continue
				seen[key] = true
				out.append({
					"key": key,
					"name": str(d.get("name", "")),
					"nation": str(d.get("faction", "aethor")),
					"class": str(d.get("class", "paladin")),
				})
	for pid in players.keys():
		var mkey := _guild_member_key(int(pid))
		if seen.has(mkey):
			continue
		var info: Dictionary = players[pid]
		seen[mkey] = true
		out.append({
			"key": mkey,
			"name": str(info.get("name", "")),
			"nation": str(info.get("faction", "aethor")),
			"class": str(info.get("class", "paladin")),
		})
	return out


func _social_snapshot(peer_id: int) -> Dictionary:
	var mkey := _guild_member_key(peer_id)
	var online := _online_meta()
	var book: Dictionary = _friend_books.get(mkey, {})
	var friends: Dictionary = book.get("friends", {}) if typeof(book.get("friends", {})) == TYPE_DICTIONARY else {}
	var incoming: Dictionary = book.get("incoming", {}) if typeof(book.get("incoming", {})) == TYPE_DICTIONARY else {}
	var outgoing: Dictionary = book.get("outgoing", {}) if typeof(book.get("outgoing", {})) == TYPE_DICTIONARY else {}
	var blocked: Dictionary = book.get("blocked", {}) if typeof(book.get("blocked", {})) == TYPE_DICTIONARY else {}
	var blocked_by: Array = []
	for other_k in _friend_books.keys():
		if str(other_k) == mkey:
			continue
		if FriendRules.is_blocked(_friend_books, str(other_k), mkey):
			blocked_by.append(str(other_k))
	blocked_by.sort()
	var party := {}
	var pid := PartyRules.find_member_party_id(_parties, mkey)
	if not pid.is_empty() and _parties.has(pid):
		var src: Dictionary = _parties[pid]
		var members: Dictionary = src.get("members", {})
		party = {
			"id": pid,
			"leader_key": str(src.get("leader_key", "")),
			"my_key": mkey,
			"room_port": int(src.get("room_port", 0)),
			"members": _social_rows(members, online),
		}
	var invites: Array = []
	for ipid in _parties.keys():
		var src: Dictionary = _parties[ipid]
		var pending: Dictionary = src.get("invites", {})
		if not pending.has(mkey) or typeof(pending[mkey]) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = pending[mkey]
		var from_key := str(row.get("from_key", ""))
		var from_name := from_key
		var members: Dictionary = src.get("members", {})
		if members.has(from_key) and typeof(members[from_key]) == TYPE_DICTIONARY:
			from_name = str((members[from_key] as Dictionary).get("name", from_key))
		invites.append({"party_id": str(ipid), "from_key": from_key, "from_name": from_name})
	return {
		"my_key": mkey,
		"friends": _social_rows(friends, online),
		"incoming": _social_rows(incoming, online),
		"outgoing": _social_rows(outgoing, online),
		"blocked": _social_rows(blocked, online),
		"blocked_by": blocked_by,
		"party": party,
		"party_invites": invites,
	}


func _emit_social(peer_id: int) -> void:
	if not is_peer_live(peer_id):
		return
	var snap := _social_snapshot(peer_id)
	_social_snap_hash[peer_id] = var_to_str(snap).hash()
	sync_social_rpc.rpc_id(peer_id, snap)


func _emit_social_if_changed(peer_id: int) -> void:
	if not is_peer_live(peer_id):
		return
	var snap := _social_snapshot(peer_id)
	var h := var_to_str(snap).hash()
	if int(_social_snap_hash.get(peer_id, 0)) == h:
		return
	_social_snap_hash[peer_id] = h
	sync_social_rpc.rpc_id(peer_id, snap)


func _push_social_to_peer(peer_id: int) -> void:
	_srv_reload_friends()
	_srv_reload_parties()
	_srv_reload_presence()
	_emit_social(peer_id)


func _emit_keys(keys: Array) -> void:
	_srv_reload_friends()
	_srv_reload_parties()
	_srv_reload_presence()
	for pid in players.keys():
		if keys.has(_guild_member_key(int(pid))):
			_emit_social(int(pid))


func _social_say(peer_id: int, code: String) -> void:
	if code.is_empty() or not is_peer_live(peer_id):
		return
	sync_social_feedback.rpc_id(peer_id, code)


func _commit_friends(res: Dictionary, sender: int, other_key: String, ok_code: String, other_code: String) -> void:
	if not bool(res.get("ok", false)):
		_social_say(sender, str(res.get("error", "friend_unknown")))
		return
	_friend_books = res.get("books", {})
	_srv_save_friends()
	_emit_keys([_guild_member_key(sender), other_key])
	_social_say(sender, ok_code)
	if other_code.is_empty():
		return
	var other := _peer_for_key(other_key)
	if other > 0 and other != sender:
		_social_say(other, other_code)


func _commit_parties(res: Dictionary, sender: int, extra_key: String, ok_code: String, other_code: String) -> void:
	if not bool(res.get("ok", false)):
		_social_say(sender, str(res.get("error", "no_party")))
		return
	_parties = res.get("parties", {})
	_srv_save_parties()
	var keys: Array = [_guild_member_key(sender)]
	var pid := PartyRules.find_member_party_id(_parties, _guild_member_key(sender))
	if not pid.is_empty():
		var members: Dictionary = (_parties[pid] as Dictionary).get("members", {})
		for mk in members.keys():
			keys.append(str(mk))
		var invites: Dictionary = (_parties[pid] as Dictionary).get("invites", {})
		for mk in invites.keys():
			keys.append(str(mk))
	if not extra_key.is_empty():
		keys.append(extra_key)
	_emit_keys(keys)
	_social_say(sender, ok_code)
	if other_code.is_empty() or extra_key.is_empty():
		return
	var other := _peer_for_key(extra_key)
	if other > 0 and other != sender:
		_social_say(other, other_code)


@rpc("authority", "call_remote", "reliable")
func sync_social_rpc(snap: Dictionary) -> void:
	var prev_port := int(my_party.get("room_port", 0))
	var prev_friend_keys := {}
	for row in my_friends:
		if typeof(row) == TYPE_DICTIONARY:
			prev_friend_keys[str((row as Dictionary).get("key", ""))] = true
	var prev_in_keys := {}
	for row in my_friend_incoming:
		if typeof(row) == TYPE_DICTIONARY:
			prev_in_keys[str((row as Dictionary).get("key", ""))] = true
	var prev_party_invs := {}
	for row in my_party_invites:
		if typeof(row) == TYPE_DICTIONARY:
			prev_party_invs[str((row as Dictionary).get("party_id", ""))] = true

	my_social_key = str(snap.get("my_key", ""))
	my_friends = snap.get("friends", []) if typeof(snap.get("friends")) == TYPE_ARRAY else []
	my_friend_incoming = snap.get("incoming", []) if typeof(snap.get("incoming")) == TYPE_ARRAY else []
	my_friend_outgoing = snap.get("outgoing", []) if typeof(snap.get("outgoing")) == TYPE_ARRAY else []
	my_blocked = snap.get("blocked", []) if typeof(snap.get("blocked")) == TYPE_ARRAY else []
	my_blocked_by = snap.get("blocked_by", []) if typeof(snap.get("blocked_by")) == TYPE_ARRAY else []
	var party: Variant = snap.get("party", {})
	my_party = (party as Dictionary).duplicate(true) if typeof(party) == TYPE_DICTIONARY else {}
	my_party_invites = snap.get("party_invites", []) if typeof(snap.get("party_invites")) == TYPE_ARRAY else []
	_save_social_client_cache()
	social_changed.emit()

	var now := int(my_party.get("room_port", 0))
	if _social_synced_once:
		for row in my_friends:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = row
			var fk := str(d.get("key", ""))
			if not fk.is_empty() and not prev_friend_keys.has(fk) and FriendRules.is_wallet_origin(d):
				social_toast_received.emit("wallet_friend_joined", d.duplicate(true))
				chat_received.emit(
					"",
					"",
					Locale.line(lang, "toast_wallet_friend_chat") % [
						str(d.get("name", "?")),
						SkillData.display_name(str(d.get("class", "paladin"))),
						nation_name(str(d.get("nation", "aethor"))),
					],
					false
				)
		for row in my_friend_incoming:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = row
			var fk := str(d.get("key", ""))
			if not fk.is_empty() and not prev_in_keys.has(fk):
				social_toast_received.emit("friend_request", d.duplicate(true))
		for row in my_party_invites:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = row
			var pid := str(d.get("party_id", ""))
			if not pid.is_empty() and not prev_party_invs.has(pid):
				social_toast_received.emit("party_invite", d.duplicate(true))
	_social_synced_once = true

	if now > 0 and now != prev_port and not (tower and server_port == now):
		chat_received.emit("", "", Locale.line(lang, "party_tower_ready"), false)
		social_toast_received.emit("party_tower_ready", {"room_port": now, "room_number": PartyRules.room_number(now)})
	if _leader_follow_tower and not _social_switching and PartyRules.valid_port(now):
		_leader_follow_tower = false
		call_deferred("follow_reserved_tower")


@rpc("authority", "call_remote", "reliable")
func sync_social_feedback(code: String) -> void:
	if code != "party_reserved":
		_leader_follow_tower = false
	social_feedback.emit(code)


func request_friend(raw_name: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_friend_request.rpc_id(1, raw_name.strip_edges().substr(0, 16))


@rpc("any_peer", "call_remote", "reliable")
func server_friend_request(raw_name: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var found := FriendRules.resolve_name(_srv_character_index(), raw_name)
	if not bool(found.get("ok", false)):
		_social_say(sender, str(found.get("error", "friend_unknown")))
		return
	var target: Dictionary = found["profile"]
	var me: Dictionary = players[sender]
	var res := FriendRules.request(
		_friend_books,
		_guild_member_key(sender),
		str(target.get("key", "")),
		str(me.get("name", "Hero")),
		str(me.get("faction", "aethor")),
		str(me.get("class", "paladin")),
		str(target.get("name", "Hero")),
		str(target.get("nation", "aethor")),
		str(target.get("class", "paladin"))
	)
	_commit_friends(res, sender, str(target.get("key", "")), "friend_sent", "friend_request_in")


func request_friend_accept(from_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_friend_accept.rpc_id(1, from_key)


@rpc("any_peer", "call_remote", "reliable")
func server_friend_accept(from_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var me: Dictionary = players[sender]
	var res := FriendRules.accept(
		_friend_books,
		_guild_member_key(sender),
		from_key,
		str(me.get("name", "Hero")),
		str(me.get("faction", "aethor")),
		str(me.get("class", "paladin"))
	)
	_commit_friends(res, sender, from_key, "friend_accepted", "friend_accepted")


func request_friend_decline(from_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_friend_decline.rpc_id(1, from_key)


@rpc("any_peer", "call_remote", "reliable")
func server_friend_decline(from_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var res := FriendRules.decline(_friend_books, _guild_member_key(sender), from_key)
	_commit_friends(res, sender, from_key, "friend_declined", "")


func request_friend_cancel(to_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_friend_cancel.rpc_id(1, to_key)


@rpc("any_peer", "call_remote", "reliable")
func server_friend_cancel(to_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var res := FriendRules.cancel(_friend_books, _guild_member_key(sender), to_key)
	_commit_friends(res, sender, to_key, "friend_cancelled", "")


func request_friend_remove(other_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_friend_remove.rpc_id(1, other_key)


@rpc("any_peer", "call_remote", "reliable")
func server_friend_remove(other_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var res := FriendRules.remove(_friend_books, _guild_member_key(sender), other_key)
	_commit_friends(res, sender, other_key, "friend_removed", "friend_removed")


func request_block(raw_name_or_key: String, by_key: bool = false) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_block_player.rpc_id(1, raw_name_or_key.strip_edges().substr(0, 64), by_key)


@rpc("any_peer", "call_remote", "reliable")
func server_block_player(raw_target: String, by_key: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var target := {}
	if by_key:
		for row in _srv_character_index():
			if typeof(row) == TYPE_DICTIONARY and str((row as Dictionary).get("key", "")) == raw_target:
				target = row
				break
		if target.is_empty():
			var tp := _peer_for_key(raw_target)
			if tp > 0 and players.has(tp):
				var pinfo: Dictionary = players[tp]
				target = FriendRules.profile(raw_target, str(pinfo.get("name", "Hero")), str(pinfo.get("faction", "aethor")), str(pinfo.get("class", "paladin")))
	else:
		var found := FriendRules.resolve_name(_srv_character_index(), raw_target)
		if bool(found.get("ok", false)):
			target = found["profile"]
		else:
			_social_say(sender, str(found.get("error", "friend_unknown")))
			return
	if target.is_empty():
		_social_say(sender, "friend_unknown")
		return
	var tk := str(target.get("key", ""))
	var res := FriendRules.block(
		_friend_books,
		_guild_member_key(sender),
		tk,
		str(target.get("name", "Hero")),
		str(target.get("nation", "aethor")),
		str(target.get("class", "paladin"))
	)
	_commit_friends(res, sender, tk, "player_blocked", "")


func request_unblock(target_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_unblock_player.rpc_id(1, target_key.strip_edges().substr(0, 64))


@rpc("any_peer", "call_remote", "reliable")
func server_unblock_player(target_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	var res := FriendRules.unblock(_friend_books, _guild_member_key(sender), target_key)
	_commit_friends(res, sender, target_key, "player_unblocked", "")


func request_party_invite(raw_name: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_invite.rpc_id(1, raw_name.strip_edges().substr(0, 16))


@rpc("any_peer", "call_remote", "reliable")
func server_party_invite(raw_name: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	_srv_reload_friends()
	var found := FriendRules.resolve_name(_srv_character_index(), raw_name)
	if not bool(found.get("ok", false)):
		_social_say(sender, str(found.get("error", "friend_unknown")))
		return
	var target: Dictionary = found["profile"]
	if FriendRules.either_blocked(_friend_books, _guild_member_key(sender), str(target.get("key", ""))):
		_social_say(sender, "friend_blocked")
		return
	var me: Dictionary = players[sender]
	var res := PartyRules.invite(
		_parties,
		_guild_member_key(sender),
		str(me.get("name", "Hero")),
		str(me.get("faction", "aethor")),
		str(me.get("class", "paladin")),
		str(target.get("key", "")),
		str(target.get("name", "Hero")),
		str(target.get("nation", "aethor")),
		str(target.get("class", "paladin")),
		int(Time.get_unix_time_from_system()),
		tower and tower_pvp
	)
	_commit_parties(res, sender, str(target.get("key", "")), "party_invited", "party_invite_in")


func request_party_accept(party_id: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_accept.rpc_id(1, party_id)


@rpc("any_peer", "call_remote", "reliable")
func server_party_accept(party_id: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var me: Dictionary = players[sender]
	var res := PartyRules.accept(
		_parties,
		_guild_member_key(sender),
		party_id,
		str(me.get("name", "Hero")),
		str(me.get("faction", "aethor")),
		str(me.get("class", "paladin")),
		int(Time.get_unix_time_from_system()),
		tower and tower_pvp
	)
	_commit_parties(res, sender, "", "party_joined", "")


func request_party_decline(party_id: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_decline.rpc_id(1, party_id)


@rpc("any_peer", "call_remote", "reliable")
func server_party_decline(party_id: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var res := PartyRules.decline(_parties, _guild_member_key(sender), party_id)
	_commit_parties(res, sender, "", "friend_declined", "")


func request_party_kick(target_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_kick.rpc_id(1, target_key)


@rpc("any_peer", "call_remote", "reliable")
func server_party_kick(target_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var res := PartyRules.kick(_parties, _guild_member_key(sender), target_key)
	_commit_parties(res, sender, target_key, "party_kicked", "party_kicked")


func request_party_promote(target_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_promote.rpc_id(1, target_key)


@rpc("any_peer", "call_remote", "reliable")
func server_party_promote(target_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var res := PartyRules.promote(_parties, _guild_member_key(sender), target_key)
	_commit_parties(res, sender, target_key, "party_promoted", "party_promoted_you")


func request_party_disband() -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_disband.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_party_disband() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var res := PartyRules.disband(_parties, _guild_member_key(sender))
	if not bool(res.get("ok", false)):
		_social_say(sender, str(res.get("error", "no_permission")))
		return
	_parties = res.get("parties", {})
	_srv_save_parties()
	var former: Array = res.get("former_members", [])
	_emit_keys(former)
	for mk in former:
		var p := _peer_for_key(str(mk))
		if p > 0:
			_social_say(p, "party_disbanded")


func request_party_leave() -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	server_party_leave.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_party_leave() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_parties()
	var mkey := _guild_member_key(sender)
	var before := PartyRules.find_member_party_id(_parties, mkey)
	var member_keys: Array = []
	if not before.is_empty() and _parties.has(before):
		var members: Dictionary = (_parties[before] as Dictionary).get("members", {})
		for mk in members.keys():
			member_keys.append(str(mk))
	var res := PartyRules.leave(_parties, mkey)
	if not bool(res.get("ok", false)):
		_social_say(sender, str(res.get("error", "no_party")))
		return
	_parties = res.get("parties", {})
	_srv_save_parties()
	_emit_keys(member_keys)
	_social_say(sender, "party_left")


func request_party_enter_tower(pvp: bool = false) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	if tower or match_phase != "aguardando":
		social_feedback.emit("party_war_block")
		return
	_leader_follow_tower = true
	server_party_reserve.rpc_id(1, pvp)


@rpc("any_peer", "call_remote", "reliable")
func server_party_reserve(pvp: bool = false) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if tower or match_phase != "aguardando":
		_social_say(sender, "party_war_block")
		return
	_srv_reload_parties()
	var res := PartyRules.reserve_room(_parties, _guild_member_key(sender), TowerData.port_for_mode(pvp))
	_commit_parties(res, sender, "", "party_reserved", "")


func send_party_chat(text: String) -> void:
	var clean := text.strip_edges().substr(0, 200)
	if clean.is_empty():
		return
	if preview:
		if not my_party.is_empty():
			party_chat_received.emit(my_name, clean)
		return
	if is_client_connected():
		submit_party_chat.rpc_id(1, clean)


@rpc("any_peer", "call_remote", "reliable")
func submit_party_chat(text: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var clean := text.strip_edges().substr(0, 200)
	if clean.is_empty() or not _chat_allowed(sender, clean):
		return
	_srv_reload_parties()
	var pid := PartyRules.find_member_party_id(_parties, _guild_member_key(sender))
	if pid.is_empty():
		return
	var sname := str((players[sender] as Dictionary).get("name", ""))
	var sender_key := _guild_member_key(sender)
	for peer in live_peers():
		if PartyRules.find_member_party_id(_parties, _guild_member_key(peer)) == pid:
			if int(peer) != sender and FriendRules.is_blocked(_friend_books, _guild_member_key(int(peer)), sender_key):
				continue
			receive_party_chat.rpc_id(peer, sname, clean)


@rpc("authority", "call_remote", "reliable")
func receive_party_chat(sender_name: String, text: String) -> void:
	party_chat_received.emit(sender_name, text)


func send_whisper(rest: String) -> void:
	var clean := rest.strip_edges().substr(0, 220)
	if clean.is_empty():
		return
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	submit_whisper.rpc_id(1, clean)


func send_reply_whisper(text: String) -> void:
	var msg := text.strip_edges().substr(0, 200)
	if msg.is_empty():
		return
	if last_whisper_name.strip_edges().is_empty():
		social_feedback.emit("whisper_no_reply")
		return
	send_whisper("%s %s" % [last_whisper_name, msg])


@rpc("any_peer", "call_remote", "reliable")
func submit_whisper(rest: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_srv_reload_friends()
	_srv_reload_presence()
	var mkey := _guild_member_key(sender)
	var online_meta := _online_meta()
	var seen := {}
	var rows: Array = []
	# Match against all online players first (open DM across Castle, War, and Tower)
	for ok in online_meta.keys():
		var key := str(ok)
		if key == mkey or seen.has(key):
			continue
		var meta: Dictionary = online_meta[key]
		seen[key] = true
		rows.append({"key": key, "name": str(meta.get("name", ""))})
	# Include offline friends too so whispers to offline friends return friend_offline clearly
	var book: Dictionary = _friend_books.get(mkey, {})
	var friends: Dictionary = book.get("friends", {}) if typeof(book.get("friends", {})) == TYPE_DICTIONARY else {}
	for fk in friends.keys():
		var key := str(fk)
		if key == mkey or seen.has(key) or typeof(friends[fk]) != TYPE_DICTIONARY:
			continue
		seen[key] = true
		rows.append(friends[fk])
	var split := FriendRules.split_whisper(rest, rows)
	if not bool(split.get("ok", false)):
		_social_say(sender, str(split.get("error", "friend_unknown")))
		return
	var target_key := str(split.get("key", ""))
	if FriendRules.either_blocked(_friend_books, mkey, target_key):
		_social_say(sender, "friend_blocked")
		return
	var target_peer := _peer_for_key(target_key)
	var is_local_online := target_peer > 0 and is_peer_live(target_peer)
	if not is_local_online and not online_meta.has(target_key):
		_social_say(sender, "friend_offline")
		return
	var message := str(split.get("message", ""))
	var target_name := str(split.get("name", ""))
	var sender_name := str((players[sender] as Dictionary).get("name", ""))
	if is_peer_live(sender):
		receive_whisper.rpc_id(sender, target_name, message, true)
	if is_local_online:
		receive_whisper.rpc_id(target_peer, sender_name, message, false)
		return
	_srv_queue_whisper(target_key, sender_name, message)


@rpc("authority", "call_remote", "reliable")
func receive_whisper(who: String, text: String, outgoing: bool) -> void:
	if not outgoing and not who.strip_edges().is_empty():
		last_whisper_name = who.strip_edges()
	elif outgoing and last_whisper_name.is_empty() and not who.strip_edges().is_empty():
		last_whisper_name = who.strip_edges()
	whisper_received.emit(who, text, outgoing)


func _srv_queue_whisper(target_key: String, from_name: String, text: String) -> void:
	if autotest or target_key.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(SERVER_WHISPER_PATH)
	var rows: Array = []
	var raw: Variant = cfg.get_value("inbox", target_key, [])
	if typeof(raw) == TYPE_ARRAY:
		rows = raw
	rows.append({"from": from_name, "text": text.substr(0, 200)})
	if rows.size() > 20:
		rows = rows.slice(rows.size() - 20, rows.size())
	cfg.set_value("inbox", target_key, rows)
	cfg.save(SERVER_WHISPER_PATH)


func _srv_drain_whispers() -> void:
	if autotest or not (is_server and multiplayer.is_server()) or players.is_empty():
		return
	var cfg := ConfigFile.new()
	if cfg.load(SERVER_WHISPER_PATH) != OK:
		return
	var changed := false
	for pid in players.keys():
		var mkey := _guild_member_key(int(pid))
		if not cfg.has_section_key("inbox", mkey):
			continue
		var raw: Variant = cfg.get_value("inbox", mkey, [])
		cfg.erase_section_key("inbox", mkey)
		changed = true
		if typeof(raw) != TYPE_ARRAY or not is_peer_live(int(pid)):
			continue
		for row in raw:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			receive_whisper.rpc_id(int(pid), str((row as Dictionary).get("from", "")), str((row as Dictionary).get("text", "")), false)
	if changed:
		cfg.save(SERVER_WHISPER_PATH)


## ============================================================================
## Voice: live channels, 1:1 calls and voice notes.
## Audio is relayed by the server over the existing ENet peer, on its own
## transfer channels so it never queues behind gameplay traffic. The server
## decides who hears each frame (VoiceCallRules.recipients) and enforces
## blocks, deafen, rate limits and size caps. Nothing is stored.
## ============================================================================

signal voice_call_changed
signal voice_note_received(channel: String, who: String, duration: float, note_id: String, wave: String, outgoing: bool)
signal voice_speaking_changed(peer_id: int, speaking: bool)

const VOICE_FRAME_CHANNEL := 2
const VOICE_NOTE_CHANNEL := 3
const VOICE_MEMBER_TTL_MS := 250

var voice_peer: VoicePeer
var voice_notes_ready := false
var voice_ui_ready := false
## Client call state: "" idle, "out" ringing them, "in" they ring me, "active".
var voice_call_state := ""
var voice_call_peer := 0
var voice_call_name := ""

var _voice_party := {}  # server: peer -> true while in party voice
var _voice_deaf := {}  # server: peer -> true while deafened
var _voice_call := {}  # server: peer -> partner peer (active 1:1 call)
var _voice_ring := {}  # server: callee peer -> {"from": peer, "until": ms}
var _voice_limit := VoiceCallRules.RateLimiter.new(VoiceCallRules.FRAME_BURST, VoiceCallRules.FRAME_RATE)
var _voice_note_last := {}
var _voice_note_seq := 0
var _voice_members := {}
var _voice_members_at := -1000
var _voice_note_channel := "dm"
var _voice_note_target := ""
var _voice_note_blob := PackedByteArray()
## Party id the player explicitly left voice for (cleared when leaving/switching party).
var _voice_party_opted_out_id := ""


func _voice_setup() -> void:
	voice_peer = VoicePeer.new()
	voice_peer.name = "VoicePeer"
	add_child(voice_peer)
	voice_peer.frame_ready.connect(_on_voice_frame_ready)
	voice_peer.note_recorded.connect(_on_voice_note_recorded)
	voice_peer.speaking_changed.connect(func(pid: int, on: bool) -> void: voice_speaking_changed.emit(pid, on))
	voice_peer.transmit_changed.connect(func(on: bool) -> void: voice_speaking_changed.emit(multiplayer.get_unique_id(), on))
	social_changed.connect(_voice_on_social_changed)
	voice_notes_ready = true
	voice_ui_ready = true
	voice_apply_settings()


func voice_apply_settings() -> void:
	if voice_peer == null:
		return
	voice_peer.master_volume = clampf(float(settings.get("voice_volume", 0.9)), 0.0, 2.0)
	voice_peer.sensitivity = clampf(float(settings.get("voice_sensitivity", 1.0)), 0.25, 4.0)
	var dev := str(settings.get("voice_input", ""))
	if not dev.is_empty() and dev != AudioServer.input_device and dev in AudioServer.get_input_device_list():
		voice_peer.set_input_device(dev)


func voice_ui_flags() -> Dictionary:
	var party_on := voice_peer != null and voice_peer.party_voice
	return VoiceCallRules.ui_flags(party_on, voice_call_state == "active", voice_peer != null and voice_peer.open_mic, voice_peer != null and voice_peer.muted)


func voice_in_war() -> bool:
	if mmorpg or c_server_mmorpg:
		# The server routes by each sender's zone; a client is at war in the War zone.
		return (not is_server) and my_zone_id == ZoneRules.ZONE_WAR
	return not tower and match_phase == "em_jogo"


func voice_pawn(peer_id: int) -> Node3D:
	return _pawn_node(peer_id)


func voice_distance_to(peer_id: int) -> float:
	var mine := _pawn_node(multiplayer.get_unique_id()) if multiplayer.multiplayer_peer != null else null
	var other := _pawn_node(peer_id)
	if mine == null or other == null:
		return VoiceCallRules.PROX_RADIUS * 0.5
	return mine.global_position.distance_to(other.global_position)


func voice_player_name(peer_id: int) -> String:
	return str((players.get(peer_id, {}) as Dictionary).get("name", ""))


# --- client API -------------------------------------------------------------

func _voice_open_mic_pref() -> bool:
	return bool(settings.get("voice_open_mic", true))


func join_party_voice() -> void:
	var res := VoiceCallRules.can_join_party_voice(not my_party.is_empty())
	if not bool(res.get("ok", false)):
		social_feedback.emit(str(res.get("error", "voice_need_party")))
		return
	# Never let an active 1:1 call hijack group voice when joining party voice.
	if voice_call_state != "":
		voice_hangup()
	_voice_party_opted_out_id = ""
	if voice_peer != null:
		voice_peer.set_party_voice(true)
		voice_peer.set_open_mic(_voice_open_mic_pref())
	if is_client_connected():
		voice_set_party.rpc_id(1, true)


## Leave party voice and hang up. The mic closes.
func leave_voice() -> void:
	if not my_party.is_empty():
		_voice_party_opted_out_id = str(my_party.get("id", ""))
	if voice_call_state != "":
		voice_hangup()
	if voice_peer != null:
		voice_peer.set_party_voice(false)
		voice_peer.set_open_mic(false)
	if is_client_connected():
		voice_set_party.rpc_id(1, false)


func toggle_voice_open_mic() -> void:
	if voice_peer != null:
		var next := not voice_peer.open_mic
		voice_peer.set_open_mic(next)
		settings["voice_open_mic"] = next
		SettingsStore.save_settings(settings)
		settings_changed.emit()


func voice_toggle_mute() -> void:
	if voice_peer != null:
		voice_peer.set_muted(not voice_peer.muted)


func voice_toggle_deafen() -> void:
	if voice_peer == null:
		return
	voice_peer.set_deafened(not voice_peer.deafened)
	if is_client_connected():
		voice_set_deaf.rpc_id(1, voice_peer.deafened)


func start_direct_voice(friend_key: String) -> void:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return
	voice_call_invite.rpc_id(1, friend_key)


func voice_answer(accept: bool) -> void:
	if is_client_connected() and voice_call_state == "in":
		voice_call_answer.rpc_id(1, accept)


func voice_hangup() -> void:
	if is_client_connected() and voice_call_state != "":
		voice_call_hangup.rpc_id(1)
	_voice_set_call("", 0, "")


func voice_note_begin(channel: String, target_name: String) -> bool:
	if preview or not is_client_connected():
		social_feedback.emit("party_preview")
		return false
	if channel == "party" and my_party.is_empty():
		social_feedback.emit("voice_need_party")
		return false
	if channel == "dm" and target_name.strip_edges().is_empty():
		social_feedback.emit("voice_note_no_target")
		return false
	_voice_note_channel = channel
	_voice_note_target = target_name.strip_edges()
	return voice_peer.start_note()


func voice_note_end(send: bool) -> void:
	if voice_peer != null:
		voice_peer.stop_note(send)


func _on_voice_note_recorded(blob: PackedByteArray, duration: float, wave: String) -> void:
	var check := VoiceNoteRules.can_send(_voice_note_channel, duration, blob.size())
	if not bool(check.get("ok", false)):
		social_feedback.emit(str(check.get("error", "voice_note_payload")))
		return
	if not is_client_connected():
		return
	_voice_note_blob = blob
	voice_note_up.rpc_id(1, _voice_note_channel, _voice_note_target, duration, wave, blob)


func _on_voice_frame_ready(kind: int, seq: int, data: PackedByteArray) -> void:
	if is_client_connected():
		voice_frame_up.rpc_id(1, kind, seq, data)


func _voice_on_social_changed() -> void:
	if voice_peer == null:
		return
	if my_party.is_empty():
		_voice_party_opted_out_id = ""
		if voice_peer.party_voice:
			voice_peer.set_party_voice(false)
			if voice_call_state == "":
				voice_peer.set_open_mic(false)
			if is_client_connected():
				voice_set_party.rpc_id(1, false)
		return
	var party_id := str(my_party.get("id", ""))
	if not party_id.is_empty() and party_id != _voice_party_opted_out_id:
		if not voice_peer.party_voice:
			join_party_voice()
		elif is_client_connected():
			# Ensure the server still knows we are in party voice after syncs.
			voice_set_party.rpc_id(1, true)


func _voice_set_call(state: String, other: int, other_name: String) -> void:
	voice_call_state = state
	voice_call_peer = other if state == "active" else 0
	voice_call_name = other_name
	voice_call_changed.emit()


func _voice_reset_client() -> void:
	voice_call_state = ""
	voice_call_peer = 0
	voice_call_name = ""
	if voice_peer != null:
		voice_peer.reset()
	voice_call_changed.emit()


# --- server -----------------------------------------------------------------

func _voice_server_tick() -> void:
	if _voice_ring.is_empty():
		return
	var now := Time.get_ticks_msec()
	for callee in _voice_ring.keys():
		var ring: Dictionary = _voice_ring[callee]
		if now >= int(ring.get("until", 0)):
			_voice_ring.erase(callee)
			var caller := int(ring.get("from", 0))
			_voice_send_update(caller, "ended", 0, "", "voice_call_timeout")
			_voice_send_update(int(callee), "ended", 0, "", "")


func _voice_send_update(peer_id: int, state: String, other: int, other_name: String, code: String) -> void:
	if peer_id > 1 and is_peer_live(peer_id):
		voice_call_update.rpc_id(peer_id, state, other, other_name, code)


func _voice_peer_left(peer_id: int) -> void:
	_voice_party.erase(peer_id)
	_voice_deaf.erase(peer_id)
	_voice_note_last.erase(peer_id)
	_voice_limit.forget(peer_id)
	_voice_members_at = -1000
	_voice_end_peer_calls(peer_id, "voice_call_ended")


## Drop an active call, a ring they placed and a ring they received.
func _voice_end_peer_calls(peer_id: int, code: String) -> void:
	if _voice_call.has(peer_id):
		var partner := int(_voice_call[peer_id])
		_voice_call.erase(peer_id)
		_voice_call.erase(partner)
		_voice_send_update(partner, "ended", 0, "", code)
	if _voice_ring.has(peer_id):
		var from := int((_voice_ring[peer_id] as Dictionary).get("from", 0))
		_voice_ring.erase(peer_id)
		_voice_send_update(from, "ended", 0, "", "voice_call_declined")
	for callee in _voice_ring.keys():
		if int((_voice_ring[callee] as Dictionary).get("from", 0)) == peer_id:
			_voice_ring.erase(callee)
			_voice_send_update(int(callee), "ended", 0, "", "voice_call_missed")
	_voice_members_at = -1000


func _voice_member_rows() -> Array:
	var now := Time.get_ticks_msec()
	if now - _voice_members_at <= VOICE_MEMBER_TTL_MS and not _voice_members.is_empty():
		return _voice_members.values()
	_voice_members.clear()
	var aw_voice: Dictionary = _castle_war.get("active_war", {})
	for pid in live_peers():
		var info: Dictionary = players.get(pid, {})
		var pawn := _pawn_node(pid)
		var key := _guild_member_key(pid)
		var in_voice := _voice_party.has(pid)
		_voice_members[pid] = {
			"id": pid,
			"key": key,
			"nation": str(info.get("faction", "")),
			"voice_party": in_voice,
			"party_id": PartyRules.find_member_party_id(_parties, key) if in_voice else "",
			"call_peer": int(_voice_call.get(pid, 0)),
			"deaf": _voice_deaf.has(pid),
			"war_muted": CastleWarRules.is_voice_muted(aw_voice, key),
			"pos": pawn.global_position if pawn != null else Vector3.ZERO,
			"zone": player_zone(pid) if mmorpg else "",
		}
	_voice_members_at = now
	return _voice_members.values()


@rpc("any_peer", "call_remote", "reliable")
func voice_set_party(on: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_live(sender):
		return
	if on:
		_srv_reload_parties()
		if PartyRules.find_member_party_id(_parties, _guild_member_key(sender)).is_empty():
			_social_say(sender, "voice_need_party")
			return
		_voice_party[sender] = true
	else:
		_voice_party.erase(sender)
	_voice_members_at = -1000


@rpc("any_peer", "call_remote", "reliable")
func voice_set_deaf(on: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_live(sender):
		return
	if on:
		_voice_deaf[sender] = true
	else:
		_voice_deaf.erase(sender)
	_voice_members_at = -1000


@rpc("any_peer", "call_remote", "unreliable", VOICE_FRAME_CHANNEL)
func voice_frame_up(kind: int, seq: int, data: PackedByteArray) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if kind < 0 or kind > VoiceCallRules.KIND_NATION:
		return
	if data.size() <= VoiceCodec.HEADER_BYTES or data.size() > VoiceCallRules.MAX_FRAME_BYTES:
		return
	if not is_peer_live(sender):
		return
	if not _voice_limit.allow(sender, float(Time.get_ticks_msec()) / 1000.0):
		return
	var rows := _voice_member_rows()
	var me: Dictionary = _voice_members.get(sender, {})
	if me.is_empty():
		return
	var skey := str(me.get("key", ""))
	var heard := VoiceCallRules.recipients(kind, me, rows, voice_in_war())
	for rid in heard:
		if FriendRules.either_blocked(_friend_books, skey, str((_voice_members[rid] as Dictionary).get("key", ""))):
			continue
		voice_frame_down.rpc_id(rid, sender, kind, seq & 0xFFFF, data)


@rpc("authority", "call_remote", "unreliable", VOICE_FRAME_CHANNEL)
func voice_frame_down(from_peer: int, kind: int, seq: int, data: PackedByteArray) -> void:
	if voice_peer != null:
		voice_peer.receive_frame(from_peer, kind, seq, data, voice_player_name(from_peer))


@rpc("any_peer", "call_remote", "reliable")
func voice_call_invite(target_key: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_live(sender):
		return
	_srv_reload_friends()
	var skey := _guild_member_key(sender)
	var tkey := target_key.strip_edges()
	var target := _peer_for_key(tkey)
	var target_live := target > 0 and target != sender and is_peer_live(target)
	var caller_busy := _voice_call.has(sender) or _voice_ring.has(sender)
	for callee in _voice_ring.keys():
		if int((_voice_ring[callee] as Dictionary).get("from", 0)) == sender:
			caller_busy = true
	var target_busy := target_live and (_voice_call.has(target) or _voice_ring.has(target))
	var res := VoiceCallRules.can_ring(
		FriendRules.are_friends(_friend_books, skey, tkey),
		FriendRules.either_blocked(_friend_books, skey, tkey),
		target_live,
		caller_busy,
		target_busy
	)
	if not bool(res.get("ok", false)):
		_voice_send_update(sender, "ended", 0, "", str(res.get("error", "voice_target_busy")))
		return
	_voice_ring[target] = {"from": sender, "until": Time.get_ticks_msec() + int(VoiceCallRules.RING_SECONDS * 1000.0)}
	var sname := str((players[sender] as Dictionary).get("name", ""))
	var tname := str((players[target] as Dictionary).get("name", ""))
	_voice_send_update(sender, "out", target, tname, "")
	_voice_send_update(target, "in", sender, sname, "")


@rpc("any_peer", "call_remote", "reliable")
func voice_call_answer(accept: bool) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _voice_ring.has(sender):
		return
	var caller := int((_voice_ring[sender] as Dictionary).get("from", 0))
	_voice_ring.erase(sender)
	if not accept or not is_peer_live(caller):
		_voice_send_update(caller, "ended", 0, "", "voice_call_declined" if not accept else "friend_offline")
		_voice_send_update(sender, "ended", 0, "", "")
		return
	_voice_call[sender] = caller
	_voice_call[caller] = sender
	_voice_members_at = -1000
	_voice_send_update(caller, "active", sender, str((players[sender] as Dictionary).get("name", "")), "")
	_voice_send_update(sender, "active", caller, str((players[caller] as Dictionary).get("name", "")), "")


@rpc("any_peer", "call_remote", "reliable")
func voice_call_hangup() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	_voice_end_peer_calls(sender, "voice_call_ended")
	_voice_send_update(sender, "ended", 0, "", "")


@rpc("authority", "call_remote", "reliable")
func voice_call_update(state: String, other: int, other_name: String, code: String) -> void:
	if state == "in":
		_voice_set_call("in", other, other_name)
		social_toast_received.emit("voice_call", {"peer": other, "from_name": other_name})
		return
	if state == "ended":
		_voice_set_call("", 0, "")
		if voice_peer != null and not voice_peer.party_voice:
			voice_peer.set_open_mic(false)
	else:
		_voice_set_call(state, other, other_name)
		if state == "active":
			AudioDirector.play_ui("ui_confirm")
			if voice_peer != null:
				voice_peer.set_open_mic(_voice_open_mic_pref())
	if not code.is_empty():
		social_feedback.emit(code)


@rpc("any_peer", "call_remote", "reliable", VOICE_NOTE_CHANNEL)
func voice_note_up(channel: String, target_name: String, duration: float, wave: String, blob: PackedByteArray) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_live(sender):
		return
	var check := VoiceNoteRules.can_send(channel, duration, blob.size())
	if not bool(check.get("ok", false)):
		_social_say(sender, str(check.get("error", "voice_note_payload")))
		return
	var now := float(Time.get_ticks_msec()) / 1000.0
	if not VoiceNoteRules.gap_ok(float(_voice_note_last.get(sender, -99.0)), now):
		_social_say(sender, "voice_note_rate")
		return
	_voice_note_last[sender] = now
	_srv_reload_friends()
	var skey := _guild_member_key(sender)
	var sname := str((players[sender] as Dictionary).get("name", ""))
	var ch := str(check.get("channel", "dm"))
	var clean_wave := VoiceNoteRules.clean_wave(wave)
	var dur := clampf(duration, VoiceNoteRules.MIN_SECONDS, VoiceNoteRules.MAX_SECONDS)
	_voice_note_seq += 1
	var note_id := "n%d" % _voice_note_seq
	if ch == "party":
		_srv_reload_parties()
		var pid := PartyRules.find_member_party_id(_parties, skey)
		if pid.is_empty():
			_social_say(sender, "voice_need_party")
			return
		for peer in live_peers():
			if PartyRules.find_member_party_id(_parties, _guild_member_key(peer)) != pid:
				continue
			if peer == sender:
				voice_note_down.rpc_id(peer, note_id, ch, sname, dur, clean_wave, PackedByteArray(), true)
			elif not FriendRules.either_blocked(_friend_books, skey, _guild_member_key(peer)):
				voice_note_down.rpc_id(peer, note_id, ch, sname, dur, clean_wave, blob, false)
		return
	var target := 0
	var want := target_name.strip_edges().to_lower()
	for pid2 in live_peers():
		if pid2 != sender and str((players[pid2] as Dictionary).get("name", "")).to_lower() == want:
			target = pid2
			break
	if target == 0:
		_social_say(sender, "friend_offline")
		return
	var tkey := _guild_member_key(target)
	if FriendRules.either_blocked(_friend_books, skey, tkey):
		_social_say(sender, "friend_blocked")
		return
	if not FriendRules.are_friends(_friend_books, skey, tkey):
		_social_say(sender, "voice_need_friend")
		return
	var tname := str((players[target] as Dictionary).get("name", ""))
	voice_note_down.rpc_id(sender, note_id, ch, tname, dur, clean_wave, PackedByteArray(), true)
	voice_note_down.rpc_id(target, note_id, ch, sname, dur, clean_wave, blob, false)


@rpc("authority", "call_remote", "reliable", VOICE_NOTE_CHANNEL)
func voice_note_down(note_id: String, channel: String, who: String, duration: float, wave: String, blob: PackedByteArray, outgoing: bool) -> void:
	if voice_peer == null:
		return
	if outgoing:
		voice_peer.remember_note(note_id, _voice_note_blob)
	else:
		if blob.is_empty():
			return
		voice_peer.remember_note(note_id, blob)
		if channel == "dm" and not who.strip_edges().is_empty():
			last_whisper_name = who.strip_edges()
		AudioDirector.play_ui("ui_click")
	voice_note_received.emit(channel, who, duration, note_id, wave, outgoing)


## ============================================================================
## Unified MMORPG Server Systems (Progression, RPG Gear, Loot, NPC Quests, Zones)
## ============================================================================

func is_mmorpg_active() -> bool:
	return mmorpg or c_server_mmorpg


func player_level(peer_id: int) -> int:
	if is_server and not preview:
		return clampi(int(peer_level_state(peer_id)["level"]), 1, LevelRules.MAX_LEVEL)
	return clampi(my_level, 1, LevelRules.MAX_LEVEL)


func player_exp(peer_id: int) -> int:
	if is_server and not preview:
		return maxi(0, int(peer_level_state(peer_id)["exp"]))
	return maxi(0, my_exp)


func player_equipment(peer_id: int) -> Dictionary:
	if preview:
		return ItemRules.sanitize_equipment(my_equipment) if peer_id == 1 else ItemRules.empty_equipment()
	if is_server and multiplayer.is_server():
		if _wallets.has(peer_id):
			return ItemRules.sanitize_equipment((_wallets[peer_id] as Dictionary).get("equipment", {}))
		return ItemRules.empty_equipment()
	if peer_id == local_peer_id():
		return ItemRules.sanitize_equipment(my_equipment)
	return ItemRules.empty_equipment()


func player_zone(peer_id: int) -> String:
	if is_server and not preview:
		return ZoneRules.normalize_zone(str(_peer_zones.get(peer_id, ZoneRules.ZONE_CASTLE)))
	return ZoneRules.normalize_zone(my_zone_id)


func player_dungeon_pvp(peer_id: int) -> bool:
	if is_server and not preview:
		return bool(_peer_dungeon_pvp.get(peer_id, false))
	return my_dungeon_pvp


func player_dungeon_floor(peer_id: int) -> int:
	if is_server and not preview:
		return DungeonRules.clamp_floor(int(_peer_dungeon_floor.get(peer_id, 1)))
	return DungeonRules.clamp_floor(my_dungeon_floor)


func is_in_dungeon_zone() -> bool:
	return DungeonRules.is_dungeon_zone(my_zone_id)


func active_client_y() -> float:
	if DungeonRules.is_dungeon_zone(my_zone_id):
		return DungeonRules.band_y(my_zone_id, my_dungeon_pvp, my_dungeon_floor)
	return ZoneRules.zone_y(my_zone_id)


func toggle_dungeon_pvp_mode() -> void:
	my_dungeon_pvp = not my_dungeon_pvp
	dungeon_mode_changed.emit(my_dungeon_pvp)
	var msg := Locale.line(lang, "dungeon_warstone_pvp" if my_dungeon_pvp else "dungeon_warstone_pve")
	mmorpg_feedback.emit(msg)


func _send_mmorpg_feedback(peer_id: int, message: String) -> void:
	if message.is_empty():
		return
	if preview:
		mmorpg_feedback.emit(message)
		return
	if is_server and multiplayer.is_server() and is_peer_live(peer_id):
		mmorpg_feedback_rpc.rpc_id(peer_id, message)


@rpc("authority", "call_remote", "reliable")
func mmorpg_feedback_rpc(message: String) -> void:
	mmorpg_feedback.emit(message)


func _refresh_peer_pawn_growth(peer_id: int, heal_full: bool = false) -> void:
	var pawn := _pawn_by_id(peer_id)
	if pawn == null:
		return
	if pawn.has_method("apply_hero_growth"):
		pawn.apply_hero_growth(true)
	if heal_full and pawn.alive:
		pawn.state["hp"] = int(pawn.state.get("max_hp", 100))
		pawn.state["mp"] = float(pawn.state.get("max_mp", 60))
		if pawn.has_method("_sync_vitals"):
			pawn._sync_vitals(sim_clock)


func grant_character_exp(peer_id: int, amount: int, reason: String = "", buffed: bool = true) -> void:
	if amount <= 0:
		return
	var now_unix := int(Time.get_unix_time_from_system())
	if preview:
		var eff_xp := DailyRules.apply_buff(amount, xp_buff_until, now_unix) if buffed else amount
		var prev_lv := my_level
		var granted := LevelRules.grant(my_level, my_exp, eff_xp)
		my_level = int(granted["level"])
		my_exp = int(granted["exp"])
		tower_level = my_level
		tower_exp = my_exp
		var leveled := my_level > prev_lv
		_refresh_peer_pawn_growth(1, leveled)
		_save_active_to_local_roster()
		progression_changed.emit()
		if leveled:
			var notices := _unlock_notices(my_class, prev_lv, my_level)
			var sub := str(notices[0]) if not notices.is_empty() else "Atributos aumentados!"
			_emit_toast(1, "level_up", "Subiu para o Nível %d!" % my_level, sub)
			mmorpg_feedback.emit("Subiu para o Nivel %d!" % my_level)
			for line in notices:
				mmorpg_feedback.emit(str(line))
		return
	if not (is_server and multiplayer.is_server()) or not players.has(peer_id):
		return
	var w := _server_wallet(peer_id)
	var eff_xp := DailyRules.apply_buff(amount, int(w.get("xp_buff_until", 0)), now_unix) if buffed else amount
	var cur_lv := player_level(peer_id)
	var cur_xp := player_exp(peer_id)
	var granted := LevelRules.grant(cur_lv, cur_xp, eff_xp)
	var new_lv := int(granted["level"])
	var new_xp := int(granted["exp"])
	_peer_levels[peer_id] = {"level": new_lv, "exp": new_xp}
	players[peer_id]["level"] = new_lv
	var leveled := new_lv > cur_lv
	if leveled:
		_refresh_peer_pawn_growth(peer_id, true)
		_sync_players()
		_srv_persist_peer_character(peer_id, true)
		var cls_lv := str((players[peer_id] as Dictionary).get("class", "paladin"))
		var notices := _unlock_notices(cls_lv, cur_lv, new_lv)
		var sub := str(notices[0]) if not notices.is_empty() else "Atributos aumentados!"
		_emit_toast(peer_id, "level_up", "Subiu para o Nível %d!" % new_lv, sub)
		_send_mmorpg_feedback(peer_id, "Subiu para o Nivel %d!" % new_lv)
		for line in notices:
			_send_mmorpg_feedback(peer_id, str(line))
	else:
		_srv_persist_peer_character(peer_id, false)
	_push_wallet(peer_id)
	if not reason.is_empty() and not leveled:
		_send_mmorpg_feedback(peer_id, "+%d EXP (%s)" % [eff_xp, reason])


## --- Equipment & Vendor Shop RPCs -------------------------------------------

## Phase 1 runs on the Ethereum Relic + Potions + Materials economy: no RPG gear.


func sell_material(mat_id: String, qty: int = 1) -> void:
	if ItemRules.is_quest_material(mat_id):
		mmorpg_feedback.emit("Itens de missão não podem ser vendidos.")
		return
	if preview:
		var have := int(my_materials.get(mat_id, 0))
		var take := clampi(qty, 1, have)
		if take <= 0 or not ItemRules.known_material(mat_id):
			return
		var left := have - take
		if left <= 0:
			my_materials.erase(mat_id)
		else:
			my_materials[mat_id] = left
		gold = mini(GOLD_CAP, gold + ItemRules.material_sell_price(mat_id) * take)
		_save_active_to_local_roster()
		wallet_changed.emit()
		return
	if is_client_connected():
		server_sell_material.rpc_id(1, mat_id, qty)


@rpc("any_peer", "call_remote", "reliable")
func server_sell_material(mat_id: String, qty: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or not ItemRules.known_material(mat_id) or ItemRules.is_quest_material(mat_id):
		return
	var w := _server_wallet(sender)
	var mats: Dictionary = w.get("materials", {})
	var have := int(mats.get(mat_id, 0))
	var take := clampi(qty, 1, have)
	if take <= 0:
		return
	if have == take:
		mats.erase(mat_id)
	else:
		mats[mat_id] = have - take
	w["materials"] = mats
	var gain := ItemRules.material_sell_price(mat_id) * take
	w["gold"] = mini(GOLD_CAP, int(w.get("gold", 0)) + gain)
	_push_wallet(sender)
	_srv_persist_peer_character(sender, false)
	_send_mmorpg_feedback(sender, "Vendido %dx %s (+%d Ouro)" % [take, ItemRules.material_name(mat_id), gain])


## --- Interactive NPC Quest Giver RPCs ---------------------------------------

func set_focused_npc_quest(qid: String) -> void:
	var clean := qid.strip_edges()
	if not clean.is_empty() and not QuestRules.NPC_CATALOG.has(clean):
		return
	if focused_npc_quest_id == clean:
		return
	focused_npc_quest_id = clean
	quests_changed.emit()


func _sync_npc_retroactive_local() -> Array:
	var has_rel := EthRelicRules.has_relic(eth_equipped) or eth_spares.size() > 0
	var sres := QuestRules.sync_retroactive_progress(my_npc_quests, my_learned_skills, has_rel, my_best_floor)
	if bool(sres["changed"]):
		my_npc_quests = sres["state"]
	return sres.get("newly_ready", [])


func _srv_sync_npc_retroactive(peer_id: int) -> Array:
	if not players.has(peer_id):
		return []
	var w := _server_wallet(peer_id)
	var has_rel := EthRelicRules.has_relic(w.get("eth_equipped", {})) or (w.get("eth_spares", []) as Array).size() > 0
	var bf := int(_peer_best_floor.get(peer_id, 0))
	var cur: Dictionary = _peer_npc_quests.get(peer_id, QuestRules.default_npc_state())
	var sres := QuestRules.sync_retroactive_progress(cur, pawn_learned_skills(peer_id), has_rel, bf)
	if bool(sres["changed"]):
		_peer_npc_quests[peer_id] = sres["state"]
	return sres.get("newly_ready", [])


func _record_npc_action_for(peer_id: int, action_kind: String, code: String = "") -> void:
	if preview:
		if peer_id != 1:
			return
		var ares := QuestRules.record_npc_action(my_npc_quests, action_kind, code)
		if bool(ares["changed"]):
			my_npc_quests = ares["state"]
			_save_active_to_local_roster()
			quests_changed.emit()
			for rqid in ares.get("newly_ready", []):
				var qt := QuestRules.quest_title(str(rqid), lang)
				_emit_toast(1, "quest_ready", "Missão Pronta!", qt)
		return
	if not (is_server and multiplayer.is_server()) or not players.has(peer_id):
		return
	var cur: Dictionary = _peer_npc_quests.get(peer_id, QuestRules.default_npc_state())
	var ares := QuestRules.record_npc_action(cur, action_kind, code)
	if not bool(ares["changed"]):
		return
	_peer_npc_quests[peer_id] = ares["state"]
	_push_wallet(peer_id)
	_srv_persist_peer_character(peer_id, false)
	for rqid in ares.get("newly_ready", []):
		var qt := str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary).get("title", str(rqid)))
		_send_mmorpg_feedback(peer_id, "Missão pronta para entrega: %s" % qt)
		_emit_toast(peer_id, "quest_ready", "Missão Pronta!", qt)


func _record_npc_floor_for(peer_id: int, zone_id: String, floor_num: int) -> void:
	if preview:
		if peer_id != 1:
			return
		var fres := QuestRules.record_npc_floor(my_npc_quests, zone_id, floor_num)
		if bool(fres["changed"]):
			my_npc_quests = fres["state"]
			_save_active_to_local_roster()
			quests_changed.emit()
			for rqid in fres.get("newly_ready", []):
				_emit_toast(1, "quest_ready", "Missão Pronta!", QuestRules.quest_title(str(rqid), lang))
		return
	if not (is_server and multiplayer.is_server()) or not players.has(peer_id):
		return
	var cur: Dictionary = _peer_npc_quests.get(peer_id, QuestRules.default_npc_state())
	var fres := QuestRules.record_npc_floor(cur, zone_id, floor_num)
	if not bool(fres["changed"]):
		return
	_peer_npc_quests[peer_id] = fres["state"]
	_push_wallet(peer_id)
	_srv_persist_peer_character(peer_id, false)
	for rqid in fres.get("newly_ready", []):
		var qt := str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary).get("title", str(rqid)))
		_send_mmorpg_feedback(peer_id, "Missão pronta para entrega: %s" % qt)
		_emit_toast(peer_id, "quest_ready", "Missão Pronta!", qt)


func notify_combat_skill_used(peer_id: int, slot: int = 1) -> void:
	_record_npc_action_for(peer_id, "use_skill", str(slot))


func accept_npc_quest(qid: String) -> void:
	if preview:
		var res := QuestRules.accept_npc_quest(my_npc_quests, qid, my_level)
		if bool(res["ok"]):
			my_npc_quests = res["state"]
			var retro_ready := _sync_npc_retroactive_local()
			_save_active_to_local_roster()
			quests_changed.emit()
			var title := QuestRules.quest_title(qid, lang)
			quest_feedback.emit("Missão aceita: %s" % title)
			_emit_toast(1, "quest_accept", "Nova Missão", title)
			for rqid in retro_ready:
				_emit_toast(1, "quest_ready", "Missão Pronta!", QuestRules.quest_title(str(rqid), lang))
		return
	if is_client_connected():
		server_accept_npc_quest.rpc_id(1, qid)


@rpc("any_peer", "call_remote", "reliable")
func server_accept_npc_quest(qid: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var cur: Dictionary = _peer_npc_quests.get(sender, QuestRules.default_npc_state())
	var res := QuestRules.accept_npc_quest(cur, qid, player_level(sender))
	if not bool(res["ok"]):
		_send_mmorpg_feedback(sender, "Missão indisponível (%s)." % str(res["error"]))
		return
	_peer_npc_quests[sender] = res["state"]
	var retro_ready := _srv_sync_npc_retroactive(sender)
	_push_wallet(sender)
	_srv_persist_peer_character(sender, false)
	var title := str((QuestRules.NPC_CATALOG[qid] as Dictionary)["title"])
	_send_mmorpg_feedback(sender, "Missão aceita: %s" % title)
	_emit_toast(sender, "quest_accept", "Nova Missão", title)
	for rqid in retro_ready:
		var qt := str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary).get("title", str(rqid)))
		_send_mmorpg_feedback(sender, "Missão pronta para entrega: %s" % qt)
		_emit_toast(sender, "quest_ready", "Missão Pronta!", qt)


func record_npc_interaction(npc_spec: Dictionary) -> void:
	var code := str(npc_spec.get("code", npc_spec.get("key", "")))
	if code.is_empty():
		return
	if preview:
		var changed := false
		var newly_ready: Array = []
		var is_own_trainer := SkillProgressionRules.trainer_teaches_class(code, my_class)
		if is_own_trainer:
			var r1 := QuestRules.record_npc_action(my_npc_quests, "visit_trainer", "own_trainer")
			if bool(r1["changed"]):
				my_npc_quests = r1["state"]
				changed = true
				newly_ready.append_array(r1.get("newly_ready", []))
		var r2 := QuestRules.record_npc_action(my_npc_quests, "visit_npc", code)
		if bool(r2["changed"]):
			my_npc_quests = r2["state"]
			changed = true
			newly_ready.append_array(r2.get("newly_ready", []))
		if code == "mestre_arena":
			var r3 := QuestRules.record_npc_action(my_npc_quests, "arena_action", "arena_board")
			if bool(r3["changed"]):
				my_npc_quests = r3["state"]
				changed = true
				newly_ready.append_array(r3.get("newly_ready", []))
		if changed:
			_save_active_to_local_roster()
			quests_changed.emit()
			for rqid in newly_ready:
				_emit_toast(1, "quest_ready", "Missão Pronta!", QuestRules.quest_title(str(rqid), lang))
		return
	if is_client_connected():
		server_record_npc_interaction.rpc_id(1, code)


@rpc("any_peer", "call_remote", "reliable")
func server_record_npc_interaction(npc_code: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender) or npc_code.is_empty():
		return
	var cls := str((players[sender] as Dictionary).get("class", "paladin"))
	var cur: Dictionary = _peer_npc_quests.get(sender, QuestRules.default_npc_state())
	var changed := false
	var newly_ready: Array = []
	if SkillProgressionRules.trainer_teaches_class(npc_code, cls):
		var r1 := QuestRules.record_npc_action(cur, "visit_trainer", "own_trainer")
		if bool(r1["changed"]):
			cur = r1["state"]
			changed = true
			newly_ready.append_array(r1.get("newly_ready", []))
	var r2 := QuestRules.record_npc_action(cur, "visit_npc", npc_code)
	if bool(r2["changed"]):
		cur = r2["state"]
		changed = true
		newly_ready.append_array(r2.get("newly_ready", []))
	if npc_code == "mestre_arena":
		var r3 := QuestRules.record_npc_action(cur, "arena_action", "arena_board")
		if bool(r3["changed"]):
			cur = r3["state"]
			changed = true
			newly_ready.append_array(r3.get("newly_ready", []))
	if changed:
		_peer_npc_quests[sender] = cur
		_push_wallet(sender)
		_srv_persist_peer_character(sender, false)
		for rqid in newly_ready:
			var t := str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary)["title"])
			_send_mmorpg_feedback(sender, "Missão pronta para entrega: %s" % t)
			_emit_toast(sender, "quest_ready", "Missão Pronta!", t)


func abandon_npc_quest(qid: String) -> void:
	if focused_npc_quest_id == qid:
		focused_npc_quest_id = ""
	if preview:
		var res := QuestRules.abandon_npc_quest(my_npc_quests, qid, my_materials)
		if bool(res["ok"]):
			my_npc_quests = res["state"]
			my_materials = res["materials"]
			_save_active_to_local_roster()
			wallet_changed.emit()
			quests_changed.emit()
		return
	if is_client_connected():
		server_abandon_npc_quest.rpc_id(1, qid)


@rpc("any_peer", "call_remote", "reliable")
func server_abandon_npc_quest(qid: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var cur: Dictionary = _peer_npc_quests.get(sender, QuestRules.default_npc_state())
	var res := QuestRules.abandon_npc_quest(cur, qid, w.get("materials", {}))
	if not bool(res["ok"]):
		return
	_peer_npc_quests[sender] = res["state"]
	w["materials"] = res["materials"]
	_push_wallet(sender)
	_srv_persist_peer_character(sender, false)


func turnin_npc_quest(qid: String) -> void:
	if focused_npc_quest_id == qid:
		focused_npc_quest_id = ""
	if preview:
		var res := QuestRules.turnin_npc_quest(my_npc_quests, qid, my_materials, my_class)
		if bool(res["ok"]):
			my_npc_quests = res["state"]
			my_materials = res["materials"]
			var rw: Dictionary = res["reward"]
			gold = mini(GOLD_CAP, gold + int(rw.get("gold", 0)))
			eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + int(rw.get("shards", 0)))
			var item_id := str(rw.get("item_id", ""))
			var granted_gear := ""
			if not item_id.is_empty() and my_inventory.size() < ItemRules.MAX_BAG_ITEMS:
				var it := ItemRules.make_item(item_id, str(rw.get("item_rarity", "uncommon")), "q_%s_%d" % [qid, Time.get_ticks_msec()])
				my_inventory.append(it)
				granted_gear = str((ItemRules.GEAR_CATALOG.get(item_id, {}) as Dictionary).get("name", item_id))
			grant_character_exp(1, int(rw.get("exp", 0)))
			_save_active_to_local_roster()
			wallet_changed.emit()
			quests_changed.emit()
			var rw_sub := "+%d EXP · +%d Ouro" % [int(rw["exp"]), int(rw["gold"])]
			if int(rw.get("shards", 0)) > 0:
				rw_sub += " · +%d ETH" % int(rw["shards"])
			if not granted_gear.is_empty():
				rw_sub += " · " + granted_gear
			quest_feedback.emit("Missão concluída! " + rw_sub)
			_emit_toast(1, "quest_complete", "Missão Concluída!", rw_sub)
		return
	if is_client_connected():
		server_turnin_npc_quest.rpc_id(1, qid)


@rpc("any_peer", "call_remote", "reliable")
func server_turnin_npc_quest(qid: String) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var w := _server_wallet(sender)
	var cls := str((players[sender] as Dictionary).get("class", "paladin"))
	var cur: Dictionary = _peer_npc_quests.get(sender, QuestRules.default_npc_state())
	var res := QuestRules.turnin_npc_quest(cur, qid, w.get("materials", {}), cls)
	if not bool(res["ok"]):
		_send_mmorpg_feedback(sender, "Objetivos da missão ainda incompletos.")
		return
	_peer_npc_quests[sender] = res["state"]
	w["materials"] = res["materials"]
	var rw: Dictionary = res["reward"]
	w["gold"] = mini(GOLD_CAP, int(w.get("gold", 0)) + int(rw.get("gold", 0)))
	w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w.get("eth_shards", 0)) + int(rw.get("shards", 0)))
	var item_id := str(rw.get("item_id", ""))
	var granted_gear := ""
	if not item_id.is_empty():
		var inv: Array = w.get("inventory", [])
		if inv.size() < ItemRules.MAX_BAG_ITEMS:
			var uid := "q_%s_%d_%d" % [qid, sender, int(Time.get_unix_time_from_system())]
			inv.append(ItemRules.make_item(item_id, str(rw.get("item_rarity", "uncommon")), uid))
			w["inventory"] = inv
			granted_gear = str((ItemRules.GEAR_CATALOG.get(item_id, {}) as Dictionary).get("name", item_id))
	grant_character_exp(sender, int(rw.get("exp", 0)), str((QuestRules.NPC_CATALOG[qid] as Dictionary)["title"]))
	_push_wallet(sender)
	_srv_persist_peer_character(sender, true)
	var rw_sub := "+%d EXP · +%d Ouro" % [int(rw["exp"]), int(rw["gold"])]
	if int(rw.get("shards", 0)) > 0:
		rw_sub += " · +%d ETH" % int(rw["shards"])
	if not granted_gear.is_empty():
		rw_sub += " · " + granted_gear
	_send_mmorpg_feedback(sender, "Missão concluída! " + rw_sub)
	_emit_toast(sender, "quest_complete", "Missão Concluída!", rw_sub)


## --- Server-Authoritative Ground Loot & Mob Kill Rewards --------------------

func on_mmorpg_mob_killed(mob_pawn: CharacterBody3D, killer_id: int, _killer_name: String) -> void:
	if mob_pawn == null:
		return
	var minfo: Dictionary = mob_pawn.info if typeof(mob_pawn.info) == TYPE_DICTIONARY else {}
	var creature_code := str(minfo.get("creature", "crypt_brute"))
	var mob_level := maxi(1, int(minfo.get("level", 1)))
	var is_boss := bool(minfo.get("boss", false))
	var zone_id := ZoneRules.normalize_zone(str(minfo.get("zone_id", ZoneRules.zone_for_y(mob_pawn.position.y))))
	var is_dungeon := DungeonRules.is_dungeon_zone(zone_id)
	var d_band: Dictionary = DungeonRules.decode_y(mob_pawn.position.y) if is_dungeon else {}
	var d_pvp := bool(d_band.get("pvp", false))
	var d_floor := DungeonRules.clamp_floor(int(d_band.get("floor", int(minfo.get("tower_floor", 1)))))
	var d_eff := DungeonRules.effective_floor(zone_id, d_floor) if is_dungeon else mob_level

	if preview:
		var loot_p := LootRules.roll_mob_loot(creature_code, d_eff if is_dungeon else mob_level, is_boss, _loot_rng, "pdrop", zone_id)
		if not LootRules.is_loot_empty(loot_p):
			_preview_spawn_ground_drop(zone_id, mob_pawn.global_position, LootRules.highest_rarity(loot_p), loot_p)
		var qmat_p := QuestRules.active_quest_drop_for(my_npc_quests, zone_id, my_materials)
		if not qmat_p.is_empty() and _loot_rng.randf() <= QuestRules.QUEST_DROP_CHANCE:
			var qpos_p := mob_pawn.global_position + Vector3(0.75, 0.0, 0.55)
			_preview_spawn_ground_drop(zone_id, qpos_p, "quest", {"materials": {qmat_p: 1}})
		var xp_p := TowerData.kill_exp(is_boss, d_eff, d_pvp) if is_dungeon else LevelRules.mob_kill_exp(mob_level, my_level, is_boss, 1)
		if not is_dungeon and zone_id == ZoneRules.ZONE_HUNT_ABYSS:
			xp_p *= TowerData.PVP_XP_MULT
		grant_character_exp(1, xp_p)
		var qres_p := QuestRules.record_npc_kill(my_npc_quests, creature_code, zone_id, is_boss)
		if bool(qres_p["changed"]):
			my_npc_quests = qres_p["state"]
			_save_active_to_local_roster()
			quests_changed.emit()
			for rqid in qres_p.get("newly_ready", []):
				_emit_toast(1, "quest_ready", "Missão Pronta!", str((QuestRules.NPC_CATALOG[str(rqid)] as Dictionary)["title"]))
		if is_dungeon and is_boss:
			grant_dungeon_clear_rewards(zone_id, d_pvp, d_floor, [1], mob_pawn.global_position)
		return

	if not (is_server and multiplayer.is_server()):
		return

	# Eligible party members: hit the mob and stand within 40 m.
	var recipients: Array = srv_eligible_kill_party(mob_pawn, killer_id)
	var psize := maxi(1, recipients.size())
	for pid_v in recipients:
		var pid := int(pid_v)
		var xp := TowerData.kill_exp(is_boss, d_eff, d_pvp) if is_dungeon else LevelRules.mob_kill_exp(mob_level, player_level(pid), is_boss, psize)
		if not is_dungeon and zone_id == ZoneRules.ZONE_HUNT_ABYSS:
			xp *= TowerData.PVP_XP_MULT  # The PvP zone pays double, like the PvP Tower.
		grant_character_exp(pid, xp, str(minfo.get("name", creature_code)))
		var cur_q: Dictionary = _peer_npc_quests.get(pid, QuestRules.default_npc_state())
		var qres := QuestRules.record_npc_kill(cur_q, creature_code, zone_id, is_boss)
		if bool(qres["changed"]):
			_peer_npc_quests[pid] = qres["state"]
			_push_wallet(pid)
			_srv_persist_peer_character(pid, false)
			for ready_qid in qres.get("newly_ready", []):
				var rtitle := str((QuestRules.NPC_CATALOG[str(ready_qid)] as Dictionary)["title"])
				_send_mmorpg_feedback(pid, "Missão pronta para entrega: %s" % rtitle)
				_emit_toast(pid, "quest_ready", "Missão Pronta!", rtitle)
		# Dedicated active-only quest drops (~70% roll), shining on the ground for walk-over pickup.
		var qw := _server_wallet(pid)
		var qmat := QuestRules.active_quest_drop_for(_peer_npc_quests.get(pid, {}), zone_id, qw.get("materials", {}))
		if not qmat.is_empty() and _loot_rng.randf() <= QuestRules.QUEST_DROP_CHANCE:
			var offset := Vector3(_loot_rng.randf_range(-0.8, 0.8), 0.0, _loot_rng.randf_range(-0.8, 0.8))
			_srv_spawn_ground_drop(zone_id, mob_pawn.global_position + offset, pid, {"materials": {qmat: 1}}, "quest")

	# Spawn authoritative ground loot. Gold splits; items go to one random eligible member.
	var loot := LootRules.roll_mob_loot(creature_code, d_eff if is_dungeon else mob_level, is_boss, _loot_rng, "drop_%d" % _next_drop_id, zone_id)
	var drop_owner := 0
	if recipients.size() > 1:
		var gold_shares := LootRules.split_gold(int(loot.get("gold", 0)), recipients.size())
		for i in recipients.size():
			var gw := _server_wallet(int(recipients[i]))
			gw["gold"] = mini(GOLD_CAP, int(gw.get("gold", 0)) + int(gold_shares[i]))
			_push_wallet(int(recipients[i]))
			_send_mmorpg_feedback(int(recipients[i]), "+%d Ouro (grupo)" % int(gold_shares[i]))
		loot["gold"] = 0
		drop_owner = LootRules.random_owner(recipients, _loot_rng)
	elif recipients.size() == 1:
		drop_owner = int(recipients[0])
	if not LootRules.is_loot_empty(loot):
		_srv_spawn_ground_drop(zone_id, mob_pawn.global_position, drop_owner, loot)
	if is_dungeon and is_boss:
		grant_dungeon_clear_rewards(zone_id, d_pvp, d_floor, recipients, mob_pawn.global_position)


func _apply_loot_to_local_preview(loot: Dictionary) -> void:
	gold = mini(GOLD_CAP, gold + int(loot.get("gold", 0)))
	eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + int(loot.get("eth_shards", 0)))
	for mid in (loot.get("materials", {}) as Dictionary).keys():
		var qty := int((loot["materials"] as Dictionary)[mid])
		my_materials[mid] = mini(ItemRules.MAX_MATERIAL_STACK, int(my_materials.get(mid, 0)) + qty)
	for sku in (loot.get("potions", {}) as Dictionary).keys():
		var pqty := int((loot["potions"] as Dictionary)[sku])
		potions[sku] = mini(POTION_CAP, int(potions.get(sku, 0)) + pqty)
	for item in (loot.get("items", []) as Array):
		if my_inventory.size() < ItemRules.MAX_BAG_ITEMS:
			my_inventory.append(ItemRules.sanitize_item(item))
	_save_active_to_local_roster()
	wallet_changed.emit()


func _srv_peer_in_drop_band(peer_id: int, zone_id: String, dpos: Vector3) -> bool:
	if player_zone(peer_id) != zone_id:
		return false
	var pawn := _pawn_by_id(peer_id)
	if pawn == null:
		return false
	return absf(pawn.position.y - dpos.y) <= 50.0


func _srv_spawn_ground_drop(zone_id: String, pos: Vector3, owner_peer_id: int, loot: Dictionary, rarity_override: String = "") -> void:
	var drop_id := _next_drop_id
	_next_drop_id += 1
	var drop := LootRules.create_ground_drop(drop_id, zone_id, pos, owner_peer_id, loot, sim_clock)
	if not rarity_override.is_empty():
		drop["rarity"] = rarity_override
	_ground_drops[drop_id] = drop
	for pid in live_peers():
		if _srv_peer_in_drop_band(int(pid), zone_id, pos):
			sync_ground_drop_added.rpc_id(int(pid), drop_id, zone_id, pos, str(drop["rarity"]), loot)


func _preview_spawn_ground_drop(zone_id: String, pos: Vector3, rarity: String, loot: Dictionary) -> void:
	var drop_id := _next_drop_id
	_next_drop_id += 1
	c_ground_drops[drop_id] = {
		"id": drop_id,
		"zone_id": zone_id,
		"pos": pos,
		"rarity": rarity,
		"loot": loot.duplicate(true),
		"expires_at": sim_clock + LootRules.DESPAWN_SECONDS,
	}
	ground_drops_changed.emit()


func _step_preview_ground_drops(capped: float) -> void:
	_loot_tick_accum += capped
	if _loot_tick_accum < 0.25:
		return
	_loot_tick_accum = 0.0
	if c_ground_drops.is_empty():
		return
	var pawn := _pawn_by_id(1)
	var picked: Array[int] = []
	var expired: Array[int] = []
	for did_v in c_ground_drops.keys():
		var did := int(did_v)
		var drop: Dictionary = c_ground_drops[did]
		if float(drop.get("expires_at", 0.0)) > 0.0 and sim_clock >= float(drop.get("expires_at", 0.0)):
			expired.append(did)
			continue
		if pawn != null and pawn.alive and str(drop.get("zone_id", "")) == my_zone_id:
			var dpos: Vector3 = drop["pos"]
			if absf(pawn.position.y - dpos.y) <= 50.0 and Vector2(pawn.position.x - dpos.x, pawn.position.z - dpos.z).length() <= LootRules.AUTO_LOOT_REACH:
				picked.append(did)
	for did in expired:
		c_ground_drops.erase(did)
	for did in picked:
		_preview_pickup_drop(did)
	if not expired.is_empty() or not picked.is_empty():
		ground_drops_changed.emit()


func _preview_pickup_drop(drop_id: int) -> void:
	if not c_ground_drops.has(drop_id):
		return
	var drop: Dictionary = c_ground_drops[drop_id]
	var loot: Dictionary = drop.get("loot", {})
	c_ground_drops.erase(drop_id)
	var prev_mats := my_materials.duplicate(true)
	_apply_loot_to_local_preview(loot)
	_notify_quest_material_pickup(1, my_npc_quests, prev_mats, my_materials)
	quests_changed.emit()
	ground_drops_changed.emit()


func _notify_quest_material_pickup(peer_id: int, npc_state: Dictionary, prev_mats: Dictionary, next_mats: Dictionary) -> void:
	for qid in QuestRules.NPC_QUEST_ORDER:
		if not npc_state.has(qid):
			continue
		var row: Dictionary = npc_state[qid]
		if str(row.get("status", "")) != "active":
			continue
		var def: Dictionary = QuestRules.NPC_CATALOG[qid]
		if str(def.get("kind", "")) != "gather_item":
			continue
		var mid := str(def.get("target_code", ""))
		var target := int(def.get("target", 1))
		var before := mini(target, int(prev_mats.get(mid, 0)))
		var after := mini(target, int(next_mats.get(mid, 0)))
		if after > before:
			if after >= target:
				_emit_toast(peer_id, "quest_ready", "Missão Pronta!", "%s (%d/%d)" % [str(def["title"]), after, target])
			else:
				_emit_toast(peer_id, "quest_drop", ItemRules.material_name(mid), "%d / %d coletados" % [after, target])


func _step_ground_drops(capped: float) -> void:
	_loot_tick_accum += capped
	if _loot_tick_accum < 0.35:
		return
	_loot_tick_accum = 0.0
	if _ground_drops.is_empty():
		return
	var expired: Array[int] = []
	for did_v in _ground_drops.keys():
		var did := int(did_v)
		var drop: Dictionary = _ground_drops[did]
		if sim_clock >= float(drop.get("expires_at", 0.0)):
			expired.append(did)
			continue
		# Auto-loot convenience for the drop owner standing within AUTO_LOOT_REACH.
		var owner_id := int(drop.get("owner_id", 0))
		if owner_id > 0 and is_peer_live(owner_id) and player_zone(owner_id) == str(drop["zone_id"]):
			var pawn := _pawn_by_id(owner_id)
			if pawn != null and pawn.alive:
				var dpos: Vector3 = drop["pos"]
				if absf(pawn.position.y - dpos.y) <= 50.0 and Vector2(pawn.position.x - dpos.x, pawn.position.z - dpos.z).length() <= LootRules.AUTO_LOOT_REACH:
					_srv_pickup_drop_for(owner_id, did)
	for did in expired:
		var z := str((_ground_drops[did] as Dictionary).get("zone_id", ""))
		_ground_drops.erase(did)
		for pid in live_peers():
			if player_zone(int(pid)) == z:
				sync_ground_drop_removed.rpc_id(int(pid), did)


func pickup_ground_drop(drop_id: int) -> void:
	if preview:
		_preview_pickup_drop(drop_id)
		return
	if is_client_connected():
		server_pickup_drop.rpc_id(1, drop_id)


@rpc("any_peer", "call_remote", "reliable")
func server_pickup_drop(drop_id: int) -> void:
	if not (is_server and multiplayer.is_server()):
		return
	var sender := multiplayer.get_remote_sender_id()
	_srv_pickup_drop_for(sender, drop_id)


func _srv_pickup_drop_for(peer_id: int, drop_id: int) -> void:
	if not _ground_drops.has(drop_id) or not players.has(peer_id):
		return
	var pawn := _pawn_by_id(peer_id)
	if pawn == null or not pawn.alive:
		return
	var drop: Dictionary = _ground_drops[drop_id]
	var chk := LootRules.can_pickup(drop, peer_id, pawn.position, player_zone(peer_id), sim_clock)
	if not bool(chk["ok"]):
		return
	var w := _server_wallet(peer_id)
	var loot: Dictionary = drop.get("loot", {})
	var summary: Array = []
	var g := int(loot.get("gold", 0))
	if g > 0:
		w["gold"] = mini(GOLD_CAP, int(w.get("gold", 0)) + g)
		summary.append("+%d Ouro" % g)
	var sh := int(loot.get("eth_shards", 0))
	if sh > 0:
		w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w.get("eth_shards", 0)) + sh)
		record_quest_event(peer_id, "eth_shards", sh)
		summary.append("+%d ETH Shard" % sh)
	var mats: Dictionary = w.get("materials", {})
	var prev_mats := mats.duplicate(true)
	for mid in (loot.get("materials", {}) as Dictionary).keys():
		var qty := int((loot["materials"] as Dictionary)[mid])
		if qty > 0 and ItemRules.known_material(str(mid)):
			mats[mid] = mini(ItemRules.MAX_MATERIAL_STACK, int(mats.get(mid, 0)) + qty)
			summary.append("+%dx %s" % [qty, ItemRules.material_name(str(mid))])
	w["materials"] = mats
	_notify_quest_material_pickup(peer_id, _peer_npc_quests.get(peer_id, {}), prev_mats, mats)
	var pots: Dictionary = w.get("potions", {})
	for sku in (loot.get("potions", {}) as Dictionary).keys():
		var pqty := int((loot["potions"] as Dictionary)[sku])
		if pqty > 0 and PotionRules.known(str(sku)):
			pots[sku] = mini(POTION_CAP, int(pots.get(sku, 0)) + pqty)
			summary.append("+%dx Pocao" % pqty)
	w["potions"] = pots
	var inv: Array = w.get("inventory", [])
	for raw_item in (loot.get("items", []) as Array):
		var clean := ItemRules.sanitize_item(raw_item)
		if not clean.is_empty() and inv.size() < ItemRules.MAX_BAG_ITEMS:
			inv.append(clean)
			summary.append(ItemRules.item_name(clean))
	w["inventory"] = inv

	var z := str(drop["zone_id"])
	_ground_drops.erase(drop_id)
	for pid in live_peers():
		if player_zone(int(pid)) == z:
			sync_ground_drop_removed.rpc_id(int(pid), drop_id)
	_push_wallet(peer_id)
	_srv_persist_peer_character(peer_id, false)
	if not summary.is_empty():
		_send_mmorpg_feedback(peer_id, "Loot: %s" % " · ".join(summary))


@rpc("authority", "call_remote", "reliable")
func sync_ground_drop_added(drop_id: int, zone_id: String, pos: Vector3, rarity: String, loot: Dictionary) -> void:
	c_ground_drops[drop_id] = {
		"id": drop_id,
		"zone_id": zone_id,
		"pos": pos,
		"rarity": rarity,
		"loot": loot.duplicate(true),
	}
	ground_drops_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_ground_drop_removed(drop_id: int) -> void:
	c_ground_drops.erase(drop_id)
	ground_drops_changed.emit()


## --- Unified Zone Travel & Sync ---------------------------------------------

func request_zone_travel(target_zone: String, tower_floor_n: int = 1, paid: bool = false) -> void:
	var z := ZoneRules.playable_zone(target_zone)
	if preview:
		my_zone_id = z
		var pawn := _pawn_by_id(1)
		if pawn != null:
			pawn.position = ZoneRules.spawn_point(z, 1, my_faction, tower_floor_n)
			pawn.velocity = Vector3.ZERO
			if typeof(pawn.info) == TYPE_DICTIONARY:
				pawn.info["zone"] = z
		var world := _world_node()
		if world != null and world.has_method("enter_mmorpg_zone_client"):
			world.enter_mmorpg_zone_client(z, tower_floor_n)
		zone_changed.emit(z)
		return
	if is_client_connected():
		server_travel_zone.rpc_id(1, z, maxi(1, tower_floor_n), paid)


@rpc("any_peer", "call_remote", "reliable")
func server_travel_zone(target_zone: String, tower_floor_n: int = 1, paid: bool = false) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var z := ZoneRules.normalize_zone(target_zone)
	if z == player_zone(sender):
		_send_mmorpg_feedback(sender, "Você já está nesta zona.")
		return
	if ZoneRules.is_hunt_zone(z) and not ZoneRules.hunt_enabled:
		_send_mmorpg_feedback(sender, "As zonas de caça ainda estão fechadas.")
		return
	if z == ZoneRules.ZONE_TOWER:
		# The Infinity Tower keeps its dedicated instanced servers (7778/7779);
		# the client reaches them through the Guardiao da Torre buttons.
		_send_mmorpg_feedback(sender, "A Torre Infinita abre pelo Guardiao da Torre.")
		return
	if z == ZoneRules.ZONE_WAR:
		if not _mmo_war_open_now():
			_send_mmorpg_feedback(sender, "A Arena da Guerra do Castelo só abre no domingo às 12:00 (Brasília). %s" % WarScheduleRules.describe(unix_now()))
			return
		var enforce_roster := (not autotest) or _mmo_war_active or not (_castle_war.get("enlisted_guilds", {}) as Dictionary).is_empty()
		if enforce_roster:
			_srv_ensure_guilds_loaded()
			var mkey := _guild_member_key(sender)
			var nat := str((players[sender] as Dictionary).get("faction", ""))
			var gate := CastleWarRules.can_enter_war(_castle_war, _guilds, mkey, nat)
			if not bool(gate["ok"]):
				var why := str(gate["error"])
				var gmsg := "Apenas membros de guildas inscritas podem entrar na Guerra do Castelo."
				match why:
					"need_guild":
						gmsg = "Você precisa pertencer a uma guilda inscrita para entrar na Guerra do Castelo."
					"guild_not_enlisted":
						gmsg = "Sua guilda não foi inscrita na Guerra do Castelo (inscrição até 1h antes, 500 Ouro)."
					"joined_after_cutoff":
						gmsg = "Você entrou na guilda após o fechamento do elenco (1h antes da guerra) e não pode participar desta rodada."
					"no_enlisted_guilds":
						gmsg = "Nenhuma guilda foi inscrita para a Guerra do Castelo desta semana."
				_send_mmorpg_feedback(sender, gmsg)
				return
	if paid:
		# Fast travel from the menu Map costs ETH shards (TravelRules). NPC
		# paths and walking between zones stay free.
		var shards := shards_of(sender)
		var terr := TravelRules.travel_error(shards, player_zone(sender), z)
		if not terr.is_empty():
			match terr:
				"travel_same_zone":
					_send_mmorpg_feedback(sender, "Você já está nesta zona.")
				"travel_npc_only":
					_send_mmorpg_feedback(sender, "A Torre Infinita abre pelo Guardiao da Torre, na Praça do Castelo.")
				"travel_portal_only":
					_send_mmorpg_feedback(sender, "Entre nas masmorras pelos 7 portais no Pátio Norte da Praça do Castelo.")
				_:
					_send_mmorpg_feedback(sender, "A viagem rápida custa %d ETH e você tem %d." % [TravelRules.FAST_TRAVEL_COST, shards])
			return
		var tw := _server_wallet(sender)
		tw["eth_shards"] = TravelRules.charged_shards(int(tw.get("eth_shards", 0)))
	_srv_travel_peer(sender, z, maxi(1, tower_floor_n))


## Move a peer to a zone on the unified server and sync it.
func _srv_travel_peer(sender: int, z: String, fn: int) -> void:
	var pawn := _pawn_by_id(sender)
	if pawn == null:
		return
	var world := _world_node()
	if world != null and world.has_method("ensure_mmorpg_zone_server"):
		world.ensure_mmorpg_zone_server(z, fn)
	var prev_zone := player_zone(sender)
	_peer_zones[sender] = z
	if not DungeonRules.is_dungeon_zone(z):
		_peer_dungeon_pvp.erase(sender)
		_peer_dungeon_floor.erase(sender)
	players[sender]["zone_id"] = z
	players[sender]["tower_floor"] = fn
	players[sender]["dungeon_pvp"] = false
	_voice_members_at = -1000
	if z == ZoneRules.ZONE_WAR and _mmo_war_active:
		_srv_ensure_war_participant(sender)
		_castle_war_dirty = true
		_castle_sync_dirty = true
	if z == ZoneRules.ZONE_WAR or prev_zone == ZoneRules.ZONE_WAR:
		if _mmo_war_active:
			_srv_sync_war_parties()
		elif is_peer_live(sender):
			sync_war_party.rpc_id(sender, [], false, false)
	if z == ZoneRules.ZONE_TOWER:
		broadcast_peer_tower_floor(sender, fn)
	var faction := str((players[sender] as Dictionary).get("faction", "aethor"))
	var dest := ZoneRules.spawn_point(z, sender, faction, fn)
	pawn.info["zone_id"] = z
	pawn.info["tower_floor"] = fn
	if not pawn.alive:
		pawn._server_revive(sim_clock + RespawnRules.INVULN_SECONDS)
	pawn.position = dest
	pawn.velocity = Vector3.ZERO
	pawn.intent = Vector2.ZERO
	if pawn.has_method("_note_position"):
		pawn._note_position()
	_sync_players()
	# Pawns at rest are sent once a second. Forget what was sent so the
	# arriving peer gets every position of the new zone on the next sync.
	_pawn_last_sync.clear()
	if is_peer_live(sender):
		sync_peer_zone.rpc_id(sender, z, fn, dest)
		# Push active ground drops in destination zone.
		for did_v in _ground_drops.keys():
			var d: Dictionary = _ground_drops[int(did_v)]
			if str(d.get("zone_id", "")) == z:
				sync_ground_drop_added.rpc_id(sender, int(did_v), z, d["pos"], str(d["rarity"]), d["loot"])
	_push_wallet(sender)
	_srv_persist_peer_character(sender, false)
	if DungeonRules.is_dungeon_zone(prev_zone) and world != null and world.has_method("prune_empty_mmorpg_dungeons"):
		world.prune_empty_mmorpg_dungeons()


## --- Unified 7-Dungeon Walk-In Portal Travel & Floor 5 Clear Loop -----------

func request_dungeon_travel(dungeon_id: String, local_floor: int = 1, pvp: bool = false) -> void:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	if fl == 1 and DungeonRules.under_level_warning(my_level, did):
		var dspec := DungeonRules.dungeon_spec(did)
		var dname := Locale.line(lang, str(dspec.get("name_key", "")))
		if dname.is_empty():
			dname = str(dspec.get("name", did))
		mmorpg_feedback.emit(Locale.line(lang, "dungeon_under_level") % [dname, int(dspec.get("min_rec_level", 1)), my_level])
	if preview:
		my_zone_id = did
		my_dungeon_floor = fl
		my_dungeon_pvp = pvp
		my_dungeon_portal_until = 0.0
		var dest := DungeonRules.spawn_point(did, pvp, fl, 0)
		var pawn := _pawn_by_id(1)
		if pawn != null:
			pawn.position = dest
			pawn.velocity = Vector3.ZERO
			if typeof(pawn.info) == TYPE_DICTIONARY:
				pawn.info["zone_id"] = did
				pawn.info["tower_floor"] = fl
				pawn.info["dungeon_pvp"] = pvp
		var world := _world_node()
		if world != null:
			if world.has_method("ensure_mmorpg_dungeon_floor"):
				world.ensure_mmorpg_dungeon_floor(did, fl, pvp)
			if world.has_method("enter_mmorpg_dungeon_client"):
				world.enter_mmorpg_dungeon_client(did, fl, pvp)
		zone_changed.emit(did)
		dungeon_floor_changed.emit(did, fl, pvp, my_dungeon_portal_until)
		_record_npc_floor_for(1, did, fl)
		return
	if is_client_connected():
		server_travel_dungeon.rpc_id(1, did, fl, pvp)


@rpc("any_peer", "call_remote", "reliable")
func server_travel_dungeon(dungeon_id: String, local_floor: int = 1, pvp: bool = false) -> void:
	if not (is_server and multiplayer.is_server() and mmorpg):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	var tkey := "%s:%d:%s" % [did, fl, "pvp" if pvp else "pve"]
	var last_tr: Dictionary = _peer_dungeon_travel_at.get(sender, {})
	if str(last_tr.get("key", "")) == tkey and (sim_clock - float(last_tr.get("t", -999.0))) < 1.0:
		return
	if fl > 1:
		var world_chk := _world_node()
		var prev_zone := player_zone(sender)
		var prev_fl := player_dungeon_floor(sender)
		var prev_pvp := player_dungeon_pvp(sender)
		var can_step := prev_zone == did and prev_pvp == pvp and prev_fl == fl - 1
		if not can_step or world_chk == null or not world_chk.has_method("mmorpg_dungeon_portal_open") or not world_chk.mmorpg_dungeon_portal_open(did, pvp, prev_fl):
			_send_mmorpg_feedback(sender, "Derrote o chefe do andar atual para abrir a passagem.")
			return
	_peer_dungeon_travel_at[sender] = {"key": tkey, "t": sim_clock}
	_srv_travel_dungeon_peer(sender, did, fl, pvp)


func _srv_travel_dungeon_peer(sender: int, did: String, fl: int, pvp: bool) -> void:
	var pawn := _pawn_by_id(sender)
	if pawn == null:
		return
	var prev_zone := player_zone(sender)
	var world := _world_node()
	if world != null and world.has_method("ensure_mmorpg_dungeon_floor"):
		world.ensure_mmorpg_dungeon_floor(did, fl, pvp)
	_peer_zones[sender] = did
	_peer_dungeon_floor[sender] = fl
	_peer_dungeon_pvp[sender] = pvp
	players[sender]["zone_id"] = did
	players[sender]["tower_floor"] = fl
	players[sender]["dungeon_pvp"] = pvp
	_voice_members_at = -1000
	var dest := DungeonRules.spawn_point(did, pvp, fl, absi(sender))
	pawn.info["zone_id"] = did
	pawn.info["tower_floor"] = fl
	pawn.info["dungeon_pvp"] = pvp
	if not pawn.alive:
		pawn._server_revive(sim_clock + RespawnRules.INVULN_SECONDS)
	pawn.position = dest
	pawn.velocity = Vector3.ZERO
	pawn.intent = Vector2.ZERO
	_sync_players()
	_pawn_last_sync.clear()
	var deadline := 0.0
	if world != null and world.has_method("mmorpg_dungeon_portal_deadline"):
		deadline = float(world.mmorpg_dungeon_portal_deadline(did, pvp, fl))
	# Send sync_peer_dungeon BEFORE _note_position() so the client builds the
	# dungeon floor colliders and updates zone/floor tags before receiving snaps.
	if is_peer_live(sender):
		sync_peer_dungeon.rpc_id(sender, did, fl, pvp, dest, deadline, sim_clock)
		for did_drop in _ground_drops.keys():
			var d: Dictionary = _ground_drops[did_drop]
			if str(d.get("zone_id", "")) == did and absf((d["pos"] as Vector3).y - dest.y) <= 50.0:
				sync_ground_drop_added.rpc_id(sender, int(did_drop), did, d["pos"], str(d["rarity"]), d["loot"])
	if pawn.has_method("_note_position"):
		pawn._note_position()
	print("[game] peer %d dungeon_travel zone=%s floor=%d pvp=%s y=%.0f" % [sender, did, fl, str(pvp), dest.y])
	_record_npc_floor_for(sender, did, fl)
	_push_wallet(sender)
	_srv_persist_peer_character(sender, false)
	if DungeonRules.is_dungeon_zone(prev_zone) and world != null and world.has_method("prune_empty_mmorpg_dungeons"):
		world.prune_empty_mmorpg_dungeons()


@rpc("authority", "call_remote", "reliable")
func sync_peer_dungeon(dungeon_id: String, local_floor: int, pvp: bool, dest: Vector3, portal_until: float, p_clock: float) -> void:
	my_zone_id = DungeonRules.normalize_dungeon(dungeon_id)
	my_dungeon_floor = DungeonRules.clamp_floor(local_floor)
	my_dungeon_pvp = pvp
	my_dungeon_portal_until = portal_until
	if p_clock > sim_clock:
		sim_clock = p_clock
	c_ground_drops.clear()
	ground_drops_changed.emit()
	var world := _world_node()
	if world != null and world.has_method("enter_mmorpg_dungeon_client"):
		world.enter_mmorpg_dungeon_client(my_zone_id, my_dungeon_floor, my_dungeon_pvp)
	var local_pawn := _pawn_by_id(local_peer_id())
	if local_pawn != null:
		local_pawn.info["zone_id"] = my_zone_id
		local_pawn.info["tower_floor"] = my_dungeon_floor
		local_pawn.info["dungeon_pvp"] = my_dungeon_pvp
		if local_pawn.has_method("on_zone_teleported"):
			local_pawn.on_zone_teleported(dest)
		else:
			local_pawn.position = dest
			local_pawn.velocity = Vector3.ZERO
	zone_changed.emit(my_zone_id)
	dungeon_floor_changed.emit(my_zone_id, my_dungeon_floor, my_dungeon_pvp, my_dungeon_portal_until)
	var dspec := DungeonRules.dungeon_spec(my_zone_id)
	var dname := Locale.line(lang, str(dspec.get("name_key", "")))
	if dname.is_empty():
		dname = str(dspec.get("name", my_zone_id))
	var mode_tag := "PvP 2x" if pvp else "PvE"
	mmorpg_feedback.emit("%s · %s %d/%d (%s)" % [dname, Locale.line(lang, "floor"), my_dungeon_floor, DungeonRules.FLOORS_PER_DUNGEON, mode_tag])


@rpc("authority", "call_remote", "reliable")
func sync_dungeon_portal_open(dungeon_id: String, local_floor: int, pvp: bool, portal_until: float) -> void:
	if my_zone_id == dungeon_id and my_dungeon_floor == local_floor and my_dungeon_pvp == pvp:
		my_dungeon_portal_until = portal_until
		dungeon_floor_changed.emit(dungeon_id, local_floor, pvp, portal_until)
		var world := _world_node()
		if world != null and world.has_method("refresh_mmorpg_dungeon_portal_visual"):
			world.refresh_mmorpg_dungeon_portal_visual()


func grant_dungeon_clear_rewards(dungeon_id: String, pvp: bool, local_floor: int, recipients: Array, boss_pos: Vector3) -> void:
	var did := DungeonRules.normalize_dungeon(dungeon_id)
	var fl := DungeonRules.clamp_floor(local_floor)
	var eff := DungeonRules.effective_floor(did, fl)
	var is_final := fl >= DungeonRules.FLOORS_PER_DUNGEON
	var deadline := sim_clock + TowerData.PORTAL_SECONDS
	var world := _world_node()
	if world != null and world.has_method("open_mmorpg_dungeon_portal"):
		world.open_mmorpg_dungeon_portal(did, pvp, fl, deadline)
	var dspec := DungeonRules.dungeon_spec(did)
	var dname := Locale.line(lang, str(dspec.get("name_key", "")))
	if dname.is_empty():
		dname = str(dspec.get("name", did))
	if preview:
		if is_final:
			var rw := DungeonRules.clear_bonus_rewards(did, pvp, false)
			grant_character_exp(1, int(rw["exp"]))
			gold = mini(GOLD_CAP, gold + int(rw["gold"]))
			eth_shards = mini(EthRelicRules.SHARDS_CAP, eth_shards + int(rw["eth_shards"]))
			_save_active_to_local_roster()
			wallet_changed.emit()
			mmorpg_feedback.emit(Locale.line(lang, "dungeon_clear_banner") % [dname, int(rw["exp"]), int(rw["gold"]), int(rw["eth_shards"])])
		else:
			grant_character_exp(1, TowerData.clear_exp(eff, pvp))
			gold = mini(GOLD_CAP, gold + GoldRules.clear_gold(eff))
			wallet_changed.emit()
			mmorpg_feedback.emit(Locale.line(lang, "dungeon_floor_clear") % fl)
		my_dungeon_portal_until = deadline
		dungeon_floor_changed.emit(did, fl, pvp, deadline)
		if world != null and world.has_method("refresh_mmorpg_dungeon_portal_visual"):
			world.refresh_mmorpg_dungeon_portal_visual()
		return
	if not (is_server and multiplayer.is_server()):
		return
	var band_peers: Array[int] = []
	var classes_seen := {}
	for pid_v in live_peers():
		var pid := int(pid_v)
		if player_zone(pid) == did and player_dungeon_floor(pid) == fl and player_dungeon_pvp(pid) == pvp:
			band_peers.append(pid)
			classes_seen[str((players.get(pid, {}) as Dictionary).get("class", "paladin"))] = true
	var perfect := band_peers.size() >= TowerData.MAX_PLAYERS and classes_seen.size() >= TowerData.MAX_PLAYERS
	var rank_changed := false
	for pid in band_peers:
		if is_final:
			var rw := DungeonRules.clear_bonus_rewards(did, pvp, perfect)
			grant_character_exp(pid, int(rw["exp"]), dname)
			var w := _server_wallet(pid)
			w["gold"] = mini(GOLD_CAP, int(w.get("gold", 0)) + int(rw["gold"]))
			w["eth_shards"] = mini(EthRelicRules.SHARDS_CAP, int(w.get("eth_shards", 0)) + int(rw["eth_shards"]))
			_push_wallet(pid)
			var p_info: Dictionary = players.get(pid, {})
			if TowerRank.record(tower_records, str(p_info.get("name", "?")), eff, str(p_info.get("class", "paladin")), band_peers.size(), perfect, pvp):
				rank_changed = true
			_send_mmorpg_feedback(pid, Locale.line(lang, "dungeon_clear_banner") % [dname, int(rw["exp"]), int(rw["gold"]), int(rw["eth_shards"])])
			_srv_persist_peer_character(pid, true)
		else:
			grant_character_exp(pid, TowerData.clear_exp(eff, pvp), dname)
			var w2 := _server_wallet(pid)
			w2["gold"] = mini(GOLD_CAP, int(w2.get("gold", 0)) + GoldRules.clear_gold(eff))
			_push_wallet(pid)
			_send_mmorpg_feedback(pid, Locale.line(lang, "dungeon_floor_clear") % fl)
			_srv_persist_peer_character(pid, false)
		sync_dungeon_portal_open.rpc_id(pid, did, fl, pvp, deadline)
	if is_final and not recipients.is_empty():
		var bonus_loot := LootRules.roll_mob_loot(str(dspec.get("boss", "mine_warchief")), eff + 2, true, _loot_rng, "clear_%d" % _next_drop_id, did)
		if not LootRules.is_loot_empty(bonus_loot):
			_srv_spawn_ground_drop(did, boss_pos + Vector3(1.5, 0.0, 0.0), int(recipients[0]), bonus_loot)
	if rank_changed:
		sync_tower_rank.rpc(TowerRank.sorted_entries(tower_records))


@rpc("authority", "call_remote", "reliable")
func sync_peer_zone(zone_id: String, tower_floor_n: int, dest: Vector3) -> void:
	my_zone_id = ZoneRules.normalize_zone(zone_id)
	c_ground_drops.clear()
	ground_drops_changed.emit()
	var world := _world_node()
	if world != null and world.has_method("enter_mmorpg_zone_client"):
		world.enter_mmorpg_zone_client(my_zone_id, tower_floor_n)
	var local_pawn := _pawn_by_id(local_peer_id())
	if local_pawn != null:
		local_pawn.info["zone_id"] = my_zone_id
		local_pawn.info["tower_floor"] = tower_floor_n
		local_pawn.info["dungeon_pvp"] = false
		if local_pawn.has_method("on_zone_teleported"):
			local_pawn.on_zone_teleported(dest)
		else:
			local_pawn.position = dest
			local_pawn.velocity = Vector3.ZERO
	zone_changed.emit(my_zone_id)
	var zname := str(ZoneRules.zone_spec(my_zone_id).get("name", my_zone_id))
	mmorpg_feedback.emit("Zona: %s" % zname)


## --- MMORPG Audit Ledger, Live GM Action Queue, Bug Reports, Activity Log ---
func _srv_emit_audit(
	acc_key: String,
	char_id: String,
	char_name: String,
	kind: String,
	reason: String,
	delta: Dictionary = {},
	after: Dictionary = {},
	add_activity: bool = true,
	activity_summary: String = ""
) -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var now := unix_now()
	var ev := AuditRules.build_event(now, server_port, acc_key, char_id, char_name, kind, reason, delta, after)
	print(AuditRules.format_log_line(ev))
	if add_activity and not acc_key.is_empty() and not char_id.is_empty():
		var text := activity_summary if not activity_summary.is_empty() else reason
		var entry := AuditRules.make_activity_entry(now, kind, text, delta)
		_srv_ensure_store().append_activity(acc_key, char_id, entry)


func _srv_audit_slot_diff(acc_key: String, char_id: String, char_name: String, prev: Dictionary, after: Dictionary) -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var p_lv := int(prev.get("level", 1))
	var a_lv := int(after.get("level", 1))
	if a_lv != p_lv:
		_srv_emit_audit(acc_key, char_id, char_name, "level_change", "progression", {
			"from_level": p_lv, "to_level": a_lv, "delta": a_lv - p_lv,
		}, after, true, "Level %d -> %d" % [p_lv, a_lv])
	var p_gold := int(prev.get("gold", 0))
	var a_gold := int(after.get("gold", 0))
	if a_gold != p_gold:
		var dg := a_gold - p_gold
		_srv_emit_audit(acc_key, char_id, char_name, "gold_change", "economy", {
			"from_gold": p_gold, "to_gold": a_gold, "delta": dg,
		}, after, true, "Gold %+d (%d)" % [dg, a_gold])
	var p_sh := int(prev.get("eth_shards", 0))
	var a_sh := int(after.get("eth_shards", 0))
	var p_sg := int(prev.get("safeguards", 0))
	var a_sg := int(after.get("safeguards", 0))
	if a_sh != p_sh or a_sg != p_sg:
		_srv_emit_audit(acc_key, char_id, char_name, "currency_change", "economy", {
			"eth_shards_delta": a_sh - p_sh, "safeguards_delta": a_sg - p_sg,
		}, after, true, "ETH Shards %+d, SLETH %+d" % [a_sh - p_sh, a_sg - p_sg])
	var p_rel: Dictionary = prev.get("eth_equipped", {})
	var a_rel: Dictionary = after.get("eth_equipped", {})
	var p_sp := int(prev.get("eth_spares_count", 0))
	var a_sp := int(after.get("eth_spares_count", 0))
	if p_rel != a_rel or p_sp != a_sp:
		_srv_emit_audit(acc_key, char_id, char_name, "relic_change", "eth_relic", {
			"from_equipped": p_rel, "to_equipped": a_rel, "spares_delta": a_sp - p_sp,
		}, after, true, "ETH Relic updated (+%d equipped, %d spares)" % [int(a_rel.get("refine", 0)), a_sp])
	var p_eq := int(prev.get("equipped_count", 0))
	var a_eq := int(after.get("equipped_count", 0))
	var p_bag := int(prev.get("bag_count", 0))
	var a_bag := int(after.get("bag_count", 0))
	if p_eq != a_eq or p_bag != a_bag:
		_srv_emit_audit(acc_key, char_id, char_name, "item_change", "inventory", {
			"equipped_delta": a_eq - p_eq, "bag_delta": a_bag - p_bag,
		}, after, true, "Items updated (eq %d, bag %d)" % [a_eq, a_bag])
	var p_zone := str(prev.get("zone_id", ""))
	var a_zone := str(after.get("zone_id", ""))
	if not p_zone.is_empty() and not a_zone.is_empty() and p_zone != a_zone:
		_srv_emit_audit(acc_key, char_id, char_name, "zone_transfer", "zone", {
			"from_zone": p_zone, "to_zone": a_zone,
		}, after, false)


func _srv_on_peer_ready_audit_and_notices(sender: int) -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var acc_key := str(_peer_account_keys.get(sender, ""))
	var cid := str(_peer_char_ids.get(sender, ""))
	var cname := str((players.get(sender, {}) as Dictionary).get("name", ""))
	if not acc_key.is_empty() and not cid.is_empty():
		var lv := peer_level_state(sender)
		var w: Dictionary = _wallets.get(sender, {})
		_srv_emit_audit(acc_key, cid, cname, "char_lifecycle", "login", {
			"zone_id": player_zone(sender),
		}, {
			"level": int(lv["level"]),
			"exp": int(lv["exp"]),
			"gold": int(w.get("gold", 0)),
			"eth_shards": int(w.get("eth_shards", 0)),
			"safeguards": int(w.get("safeguards", 0)),
		}, false)
		var notices := _srv_ensure_store().pop_gm_notices(acc_key, cid)
		for notice in notices:
			if is_peer_live(sender):
				gm_notice_received.rpc_id(sender, notice)
	_srv_write_presence_heartbeat()


func _srv_write_presence_heartbeat() -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	var online := {}
	for pid in players.keys():
		var p := int(pid)
		var acc_key := str(_peer_account_keys.get(p, ""))
		var cid := str(_peer_char_ids.get(p, ""))
		if acc_key.is_empty() or cid.is_empty():
			continue
		var key := "%s:%s" % [acc_key, cid]
		online[key] = {
			"account_key": acc_key,
			"wallet": str(_peer_wallets.get(p, "")),
			"char_id": cid,
			"name": str((players[p] as Dictionary).get("name", "")),
			"zone_id": player_zone(p),
			"port": server_port,
		}
	_srv_ensure_store().write_presence_async(server_port, online, unix_now())


func _srv_tick_gm_and_presence(capped: float) -> void:
	if not (is_server and multiplayer.is_server()) or autotest:
		return
	if _store != null:
		var gm_res := _store.consume_gm_poll_results()
		if bool(gm_res.get("ready", false)):
			var rows: Array = gm_res.get("rows", [])
			if not rows.is_empty():
				_srv_apply_pending_gm_actions(rows)
		_srv_apply_wallet_nfts_poll_results()
	_presence_accum += capped
	if _presence_accum >= 5.0:
		_presence_accum = 0.0
		_srv_write_presence_heartbeat()
	_gm_poll_accum += capped
	if _gm_poll_accum >= 2.0:
		_gm_poll_accum = 0.0
		_srv_ensure_store().request_gm_poll_async()
	_wallet_nfts_poll_accum += capped
	if _wallet_nfts_poll_accum >= 1.5:
		_wallet_nfts_poll_accum = 0.0
		_srv_poll_wallet_nfts()


func _srv_find_online_peer(acc_key: String, char_id: String) -> int:
	for pid in players.keys():
		var p := int(pid)
		if str(_peer_account_keys.get(p, "")) == acc_key and str(_peer_char_ids.get(p, "")) == char_id:
			return p
	return 0


func _srv_apply_slot_to_online_peer(peer_id: int, slot: Dictionary) -> void:
	if not players.has(peer_id):
		return
	var lv := clampi(int(slot.get("level", 1)), 1, LevelRules.MAX_LEVEL)
	var xp := maxi(0, int(slot.get("exp", 0)))
	_peer_levels[peer_id] = {"level": lv, "exp": xp}
	players[peer_id]["level"] = lv
	var updated_name := CharacterRosterRules.sanitize_name(str(slot.get("name", "")))
	if not updated_name.is_empty():
		players[peer_id]["name"] = updated_name
	var updated_faction := str(slot.get("faction", ""))
	if FACTIONS.has(updated_faction):
		players[peer_id]["faction"] = updated_faction
	if str(slot.get("guild_id", "")).is_empty() and not str(players[peer_id].get("guild_id", "")).is_empty():
		players[peer_id]["guild_id"] = ""
		players[peer_id]["guild_tag"] = ""
	_peer_best_floor[peer_id] = clampi(int(slot.get("best_floor", 0)), 0, 999)
	var w := _server_wallet(peer_id)
	w["gold"] = clampi(int(slot.get("gold", 0)), 0, GOLD_CAP)
	w["potions"] = (slot.get("potions", {}) as Dictionary).duplicate(true)
	w["slots"] = (slot.get("potion_slots", PotionRules.empty_slots()) as Array).duplicate()
	w["eth_shards"] = clampi(int(slot.get("eth_shards", 0)), 0, EthRelicRules.SHARDS_CAP)
	w["eth_equipped"] = EthRelicRules.sanitize_relic(slot.get("eth_equipped", {}))
	w["eth_spares"] = (slot.get("eth_spares", []) as Array).duplicate(true)
	w["safeguards"] = clampi(int(slot.get("safeguards", 0)), 0, EthRelicRules.SAFEGUARD_CAP)
	w["equipment"] = ItemRules.sanitize_equipment(slot.get("equipment", {}))
	w["inventory"] = ItemRules.sanitize_inventory(slot.get("inventory", []))
	w["materials"] = ItemRules.sanitize_materials(slot.get("materials", {}))
	_wallets[peer_id] = w
	_tower_sync_dirty = true
	_sync_players()
	push_hero_level(peer_id)
	_push_wallet(peer_id)
	var world := _world_node()
	if world != null and world.has_method("refresh_tower_player"):
		world.refresh_tower_player()


func _srv_sync_character_nation(acc_key: String, cid: String, new_faction: String, online_peer_id: int = 0) -> void:
	if not FACTIONS.has(new_faction) or acc_key.is_empty() or cid.is_empty():
		return
	var mkey := "%s:%s" % [acc_key, cid]
	# Guilds are single-nation: remove the character if their guild belongs to another nation.
	_srv_ensure_guilds_loaded()
	var gid := GuildRules.find_member_guild_id(_guilds, mkey)
	if not gid.is_empty() and _guilds.has(gid):
		var g_nation := str((_guilds[gid] as Dictionary).get("nation", ""))
		if g_nation != new_faction:
			var leave_res := GuildRules.leave_guild(_guilds, gid, mkey)
			if bool(leave_res.get("ok", false)):
				_guilds = leave_res["guilds"]
				_srv_save_guilds()
				if online_peer_id > 0 and players.has(online_peer_id):
					players[online_peer_id]["guild_id"] = ""
					players[online_peer_id]["guild_tag"] = ""
	# Keep party and friend rosters aligned with the updated nation.
	_srv_reload_parties()
	var parties_dirty := false
	for pid in _parties.keys():
		var party: Variant = _parties[pid]
		if typeof(party) != TYPE_DICTIONARY:
			continue
		for bucket in ["members", "invites"]:
			var b: Variant = (party as Dictionary).get(bucket, {})
			if typeof(b) == TYPE_DICTIONARY and (b as Dictionary).has(mkey):
				var entry: Variant = (b as Dictionary)[mkey]
				if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("nation", "")) != new_faction:
					(entry as Dictionary)["nation"] = new_faction
					parties_dirty = true
	if parties_dirty:
		_srv_save_parties()
	_srv_reload_friends()
	var friends_dirty := false
	for owner_key in _friend_books.keys():
		var book: Variant = _friend_books[owner_key]
		if typeof(book) != TYPE_DICTIONARY:
			continue
		for bucket in ["friends", "incoming", "outgoing", "blocked"]:
			var b: Variant = (book as Dictionary).get(bucket, {})
			if typeof(b) == TYPE_DICTIONARY and (b as Dictionary).has(mkey):
				var entry: Variant = (b as Dictionary)[mkey]
				if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("nation", "")) != new_faction:
					(entry as Dictionary)["nation"] = new_faction
					friends_dirty = true
	if friends_dirty:
		_srv_save_friends()


func _srv_poll_gm_queue() -> void:
	var store := _srv_ensure_store()
	var pending := store.list_pending_gm_actions()
	if pending.is_empty():
		return
	_srv_apply_pending_gm_actions(pending)


func _srv_apply_pending_gm_actions(pending: Array) -> void:
	var store := _srv_ensure_store()
	if pending.is_empty():
		return
	var now := unix_now()
	var is_primary_offline_handler := mmorpg or not tower
	for raw_action in pending:
		var checked := AuditRules.validate_gm_action(raw_action)
		var aid := str((raw_action as Dictionary).get("action_id", ""))
		if not bool(checked.get("ok", false)):
			if is_primary_offline_handler and not aid.is_empty():
				store.complete_gm_action(aid, "failed", server_port, now, "", str(checked.get("error", "invalid_action")))
			continue
		var action: Dictionary = checked["action"]
		var atype := str(action["type"])
		if AuditRules.is_server_wide_gm_action(atype):
			if is_primary_offline_handler:
				_srv_apply_castle_war_gm_action(store, action, aid, now)
			continue
		var acc_key := str(action["account_key"])
		var cid := str(action["char_id"])
		var peer_id := _srv_find_online_peer(acc_key, cid)
		if peer_id > 0:
			# Flush current live state before applying so no recent gains are lost.
			_srv_persist_peer_character(peer_id, false)
			var roster := store.get_roster(acc_key, false)
			var slot := CharacterRosterRules.find_slot(roster, cid)
			if slot.is_empty():
				store.complete_gm_action(aid, "failed", server_port, now, "", "char_not_found")
				continue
			var res := AuditRules.apply_action_to_slot(slot, action)
			if not bool(res.get("ok", false)):
				store.complete_gm_action(aid, "failed", server_port, now, "", str(res.get("error", "apply_failed")), res.get("before", {}), res.get("after", {}))
				continue
			var updated_slot: Dictionary = res["slot"]
			store.update_slot(acc_key, cid, updated_slot, true)
			if str(action["type"]) == "rename_character":
				store.rename_character_index(acc_key, cid, str(slot.get("name", "")), str(updated_slot.get("name", "")), true)
			elif str(action["type"]) == "change_nation":
				_srv_sync_character_nation(acc_key, cid, str(updated_slot.get("faction", "aethor")), peer_id)
			_srv_apply_slot_to_online_peer(peer_id, updated_slot)
			var notice := {
				"id": aid,
				"ts": now,
				"text": str(res["notice_text"]),
				"gm_actor": str(action["gm_actor"]),
				"action_id": aid,
			}
			if is_peer_live(peer_id):
				gm_notice_received.rpc_id(peer_id, notice)
			_srv_emit_audit(acc_key, cid, str(updated_slot.get("name", "")), "gm_action", str(action["reason"]), {
				"action_id": aid,
				"type": str(action["type"]),
				"gm_actor": str(action["gm_actor"]),
				"summary": str(res["summary"]),
				"before": res["before"],
			}, res["after"], true, "GM: %s (%s)" % [str(res["summary"]), str(action["reason"])])
			store.complete_gm_action(aid, "applied", server_port, now, str(res["summary"]), "", res["before"], res["after"])
		elif is_primary_offline_handler:
			if store.is_character_online_elsewhere(acc_key, cid, server_port, now):
				continue
			var roster := store.get_roster(acc_key, true)
			var slot := CharacterRosterRules.find_slot(roster, cid)
			if slot.is_empty():
				store.complete_gm_action(aid, "failed", server_port, now, "", "char_not_found")
				continue
			var res := AuditRules.apply_action_to_slot(slot, action)
			if not bool(res.get("ok", false)):
				store.complete_gm_action(aid, "failed", server_port, now, "", str(res.get("error", "apply_failed")), res.get("before", {}), res.get("after", {}))
				continue
			var updated_slot: Dictionary = res["slot"]
			store.update_slot(acc_key, cid, updated_slot, true)
			if str(action["type"]) == "rename_character":
				store.rename_character_index(acc_key, cid, str(slot.get("name", "")), str(updated_slot.get("name", "")), true)
			elif str(action["type"]) == "change_nation":
				_srv_sync_character_nation(acc_key, cid, str(updated_slot.get("faction", "aethor")), 0)
			var notice := {
				"id": aid,
				"ts": now,
				"text": str(res["notice_text"]),
				"gm_actor": str(action["gm_actor"]),
				"action_id": aid,
			}
			store.queue_gm_notice(acc_key, cid, notice)
			_srv_emit_audit(acc_key, cid, str(updated_slot.get("name", "")), "gm_action", str(action["reason"]), {
				"action_id": aid,
				"type": str(action["type"]),
				"gm_actor": str(action["gm_actor"]),
				"summary": str(res["summary"]),
				"before": res["before"],
			}, res["after"], true, "GM: %s (%s)" % [str(res["summary"]), str(action["reason"])])
			store.complete_gm_action(aid, "applied", server_port, now, str(res["summary"]), "", res["before"], res["after"])


## Server-wide GM control actions for production Sunday Castle War operations.
func _srv_apply_castle_war_gm_action(store: ServerStore, action: Dictionary, aid: String, now: int) -> void:
	var atype := str(action["type"])
	var params: Dictionary = action.get("params", {})
	var before := {
		"castle_box": castle_box,
		"war_active": _mmo_war_active,
		"enlisted_count": (_castle_war.get("enlisted_guilds", {}) as Dictionary).size(),
		"champion": (_castle_war.get("champion", {}) as Dictionary).duplicate(true),
	}
	var summary := ""
	match atype:
		"castle_war_status":
			var aw: Dictionary = _castle_war.get("active_war", {})
			summary = "box=%d active=%s enlisted=%d champ=%s scores=%s" % [
				castle_box, str(_mmo_war_active), (_castle_war.get("enlisted_guilds", {}) as Dictionary).size(),
				str((_castle_war.get("champion", {}) as Dictionary).get("nation", "")),
				str(aw.get("scores", {})),
			]
		"castle_war_start":
			if _mmo_war_active:
				store.complete_gm_action(aid, "failed", server_port, now, "", "war_already_active", before, before)
				return
			var dry := bool(params.get("dry_run", true))
			var dur := clampi(int(params.get("duration_sec", WarScheduleRules.DURATION_SECONDS)), 30, 7200)
			_mmo_begin_war(dry, dur, true)
			summary = "Castle War started (dry_run=%s, duration=%ds)" % [str(dry), dur]
		"castle_war_end":
			if not _mmo_war_active:
				store.complete_gm_action(aid, "failed", server_port, now, "", "war_not_active", before, before)
				return
			_mmo_end_war()
			summary = "Castle War ended by GM"
		"castle_war_set_box":
			if params.has("set"):
				castle_box = clampi(int(params["set"]), 0, 2_000_000_000)
			else:
				castle_box = clampi(castle_box + int(params.get("delta", 0)), 0, 2_000_000_000)
			_srv_sync_economy(true)
			_castle_sync_dirty = true
			_push_castle_state()
			summary = "Castle Box %d -> %d" % [int(before["castle_box"]), castle_box]
		"castle_war_set_champion":
			var nat := str(params.get("nation", "")).strip_edges().to_lower()
			if nat.is_empty() or nat == "none" or nat == "clear":
				_castle_war["champion"] = CastleWarRules.create_champion_state()
				summary = "Champion buff cleared"
			elif CastleWarRules.valid_nation(nat):
				var exp := int(params.get("expires_at", WarScheduleRules.next_start(now)))
				_castle_war["champion"] = {"nation": nat, "won_at": now, "expires_at": maxi(now + 60, exp), "slot_start": WarScheduleRules.last_start(now)}
				summary = "Champion set to %s until %d" % [nat, int((_castle_war["champion"] as Dictionary)["expires_at"])]
			else:
				store.complete_gm_action(aid, "failed", server_port, now, "", "invalid_nation", before, before)
				return
			_srv_save_castle_war(true)
			_srv_refresh_all_pawn_growth()
			_castle_sync_dirty = true
			_push_castle_state()
		_:
			store.complete_gm_action(aid, "failed", server_port, now, "", "unknown_action_type", before, before)
			return
	var after := {
		"castle_box": castle_box,
		"war_active": _mmo_war_active,
		"enlisted_count": (_castle_war.get("enlisted_guilds", {}) as Dictionary).size(),
		"champion": (_castle_war.get("champion", {}) as Dictionary).duplicate(true),
	}
	store.complete_gm_action(aid, "applied", server_port, now, summary, "", before, after)


## Autotest-only helper RPC so the headless `castle-war` scenario can drive
## cutoff/start/end/box transitions deterministically without touching production.
@rpc("any_peer", "call_remote", "reliable")
func server_autotest_castle_war_cmd(cmd: String, arg: Dictionary = {}) -> void:
	if not (is_server and multiplayer.is_server() and autotest and mmorpg):
		return
	match cmd:
		"seed_box":
			castle_box = maxi(0, int(arg.get("amount", 0)))
			_push_castle_state()
		"lock_rosters":
			_srv_ensure_guilds_loaded()
			_castle_war = CastleWarRules.lock_rosters(_castle_war, _guilds)
			_push_castle_state()
		"begin_war":
			_mmo_begin_war(bool(arg.get("dry_run", false)), int(arg.get("duration_sec", 120)), true)
			_push_castle_state()
		"end_war":
			_mmo_end_war()
		"grant_gold":
			var sender := multiplayer.get_remote_sender_id()
			if players.has(sender):
				var w := _server_wallet(sender)
				w["gold"] = mini(GOLD_CAP, int(w["gold"]) + int(arg.get("amount", 0)))
				_push_wallet(sender)


## --- Client & Server Bug Reports + Self Activity Log + GM Notices -----------
func _note_bug_feedback(message: String) -> void:
	var clean := message.strip_edges()
	if clean.is_empty():
		return
	_recent_bug_feedback.append(clean.substr(0, 140))
	while _recent_bug_feedback.size() > 8:
		_recent_bug_feedback.pop_front()


func _collect_client_bug_diag() -> Dictionary:
	var pos := {"x": 0.0, "y": 0.0, "z": 0.0}
	var lp := _pawn_by_id(local_peer_id())
	if lp != null and is_instance_valid(lp):
		var p: Vector3 = lp.global_position
		pos = {"x": snappedf(p.x, 0.1), "y": snappedf(p.y, 0.1), "z": snappedf(p.z, 0.1)}
	var fb: Array = []
	for line in _recent_bug_feedback:
		fb.append(line)
	return {
		"player_pos": pos,
		"dungeon_floor": my_dungeon_floor,
		"dungeon_pvp": my_dungeon_pvp,
		"recent_feedback": fb,
	}


func _sanitize_bug_clip_json(clip_json: String) -> String:
	if clip_json.is_empty():
		return ""
	var decoded := BugClipRules.decode_clip_json(clip_json)
	return BugClipRules.encode_clip_json(decoded)


func request_submit_bug_report(host: String, category: String, title: String, body: String, screenshot_b64: String = "", clip_json: String = "") -> void:
	if preview or (not is_client_connected() and host.is_empty()):
		bug_report_result.emit(false, "", "server_unreachable")
		return
	var clean_shot := BugReportRules.sanitize_screenshot_b64(screenshot_b64)
	var clean_clip := _sanitize_bug_clip_json(clip_json)
	var extra_diag := _collect_client_bug_diag()
	if is_client_connected() and not _roster_mode:
		var upload_id := ""
		if not clean_clip.is_empty():
			var chunks := BugClipRules.split_chunks(clean_clip)
			if not chunks.is_empty():
				upload_id = "wc_%d_%d" % [Time.get_ticks_msec(), _next_clip_upload_seq]
				_next_clip_upload_seq += 1
				var total := chunks.size()
				for i in total:
					submit_bug_clip_chunk.rpc_id(1, upload_id, i, total, str(chunks[i]))
					bug_report_progress.emit(i + 1, total)
		submit_bug_report_world.rpc_id(1, category, title, body, clean_shot, upload_id, extra_diag)
		return
	_start_roster_op(host, {
		"kind": "bug_report",
		"char_id": my_char_id,
		"category": category,
		"title": title,
		"body": body,
		"screenshot_b64": clean_shot,
		"clip_json": clean_clip,
		"extra_diag": extra_diag,
	})


func request_my_activity_log() -> void:
	if preview or not is_client_connected() or _roster_mode:
		activity_log_received.emit(my_activity_log)
		return
	request_my_activity_log_rpc.rpc_id(1)


func _srv_prune_bug_clip_uploads() -> void:
	var now := unix_now()
	var stale: Array = []
	for k in _bug_clip_uploads.keys():
		var rec: Variant = _bug_clip_uploads[k]
		if typeof(rec) != TYPE_DICTIONARY or now - int((rec as Dictionary).get("created_at", 0)) > BugClipRules.UPLOAD_TTL_SECONDS:
			stale.append(k)
	for k in stale:
		_bug_clip_uploads.erase(k)


func _srv_accept_bug_clip_chunk(sender: int, upload_id: String, chunk_idx: int, total_chunks: int, chunk_str: String) -> void:
	var uid := upload_id.strip_edges().substr(0, 48)
	if uid.is_empty():
		return
	if total_chunks <= 0 or total_chunks > BugClipRules.MAX_CHUNKS:
		return
	if chunk_idx < 0 or chunk_idx >= total_chunks:
		return
	if chunk_str.length() > BugClipRules.CHUNK_SIZE + 64:
		return
	_srv_prune_bug_clip_uploads()
	var key := "%d:%s" % [sender, uid]
	if not _bug_clip_uploads.has(key):
		if _bug_clip_uploads.size() >= BugClipRules.MAX_PENDING_UPLOADS:
			return
		_bug_clip_uploads[key] = {
			"peer": sender,
			"created_at": unix_now(),
			"total": total_chunks,
			"chunks": {},
		}
	var rec: Dictionary = _bug_clip_uploads[key]
	if int(rec.get("total", 0)) != total_chunks:
		return
	var chunks: Dictionary = rec["chunks"]
	chunks[chunk_idx] = chunk_str


func _srv_consume_bug_clip(sender: int, upload_id: String) -> Dictionary:
	var uid := upload_id.strip_edges().substr(0, 48)
	if uid.is_empty():
		return {"clip_json": "", "summary": {}}
	var key := "%d:%s" % [sender, uid]
	if not _bug_clip_uploads.has(key):
		return {"clip_json": "", "summary": {}}
	var rec: Dictionary = _bug_clip_uploads[key]
	_bug_clip_uploads.erase(key)
	var total := int(rec.get("total", 0))
	var raw_json := BugClipRules.reassemble_chunks(rec.get("chunks", {}), total)
	if raw_json.is_empty():
		return {"clip_json": "", "summary": {}}
	var decoded := BugClipRules.decode_clip_json(raw_json)
	var clean_json := BugClipRules.encode_clip_json(decoded)
	if clean_json.is_empty():
		return {"clip_json": "", "summary": {}}
	return {"clip_json": clean_json, "summary": BugClipRules.clip_summary(decoded)}


@rpc("any_peer", "call_remote", "reliable")
func submit_bug_clip_chunk(upload_id: String, chunk_idx: int, total_chunks: int, chunk_str: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender) or not players.has(sender):
		return
	_srv_accept_bug_clip_chunk(sender, upload_id, chunk_idx, total_chunks, chunk_str)


@rpc("any_peer", "call_remote", "reliable")
func roster_bug_clip_chunk(upload_id: String, chunk_idx: int, total_chunks: int, chunk_str: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_srv_accept_bug_clip_chunk(sender, upload_id, chunk_idx, total_chunks, chunk_str)


func _srv_record_bug_report(acc_key: String, cid: String, slot: Dictionary, zone_id: String, category: String, title: String, body: String, screenshot_b64: String = "", clip_json: String = "", video_meta: Dictionary = {}, extra_diag: Dictionary = {}) -> Dictionary:
	var now := unix_now()
	var last_ts := int(_bug_last_submit.get(acc_key, 0))
	var check := BugReportRules.validate_submission(category, title, body, last_ts, now)
	if not bool(check.get("ok", false)):
		return check
	_bug_last_submit[acc_key] = now
	var tid := "bug_%d_%d_%d" % [now, server_port, _next_bug_seq]
	_next_bug_seq += 1
	var store := _srv_ensure_store()
	var recent := store.get_activity(acc_key, cid, 10)
	var snap := BugReportRules.build_snapshot(slot, acc_key, BUILD_ID, server_port, zone_id, recent, extra_diag)
	var cname := str(slot.get("name", ""))
	var clean_shot := BugReportRules.sanitize_screenshot_b64(screenshot_b64)
	var saved_clip := false
	if not clip_json.is_empty():
		saved_clip = store.save_bug_clip(tid, clip_json, now)
	var ticket := BugReportRules.make_ticket(
		tid, acc_key, cid, cname,
		str(check["category"]), str(check["title"]), str(check["body"]),
		snap, now, clean_shot, video_meta if saved_clip else {}
	)
	store.add_bug_report(ticket)
	_srv_emit_audit(acc_key, cid, cname, "bug_report", str(check["title"]), {
		"ticket_id": tid,
		"category": str(check["category"]),
		"has_screenshot": not clean_shot.is_empty(),
		"has_video": saved_clip,
		"video_frames": int(video_meta.get("frames", 0)) if saved_clip else 0,
	}, AuditRules.slot_summary(slot) if not slot.is_empty() else {}, true, "Bug reported: %s (%s)" % [str(check["title"]), tid])
	return {"ok": true, "ticket_id": tid, "error": ""}


@rpc("any_peer", "call_remote", "reliable")
func submit_bug_report_world(category: String, title: String, body: String, screenshot_b64: String = "", clip_upload_id: String = "", client_diag: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender) or not players.has(sender):
		return
	_srv_persist_peer_character(sender, false)
	var acc_key := str(_peer_account_keys.get(sender, ""))
	var cid := str(_peer_char_ids.get(sender, ""))
	var roster := _srv_load_account_roster(acc_key, false)
	var slot := CharacterRosterRules.find_slot(roster, cid)
	var clip_res := _srv_consume_bug_clip(sender, clip_upload_id)
	var diag: Dictionary = client_diag.duplicate(true) if typeof(client_diag) == TYPE_DICTIONARY else {}
	diag["dungeon_floor"] = player_dungeon_floor(sender)
	diag["dungeon_pvp"] = player_dungeon_pvp(sender)
	for p in _live_pawns():
		if p.peer_id == sender:
			var gp: Vector3 = p.global_position
			diag["player_pos"] = {"x": snappedf(gp.x, 0.1), "y": snappedf(gp.y, 0.1), "z": snappedf(gp.z, 0.1)}
			break
	var res := _srv_record_bug_report(
		acc_key, cid, slot, player_zone(sender), category, title, body, screenshot_b64,
		str(clip_res.get("clip_json", "")), clip_res.get("summary", {}), diag
	)
	bug_report_reply.rpc_id(sender, bool(res.get("ok", false)), str(res.get("ticket_id", "")), str(res.get("error", "")))


@rpc("any_peer", "call_remote", "reliable")
func roster_bug_report_request(p_auth_ticket: String, p_fallback_name: String, char_id: String, category: String, title: String, body: String, screenshot_b64: String = "", clip_upload_id: String = "", client_diag: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var acc := _srv_resolve_roster_account(p_auth_ticket, p_fallback_name)
	if not bool(acc["ok"]):
		_srv_consume_bug_clip(sender, clip_upload_id)
		roster_bug_report_reply.rpc_id(sender, false, "", str(acc["error"]))
		return
	var acc_key := str(acc["key"])
	var roster := _srv_load_account_roster(acc_key, true)
	var slot := CharacterRosterRules.find_slot(roster, char_id)
	if slot.is_empty() and not roster.is_empty():
		slot = roster[0]
	var cid := str(slot.get("id", char_id))
	var clip_res := _srv_consume_bug_clip(sender, clip_upload_id)
	var diag: Dictionary = client_diag.duplicate(true) if typeof(client_diag) == TYPE_DICTIONARY else {}
	var res := _srv_record_bug_report(
		acc_key, cid, slot, str(slot.get("zone_id", ZoneRules.ZONE_CASTLE)), category, title, body, screenshot_b64,
		str(clip_res.get("clip_json", "")), clip_res.get("summary", {}), diag
	)
	roster_bug_report_reply.rpc_id(sender, bool(res.get("ok", false)), str(res.get("ticket_id", "")), str(res.get("error", "")))


@rpc("authority", "call_remote", "reliable")
func bug_report_reply(ok: bool, ticket_id: String, err_code: String) -> void:
	bug_report_result.emit(ok, ticket_id, err_code)


@rpc("authority", "call_remote", "reliable")
func roster_bug_report_reply(ok: bool, ticket_id: String, err_code: String) -> void:
	_roster_mode = false
	_roster_pending_op = {}
	close_peer()
	bug_report_result.emit(ok, ticket_id, err_code)


@rpc("any_peer", "call_remote", "reliable")
func request_my_activity_log_rpc() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not is_peer_connected(sender) or not players.has(sender):
		return
	var acc_key := str(_peer_account_keys.get(sender, ""))
	var cid := str(_peer_char_ids.get(sender, ""))
	var entries := _srv_ensure_store().get_activity(acc_key, cid, 30)
	my_activity_log_reply.rpc_id(sender, entries)


@rpc("authority", "call_remote", "reliable")
func my_activity_log_reply(entries: Array) -> void:
	my_activity_log = entries.duplicate(true)
	activity_log_received.emit(my_activity_log)


func _maybe_gm_race_toast() -> void:
	if autotest or preview or is_server or _gm_race_toast_shown:
		return
	_gm_race_toast_shown = true
	var now := int(Time.get_unix_time_from_system())
	var key := GmRaceRules.toast_key(now)
	var text := Locale.line(lang, key)
	if key == "gm_race_toast_season":
		text = text % GmRaceRules.season_day(now)
	social_toast_received.emit("gm_race", {"text": text})


@rpc("authority", "call_remote", "reliable")
func gm_notice_received(notice: Dictionary) -> void:
	var text := str(notice.get("text", "")).strip_edges()
	if text.is_empty():
		return
	social_toast_received.emit("gm_notice", notice.duplicate(true))
	mmorpg_feedback.emit("[GM] %s" % text)


## ============================================================================
## Castle Battle Map (2-ring, 3 gates), Relic Carry/Steal & Demo War Room (7780)
## ============================================================================

func uses_war_castle_at_origin() -> bool:
	return (preview and castle_preview) or war_demo


func uses_war_castle_relic_rules() -> bool:
	return uses_war_castle_at_origin() or (is_mmorpg_active() and my_zone_id == ZoneRules.ZONE_WAR)


func current_relic_carry_state() -> Dictionary:
	if preview or (is_server and multiplayer.is_server()):
		return _relic_carry
	return c_relic_carry


func current_war_demo_room() -> Dictionary:
	if is_server and multiplayer.is_server():
		return _war_demo_room
	return c_war_demo_room


func is_war_demo_lobby() -> bool:
	return war_demo and str(current_war_demo_room().get("phase", "")) == WarDemoRoomRules.PHASE_LOBBY


func is_war_demo_running() -> bool:
	return war_demo and str(current_war_demo_room().get("phase", "")) == WarDemoRoomRules.PHASE_RUNNING


func is_war_demo_ended() -> bool:
	return war_demo and str(current_war_demo_room().get("phase", "")) == WarDemoRoomRules.PHASE_ENDED


func is_relic_carrier(pawn_id: int) -> bool:
	if not uses_war_castle_relic_rules():
		return false
	return RelicCarryRules.is_carrier(current_relic_carry_state(), pawn_id)


func carrier_speed_mult(pawn_id: int) -> float:
	if not uses_war_castle_relic_rules():
		return 1.0
	return RelicCarryRules.carrier_speed_mult(current_relic_carry_state(), pawn_id)


func carrier_blocks_stealth(pawn_id: int) -> bool:
	if not uses_war_castle_relic_rules():
		return false
	return RelicCarryRules.blocks_stealth(current_relic_carry_state(), pawn_id)


func init_solo_war_castle() -> void:
	_relic_carry = RelicCarryRules.create_state(0.0)
	c_relic_carry = _relic_carry.duplicate(true)
	_relic_carry_sync_accum = 0.0
	relic_carry_changed.emit()


func _step_solo_war_castle(capped: float) -> void:
	var pawns := _live_pawns()
	var snaps: Array = []
	for pawn in pawns:
		if pawn.is_clone:
			continue
		if pawn.is_mob and not bool(pawn.info.get("war_bot", false)):
			continue
		snaps.append({
			"id": int(pawn.owner_id),
			"name": str(pawn.info.get("name", "Hero")),
			"nation": str(pawn.info.get("faction", my_faction)),
			"pos": pawn.position,
			"alive": bool(pawn.alive),
		})
	var res := RelicCarryRules.step(_relic_carry, snaps, capped)
	_relic_carry = res["state"]
	c_relic_carry = _relic_carry.duplicate(true)
	var ev := str(res["event"])
	if not ev.is_empty():
		_announce_relic_carry_event(ev, str(res["event_nation"]), str(res["event_actor"]))
	if bool(res["changed"]):
		relic_carry_changed.emit()


func on_war_castle_pawn_damaged(victim_id: int) -> void:
	if not (preview or (is_server and multiplayer.is_server())):
		return
	var res := RelicCarryRules.interrupt_channel_on_damage(_relic_carry, victim_id)
	if bool(res["interrupted"]):
		_relic_carry = res["state"]
		if preview:
			c_relic_carry = _relic_carry.duplicate(true)
			relic_carry_changed.emit()
		else:
			_srv_broadcast_relic_carry_state()


func on_war_castle_pawn_died(victim_id: int, killer_id: int, death_pos: Vector3) -> void:
	if not (preview or (is_server and multiplayer.is_server())):
		return
	var changed := false
	var drop := RelicCarryRules.drop_relic_from_carrier(_relic_carry, victim_id, death_pos)
	if bool(drop["dropped"]):
		_relic_carry = drop["state"]
		changed = true
		_announce_relic_carry_event("dropped", "", "")
	if killer_id > 0 and killer_id != victim_id:
		var killer_pawn := _pawn_node(killer_id)
		var knat := str(killer_pawn.info.get("faction", "")) if killer_pawn != null else ""
		if RelicCarryRules.valid_nation(knat):
			_relic_carry = RelicCarryRules.record_kill(_relic_carry, knat)
			changed = true
	if war_demo and is_server and multiplayer.is_server():
		_war_demo_room = WarDemoRoomRules.record_kd(_war_demo_room, killer_id, victim_id)
		_srv_broadcast_war_demo_state()
	if changed:
		if preview:
			c_relic_carry = _relic_carry.duplicate(true)
			relic_carry_changed.emit()
		else:
			_srv_broadcast_relic_carry_state()


func _announce_relic_carry_event(ev: String, nat: String, actor: String) -> void:
	var nname := nation_name(nat) if RelicCarryRules.valid_nation(nat) else ""
	var msg := ""
	match ev:
		"picked_up":
			msg = "Relíquia capturada por %s (%s)! Levem à base ou matem para roubar!" % [actor, nname]
		"stolen":
			msg = "Relíquia ROUBADA do chão por %s (%s)!" % [actor, nname]
		"dropped":
			msg = "O portador caiu! A Relíquia está no chão (5s para roubar · volta ao centro em 20s)."
		"returned":
			msg = "A Relíquia voltou ao Altar Central da Praça!"
		"delivered":
			var sc: Dictionary = _relic_carry.get("scores", {})
			msg = "%s entregou a Relíquia na base de %s! (%d/%d)" % [actor, nname, int(sc.get(nat, 0)), RelicCarryRules.WIN_DELIVERIES]
		"respawned":
			msg = "Nova Relíquia apareceu no Altar Central!"
		"won":
			msg = "VITÓRIA DE %s! %s entregou a 3ª Relíquia e venceu a Guerra do Castelo!" % [nname.to_upper(), actor]
	if msg.is_empty():
		return
	if preview:
		chat_received.emit("Sistema", "sys", msg, false)
	elif is_server and multiplayer.is_server():
		system_chat(msg)


func _srv_sync_war_demo_nations_to_roster() -> void:
	var room_players: Dictionary = _war_demo_room.get("players", {})
	for pid_v in room_players.keys():
		var pid := int(pid_v)
		var nat := str((room_players[pid_v] as Dictionary).get("nation", "drakhar"))
		if players.has(pid):
			players[pid]["faction"] = nat
		var pawn := _pawn_node(pid)
		if pawn != null and typeof(pawn.info) == TYPE_DICTIONARY:
			pawn.info["faction"] = nat
	_sync_players()


func _srv_on_war_demo_peer_joined(peer_id: int, clean_name: String, class_code: String) -> void:
	_war_demo_room = WarDemoRoomRules.add_player(_war_demo_room, peer_id, clean_name, class_code)
	_srv_sync_war_demo_nations_to_roster()
	_srv_broadcast_war_demo_state()


func _srv_on_war_demo_peer_left(peer_id: int) -> void:
	var pawn := _pawn_node(peer_id)
	var dpos := pawn.global_position if pawn != null else Vector3.ZERO
	var drop := RelicCarryRules.drop_relic_from_carrier(_relic_carry, peer_id, dpos)
	if bool(drop["dropped"]):
		_relic_carry = drop["state"]
		_announce_relic_carry_event("dropped", "", "")
		_srv_broadcast_relic_carry_state()
	_war_demo_room = WarDemoRoomRules.remove_player(_war_demo_room, peer_id)
	_srv_sync_war_demo_nations_to_roster()
	_srv_broadcast_war_demo_state()


func _srv_start_war_demo_match() -> void:
	_war_demo_room = WarDemoRoomRules.start_match(_war_demo_room)
	_relic_carry = RelicCarryRules.create_state(0.0)
	_srv_sync_war_demo_nations_to_roster()
	var now := sim_clock
	var room_players: Dictionary = _war_demo_room.get("players", {})
	for pid_v in room_players.keys():
		var pid := int(pid_v)
		var nat := str((room_players[pid_v] as Dictionary).get("nation", "drakhar"))
		var pawn := _pawn_node(pid)
		if pawn != null:
			pawn._server_revive(now + RelicCarryRules.SPAWN_SHIELD_SEC)
			pawn.position = WarCastleLayout.spawn_point(pid, nat, 0.0)
			pawn.rotation.y = WarCastleLayout.spawn_yaw(nat)
			pawn.velocity = Vector3.ZERO
			pawn.intent = Vector2.ZERO
			pawn._note_position("teleport")
	_srv_broadcast_war_demo_state()
	_srv_broadcast_relic_carry_state()
	system_chat("Guerra Demo iniciada! Primeiro a entregar 3 Relíquias na própria base vence!")


func _srv_return_war_demo_lobby() -> void:
	_war_demo_room = WarDemoRoomRules.return_to_lobby(_war_demo_room)
	_relic_carry = RelicCarryRules.create_state(0.0)
	_srv_sync_war_demo_nations_to_roster()
	var now := sim_clock
	for pid_v in players.keys():
		var pid := int(pid_v)
		var pawn := _pawn_node(pid)
		if pawn != null:
			pawn._server_revive(now + 1.0)
			var lpos := WarCastleLayout.lobby_spawn_point(pid, 0.0)
			pawn.position = lpos
			pawn.rotation.y = atan2(-lpos.x, -lpos.z)
			pawn.velocity = Vector3.ZERO
			pawn.intent = Vector2.ZERO
			pawn._note_position("teleport")
	_srv_broadcast_war_demo_state()
	_srv_broadcast_relic_carry_state()


func _step_war_demo_server(capped: float) -> void:
	var pawns := _live_pawns()
	var phase := str(_war_demo_room.get("phase", WarDemoRoomRules.PHASE_LOBBY))
	var running := phase == WarDemoRoomRules.PHASE_RUNNING
	var move_phase := "em_jogo" if phase != WarDemoRoomRules.PHASE_ENDED else "encerrada"

	for pawn in pawns:
		pawn._server_move_step(capped, sim_clock, move_phase)
	for pawn in pawns:
		pawn._server_swing_step(sim_clock, running)
	for pawn in pawns:
		pawn._server_cast_step(sim_clock, running)
	if running:
		for pawn in pawns:
			pawn._server_respawn_step(sim_clock)
	for pawn in pawns:
		pawn._clone_ai_step(sim_clock, running)
	for pawn in pawns:
		pawn._server_status_step(capped, sim_clock)

	if phase == WarDemoRoomRules.PHASE_LOBBY:
		var lres := WarDemoRoomRules.step_lobby(_war_demo_room, capped)
		_war_demo_room = lres["state"]
		if bool(lres["auto_start"]):
			_srv_start_war_demo_match()
		else:
			_war_demo_sync_accum += capped
			if bool(lres["changed"]) and _war_demo_sync_accum >= 0.25:
				_war_demo_sync_accum = 0.0
				_srv_broadcast_war_demo_state()
	elif running:
		var snaps: Array = []
		for pawn in pawns:
			if pawn.is_mob or pawn.is_clone:
				continue
			snaps.append({
				"id": int(pawn.owner_id),
				"name": str(pawn.info.get("name", "Hero")),
				"nation": str(pawn.info.get("faction", "drakhar")),
				"pos": pawn.position,
				"alive": bool(pawn.alive),
			})
		var res := RelicCarryRules.step(_relic_carry, snaps, capped)
		_relic_carry = res["state"]
		var ev := str(res["event"])
		if not ev.is_empty():
			_announce_relic_carry_event(ev, str(res["event_nation"]), str(res["event_actor"]))
		if ev == "won":
			_war_demo_room = WarDemoRoomRules.end_match(_war_demo_room, str(_relic_carry["winner"]))
			_srv_broadcast_war_demo_state()
			_srv_broadcast_relic_carry_state()
		else:
			_relic_carry_sync_accum += capped
			if bool(res["changed"]) and (not ev.is_empty() or _relic_carry_sync_accum >= 0.15):
				_relic_carry_sync_accum = 0.0
				_srv_broadcast_relic_carry_state()

	_resolve_projectiles(capped)
	_resolve_blasts()
	_pawn_sync_accum += capped
	if _pawn_sync_accum >= PAWN_SYNC_INTERVAL:
		_pawn_sync_accum = 0.0
		_broadcast_pawn_states()


func _srv_broadcast_war_demo_state() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	c_war_demo_room = _war_demo_room.duplicate(true)
	for pid in live_peers():
		sync_war_demo_room_state.rpc_id(pid, _war_demo_room)
	war_demo_room_changed.emit()


func _srv_broadcast_relic_carry_state() -> void:
	if not (is_server and multiplayer.is_server()):
		return
	c_relic_carry = _relic_carry.duplicate(true)
	for pid in live_peers():
		sync_relic_carry_state.rpc_id(pid, _relic_carry)
	relic_carry_changed.emit()


func request_demo_set_ready(is_ready: bool) -> void:
	if war_demo and not is_server and multiplayer.multiplayer_peer != null:
		server_demo_set_ready.rpc_id(1, is_ready)


func request_demo_start_now() -> void:
	if war_demo and not is_server and multiplayer.multiplayer_peer != null:
		server_demo_start_now.rpc_id(1)


func request_demo_return_lobby() -> void:
	if war_demo and not is_server and multiplayer.multiplayer_peer != null:
		server_demo_return_lobby.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_demo_set_ready(is_ready: bool) -> void:
	if not (multiplayer.is_server() and war_demo):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_war_demo_room = WarDemoRoomRules.set_ready(_war_demo_room, sender, is_ready)
	_srv_broadcast_war_demo_state()


@rpc("any_peer", "call_remote", "reliable")
func server_demo_start_now() -> void:
	if not (multiplayer.is_server() and war_demo):
		return
	var sender := multiplayer.get_remote_sender_id()
	var chk := WarDemoRoomRules.can_leader_start(_war_demo_room, sender)
	if not bool(chk["ok"]):
		return
	_srv_start_war_demo_match()


@rpc("any_peer", "call_remote", "reliable")
func server_demo_return_lobby() -> void:
	if not (multiplayer.is_server() and war_demo):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if str(_war_demo_room.get("phase", "")) == WarDemoRoomRules.PHASE_ENDED:
		_srv_return_war_demo_lobby()


@rpc("authority", "call_remote", "reliable")
func sync_war_demo_room_state(payload: Dictionary) -> void:
	c_war_demo_room = WarDemoRoomRules.sanitize_state(payload)
	if war_demo and multiplayer.multiplayer_peer != null:
		var me := multiplayer.get_unique_id()
		var rp: Dictionary = c_war_demo_room.get("players", {})
		if rp.has(me):
			var nat := str((rp[me] as Dictionary).get("nation", ""))
			if RelicCarryRules.valid_nation(nat):
				my_faction = nat
	war_demo_room_changed.emit()


@rpc("authority", "call_remote", "reliable")
func sync_relic_carry_state(payload: Dictionary) -> void:
	c_relic_carry = RelicCarryRules.sanitize_state(payload)
	relic_carry_changed.emit()


