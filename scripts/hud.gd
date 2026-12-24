extends Control
## The milestone-2/3 HUD: live portrait HP/MP from the local pawn, the war
## scoreboard with the synced round clock, the relic objective bar, minimap,
## chat, the ten-slot skill bar (Golpe plus the class kit, with Auto on
## Golpe), the end banner and the EXP bar. Everything is built in code so
## the scene stays trivial. Panels pin to the window edges. Four blocks can
## be dragged for this visit. A locked pawn keeps the target plate.

const PANEL := Color(0.07, 0.07, 0.09, 0.82)
const PANEL_LINE := Color(0.9, 0.9, 0.95, 0.25)
const GOLD := Color(1.0, 0.85, 0.4)
const READY_BORDER := Color(1.0, 0.88, 0.48, 0.75)
## One skill bar slot is this big, so the icon, name and MP cost each get
## their own band without overlapping.
const SLOT_SIZE := 64.0
## The ready palette: Golpe warm gold, the five class slots vivid and bright,
## the inactive 7-0 translucent outlines. A slot only darkens on cooldown.
const SLOT_TINTS := [
	Color(0.56, 0.42, 0.14, 0.96), Color(0.20, 0.40, 0.70, 0.96), Color(0.45, 0.22, 0.62, 0.96),
	Color(0.64, 0.24, 0.16, 0.96), Color(0.16, 0.52, 0.34, 0.96), Color(0.16, 0.46, 0.66, 0.96),
	Color(0.08, 0.09, 0.12, 0.42), Color(0.08, 0.09, 0.12, 0.42), Color(0.08, 0.09, 0.12, 0.42),
	Color(0.08, 0.09, 0.12, 0.42),
]
const SLOT_EMPTY_BORDER := Color(0.9, 0.9, 0.95, 0.22)
## The slot lights up with this border while its key is held for aiming.
const HELD_BORDER := Color(1.0, 0.98, 0.72, 1.0)
## Not enough MP turns the cost red instead of darkening the slot.
const NO_MP := Color(1.0, 0.32, 0.28)
const COST_OK := Color(0.74, 0.92, 1.0)
const EDGE := 12.0
const CHAT_SIZE := Vector2(430, 240)
const CHAT_BOTTOM := 100.0
const SKILL_BOTTOM := 22.0
const GRIP_SIZE := 16.0

var chat_nation_tab := false
var chat_guild_tab := false
var chat_party_tab := false
var chat_dm_tab := false
var chat_trade_tab := false
var _chat_dm_target := ""
var minimap: Minimap
var score_blue: Label
var score_red: Label
var score_uni: Label
var timer_label: Label
var relic_bar: ProgressBar
var relic_label: Label
var coords_label: Label
var ping_label: Label
var _ping_accum := 0.0
var chat_log: RichTextLabel
var chat_input: LineEdit
var chat_mic: Button
var _voice_hud: VoiceHudUI
var chat_tab_all: Button
var chat_tab_nation: Button
var chat_tab_guild: Button
var chat_tab_party: Button
var chat_tab_dm: Button
var chat_tab_trade: Button
var hp_bar: ProgressBar
var hp_text: Label
var mp_bar: ProgressBar
var mp_text: Label
var portrait_name: Label
var helmet_button: Button
var status_row: HFlowContainer
var target_panel: PanelContainer
var target_name_label: Label
var target_hp_bar: ProgressBar
var target_hp_text: Label
var target_mp_bar: ProgressBar
var target_mp_text: Label
var target_status_label: Label
var party_block: Control
var party_panel: PanelContainer
var party_header: Label
var party_buff_label: Label
var party_rows: VBoxContainer
var _party_sig := ""
var _status_row_sig := ""
var _cached_tower_floor := -1
var _cached_tower_spec: Dictionary = {}
var _portal_open_box: StyleBoxFlat
var _portal_locked_box: StyleBoxFlat
var _portal_pill_state := -1
var target_stripe: ColorRect
var target_clear: Button
var auto_button: Button
var _slide_slot := -1
var banner_panel: PanelContainer
var banner_title: Label
var banner_reason: Label
var banner_score: Label
var banner_countdown: Label
var banner_title_text := ""

## Skill bar: per slot, the overlay rectangle and the remaining-seconds label.
var slot_overlays: Array = []
var slot_labels: Array = []
var slot_styleboxes: Array = []
var slot_cooldowns: Array = []
var slot_skills: Array = []
var slot_panels: Array = []
var slot_cost_labels: Array = []
var slot_name_labels: Array = []
var slot_potion_marks: Array = []
var gold_label: Label
var _gold_view := 0.0
var tooltip: PanelContainer
var local_pawn: CharacterBody3D
var self_block: Control
var portrait_panel: PanelContainer
var target_block: Control
var chat_block: Control
var chat_panel: PanelContainer
var skill_block: Control
var _bar_class := ""
var _bar_evos := ""
var slot_lock_marks: Array = []
var score_center: CenterContainer
var score_root: VBoxContainer
var peacetime_war_center: CenterContainer
var peacetime_war_pill: PanelContainer
var peacetime_war_label: Label
var menu_row: HBoxContainer
var exp_bar: ProgressBar
var exp_caption: Label
var eth_badge_label: Label
var tower_banner_center: CenterContainer
var tower_banner_root: VBoxContainer
var tower_floor_title: Label
var tower_floor_sub: Label
var tower_portal_pill: PanelContainer
var tower_portal_label: Label
var tower_mode_pill: PanelContainer
var tower_mode_label: Label
var tower_safe_pill: PanelContainer
var tower_safe_label: Label
var boss_panel: PanelContainer
var boss_name_label: Label
var boss_hp_bar: ProgressBar
var boss_hp_text: Label
var stairs_prompt_pill: PanelContainer
var stairs_prompt_label: Label
var eth_toast_pill: PanelContainer
var eth_toast_label: Label
var _eth_toast_timer := 0.0
var _region_entry_center: CenterContainer
var _region_entry_panel: PanelContainer
var _region_entry_title: Label
var _region_entry_sub: Label
var _region_entry_timer := 0.0
var _event_banner_center: CenterContainer
var _event_banner_panel: PanelContainer
var _event_banner_title: Label
var _event_banner_sub: Label
var _event_banner_timer := 0.0
var _last_portal_open_key := ""
var _was_alive_local := true
var _cached_dungeon_key := ""
var _cached_dungeon_spec: Dictionary = {}
var _map_hint_btn: Button
var _floor_map_overlay: Control
var _floor_map_canvas: Control
var _floor_map_title: Label
var _floor_map_mode_pill: PanelContainer
var _floor_map_mode_lbl: Label
var _floor_map_open := false
var _champion_buff_pill: PanelContainer
var _champion_buff_label: Label
var _war_kd_center: CenterContainer
var _war_kd_label: Label
var _war_party_panel: PanelContainer
var _war_party_title: Label
var _war_party_voice_lbl: Label
var _war_party_list: VBoxContainer
var _war_superchat_row: HBoxContainer
var _war_superchat_input: LineEdit
var _superchat_center: CenterContainer
var _superchat_panel: PanelContainer
var _superchat_title: Label
var _superchat_body: Label
var _superchat_timer := 0.0
var capture_row: HBoxContainer
var _shot_btn: Button
var _cam_btn: Button
var _record_btn: Button
var _capture: Capture
var _webcam: WebcamOverlay
var _rec_pill: PanelContainer
var _rec_dot: Label
var _rec_time_lbl: Label
var _rec_stop_btn: Button
var _rec_pulse := 0.0
var _cap_toast_pill: PanelContainer
var _cap_toast_label: Label
var _cap_toast_timer := 0.0
var _chrome_hidden := false
var _hud_hidden_for_capture := false
var _hidden_children := {}
## Each entry is root, place, custom. custom stays on this HUD only.
var _blocks: Array = []
var _drag: Dictionary = {}
var _drag_offset := Vector2.ZERO
var _menu_buttons := {}
var _hud_panels := {}
var _active_panel_id := ""
var _quest_tracker_panel: PanelContainer
var _quest_tracker_title: Label
var _quest_tracker_toggle: Button
var _quest_tracker_body: VBoxContainer
var _quest_tracker_collapsed := false
var _compass_center: CenterContainer
var _compass_pill: PanelContainer
var _compass_arrow: _CompassArrow
var _compass_lbl: Label
var _cel_toast_center: CenterContainer
var _cel_toast_panel: PanelContainer
var _cel_toast_title: Label
var _cel_toast_sub: Label
var _cel_toast_queue: Array = []
var _cel_toast_left := 0.0
var _cel_toast_total := 3.4
var _player_menu: PlayerContextMenu
var _social_toasts: SocialToastUI
var _social_badge_lbl: Label
var _hero_badge_lbl: Label
var _demo_lobby_panel: PanelContainer
var _demo_lobby_status: Label
var _demo_lobby_roster: VBoxContainer
var _demo_ready_btn: Button
var _demo_start_btn: Button
var _war_recap_overlay: CenterContainer
var _war_recap_winner: Label
var _war_recap_scores: Label
var _war_recap_kd: VBoxContainer
var _war_recap_btn: Button
var _solo_war_pill: PanelContainer
var _solo_bots_btn: Button
var _demo_lobby_sig := ""
var _war_recap_sig := ""


func _ready() -> void:
	add_to_group("hud")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.chat_received.connect(_on_chat)
	if not Game.trade_chat_received.is_connected(_on_trade_chat):
		Game.trade_chat_received.connect(_on_trade_chat)
	if not Game.guild_chat_received.is_connected(_on_guild_chat):
		Game.guild_chat_received.connect(_on_guild_chat)
	if not Game.party_chat_received.is_connected(_on_party_chat):
		Game.party_chat_received.connect(_on_party_chat)
	if not Game.whisper_received.is_connected(_on_whisper):
		Game.whisper_received.connect(_on_whisper)
	if not Game.social_changed.is_connected(_on_social_changed):
		Game.social_changed.connect(_on_social_changed)
	if not Game.voice_note_received.is_connected(_on_voice_note):
		Game.voice_note_received.connect(_on_voice_note)
	if not Game.social_feedback.is_connected(_on_social_feedback):
		Game.social_feedback.connect(_on_social_feedback)
	if not Game.eth_shard_looted.is_connected(_on_eth_shard_looted):
		Game.eth_shard_looted.connect(_on_eth_shard_looted)
	if not Game.wallet_nft_synced.is_connected(_on_wallet_nft_synced):
		Game.wallet_nft_synced.connect(_on_wallet_nft_synced)
	if not Game.mmorpg_feedback.is_connected(_on_mmorpg_feedback):
		Game.mmorpg_feedback.connect(_on_mmorpg_feedback)
	if not Game.zone_changed.is_connected(_on_zone_changed_hud):
		Game.zone_changed.connect(_on_zone_changed_hud)
	if Game.has_signal("dungeon_floor_changed") and not Game.dungeon_floor_changed.is_connected(_on_dungeon_floor_changed_hud):
		Game.dungeon_floor_changed.connect(_on_dungeon_floor_changed_hud)
	if Game.has_signal("dungeon_mode_changed") and not Game.dungeon_mode_changed.is_connected(_on_dungeon_mode_changed_hud):
		Game.dungeon_mode_changed.connect(_on_dungeon_mode_changed_hud)
	if Game.has_signal("castle_war_state_changed") and not Game.castle_war_state_changed.is_connected(_refresh_castle_war_hud):
		Game.castle_war_state_changed.connect(_refresh_castle_war_hud)
	if Game.has_signal("war_party_changed") and not Game.war_party_changed.is_connected(_refresh_war_party_panel):
		Game.war_party_changed.connect(_refresh_war_party_panel)
	if Game.has_signal("war_superchat_received") and not Game.war_superchat_received.is_connected(_on_war_superchat):
		Game.war_superchat_received.connect(_on_war_superchat)
	if Game.has_signal("war_demo_room_changed") and not Game.war_demo_room_changed.is_connected(_refresh_war_demo_overlays):
		Game.war_demo_room_changed.connect(_refresh_war_demo_overlays)
	if Game.has_signal("relic_carry_changed") and not Game.relic_carry_changed.is_connected(_refresh_war_demo_overlays):
		Game.relic_carry_changed.connect(_refresh_war_demo_overlays)
	if not Game.progression_changed.is_connected(_refresh_tower_exp):
		Game.progression_changed.connect(_refresh_tower_exp)
	if not Game.wallet_changed.is_connected(_refresh_quest_tracker):
		Game.wallet_changed.connect(_refresh_quest_tracker)
	if not Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.connect(_on_appearance_changed)
	if not Game.quests_changed.is_connected(_refresh_quest_tracker):
		Game.quests_changed.connect(_refresh_quest_tracker)
	if not Game.wallet_changed.is_connected(_refresh_quest_tracker):
		Game.wallet_changed.connect(_refresh_quest_tracker)
	if not Game.progression_changed.is_connected(_refresh_quest_tracker):
		Game.progression_changed.connect(_refresh_quest_tracker)
	if not Game.celebration_toast.is_connected(_on_celebration_toast):
		Game.celebration_toast.connect(_on_celebration_toast)
	if not Game.settings_changed.is_connected(_on_settings_changed):
		Game.settings_changed.connect(_on_settings_changed)
	if not Game.players_changed.is_connected(_reskin_skill_bar):
		Game.players_changed.connect(_reskin_skill_bar)
	if not Game.progression_changed.is_connected(_reskin_skill_bar):
		Game.progression_changed.connect(_reskin_skill_bar)
	if not Game.dialogue_changed.is_connected(_on_dialogue_changed):
		Game.dialogue_changed.connect(_on_dialogue_changed)
	_build_portrait()
	_build_status_row()
	_build_target_frame()
	_build_scoreboard()
	_build_tower_header()
	_build_minimap()
	_build_quest_tracker()
	_build_objective_compass()
	_build_celebration_toast()
	_build_chat()
	_build_skill_bar()
	_build_menu_icons()
	_build_capture()
	_build_exp_bar()
	_build_banner()
	_build_eth_toast()
	_build_region_entry_card()
	_build_event_banner()
	_build_stairs_prompt()
	_build_party_panel()
	if Game.tower:
		var shop := preload("res://scripts/shop_ui.gd").new()
		shop.name = "Shop"
		add_child(shop)
		var castle_npc := preload("res://scripts/castle_npc_ui.gd").new()
		castle_npc.name = "CastleNpcUI"
		add_child(castle_npc)
		var npc_dialogue := preload("res://scripts/npc_dialogue_ui.gd").new()
		npc_dialogue.name = "NpcDialogueUI"
		add_child(npc_dialogue)
		var skill_tree := preload("res://scripts/skill_tree_ui.gd").new()
		skill_tree.name = "SkillTreeUI"
		add_child(skill_tree)
	else:
		var shop := preload("res://scripts/shop_ui.gd").new()
		shop.name = "Shop"
		add_child(shop)
		var castle_npc := preload("res://scripts/castle_npc_ui.gd").new()
		castle_npc.name = "CastleNpcUI"
		add_child(castle_npc)
		var npc_dialogue := preload("res://scripts/npc_dialogue_ui.gd").new()
		npc_dialogue.name = "NpcDialogueUI"
		add_child(npc_dialogue)
		var skill_tree := preload("res://scripts/skill_tree_ui.gd").new()
		skill_tree.name = "SkillTreeUI"
		add_child(skill_tree)
		var duel_ui := preload("res://scripts/duel_ui.gd").new()
		duel_ui.name = "DuelUI"
		add_child(duel_ui)
		var trade_ui := preload("res://scripts/trade_ui.gd").new()
		trade_ui.name = "TradeUI"
		add_child(trade_ui)
		var auction_ui := preload("res://scripts/auction_ui.gd").new()
		auction_ui.name = "AuctionUI"
		add_child(auction_ui)
	_build_hud_modals()
	_build_floor_map_overlay()
	_build_castle_war_hud()
	_build_war_demo_overlays()
	_voice_hud = VoiceHudUI.new()
	_voice_hud.name = "VoiceHudUI"
	add_child(_voice_hud)
	_social_toasts = SocialToastUI.new()
	_social_toasts.name = "SocialToastUI"
	add_child(_social_toasts)
	_player_menu = PlayerContextMenu.new()
	_player_menu.name = "PlayerContextMenu"
	add_child(_player_menu)
	ScreenFx.attach()
	_mouse_only_buttons(self)
	_refresh_menu_buttons()
	_refresh_social_badge()
	_refresh_hero_badge()
	_refresh_quest_tracker()
	resized.connect(_layout_all)
	call_deferred("_layout_all")


## Skill slots, chat tabs and the menu row stay on the mouse. Tab targets.
func _mouse_only_buttons(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_mouse_only_buttons(child)


func _exit_tree() -> void:
	if Game.trade_chat_received.is_connected(_on_trade_chat):
		Game.trade_chat_received.disconnect(_on_trade_chat)
	if Game.guild_chat_received.is_connected(_on_guild_chat):
		Game.guild_chat_received.disconnect(_on_guild_chat)
	if Game.party_chat_received.is_connected(_on_party_chat):
		Game.party_chat_received.disconnect(_on_party_chat)
	if Game.whisper_received.is_connected(_on_whisper):
		Game.whisper_received.disconnect(_on_whisper)
	if Game.social_changed.is_connected(_on_social_changed):
		Game.social_changed.disconnect(_on_social_changed)
	if Game.voice_note_received.is_connected(_on_voice_note):
		Game.voice_note_received.disconnect(_on_voice_note)
	if Game.social_feedback.is_connected(_on_social_feedback):
		Game.social_feedback.disconnect(_on_social_feedback)
	if Game.eth_shard_looted.is_connected(_on_eth_shard_looted):
		Game.eth_shard_looted.disconnect(_on_eth_shard_looted)
	if Game.wallet_nft_synced.is_connected(_on_wallet_nft_synced):
		Game.wallet_nft_synced.disconnect(_on_wallet_nft_synced)
	if Game.mmorpg_feedback.is_connected(_on_mmorpg_feedback):
		Game.mmorpg_feedback.disconnect(_on_mmorpg_feedback)
	if Game.zone_changed.is_connected(_on_zone_changed_hud):
		Game.zone_changed.disconnect(_on_zone_changed_hud)
	if Game.has_signal("dungeon_floor_changed") and Game.dungeon_floor_changed.is_connected(_on_dungeon_floor_changed_hud):
		Game.dungeon_floor_changed.disconnect(_on_dungeon_floor_changed_hud)
	if Game.has_signal("dungeon_mode_changed") and Game.dungeon_mode_changed.is_connected(_on_dungeon_mode_changed_hud):
		Game.dungeon_mode_changed.disconnect(_on_dungeon_mode_changed_hud)
	if Game.has_signal("castle_war_state_changed") and Game.castle_war_state_changed.is_connected(_refresh_castle_war_hud):
		Game.castle_war_state_changed.disconnect(_refresh_castle_war_hud)
	if Game.has_signal("war_party_changed") and Game.war_party_changed.is_connected(_refresh_war_party_panel):
		Game.war_party_changed.disconnect(_refresh_war_party_panel)
	if Game.has_signal("war_superchat_received") and Game.war_superchat_received.is_connected(_on_war_superchat):
		Game.war_superchat_received.disconnect(_on_war_superchat)
	if Game.has_signal("war_demo_room_changed") and Game.war_demo_room_changed.is_connected(_refresh_war_demo_overlays):
		Game.war_demo_room_changed.disconnect(_refresh_war_demo_overlays)
	if Game.has_signal("relic_carry_changed") and Game.relic_carry_changed.is_connected(_refresh_war_demo_overlays):
		Game.relic_carry_changed.disconnect(_refresh_war_demo_overlays)
	if Game.has_signal("celebration_toast") and Game.celebration_toast.is_connected(_on_celebration_toast):
		Game.celebration_toast.disconnect(_on_celebration_toast)
	if Game.wallet_changed.is_connected(_refresh_quest_tracker):
		Game.wallet_changed.disconnect(_refresh_quest_tracker)
	if Game.progression_changed.is_connected(_refresh_quest_tracker):
		Game.progression_changed.disconnect(_refresh_quest_tracker)
	if Game.progression_changed.is_connected(_refresh_tower_exp):
		Game.progression_changed.disconnect(_refresh_tower_exp)
	if Game.wallet_changed.is_connected(_refresh_quest_tracker):
		Game.wallet_changed.disconnect(_refresh_quest_tracker)
	if Game.appearance_changed.is_connected(_on_appearance_changed):
		Game.appearance_changed.disconnect(_on_appearance_changed)
	if Game.quests_changed.is_connected(_refresh_quest_tracker):
		Game.quests_changed.disconnect(_refresh_quest_tracker)
	if Game.settings_changed.is_connected(_on_settings_changed):
		Game.settings_changed.disconnect(_on_settings_changed)
	if Game.players_changed.is_connected(_reskin_skill_bar):
		Game.players_changed.disconnect(_reskin_skill_bar)
	if Game.progression_changed.is_connected(_reskin_skill_bar):
		Game.progression_changed.disconnect(_reskin_skill_bar)


func _process(_delta: float) -> void:
	_refresh_chat_mic()

	_track_local_pawn()
	_refresh_portrait()
	_refresh_status_row()
	_refresh_target_frame()
	_refresh_party_panel()
	_refresh_clock_and_scores()
	_refresh_tower_header()
	_refresh_stairs_prompt()
	_refresh_eth_toast(_delta)
	_refresh_region_entry_card(_delta)
	_refresh_event_banner(_delta)
	_refresh_objective_compass()
	_refresh_celebration_toast(_delta)
	_step_war_superchat_banner(_delta)
	_refresh_cap_toast(_delta)
	_refresh_rec_pill(_delta)
	_refresh_tower_exp()
	_refresh_gold(_delta)
	_refresh_skill_bar()
	# The cinematic dialogue view owns the screen: the shortcut bar steps
	# aside so the bottom talk bar reads clean.
	if skill_block != null:
		skill_block.visible = not Game.dialogue_active
	if chat_panel != null:
		chat_panel.visible = not Game.dialogue_active
	_refresh_ping(_delta)
	minimap.queue_redraw()
	if _floor_map_open and _floor_map_canvas != null:
		_refresh_floor_map_header()
		_floor_map_canvas.queue_redraw()


func _track_local_pawn() -> void:
	if local_pawn != null and is_instance_valid(local_pawn):
		return
	if not Game.preview and multiplayer.multiplayer_peer == null:
		local_pawn = null
		return
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		var mine: bool = (Game.preview and not pawn.is_mob and not pawn.is_clone and not pawn._is_bystander()) \
				or (not Game.preview and pawn.owner_id == multiplayer.get_unique_id())
		if mine:
			local_pawn = pawn
			return
	local_pawn = null


## ------------------------------------------------------------------ panels --

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(10)
	style.set_border_width_all(1)
	style.border_color = PANEL_LINE
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(text: String, size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _bar(color: Color, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 10)
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.15, 0.18, 0.9)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar


## ---------------------------------------------------------------- portrait --

func _build_portrait() -> void:
	self_block = Control.new()
	self_block.name = "SelfFrame"
	self_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_panel = _panel()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_name = _label("%s  ·  %s %d" % [Game.my_name, Locale.line(Game.lang, "level"), maxi(1, Game.tower_level if Game.tower else Game.my_level)], 16, Color(1.0, 0.92, 0.6))
	portrait_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(portrait_name)
	helmet_button = Button.new()
	helmet_button.name = "HelmetToggle"
	helmet_button.focus_mode = Control.FOCUS_NONE
	helmet_button.custom_minimum_size = Vector2(88, 22)
	helmet_button.mouse_filter = Control.MOUSE_FILTER_STOP
	helmet_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	helmet_button.add_theme_font_size_override("font_size", 11)
	helmet_button.pressed.connect(_on_helmet_button_pressed)
	hdr.add_child(helmet_button)
	box.add_child(hdr)
	hp_bar = _bar(Color(0.85, 0.2, 0.2), 240)
	box.add_child(hp_bar)
	hp_text = _label("HP  100 / 100", 10, Color(0.85, 0.6, 0.6))
	box.add_child(hp_text)
	mp_bar = _bar(Color(0.3, 0.55, 1.0), 240)
	box.add_child(mp_bar)
	mp_text = _label("MP  —", 10, Color(0.6, 0.7, 1.0))
	box.add_child(mp_text)
	gold_label = _label("%s  0" % Locale.line(Game.lang, "gold_name"), 13, GOLD)
	box.add_child(gold_label)
	eth_badge_label = _label("", 12, Color(0.55, 0.94, 1.0))
	box.add_child(eth_badge_label)
	portrait_panel.add_child(box)
	self_block.add_child(portrait_panel)
	add_child(self_block)
	_refresh_helmet_button()


func _refresh_helmet_button() -> void:
	if helmet_button == null:
		return
	var hidden := bool(CharacterAppearance.sanitize(Game.my_appearance).get("hide_helmet", false))
	helmet_button.text = Locale.line(Game.lang, "stage_helmet_off" if hidden else "stage_helmet_on")
	helmet_button.tooltip_text = Locale.line(Game.lang, "hud_helmet_show_helm" if hidden else "hud_helmet_show_face")
	var accent := Color(0.35, 0.88, 0.58) if hidden else GOLD
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.92)
	normal.border_color = accent
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(accent.r * 0.34, accent.g * 0.34, accent.b * 0.34, 0.98)
	helmet_button.add_theme_stylebox_override("normal", normal)
	helmet_button.add_theme_stylebox_override("hover", hover)
	helmet_button.add_theme_stylebox_override("pressed", hover)
	helmet_button.add_theme_color_override("font_color", Color(0.95, 0.98, 0.96) if hidden else Color(1.0, 0.94, 0.72))


func _on_helmet_button_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	Game.toggle_local_helmet()
	_refresh_helmet_button()


func _on_appearance_changed(_peer_id: int) -> void:
	_refresh_helmet_button()


func _refresh_portrait() -> void:
	var shown := SkillData.display_name(Game.my_class)
	var cur_lvl := maxi(1, Game.tower_level if Game.tower else Game.my_level)
	portrait_name.text = "%s  ·  %s %d  ·  %s" % [
		Game.my_name, Locale.line(Game.lang, "level"), cur_lvl, shown]
	if local_pawn == null:
		return
	var max_hp := maxf(1.0, float(local_pawn.state.get("max_hp", 100)))
	var max_mp := maxf(1.0, float(local_pawn.state.get("max_mp", 1)))
	var hp := float(local_pawn.state.get("hp", 0.0))
	var mp := float(local_pawn.state.get("mp", 0.0))
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_text.text = "HP  %d / %d" % [int(hp), int(max_hp)]
	mp_bar.max_value = max_mp
	mp_bar.value = mp
	mp_text.text = "MP  %d / %d" % [int(mp), int(max_mp)]


func _refresh_gold(delta: float) -> void:
	if gold_label == null:
		return
	var target := float(Game.gold)
	if _gold_view > target + 0.01:
		_gold_view = target
	elif _gold_view < target:
		var step := maxf(delta * 18.0, (target - _gold_view) * delta * 4.0)
		_gold_view = minf(target, _gold_view + step)
	gold_label.text = "%s  %d" % [Locale.line(Game.lang, "gold_name"), int(round(_gold_view))]
	var hot := target > _gold_view + 0.5
	gold_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.72) if hot else GOLD)
	if eth_badge_label != null:
		var relic := Game.eth_equipped
		if EthRelicRules.has_relic(relic):
			var r := EthRelicRules.refine_level(relic)
			var el := EthRelicRules.relic_element(relic)
			var pal := EthRelicRules.element_palette(el)
			var el_name := (" · " + Locale.line(Game.lang, "eth_elem_" + el) + " (%d%%)" % r) if not el.is_empty() else ""
			var nft_tag := (" · NFT #%s" % str(relic.get("token_id", ""))) if EthRelicRules.is_onchain_nft(relic) else ""
			var stored := EthRelicRules.stored_sleth(relic)
			var sleth_tag := ("  |  " + EthRelicRules.format_sleth_usd(stored, Game.wallet_sleth_price_cents)) if stored > 0 else ""
			eth_badge_label.text = "◆ %s +%d%s%s%s  |  ETH %d" % [
				Locale.line(Game.lang, "eth_relic_name"), r, el_name, nft_tag, sleth_tag, Game.eth_shards]
			eth_badge_label.add_theme_color_override("font_color", (pal["core"] as Color).lerp(Color.WHITE, 0.3))
			eth_badge_label.visible = true
		elif Game.tower or Game.eth_shards > 0:
			eth_badge_label.text = "◆ %s: %d / %d" % [
				Locale.line(Game.lang, "eth_shards_owned"), Game.eth_shards, EthRelicRules.SHARDS_TO_FORGE]
			eth_badge_label.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0))
			eth_badge_label.visible = true
		else:
			eth_badge_label.visible = false


## Timed buff/debuff badges beside the portrait (battle-feel addendum).
func _build_status_row() -> void:
	status_row = HFlowContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("h_separation", 4)
	status_row.add_theme_constant_override("v_separation", 4)
	self_block.add_child(status_row)
	_bind_block(self_block, _place_self, Vector2(2, 2))


func _refresh_status_row() -> void:
	if status_row == null:
		return
	var show_pp: bool = Game.tower and Game.tower_perfect_party
	var pawn_ok: bool = local_pawn != null and is_instance_valid(local_pawn) and bool(local_pawn.get("alive"))
	var entries: Array = []
	var echo_count := 0
	var echo_max_rem := 0.0
	var sig_parts: PackedStringArray = ["1" if show_pp else "0", Game.lang if show_pp else ""]
	if pawn_ok:
		var now := Game.clock()
		var active: Dictionary = local_pawn.active_statuses(now)
		for key in active:
			var k := str(key)
			var remaining := maxf(0.0, float(active[key]) - now)
			if remaining <= 0.0:
				continue
			if k.begins_with("echo"):
				echo_count += 1
				echo_max_rem = maxf(echo_max_rem, remaining)
				continue
			var meta := StatusEffects.badge(k)
			var text := "%s %.0fs" % [str(meta["code"]), ceil(remaining)] if remaining >= 10.0 else "%s %.1fs" % [str(meta["code"]), remaining]
			entries.append({"text": text, "color": meta["color"]})
			sig_parts.append(k + ":" + text)
		if echo_count > 0:
			var time_str := "%.0fs" % ceil(echo_max_rem) if echo_max_rem >= 10.0 else "%.1fs" % echo_max_rem
			sig_parts.append("echo:%d:%s" % [echo_count, time_str])
	var sig := "|".join(sig_parts)
	if sig == _status_row_sig:
		return
	_status_row_sig = sig
	for child in status_row.get_children():
		child.queue_free()
	if show_pp:
		var pp_pill := PanelContainer.new()
		pp_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pp_style := StyleBoxFlat.new()
		pp_style.bg_color = Color(0.28, 0.22, 0.05, 0.94)
		pp_style.border_color = GOLD
		pp_style.set_border_width_all(1)
		pp_style.set_corner_radius_all(4)
		pp_style.content_margin_left = 5
		pp_style.content_margin_right = 5
		pp_style.content_margin_top = 1
		pp_style.content_margin_bottom = 1
		pp_pill.add_theme_stylebox_override("panel", pp_style)
		pp_pill.add_child(_label("★ " + Locale.line(Game.lang, "perfect_party") + " +20%", 10, GOLD))
		status_row.add_child(pp_pill)
	if not pawn_ok:
		return
	for item in entries:
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		var col: Color = item["color"]
		style.bg_color = Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.9)
		style.border_color = col
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.content_margin_left = 4
		style.content_margin_right = 4
		style.content_margin_top = 1
		style.content_margin_bottom = 1
		pill.add_theme_stylebox_override("panel", style)
		pill.add_child(_label(str(item["text"]), 10, col))
		status_row.add_child(pill)
	if echo_count > 0:
		var meta := StatusEffects.badge("echo0")
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		var col: Color = meta["color"]
		style.bg_color = Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.9)
		style.border_color = col
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.content_margin_left = 4
		style.content_margin_right = 4
		style.content_margin_top = 1
		style.content_margin_bottom = 1
		pill.add_theme_stylebox_override("panel", style)
		var time_str := "%.0fs" % ceil(echo_max_rem) if echo_max_rem >= 10.0 else "%.1fs" % echo_max_rem
		pill.add_child(_label("CLN ×%d %s" % [echo_count, time_str], 10, col))
		status_row.add_child(pill)


## Target plate for the locked pawn: nation stripe, name, class, HP, MP,
## statuses, and a control that drops the lock.
func _build_target_frame() -> void:
	target_block = Control.new()
	target_block.name = "TargetFrame"
	target_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_panel = _panel()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	target_stripe = ColorRect.new()
	target_stripe.custom_minimum_size = Vector2(6, 0)
	target_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_stripe.color = GOLD
	row.add_child(target_stripe)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_name_label = _label("", 14, GOLD)
	target_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(target_name_label)
	target_clear = Button.new()
	target_clear.text = "×"
	target_clear.focus_mode = Control.FOCUS_NONE
	target_clear.custom_minimum_size = Vector2(22, 22)
	target_clear.pressed.connect(_clear_target)
	head.add_child(target_clear)
	var grip_pad := Control.new()
	grip_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grip_pad.custom_minimum_size = Vector2(22, 1)
	head.add_child(grip_pad)
	box.add_child(head)
	target_hp_bar = _bar(Color(0.85, 0.2, 0.2), 220)
	box.add_child(target_hp_bar)
	target_hp_text = _label("", 10, Color(0.85, 0.6, 0.6))
	box.add_child(target_hp_text)
	target_mp_bar = _bar(Color(0.3, 0.55, 1.0), 220)
	box.add_child(target_mp_bar)
	target_mp_text = _label("", 10, Color(0.6, 0.7, 1.0))
	box.add_child(target_mp_text)
	target_status_label = _label("", 10, Color(0.9, 0.9, 0.95))
	box.add_child(target_status_label)
	var actions := HBoxContainer.new()
	actions.name = "CastleActions"
	actions.visible = false
	actions.add_theme_constant_override("separation", 6)
	var btn_trade := Button.new()
	btn_trade.text = "Trocar"
	btn_trade.focus_mode = Control.FOCUS_NONE
	btn_trade.add_theme_font_size_override("font_size", 11)
	btn_trade.pressed.connect(_on_target_trade)
	actions.add_child(btn_trade)
	var btn_duel := Button.new()
	btn_duel.name = "DuelBtn"
	btn_duel.text = "Duelo 1x1"
	btn_duel.focus_mode = Control.FOCUS_NONE
	btn_duel.add_theme_font_size_override("font_size", 11)
	btn_duel.pressed.connect(_on_target_duel)
	actions.add_child(btn_duel)
	var btn_inspect := Button.new()
	btn_inspect.text = "Inspecionar"
	btn_inspect.focus_mode = Control.FOCUS_NONE
	btn_inspect.add_theme_font_size_override("font_size", 11)
	btn_inspect.pressed.connect(_on_target_inspect)
	actions.add_child(btn_inspect)
	box.add_child(actions)
	row.add_child(box)
	target_panel.add_child(row)
	target_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	target_panel.gui_input.connect(_on_target_panel_input)
	target_block.add_child(target_panel)
	target_block.visible = false
	add_child(target_block)
	_bind_block(target_block, _place_target, Vector2(2, 2))


func _clear_target() -> void:
	if local_pawn != null and is_instance_valid(local_pawn):
		local_pawn.clear_lock()


func _refresh_target_frame() -> void:
	if target_panel == null:
		return
	if local_pawn == null or not is_instance_valid(local_pawn) or int(local_pawn.target_id) == 0:
		target_block.visible = false
		return
	var target: CharacterBody3D = null
	var tid := int(local_pawn.target_id)
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and pawn.owner_id == tid:
			target = pawn
			break
	if target == null or not target.alive:
		target_block.visible = false
		return
	var faction := str(target.info.get("faction", "aethor"))
	var same_faction := faction == str(Game.my_faction)
	if not same_faction and target.stealthed():
		target_block.visible = false
		return
	target_block.visible = true
	target_stripe.color = Game.nation_color(faction)
	target_name_label.text = "%s  ·  %s" % [str(target.info.get("name", "?")), SkillData.display_name(target.class_code)]
	target_name_label.add_theme_color_override("font_color", Game.nation_color(faction))
	var max_hp := maxf(1.0, float(target.state.get("max_hp", 100)))
	var max_mp := maxf(1.0, float(target.state.get("max_mp", 1)))
	var hp := float(target.state.get("hp", 0.0))
	var mp := float(target.state.get("mp", 0.0))
	target_hp_bar.max_value = max_hp
	target_hp_bar.value = hp
	target_hp_text.text = "HP  %d / %d" % [int(hp), int(max_hp)]
	target_mp_bar.max_value = max_mp
	target_mp_bar.value = mp
	target_mp_text.text = "MP  %d / %d" % [int(mp), int(max_mp)]
	var now := Game.clock()
	var active: Dictionary = target.active_statuses(now)
	var tags: Array = []
	for key in active:
		var k := str(key)
		if (k == "stealth" or k.begins_with("echo")) and not same_faction:
			continue
		var rem := maxf(0.0, float(active[key]) - now)
		if rem > 0.0:
			var meta := StatusEffects.badge(k)
			tags.append("%s %.1fs" % [str(meta["code"]), rem])
	target_status_label.text = "  ".join(tags)
	target_status_label.visible = not tags.is_empty()
	var actions := target_panel.find_child("CastleActions", true, false) as Control
	if actions != null:
		actions.visible = Game.local_can_trade() and not target.is_mob and not target.is_clone and not target._is_bystander()
		var duel_btn := actions.find_child("DuelBtn", true, false) as Button
		if duel_btn != null:
			duel_btn.visible = Game.is_peacetime_castle()


func _locked_target_pawn() -> CharacterBody3D:
	if local_pawn == null or not is_instance_valid(local_pawn) or int(local_pawn.target_id) == 0:
		return null
	var tid := int(local_pawn.target_id)
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn != null and pawn.owner_id == tid:
			return pawn
	return null


func _on_target_trade() -> void:
	var target := _locked_target_pawn()
	if target == null:
		return
	Game.send_trade_request(int(target.owner_id))


func _on_target_duel() -> void:
	var target := _locked_target_pawn()
	if target == null:
		return
	var dui := get_tree().get_first_node_in_group("duel_ui")
	if dui != null and dui.has_method("open_challenge"):
		dui.open_challenge(int(target.owner_id), str(target.info.get("name", "?")))


func _on_target_inspect() -> void:
	var target := _locked_target_pawn()
	if target == null:
		return
	var npc_ui := get_tree().get_first_node_in_group("castle_npc_ui")
	if npc_ui != null and npc_ui.has_method("open_inspect"):
		npc_ui.open_inspect(int(target.owner_id))


func _on_target_panel_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var btn := event as InputEventMouseButton
	if btn.button_index != MOUSE_BUTTON_RIGHT or not btn.pressed:
		return
	var target := _locked_target_pawn()
	if target == null or target.is_mob or target.is_clone or target._is_bystander():
		return
	if Game.npcs.has(target.owner_id) or not Game.players.has(target.owner_id):
		return
	var pinfo: Dictionary = Game.players.get(target.owner_id, {})
	var zone := "tower" if Game.tower else ("castle" if Game.match_phase == "aguardando" else "war")
	var room := PartyRules.room_number(Game.server_port) if Game.tower else 0
	show_player_context_menu({
		"peer_id": target.owner_id,
		"social_key": str(pinfo.get("social_key", "")),
		"name": str(pinfo.get("name", "?")),
		"nation": str(pinfo.get("faction", "aethor")),
		"class": str(pinfo.get("class", "paladin")),
		"guild_id": str(pinfo.get("guild_id", "")),
		"guild_tag": str(pinfo.get("guild_tag", "")),
		"online": true,
		"in_world": true,
		"zone": zone,
		"room": room,
	}, get_viewport().get_mouse_position())
	get_viewport().set_input_as_handled()


func show_player_context_menu(info: Dictionary, screen_pos: Vector2) -> void:
	if _player_menu != null:
		_player_menu.open_for_target(info, screen_pos)


func hide_player_context_menu() -> void:
	if _player_menu != null:
		_player_menu.close_menu()


func is_player_menu_open() -> bool:
	return _player_menu != null and _player_menu.is_open()


## --------------------------------------------------------------- scoreboard --

func _build_scoreboard() -> void:
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(520, 0)
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	score_root = root
	var title := _label("Guerra de Nações", 18, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	timer_label = _label("08:00", 22)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(timer_label)

	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_theme_constant_override("separation", 12)
	score_red = _nation_column(columns, "drakhar")
	score_blue = _nation_column(columns, "aethor")
	score_uni = _nation_column(columns, "uni")
	root.add_child(columns)

	var objective := _panel()
	var obj_box := VBoxContainer.new()
	var obj_title := _label("Relíquia Central", 12, Color(1.0, 0.85, 0.3))
	obj_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_box.add_child(obj_title)
	relic_bar = _bar(Color(0.25, 0.5, 1.0), 380)
	relic_bar.show_percentage = false
	obj_box.add_child(relic_bar)
	relic_label = _label("Neutra", 11, Color(0.8, 0.85, 1.0))
	relic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_box.add_child(relic_label)
	objective.add_child(obj_box)
	root.add_child(objective)
	if Game.tower:
		root.visible = false

	# Full width, content centered, so a wider window keeps the war block in the middle.
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(root)
	score_center = center
	add_child(center)

	# Compact top-center pill shown during peacetime ONLY when a War countdown is actively ticking.
	peacetime_war_pill = PanelContainer.new()
	peacetime_war_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	peacetime_war_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.075, 0.115, 0.86), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 10, 1, 14, 5
	))
	peacetime_war_label = _label("", 13, MenuTheme.GOLD_BRIGHT)
	peacetime_war_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	peacetime_war_pill.add_child(peacetime_war_label)
	peacetime_war_center = CenterContainer.new()
	peacetime_war_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	peacetime_war_center.visible = false
	peacetime_war_center.add_child(peacetime_war_pill)
	add_child(peacetime_war_center)


func _build_tower_header() -> void:
	tower_banner_root = VBoxContainer.new()
	tower_banner_root.custom_minimum_size = Vector2(560, 0)
	tower_banner_root.alignment = BoxContainer.ALIGNMENT_BEGIN
	tower_banner_root.add_theme_constant_override("separation", 6)
	tower_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.052, 0.062, 0.102, 0.90), Color(GOLD.r, GOLD.g, GOLD.b, 0.62), 11, 1, 16, 8
	))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 10)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	tower_floor_title = _label("", 17, MenuTheme.GOLD_BRIGHT)
	tower_floor_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_row.add_child(tower_floor_title)

	tower_mode_pill = PanelContainer.new()
	tower_mode_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tower_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.15, 0.20, 0.94), Color(0.42, 0.88, 1.0, 0.85), 7, 1, 9, 2
	))
	tower_mode_label = _label("", 12, Color(0.72, 0.94, 1.0))
	tower_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tower_mode_pill.add_child(tower_mode_label)
	top_row.add_child(tower_mode_pill)
	col.add_child(top_row)

	tower_floor_sub = _label("", 12, Color(0.82, 0.86, 0.96))
	tower_floor_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tower_floor_sub)

	var pills_row := HBoxContainer.new()
	pills_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pills_row.add_theme_constant_override("separation", 8)
	pills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	tower_portal_pill = PanelContainer.new()
	tower_portal_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tower_portal_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.07, 0.09, 0.14, 0.9), Color(GOLD.r, GOLD.g, GOLD.b, 0.35), 8, 1, 10, 3
	))
	tower_portal_label = _label("", 12, Color(0.95, 0.88, 0.65))
	tower_portal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tower_portal_pill.add_child(tower_portal_label)
	pills_row.add_child(tower_portal_pill)

	tower_safe_pill = PanelContainer.new()
	tower_safe_pill.visible = false
	tower_safe_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tower_safe_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.05, 0.16, 0.15, 0.92), Color(0.45, 0.98, 0.82, 0.85), 8, 1, 10, 3
	))
	tower_safe_label = _label("", 12, Color(0.55, 1.0, 0.85))
	tower_safe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tower_safe_pill.add_child(tower_safe_label)
	pills_row.add_child(tower_safe_pill)
	col.add_child(pills_row)
	card.add_child(col)
	tower_banner_root.add_child(card)

	# --- Top-Center Boss HP Bar ---
	boss_panel = PanelContainer.new()
	boss_panel.visible = false
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.11, 0.038, 0.052, 0.92), Color(1.0, 0.42, 0.28, 0.78), 10, 2, 14, 7
	))
	var bcol := VBoxContainer.new()
	bcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bcol.add_theme_constant_override("separation", 4)
	var bhdr := HBoxContainer.new()
	bhdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var btag := _label(Locale.line(Game.lang, "boss_bar_tag"), 11, Color(1.0, 0.72, 0.42))
	bhdr.add_child(btag)
	boss_name_label = _label("", 14, Color(1.0, 0.94, 0.88))
	boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bhdr.add_child(boss_name_label)
	boss_hp_text = _label("", 12, Color(1.0, 0.78, 0.72))
	bhdr.add_child(boss_hp_text)
	bcol.add_child(bhdr)

	boss_hp_bar = _bar(Color(0.88, 0.16, 0.22), 460)
	boss_hp_bar.custom_minimum_size = Vector2(460, 14)
	bcol.add_child(boss_hp_bar)
	boss_panel.add_child(bcol)
	tower_banner_root.add_child(boss_panel)

	tower_banner_center = CenterContainer.new()
	tower_banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tower_banner_center.visible = Game.tower or Game.is_in_dungeon_zone()
	tower_banner_center.add_child(tower_banner_root)
	add_child(tower_banner_center)


func _refresh_tower_header() -> void:
	if tower_banner_center == null:
		return
	var in_dungeon := Game.is_in_dungeon_zone()
	var active := (Game.tower and not Game.tower_hold) or in_dungeon
	tower_banner_center.visible = active
	if not active:
		return

	# Track local death transitions for a crisp combat death banner.
	if local_pawn != null and is_instance_valid(local_pawn):
		var alive_now := bool(local_pawn.alive)
		if _was_alive_local and not alive_now:
			var sub_txt := Locale.line(Game.lang, "dungeon_entry_pvp" if (Game.my_dungeon_pvp if in_dungeon else Game.tower_pvp) else "dungeon_entry_pve")
			_show_event_banner(Locale.line(Game.lang, "dungeon_death_title"), sub_txt, Color(1.0, 0.36, 0.30), 2.8)
		_was_alive_local = alive_now

	var is_pvp := Game.my_dungeon_pvp if in_dungeon else Game.tower_pvp
	var floor_word := Locale.line(Game.lang, "floor")
	var spec: Dictionary
	var fname := ""
	var tname := ""
	var mod_key := ""
	var loop_n := 0
	var display_floor := Game.my_dungeon_floor if in_dungeon else Game.tower_floor
	if in_dungeon:
		var dkey := "%s|%d" % [Game.my_zone_id, display_floor]
		if _cached_dungeon_key != dkey:
			_cached_dungeon_key = dkey
			_cached_dungeon_spec = TowerFloors.spec_for_dungeon(Game.my_zone_id, display_floor)
		spec = _cached_dungeon_spec
		var dspec := DungeonRules.dungeon_spec(Game.my_zone_id)
		fname = Locale.line(Game.lang, str(dspec.get("name_key", "")))
		if fname.is_empty():
			fname = str(dspec.get("name", Game.my_zone_id))
		tname = DungeonRules.rec_level_label(Game.my_zone_id)
		tower_floor_title.text = "%s  ·  %s %d/%d" % [
			fname, floor_word, display_floor, DungeonRules.FLOORS_PER_DUNGEON
		]
	else:
		if _cached_tower_floor != Game.tower_floor:
			_cached_tower_floor = Game.tower_floor
			_cached_tower_spec = TowerFloors.spec(Game.tower_floor)
		spec = _cached_tower_spec
		fname = Locale.line(Game.lang, str(spec.get("name_key", "")))
		tname = Locale.line(Game.lang, str(spec.get("tier_key", "")))
		mod_key = str(spec.get("modifier", ""))
		loop_n = int(spec.get("loop", 0))
		tower_floor_title.text = "%s %d / ∞  ·  %s" % [
			floor_word, Game.tower_floor, fname
		]

	if tower_mode_label != null and tower_mode_pill != null:
		tower_mode_label.text = Locale.line(Game.lang, "dungeon_badge_pvp" if is_pvp else "dungeon_badge_pve")
		if is_pvp:
			tower_mode_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.62))
			tower_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
				Color(0.28, 0.06, 0.07, 0.96), Color(1.0, 0.36, 0.28, 0.92), 7, 1, 9, 2
			))
		else:
			tower_mode_label.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0))
			tower_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
				Color(0.06, 0.16, 0.21, 0.94), Color(0.42, 0.88, 1.0, 0.85), 7, 1, 9, 2
			))

	if tower_safe_pill != null:
		var in_safe := is_pvp and local_pawn != null and is_instance_valid(local_pawn) \
				and TowerData.is_in_safe_zone(local_pawn.position)
		tower_safe_pill.visible = in_safe
		if in_safe:
			tower_safe_label.text = "✦  %s" % Locale.line(Game.lang, "tower_safe_zone")

	var weakness := str(spec.get("weakness", ""))
	var parts: PackedStringArray = [tname]
	if loop_n >= 1:
		parts.append(Locale.line(Game.lang, "tower_cycle") % (loop_n + 1))
	if not mod_key.is_empty():
		parts.append(Locale.line(Game.lang, "mod_" + mod_key))
	if not weakness.is_empty():
		var wlabel := Locale.line(Game.lang, "eth_elem_" + weakness)
		parts.append("%s: %s (+25%%)" % [Locale.line(Game.lang, "weakness_prefix"), wlabel])
	tower_floor_sub.text = "  ·  ".join(parts)
	if not weakness.is_empty():
		var pal := EthRelicRules.element_palette(weakness)
		tower_floor_sub.add_theme_color_override("font_color", (pal["core"] as Color).lerp(Color.WHITE, 0.35))
	else:
		tower_floor_sub.add_theme_color_override("font_color", Color(0.8, 0.86, 0.96))

	# Single scan for live bosses strictly on the local player's floor / Y-band.
	var alive_bosses := 0
	var live_boss: Node = null
	var client_y := Game.active_client_y()
	for node in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(node) or not bool(node.get("is_mob")) or not bool(node.get("alive")):
			continue
		var info_d: Variant = node.get("info")
		if typeof(info_d) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = info_d
		if not bool(d.get("boss", false)):
			continue
		if in_dungeon:
			if node is Node3D and absf((node as Node3D).position.y - client_y) > 50.0:
				continue
		else:
			var bf := int(d.get("floor", d.get("tower_floor", 0)))
			if bf <= 0 and node is Node3D:
				bf = TowerData.floor_from_y((node as Node3D).position.y)
			if bf != Game.tower_floor:
				continue
		alive_bosses += 1
		if live_boss == null:
			live_boss = node

	var portal_now := Game.clock()
	var portal_deadline := Game.my_dungeon_portal_until if in_dungeon else Game.tower_portal_until
	var portal_open := (portal_deadline > 0.0 and portal_now < portal_deadline) if in_dungeon \
		else (Game.tower_stairs_open and (portal_deadline <= 0.0 or portal_now < portal_deadline))
	if portal_open:
		var pkey := "%s|%d|%.1f" % [Game.my_zone_id if in_dungeon else "tower", display_floor, portal_deadline]
		if _last_portal_open_key != pkey:
			_last_portal_open_key = pkey
			if in_dungeon:
				var next_sub := Locale.line(Game.lang, "dungeon_stairs_final_prompt") if display_floor >= DungeonRules.FLOORS_PER_DUNGEON \
					else (Locale.line(Game.lang, "dungeon_stairs_ready_prompt") % [display_floor + 1, DungeonRules.FLOORS_PER_DUNGEON])
				_show_event_banner(Locale.line(Game.lang, "dungeon_floor_clear_title") % display_floor, next_sub, Color(0.45, 0.98, 0.86), 3.0)
		var left := maxf(0.0, portal_deadline - portal_now)
		if left <= 0.0 and portal_deadline <= 0.0:
			left = TowerData.PORTAL_SECONDS
		tower_portal_label.text = "✦  %s · %ds" % [Locale.line(Game.lang, "stairs_open"), int(ceil(left))]
		if _portal_pill_state != 1:
			_portal_pill_state = 1
			if _portal_open_box == null:
				_portal_open_box = MenuTheme.flat_box(
					Color(0.05, 0.16, 0.16, 0.92), Color(0.45, 0.98, 0.82, 0.85), 8, 1, 10, 3
				)
			tower_portal_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.85))
			tower_portal_pill.add_theme_stylebox_override("panel", _portal_open_box)
	else:
		tower_portal_label.text = "%s (%d)" % [Locale.line(Game.lang, "stairs_locked"), alive_bosses]
		if _portal_pill_state != 0:
			_portal_pill_state = 0
			if _portal_locked_box == null:
				_portal_locked_box = MenuTheme.flat_box(
					Color(0.08, 0.08, 0.13, 0.88), Color(GOLD.r, GOLD.g, GOLD.b, 0.32), 8, 1, 10, 3
				)
			tower_portal_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.62))
			tower_portal_pill.add_theme_stylebox_override("panel", _portal_locked_box)

	if coords_label != null:
		if in_dungeon:
			coords_label.text = "%s · %s %d/%d" % [fname, floor_word, display_floor, DungeonRules.FLOORS_PER_DUNGEON]
		else:
			coords_label.text = "%s %d · %s" % [floor_word, Game.tower_floor, tname]

	if live_boss != null:
		var st: Dictionary = live_boss.get("state")
		var b_hp := float(st.get("hp", 0))
		var b_max := maxf(1.0, float(st.get("max_hp", 1)))
		boss_panel.visible = true
		var bname := str((live_boss.get("info") as Dictionary).get("name", "Boss"))
		if loop_n >= 1:
			bname = "%s  ·  %s" % [bname, Locale.line(Game.lang, "tower_cycle") % (loop_n + 1)]
		boss_name_label.text = bname
		boss_hp_bar.max_value = b_max
		boss_hp_bar.value = b_hp
		boss_hp_text.text = "%d / %d" % [int(b_hp), int(b_max)]
	else:
		boss_panel.visible = false


func _build_stairs_prompt() -> void:
	stairs_prompt_pill = PanelContainer.new()
	stairs_prompt_pill.visible = false
	stairs_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stairs_prompt_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.04, 0.12, 0.16, 0.94), Color(0.45, 0.96, 0.88, 0.9), 11, 2, 18, 7
	))
	stairs_prompt_label = _label("", 16, Color(0.75, 1.0, 0.94))
	stairs_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stairs_prompt_pill.add_child(stairs_prompt_label)
	add_child(stairs_prompt_pill)


func _refresh_stairs_prompt() -> void:
	if stairs_prompt_pill == null:
		return
	if Game.ui_modal_open or Game.tower_hold:
		stairs_prompt_pill.visible = false
		return
	var prompt_text := ""
	var border_col := Color(0.45, 0.96, 0.88, 0.9)
	var text_col := Color(0.75, 1.0, 0.94)
	if Game.tower:
		var world := get_tree().current_scene
		var portal_ok := Game.tower_stairs_open and (Game.tower_portal_until <= 0.0 or Game.clock() < Game.tower_portal_until)
		if portal_ok and world != null and world.has_method("is_near_stairs") and bool(world.call("is_near_stairs")):
			prompt_text = Locale.line(Game.lang, "stairs_prompt") % (Game.tower_floor + 1)
	elif local_pawn != null and is_instance_valid(local_pawn) and local_pawn.alive:
		var ppos := local_pawn.position
		if Game.is_in_dungeon_zone():
			var portal_ok := Game.my_dungeon_portal_until > 0.0 and Game.clock() < Game.my_dungeon_portal_until
			var st := TowerFloors.STAIRS_POS
			if portal_ok and Vector2(ppos.x - st.x, ppos.z - st.z).length() <= TowerFloors.STAIRS_REACH + 2.2:
				if Game.my_dungeon_floor >= DungeonRules.FLOORS_PER_DUNGEON:
					prompt_text = "✦  " + Locale.line(Game.lang, "dungeon_stairs_final_prompt")
					border_col = Color(1.0, 0.84, 0.34, 0.95)
					text_col = Color(1.0, 0.95, 0.72)
				else:
					prompt_text = "✦  " + (Locale.line(Game.lang, "dungeon_stairs_ready_prompt") % [Game.my_dungeon_floor + 1, DungeonRules.FLOORS_PER_DUNGEON])
			else:
				var ret := DungeonRules.RETURN_PORTAL_LOCAL
				if Vector2(ppos.x - ret.x, ppos.z - ret.z).length() <= DungeonRules.RETURN_PORTAL_RADIUS + 1.8:
					prompt_text = "←  " + Locale.line(Game.lang, "dungeon_return_prompt")
					border_col = Color(0.42, 0.84, 1.0, 0.9)
					text_col = Color(0.78, 0.94, 1.0)
		elif Game.my_zone_id == ZoneRules.ZONE_CASTLE:
			if DungeonRules.near_warstone(ppos, DungeonRules.WARSTONE_REACH + 1.4):
				prompt_text = Locale.line(Game.lang, "dungeon_warstone_near")
				if Game.my_dungeon_pvp:
					border_col = Color(1.0, 0.36, 0.28, 0.95)
					text_col = Color(1.0, 0.82, 0.72)
			else:
				var near_p := DungeonRules.nearest_castle_portal(ppos, DungeonRules.WALK_PORTAL_RADIUS + 2.2)
				if not near_p.is_empty():
					var did := str(near_p["dungeon_id"])
					var dspec := DungeonRules.dungeon_spec(did)
					var dname := Locale.line(Game.lang, str(dspec.get("name_key", "")))
					if dname.is_empty():
						dname = str(dspec.get("name", did))
					var mode_tag := Locale.line(Game.lang, "dungeon_badge_pvp" if Game.my_dungeon_pvp else "dungeon_badge_pve")
					prompt_text = Locale.line(Game.lang, "dungeon_portal_near") % [dname, DungeonRules.rec_level_label(did), mode_tag]
					var accent: Color = dspec.get("color", Color(0.45, 0.92, 1.0))
					border_col = Color(1.0, 0.34, 0.28, 0.95) if Game.my_dungeon_pvp else Color(accent.r, accent.g, accent.b, 0.92)
					text_col = Color(1.0, 0.86, 0.78) if Game.my_dungeon_pvp else accent.lightened(0.35)
	stairs_prompt_pill.visible = not prompt_text.is_empty()
	if stairs_prompt_pill.visible:
		stairs_prompt_label.text = prompt_text
		stairs_prompt_label.add_theme_color_override("font_color", text_col)
		stairs_prompt_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.045, 0.08, 0.13, 0.94), border_col, 11, 2, 18, 7
		))
		var psz := stairs_prompt_pill.get_combined_minimum_size()
		stairs_prompt_pill.size = Vector2(maxf(260.0, psz.x), psz.y)
		stairs_prompt_pill.position = Vector2((size.x - stairs_prompt_pill.size.x) * 0.5, size.y - 168.0)


func _build_eth_toast() -> void:
	eth_toast_pill = PanelContainer.new()
	eth_toast_pill.visible = false
	eth_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eth_toast_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.05, 0.11, 0.16, 0.95), Color(0.45, 0.94, 1.0, 0.92), 12, 2, 18, 8
	))
	eth_toast_label = _label("", 16, Color(0.72, 0.98, 1.0))
	eth_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eth_toast_pill.add_child(eth_toast_label)
	add_child(eth_toast_pill)


func _on_eth_shard_looted(count: int, total: int) -> void:
	if eth_toast_pill == null:
		return
	eth_toast_label.text = "◆  %s  (%d / %d)" % [
		Locale.line(Game.lang, "eth_drop_toast") % count,
		total, EthRelicRules.SHARDS_TO_FORGE,
	]
	_eth_toast_timer = 3.4
	eth_toast_pill.visible = true
	eth_toast_pill.modulate.a = 1.0


func _on_mmorpg_feedback(msg: String) -> void:
	if eth_toast_pill == null or msg.is_empty():
		return
	eth_toast_label.text = "★  " + msg
	_eth_toast_timer = 3.2
	eth_toast_pill.visible = true
	eth_toast_pill.modulate.a = 1.0


func _on_wallet_nft_synced(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", ""))
	if kind.is_empty():
		return
	var new_r := int(ev.get("new_refine", 0))
	var old_r := int(ev.get("old_refine", 0))
	var el := EthRelicRules.migrate_element(str(ev.get("element", "")))
	var tid := str(ev.get("token_id", ""))
	var stored := int(ev.get("stored_sleth", 0))
	var el_label := (" · " + Locale.line(Game.lang, "eth_elem_" + el)) if not el.is_empty() else ""
	var nft_tag := (" · NFT #%s" % tid) if not tid.is_empty() else ""
	var sleth_tag := (" · " + EthRelicRules.format_sleth_usd(stored, Game.wallet_sleth_price_cents)) if stored > 0 else ""
	var is_pt := Game.lang == "pt-BR"
	var msg := ""
	var accent := Color(0.72, 0.98, 1.0)
	match kind:
		"awakened":
			AudioDirector.play_ui("floor_reward")
			var pal := EthRelicRules.element_palette(el)
			accent = (pal["core"] as Color).lerp(Color.WHITE, 0.25)
			msg = (
				"ASCENSÃO ONCHAIN! Relíquia ETH +%d%s%s%s (+%d%% HP/MP/ATK/DEF · %d%% proc)" if is_pt
				else "ONCHAIN ASCENSION! ETH Relic +%d%s%s%s (+%d%% HP/MP/ATK/DEF · %d%% proc)"
			) % [new_r, el_label, nft_tag, sleth_tag, new_r, new_r]
		"upgraded":
			AudioDirector.play_ui("floor_reward")
			accent = Color(0.60, 1.0, 0.78)
			msg = (
				"Relíquia ETH sincronizada: +%d → +%d%s%s%s" if is_pt
				else "ETH Relic synced: +%d → +%d%s%s%s"
			) % [old_r, new_r, el_label, nft_tag, sleth_tag]
		"equipped":
			AudioDirector.play_ui("floor_reward")
			accent = Color(0.84, 0.72, 1.0)
			msg = (
				"NFT sincronizada da LiberWallet: Relíquia ETH +%d%s%s%s" if is_pt
				else "NFT synced from LiberWallet: ETH Relic +%d%s%s%s"
			) % [new_r, el_label, nft_tag, sleth_tag]
		"removed":
			AudioDirector.play_ui("ui_confirm")
			accent = Color(0.95, 0.80, 0.55)
			msg = (
				"NFT desbloqueada para sua LiberWallet (removida do slot em jogo)." if is_pt
				else "NFT unlocked to your LiberWallet (removed from in-game slot)."
			)
	if msg.is_empty():
		return
	if eth_toast_pill != null and eth_toast_label != null:
		eth_toast_label.text = "◆  " + msg
		eth_toast_label.add_theme_color_override("font_color", accent)
		_eth_toast_timer = 5.0
		eth_toast_pill.visible = true
		eth_toast_pill.modulate.a = 1.0
	Game.chat_received.emit("", "", "[LiberWallet] " + msg, false)


func _on_zone_changed_hud(zone_id: String) -> void:
	_refresh_tower_exp()
	_layout_fixed()
	if not DungeonRules.is_dungeon_zone(zone_id) and zone_id == ZoneRules.ZONE_CASTLE:
		var zname := str(ZoneRules.zone_spec(zone_id).get("name", "Castelo Central"))
		_show_region_entry(zname, Locale.line(Game.lang, "dungeon_entry_pvp" if Game.my_dungeon_pvp else "dungeon_entry_pve"), Color(0.98, 0.83, 0.42))


func _on_dungeon_floor_changed_hud(dungeon_id: String, local_floor: int, pvp: bool, _portal_until: float) -> void:
	var dspec := DungeonRules.dungeon_spec(dungeon_id)
	var dname := Locale.line(Game.lang, str(dspec.get("name_key", "")))
	if dname.is_empty():
		dname = str(dspec.get("name", dungeon_id))
	var fl_word := Locale.line(Game.lang, "floor")
	var mode_sub := Locale.line(Game.lang, "dungeon_entry_pvp" if pvp else "dungeon_entry_pve")
	var sub := "%s %d/%d  ·  %s" % [fl_word, local_floor, DungeonRules.FLOORS_PER_DUNGEON, mode_sub]
	var accent: Color = Color(1.0, 0.36, 0.28) if pvp else (dspec.get("color", MenuTheme.GOLD) as Color)
	_show_region_entry(dname, sub, accent)
	_refresh_tower_exp()
	_layout_fixed()


func _on_dungeon_mode_changed_hud(pvp: bool) -> void:
	var title := Locale.line(Game.lang, "dungeon_badge_pvp" if pvp else "dungeon_badge_pve")
	var sub := Locale.line(Game.lang, "dungeon_entry_pvp" if pvp else "dungeon_entry_pve")
	_show_event_banner(title, sub, Color(1.0, 0.36, 0.28) if pvp else Color(0.42, 0.90, 1.0), 2.4)


func _build_region_entry_card() -> void:
	_region_entry_center = CenterContainer.new()
	_region_entry_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_region_entry_center.visible = false
	_region_entry_panel = PanelContainer.new()
	_region_entry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_region_entry_panel.custom_minimum_size = Vector2(440, 0)
	_region_entry_panel.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(
		Color(0.042, 0.052, 0.092, 0.92), MenuTheme.GOLD, 12, 24, 14
	))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	_region_entry_title = _label("", 24, MenuTheme.GOLD_BRIGHT)
	_region_entry_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var dfont := IntroLoreData.resolve_display_font()
	if dfont != null:
		_region_entry_title.add_theme_font_override("font", dfont)
	col.add_child(_region_entry_title)
	_region_entry_sub = _label("", 13, Color(0.86, 0.90, 0.98))
	_region_entry_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_region_entry_sub)
	_region_entry_panel.add_child(col)
	_region_entry_panel.add_child(MenuTheme.FiligreeFrame.new())
	_region_entry_center.add_child(_region_entry_panel)
	add_child(_region_entry_center)


func _show_region_entry(title: String, subtitle: String, accent: Color) -> void:
	if _region_entry_center == null:
		return
	_region_entry_title.text = title
	_region_entry_sub.text = subtitle
	_region_entry_panel.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(
		Color(0.042, 0.052, 0.092, 0.92), accent, 12, 24, 14
	))
	_region_entry_timer = 2.6
	_region_entry_center.visible = true
	_region_entry_panel.modulate.a = 1.0


func _refresh_region_entry_card(delta: float) -> void:
	if _region_entry_center == null or _region_entry_timer <= 0.0:
		return
	_region_entry_timer = maxf(0.0, _region_entry_timer - delta)
	_pin(_region_entry_center, 0.0, 0.0, 1.0, 0.0, 0.0, 178.0, 0.0, 270.0)
	_region_entry_panel.modulate.a = clampf(_region_entry_timer / 0.75, 0.0, 1.0)
	if _region_entry_timer <= 0.0:
		_region_entry_center.visible = false


func _build_event_banner() -> void:
	_event_banner_center = CenterContainer.new()
	_event_banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_banner_center.visible = false
	_event_banner_panel = PanelContainer.new()
	_event_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_banner_panel.custom_minimum_size = Vector2(390, 0)
	_event_banner_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.05, 0.08, 0.13, 0.94), Color(0.45, 0.96, 0.86, 0.92), 11, 2, 20, 9
	))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	_event_banner_title = _label("", 17, Color(0.85, 1.0, 0.95))
	_event_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_event_banner_title)
	_event_banner_sub = _label("", 12, Color(0.82, 0.88, 0.96))
	_event_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_event_banner_sub)
	_event_banner_panel.add_child(col)
	_event_banner_center.add_child(_event_banner_panel)
	add_child(_event_banner_center)


func _show_event_banner(title: String, sub: String, accent: Color, duration: float = 2.6) -> void:
	if _event_banner_center == null:
		return
	_event_banner_title.text = title
	_event_banner_title.add_theme_color_override("font_color", accent.lightened(0.28))
	_event_banner_sub.text = sub
	_event_banner_sub.visible = not sub.is_empty()
	_event_banner_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.05, 0.068, 0.115, 0.94), accent, 11, 2, 20, 9
	))
	_event_banner_timer = duration
	_event_banner_center.visible = true
	_event_banner_panel.modulate.a = 1.0


func _refresh_event_banner(delta: float) -> void:
	if _event_banner_center == null or _event_banner_timer <= 0.0:
		return
	_event_banner_timer = maxf(0.0, _event_banner_timer - delta)
	_pin(_event_banner_center, 0.0, 0.0, 1.0, 0.0, 0.0, 272.0, 0.0, 344.0)
	_event_banner_panel.modulate.a = clampf(_event_banner_timer / 0.65, 0.0, 1.0)
	if _event_banner_timer <= 0.0:
		_event_banner_center.visible = false


func _refresh_eth_toast(delta: float) -> void:
	if eth_toast_pill == null or _eth_toast_timer <= 0.0:
		return
	_eth_toast_timer = maxf(0.0, _eth_toast_timer - delta)
	var tsz := eth_toast_pill.get_combined_minimum_size()
	eth_toast_pill.size = Vector2(maxf(280.0, tsz.x), tsz.y)
	eth_toast_pill.position = Vector2((size.x - eth_toast_pill.size.x) * 0.5, 168.0)
	eth_toast_pill.modulate.a = clampf(_eth_toast_timer / 0.7, 0.0, 1.0)
	if _eth_toast_timer <= 0.0:
		eth_toast_pill.visible = false


func _step_war_superchat_banner(delta: float) -> void:
	if _superchat_center == null or _superchat_timer <= 0.0:
		return
	_superchat_timer = maxf(0.0, _superchat_timer - delta)
	_superchat_panel.modulate.a = clampf(_superchat_timer / 0.8, 0.0, 1.0)
	if _superchat_timer <= 0.0:
		_superchat_center.visible = false


func _build_castle_war_hud() -> void:
	# 1. Weekly Champion Buff badge (+20% HP/MP/ATK)
	_champion_buff_pill = PanelContainer.new()
	_champion_buff_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_champion_buff_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.10, 0.08, 0.03, 0.90),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.88),
		9, 1, 10, 5
	))
	_champion_buff_label = _label("", 11, MenuTheme.GOLD_BRIGHT)
	_champion_buff_pill.add_child(_champion_buff_label)
	_champion_buff_pill.visible = false
	add_child(_champion_buff_pill)

	# 2. Personal K/D & Castle Box share pill below 3-nation scoreboard
	_war_kd_center = CenterContainer.new()
	_war_kd_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_war_kd_center.visible = false
	var kd_pill := PanelContainer.new()
	kd_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kd_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.07, 0.11, 0.88),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.55),
		8, 1, 12, 4
	))
	_war_kd_label = _label("", 11, MenuTheme.GOLD_BRIGHT)
	kd_pill.add_child(_war_kd_label)
	_war_kd_center.add_child(kd_pill)
	add_child(_war_kd_center)

	# 3. Nation-Wide War Party panel (right sidebar in ZONE_WAR)
	_war_party_panel = _panel()
	_war_party_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_war_party_panel.visible = false
	var wp_margin := MarginContainer.new()
	wp_margin.add_theme_constant_override("margin_left", 10)
	wp_margin.add_theme_constant_override("margin_right", 10)
	wp_margin.add_theme_constant_override("margin_top", 8)
	wp_margin.add_theme_constant_override("margin_bottom", 8)
	var wp_col := VBoxContainer.new()
	wp_col.add_theme_constant_override("separation", 5)
	_war_party_title = _label("Grupo da Nação", 12, MenuTheme.GOLD_BRIGHT)
	wp_col.add_child(_war_party_title)
	_war_party_voice_lbl = _label("Voz da Nação ativa (V/Z)", 10, Color(0.55, 0.94, 0.68))
	wp_col.add_child(_war_party_voice_lbl)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(248, 160)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_war_party_list = VBoxContainer.new()
	_war_party_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_war_party_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_war_party_list)
	wp_col.add_child(scroll)

	# Guild Leader Tactical Superchat input bar
	_war_superchat_row = HBoxContainer.new()
	_war_superchat_row.add_theme_constant_override("separation", 4)
	_war_superchat_row.visible = false
	_war_superchat_input = LineEdit.new()
	_war_superchat_input.placeholder_text = "Superchat tático (/war)..."
	_war_superchat_input.max_length = CastleWarRules.SUPERCHAT_MAX_LEN
	_war_superchat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_war_superchat_input.add_theme_font_size_override("font_size", 11)
	_war_superchat_input.text_submitted.connect(func(txt: String) -> void:
		if not txt.strip_edges().is_empty():
			Game.request_war_superchat(txt)
			_war_superchat_input.text = ""
		_war_superchat_input.release_focus()
	)
	_war_superchat_row.add_child(_war_superchat_input)
	var sc_btn := Button.new()
	sc_btn.text = "SC"
	sc_btn.custom_minimum_size = Vector2(36, 26)
	sc_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_cta(sc_btn, GOLD)
	sc_btn.pressed.connect(func() -> void:
		var txt := _war_superchat_input.text.strip_edges()
		if not txt.is_empty():
			Game.request_war_superchat(txt)
			_war_superchat_input.text = ""
		_war_superchat_input.release_focus()
	)
	_war_superchat_row.add_child(sc_btn)
	wp_col.add_child(_war_superchat_row)
	wp_margin.add_child(wp_col)
	_war_party_panel.add_child(wp_margin)
	add_child(_war_party_panel)

	# 4. Tactical War Superchat top banner overlay
	_superchat_center = CenterContainer.new()
	_superchat_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_superchat_center.visible = false
	_superchat_panel = PanelContainer.new()
	_superchat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_superchat_panel.custom_minimum_size = Vector2(460, 0)
	_superchat_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.08, 0.06, 0.12, 0.94),
		GOLD,
		10, 2, 16, 8
	))
	var sc_box := VBoxContainer.new()
	sc_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc_box.add_theme_constant_override("separation", 2)
	_superchat_title = _label("", 12, MenuTheme.GOLD_BRIGHT)
	_superchat_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc_box.add_child(_superchat_title)
	_superchat_body = _label("", 15, Color.WHITE)
	_superchat_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_superchat_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc_box.add_child(_superchat_body)
	_superchat_panel.add_child(sc_box)
	_superchat_center.add_child(_superchat_panel)
	add_child(_superchat_center)


func _refresh_castle_war_hud() -> void:
	if _champion_buff_pill != null:
		var mult := Game.champion_stat_multiplier(Game.my_faction)
		if mult > 1.0:
			var secs := Game.champion_seconds_left()
			_champion_buff_label.text = "Campeão do Castelo · +20%% HP/MP/ATK (%dd %02dh)" % [secs / 86400, (secs % 86400) / 3600]
			_champion_buff_pill.visible = true
		else:
			_champion_buff_pill.visible = false
	var in_war_battle := Game.is_mmorpg_active() and Game.my_zone_id == ZoneRules.ZONE_WAR and Game.is_castle_war_active_now()
	if _war_kd_center != null:
		_war_kd_center.visible = in_war_battle
		if in_war_battle:
			var k := int(Game.c_castle_war.get("my_kills", 0))
			var d := int(Game.c_castle_war.get("my_deaths", 0))
			var est := int(Game.c_castle_war.get("my_est_share", 0))
			_war_kd_label.text = "Seu K/D: %d / %d  ·  Caixa: %d Ouro  ·  Parte est.: ~%d Ouro" % [k, d, Game.c_castle_box, est]
	if _war_party_panel != null:
		_war_party_panel.visible = in_war_battle
		if _quest_tracker_panel != null and in_war_battle:
			_quest_tracker_panel.visible = false


func _refresh_war_party_panel() -> void:
	if _war_party_panel == null or _war_party_list == null:
		return
	var in_war_battle := Game.is_mmorpg_active() and Game.my_zone_id == ZoneRules.ZONE_WAR and Game.is_castle_war_active_now()
	_war_party_panel.visible = in_war_battle
	if not in_war_battle:
		return
	var members: Array = Game.c_war_party
	_war_party_title.text = "Grupo da Nação · %s (%d)" % [Game.nation_name(Game.my_faction), members.size()]
	if Game.c_war_am_muted:
		_war_party_voice_lbl.text = "SUA VOZ FOI SILENCIADA POR UM LÍDER"
		_war_party_voice_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	else:
		_war_party_voice_lbl.text = "Voz da Nação ativa (V / Z)" + (" · Poder de Líder" if Game.c_war_am_leader else "")
		_war_party_voice_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 0.68))
	_war_superchat_row.visible = Game.c_war_am_leader
	for c in _war_party_list.get_children():
		c.queue_free()
	var my_pid := Game.local_peer_id()
	for entry in members:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = entry
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var tag := str(m.get("guild_tag", ""))
		var ldr_prefix := "[L] " if bool(m.get("is_leader", false)) else ""
		var tag_prefix := ("[%s] " % tag) if not tag.is_empty() else ""
		var name_col := MenuTheme.GOLD_BRIGHT if bool(m.get("is_leader", false)) else (Color(0.65, 0.65, 0.72) if not bool(m.get("alive", true)) else Color.WHITE)
		var nm := _label("%s%s%s" % [ldr_prefix, tag_prefix, str(m.get("name", "?"))], 11, name_col)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(nm)
		var hp_pct := int(round(100.0 * float(m.get("hp", 0)) / maxf(1.0, float(m.get("max_hp", 1)))))
		var hp_lbl := _label("%d%%" % hp_pct, 10, Color(0.52, 0.92, 0.56) if hp_pct > 35 else Color(1.0, 0.45, 0.45))
		row.add_child(hp_lbl)
		var muted_now := bool(m.get("voice_muted", false))
		var pid_m := int(m.get("peer_id", 0))
		if Game.c_war_am_leader and pid_m != my_pid:
			var ck := str(m.get("char_key", ""))
			var mbtn := Button.new()
			mbtn.text = "Ativar" if muted_now else "Mutar"
			mbtn.custom_minimum_size = Vector2(48, 22)
			mbtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(mbtn, Color(0.55, 0.92, 0.62) if muted_now else MenuTheme.DANGER, 6, 10, 3)
			mbtn.pressed.connect(func() -> void:
				Game.request_war_voice_mute(ck, not muted_now)
			)
			row.add_child(mbtn)
		elif muted_now:
			row.add_child(_label("MUDO", 10, Color(1.0, 0.45, 0.45)))
		_war_party_list.add_child(row)
	if Game.preview:
		var solo_btns := HBoxContainer.new()
		solo_btns.add_theme_constant_override("separation", 6)
		var back_btn := Button.new()
		back_btn.text = "Praça do Castelo"
		back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back_btn.custom_minimum_size = Vector2(0, 26)
		back_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(back_btn, GOLD, 6, 8, 4)
		back_btn.pressed.connect(func() -> void:
			Game.request_zone_travel(ZoneRules.ZONE_CASTLE)
		)
		solo_btns.add_child(back_btn)
		var fin_btn := Button.new()
		fin_btn.text = "Encerrar (Solo)"
		fin_btn.custom_minimum_size = Vector2(102, 26)
		fin_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(fin_btn, Color(0.50, 0.94, 0.62), 6, 8, 4)
		fin_btn.pressed.connect(func() -> void:
			Game.solo_end_castle_war()
		)
		solo_btns.add_child(fin_btn)
		_war_party_list.add_child(solo_btns)


func _on_war_superchat(sender_name: String, nation: String, guild_tag: String, text: String) -> void:
	var tag := ("[%s] " % guild_tag) if not guild_tag.is_empty() else ""
	var col := Game.nation_color(nation)
	if _superchat_center != null and _superchat_panel != null:
		_superchat_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.06, 0.06, 0.11, 0.94),
			col,
			10, 2, 16, 8
		))
		_superchat_title.text = "SUPERCHAT DE GUERRA · %s%s (%s)" % [tag, sender_name, Game.nation_name(nation)]
		_superchat_title.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.35))
		_superchat_body.text = text
		_superchat_panel.modulate.a = 1.0
		_superchat_center.visible = true
		_superchat_timer = 6.0
	_chat_add("[color=#ffd166][b][SUPERCHAT %s%s]:[/b][/color] %s\n" % [tag.xml_escape(), sender_name.xml_escape(), text.xml_escape()])


func _nation_column(columns: HBoxContainer, code: String) -> Label:
	var panel := _panel()
	var box := VBoxContainer.new()
	var color := Game.nation_color(code)
	box.add_child(_label(Game.nation_name(code), 13, color))
	var score := _label("0", 22, color)
	box.add_child(score)
	panel.add_child(box)
	columns.add_child(panel)
	return score


func _refresh_clock_and_scores() -> void:
	if Game.tower:
		score_center.visible = false
		if peacetime_war_center != null:
			peacetime_war_center.visible = false
		return
	if Game.uses_war_castle_at_origin():
		score_center.visible = true
		if peacetime_war_center != null:
			peacetime_war_center.visible = false
		_refresh_relic_carry_scoreboard(Game.current_relic_carry_state())
		if coords_label != null:
			coords_label.text = "Castelo · Guerra"
		_refresh_war_demo_overlays()
		if banner_panel != null:
			banner_panel.visible = false
		return
	if Game.is_mmorpg_active():
		var in_war_battle := Game.my_zone_id == ZoneRules.ZONE_WAR and Game.is_castle_war_active_now()
		if in_war_battle:
			score_center.visible = true
			if peacetime_war_center != null:
				peacetime_war_center.visible = false
			var rc := Game.current_relic_carry_state()
			_refresh_relic_carry_scoreboard(rc)
			var aw: Dictionary = Game.c_castle_war.get("active_war", {})
			var rem := int(aw.get("seconds_left", 0))
			if rem > 0 and str(rc.get("winner", "")).is_empty():
				timer_label.text = "%02d:%02d · 3 Relíquias" % [rem / 60, rem % 60]
		else:
			score_center.visible = false
			if peacetime_war_center != null:
				var war_text := ""
				if not Game.preview and not Game.is_in_dungeon_zone():
					if Game.c_war_open:
						war_text = "GUERRA DO CASTELO ABERTA — Entre no Arauto!"
					elif Game.c_war_next_in > 0 and Game.c_war_next_in <= WarScheduleRules.COUNTDOWN_SECONDS:
						war_text = "Guerra do Castelo começa em %02d:%02d" % [Game.c_war_next_in / 60, Game.c_war_next_in % 60]
				peacetime_war_center.visible = not war_text.is_empty()
				if peacetime_war_label != null and not war_text.is_empty():
					peacetime_war_label.text = war_text
		if coords_label != null and not Game.is_in_dungeon_zone():
			coords_label.text = str(ZoneRules.zone_spec(Game.my_zone_id).get("name", "Castelo Central"))
		_refresh_castle_war_hud()
		_refresh_war_demo_overlays()
		_refresh_banner()
		return
	if Game.is_peacetime_castle():
		score_center.visible = false
		if coords_label != null:
			coords_label.text = "Praça do Castelo"
		if peacetime_war_center != null:
			var show_countdown := Game.c_war_counting and not Game.preview and not Game.castle_lock
			peacetime_war_center.visible = show_countdown
			if show_countdown and peacetime_war_label != null:
				var pt := maxi(0, int(ceil(Game.c_peacetime_left)))
				peacetime_war_label.text = "Guerra começa em %02d:%02d" % [pt / 60, pt % 60]
		_refresh_banner()
		return
	if peacetime_war_center != null:
		peacetime_war_center.visible = false
	score_center.visible = true
	var seconds := int(Game.c_seconds_left)
	var minutes := seconds / 60
	seconds = seconds % 60
	timer_label.text = "%02d:%02d" % [minutes, seconds]
	if coords_label != null and coords_label.text == "Praça do Castelo":
		coords_label.text = "Campos de Varnor"
	score_blue.text = str(Game.c_score["aethor"])
	score_red.text = str(Game.c_score["drakhar"])
	score_uni.text = "0"

	var control := Game.c_control
	relic_bar.value = absf(control)
	if Game.c_holder == "aethor":
		relic_bar.modulate = Game.nation_color("aethor")
		relic_label.text = "Arbone detém"
	elif Game.c_holder == "drakhar":
		relic_bar.modulate = Game.nation_color("drakhar")
		relic_label.text = "Rocket detém"
	elif Game.c_phase == "aguardando":
		relic_bar.modulate = GOLD
		relic_label.text = "Aguardando nações"
	elif Game.c_contested:
		relic_bar.modulate = Color(0.9, 0.9, 0.95)
		if is_zero_approx(control):
			relic_label.text = "Contestada · neutra"
		elif control > 0.0:
			relic_label.text = "Contestada · Arbone %d%%" % int(floor(absf(control) + 0.5))
		else:
			relic_label.text = "Contestada · Rocket %d%%" % int(floor(absf(control) + 0.5))
	elif is_zero_approx(control):
		relic_bar.modulate = GOLD
		relic_label.text = "Neutra"
	elif control > 0.0:
		relic_bar.modulate = Game.nation_color("aethor")
		relic_label.text = "Arbone %d%%" % int(floor(control + 0.5))
	else:
		relic_bar.modulate = Game.nation_color("drakhar")
		relic_label.text = "Rocket %d%%" % int(floor(-control + 0.5))
	_refresh_banner()


## ----------------------------------------------------------------- minimap --

func _build_minimap() -> void:
	minimap = Minimap.new()
	minimap.size = Vector2(164, 164)
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap.gui_input.connect(_on_minimap_input)
	add_child(minimap)
	coords_label = _label("Campos de Varnor", 11, Color(0.96, 0.93, 0.84))
	coords_label.custom_minimum_size = Vector2(188, 0)
	coords_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coords_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	coords_label.add_theme_constant_override("outline_size", 3)
	coords_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.94))
	add_child(coords_label)
	_map_hint_btn = Button.new()
	_map_hint_btn.text = Locale.line(Game.lang, "map_toggle_hint")
	_map_hint_btn.add_theme_font_size_override("font_size", 10)
	MenuTheme.apply_pill(_map_hint_btn, false, MenuTheme.GOLD)
	_map_hint_btn.pressed.connect(toggle_floor_map)
	add_child(_map_hint_btn)
	ping_label = _label("", 11, Color(0.45, 0.92, 0.58))
	ping_label.custom_minimum_size = Vector2(164, 0)
	ping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ping_label.visible = false
	add_child(ping_label)


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			AudioDirector.play_ui("ui_click")
			toggle_floor_map()
			accept_event()


func _build_floor_map_overlay() -> void:
	_floor_map_overlay = Control.new()
	_floor_map_overlay.name = "FloorMapOverlay"
	_floor_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_floor_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_floor_map_overlay.visible = false
	add_child(_floor_map_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.045, 0.62)
	bg.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_floor_map()
	)
	_floor_map_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor_map_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(650, 512)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(
		Color(0.048, 0.058, 0.098, 0.96), MenuTheme.GOLD, 12, 2, 18, 14
	))
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	_floor_map_title = _label(Locale.line(Game.lang, "map_floor_title"), 18, MenuTheme.GOLD_BRIGHT)
	_floor_map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dfont := IntroLoreData.resolve_display_font()
	if dfont != null:
		_floor_map_title.add_theme_font_override("font", dfont)
	hdr.add_child(_floor_map_title)

	_floor_map_mode_pill = PanelContainer.new()
	_floor_map_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.06, 0.16, 0.21, 0.95), Color(0.42, 0.88, 1.0, 0.85), 7, 1, 9, 3
	))
	_floor_map_mode_lbl = _label("", 12, Color(0.75, 0.95, 1.0))
	_floor_map_mode_pill.add_child(_floor_map_mode_lbl)
	hdr.add_child(_floor_map_mode_pill)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 28)
	MenuTheme.apply_button(close_btn, MenuTheme.GOLD, 6, 8, 2)
	close_btn.pressed.connect(close_floor_map)
	hdr.add_child(close_btn)
	outer.add_child(hdr)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)

	var canvas := FloorMapCanvas.new()
	canvas.custom_minimum_size = Vector2(416, 416)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor_map_canvas = canvas
	body.add_child(canvas)

	var legend_panel := PanelContainer.new()
	legend_panel.custom_minimum_size = Vector2(182, 416)
	legend_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.038, 0.046, 0.078, 0.92), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.30), 9, 1, 12, 10
	))
	body.add_child(legend_panel)

	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override("separation", 8)
	legend_panel.add_child(lcol)
	var lhdr := _label("LEGENDA" if Game.lang == "pt-BR" else "LEGEND", 11, MenuTheme.GOLD)
	lcol.add_child(lhdr)
	var items := [
		[Color(1.0, 0.96, 0.72), "map_legend_you"],
		[Color(0.35, 0.75, 1.0), "map_legend_party"],
		[Color(0.98, 0.24, 0.28), "map_legend_boss"],
		[Color(0.92, 0.38, 0.30), "map_legend_mob"],
		[Color(1.0, 0.84, 0.30), "map_legend_alquimista"],
		[Color(0.42, 0.98, 0.86), "map_legend_stairs"],
		[Color(0.46, 0.88, 1.0), "map_legend_return"],
		[Color(0.42, 0.98, 0.78), "map_legend_safe"],
		[Color(0.54, 0.60, 0.72), "map_legend_cover"],
	]
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var sw := ColorRect.new()
		sw.color = it[0] as Color
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var lbl := _label(Locale.line(Game.lang, str(it[1])), 12, MenuTheme.TEXT_PRIMARY)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		lcol.add_child(row)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_child(sp)
	var hint_lbl := _label(Locale.line(Game.lang, "map_close_hint"), 11, MenuTheme.TEXT_SUBTLE)
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lcol.add_child(hint_lbl)

	panel.add_child(MenuTheme.FiligreeFrame.new())


func _refresh_floor_map_header() -> void:
	if _floor_map_title == null:
		return
	var floor_word := Locale.line(Game.lang, "floor")
	if Game.is_in_dungeon_zone():
		var dspec := DungeonRules.dungeon_spec(Game.my_zone_id)
		var dname := Locale.line(Game.lang, str(dspec.get("name_key", "")))
		if dname.is_empty():
			dname = str(dspec.get("name", Game.my_zone_id))
		_floor_map_title.text = "%s  ·  %s %d/%d" % [dname, floor_word, Game.my_dungeon_floor, DungeonRules.FLOORS_PER_DUNGEON]
		_floor_map_mode_pill.visible = true
		_floor_map_mode_lbl.text = Locale.line(Game.lang, "dungeon_badge_pvp" if Game.my_dungeon_pvp else "dungeon_badge_pve")
		if Game.my_dungeon_pvp:
			_floor_map_mode_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.62))
			_floor_map_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
				Color(0.28, 0.06, 0.07, 0.96), Color(1.0, 0.36, 0.28, 0.92), 7, 1, 9, 3
			))
		else:
			_floor_map_mode_lbl.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
			_floor_map_mode_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
				Color(0.06, 0.16, 0.21, 0.95), Color(0.42, 0.88, 1.0, 0.85), 7, 1, 9, 3
			))
	elif Game.tower:
		_floor_map_title.text = "%s  ·  %s %d" % [Locale.line(Game.lang, "title"), floor_word, Game.tower_floor]
		_floor_map_mode_pill.visible = true
		_floor_map_mode_lbl.text = Locale.line(Game.lang, "dungeon_badge_pvp" if Game.tower_pvp else "dungeon_badge_pve")
	else:
		_floor_map_title.text = str(ZoneRules.zone_spec(Game.my_zone_id).get("name", Locale.line(Game.lang, "map_floor_title")))
		_floor_map_mode_pill.visible = false


func toggle_floor_map() -> void:
	if _floor_map_open:
		close_floor_map()
	else:
		if has_open_panel():
			close_active_panel()
		_floor_map_open = true
		_floor_map_overlay.visible = true
		Game.ui_modal_open = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_floor_map_header()
		if _floor_map_canvas != null:
			_floor_map_canvas.queue_redraw()


func close_floor_map() -> void:
	if not _floor_map_open:
		return
	_floor_map_open = false
	if _floor_map_overlay != null:
		_floor_map_overlay.visible = false
	if not has_open_panel():
		Game.ui_modal_open = false


func _refresh_ping(delta: float) -> void:
	if ping_label == null:
		return
	if not bool(Game.settings.get("show_perf", true)):
		ping_label.visible = false
		return
	_ping_accum += delta
	if _ping_accum < 0.5:
		return
	_ping_accum = 0.0
	var fps := int(round(Engine.get_frames_per_second()))
	var rtt := Game.get_ping_ms()
	ping_label.visible = true
	if rtt < 0:
		ping_label.text = "%d FPS" % fps
		ping_label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.96))
		return
	ping_label.text = "%d FPS · %d ms" % [fps, rtt]
	if rtt <= 60:
		ping_label.add_theme_color_override("font_color", Color(0.45, 0.92, 0.58))
	elif rtt <= 120:
		ping_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.38))
	else:
		ping_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))


## --------------------------------------------------------------------- chat --

func _build_chat() -> void:
	chat_block = Control.new()
	chat_block.name = "ChatFrame"
	chat_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := _panel()
	chat_panel = panel
	panel.custom_minimum_size = CHAT_SIZE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(420, 150)
	chat_log.meta_clicked.connect(_on_chat_meta)
	box.add_child(chat_log)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	chat_tab_all = Button.new()
	chat_tab_all.text = "Geral"
	chat_tab_all.toggle_mode = true
	chat_tab_all.button_pressed = true
	chat_tab_all.pressed.connect(func() -> void: _set_chat_mode("all"))
	chat_tab_nation = Button.new()
	chat_tab_nation.text = "Nação"
	chat_tab_nation.toggle_mode = true
	chat_tab_nation.pressed.connect(func() -> void: _set_chat_mode("nation"))
	chat_tab_guild = Button.new()
	chat_tab_guild.text = Locale.line(Game.lang, "chat_mode_guild")
	chat_tab_guild.toggle_mode = true
	chat_tab_guild.pressed.connect(func() -> void: _set_chat_mode("guild"))
	chat_tab_party = Button.new()
	chat_tab_party.text = Locale.line(Game.lang, "chat_mode_party")
	chat_tab_party.toggle_mode = true
	chat_tab_party.pressed.connect(func() -> void: _set_chat_mode("party"))
	chat_tab_dm = Button.new()
	chat_tab_dm.text = Locale.line(Game.lang, "chat_mode_dm")
	chat_tab_dm.toggle_mode = true
	chat_tab_dm.pressed.connect(func() -> void: _set_chat_mode("dm"))
	tabs.add_child(chat_tab_all)
	tabs.add_child(chat_tab_nation)
	tabs.add_child(chat_tab_guild)
	tabs.add_child(chat_tab_party)
	chat_tab_trade = Button.new()
	chat_tab_trade.text = ChatRules.TRADE_TAG
	chat_tab_trade.toggle_mode = true
	chat_tab_trade.pressed.connect(func() -> void: _set_chat_mode("trade"))
	tabs.add_child(chat_tab_dm)
	tabs.add_child(chat_tab_trade)
	box.add_child(tabs)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Diga algo ao reino…"
	chat_input.custom_minimum_size = Vector2(330, 30)
	chat_input.text_submitted.connect(_on_chat_submit)
	row.add_child(chat_input)
	chat_mic = Button.new()
	chat_mic.text = Locale.line(Game.lang, "voice_btn")
	chat_mic.custom_minimum_size = Vector2(44, 30)
	chat_mic.focus_mode = Control.FOCUS_NONE
	chat_mic.visible = false
	chat_mic.tooltip_text = Locale.line(Game.lang, "voice_note_hold")
	chat_mic.button_down.connect(_on_chat_mic_down)
	chat_mic.button_up.connect(_on_chat_mic_up)
	row.add_child(chat_mic)
	var send := Button.new()
	send.text = "Enviar"
	send.pressed.connect(func() -> void: _on_chat_submit(chat_input.text))
	row.add_child(send)
	box.add_child(row)
	panel.add_child(box)
	chat_block.add_child(panel)
	add_child(chat_block)
	_bind_block(chat_block, _place_chat, Vector2(CHAT_SIZE.x - GRIP_SIZE - 4.0, 4.0))
	_replay_chat_scrollback()


## Add one BBCode line to the chat and keep it in the 30 line scrollback that
## survives zone changes and scene reloads.
func _chat_add(bbcode: String) -> void:
	if chat_log == null:
		return
	chat_log.append_text(bbcode)
	Game.chat_scrollback = ChatRules.push_scrollback(Game.chat_scrollback, bbcode)


func _replay_chat_scrollback() -> void:
	if chat_log == null:
		return
	for line in Game.chat_scrollback:
		chat_log.append_text(str(line))


func _set_chat_mode(mode: String) -> void:
	chat_nation_tab = (mode == "nation")
	chat_guild_tab = (mode == "guild")
	chat_party_tab = (mode == "party")
	chat_dm_tab = (mode == "dm")
	chat_trade_tab = (mode == "trade")
	if chat_tab_trade != null:
		chat_tab_trade.button_pressed = chat_trade_tab
	chat_tab_all.button_pressed = (mode == "all")
	chat_tab_nation.button_pressed = chat_nation_tab
	if chat_tab_guild != null:
		chat_tab_guild.button_pressed = chat_guild_tab
	if chat_tab_party != null:
		chat_tab_party.button_pressed = chat_party_tab
	if chat_tab_dm != null:
		chat_tab_dm.button_pressed = chat_dm_tab
	if chat_mic != null:
		chat_mic.visible = chat_dm_tab or chat_party_tab
	if chat_input != null:
		if chat_dm_tab:
			var who := _chat_dm_target if not _chat_dm_target.is_empty() else Game.last_whisper_name
			if not who.is_empty():
				chat_input.placeholder_text = Locale.line(Game.lang, "chat_dm_placeholder_to") % who
			else:
				chat_input.placeholder_text = Locale.line(Game.lang, "chat_dm_placeholder")
		elif chat_trade_tab:
			chat_input.placeholder_text = "Troca / procurando grupo (todas as zonas)…"
		else:
			chat_input.placeholder_text = "Diga algo ao reino…"


func _chat_voice_channel() -> String:
	return "party" if chat_party_tab else "dm"


func _on_chat_mic_down() -> void:
	var target := _chat_dm_target if not _chat_dm_target.is_empty() else Game.last_whisper_name
	if Game.voice_note_begin(_chat_voice_channel(), target):
		AudioDirector.play_ui("ui_click")


func _on_chat_mic_up() -> void:
	if not Game.voice_peer.recording_note:
		return
	# Letting go away from the button cancels the note.
	var inside := chat_mic.get_global_rect().has_point(get_global_mouse_position())
	Game.voice_note_end(inside)


func _refresh_chat_mic() -> void:
	if chat_mic == null or not chat_mic.visible:
		return
	if Game.voice_peer != null and Game.voice_peer.recording_note:
		var inside := chat_mic.get_global_rect().has_point(get_global_mouse_position())
		chat_mic.text = ("● %.1fs" % Game.voice_peer.note_seconds()) if inside else "✕"
	else:
		chat_mic.text = Locale.line(Game.lang, "voice_btn")


func _on_voice_note(channel: String, who: String, duration: float, note_id: String, wave: String, outgoing: bool) -> void:
	if chat_log == null:
		return
	var tag := Locale.line(Game.lang, "chat_mode_party") if channel == "party" else Locale.line(Game.lang, "chat_whisper")
	var arrow := "→ " if outgoing else ""
	var color := "d2b4ff" if channel == "party" else "f0c8de"
	_chat_add("[color=#%s][%s][/color] %s[color=#f7e4ef]%s[/color] [url=note:%s][color=#9ee6ff]▶ %s %d:%02d[/color][/url]\n" % [
		color, tag, arrow, who.xml_escape(), note_id, wave, int(duration) / 60, int(duration) % 60,
	])
	if channel == "dm" and not who.strip_edges().is_empty():
		_chat_dm_target = who.strip_edges()
		if chat_dm_tab:
			_set_chat_mode("dm")


func _on_chat_meta(meta: Variant) -> void:
	var m := str(meta)
	if not m.begins_with("note:"):
		return
	var note_id := m.substr(5)
	AudioDirector.play_ui("ui_click")
	if not Game.voice_peer.play_note(note_id):
		_chat_add("[color=#ebd287][%s][/color] [color=#d8dce6]%s[/color]\n" % [Locale.line(Game.lang, "social_title"), Locale.line(Game.lang, "voice_note_gone").xml_escape()])


func _on_chat_submit(text: String) -> void:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return
	if chat_guild_tab and not trimmed.begins_with("/"):
		Game.send_guild_chat(trimmed)
	elif chat_party_tab and not trimmed.begins_with("/"):
		Game.send_party_chat(trimmed)
	elif chat_trade_tab and not trimmed.begins_with("/"):
		Game.send_trade_chat(trimmed)
	elif chat_dm_tab and not trimmed.begins_with("/"):
		var target := _chat_dm_target if not _chat_dm_target.is_empty() else Game.last_whisper_name
		if not target.is_empty():
			Game.send_whisper("%s %s" % [target, trimmed])
		else:
			Game.send_whisper(trimmed)
	else:
		Game.send_chat(trimmed, chat_nation_tab)
	chat_input.clear()


func _on_chat(sender_name: String, faction: String, text: String, to_nation: bool) -> void:
	if sender_name.is_empty():
		_chat_add("[color=#d8dce6]%s[/color]\n" % text.xml_escape())
		return
	var color := Game.nation_color(faction) if Game.NATIONS.has(faction) else Color(0.9, 0.9, 0.95)
	var channel := "[color=#ffdd88][Nação][/color] " if to_nation else ""
	_chat_add(
		"%s[color=#%s]%s[/color]: %s\n" % [channel, color.to_html(false), sender_name, text.xml_escape()]
	)


func focus_whisper(p_name: String) -> void:
	if chat_input == null:
		return
	close_active_panel()
	_chat_dm_target = p_name.strip_edges()
	_set_chat_mode("dm")
	chat_input.text = "/w %s " % _chat_dm_target
	chat_input.grab_focus()
	chat_input.caret_column = chat_input.text.length()


func _on_trade_chat(sender_name: String, faction: String, text: String) -> void:
	var color := Game.nation_color(faction) if Game.NATIONS.has(faction) else Color(0.9, 0.9, 0.95)
	_chat_add("[color=#8fe3b0][%s][/color] [color=#%s]%s[/color]: %s\n" % [ChatRules.TRADE_TAG, color.to_html(false), sender_name.xml_escape(), text.xml_escape()])


func _on_party_chat(sender_name: String, text: String) -> void:
	if chat_log == null:
		return
	var prefix := "[color=#d2b4ff][%s][/color] " % Locale.line(Game.lang, "chat_mode_party")
	_chat_add("%s[color=#ead8ff]%s[/color]: %s\n" % [prefix, sender_name.xml_escape(), text.xml_escape()])


func _on_whisper(who: String, text: String, outgoing: bool) -> void:
	if chat_log == null:
		return
	if not who.strip_edges().is_empty():
		_chat_dm_target = who.strip_edges()
	if not outgoing:
		AudioDirector.play_ui("ui_click")
	var label := Locale.line(Game.lang, "chat_whisper")
	var arrow := "→ " if outgoing else ""
	_chat_add("[color=#f0c8de][%s][/color] %s[color=#f7e4ef]%s[/color]: %s\n" % [label, arrow, who.xml_escape(), text.xml_escape()])
	if chat_dm_tab:
		_set_chat_mode("dm")


func _on_social_feedback(code: String) -> void:
	if _active_panel_id == "social" or chat_log == null:
		return
	var line := Locale.line(Game.lang, code)
	if line.is_empty():
		line = code
	_chat_add("[color=#ebd287][%s][/color] [color=#d8dce6]%s[/color]\n" % [Locale.line(Game.lang, "social_title"), line.xml_escape()])


func _on_social_changed() -> void:
	_refresh_party_panel()
	_refresh_social_badge()


func _on_guild_chat(sender_name: String, guild_tag: String, text: String) -> void:
	if chat_log == null:
		return
	var tag := GuildRules.format_tag(guild_tag)
	var prefix := "[color=#58e69a][%s][/color] " % Locale.line(Game.lang, "chat_mode_guild")
	var who := ("%s %s" % [tag, sender_name]).strip_edges()
	_chat_add("%s[color=#9ef5c0]%s[/color]: %s\n" % [prefix, who.xml_escape(), text.xml_escape()])


## ---------------------------------------------------------------- skill bar --

func _build_skill_bar() -> void:
	skill_block = Control.new()
	skill_block.name = "SkillFrame"
	skill_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := HBoxContainer.new()
	# The grip sits to the left of the strip so a slot click still fires the skill.
	bar.position = Vector2(GRIP_SIZE + 6.0, 0)
	bar.add_theme_constant_override("separation", 8)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
	for i in keys.size():
		# Plain Panel (not PanelContainer) so child rects are never forced to
		# overlap or stretch the cooldown shade across a ready slot.
		var slot := Panel.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.clip_contents = true
		var style := StyleBoxFlat.new()
		style.bg_color = SLOT_TINTS[i]
		style.set_corner_radius_all(8)
		style.set_border_width_all(2)
		style.border_color = PANEL_LINE
		slot.add_theme_stylebox_override("panel", style)

		var skill := SkillData.get_class_slot(Game.my_class, i, _bar_evolutions())
		var active := bool(skill.get("active", false))

		if active:
			var icon := SkillIcon.new()
			icon.skill = skill
			icon.slot_index = i
			icon.position = Vector2.ZERO
			icon.size = Vector2(SLOT_SIZE, SLOT_SIZE)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(icon)

		# Top-left key badge with its own dark pill so the digit never blends
		# into the emblem or skill name.
		var badge := Panel.new()
		badge.position = Vector2(3, 3)
		badge.size = Vector2(16, 16)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color = Color(0.05, 0.06, 0.09, 0.82 if active else 0.45)
		badge_style.set_corner_radius_all(4)
		badge.add_theme_stylebox_override("panel", badge_style)
		var key_label := _label(keys[i], 10, Color(1.0, 0.92, 0.58) if active else Color(0.65, 0.68, 0.76, 0.55))
		key_label.position = Vector2.ZERO
		key_label.size = Vector2(16, 16)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(key_label)
		slot.add_child(badge)

		var skill_name := str(skill.get("name", ""))
		var name_size := 10
		if skill_name.contains(" "):
			name_size = 9 if skill_name.length() <= 12 else 8
		elif skill_name.length() > 9:
			name_size = 8
		elif skill_name.length() > 7:
			name_size = 9
		var name_label := _label(skill_name, name_size, Color(1.0, 1.0, 1.0))
		name_label.anchor_left = 0.0
		name_label.anchor_right = 1.0
		name_label.anchor_top = 0.0
		name_label.anchor_bottom = 0.0
		name_label.offset_left = 2.0
		name_label.offset_right = -2.0
		name_label.offset_top = 20.0
		name_label.offset_bottom = 48.0
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.clip_text = true
		name_label.add_theme_constant_override("line_spacing", -3)
		name_label.add_theme_constant_override("outline_size", 3)
		name_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.visible = active
		slot.add_child(name_label)
		slot_name_labels.append(name_label)

		var cost_text := _cost_text(skill) if active else ""
		var cost_label := _label(cost_text, 8, COST_OK)
		cost_label.anchor_left = 0.0
		cost_label.anchor_right = 1.0
		cost_label.anchor_top = 1.0
		cost_label.anchor_bottom = 1.0
		cost_label.offset_left = 2.0
		cost_label.offset_right = -2.0
		cost_label.offset_top = -15.0
		cost_label.offset_bottom = -3.0
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost_label.add_theme_constant_override("outline_size", 2)
		cost_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
		cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_label.visible = active
		slot.add_child(cost_label)

		# Cooldown overlay: hidden while ready, rises from the bottom during
		# cooldown so the slot only ever darkens while recharging.
		var overlay := ColorRect.new()
		overlay.color = Color(0.0, 0.0, 0.0, 0.66)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.position = Vector2.ZERO
		overlay.size = Vector2(SLOT_SIZE, 0)
		overlay.visible = false
		slot.add_child(overlay)

		var remain_label := _label("", 17, Color(1.0, 0.95, 0.65))
		remain_label.position = Vector2.ZERO
		remain_label.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		remain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		remain_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		remain_label.add_theme_constant_override("outline_size", 4)
		remain_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		remain_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		remain_label.visible = false
		slot.add_child(remain_label)

		var lock_mark := ColorRect.new()
		lock_mark.color = Color(0.03, 0.03, 0.05, 0.72)
		lock_mark.position = Vector2.ZERO
		lock_mark.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		lock_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lock_label := _label(Locale.line(Game.lang, "skill_unlock_at") % SkillProgressionRules.skill_unlock_level(i), 12, Color(1.0, 0.82, 0.45))
		lock_label.position = Vector2.ZERO
		lock_label.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock_label.add_theme_constant_override("outline_size", 3)
		lock_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_mark.add_child(lock_label)
		lock_mark.visible = false
		slot.add_child(lock_mark)
		slot_lock_marks.append(lock_mark)
		if i == 0:
			auto_button = Button.new()
			auto_button.name = "Auto"
			auto_button.text = "Auto"
			auto_button.toggle_mode = true
			auto_button.focus_mode = Control.FOCUS_NONE
			auto_button.position = Vector2(SLOT_SIZE - 40.0, 2.0)
			auto_button.size = Vector2(38.0, 16.0)
			auto_button.add_theme_font_size_override("font_size", 9)
			var auto_idle := StyleBoxFlat.new()
			auto_idle.bg_color = Color(0.12, 0.11, 0.09, 0.92)
			auto_idle.set_corner_radius_all(3)
			auto_idle.set_border_width_all(1)
			auto_idle.border_color = Color(0.62, 0.54, 0.34, 0.95)
			var auto_on := StyleBoxFlat.new()
			auto_on.bg_color = Color(1.0, 0.82, 0.28, 1.0)
			auto_on.set_corner_radius_all(3)
			auto_on.set_border_width_all(1)
			auto_on.border_color = Color(1.0, 0.96, 0.75, 1.0)
			auto_button.add_theme_stylebox_override("normal", auto_idle)
			auto_button.add_theme_stylebox_override("hover", auto_idle)
			auto_button.add_theme_stylebox_override("pressed", auto_on)
			auto_button.add_theme_stylebox_override("hover_pressed", auto_on)
			auto_button.add_theme_color_override("font_color", Color(0.93, 0.88, 0.74))
			auto_button.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86))
			auto_button.add_theme_color_override("font_pressed_color", Color(0.16, 0.1, 0.02))
			auto_button.add_theme_color_override("font_hover_pressed_color", Color(0.16, 0.1, 0.02))
			auto_button.toggled.connect(_on_auto_toggled)
			slot.add_child(auto_button)

		var mark := PotionMark.new()
		mark.position = Vector2(22.0, 6.0)
		mark.size = Vector2(26.0, 22.0)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.visible = false
		slot.add_child(mark)
		slot_potion_marks.append(mark)
		bar.add_child(slot)
		slot.gui_input.connect(_on_slot_input.bind(i))
		slot.mouse_entered.connect(_show_tooltip.bind(i))
		slot.mouse_entered.connect(_on_slot_slide.bind(i))
		slot.mouse_exited.connect(func() -> void: _hide_tooltip())
		slot_overlays.append(overlay)
		slot_labels.append(remain_label)
		slot_styleboxes.append(style)
		slot_cooldowns.append(float(skill.get("cooldown", 0.0)))
		slot_skills.append(skill)
		slot_panels.append(slot)
		slot_cost_labels.append(cost_label)
	# The bar is a plain Control child; without this line the whole bar is
	# built in memory and never shown (the bug this fixed).
	skill_block.add_child(bar)
	add_child(skill_block)
	_bar_class = Game.my_class
	_bar_evos = _bar_evolutions()
	_refresh_skill_locks()
	_bind_block(skill_block, _place_skill, Vector2(0, (SLOT_SIZE - GRIP_SIZE) * 0.5))
	_build_tooltip()


## The server owns the class. When the roster it syncs names another class
## than the bar was built for, swap the slots in place so the shortcuts match
## the pawn that is on screen.
func _reskin_skill_bar() -> void:
	if slot_panels.is_empty():
		return
	_refresh_skill_locks()
	_refresh_hero_badge()
	var evos := _bar_evolutions()
	if _bar_class == Game.my_class and _bar_evos == evos:
		return
	_bar_class = Game.my_class
	_bar_evos = evos
	for i in slot_panels.size():
		var skill := SkillData.get_class_slot(Game.my_class, i, evos)
		slot_skills[i] = skill
		slot_cooldowns[i] = float(skill.get("cooldown", 0.0))
		var active := bool(skill.get("active", false))
		if i < slot_name_labels.size():
			(slot_name_labels[i] as Label).text = str(skill.get("name", ""))
			(slot_name_labels[i] as Label).visible = active
		if i < slot_cost_labels.size():
			(slot_cost_labels[i] as Label).text = _cost_text(skill) if active else ""
			(slot_cost_labels[i] as Label).visible = active
		var panel := slot_panels[i] as Control
		var icon: SkillIcon = null
		for child in panel.get_children():
			if child is SkillIcon:
				icon = child as SkillIcon
		if bool(skill.get("active", false)):
			if icon == null:
				icon = SkillIcon.new()
				icon.slot_index = i
				icon.position = Vector2.ZERO
				icon.size = Vector2(SLOT_SIZE, SLOT_SIZE)
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				panel.add_child(icon)
				panel.move_child(icon, 0)
			icon.skill = skill
			icon.queue_redraw()
		elif icon != null:
			icon.queue_free()


## The evolutions the bar shows: only the ones the character's level opened.
func _bar_evolutions() -> String:
	return SkillProgressionRules.filter_evolutions_for_level(Game.my_class, Game.my_evolutions, Game.my_skill_level())


## Dim the class slots the character's level has not opened or not learned yet.
func _refresh_skill_locks() -> void:
	var level := Game.my_skill_level()
	var enforce_learned := Game.skill_progression_enforced()
	for i in slot_lock_marks.size():
		var mark := slot_lock_marks[i] as Control
		if mark == null:
			continue
		var skill: Dictionary = slot_skills[i] if i < slot_skills.size() else {}
		if i <= 0 or not bool(skill.get("active", false)):
			mark.visible = false
			continue
		var unlocked := SkillProgressionRules.is_skill_unlocked(i, level)
		var learned := (not enforce_learned) or SkillProgressionRules.is_skill_learned(i, Game.my_learned_skills, level)
		mark.visible = (not unlocked) or (not learned)


## The hover card: what the skill does, from the SkillData fields.
func _build_tooltip() -> void:
	tooltip = _panel()
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.custom_minimum_size = Vector2(208, 0)
	tooltip.visible = false
	add_child(tooltip)


func _show_tooltip(index: int) -> void:
	var potion_id := _potion_on_slot(index)
	if not potion_id.is_empty():
		_show_potion_tooltip(index, potion_id)
		return
	var skill: Dictionary = slot_skills[index]
	if not bool(skill.get("active", false)):
		_hide_tooltip()
		return
	for child in tooltip.get_children():
		child.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(_label(str(skill.get("name", "")), 15, GOLD))
	var level := Game.my_skill_level()
	if index > 0 and not SkillProgressionRules.is_skill_unlocked(index, level):
		box.add_child(_label(Locale.line(Game.lang, "skill_locked_hint") % SkillProgressionRules.skill_unlock_level(index), 11, Color(1.0, 0.55, 0.45)))
	elif index > 0 and Game.skill_progression_enforced() and not SkillProgressionRules.is_skill_learned(index, Game.my_learned_skills, level):
		var trainer_code := SkillProgressionRules.trainer_for_class(Game.my_class)
		var trainer_spec := CastleLayout.npc_by_code(trainer_code)
		var trainer_name := str(trainer_spec.get("name", "Mestre de Classe"))
		var cost := SkillProgressionRules.skill_gold_cost(index)
		box.add_child(_label(Locale.line(Game.lang, "skill_ready_at_trainer") % [trainer_name, cost], 11, Color(0.38, 0.94, 0.62)))
	for line in _tooltip_lines(skill):
		box.add_child(_label(line, 11, Color(0.88, 0.9, 0.96)))
	var evo_variants: Variant = skill.get("evolutions", {})
	if index > 0 and index <= SkillData.ULTIMATE_SLOT and evo_variants is Dictionary and not (evo_variants as Dictionary).is_empty():
		var evo_level := SkillProgressionRules.evolution_unlock_level(index)
		var evo_text := Locale.line(Game.lang, "evo_tag") + " · " + Locale.line(Game.lang, "skill_unlock_at") % evo_level
		box.add_child(_label(evo_text, 10, GOLD if level >= evo_level else Color(0.62, 0.65, 0.74)))
	tooltip.add_child(box)
	tooltip.visible = true
	tooltip.reset_size()
	var height: float = tooltip.get_combined_minimum_size().y
	var rect: Rect2 = (slot_panels[index] as Control).get_global_rect()
	var local := rect.position - global_position
	tooltip.position = Vector2(
		clampf(local.x - 72, 8, size.x - 216),
		local.y - height - 10)


func _hide_tooltip() -> void:
	if tooltip != null:
		tooltip.visible = false


## Plain-words effect lines, keyed by the fields SkillData carries.
func _tooltip_lines(skill: Dictionary) -> Array:
	var lines: Array = []
	var bits: Array = []
	if skill.has("mp") or skill.has("cooldown"):
		bits = ["MP %d" % int(skill.get("mp", 0)), "recarga %s s" % _fmt_secs(float(skill.get("cooldown", 0.0)))]
		if int(skill.get("shards", 0)) > 0:
			bits.insert(1, "%d ETH" % int(skill["shards"]))
		lines.append(" · ".join(bits))
	if skill.has("damage"):
		var bounds: Vector2i = skill["damage"]
		var kind := " mágico" if str(skill.get("damage_type", "physical")) == "magic" else ""
		lines.append("Dano%s %d–%d" % [kind, bounds.x, bounds.y])
	if skill.has("heal"):
		var heal: Vector2i = skill["heal"]
		lines.append("Cura %d–%d" % [heal.x, heal.y])
	if skill.has("mana_restore"):
		var mana: Vector2i = skill["mana_restore"]
		lines.append("Restaura %d–%d%% de MP" % [mana.x, mana.y])
	if float(skill.get("range", 0.0)) > 0.0:
		lines.append("Alcance %.0f m" % float(skill["range"]))
	if skill.has("radius"):
		lines.append("Raio %.0f m" % float(skill["radius"]))
	if skill.has("stun"):
		lines.append("Atordoa por %s s" % _fmt_secs(float(skill["stun"])))
	if skill.has("slow"):
		lines.append("Lentidão %d%% por %s s" % [
			int(round(float(skill["slow"]) * 100.0)), _fmt_secs(float(skill.get("slow_time", 0.0)))])
	if skill.has("root"):
		lines.append("Prende por %s s" % _fmt_secs(float(skill["root"])))
	if skill.has("vulnerability"):
		lines.append("Vulnerável +%d%% por %s s" % [
			int(round(float(skill["vulnerability"]) * 100.0)), _fmt_secs(float(skill.get("vulnerability_time", 0.0)))])
	if skill.has("dot"):
		lines.append("Dano contínuo %.0f/s por %s s" % [float(skill["dot"]), _fmt_secs(float(skill.get("dot_time", 0.0)))])
	if skill.has("polymorph"):
		lines.append("Transforma por %s s" % _fmt_secs(float(skill["polymorph"])))
	if skill.has("blast_radius"):
		lines.append("Explode em %.0f m após %s s" % [float(skill["blast_radius"]), _fmt_secs(float(skill.get("blast_delay", 0.0)))])
	if skill.has("dispel"):
		lines.append("Remove um benefício do alvo")
	if skill.has("teleport_behind"):
		lines.append("Aparece atrás do alvo")
	if skill.has("dash_stop"):
		lines.append("Avança até o alvo")
	if skill.has("absorb"):
		lines.append("Escudo de %.0f por %s s" % [float(skill["absorb"]), _fmt_secs(float(skill.get("absorb_time", 0.0)))])
	if skill.has("bless"):
		lines.append("Bênção por %s s" % _fmt_secs(float(skill["bless"])))
	if skill.has("guardian"):
		lines.append("Dano recebido −30%% por %s s" % _fmt_secs(float(skill["guardian"])))
	if skill.has("haste"):
		if skill.has("evasion"):
			lines.append("+%d%% velocidade e evasão por %s s" % [
				int(round(float(skill["haste"]) * 100.0)), _fmt_secs(float(skill.get("buff_time", 0.0)))])
		else:
			lines.append("+%d%% velocidade por %s s" % [
				int(round(float(skill["haste"]) * 100.0)), _fmt_secs(float(skill.get("buff_time", 0.0)))])
	if skill.has("damage_bonus"):
		lines.append("+%d%% de dano por %s s" % [
			int(round(float(skill["damage_bonus"]) * 100.0)), _fmt_secs(float(skill.get("buff_time", 0.0)))])
	if skill.has("crit_chance") and not skill.has("damage"):
		lines.append("+%d%% de crítico, crítico ×%.1f, por %s s" % [
			int(round(float(skill["crit_chance"]) * 100.0)), float(skill.get("crit_mult", 1.5)),
			_fmt_secs(float(skill.get("buff_time", 0.0)))])
	if skill.has("stealth"):
		lines.append("Furtivo por %s s" % _fmt_secs(float(skill["stealth"])))
	if skill.has("mana_shield"):
		lines.append("%d%% do dano vira perda de MP por %s s" % [
			int(round(float(skill["mana_shield"]) * 100.0)), _fmt_secs(float(skill.get("mana_shield_time", 0.0)))])
	if skill.has("blind"):
		lines.append("Cega por %s s" % _fmt_secs(float(skill["blind"])))
	if skill.has("sleep"):
		lines.append("Sono por %s s" % _fmt_secs(float(skill["sleep"])))
	if skill.has("shrink"):
		lines.append("Encolhe por %s s" % _fmt_secs(float(skill["shrink"])))
	if skill.has("backstep"):
		lines.append("Recua %.0f m" % float(skill["backstep"]))
	if skill.has("clones"):
		lines.append("%d ecos por %s s, cada um soma %d%%" % [
			int(skill["clones"]), _fmt_secs(float(skill.get("clone_time", 0.0))),
			int(round(float(skill.get("clone_ratio", 0.0)) * 100.0))])
	if skill.has("trap_time"):
		lines.append("Armadilha de %d por %s s" % [int(skill.get("trap_damage", 0)), _fmt_secs(float(skill["trap_time"]))])
	if bool(skill.get("cast_under_cc", false)):
		lines.append("Pode usar mesmo sob controle ou silêncio")
	if skill.has("cleanse"):
		lines.append("Remove debuffs")
	if skill.has("immune_time"):
		lines.append("Imune a efeitos (indispelável, ainda sofre dano) por %s s" % _fmt_secs(float(skill["immune_time"])))
	if skill.has("sanctuary_hp"):
		lines.append("Aliados ganham %d de HP e %d de MP por segundo" % [int(skill["sanctuary_hp"]), int(skill["sanctuary_mp"])])
	if bool(skill.get("ground", false)):
		lines.append("Fica no chão")
	if bool(skill.get("stealth_persist", false)):
		lines.append("Atacar não quebra a furtividade")
	if skill.has("regen"):
		lines.append("Regenera %d%% do HP/s por %s s" % [
			int(round(float(skill["regen"]) * 100.0)), _fmt_secs(float(skill["regen_time"]))])
	if skill.has("hot"):
		lines.append("Cura %.0f a cada %s s" % [float(skill["hot"]), _fmt_secs(float(skill.get("hot_interval", 0.0)))])
	if skill.has("silence"):
		lines.append("Silêncio por %s s" % _fmt_secs(float(skill["silence"])))
	if skill.has("pull"):
		lines.append("Puxa para %s m à frente" % _fmt_secs(float(skill["pull"])))
	if skill.has("leech"):
		lines.append("%d%% do dano volta como vida por %s s" % [
			int(round(float(skill["leech"]) * 100.0)), _fmt_secs(float(skill.get("leech_time", 0.0)))])
	if skill.has("aegis"):
		lines.append("Próximos %d acertos −%d%% por %s s" % [
			int(skill["aegis_charges"]), int(round(float(skill["aegis"]) * 100.0)), _fmt_secs(float(skill.get("aegis_time", 0.0)))])
	if float(skill.get("aegis_reflect", 0.0)) > 0.0:
		lines.append("O primeiro acerto reflete %d%%" % int(round(float(skill["aegis_reflect"]) * 100.0)))
	if skill.has("skill_ward"):
		lines.append("Anula %d habilidades por %s s" % [
			int(skill["skill_ward"]), _fmt_secs(float(skill.get("skill_ward_time", 0.0)))])
	if skill.has("pulse"):
		lines.append("%.0f a cada %.0f s por %s s" % [
			float(skill["pulse"]), float(skill.get("pulse_interval", 1.0)), _fmt_secs(float(skill.get("pulse_time", 0.0)))])
	var branch := str(skill.get("evolution", ""))
	if not branch.is_empty():
		var evos: Variant = skill.get("evolutions", {})
		if evos is Dictionary and (evos as Dictionary).has(branch):
			lines.append("Evolução: %s" % str((evos as Dictionary)[branch].get("label", branch)))
	return lines


func _fmt_secs(seconds: float) -> String:
	if is_zero_approx(seconds) or absf(seconds) >= 100.0:
		return "%.0f" % seconds
	return "%.1f" % seconds


## Left click and right click both cast the slot. Holding right and sliding
## across the bar casts each slot once as the cursor enters it.
func _on_slot_input(event: InputEvent, slot_index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if slot_index == 0 and auto_button != null and auto_button.get_rect().has_point(button.position):
		return
	if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		_cast_from_bar(slot_index)
		get_viewport().set_input_as_handled()
	elif button.button_index == MOUSE_BUTTON_RIGHT:
		if button.pressed:
			_slide_slot = slot_index
			_cast_from_bar(slot_index)
		else:
			_slide_slot = -1
		get_viewport().set_input_as_handled()


func _on_slot_slide(index: int) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or index == _slide_slot:
		return
	_slide_slot = index
	_cast_from_bar(index)


func _cast_from_bar(slot_index: int) -> void:
	var shortcut := _shortcut_for_slot(slot_index)
	if shortcut >= 0 and not _potion_on_slot(slot_index).is_empty():
		if local_pawn != null and is_instance_valid(local_pawn):
			local_pawn.request_potion(shortcut)
		return
	if local_pawn != null and is_instance_valid(local_pawn):
		local_pawn.cast_slot(slot_index)


func _on_auto_toggled(on: bool) -> void:
	if local_pawn != null and is_instance_valid(local_pawn):
		local_pawn.auto_attack = on


## A dim advisory line in the chat log (e.g. the no-target hint).
func hint(text: String) -> void:
	_chat_add("[color=#9aa3b2]%s[/color]\n" % text.xml_escape())


func _refresh_skill_bar() -> void:
	var now := Game.clock()
	var my_mp := 0.0
	var held := 0
	if local_pawn != null and is_instance_valid(local_pawn):
		my_mp = float(local_pawn.state.get("mp", 0.0))
		held = int(local_pawn.held_slot)
	for i in slot_overlays.size():
		var style: StyleBoxFlat = slot_styleboxes[i]
		var overlay: ColorRect = slot_overlays[i]
		var remain_label: Label = slot_labels[i]
		var cost_label: Label = slot_cost_labels[i]
		var skill: Dictionary = slot_skills[i]
		var active := bool(skill.get("active", false))
		style.bg_color = SLOT_TINTS[i]
		style.border_color = PANEL_LINE
		style.set_border_width_all(2 if active else 1)
		overlay.visible = false
		overlay.size = Vector2(SLOT_SIZE, 0)
		overlay.position = Vector2.ZERO
		remain_label.visible = false
		remain_label.text = ""
		cost_label.add_theme_color_override("font_color", COST_OK)
		var potion_id := _potion_on_slot(i)
		if not potion_id.is_empty():
			_paint_potion_slot(i, potion_id, style, overlay, remain_label, cost_label, now)
			continue
		_restore_skill_caption(i, skill, active)
		if not active:
			# The inactive 7-0 stay as faint outlines.
			style.border_color = SLOT_EMPTY_BORDER
			continue
		var cooldown := float(slot_cooldowns[i])
		var ready_at := 0.0
		if local_pawn != null and is_instance_valid(local_pawn):
			ready_at = float((local_pawn.state["next_cast"] as Dictionary).get(i, 0.0))
		var remaining := maxf(0.0, ready_at - now)
		if remaining > 0.0:
			# The only thing that darkens a slot is its cooldown.
			style.bg_color = SLOT_TINTS[i].darkened(0.45)
			var fraction := clampf(remaining / maxf(cooldown, 0.001), 0.0, 1.0)
			overlay.visible = true
			overlay.size = Vector2(SLOT_SIZE, SLOT_SIZE * fraction)
			overlay.position = Vector2(0, SLOT_SIZE * (1.0 - fraction))
			remain_label.visible = true
			remain_label.text = "%.0f" % ceil(remaining) if remaining >= 10.0 else "%.1f" % remaining
		else:
			style.border_color = READY_BORDER
		if my_mp < float(skill.get("mp", 0.0)) or Game.eth_shards < int(skill.get("shards", 0)):
			cost_label.add_theme_color_override("font_color", NO_MP)
		if held == i and remaining <= 0.0:
			# The key is being held for aiming: light the slot up.
			style.bg_color = SLOT_TINTS[i].lightened(0.18)
			style.border_color = HELD_BORDER
		if i == 0 and local_pawn != null and is_instance_valid(local_pawn) and local_pawn.auto_attack and remaining <= 0.0:
			style.border_color = HELD_BORDER
			style.set_border_width_all(3)
	if auto_button != null and local_pawn != null and is_instance_valid(local_pawn):
		auto_button.set_pressed_no_signal(local_pawn.auto_attack)


## Keys 8, 9 and 0 are the empty slots. Key 7 is the ultimate until a potion sits on it.
func _shortcut_for_slot(index: int) -> int:
	match index:
		7:
			return 0
		8:
			return 1
		9:
			return 2
		6:
			return 3
	return -1


func _potion_on_slot(index: int) -> String:
	var shortcut := _shortcut_for_slot(index)
	if shortcut < 0 or shortcut >= Game.potion_slots.size():
		return ""
	var id := str(Game.potion_slots[shortcut])
	return id if PotionRules.known(id) else ""


## Cost under a skill slot: "40 MP", plus "· 1 ETH" for the ultimate.
func _cost_text(skill: Dictionary) -> String:
	var text := "%d MP" % int(skill.get("mp", 0))
	if int(skill.get("shards", 0)) > 0:
		text += " · %d ETH" % int(skill["shards"])
	return text


func _restore_skill_caption(index: int, skill: Dictionary, active: bool) -> void:
	if index >= slot_name_labels.size():
		return
	var name_label: Label = slot_name_labels[index]
	name_label.text = str(skill.get("name", ""))
	name_label.offset_top = 20.0
	name_label.offset_bottom = 48.0
	name_label.visible = active
	var cost_label: Label = slot_cost_labels[index]
	cost_label.text = _cost_text(skill) if active else ""
	cost_label.visible = active
	if index < slot_potion_marks.size():
		(slot_potion_marks[index] as PotionMark).visible = false
	_set_skill_icon(index, true)


func _paint_potion_slot(index: int, potion_id: String, style: StyleBoxFlat, overlay: ColorRect, remain_label: Label, cost_label: Label, now: float) -> void:
	var row := PotionRules.sku(potion_id)
	var hp := str(row.get("kind", "hp")) == "hp"
	var tint := Color(0.55, 0.14, 0.16, 0.96) if hp else Color(0.12, 0.28, 0.62, 0.96)
	style.bg_color = tint
	style.border_color = READY_BORDER
	style.set_border_width_all(2)
	var name_label: Label = slot_name_labels[index]
	name_label.text = Locale.line(Game.lang, str(row.get("name_key", "")))
	name_label.offset_top = 36.0
	name_label.offset_bottom = 52.0
	name_label.visible = true
	var count := int(Game.potions.get(potion_id, 0))
	cost_label.text = "x%d" % count
	cost_label.visible = true
	cost_label.add_theme_color_override("font_color", GOLD if count > 0 else NO_MP)
	if index < slot_potion_marks.size():
		var mark := slot_potion_marks[index] as PotionMark
		mark.kind = str(row.get("kind", "hp"))
		mark.tier = 1 if int(row.get("pct", 5)) <= 5 else (2 if int(row.get("pct", 5)) <= 20 else 3)
		mark.visible = true
		mark.queue_redraw()
	_set_skill_icon(index, false)
	var remaining := maxf(0.0, Game.potion_ready_at - now)
	if remaining > 0.0:
		style.bg_color = tint.darkened(0.45)
		var fraction := clampf(remaining / PotionRules.COOLDOWN, 0.0, 1.0)
		overlay.visible = true
		overlay.size = Vector2(SLOT_SIZE, SLOT_SIZE * fraction)
		overlay.position = Vector2(0, SLOT_SIZE * (1.0 - fraction))
		remain_label.visible = true
		remain_label.text = "%.1f" % remaining


func _set_skill_icon(index: int, shown: bool) -> void:
	if index >= slot_panels.size():
		return
	var slot: Control = slot_panels[index]
	for child in slot.get_children():
		if child is SkillIcon:
			(child as CanvasItem).visible = shown


func _show_potion_tooltip(index: int, potion_id: String) -> void:
	for child in tooltip.get_children():
		child.queue_free()
	var row := PotionRules.sku(potion_id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(_label(Locale.line(Game.lang, str(row.get("name_key", ""))), 15, GOLD))
	var fmt := Locale.line(Game.lang, "effect_hp" if str(row.get("kind", "")) == "hp" else "effect_mp")
	box.add_child(_label(fmt % int(row.get("pct", 0)), 11, Color(0.88, 0.9, 0.96)))
	box.add_child(_label("%s  %d" % [Locale.line(Game.lang, "shop_owned"), int(Game.potions.get(potion_id, 0))], 11, GOLD))
	box.add_child(_label("recarga %.0f s" % PotionRules.COOLDOWN, 11, Color(0.88, 0.9, 0.96)))
	tooltip.add_child(box)
	tooltip.visible = true
	tooltip.reset_size()
	var height: float = tooltip.get_combined_minimum_size().y
	var rect: Rect2 = (slot_panels[index] as Control).get_global_rect()
	var local := rect.position - global_position
	tooltip.position = Vector2(clampf(local.x - 72, 8, size.x - 216), local.y - height - 10)


func _slot_active(index: int) -> bool:
	if index == 0:
		return true
	var skill := SkillData.get_class_slot(Game.my_class, index, _bar_evolutions())
	return bool(skill.get("active", false))


## ------------------------------------------------------------- menu and exp --

func _build_capture() -> void:
	_capture = Capture.new()
	_capture.name = "Capture"
	_capture.chrome = _set_capture_chrome
	_capture.notice.connect(_on_capture_notice)
	_capture.state_changed.connect(_on_capture_state_changed)
	add_child(_capture)

	capture_row = HBoxContainer.new()
	capture_row.add_theme_constant_override("separation", 6)
	capture_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_shot_btn = Button.new()
	_shot_btn.focus_mode = Control.FOCUS_NONE
	_shot_btn.custom_minimum_size = Vector2(92, 30)
	_shot_btn.add_theme_font_size_override("font_size", 12)
	_shot_btn.pressed.connect(_request_shot)
	_cam_btn = Button.new()
	_cam_btn.focus_mode = Control.FOCUS_NONE
	_cam_btn.custom_minimum_size = Vector2(88, 30)
	_cam_btn.add_theme_font_size_override("font_size", 12)
	_cam_btn.pressed.connect(_toggle_webcam)
	_record_btn = Button.new()
	_record_btn.focus_mode = Control.FOCUS_NONE
	_record_btn.custom_minimum_size = Vector2(118, 30)
	_record_btn.add_theme_font_size_override("font_size", 12)
	_record_btn.pressed.connect(_toggle_record)
	capture_row.add_child(_shot_btn)
	capture_row.add_child(_cam_btn)
	capture_row.add_child(_record_btn)
	add_child(capture_row)

	_rec_pill = PanelContainer.new()
	_rec_pill.visible = false
	_rec_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_rec_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.16, 0.04, 0.05, 0.92), Color(0.95, 0.30, 0.26, 0.95), 10, 2, 12, 5
	))
	var rec_row := HBoxContainer.new()
	rec_row.add_theme_constant_override("separation", 8)
	rec_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_rec_dot = _label("●", 13, Color(1.0, 0.28, 0.24))
	rec_row.add_child(_rec_dot)
	_rec_time_lbl = _label("REC 00:00 / 05:00", 12, Color(0.98, 0.95, 0.92))
	rec_row.add_child(_rec_time_lbl)
	_rec_stop_btn = Button.new()
	_rec_stop_btn.focus_mode = Control.FOCUS_NONE
	_rec_stop_btn.custom_minimum_size = Vector2(64, 24)
	_rec_stop_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_pill(_rec_stop_btn, true, Color(0.95, 0.30, 0.26))
	_rec_stop_btn.pressed.connect(_toggle_record)
	rec_row.add_child(_rec_stop_btn)
	_rec_pill.add_child(rec_row)
	add_child(_rec_pill)

	_webcam = WebcamOverlay.new()
	_webcam.name = "WebcamOverlay"
	_webcam.notice.connect(_on_webcam_notice)
	_webcam.close_requested.connect(func() -> void:
		Game.update_settings({"webcam_enabled": false}, true)
	)
	_webcam.mirror_requested.connect(func() -> void:
		Game.update_settings({"webcam_mirror": not bool(Game.settings.get("webcam_mirror", true))}, true)
	)
	add_child(_webcam)

	_cap_toast_pill = PanelContainer.new()
	_cap_toast_pill.visible = false
	_cap_toast_pill.z_index = 20
	_cap_toast_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_cap_toast_pill.gui_input.connect(_on_cap_toast_input)
	_cap_toast_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.14, 0.10, 0.04, 0.94), MenuTheme.GOLD, 12, 2, 16, 8
	))
	_cap_toast_label = _label("", 15, MenuTheme.GOLD_BRIGHT)
	_cap_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap_toast_pill.add_child(_cap_toast_label)
	add_child(_cap_toast_pill)
	_webcam.apply_settings(Game.settings)
	_refresh_capture_buttons()


func _set_capture_chrome(hidden: bool) -> void:
	_chrome_hidden = hidden
	if hidden:
		if capture_row != null:
			capture_row.visible = false
		if _cap_toast_pill != null:
			_cap_toast_pill.visible = false
		if bool(Game.settings.get("hide_hud_in_captures", false)) and not _hud_hidden_for_capture:
			_hud_hidden_for_capture = true
			_hidden_children.clear()
			for child in get_children():
				if not (child is CanvasItem):
					continue
				if child == _webcam or child == _rec_pill or child == capture_row or child == _cap_toast_pill:
					continue
				var item := child as CanvasItem
				_hidden_children[item] = item.visible
				item.visible = false
		_refresh_rec_pill(0.0)
	else:
		if _hud_hidden_for_capture:
			for item in _hidden_children.keys():
				if is_instance_valid(item):
					(item as CanvasItem).visible = bool(_hidden_children[item])
			_hidden_children.clear()
			_hud_hidden_for_capture = false
		_refresh_capture_buttons()
		_refresh_rec_pill(0.0)
		if _cap_toast_pill != null:
			_cap_toast_pill.visible = _cap_toast_timer > 0.0


func _request_shot() -> void:
	if _capture == null:
		return
	AudioDirector.play_ui("ui_click")
	_capture.request_shot()


func _toggle_webcam() -> void:
	AudioDirector.play_ui("ui_click")
	var next_on := not bool(Game.settings.get("webcam_enabled", false))
	Game.update_settings({"webcam_enabled": next_on}, true)


func _on_webcam_notice(key: String) -> void:
	if key == "cap_no_camera" and bool(Game.settings.get("webcam_enabled", false)):
		Game.update_settings({"webcam_enabled": false}, true)
	_show_cap_toast(Locale.line(Game.lang, key))
	_refresh_capture_buttons()


func _toggle_record() -> void:
	if _capture == null:
		return
	AudioDirector.play_ui("ui_click")
	_capture.toggle_record()
	_refresh_capture_buttons()


func _on_capture_state_changed() -> void:
	if _webcam != null and _capture != null:
		_webcam.set_recording_state(_capture.is_recording())
	_refresh_capture_buttons()
	_refresh_rec_pill(0.0)


func _on_capture_notice(key: String, filename: String) -> void:
	var text := Locale.line(Game.lang, key)
	if key == "cap_saved_limit" and _capture != null and text.contains("%d") and text.contains("%s"):
		var mins := maxi(1, int(round(_capture.get_max_sec() / 60.0)))
		text = text % [mins, filename]
	elif text.contains("%s"):
		text = text % filename
	_show_cap_toast(text)
	_refresh_capture_buttons()


func _on_cap_toast_input(event: InputEvent) -> void:
	if _capture == null or not _capture.is_recording():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_toggle_record()
			get_viewport().set_input_as_handled()


func _show_cap_toast(text: String) -> void:
	if _cap_toast_label == null:
		return
	_cap_toast_label.text = text
	_cap_toast_timer = 3.2
	_cap_toast_pill.visible = not _hud_hidden_for_capture
	_cap_toast_pill.modulate.a = 1.0


func _refresh_cap_toast(delta: float) -> void:
	if _cap_toast_pill == null or _cap_toast_timer <= 0.0:
		return
	_cap_toast_timer = maxf(0.0, _cap_toast_timer - delta)
	var tsz := _cap_toast_pill.get_combined_minimum_size()
	_cap_toast_pill.size = Vector2(maxf(280.0, tsz.x), tsz.y)
	_cap_toast_pill.position = Vector2((size.x - _cap_toast_pill.size.x) * 0.5, 214.0)
	_cap_toast_pill.modulate.a = clampf(_cap_toast_timer / 0.7, 0.0, 1.0)
	if _cap_toast_timer <= 0.0:
		_cap_toast_pill.visible = false


func _refresh_rec_pill(delta: float) -> void:
	if _rec_pill == null:
		return
	var active := _capture != null and (_capture.is_recording() or _capture.is_stopping())
	var show_pill := active and bool(Game.settings.get("show_rec_indicator", true))
	_rec_pill.visible = show_pill
	if not show_pill:
		return
	_rec_pulse += delta * 4.5
	var lang := Game.lang
	if _capture.is_stopping():
		_rec_dot.modulate.a = 0.75
		_rec_time_lbl.text = Locale.line(lang, "cap_finalizing")
		_rec_stop_btn.visible = false
	else:
		_rec_dot.modulate.a = 0.45 + 0.55 * (0.5 + 0.5 * sin(_rec_pulse))
		_rec_time_lbl.text = "%s  %s / %s" % [
			Locale.line(lang, "cap_rec_badge"),
			_fmt_mmss(_capture.get_elapsed()),
			_fmt_mmss(_capture.get_max_sec()),
		]
		_rec_stop_btn.text = Locale.line(lang, "cap_stop")
		_rec_stop_btn.visible = true
	var psz := _rec_pill.get_combined_minimum_size()
	_rec_pill.size = psz
	_rec_pill.position = Vector2(maxf(12.0, size.x - 196.0 - psz.x), 12.0)


func _fmt_mmss(sec: float) -> String:
	var total := maxi(0, int(floor(sec)))
	return "%02d:%02d" % [int(total / 60), total % 60]


func _refresh_capture_buttons() -> void:
	if capture_row == null:
		return
	var show := bool(Game.settings.get("show_capture_buttons", true))
	var recording := _capture != null and (_capture.is_recording() or _capture.is_stopping())
	capture_row.visible = show and not _chrome_hidden and not recording
	var lang := Game.lang
	var hints := bool(Game.settings.get("hud_hints", true))
	if _shot_btn != null:
		var shot := Locale.line(lang, "cap_shot")
		_shot_btn.text = "%s (F12)" % shot if hints else shot
		MenuTheme.apply_pill(_shot_btn, false, MenuTheme.GOLD)
	if _cam_btn != null:
		var cam := Locale.line(lang, "cap_cam")
		var cam_on := bool(Game.settings.get("webcam_enabled", false))
		_cam_btn.text = "%s (F8)" % cam if hints else cam
		MenuTheme.apply_pill(_cam_btn, cam_on, Color(0.36, 0.90, 0.62) if cam_on else MenuTheme.GOLD)
	if _record_btn != null:
		var rec_key := "cap_stop" if recording else "cap_record"
		var rec := Locale.line(lang, rec_key)
		_record_btn.text = "%s (F9)" % rec if hints else rec
		var accent := Color(0.95, 0.32, 0.28) if recording else MenuTheme.GOLD
		MenuTheme.apply_pill(_record_btn, recording, accent)


func _build_menu_icons() -> void:
	menu_row = HBoxContainer.new()
	menu_row.add_theme_constant_override("separation", 6)
	var specs := [
		["bag", "menu_bag", "B"],
		["hero", "menu_hero", "C"],
		["quests", "menu_quests", "L"],
		["guild", "menu_guild", "G"],
		["social", "menu_social", "F"],
		["bug", "menu_bug", ""],
		["config", "menu_config", "O"],
	]
	for spec in specs:
		var pid: String = spec[0]
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(72, 30)
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			toggle_hud_panel(pid)
		)
		if pid == "social":
			_social_badge_lbl = _menu_badge()
			button.add_child(_social_badge_lbl)
		elif pid == "hero":
			_hero_badge_lbl = _menu_badge()
			button.add_child(_hero_badge_lbl)
		menu_row.add_child(button)
		_menu_buttons[pid] = {"btn": button, "key": spec[1], "hotkey": spec[2]}
	add_child(menu_row)


## A small gold count pill on the top-right corner of a menu button.
func _menu_badge() -> Label:
	var badge := Label.new()
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", Color(0.06, 0.06, 0.09, 1.0))
	var badge_bg := StyleBoxFlat.new()
	badge_bg.bg_color = GOLD
	badge_bg.set_corner_radius_all(8)
	badge_bg.content_margin_left = 5
	badge_bg.content_margin_right = 5
	badge_bg.content_margin_top = 0
	badge_bg.content_margin_bottom = 0
	badge.add_theme_stylebox_override("normal", badge_bg)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -16
	badge.offset_top = -8
	badge.offset_right = 6
	badge.offset_bottom = 10
	return badge


## Pending skills or evolutions trainable at the player's Class Master.
func _refresh_hero_badge() -> void:
	if _hero_badge_lbl == null:
		return
	var pending := 0
	if Game.skill_progression_enforced():
		pending = SkillProgressionRules.pending_trainer_actions(Game.my_class, Game.my_learned_skills, Game.my_evolutions, Game.my_skill_level())
	_hero_badge_lbl.visible = pending > 0
	if pending > 0:
		_hero_badge_lbl.text = str(pending)
		var trainer_spec := CastleLayout.npc_by_code(SkillProgressionRules.trainer_for_class(Game.my_class))
		var trainer_name := str(trainer_spec.get("name", "Mestre de Classe"))
		_hero_badge_lbl.tooltip_text = Locale.line(Game.lang, "hero_trainer_pending") % [pending, trainer_name]


func _refresh_social_badge() -> void:
	if _social_badge_lbl == null:
		return
	var pending := Game.my_friend_incoming.size() + Game.my_party_invites.size()
	_social_badge_lbl.visible = pending > 0
	if pending > 0:
		_social_badge_lbl.text = str(pending) if pending < 10 else "9+"


func _refresh_menu_buttons() -> void:
	var lang := Game.lang
	var show_hints := bool(Game.settings.get("hud_hints", true))
	for pid in _menu_buttons.keys():
		var info: Dictionary = _menu_buttons[pid]
		var btn := info["btn"] as Button
		var lbl := Locale.line(lang, str(info["key"]))
		var hk := str(info["hotkey"])
		btn.text = "%s (%s)" % [lbl, hk] if (show_hints and not hk.is_empty()) else lbl
		btn.tooltip_text = "%s [%s]" % [lbl, hk] if not hk.is_empty() else lbl
		MenuTheme.apply_pill(btn, str(pid) == _active_panel_id, MenuTheme.GOLD)
	_layout_fixed()


func _build_hud_modals() -> void:
	var panels := {
		"bag": BagUI.new(),
		"hero": HeroUI.new(),
		"quests": QuestUI.new(),
		"guild": GuildUI.new(),
		"social": SocialUI.new(),
		"bug": BugReportUI.new(),
		"config": ConfigUI.new(),
		"esc": EscMenuUI.new(),
	}
	for pid in panels.keys():
		var p: Control = panels[pid]
		p.name = "HudPanel_" + str(pid)
		p.closed.connect(_on_hud_panel_closed.bind(str(pid)))
		add_child(p)
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hud_panels[str(pid)] = p
	var esc := _hud_panels["esc"] as EscMenuUI
	esc.open_config_requested.connect(func() -> void:
		open_hud_panel("config")
	)
	esc.open_bug_report_requested.connect(func() -> void:
		open_hud_panel("bug")
	)
	var cfg := _hud_panels["config"] as ConfigUI
	cfg.replay_intro_requested.connect(_open_intro_replay)
	if DisplayServer.get_name() != "headless" and not Game.autotest:
		var replay_buf := BugReplayBuffer.new()
		replay_buf.name = "BugReplayBuffer"
		add_child(replay_buf)


func _open_intro_replay() -> void:
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	var existing_layer := get_node_or_null("HudIntroLayer") as CanvasLayer
	if existing_layer != null:
		var existing := existing_layer.get_node_or_null("HudIntroOverlay") as IntroCinematicUI
		if existing != null:
			existing.play_intro(false)
			return
	var intro_layer := CanvasLayer.new()
	intro_layer.name = "HudIntroLayer"
	intro_layer.layer = 100
	add_child(intro_layer)
	var overlay := IntroCinematicUI.new()
	overlay.name = "HudIntroOverlay"
	intro_layer.add_child(overlay)
	Game.ui_modal_open = true
	overlay.finished.connect(func(_completed: bool) -> void:
		Game.ui_modal_open = not _active_panel_id.is_empty()
		intro_layer.queue_free()
	)
	overlay.play_intro(false)


func has_open_panel() -> bool:
	return not _active_panel_id.is_empty()


func is_chat_focused() -> bool:
	var owner := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return owner is LineEdit or owner is TextEdit


func blur_chat() -> void:
	var owner := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if owner is Control:
		(owner as Control).release_focus()


func open_hud_panel(panel_id: String) -> void:
	if not _hud_panels.has(panel_id):
		return
	hide_player_context_menu()
	close_floor_map()
	if _active_panel_id == panel_id:
		return
	if not _active_panel_id.is_empty() and _hud_panels.has(_active_panel_id):
		_hud_panels[_active_panel_id].close_panel()
	_active_panel_id = panel_id
	Game.ui_modal_open = true
	_hud_panels[panel_id].open_panel()
	_refresh_menu_buttons()


func close_active_panel() -> void:
	if _active_panel_id.is_empty():
		return
	var prev := _active_panel_id
	_active_panel_id = ""
	if _hud_panels.has(prev):
		_hud_panels[prev].close_panel()
	Game.ui_modal_open = false
	_refresh_menu_buttons()


func toggle_hud_panel(panel_id: String) -> void:
	if _active_panel_id == panel_id:
		close_active_panel()
	else:
		open_hud_panel(panel_id)


func _on_hud_panel_closed(panel_id: String) -> void:
	if _active_panel_id == panel_id:
		_active_panel_id = ""
		Game.ui_modal_open = false
		_refresh_menu_buttons()


func _on_settings_changed() -> void:
	_refresh_menu_buttons()
	_refresh_capture_buttons()
	if _webcam != null:
		_webcam.apply_settings(Game.settings)
	_refresh_rec_pill(0.0)
	_refresh_quest_tracker()
	call_deferred("_layout_fixed")
	if chat_tab_guild != null:
		chat_tab_guild.text = Locale.line(Game.lang, "chat_mode_guild")
	if chat_tab_party != null:
		chat_tab_party.text = Locale.line(Game.lang, "chat_mode_party")
	if chat_tab_dm != null:
		chat_tab_dm.text = Locale.line(Game.lang, "chat_mode_dm")
	for pid in _hud_panels.keys():
		if _hud_panels[pid].has_method("refresh"):
			_hud_panels[pid].refresh()


func _build_quest_tracker() -> void:
	_quest_tracker_panel = _panel()
	_quest_tracker_panel.custom_minimum_size = Vector2(224, 0)
	_quest_tracker_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_quest_tracker_panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	_quest_tracker_title = _label("Missões", 12, GOLD)
	_quest_tracker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_quest_tracker_title)

	_quest_tracker_toggle = Button.new()
	_quest_tracker_toggle.text = "−"
	_quest_tracker_toggle.custom_minimum_size = Vector2(24, 20)
	_quest_tracker_toggle.focus_mode = Control.FOCUS_NONE
	_quest_tracker_toggle.pressed.connect(func() -> void:
		_quest_tracker_collapsed = not _quest_tracker_collapsed
		_refresh_quest_tracker()
	)
	hdr.add_child(_quest_tracker_toggle)
	col.add_child(hdr)

	_quest_tracker_body = VBoxContainer.new()
	_quest_tracker_body.add_theme_constant_override("separation", 3)
	col.add_child(_quest_tracker_body)
	add_child(_quest_tracker_panel)


## The cinematic dialogue view owns the screen: the tracker and compass
## step aside for the talk and come back when it closes.
func _on_dialogue_changed(active: bool) -> void:
	if active:
		if _quest_tracker_panel != null:
			_quest_tracker_panel.visible = false
		if _compass_center != null:
			_compass_center.visible = false
		if chat_panel != null:
			chat_panel.visible = false
		if skill_block != null:
			skill_block.visible = false
	else:
		if chat_panel != null:
			chat_panel.visible = true
		_refresh_quest_tracker()
		_refresh_objective_compass()


func _refresh_quest_tracker() -> void:
	if _quest_tracker_panel == null or _quest_tracker_body == null:
		return
	if Game.uses_war_castle_at_origin():
		_quest_tracker_panel.visible = false
		return
	var lang := Game.lang
	_quest_tracker_title.text = Locale.line(lang, "quests_tracker_title")
	_quest_tracker_toggle.text = "+" if _quest_tracker_collapsed else "−"
	for c in _quest_tracker_body.get_children():
		_quest_tracker_body.remove_child(c)
		c.queue_free()
	var active_npc: Array = []
	for nqid in QuestRules.open_npc_quest_order():
		var st := QuestRules.npc_quest_status(Game.my_npc_quests, nqid, Game.my_level, Game.my_materials)
		if st == "active" or st == "ready_to_turn_in":
			active_npc.append(nqid)
	var active_pins: Array = []
	for qid in Game.my_pinned_quests:
		if QuestRules.CATALOG.has(qid) and not QuestRules.is_claimed(Game.my_quests, qid):
			active_pins.append(qid)
	var starter_hint := ""
	if active_npc.is_empty() and Game.is_mmorpg_active():
		var cmd_marker := QuestRules.npc_marker_for("comandante_guarda", Game.my_npc_quests, Game.my_level, Game.my_materials)
		if cmd_marker == "available" or cmd_marker == "repeatable":
			starter_hint = Locale.line(lang, "quest_starter_hint")
	var pending_train := 0
	if Game.skill_progression_enforced():
		pending_train = SkillProgressionRules.pending_trainer_actions(Game.my_class, Game.my_learned_skills, Game.my_evolutions, Game.my_skill_level())
	var has_content := (not active_npc.is_empty()) or (not active_pins.is_empty()) or (not starter_hint.is_empty()) or (pending_train > 0)
	_quest_tracker_panel.visible = has_content and not Game.autotest and not Game.dialogue_active
	_quest_tracker_body.visible = not _quest_tracker_collapsed
	if _quest_tracker_collapsed:
		_layout_fixed()
		return
	var focused_qid := Game.focused_npc_quest_id
	var tip_shown := false
	for nqid in active_npc:
		var q_str := str(nqid)
		var def: Dictionary = QuestRules.NPC_CATALOG[q_str]
		var st := QuestRules.npc_quest_status(Game.my_npc_quests, q_str, Game.my_level, Game.my_materials)
		var prog := QuestRules.npc_quest_progress(Game.my_npc_quests, q_str, Game.my_materials)
		var target := int(def.get("target", 1))
		var ready := st == "ready_to_turn_in"
		var is_focused := (focused_qid == q_str) or (focused_qid.is_empty() and not tip_shown)
		var prefix := "► " if focused_qid == q_str else ("? " if ready else "• ")
		var qtitle := QuestRules.quest_title(q_str, lang)
		var txt := "%s%s (%d/%d)%s" % [prefix, qtitle, prog, target, " — " + Locale.line(lang, "quest_turnin_short") if ready else ""]
		var lbl := _label(txt, 11, Color(1.0, 0.88, 0.36) if ready else (Color(0.98, 0.92, 0.68) if focused_qid == q_str else Color(0.76, 0.90, 1.0)))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		lbl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		lbl.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				AudioDirector.play_ui("ui_click")
				Game.set_focused_npc_quest("" if Game.focused_npc_quest_id == q_str else q_str)
		)
		_quest_tracker_body.add_child(lbl)
		if is_focused and not ready and not tip_shown:
			var qtip := QuestRules.quest_tip(q_str, lang)
			if not qtip.is_empty():
				var tip_lbl := _label("  ↳ " + qtip, 10, Color(0.55, 0.88, 1.0))
				tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_quest_tracker_body.add_child(tip_lbl)
				tip_shown = true
	if not starter_hint.is_empty():
		var hint_lbl := _label("! " + starter_hint, 11, Color(1.0, 0.88, 0.34))
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_quest_tracker_body.add_child(hint_lbl)
	if pending_train > 0:
		var trainer_spec := CastleLayout.npc_by_code(SkillProgressionRules.trainer_for_class(Game.my_class))
		var trainer_name := str(trainer_spec.get("name", "Mestre de Classe"))
		var train_lbl := _label("★ " + Locale.line(lang, "tracker_trainer_ready") % [pending_train, trainer_name], 11, Color(0.38, 0.94, 0.62))
		train_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_quest_tracker_body.add_child(train_lbl)
	for qid in active_pins:
		var def: Dictionary = QuestRules.CATALOG[qid]
		var prog := QuestRules.progress_of(Game.my_quests, qid)
		var target := QuestRules.target_of(qid)
		var ready := prog >= target
		var txt := "%s (%d/%d)%s" % [
			Locale.line(lang, str(def["title_key"])),
			prog,
			target,
			" ✓" if ready else "",
		]
		var lbl := _label(txt, 11, Color(0.45, 0.94, 0.60) if ready else Color(0.88, 0.90, 0.96))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_quest_tracker_body.add_child(lbl)
	_layout_fixed()


## Compact directional waypoint pill at top-center pointing to the active quest
## NPC, Class Master, or Castle Dungeon Portal.
func _build_objective_compass() -> void:
	_compass_center = CenterContainer.new()
	_compass_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_center.visible = false
	_compass_pill = PanelContainer.new()
	_compass_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.13, 0.88)
	st.border_color = Color(0.95, 0.78, 0.30, 0.72)
	st.set_border_width_all(1)
	st.set_corner_radius_all(14)
	st.content_margin_left = 12
	st.content_margin_right = 14
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	_compass_pill.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_compass_arrow = _CompassArrow.new()
	_compass_arrow.custom_minimum_size = Vector2(20, 20)
	_compass_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_compass_arrow)
	_compass_lbl = _label("", 12, Color(0.98, 0.90, 0.64))
	row.add_child(_compass_lbl)
	_compass_pill.add_child(row)
	_compass_center.add_child(_compass_pill)
	add_child(_compass_center)


func _resolve_compass_target() -> Dictionary:
	var lang := Game.lang
	var obj := QuestRules.tracked_objective(
		Game.my_npc_quests,
		Game.my_level,
		Game.my_materials,
		Game.my_class,
		Game.focused_npc_quest_id
	)
	if obj.is_empty():
		if Game.skill_progression_enforced() and SkillProgressionRules.pending_trainer_actions(Game.my_class, Game.my_learned_skills, Game.my_evolutions, Game.my_skill_level()) > 0:
			var tcode := SkillProgressionRules.trainer_for_class(Game.my_class)
			obj = {"kind": "npc", "code": tcode, "label": Locale.line(lang, "compass_train_skill"), "ready": false}
		else:
			return {}
	var zone := Game.my_zone_id
	var kind := str(obj.get("kind", ""))
	var qid := str(obj.get("qid", ""))
	var qtitle := QuestRules.quest_title(qid, lang) if not qid.is_empty() else str(obj.get("label", ""))
	var prog := int(obj.get("progress", 0))
	var target_n := int(obj.get("target", 1))
	var qkind := str(obj.get("quest_kind", ""))
	var prog_tag := (" · %d/%d" % [prog, target_n]) if target_n > 1 else ""

	if kind == "npc":
		var code := str(obj.get("code", ""))
		if zone == ZoneRules.ZONE_CASTLE:
			var spec := CastleLayout.npc_by_code(code)
			if spec.is_empty():
				spec = ZoneRules.zone_npc_by_code(code)
			if not spec.is_empty():
				var pos: Vector3 = spec.get("pos", Vector3.ZERO)
				var npc_name := str(spec.get("name", code))
				var prefix := "? " if bool(obj.get("ready", false)) else ""
				var suffix := (" · " + qtitle) if not qtitle.is_empty() and qtitle != npc_name else ""
				return {
					"pos": pos,
					"text": prefix + npc_name + suffix,
					"color": Color(1.0, 0.88, 0.34) if bool(obj.get("ready", false)) else Color(0.95, 0.88, 0.66),
				}
		elif DungeonRules.is_dungeon_zone(zone):
			var ret := DungeonRules.entrance_return_portal_pos(zone, Game.my_dungeon_pvp, Game.my_dungeon_floor)
			var ret_txt := Locale.line(lang, "compass_return_castle")
			if bool(obj.get("ready", false)) and not qtitle.is_empty():
				var rfmt := Locale.line(lang, "compass_return_npc")
				ret_txt = (rfmt % qtitle) if not rfmt.is_empty() else ("? " + ret_txt)
			return {"pos": ret, "text": ret_txt, "color": Color(1.0, 0.88, 0.34)}
	elif kind == "portal":
		var target_zone := str(obj.get("code", ""))
		if zone == ZoneRules.ZONE_CASTLE:
			for p in DungeonRules.castle_portals():
				var pd: Dictionary = p
				if str(pd.get("dungeon_id", "")) == target_zone:
					return {
						"pos": pd.get("pos", Vector3.ZERO),
						"text": Locale.line(lang, "compass_portal_prefix") + str(pd.get("name", target_zone)) + prog_tag,
						"color": Color(0.48, 0.90, 1.0),
					}
		elif DungeonRules.is_dungeon_zone(zone):
			var in_right_dungeon := (zone == target_zone) or (qkind == "reach_floor")
			if not in_right_dungeon:
				var ret2 := DungeonRules.entrance_return_portal_pos(zone, Game.my_dungeon_pvp, Game.my_dungeon_floor)
				return {"pos": ret2, "text": Locale.line(lang, "compass_return_castle"), "color": Color(1.0, 0.88, 0.34)}
			if qkind == "clear_boss" or qkind == "reach_floor":
				var want_floor := DungeonRules.FLOORS_PER_DUNGEON if qkind == "clear_boss" else clampi(target_n, 1, DungeonRules.FLOORS_PER_DUNGEON)
				var cur_fl := Game.my_dungeon_floor
				if cur_fl < want_floor:
					var st_pos := DungeonRules.stairs_portal_pos(zone, Game.my_dungeon_pvp, cur_fl)
					var portal_open := Game.my_dungeon_portal_until > Game.clock()
					var sfmt := Locale.line(lang, "compass_stairs_next" if portal_open else "compass_clear_stairs")
					var stxt := (sfmt % cur_fl) if not sfmt.is_empty() else ("Andar %d/5" % cur_fl)
					return {
						"pos": st_pos,
						"text": "%s · %s" % [qtitle, stxt],
						"color": Color(0.42, 0.96, 0.64) if portal_open else Color(0.55, 0.90, 1.0),
					}
				var bfmt := Locale.line(lang, "compass_boss_here")
				var btxt := (bfmt % cur_fl) if not bfmt.is_empty() else ("Andar %d/5 · Chefe!" % cur_fl)
				return {"no_arrow": true, "text": "%s · %s" % [qtitle, btxt], "color": Color(1.0, 0.72, 0.36)}
			return {
				"no_arrow": true,
				"text": qtitle + prog_tag,
				"color": Color(0.55, 0.94, 1.0),
			}
	return {}


func _refresh_objective_compass() -> void:
	if _compass_center == null or _compass_pill == null:
		return
	if Game.autotest or Game.uses_war_castle_at_origin() or not Game.is_mmorpg_active() or Game.dialogue_active or local_pawn == null or not is_instance_valid(local_pawn):
		_compass_center.visible = false
		return
	var target := _resolve_compass_target()
	if target.is_empty():
		_compass_center.visible = false
		return
	_compass_center.visible = true
	var compass_top := 152.0 if DungeonRules.is_dungeon_zone(Game.my_zone_id) else 52.0
	if not is_equal_approx(_compass_center.offset_top, compass_top):
		_pin(_compass_center, 0.0, 0.0, 1.0, 0.0, 0.0, compass_top, 0.0, compass_top + 34.0)
	var col: Color = target.get("color", GOLD)
	_compass_lbl.add_theme_color_override("font_color", col)
	if bool(target.get("no_arrow", false)):
		_compass_arrow.visible = false
		_compass_lbl.text = "⚔ " + str(target.get("text", ""))
		return
	_compass_arrow.visible = true
	var tpos: Vector3 = target.get("pos", Vector3.ZERO)
	var delta_xz := Vector2(tpos.x - local_pawn.global_position.x, tpos.z - local_pawn.global_position.z)
	var dist := int(round(delta_xz.length()))
	_compass_lbl.text = "%s · %dm" % [str(target.get("text", "")), dist]
	var cam := get_viewport().get_camera_3d()
	var fwd := Vector2(0.0, -1.0)
	if cam != null:
		var cf := -cam.global_transform.basis.z
		var f2 := Vector2(cf.x, cf.z)
		if f2.length_squared() > 0.0001:
			fwd = f2.normalized()
	var dir := delta_xz.normalized() if delta_xz.length_squared() > 0.0001 else fwd
	var cross_y := fwd.x * dir.y - fwd.y * dir.x
	var dot_val := clampf(fwd.dot(dir), -1.0, 1.0)
	var rel_angle := atan2(cross_y, dot_val)
	_compass_arrow.set_arrow(rel_angle, col)


## Celebratory top-center animated banner for level-ups, quests, drops, and
## newly learned skills/evolutions.
func _build_celebration_toast() -> void:
	_cel_toast_center = CenterContainer.new()
	_cel_toast_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cel_toast_center.visible = false
	_cel_toast_panel = PanelContainer.new()
	_cel_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cel_toast_panel.custom_minimum_size = Vector2(360, 0)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	_cel_toast_title = _label("", 16, GOLD)
	_cel_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_cel_toast_title)
	_cel_toast_sub = _label("", 12, Color(0.92, 0.94, 0.98))
	_cel_toast_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_cel_toast_sub)
	_cel_toast_panel.add_child(col)
	_cel_toast_center.add_child(_cel_toast_panel)
	add_child(_cel_toast_center)


func _on_celebration_toast(kind: String, title: String, subtitle: String) -> void:
	if Game.autotest or title.is_empty():
		return
	_cel_toast_queue.append({"kind": kind, "title": title, "subtitle": subtitle})
	if _cel_toast_queue.size() > 4:
		_cel_toast_queue.pop_front()
	if _cel_toast_left <= 0.0:
		_show_next_celebration_toast()


func _show_next_celebration_toast() -> void:
	if _cel_toast_queue.is_empty() or _cel_toast_center == null:
		if _cel_toast_center != null:
			_cel_toast_center.visible = false
		return
	var item: Dictionary = _cel_toast_queue.pop_front()
	var kind := str(item.get("kind", "quest_accept"))
	var accent := GOLD
	match kind:
		"level_up":
			accent = Color(1.0, 0.88, 0.30)
		"skill_learned":
			accent = Color(0.36, 0.95, 0.64)
		"quest_complete":
			accent = Color(1.0, 0.84, 0.32)
		"quest_ready":
			accent = Color(0.45, 0.94, 1.0)
		"quest_drop":
			accent = Color(1.0, 0.92, 0.42)
		_:
			accent = Color(0.94, 0.80, 0.40)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.07, 0.12, 0.94)
	st.border_color = accent
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	_cel_toast_panel.add_theme_stylebox_override("panel", st)
	_cel_toast_title.text = str(item.get("title", ""))
	_cel_toast_title.add_theme_color_override("font_color", accent)
	_cel_toast_sub.text = str(item.get("subtitle", ""))
	_cel_toast_sub.visible = not _cel_toast_sub.text.is_empty()
	_cel_toast_total = 2.6 if kind == "quest_drop" else 3.4
	_cel_toast_left = _cel_toast_total
	_cel_toast_center.visible = true
	_cel_toast_center.modulate = Color(1, 1, 1, 0)
	if kind == "quest_drop":
		AudioDirector.play_ui("ui_click")
	else:
		AudioDirector.play_ui("ui_confirm")


func _refresh_celebration_toast(delta: float) -> void:
	if _cel_toast_center == null or _cel_toast_left <= 0.0:
		return
	_cel_toast_left = maxf(0.0, _cel_toast_left - delta)
	var elapsed := _cel_toast_total - _cel_toast_left
	var alpha := 1.0
	if elapsed < 0.22:
		alpha = clampf(elapsed / 0.22, 0.0, 1.0)
	elif _cel_toast_left < 0.45:
		alpha = clampf(_cel_toast_left / 0.45, 0.0, 1.0)
	_cel_toast_center.modulate = Color(1.0, 1.0, 1.0, alpha)
	if _cel_toast_left <= 0.0:
		_show_next_celebration_toast()


class _CompassArrow extends Control:
	var _angle := 0.0
	var _col := Color(1.0, 0.88, 0.34)

	func set_arrow(angle: float, col: Color) -> void:
		if absf(_angle - angle) > 0.02 or _col != col:
			_angle = angle
			_col = col
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var pts := PackedVector2Array([
			Vector2(0.0, -r),
			Vector2(r * 0.72, r * 0.72),
			Vector2(0.0, r * 0.28),
			Vector2(-r * 0.72, r * 0.72),
		])
		var rot := PackedVector2Array()
		for p in pts:
			rot.append(c + p.rotated(_angle))
		draw_colored_polygon(rot, _col)
		var outline := PackedVector2Array(rot)
		outline.append(rot[0])
		draw_polyline(outline, Color(0.08, 0.09, 0.14, 0.9), 1.4, true)


func _build_exp_bar() -> void:
	exp_bar = _bar(Color(0.3, 0.6, 1.0), 0)
	exp_bar.value = 0.0
	add_child(exp_bar)
	exp_caption = _label("EXP 0%", 11, Color(0.75, 0.85, 1.0))
	add_child(exp_caption)


func _refresh_tower_exp() -> void:
	if exp_bar == null or exp_caption == null:
		return
	if Game.is_mmorpg_active():
		var need := LevelRules.xp_to_next(Game.my_level)
		exp_bar.max_value = float(need)
		exp_bar.value = float(Game.my_exp)
		var pct := int(floor(float(Game.my_exp) / float(maxi(1, need)) * 100.0))
		if Game.is_in_dungeon_zone():
			exp_caption.text = "%s %d   ·   EXP %d / %d (%d%%)" % [
				Locale.line(Game.lang, "level"), Game.my_level, Game.my_exp, need, pct]
		else:
			var zname := ZoneRules.zone_name(Game.my_zone_id)
			exp_caption.text = "%s   ·   %s %d   ·   EXP %d / %d (%d%%)" % [
				zname, Locale.line(Game.lang, "level"), Game.my_level, Game.my_exp, need, pct]
		return
	if not Game.tower:
		return
	var need := TowerData.xp_to_next(Game.tower_level)
	exp_bar.max_value = float(need)
	exp_bar.value = float(Game.tower_exp)
	exp_caption.text = "%s %d    %s %d    EXP %d/%d" % [
		Locale.line(Game.lang, "floor"), Game.tower_floor,
		Locale.line(Game.lang, "level"), Game.tower_level,
		Game.tower_exp, need]


## ------------------------------------------------------------------- banner --

func _build_banner() -> void:
	banner_panel = _panel()
	banner_panel.custom_minimum_size = Vector2(520, 160)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	banner_title = _label("", 26, GOLD)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_title)
	banner_reason = _label("", 14, Color(0.85, 0.85, 0.9))
	banner_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_reason)
	banner_score = _label("", 18, Color(1.0, 1.0, 1.0))
	banner_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_score)
	banner_countdown = _label("", 13, Color(0.7, 0.75, 0.85))
	banner_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(banner_countdown)
	banner_panel.add_child(box)
	banner_panel.visible = false
	add_child(banner_panel)


func _refresh_banner() -> void:
	if Game.c_phase != "encerrada":
		banner_panel.visible = false
		banner_title_text = ""
		return
	banner_panel.visible = true
	var winner := Game.c_end_winner
	var reason := Game.c_end_reason
	if winner == "draw" or reason == "draw":
		banner_title.text = "Empate"
		banner_title_text = "Empate"
		banner_reason.text = "placar igual, relíquia neutra"
	elif reason == "points":
		banner_title.text = "Vitória — %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "limite de pontos"
	elif reason == "relic":
		banner_title.text = "Vitória — Reino de %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "relíquia na mão"
	else:
		banner_title.text = "Vitória — Reino de %s" % Game.nation_name(winner)
		banner_title_text = banner_title.text
		banner_reason.text = "tempo esgotado"
	banner_score.text = "Arbone %d × %d Rocket" % [Game.c_score["aethor"], Game.c_score["drakhar"]]
	banner_countdown.text = "Nova rodada em %d s" % int(ceil(Game.c_banner_left))


## ------------------------------------------------------------- window edges --

func _strip_width() -> float:
	return 10.0 * SLOT_SIZE + 9.0 * 8.0


func _pin(node: Control, a_left: float, a_top: float, a_right: float, a_bottom: float, o_left: float, o_top: float, o_right: float, o_bottom: float) -> void:
	node.anchor_left = a_left
	node.anchor_top = a_top
	node.anchor_right = a_right
	node.anchor_bottom = a_bottom
	node.offset_left = o_left
	node.offset_top = o_top
	node.offset_right = o_right
	node.offset_bottom = o_bottom


func _layout_all() -> void:
	if size.x < 64.0 or size.y < 64.0:
		return
	_layout_fixed()
	for rec in _blocks:
		if bool(rec["custom"]):
			_clamp_inside(rec["root"])
		else:
			(rec["place"] as Callable).call()


func _layout_fixed() -> void:
	var content_h := score_root.get_combined_minimum_size().y
	_pin(score_center, 0.0, 0.0, 1.0, 0.0, 0.0, 8.0, 0.0, 8.0 + content_h)
	if peacetime_war_center != null and peacetime_war_pill != null:
		var pill_h := maxf(32.0, peacetime_war_pill.get_combined_minimum_size().y)
		_pin(peacetime_war_center, 0.0, 0.0, 1.0, 0.0, 0.0, 10.0, 0.0, 10.0 + pill_h)
	if _compass_center != null:
		_pin(_compass_center, 0.0, 0.0, 1.0, 0.0, 0.0, 52.0, 0.0, 86.0)
	if _cel_toast_center != null:
		_pin(_cel_toast_center, 0.0, 0.0, 1.0, 0.0, 0.0, 94.0, 0.0, 158.0)
	if tower_banner_center != null and tower_banner_root != null:
		var tower_h := maxf(130.0, tower_banner_root.get_combined_minimum_size().y)
		_pin(tower_banner_center, 0.0, 0.0, 1.0, 0.0, 0.0, 8.0, 0.0, 8.0 + tower_h)
	_pin(minimap, 1.0, 0.0, 1.0, 0.0, -180.0, 8.0, -16.0, 172.0)
	_pin(coords_label, 1.0, 0.0, 1.0, 0.0, -196.0, 175.0, -8.0, 195.0)
	if _map_hint_btn != null:
		_pin(_map_hint_btn, 1.0, 0.0, 1.0, 0.0, -138.0, 196.0, -58.0, 218.0)
	if ping_label != null:
		_pin(ping_label, 1.0, 0.0, 1.0, 0.0, -180.0, 219.0, -16.0, 236.0)
	if _quest_tracker_panel != null:
		var qt_h := maxf(32.0, _quest_tracker_panel.get_combined_minimum_size().y)
		_pin(_quest_tracker_panel, 1.0, 0.0, 1.0, 0.0, -240.0, 242.0, -16.0, 242.0 + qt_h)
	if _champion_buff_pill != null:
		var cb_sz := _champion_buff_pill.get_combined_minimum_size()
		_pin(_champion_buff_pill, 0.0, 0.0, 0.0, 0.0, EDGE, 108.0, EDGE + maxf(240.0, cb_sz.x), 108.0 + maxf(26.0, cb_sz.y))
	if _war_kd_center != null:
		_pin(_war_kd_center, 0.0, 0.0, 1.0, 0.0, 0.0, 8.0 + content_h + 4.0, 0.0, 8.0 + content_h + 32.0)
	if _war_party_panel != null:
		_pin(_war_party_panel, 1.0, 0.0, 1.0, 0.0, -284.0, 222.0, -16.0, 488.0)
	if _superchat_center != null:
		_pin(_superchat_center, 0.0, 0.0, 1.0, 0.0, 0.0, 8.0 + content_h + 38.0, 0.0, 8.0 + content_h + 116.0)
	if _demo_lobby_panel != null:
		var dl_sz := _demo_lobby_panel.get_combined_minimum_size()
		var dl_w := maxf(330.0, dl_sz.x)
		var dl_h := maxf(180.0, dl_sz.y)
		_pin(_demo_lobby_panel, 0.0, 0.0, 0.0, 0.0, EDGE, 114.0, EDGE + dl_w, 114.0 + dl_h)
	if _war_recap_overlay != null:
		_pin(_war_recap_overlay, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0)
	if _solo_war_pill != null:
		var sw_sz := _solo_war_pill.get_combined_minimum_size()
		var sw_w := maxf(212.0, sw_sz.x)
		var sw_h := maxf(36.0, sw_sz.y)
		_pin(_solo_war_pill, 1.0, 0.0, 1.0, 0.0, -16.0 - sw_w, 218.0, -16.0, 218.0 + sw_h)
	var menu_sz := menu_row.get_combined_minimum_size()
	_pin(menu_row, 1.0, 1.0, 1.0, 1.0, -EDGE - menu_sz.x, -28.0 - menu_sz.y, -EDGE, -28.0)
	if capture_row != null:
		var cap_sz := capture_row.get_combined_minimum_size()
		_pin(capture_row, 1.0, 1.0, 1.0, 1.0, -EDGE - cap_sz.x, -34.0 - menu_sz.y - cap_sz.y, -EDGE, -34.0 - menu_sz.y)
		if _webcam != null:
			_webcam.place_default(size, 42.0 + menu_sz.y + cap_sz.y)
	exp_bar.custom_minimum_size = Vector2(0, 10)
	_pin(exp_bar, 0.0, 1.0, 1.0, 1.0, EDGE, -20.0, -EDGE, -10.0)
	if Game.tower or Game.is_mmorpg_active():
		_pin(exp_caption, 0.0, 1.0, 1.0, 1.0, EDGE, -36.0, -EDGE, -20.0)
	else:
		_pin(exp_caption, 0.0, 1.0, 0.0, 1.0, EDGE, -34.0, EDGE + 108.0, -20.0)
	_pin(banner_panel, 0.5, 0.5, 0.5, 0.5, -260.0, -80.0, 260.0, 80.0)


func _place_self() -> void:
	var panel_sz := portrait_panel.get_combined_minimum_size()
	if panel_sz.x < 8.0:
		panel_sz = Vector2(256, 78)
	portrait_panel.position = Vector2.ZERO
	portrait_panel.size = panel_sz
	status_row.position = Vector2(panel_sz.x + 8.0, 0.0)
	status_row.size = Vector2(156, maxf(panel_sz.y, 48))
	var sz := Vector2(panel_sz.x + 8.0 + 156.0, maxf(panel_sz.y, 48.0))
	self_block.size = sz
	_pin(self_block, 0.0, 0.0, 0.0, 0.0, EDGE, EDGE, EDGE + sz.x, EDGE + sz.y)
	var grip := self_block.get_node_or_null("Grip") as Control
	if grip != null:
		grip.position = Vector2(maxf(0.0, panel_sz.x - GRIP_SIZE - 4.0), 4.0)


func _build_party_panel() -> void:
	party_block = Control.new()
	party_block.name = "TowerParty"
	party_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	party_panel = _panel()
	party_panel.custom_minimum_size = Vector2(246, 0)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	party_header = _label("", 12, GOLD)
	box.add_child(party_header)
	party_buff_label = _label("", 11, GOLD)
	party_buff_label.visible = false
	box.add_child(party_buff_label)
	party_rows = VBoxContainer.new()
	party_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	party_rows.add_theme_constant_override("separation", 4)
	box.add_child(party_rows)
	party_panel.add_child(box)
	party_block.add_child(party_panel)
	add_child(party_block)
	_bind_block(party_block, _place_party, Vector2(2, 2))


func _place_party() -> void:
	if party_block == null or party_panel == null:
		return
	var sz := party_panel.get_combined_minimum_size()
	if sz.x < 200.0:
		sz.x = 246.0
	if sz.y < 36.0:
		sz.y = 48.0
	party_panel.position = Vector2.ZERO
	party_panel.size = sz
	party_block.size = sz
	_pin(party_block, 0.0, 0.0, 0.0, 0.0, EDGE, 236.0, EDGE + sz.x, 236.0 + sz.y)
	var grip := party_block.get_node_or_null("Grip") as Control
	if grip != null:
		grip.position = Vector2(maxf(0.0, sz.x - GRIP_SIZE - 4.0), 4.0)


func _zone_pill_text(zone: String, room: int) -> String:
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


func _refresh_party_panel() -> void:
	if party_rows == null or party_header == null or party_block == null:
		return
	var in_party := not Game.my_party.is_empty()
	var show := false
	if in_party:
		show = PartyRules.frames_visible(Game.tower, Game.match_phase)
	elif Game.tower:
		show = true
	party_block.visible = show
	if not show:
		_party_sig = ""
		return

	# Index live in-world pawns by social_key (primary) and lowercase name (fallback)
	var pawns_by_key := {}
	var pawns_by_name := {}
	var all_pawns: Array = []
	for node in get_tree().get_nodes_in_group("players"):
		var pawn := node as CharacterBody3D
		if pawn == null or pawn.is_mob:
			continue
		if pawn.has_method("_is_bystander") and pawn._is_bystander():
			continue
		all_pawns.append(pawn)
		var pinfo: Dictionary = Game.players.get(pawn.owner_id, {})
		var sk := str(pinfo.get("social_key", ""))
		if not sk.is_empty():
			pawns_by_key[sk] = pawn
		pawns_by_name[str(pawn.info.get("name", "")).to_lower()] = pawn

	var leader_key := str(Game.my_party.get("leader_key", "")) if in_party else ""
	var rows_data: Array = []
	if in_party:
		var listed: Array = Game.my_party.get("members", []) if typeof(Game.my_party.get("members", [])) == TYPE_ARRAY else []
		for entry in listed:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = entry
			var mkey := str(d.get("key", ""))
			var mname := str(d.get("name", "?"))
			var pawn: CharacterBody3D = pawns_by_key.get(mkey, pawns_by_name.get(mname.to_lower(), null))
			rows_data.append({
				"social_key": mkey,
				"name": mname,
				"nation": str(d.get("nation", "aethor")),
				"class": str(d.get("class", "paladin")),
				"online": bool(d.get("online", pawn != null)),
				"zone": str(d.get("zone", "")),
				"room": int(d.get("room", 0)),
				"is_leader": mkey == leader_key,
				"pawn": pawn,
			})
	else:
		all_pawns.sort_custom(func(a, b): return int(a.owner_id) < int(b.owner_id))
		for pawn in all_pawns:
			var pinfo: Dictionary = Game.players.get(pawn.owner_id, {})
			rows_data.append({
				"social_key": str(pinfo.get("social_key", "")),
				"name": str(pawn.info.get("name", "?")),
				"nation": str(pawn.info.get("faction", "aethor")),
				"class": str(pawn.info.get("class", "paladin")),
				"online": true,
				"zone": "tower",
				"room": PartyRules.room_number(Game.server_port),
				"is_leader": false,
				"pawn": pawn,
			})

	var sig_parts: PackedStringArray = [Game.lang, str(Game.tower_perfect_party), str(rows_data.size()), leader_key]
	for item in rows_data:
		var d: Dictionary = item
		var pawn: CharacterBody3D = d.get("pawn", null)
		var hp_s := "%d/%d:%d/%d:%s" % [
			int(pawn.state.get("hp", 0)),
			int(pawn.state.get("max_hp", 100)),
			int(pawn.state.get("mp", 0)),
			int(pawn.state.get("max_mp", 100)),
			str(pawn.alive),
		] if pawn != null else "away"
		sig_parts.append("%s:%s:%s:%s:%s:%d:%s" % [
			str(d.get("social_key", "")),
			str(d.get("name", "?")),
			str(d.get("class", "paladin")),
			str(d.get("online", false)),
			str(d.get("zone", "")),
			int(d.get("room", 0)),
			hp_s,
		])
	var sig := "|".join(sig_parts)
	if sig == _party_sig:
		return
	_party_sig = sig

	party_header.text = "%s  %d/%d" % [Locale.line(Game.lang, "party_title"), rows_data.size(), PartyRules.MAX_MEMBERS]
	if party_buff_label != null:
		party_buff_label.visible = Game.tower_perfect_party
		party_buff_label.text = "★ " + Locale.line(Game.lang, "perfect_party_bonus")

	for child in party_rows.get_children():
		party_rows.remove_child(child)
		child.free()

	for item in rows_data:
		var d: Dictionary = item
		var pawn: CharacterBody3D = d.get("pawn", null)
		var peer_id := int(pawn.owner_id) if pawn != null else 0
		var online := bool(d.get("online", false))
		var is_leader := bool(d.get("is_leader", false))
		var nation := str(d.get("nation", "aethor"))
		var pname := str(d.get("name", "?"))
		var cname := SkillData.display_name(str(d.get("class", "paladin")))

		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.08, 0.095, 0.145, 0.85),
			Color(1.0, 0.88, 0.45, 0.25) if is_leader else Color(1.0, 1.0, 1.0, 0.08),
			6, 1, 6, 4
		))
		var menu_info := {
			"peer_id": peer_id,
			"social_key": str(d.get("social_key", "")),
			"name": pname,
			"nation": nation,
			"class": str(d.get("class", "paladin")),
			"online": online,
			"in_world": pawn != null,
			"zone": str(d.get("zone", "")),
			"room": int(d.get("room", 0)),
		}
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if not (ev is InputEventMouseButton):
				return
			var mb := ev as InputEventMouseButton
			if not mb.pressed:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT and peer_id > 0:
				if local_pawn != null and is_instance_valid(local_pawn) and local_pawn.has_method("lock_target_by_id"):
					local_pawn.lock_target_by_id(peer_id)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				show_player_context_menu(menu_info, get_viewport().get_mouse_position())
				get_viewport().set_input_as_handled()
		)

		var row := VBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 2)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_theme_constant_override("separation", 5)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(5, 14)
		dot.color = Game.nation_color(nation)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(dot)

		var crown := "★ " if is_leader else ""
		var label_col := Color(0.92, 0.94, 0.98)
		if pawn != null and not pawn.alive:
			label_col = Color(0.70, 0.55, 0.55)
		elif not online:
			label_col = Color(0.55, 0.58, 0.65)
		var line := _label("%s%s · %s" % [crown, pname, cname], 11, label_col)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(line)

		if pawn != null:
			if not pawn.alive:
				top.add_child(_label(Locale.line(Game.lang, "downed"), 10, Color(0.95, 0.45, 0.45)))
			else:
				var max_hp := maxf(1.0, float(pawn.state.get("max_hp", 100)))
				var cur_hp := maxf(0.0, float(pawn.state.get("hp", 0.0)))
				top.add_child(_label("%d/%d" % [int(cur_hp), int(max_hp)], 10, Color(0.88, 0.68, 0.68)))
		elif online:
			top.add_child(_label(_zone_pill_text(str(d.get("zone", "")), int(d.get("room", 0))), 10, Color(0.45, 0.90, 0.60)))
		else:
			top.add_child(_label(Locale.line(Game.lang, "social_offline"), 10, Color(0.55, 0.58, 0.65)))
		row.add_child(top)

		if pawn != null:
			var max_hp := maxf(1.0, float(pawn.state.get("max_hp", 100)))
			var cur_hp := maxf(0.0, float(pawn.state.get("hp", 0.0)))
			var hp_b := _bar(Color(0.85, 0.25, 0.25) if pawn.alive else Color(0.35, 0.35, 0.38), 220)
			hp_b.custom_minimum_size = Vector2(220, 5)
			hp_b.max_value = max_hp
			hp_b.value = cur_hp
			row.add_child(hp_b)
			var max_mp := maxf(1.0, float(pawn.state.get("max_mp", 100)))
			var cur_mp := maxf(0.0, float(pawn.state.get("mp", 0.0)))
			var mp_b := _bar(Color(0.30, 0.56, 0.98) if pawn.alive else Color(0.28, 0.32, 0.40), 220)
			mp_b.custom_minimum_size = Vector2(220, 3)
			mp_b.max_value = max_mp
			mp_b.value = cur_mp
			row.add_child(mp_b)

		card.add_child(row)
		party_rows.add_child(card)
	call_deferred("_sync_party_size")


func _sync_party_size() -> void:
	if party_panel == null or party_block == null:
		return
	party_panel.reset_size()
	var sz := party_panel.get_combined_minimum_size()
	party_panel.size = sz
	party_block.size = sz
	party_block.offset_right = party_block.offset_left + sz.x
	party_block.offset_bottom = party_block.offset_top + sz.y


func _place_target() -> void:
	var sz := target_panel.get_combined_minimum_size()
	if sz.y < 8.0:
		sz = Vector2(256, 96)
	target_panel.position = Vector2.ZERO
	target_panel.size = sz
	target_block.size = sz
	_pin(target_block, 0.0, 0.0, 0.0, 0.0, EDGE, 120.0, EDGE + sz.x, 120.0 + sz.y)
	var grip := target_block.get_node_or_null("Grip") as Control
	if grip != null:
		grip.position = Vector2(maxf(0.0, sz.x - GRIP_SIZE - 4.0), 4.0)


func _place_chat() -> void:
	chat_panel.position = Vector2.ZERO
	chat_panel.size = CHAT_SIZE
	chat_block.size = CHAT_SIZE
	_pin(chat_block, 0.0, 1.0, 0.0, 1.0, EDGE, -(CHAT_BOTTOM + CHAT_SIZE.y), EDGE + CHAT_SIZE.x, -CHAT_BOTTOM)


func _place_skill() -> void:
	var extra := GRIP_SIZE + 6.0
	var strip := _strip_width()
	var sz := Vector2(extra + strip, SLOT_SIZE)
	var left := (size.x - strip) * 0.5 - extra
	var top := size.y - SKILL_BOTTOM - SLOT_SIZE
	skill_block.size = sz
	_pin(skill_block, 0.0, 0.0, 0.0, 0.0, left, top, left + sz.x, top + sz.y)


func _bind_block(root: Control, place: Callable, grip_pos: Vector2) -> void:
	var grip := Panel.new()
	grip.name = "Grip"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_DRAG
	grip.custom_minimum_size = Vector2(GRIP_SIZE, GRIP_SIZE)
	grip.size = Vector2(GRIP_SIZE, GRIP_SIZE)
	grip.position = grip_pos
	grip.z_index = 20
	grip.tooltip_text = "Arrastar. Botão direito repõe."
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.14, 0.08, 0.95)
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	grip.add_theme_stylebox_override("panel", style)
	var mark := _label("⋮", 12, GOLD)
	mark.position = Vector2.ZERO
	mark.size = Vector2(GRIP_SIZE, GRIP_SIZE)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grip.add_child(mark)
	root.add_child(grip)
	var rec := {"root": root, "place": place, "custom": false}
	_blocks.append(rec)
	grip.gui_input.connect(_on_grip_input.bind(rec))


func _on_grip_input(event: InputEvent, rec: Dictionary) -> void:
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	var root: Control = rec["root"]
	if button.button_index == MOUSE_BUTTON_RIGHT:
		rec["custom"] = false
		if _drag == rec:
			_drag = {}
		(rec["place"] as Callable).call()
		accept_event()
		return
	if button.button_index != MOUSE_BUTTON_LEFT:
		return
	var origin := root.global_position
	var sz := root.size
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 0.0
	root.anchor_bottom = 0.0
	root.global_position = origin
	root.size = sz
	rec["custom"] = true
	_drag = rec
	_drag_offset = root.get_global_mouse_position() - origin
	accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if is_chat_focused():
		if k.keycode == KEY_ESCAPE:
			blur_chat()
			get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F12:
		_request_shot()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F8:
		_toggle_webcam()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F9:
		_toggle_record()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_ESCAPE and _floor_map_open:
		close_floor_map()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_M:
		AudioDirector.play_ui("ui_click")
		toggle_floor_map()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_ESCAPE and has_open_panel():
		close_active_panel()
		get_viewport().set_input_as_handled()
		return
	if Game.ui_modal_open and not has_open_panel():
		return
	if k.keycode == KEY_B:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("bag")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_C:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("hero")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_L:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("quests")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_G:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("guild")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("social")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_O:
		AudioDirector.play_ui("ui_click")
		toggle_hud_panel("config")
		get_viewport().set_input_as_handled()
	elif not Game.ui_modal_open and k.keycode == KEY_H:
		_on_helmet_button_pressed()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			if is_player_menu_open():
				hide_player_context_menu()
				get_viewport().set_input_as_handled()
				return
			if is_chat_focused():
				blur_chat()
				get_viewport().set_input_as_handled()
				return
			if _floor_map_open:
				close_floor_map()
				get_viewport().set_input_as_handled()
				return
			if has_open_panel():
				close_active_panel()
				get_viewport().set_input_as_handled()
				return
	if _drag.is_empty():
		return
	var root: Control = _drag["root"]
	if event is InputEventMouseMotion:
		root.global_position = root.get_global_mouse_position() - _drag_offset
		_clamp_inside(root)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			_clamp_inside(root)
			_drag = {}
			get_viewport().set_input_as_handled()


func _clamp_inside(node: Control) -> void:
	var sz := node.size
	if sz.x < 1.0 or sz.y < 1.0:
		sz = node.get_combined_minimum_size()
	var local := node.position
	local.x = clampf(local.x, 0.0, maxf(0.0, size.x - sz.x))
	local.y = clampf(local.y, 0.0, maxf(0.0, size.y - sz.y))
	node.position = local


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_drag = {}


func _refresh_relic_carry_scoreboard(rc: Dictionary) -> void:
	var scores: Dictionary = rc.get("scores", {})
	var win_n := RelicCarryRules.WIN_DELIVERIES
	score_red.text = "%d/%d" % [int(scores.get("drakhar", 0)), win_n]
	score_blue.text = "%d/%d" % [int(scores.get("aethor", 0)), win_n]
	score_uni.text = "%d/%d" % [int(scores.get("uni", 0)), win_n]

	var winner := str(rc.get("winner", ""))
	if Game.is_war_demo_lobby():
		timer_label.text = Locale.line(Game.lang, "demo_lobby_title")
	elif not winner.is_empty():
		timer_label.text = Locale.line(Game.lang, "demo_recap_winner") % Game.nation_name(winner).to_upper()
	else:
		timer_label.text = "PRIMEIRO A %d RELÍQUIAS" % win_n

	var st := str(rc.get("state", RelicCarryRules.STATE_CENTER))
	var ch_id := int(rc.get("channel_peer_id", 0))
	var ch_name := str(rc.get("channel_name", ""))
	var ch_nat := str(rc.get("channel_nation", ""))
	var ch_prog := float(rc.get("channel_elapsed", 0.0))
	var ch_dur := maxf(0.1, float(rc.get("channel_duration", RelicCarryRules.CENTER_CHANNEL_SEC)))
	var contested := bool(rc.get("contested", false))

	if st == RelicCarryRules.STATE_CARRIED:
		var cname := str(rc.get("carrier_name", "Herói"))
		var cnat := str(rc.get("carrier_nation", ""))
		relic_bar.value = 100.0
		relic_bar.modulate = Game.nation_color(cnat) if RelicCarryRules.valid_nation(cnat) else GOLD
		relic_label.text = "Com %s (%s) — Leve à Base ou Mate para Roubar!" % [cname, Game.nation_name(cnat)]
	elif st == RelicCarryRules.STATE_DROPPED:
		var ret_left := float(rc.get("drop_timer", 0.0))
		if contested:
			relic_bar.value = clampf(ch_prog / ch_dur * 100.0, 0.0, 100.0)
			relic_bar.modulate = Color(0.95, 0.95, 1.0)
			relic_label.text = "Relíquia Caída Contestada · volta em %ds" % int(ceil(ret_left))
		elif ch_id > 0:
			var rem := maxf(0.0, ch_dur - ch_prog)
			relic_bar.value = clampf(ch_prog / ch_dur * 100.0, 0.0, 100.0)
			relic_bar.modulate = Game.nation_color(ch_nat) if RelicCarryRules.valid_nation(ch_nat) else GOLD
			relic_label.text = "%s (%s) roubando do chão… %.1fs" % [ch_name, Game.nation_name(ch_nat), rem]
		else:
			relic_bar.value = 0.0
			relic_bar.modulate = Color(1.0, 0.72, 0.25)
			relic_label.text = "Relíquia Caída · 5s para roubar · volta em %ds" % int(ceil(ret_left))
	elif st == RelicCarryRules.STATE_RESPAWNING:
		var rleft := float(rc.get("respawn_timer", 0.0))
		relic_bar.value = clampf((1.0 - rleft / RelicCarryRules.RESPAWN_DELAY_SEC) * 100.0, 0.0, 100.0)
		relic_bar.modulate = GOLD
		relic_label.text = "Nova Relíquia no Centro em %.1fs…" % maxf(0.0, rleft)
	else:
		if contested:
			relic_bar.value = clampf(ch_prog / ch_dur * 100.0, 0.0, 100.0)
			relic_bar.modulate = Color(0.95, 0.95, 1.0)
			relic_label.text = "Relíquia Contestada no Altar Central!"
		elif ch_id > 0:
			var rem := maxf(0.0, ch_dur - ch_prog)
			relic_bar.value = clampf(ch_prog / ch_dur * 100.0, 0.0, 100.0)
			relic_bar.modulate = Game.nation_color(ch_nat) if RelicCarryRules.valid_nation(ch_nat) else GOLD
			relic_label.text = "%s (%s) capturando… %.1fs" % [ch_name, Game.nation_name(ch_nat), rem]
		else:
			relic_bar.value = 0.0
			relic_bar.modulate = GOLD
			relic_label.text = "Relíquia no Centro · fique 10s no anel para capturar"


func _build_war_demo_overlays() -> void:
	# 1. In-Castle Waiting Room overlay (non-blocking left card so players can walk in lobby)
	_demo_lobby_panel = PanelContainer.new()
	_demo_lobby_panel.name = "DemoLobbyPanel"
	_demo_lobby_panel.visible = false
	_demo_lobby_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.055, 0.068, 0.11, 0.92), Color(GOLD.r, GOLD.g, GOLD.b, 0.72), 10, 2, 14, 12
	))
	var lbox := VBoxContainer.new()
	lbox.add_theme_constant_override("separation", 8)
	_demo_lobby_panel.add_child(lbox)

	var ltitle := _label(Locale.line(Game.lang, "demo_lobby_title"), 15, MenuTheme.GOLD_BRIGHT)
	lbox.add_child(ltitle)
	_demo_lobby_status = _label(Locale.line(Game.lang, "demo_lobby_wait"), 12, Color(0.84, 0.88, 0.96))
	_demo_lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbox.add_child(_demo_lobby_status)
	_demo_lobby_roster = VBoxContainer.new()
	_demo_lobby_roster.add_theme_constant_override("separation", 4)
	lbox.add_child(_demo_lobby_roster)

	var lbtns := HBoxContainer.new()
	lbtns.add_theme_constant_override("separation", 8)
	_demo_ready_btn = Button.new()
	_demo_ready_btn.text = Locale.line(Game.lang, "demo_lobby_ready_btn")
	MenuTheme.apply_button(_demo_ready_btn, Color(0.35, 0.85, 0.62))
	_demo_ready_btn.pressed.connect(func() -> void:
		var me := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
		var room := Game.current_war_demo_room()
		var players_map: Dictionary = room.get("players", {})
		var cur_ready := bool((players_map.get(me, {}) as Dictionary).get("ready", false))
		Game.request_demo_set_ready(not cur_ready)
	)
	lbtns.add_child(_demo_ready_btn)

	_demo_start_btn = Button.new()
	_demo_start_btn.text = Locale.line(Game.lang, "demo_lobby_start_btn")
	MenuTheme.apply_cta(_demo_start_btn, GOLD)
	_demo_start_btn.pressed.connect(func() -> void:
		Game.request_demo_start_now()
	)
	lbtns.add_child(_demo_start_btn)
	lbox.add_child(lbtns)
	add_child(_demo_lobby_panel)

	# 2. Match Recap Overlay (shown when a nation hits 3/3 deliveries)
	_war_recap_overlay = CenterContainer.new()
	_war_recap_overlay.name = "WarRecapOverlay"
	_war_recap_overlay.visible = false
	_war_recap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_war_recap_overlay)

	var rcard := PanelContainer.new()
	rcard.custom_minimum_size = Vector2(460, 0)
	rcard.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.055, 0.068, 0.115, 0.96), Color(GOLD.r, GOLD.g, GOLD.b, 0.88), 14, 2, 22, 18
	))
	_war_recap_overlay.add_child(rcard)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 10)
	rcard.add_child(rbox)
	var rsub := _label(Locale.line(Game.lang, "demo_recap_title"), 12, MenuTheme.TEXT_MUTED)
	rsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rbox.add_child(rsub)
	_war_recap_winner = _label("", 24, MenuTheme.GOLD_BRIGHT)
	_war_recap_winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rbox.add_child(_war_recap_winner)
	_war_recap_scores = _label("", 15, Color(0.92, 0.94, 0.98))
	_war_recap_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rbox.add_child(_war_recap_scores)
	_war_recap_kd = VBoxContainer.new()
	_war_recap_kd.add_theme_constant_override("separation", 3)
	rbox.add_child(_war_recap_kd)
	_war_recap_btn = Button.new()
	_war_recap_btn.custom_minimum_size = Vector2(0, 42)
	MenuTheme.apply_cta(_war_recap_btn, GOLD)
	_war_recap_btn.pressed.connect(func() -> void:
		if Game.war_demo:
			Game.request_demo_return_lobby()
		else:
			var world := get_tree().current_scene
			if world != null and world.has_method("reset_solo_war_round"):
				world.call("reset_solo_war_round")
	)
	rbox.add_child(_war_recap_btn)

	# 3. Solo Helper Pill (Bots toggle + Reset)
	_solo_war_pill = PanelContainer.new()
	_solo_war_pill.name = "SoloWarPill"
	_solo_war_pill.visible = false
	_solo_war_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.055, 0.068, 0.11, 0.88), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 8, 1, 8, 6
	))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 6)
	_solo_war_pill.add_child(srow)
	_solo_bots_btn = Button.new()
	_solo_bots_btn.text = Locale.line(Game.lang, "solo_bots_off")
	MenuTheme.apply_button(_solo_bots_btn, Color(0.45, 0.85, 0.65), 6, 8, 4)
	_solo_bots_btn.pressed.connect(func() -> void:
		var world := get_tree().current_scene
		if world != null and world.has_method("toggle_solo_war_bots"):
			world.call("toggle_solo_war_bots")
			_refresh_war_demo_overlays()
	)
	srow.add_child(_solo_bots_btn)
	var sreset := Button.new()
	sreset.text = Locale.line(Game.lang, "solo_reset_btn")
	MenuTheme.apply_button(sreset, GOLD, 6, 8, 4)
	sreset.pressed.connect(func() -> void:
		var world := get_tree().current_scene
		if world != null and world.has_method("reset_solo_war_round"):
			world.call("reset_solo_war_round")
			_refresh_war_demo_overlays()
	)
	srow.add_child(sreset)
	add_child(_solo_war_pill)


func _refresh_war_demo_overlays() -> void:
	if _demo_lobby_panel == null:
		return
	var show_solo_pill := Game.preview and Game.castle_preview and not Game.is_mmorpg_active()
	_solo_war_pill.visible = show_solo_pill
	if show_solo_pill and _solo_bots_btn != null:
		var world := get_tree().current_scene
		var has_bots := world != null and world.has_method("has_solo_war_bots") and bool(world.call("has_solo_war_bots"))
		_solo_bots_btn.text = Locale.line(Game.lang, "solo_bots_on" if has_bots else "solo_bots_off")

	var show_lobby := Game.is_war_demo_lobby()
	_demo_lobby_panel.visible = show_lobby
	if show_lobby:
		var room := Game.current_war_demo_room()
		var me := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
		var leader_id := int(room.get("leader_id", 0))
		var cd := float(room.get("countdown", -1.0))
		var rc_cnt := WarDemoRoomRules.ready_count(room)
		var total := (room.get("players", {}) as Dictionary).size()
		if cd >= 0.0:
			_demo_lobby_status.text = Locale.line(Game.lang, "demo_lobby_countdown") % [int(ceil(cd)), rc_cnt, total]
		else:
			_demo_lobby_status.text = "%s (%d/%d prontos)" % [Locale.line(Game.lang, "demo_lobby_wait"), rc_cnt, total]
		var pmap: Dictionary = room.get("players", {})
		var ids: Array = pmap.keys()
		ids.sort()
		var sig_parts: Array[String] = [str(leader_id)]
		var my_ready := false
		for pid_v in ids:
			var pid := int(pid_v)
			var p: Dictionary = pmap[pid_v]
			if pid == me:
				my_ready = bool(p.get("ready", false))
			sig_parts.append("%d:%s:%s:%d" % [pid, str(p.get("name", "")), str(p.get("nation", "")), 1 if bool(p.get("ready", false)) else 0])
		var sig := "|".join(sig_parts)
		if sig != _demo_lobby_sig:
			_demo_lobby_sig = sig
			for child in _demo_lobby_roster.get_children():
				child.queue_free()
			for pid_v in ids:
				var pid := int(pid_v)
				var p: Dictionary = pmap[pid_v]
				var nat := str(p.get("nation", "drakhar"))
				var tag := "[Líder] " if pid == leader_id else ""
				var rtag := " ✓ Pronto" if bool(p.get("ready", false)) else " · Aguardando"
				var row_lbl := _label("%s%s · %s%s" % [tag, str(p.get("name", "Herói")), Game.nation_name(nat), rtag], 12, Game.nation_color(nat))
				_demo_lobby_roster.add_child(row_lbl)
		_demo_ready_btn.text = Locale.line(Game.lang, "demo_lobby_unready_btn" if my_ready else "demo_lobby_ready_btn")
		_demo_start_btn.visible = (me == leader_id)
		_demo_start_btn.disabled = total < 1

	var rc := Game.current_relic_carry_state()
	var winner := str(rc.get("winner", ""))
	var show_recap := Game.uses_war_castle_at_origin() and not winner.is_empty()
	_war_recap_overlay.visible = show_recap
	if show_recap:
		var sc: Dictionary = rc.get("scores", {})
		var kills: Dictionary = rc.get("kills", {})
		var rsig := "%s:%d:%d:%d:%d:%d:%d:%d" % [
			winner,
			int(sc.get("drakhar", 0)), int(sc.get("aethor", 0)), int(sc.get("uni", 0)),
			int(kills.get("drakhar", 0)), int(kills.get("aethor", 0)), int(kills.get("uni", 0)),
			1 if Game.war_demo else 0,
		]
		if rsig != _war_recap_sig:
			_war_recap_sig = rsig
			_war_recap_winner.text = Locale.line(Game.lang, "demo_recap_winner") % Game.nation_name(winner).to_upper()
			_war_recap_winner.add_theme_color_override("font_color", Game.nation_color(winner))
			_war_recap_scores.text = "Rocket %d/3  ·  Arbone %d/3  ·  Uni %d/3" % [
				int(sc.get("drakhar", 0)), int(sc.get("aethor", 0)), int(sc.get("uni", 0))
			]
			for child in _war_recap_kd.get_children():
				child.queue_free()
			if Game.war_demo:
				var pmap: Dictionary = Game.current_war_demo_room().get("players", {})
				var ids: Array = pmap.keys()
				ids.sort()
				for pid_v in ids:
					var p: Dictionary = pmap[pid_v]
					var nat := str(p.get("nation", "drakhar"))
					var lbl := _label("%s (%s) — %d Abates / %d Mortes" % [
						str(p.get("name", "Herói")), Game.nation_name(nat),
						int(p.get("kills", 0)), int(p.get("deaths", 0))
					], 12, Game.nation_color(nat))
					lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					_war_recap_kd.add_child(lbl)
				_war_recap_btn.text = Locale.line(Game.lang, "demo_recap_return")
			else:
				var klbl := _label("Abates: Rocket %d · Arbone %d · Uni %d" % [
					int(kills.get("drakhar", 0)), int(kills.get("aethor", 0)), int(kills.get("uni", 0))
				], 12, Color(0.82, 0.86, 0.94))
				klbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				_war_recap_kd.add_child(klbl)
				_war_recap_btn.text = Locale.line(Game.lang, "demo_recap_play_again")
	else:
		_war_recap_sig = ""


class FloorMapCanvas:
	extends Control

	func _draw() -> void:
		var box := Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0)
		if Game.tower or Game.is_in_dungeon_zone():
			Minimap.draw_dungeon_map(self, box, true)
		else:
			Minimap.draw_castle_plaza_map(self, box, true)


## Round / biome minimap: dungeon biome floor with compass, cover, icons,
## directional player chevron, Castle Plaza portals/Warstone, or War Castle.
class Minimap:
	extends Control

	func _draw() -> void:
		if Game.tower or Game.is_in_dungeon_zone():
			_draw_tower()
			return
		if Game.uses_war_castle_relic_rules():
			_draw_war_castle()
			return
		if Game.my_zone_id == ZoneRules.ZONE_CASTLE:
			Minimap.draw_castle_plaza_map(self, Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), false)
			return
		var center := size * 0.5
		var radius := minf(center.x, center.y) - 4.0
		draw_circle(center, radius, Color(0.08, 0.1, 0.14, 0.92))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.9, 0.9, 0.95, 0.4), 1.5, true)
		var relic_radius := 8.0 / 50.0 * (radius - 6.0)
		draw_arc(center, relic_radius, 0.0, TAU, 40, Color(1.0, 0.85, 0.3, 0.35), 1.0, true)
		var relic_color := Color(1.0, 0.8, 0.25)
		if Game.c_holder == "aethor":
			relic_color = Game.nation_color("aethor")
		elif Game.c_holder == "drakhar":
			relic_color = Game.nation_color("drakhar")
		draw_circle(center, 4.0, relic_color)
		var my_faction := str(Game.my_faction)
		var client_y := Game.active_client_y()
		for pawn in get_tree().get_nodes_in_group("players"):
			if not is_instance_valid(pawn):
				continue
			if pawn is Node3D and not (pawn as Node3D).visible:
				continue
			if Game.is_mmorpg_active() and absf(pawn.position.y - client_y) > 50.0:
				continue
			var rel_x := clampf(pawn.position.x / 50.0, -1.0, 1.0)
			var rel_z := clampf(pawn.position.z / 50.0, -1.0, 1.0)
			var dot := center + Vector2(rel_x, rel_z) * (radius - 6.0)
			var color: Color = Game.nation_color(str(pawn.info.get("faction", "aethor")))
			var enemy := not Game.are_allies(str(pawn.info.get("faction", "aethor")), my_faction)
			if enemy and bool(pawn._flag_mirror.get("stealth", false)):
				continue
			if not pawn.alive:
				color = Color(color, 0.4)
			draw_circle(dot, 3.5, color)

	func _draw_tower() -> void:
		Minimap.draw_dungeon_map(self, Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), false)

	static func _draw_player_chevron(canvas: Control, pt: Vector2, yaw: float, scale_k: float, fill: Color) -> void:
		# Pawn forward in Godot is -Z rotated by rotation.y around Y:
		# dir_x = -sin(yaw), dir_z = -cos(yaw)
		var fwd := Vector2(-sin(yaw), -cos(yaw)).normalized()
		if fwd.length_squared() < 0.01:
			fwd = Vector2(0.0, -1.0)
		var right := Vector2(-fwd.y, fwd.x)
		var tip := pt + fwd * (6.2 * scale_k)
		var left_w := pt - fwd * (4.2 * scale_k) - right * (4.4 * scale_k)
		var notch := pt - fwd * (2.0 * scale_k)
		var right_w := pt - fwd * (4.2 * scale_k) + right * (4.4 * scale_k)
		var poly := PackedVector2Array([tip, right_w, notch, left_w])
		canvas.draw_colored_polygon(poly, fill)
		canvas.draw_polyline(PackedVector2Array([tip, right_w, notch, left_w, tip]), Color(0.05, 0.06, 0.09, 0.95), maxf(1.2, 1.3 * scale_k), true)

	static func _draw_compass(canvas: Control, box: Rect2, font_sz: int) -> void:
		var font := ThemeDB.fallback_font
		if font == null:
			return
		var col := Color(0.95, 0.84, 0.54, 0.86)
		var cx := box.position.x + box.size.x * 0.5
		var cy := box.position.y + box.size.y * 0.5
		canvas.draw_string(font, Vector2(cx - float(font_sz) * 0.35, box.position.y + float(font_sz) + 1.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
		canvas.draw_string(font, Vector2(cx - float(font_sz) * 0.32, box.end.y - 3.0), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(col.r, col.g, col.b, 0.58))
		canvas.draw_string(font, Vector2(box.position.x + 3.0, cy + float(font_sz) * 0.35), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(col.r, col.g, col.b, 0.58))
		canvas.draw_string(font, Vector2(box.end.x - float(font_sz) - 1.0, cy + float(font_sz) * 0.35), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(col.r, col.g, col.b, 0.58))

	static func draw_dungeon_map(canvas: Control, box: Rect2, expanded: bool) -> void:
		var is_mmorpg_dung := Game.is_in_dungeon_zone()
		var did := Game.my_zone_id if is_mmorpg_dung else DungeonRules.DUNGEON_LOWER_MINES
		var profile := TowerFloors.biome_profile(did)
		var floor_col: Color = profile.get("map_floor", Color(0.11, 0.13, 0.19, 0.96))
		var wall_col: Color = profile.get("map_wall", Color(0.56, 0.62, 0.74, 0.85))
		var accent_col: Color = profile.get("map_accent", MenuTheme.GOLD)
		var is_outdoor := bool(profile.get("is_outdoor", false))
		var k := 1.55 if expanded else 1.0

		# Outer obsidian bezel + gold filigree corners
		canvas.draw_rect(box, Color(0.038, 0.046, 0.078, 0.95), true)
		var frame_col := Color(accent_col.r, accent_col.g, accent_col.b, 0.72) if is_outdoor else Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.68)
		canvas.draw_rect(box, frame_col, false, 1.8 if expanded else 1.4)

		var inset := 18.0 if expanded else 11.0
		var hall := Rect2(box.position.x + inset, box.position.y + inset, box.size.x - inset * 2.0, box.size.y - inset * 2.0)
		canvas.draw_rect(hall, floor_col, true)

		# Subtle biome tile grid inside hall
		var grid_col := Color(wall_col.r, wall_col.g, wall_col.b, 0.12)
		var divs := 8 if expanded else 4
		for g in range(1, divs):
			var t := float(g) / float(divs)
			var gx := hall.position.x + hall.size.x * t
			var gy := hall.position.y + hall.size.y * t
			canvas.draw_line(Vector2(gx, hall.position.y), Vector2(gx, hall.end.y), grid_col, 1.0)
			canvas.draw_line(Vector2(hall.position.x, gy), Vector2(hall.end.x, gy), grid_col, 1.0)

		# Biome wall bevel (solid rim for enclosed caves, corner-crested parapet rim for outdoor vistas)
		canvas.draw_rect(hall, wall_col, false, 2.2 if expanded else 1.6)
		if is_outdoor:
			canvas.draw_rect(hall.grow(2.0), Color(accent_col.r, accent_col.g, accent_col.b, 0.28), false, 1.0)

		_draw_compass(canvas, box, 12 if expanded else 9)

		var map_pos := func(wx: float, wz: float) -> Vector2:
			var nx := clampf((wx + 50.0) / 100.0, 0.0, 1.0)
			var nz := clampf((wz + 50.0) / 100.0, 0.0, 1.0)
			return Vector2(hall.position.x + nx * hall.size.x, hall.position.y + nz * hall.size.y)

		var tree := canvas.get_tree()
		if tree == null:
			return
		var world := tree.current_scene
		if world != null and world.has_method("get_tower_obstacles"):
			var obs_list: Array = world.call("get_tower_obstacles")
			var ob_fill := wall_col.darkened(0.32)
			ob_fill.a = 0.90
			var ob_rim := wall_col.lightened(0.18)
			ob_rim.a = 0.72
			for ob in obs_list:
				var d := ob as Dictionary
				var pos: Vector3 = d.get("pos", Vector3.ZERO)
				var p := map_pos.call(pos.x, pos.z) as Vector2
				if str(d.get("shape", "box")) == "cylinder":
					var r_px := maxf(2.6 * k, float(d.get("radius", 1.5)) / 100.0 * hall.size.x)
					canvas.draw_circle(p, r_px, ob_fill)
					canvas.draw_arc(p, r_px, 0.0, TAU, 16, ob_rim, 1.1, true)
				else:
					var sz: Vector3 = d.get("size", Vector3(2, 2, 2))
					var rw := maxf(3.2 * k, sz.x / 100.0 * hall.size.x)
					var rh := maxf(3.2 * k, sz.z / 100.0 * hall.size.y)
					var rr := Rect2(p.x - rw * 0.5, p.y - rh * 0.5, rw, rh)
					canvas.draw_rect(rr, ob_fill, true)
					canvas.draw_rect(rr, ob_rim, false, 1.0)

		var client_y := Game.active_client_y()
		var font := ThemeDB.fallback_font
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.008)

		# PvP Safe Zone sanctuary ring around Alquimista
		var is_pvp_hall := Game.my_dungeon_pvp if is_mmorpg_dung else Game.tower_pvp
		if is_pvp_hall:
			var safe_pt := map_pos.call(TowerFloors.ALQUIMISTA_POS.x, TowerFloors.ALQUIMISTA_POS.z) as Vector2
			var safe_px := TowerData.SAFE_ZONE_RADIUS / 100.0 * hall.size.x
			canvas.draw_circle(safe_pt, safe_px, Color(0.36, 0.96, 0.78, 0.13 + pulse * 0.06))
			canvas.draw_arc(safe_pt, safe_px, 0.0, TAU, 36, Color(0.42, 1.0, 0.82, 0.88), 1.6 if expanded else 1.3, true)

		# West Stairs Portal
		var stairs_pt := map_pos.call(TowerFloors.STAIRS_POS.x, TowerFloors.STAIRS_POS.z) as Vector2
		var stairs_open := (Game.my_dungeon_portal_until > 0.0 and Game.clock() < Game.my_dungeon_portal_until) if is_mmorpg_dung else Game.tower_stairs_open
		if stairs_open:
			canvas.draw_circle(stairs_pt, (7.0 + pulse * 2.5) * k, Color(0.35, 0.98, 0.86, 0.28))
			canvas.draw_arc(stairs_pt, (6.2 + pulse * 1.2) * k, 0.0, TAU, 22, Color(0.45, 1.0, 0.88, 0.96), 2.0, true)
			canvas.draw_circle(stairs_pt, 3.0 * k, Color(1.0, 0.94, 0.52, 1.0))
		else:
			canvas.draw_circle(stairs_pt, 4.4 * k, Color(0.22, 0.24, 0.30, 0.78))
			canvas.draw_arc(stairs_pt, 4.8 * k, 0.0, TAU, 16, Color(0.62, 0.66, 0.76, 0.72), 1.2, true)
		if expanded and font != null:
			canvas.draw_string(font, stairs_pt + Vector2(10.0, 4.0), Locale.line(Game.lang, "map_legend_stairs"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.98, 0.90) if stairs_open else Color(0.70, 0.74, 0.82))

		# Entrance Return Portal (MMORPG dungeons)
		if is_mmorpg_dung:
			var ret_pt := map_pos.call(DungeonRules.RETURN_PORTAL_LOCAL.x, DungeonRules.RETURN_PORTAL_LOCAL.z) as Vector2
			canvas.draw_circle(ret_pt, 4.6 * k, Color(0.36, 0.82, 1.0, 0.34))
			canvas.draw_arc(ret_pt, 5.2 * k, 0.0, TAU, 18, Color(0.55, 0.92, 1.0, 0.95), 1.6, true)
			if expanded and font != null:
				canvas.draw_string(font, ret_pt + Vector2(-42.0, -10.0), Locale.line(Game.lang, "map_legend_return"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.92, 1.0))

		# Alquimista NPC (on local band)
		for keeper in tree.get_nodes_in_group("shopkeeper"):
			if keeper == null or not is_instance_valid(keeper):
				continue
			if is_mmorpg_dung and absf(keeper.position.y - client_y) > 50.0:
				continue
			var kp := map_pos.call(keeper.position.x, keeper.position.z) as Vector2
			var dm := PackedVector2Array([
				kp + Vector2(0, -5.0 * k), kp + Vector2(4.4 * k, 0),
				kp + Vector2(0, 5.0 * k), kp + Vector2(-4.4 * k, 0),
			])
			canvas.draw_colored_polygon(dm, Color(1.0, 0.84, 0.30, 0.96))
			canvas.draw_arc(kp, 6.2 * k, 0.0, TAU, 18, Color(1.0, 0.96, 0.68, 0.84), 1.1, true)
			if expanded and font != null:
				canvas.draw_string(font, kp + Vector2(10.0, 4.0), Locale.line(Game.lang, "map_legend_alquimista"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.92, 0.62))
			break

		# Players, Mobs, and Floor Boss (strictly on the local player's floor/band)
		var my_id := 1 if Game.preview else (canvas.multiplayer.get_unique_id() if canvas.multiplayer != null and canvas.multiplayer.multiplayer_peer != null else 0)
		var local_pt := Vector2.ZERO
		var local_yaw := 0.0
		var has_local := false
		for pawn in tree.get_nodes_in_group("players"):
			if not is_instance_valid(pawn) or not (pawn is Node3D):
				continue
			if not (pawn as Node3D).visible:
				continue
			if is_mmorpg_dung:
				if absf((pawn as Node3D).position.y - client_y) > 50.0:
					continue
			else:
				var pinfo_v: Variant = pawn.get("info")
				if typeof(pinfo_v) == TYPE_DICTIONARY:
					var pinfo_d: Dictionary = pinfo_v
					var pfloor := int(pinfo_d.get("tower_floor", pinfo_d.get("floor", 0)))
					if pfloor <= 0:
						pfloor = TowerData.floor_from_y((pawn as Node3D).position.y)
					if pfloor != Game.tower_floor:
						continue
			var pt := map_pos.call((pawn as Node3D).position.x, (pawn as Node3D).position.z) as Vector2
			var is_mob := bool(pawn.get("is_mob"))
			var is_alive := bool(pawn.get("alive"))
			if is_mob:
				if not is_alive:
					continue
				var is_boss := bool((pawn.get("info") as Dictionary).get("boss", false))
				if is_boss:
					var bdm := PackedVector2Array([
						pt + Vector2(0, -6.2 * k), pt + Vector2(5.6 * k, 0),
						pt + Vector2(0, 6.2 * k), pt + Vector2(-5.6 * k, 0),
					])
					canvas.draw_colored_polygon(bdm, Color(0.98, 0.22, 0.26, 1.0))
					canvas.draw_arc(pt, (7.4 + pulse * 1.4) * k, 0.0, TAU, 20, Color(1.0, 0.86, 0.34, 0.96), 1.6, true)
				else:
					canvas.draw_circle(pt, 3.0 * k, Color(0.94, 0.34, 0.28, 0.96))
					canvas.draw_arc(pt, 3.2 * k, 0.0, TAU, 12, Color(0.12, 0.04, 0.04, 0.85), 0.9, true)
			else:
				var is_me := int(pawn.get("owner_id")) == my_id and not bool(pawn.get("is_clone"))
				if is_me:
					local_pt = pt
					local_yaw = (pawn as Node3D).rotation.y
					has_local = true
				else:
					var pcol: Color = Game.nation_color(str((pawn.get("info") as Dictionary).get("faction", "aethor")))
					if not is_alive:
						pcol = Color(pcol, 0.4)
					canvas.draw_circle(pt, 3.8 * k, pcol)
					canvas.draw_arc(pt, 4.8 * k, 0.0, TAU, 16, Color(1, 1, 1, 0.85), 1.1, true)
		if has_local:
			_draw_player_chevron(canvas, local_pt, local_yaw, k, Color(1.0, 0.96, 0.72, 1.0))

	static func draw_castle_plaza_map(canvas: Control, box: Rect2, expanded: bool) -> void:
		var k := 1.55 if expanded else 1.0
		canvas.draw_rect(box, Color(0.042, 0.052, 0.088, 0.95), true)
		canvas.draw_rect(box, Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.72), false, 1.8 if expanded else 1.4)
		var inset := 18.0 if expanded else 11.0
		var sq := Rect2(box.position.x + inset, box.position.y + inset, box.size.x - inset * 2.0, box.size.y - inset * 2.0)
		canvas.draw_rect(sq, Color(0.12, 0.14, 0.20, 0.96), true)
		canvas.draw_rect(sq, Color(0.72, 0.74, 0.82, 0.55), false, 1.5)
		_draw_compass(canvas, box, 12 if expanded else 9)

		var map_pos := func(wx: float, wz: float) -> Vector2:
			var nx := clampf((wx + 50.0) / 100.0, 0.0, 1.0)
			var nz := clampf((wz + 50.0) / 100.0, 0.0, 1.0)
			return Vector2(sq.position.x + nx * sq.size.x, sq.position.y + nz * sq.size.y)

		var font := ThemeDB.fallback_font
		# Warstone Obelisk
		var ws_pt := map_pos.call(DungeonRules.WARSTONE_POS.x, DungeonRules.WARSTONE_POS.z) as Vector2
		var ws_col := Color(1.0, 0.34, 0.28, 0.95) if Game.my_dungeon_pvp else Color(0.42, 0.92, 1.0, 0.95)
		canvas.draw_circle(ws_pt, 4.6 * k, Color(ws_col.r, ws_col.g, ws_col.b, 0.32))
		canvas.draw_arc(ws_pt, 5.4 * k, 0.0, TAU, 18, ws_col, 1.6, true)
		if expanded and font != null:
			canvas.draw_string(font, ws_pt + Vector2(8.0, 4.0), "Warstone", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ws_col)

		# 7 Dungeon Walk-In Portals
		for entry in DungeonRules.CASTLE_PORTALS:
			var ppos: Vector3 = entry["pos"]
			var pt := map_pos.call(ppos.x, ppos.z) as Vector2
			var dspec := DungeonRules.dungeon_spec(str(entry.get("dungeon_id", "")))
			var col: Color = dspec.get("color", Color(0.55, 0.85, 1.0))
			canvas.draw_circle(pt, 3.8 * k, Color(col.r, col.g, col.b, 0.38))
			canvas.draw_arc(pt, 4.6 * k, 0.0, TAU, 16, col, 1.5, true)
			if expanded and font != null:
				var dname := Locale.line(Game.lang, str(dspec.get("name_key", "")))
				if dname.is_empty():
					dname = str(dspec.get("name", ""))
				canvas.draw_string(font, pt + Vector2(-58.0, -8.0), dname, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col.lightened(0.25))

		# Players on Castle ground
		var tree := canvas.get_tree()
		if tree == null:
			return
		var client_y := Game.active_client_y()
		var my_id := 1 if Game.preview else (canvas.multiplayer.get_unique_id() if canvas.multiplayer != null and canvas.multiplayer.multiplayer_peer != null else 0)
		for pawn in tree.get_nodes_in_group("players"):
			if not is_instance_valid(pawn) or not (pawn is Node3D) or not (pawn as Node3D).visible:
				continue
			if Game.is_mmorpg_active() and absf((pawn as Node3D).position.y - client_y) > 50.0:
				continue
			var pt := map_pos.call((pawn as Node3D).position.x, (pawn as Node3D).position.z) as Vector2
			var is_me := int(pawn.get("owner_id")) == my_id and not bool(pawn.get("is_mob")) and not bool(pawn.get("is_clone"))
			if is_me:
				_draw_player_chevron(canvas, pt, (pawn as Node3D).rotation.y, k, Color(1.0, 0.96, 0.72, 1.0))
			else:
				var pcol: Color = Game.nation_color(str((pawn.get("info") as Dictionary).get("faction", "aethor")))
				canvas.draw_circle(pt, 3.4 * k, pcol)

	func _draw_war_castle() -> void:
		var pad := 5.0
		var box := Rect2(pad, pad, size.x - pad * 2.0, size.y - pad * 2.0)
		draw_rect(box, Color(0.055, 0.068, 0.105, 0.94), true)
		draw_rect(box, Color(0.95, 0.80, 0.35, 0.65), false, 1.6)
		var outer := WarCastleLayout.OUTER_HALF_EXTENT
		var span := outer * 2.0
		var map_pt := func(wx: float, wz: float) -> Vector2:
			var nx := clampf((wx + outer) / span, 0.0, 1.0)
			var nz := clampf((wz + outer) / span, 0.0, 1.0)
			return Vector2(box.position.x + nx * box.size.x, box.position.y + nz * box.size.y)

		# Inner Main Square (±45m) floor fill
		var sq_tl: Vector2 = map_pt.call(-WarCastleLayout.INNER_HALF_EXTENT, -WarCastleLayout.INNER_HALF_EXTENT)
		var sq_br: Vector2 = map_pt.call(WarCastleLayout.INNER_HALF_EXTENT, WarCastleLayout.INNER_HALF_EXTENT)
		draw_rect(Rect2(sq_tl, sq_br - sq_tl), Color(0.14, 0.16, 0.22, 0.92), true)

		# North Keep silhouette (-Z)
		var keep_tl: Vector2 = map_pt.call(-22.0, -56.0)
		var keep_br: Vector2 = map_pt.call(22.0, -43.0)
		draw_rect(Rect2(keep_tl, keep_br - keep_tl), Color(0.32, 0.34, 0.42, 0.95), true)

		# Inner walls with 3 open gate gaps (West -X, South +Z, East +X)
		var wcol := Color(0.76, 0.78, 0.86, 0.72)
		var gw := WarCastleLayout.GATE_OPENING_HALF_WIDTH
		var ie := WarCastleLayout.INNER_HALF_EXTENT
		# North solid
		draw_line(map_pt.call(-ie, -ie), map_pt.call(ie, -ie), wcol, 1.6)
		# South split (open South Gate)
		draw_line(map_pt.call(-ie, ie), map_pt.call(-gw, ie), wcol, 1.6)
		draw_line(map_pt.call(gw, ie), map_pt.call(ie, ie), wcol, 1.6)
		# West split (open West Gate)
		draw_line(map_pt.call(-ie, -ie), map_pt.call(-ie, -gw), wcol, 1.6)
		draw_line(map_pt.call(-ie, gw), map_pt.call(-ie, ie), wcol, 1.6)
		# East split (open East Gate)
		draw_line(map_pt.call(ie, -ie), map_pt.call(ie, -gw), wcol, 1.6)
		draw_line(map_pt.call(ie, gw), map_pt.call(ie, ie), wcol, 1.6)

		# 3 outer Nation Base Delivery Altar markers
		for nat in RelicCarryRules.NATIONS:
			var apos := WarCastleLayout.base_altar_pos(nat, 0.0)
			var apt: Vector2 = map_pt.call(apos.x, apos.z)
			var ncol := Game.nation_color(nat)
			draw_circle(apt, 6.2, Color(ncol.r, ncol.g, ncol.b, 0.28))
			draw_arc(apt, 6.2, 0.0, TAU, 20, ncol, 1.6, true)
			draw_circle(apt, 2.5, ncol)

		# Central Relic Altar ring
		var cpt: Vector2 = map_pt.call(0.0, 0.0)
		var cr := RelicCarryRules.CENTER_PICKUP_RADIUS / span * box.size.x
		draw_arc(cpt, maxf(4.5, cr), 0.0, TAU, 24, Color(1.0, 0.85, 0.30, 0.50), 1.1, true)

		# Living players
		var my_faction := str(Game.my_faction)
		var my_id := 1 if Game.preview else (multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0)
		for pawn in get_tree().get_nodes_in_group("players"):
			if not is_instance_valid(pawn) or not (pawn is Node3D):
				continue
			if pawn.get("is_clone"):
				continue
			var is_mob := bool(pawn.get("is_mob"))
			var pinfo: Dictionary = pawn.get("info") if typeof(pawn.get("info")) == TYPE_DICTIONARY else {}
			if is_mob and not bool(pinfo.get("war_bot", false)):
				continue
			var pnat := str(pinfo.get("faction", "aethor"))
			var enemy := not Game.are_allies(pnat, my_faction)
			var fmirror: Dictionary = pawn.get("_flag_mirror") if typeof(pawn.get("_flag_mirror")) == TYPE_DICTIONARY else {}
			if enemy and bool(fmirror.get("stealth", false)):
				continue
			var pt: Vector2 = map_pt.call((pawn as Node3D).position.x, (pawn as Node3D).position.z)
			var pcol := Game.nation_color(pnat)
			if not bool(pawn.get("alive")):
				pcol = Color(pcol.r, pcol.g, pcol.b, 0.35)
			var is_me := int(pawn.get("owner_id")) == my_id and not is_mob
			draw_circle(pt, 3.8 if is_me else 3.2, pcol)
			if is_me:
				draw_arc(pt, 5.2, 0.0, TAU, 16, Color(1, 1, 1, 0.92), 1.2, true)

		# Pulsing golden beacon on live Relic or Relic Carrier (visible to all nations!)
		var rc := Game.current_relic_carry_state()
		var rst := str(rc.get("state", RelicCarryRules.STATE_CENTER))
		if rst != RelicCarryRules.STATE_RESPAWNING:
			var rpos: Vector3 = rc.get("pos", Vector3.ZERO)
			var rpt: Vector2 = map_pt.call(rpos.x, rpos.z)
			var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.009)
			var beacon_r := (7.0 + pulse * 4.5) if rst == RelicCarryRules.STATE_CARRIED else (5.0 + pulse * 2.5)
			draw_circle(rpt, beacon_r, Color(1.0, 0.86, 0.25, 0.24 + pulse * 0.18))
			draw_arc(rpt, beacon_r, 0.0, TAU, 24, Color(1.0, 0.92, 0.42, 0.96), 1.8, true)
			draw_circle(rpt, 3.4, Color(1.0, 0.96, 0.60, 1.0))


## A flask and one pip per potion tier, drawn over the shortcut slot.
class PotionMark:
	extends Control

	var kind := "hp"
	var tier := 1

	func _draw() -> void:
		var col := Color(1.0, 0.45, 0.42) if kind == "hp" else Color(0.55, 0.82, 1.0)
		var c := Vector2(size.x * 0.32, size.y * 0.55)
		var body := PackedVector2Array([
			c + Vector2(-4.0, -6.0),
			c + Vector2(-2.0, -8.0),
			c + Vector2(2.0, -8.0),
			c + Vector2(4.0, -6.0),
			c + Vector2(5.5, 4.0),
			c + Vector2(0.0, 8.0),
			c + Vector2(-5.5, 4.0),
		])
		draw_colored_polygon(body, col)
		draw_line(c + Vector2(-2.2, -8.0), c + Vector2(2.2, -8.0), Color(1, 1, 1, 0.9), 1.6)
		for i in tier:
			draw_circle(Vector2(size.x * 0.72, 4.0 + float(i) * 5.5), 1.7, col)


## Crisp procedural vector icon for each active skill slot: reads the SkillData
## fields so every class gets clear emblems with zero external image assets.
class SkillIcon:
	extends Control

	var skill: Dictionary = {}
	var slot_index := 0

	func _draw() -> void:
		# Subtle top highlight band so active slots read as crisp skill tiles.
		draw_rect(Rect2(2.0, 2.0, size.x - 4.0, 20.0), Color(1.0, 1.0, 1.0, 0.11))
		var c := Vector2(39.0, 12.0)
		var shadow := Color(0.0, 0.0, 0.0, 0.55)
		var fg := Color(1.0, 0.96, 0.85, 0.94)
		var kind := _icon_kind()
		_draw_emblem(kind, c + Vector2(1.0, 1.0), shadow)
		_draw_emblem(kind, c, fg)

	func _icon_kind() -> String:
		if slot_index == 0:
			return "sword"
		if skill.has("heal") or skill.has("hot") or skill.has("regen"):
			return "cross"
		if skill.has("absorb") or skill.has("guardian") or skill.has("mana_shield") or skill.has("stance"):
			return "shield"
		if skill.has("stealth"):
			return "eye"
		if skill.has("mana_restore"):
			return "droplet"
		if skill.has("dash_stop") or skill.has("teleport_behind") or skill.has("haste"):
			return "chevron"
		if str(skill.get("projectile", "")) == "arrow":
			return "arrow"
		if str(skill.get("projectile", "")) == "bolt":
			return "bolt"
		if skill.has("provoke") or skill.has("bless") or skill.has("polymorph") or skill.has("dispel"):
			return "star"
		return "sword"

	func _draw_emblem(kind: String, c: Vector2, col: Color) -> void:
		match kind:
			"sword":
				draw_line(c + Vector2(-7, 7), c + Vector2(7, -7), col, 2.4, true)
				draw_line(c + Vector2(-5, 1), c + Vector2(1, 7), col, 2.0, true)
			"arrow":
				draw_line(c + Vector2(-7, 6), c + Vector2(7, -6), col, 2.0, true)
				draw_line(c + Vector2(7, -6), c + Vector2(1, -6), col, 2.0, true)
				draw_line(c + Vector2(7, -6), c + Vector2(7, 0), col, 2.0, true)
				draw_line(c + Vector2(-7, 6), c + Vector2(-4, 6), col, 1.6, true)
				draw_line(c + Vector2(-7, 6), c + Vector2(-7, 3), col, 1.6, true)
			"bolt":
				draw_circle(c, 4.2, col)
				draw_arc(c, 7.2, 0.0, TAU, 16, col, 1.6, true)
			"cross":
				draw_rect(Rect2(c.x - 2.2, c.y - 7.0, 4.4, 14.0), col)
				draw_rect(Rect2(c.x - 7.0, c.y - 2.2, 14.0, 4.4), col)
			"shield":
				var pts := PackedVector2Array([
					c + Vector2(0, -7.5),
					c + Vector2(6.5, -4.5),
					c + Vector2(5.5, 2.5),
					c + Vector2(0, 7.5),
					c + Vector2(-5.5, 2.5),
					c + Vector2(-6.5, -4.5),
				])
				draw_polyline(pts + PackedVector2Array([pts[0]]), col, 2.0, true)
			"eye":
				draw_arc(c + Vector2(0, 2.5), 7.5, -2.55, -0.59, 14, col, 1.9, true)
				draw_arc(c + Vector2(0, -2.5), 7.5, 0.59, 2.55, 14, col, 1.9, true)
				draw_circle(c, 2.5, col)
			"chevron":
				draw_polyline(PackedVector2Array([c + Vector2(-6, -5), c + Vector2(-1, 0), c + Vector2(-6, 5)]), col, 2.0, true)
				draw_polyline(PackedVector2Array([c + Vector2(1, -5), c + Vector2(6, 0), c + Vector2(1, 5)]), col, 2.0, true)
			"droplet":
				var drop := PackedVector2Array([
					c + Vector2(0, -7.5),
					c + Vector2(5.5, 1.5),
					c + Vector2(3.5, 6.0),
					c + Vector2(0, 7.2),
					c + Vector2(-3.5, 6.0),
					c + Vector2(-5.5, 1.5),
				])
				draw_colored_polygon(drop, col)
			_:
				for k in 4:
					var a := float(k) * PI * 0.25
					var v := Vector2(cos(a), sin(a)) * 7.2
					draw_line(c - v, c + v, col, 1.8, true)
