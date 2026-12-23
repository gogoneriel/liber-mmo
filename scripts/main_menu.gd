extends Node
## Entry scene: Staged Dark Arcane Fantasy Start Flow over a full-bleed 3D hero
## stage:
##   Stage 0: IntroCinematicUI ("LIBERETHER presents" + Chronicle of Netheriel)
##   Stage 1: MenuServerSelect (Brazil online; North America / Europe Coming Soon)
##   Stage 2: Character Select (Hero list + Compact inspector + Enter World CTA)
##   Stage 3: New Hero Creation (Faction, Gender, Class, Overview/Appearance, Name)
## Headless / CLI modes stay identical before any UI is built:
##   godot --headless -- --server            -> server, no window
##   godot --headless -- --client --autotest -> selftest client
##   godot -- --tower                        -> solo Torre Infinita
##   godot -- --preview                      -> solo battlefield view
## Client args: --address=, --faction=, --name= (16-char cut), --class=,
## --scenario=, --expect-players=, --lang=, --replay-intro, --choose-server.
## Server args: --match-seconds=N.

var selected_faction := "aethor"
var selected_class := "paladin"
var active_mode := "castle"
var join_waiting := false

var _active_stage := "char_select" # "server_select" | "char_select" | "char_create"
var _create_right_tab := "overview" # "overview" | "appearance"
var _awaiting_create_result := false
var _auto_entered_create := false
var _replay_intro_flag := false
var _choose_server_flag := false
var _update_pending := false
var _join_attempt_id := 0
var _tower_auto_scan := false
var _tower_scan_offset := 0
var _join_target_host := ""

# Persistent full-bleed 3D stage & overlays
var _stage_3d: MenuCharacterStage
var _top_chrome: Control
var _server_chip_btn: Button
var _auth_badge_lbl: Label
var _map_top_btn: Button
var _rank_top_btn: Button
var _lore_top_btn: Button
var _more_top_btn: Button
var _more_popover: PanelContainer
var _updates_top_btn: Button
var _bug_top_btn: Button
var _exit_top_btn: Button
var _lang_buttons := {}

# Stage 1: Server Location
var _server_select: MenuServerSelect

# Stage 2: Character Select
var _view_char_select: Control
var _cs_roster_hdr_lbl: Label
var _cs_slots_list: VBoxContainer
var _cs_new_btn: Button
var _cs_del_btn: Button
var _cs_right_nation_hdr: Label
var _cs_right_crest_slot: Control
var _cs_right_class_lbl: Label
var _cs_right_stats_lbl: Label
var _cs_right_lore_lbl: Label
var _cs_skill_strip: MenuSkillStrip
var _cs_full_skills_btn: Button
var _cs_helmet_btn: Button
var _cs_pose_btn: Button
var _cs_plate_sub_lbl: Label
var _cs_plate_name_lbl: Label
var _cs_offline_name_edit: LineEdit
var _mode_pills := {}
var _dev_actions_row: HBoxContainer
var _war_host_btn: Button
var _tower_host_btn: Button
var _tower_solo_btn: Button
var _tower_room_opt: OptionButton
var _enter_world_btn: Button
var _update_btn: Button
var _status_label: Label

# Stage 3: New Hero Creation
var _view_char_create: Control
var _cc_hdr_lbl: Label
var _cc_back_btn: Button
var _cc_faction_hdr: Label
var _cc_nation_buttons := {}
var _cc_gender_hdr: Label
var _cc_gender_male_btn: Button
var _cc_gender_female_btn: Button
var _cc_class_hdr: Label
var _cc_class_cards := {}
var _cc_helmet_btn: Button
var _cc_cam_btn: Button
var _cc_cam_is_face := false
var _cc_tab_overview: Button
var _cc_tab_appearance: Button
var _cc_overview_box: Control
var _cc_ov_nation_hdr: Label
var _cc_ov_faction_lore: Label
var _cc_ov_class_lbl: Label
var _cc_ov_class_lore: Label
var _cc_ov_stats_lbl: Label
var _cc_skill_strip: MenuSkillStrip
var _character_creator: MenuCharacterCreator
var _cc_plate_sub_lbl: Label
var _cc_name_edit: LineEdit
var _cc_create_btn: Button
var _cc_status_lbl: Label

# Modals & Secondary Overlays
var _map_overlay: Control
var _view_map: MenuMagnoliaMap
var _map_back_btn: Button
var _rank_overlay: Control
var _rank_title_label: Label
var _rank_rows: VBoxContainer
var _rank_back_btn: Button
var _skills_modal: Control
var _skill_cards: MenuSkillCards
var _skills_close_btn: Button
var _war_choice_modal: Control
var _war_choice_addr_edit: LineEdit
var _updates_modal: UpdatesModalUI
var _bug_report_modal: BugReportUI
var _intro_overlay: IntroCinematicUI
var _delete_modal: Control
var _delete_title_lbl: Label
var _delete_prompt_lbl: Label
var _delete_confirm_edit: LineEdit
var _delete_err_lbl: Label
var _delete_ok_btn: Button
var _delete_cancel_btn: Button
var _delete_target_id := ""
var _delete_target_name := ""
var _create_confirm_modal: Control
var _create_confirm_body_lbl: Label
var _create_confirm_summary_lbl: Label
var _create_confirm_ok_btn: Button
var _create_confirm_cancel_btn: Button
var _create_confirm_pending_name := ""


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var args := OS.get_cmdline_user_args()
	Game.autotest = "--autotest" in args
	var scenario_run := false
	for a in args:
		if a.begins_with("--scenario="):
			scenario_run = true
	for arg in args:
		if arg.begins_with("--faction="):
			var faction := arg.substr(10)
			if Game.FACTIONS.has(faction):
				Game.my_faction = faction
				selected_faction = faction
		elif arg.begins_with("--name="):
			Game.my_name = arg.substr(7).strip_edges().substr(0, 16)
		elif arg.begins_with("--class="):
			Game.my_class = SkillData.normalize_class(arg.substr(8))
			selected_class = Game.my_class
		elif arg.begins_with("--appearance="):
			Game.my_appearance = CharacterAppearance.decode(arg.substr(13))
		elif arg.begins_with("--lang="):
			Game.lang = Locale.normalize(arg.substr(7))
		elif arg.begins_with("--eth-preview=") and not Game.autotest and not OS.has_feature("template"):
			_apply_eth_preview_arg(arg.substr(14))
		elif arg.begins_with("--gold=") and (Game.autotest or "--preview" in args) and not OS.has_feature("template"):
			Game.gold = clampi(int(arg.substr(7)), 0, Game.GOLD_CAP)
		elif arg.begins_with("--shards=") and (Game.autotest or "--preview" in args or scenario_run) and not OS.has_feature("template"):
			Game.eth_shards = clampi(int(arg.substr(9)), 0, EthRelicRules.SHARDS_CAP)
	ZoneRules.hunt_enabled = "--hunt-zones" in args
	_replay_intro_flag = "--replay-intro" in args
	_choose_server_flag = "--choose-server" in args
	if "--server" in args:
		_start_server("--tower" in args, "--tower-pvp" in args, "--mmorpg" in args, "--war-demo" in args)
		return
	if "--preview" in args and not Game.is_strict_online_build():
		var hub := "--hub" in args
		Game.castle_preview = not ("--field" in args or hub)
		_start_preview("--castle" in args, hub)
		return
	var returning := Game._tower_closing or not Game.tower_join_error.is_empty()
	if Game._tower_closing:
		Game._tower_closing = false
	if "--client" in args and not returning:
		var address := "127.0.0.1"
		var is_demo := "--war-demo" in args
		var port := Game.WAR_DEMO_PORT if is_demo else Game.PORT
		if "--tower" in args:
			port = TowerData.port_for_mode("--tower-pvp" in args)
		for arg in args:
			if arg.begins_with("--address="):
				address = arg.substr(10)
			elif arg.begins_with("--port="):
				var parsed_p := int(arg.substr(7))
				if parsed_p >= 1024 and parsed_p <= 65535:
					port = parsed_p
		_join(address, "--tower" in args, port, is_demo)
		return
	if "--tower" in args and not returning and not Game.is_strict_online_build():
		_start_tower()
		return
	selected_faction = Game.my_faction if Game.FACTIONS.has(Game.my_faction) else "aethor"
	selected_class = SkillData.normalize_class(Game.my_class)
	_build_menu()


func _start_server(tower_mode: bool = false, pvp_mode: bool = false, mmorpg_mode: bool = false, war_demo_mode: bool = false) -> void:
	Game.match_seconds = MatchRules.MATCH_SECONDS
	Game.castle_lock = mmorpg_mode
	Game.peacetime_seconds = CastleLayout.PEACETIME_DEFAULT_SECONDS
	var port := Game.WAR_DEMO_PORT if war_demo_mode else Game.PORT
	if tower_mode:
		port = TowerData.port_for_mode(pvp_mode)
	var force_auth := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--match-seconds=") and Game.autotest:
			var parsed := int(arg.substr(16))
			if parsed >= 5 and parsed <= 480:
				Game.match_seconds = float(parsed)
		elif arg.begins_with("--peacetime-seconds="):
			var pt := int(arg.substr(20))
			if pt >= 5 and pt <= 3600:
				Game.peacetime_seconds = float(pt)
		elif arg == "--castle":
			Game.castle_lock = true
		elif arg == "--mmorpg":
			mmorpg_mode = true
			Game.castle_lock = true
		elif arg.begins_with("--port="):
			var parsed_p := int(arg.substr(7))
			if parsed_p >= 1024 and parsed_p <= 65535:
				port = parsed_p
		elif arg == "--require-auth":
			force_auth = true
	Game.seconds_left = Game.match_seconds
	var err: Error
	if war_demo_mode:
		err = Game.start_war_demo_server(port, force_auth)
	elif tower_mode:
		err = Game.start_tower_server(port, force_auth, pvp_mode)
	else:
		err = Game.start_server(false, port, force_auth, false, mmorpg_mode)
	if err != OK:
		print("[menu] could not start server: %s" % err)
		get_tree().quit(1)
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _join(address: String, tower_mode: bool = false, port: int = Game.PORT, war_demo_mode: bool = false) -> void:
	Game.my_name = "Ralph" if Game.my_name.is_empty() else Game.my_name
	if not Game.autotest:
		Game.show_loading(Locale.line(Game.lang, "loading_tower" if tower_mode else "loading_world"))
	var err: Error
	if war_demo_mode:
		err = Game.start_war_demo_client(address, port)
	elif tower_mode:
		err = Game.start_tower_client(address, port)
	else:
		err = Game.start_client(address, false, port)
	if err != OK:
		Game.hide_loading()
		print("[menu] could not start client: %s" % err)
		if Game.autotest:
			get_tree().quit(1)
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


## ============================================================================
## Staged Full-Bleed UI Construction
## ============================================================================

func _build_menu() -> void:
	Game.hide_loading()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# Persistent full-bleed atmospheric 3D stage (hero + sanctuary dais + twilight sky)
	_stage_3d = MenuCharacterStage.new()
	root.add_child(_stage_3d)

	# Stage 2: Character Select floating layout
	_build_char_select_stage(root)

	# Stage 3: New Hero Creation floating layout
	_build_char_create_stage(root)

	# Minimal floating corner chrome (Server chip top-left; Map / Ranking / Chronicle / Menu top-right)
	_build_top_chrome(root)

	# Stage 1: Server Location selection overlay
	_server_select = MenuServerSelect.new()
	_server_select.visible = false
	_server_select.region_confirmed.connect(_on_server_region_confirmed)
	_server_select.back_requested.connect(_on_server_select_back)
	root.add_child(_server_select)

	# Full-screen secondary overlays & modals
	_build_map_overlay(root)
	_build_rank_overlay(root)
	_build_skills_modal(root)
	_build_delete_modal(root)
	_build_create_confirm_modal(root)

	_updates_modal = UpdatesModalUI.new()
	_updates_modal.check_updates_requested.connect(_on_check_updates_requested)
	root.add_child(_updates_modal)

	_bug_report_modal = BugReportUI.new()
	root.add_child(_bug_report_modal)

	var intro_layer := CanvasLayer.new()
	intro_layer.name = "IntroCanvasLayer"
	intro_layer.layer = 100
	add_child(intro_layer)

	_intro_overlay = IntroCinematicUI.new()
	_intro_overlay.finished.connect(_on_intro_finished)
	intro_layer.add_child(_intro_overlay)

	if not Game.tower_join_error.is_empty():
		_set_status(Locale.line(Game.lang, Game.tower_join_error), true)
		Game.tower_join_error = ""

	if not Game.tower_rank_changed.is_connected(_refresh_rank):
		Game.tower_rank_changed.connect(_refresh_rank)
	if not Game.join_accepted.is_connected(_on_join_accepted):
		Game.join_accepted.connect(_on_join_accepted)
	if not Game.join_rejected.is_connected(_on_join_rejected):
		Game.join_rejected.connect(_on_join_rejected)
	if not Game.roster_changed.is_connected(_on_roster_changed):
		Game.roster_changed.connect(_on_roster_changed)
	if not Game.roster_feedback.is_connected(_on_roster_feedback):
		Game.roster_feedback.connect(_on_roster_feedback)

	_apply_language()
	_sync_active_hero_to_stage(false)
	_select_mode("castle", false)
	if not Game.last_disconnect_error.is_empty():
		_set_status(Game.last_disconnect_error, true)
		Game.last_disconnect_error = ""
	_mouse_only_focus(self)

	# Determine initial landing stage after (or without) intro
	var should_play_intro := DisplayServer.get_name() != "headless" and not Game.autotest and (_replay_intro_flag or not Game.has_seen_intro())
	if should_play_intro:
		_replay_intro_flag = false
		_set_stage(_post_intro_stage())
		_open_intro()
	else:
		_set_stage(_post_intro_stage())
		AudioDirector.open_menu()

	if not Game.autotest and (Game.has_client_auth() or Game.is_strict_online_build()):
		call_deferred("_sync_online_roster")


func _post_intro_stage() -> String:
	if _choose_server_flag or not Game.has_confirmed_server_region():
		_choose_server_flag = false
		return "server_select"
	if Game.account_roster.is_empty():
		_auto_entered_create = true
		return "char_create"
	return "char_select"


func _set_stage(stage: String) -> void:
	_active_stage = stage
	if _more_popover != null:
		_more_popover.visible = false
	var is_server := stage == "server_select"
	var is_select := stage == "char_select"
	var is_create := stage == "char_create"

	if _server_select != null:
		if is_server:
			_server_select.open(Game.server_region, Game.server_address, Game.has_confirmed_server_region())
		else:
			_server_select.visible = false
	if _view_char_select != null:
		_view_char_select.visible = is_select
	if _view_char_create != null:
		_view_char_create.visible = is_create
	if _top_chrome != null:
		_top_chrome.visible = not is_server

	if _stage_3d != null:
		_stage_3d.set_hero_visible(not is_server)
		if is_select:
			_stage_3d.set_camera_focus("full")
			_cc_cam_is_face = false

	if is_select:
		_sync_selected_slot_state()
		_refresh_char_select_ui()
	elif is_create:
		_prepare_char_create_ui()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed:
		return
	if key.keycode == KEY_TAB or key.keycode == KEY_BACKTAB or key.physical_keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE:
		if _more_popover != null and _more_popover.visible:
			_more_popover.visible = false
			get_viewport().set_input_as_handled()
		elif _skills_modal != null and _skills_modal.visible:
			_skills_modal.visible = false
			get_viewport().set_input_as_handled()
		elif _map_overlay != null and _map_overlay.visible:
			_map_overlay.visible = false
			get_viewport().set_input_as_handled()
		elif _rank_overlay != null and _rank_overlay.visible:
			_rank_overlay.visible = false
			get_viewport().set_input_as_handled()
		elif _delete_modal != null and _delete_modal.visible:
			_delete_modal.visible = false
			get_viewport().set_input_as_handled()
		elif _create_confirm_modal != null and _create_confirm_modal.visible:
			_create_confirm_modal.visible = false
			get_viewport().set_input_as_handled()


func _mouse_only_focus(node: Node) -> void:
	if node is Control and not (node is LineEdit) and not (node is TextEdit):
		(node as Control).focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_mouse_only_focus(child)


## ============================================================================
## Minimal Floating Top Corner Chrome
## ============================================================================

func _build_top_chrome(root: Control) -> void:
	_top_chrome = Control.new()
	_top_chrome.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_chrome)

	# Top-left compact brand + server selector chip
	var left_pill := PanelContainer.new()
	left_pill.anchor_left = 0.0
	left_pill.anchor_top = 0.0
	left_pill.offset_left = 20
	left_pill.offset_top = 14
	left_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.042, 0.054, 0.098, 0.84),
		Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.42),
		10,
		1,
		10,
		6
	))
	_top_chrome.add_child(left_pill)

	var left_row := HBoxContainer.new()
	left_row.alignment = BoxContainer.ALIGNMENT_CENTER
	left_row.add_theme_constant_override("separation", 10)
	left_pill.add_child(left_row)

	left_row.add_child(MenuTheme.make_logo(24))
	var brand_lbl := MenuTheme.make_label("Dungeons and Wars", 14, MenuTheme.GOLD_BRIGHT)
	var dfont := IntroLoreData.resolve_display_font()
	if dfont != null:
		brand_lbl.add_theme_font_override("font", dfont)
	left_row.add_child(brand_lbl)

	var vsep := ColorRect.new()
	vsep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.28)
	vsep.custom_minimum_size = Vector2(1, 20)
	left_row.add_child(vsep)

	_server_chip_btn = Button.new()
	_server_chip_btn.custom_minimum_size = Vector2(118, 28)
	_server_chip_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_server_chip_btn, MenuTheme.SUCCESS, 7, 10, 4)
	_server_chip_btn.pressed.connect(_on_change_server_pressed)
	left_row.add_child(_server_chip_btn)

	if Game.has_client_auth():
		_auth_badge_lbl = MenuTheme.make_label("", 11, MenuTheme.SUCCESS)
		left_row.add_child(_auth_badge_lbl)

	# Top-right compact utility pills (Map, Ranking, Chronicle, More menu)
	var right_row := HBoxContainer.new()
	right_row.anchor_left = 1.0
	right_row.anchor_right = 1.0
	right_row.anchor_top = 0.0
	right_row.offset_left = -460
	right_row.offset_right = -20
	right_row.offset_top = 14
	right_row.offset_bottom = 50
	right_row.alignment = BoxContainer.ALIGNMENT_END
	right_row.add_theme_constant_override("separation", 6)
	right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_chrome.add_child(right_row)

	_map_top_btn = Button.new()
	_map_top_btn.custom_minimum_size = Vector2(88, 32)
	_map_top_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_map_top_btn, MenuTheme.GOLD, 8, 10, 4)
	_map_top_btn.pressed.connect(_open_map_overlay)
	right_row.add_child(_map_top_btn)

	_rank_top_btn = Button.new()
	_rank_top_btn.custom_minimum_size = Vector2(92, 32)
	_rank_top_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_rank_top_btn, MenuTheme.GOLD, 8, 10, 4)
	_rank_top_btn.pressed.connect(_open_rank_overlay)
	right_row.add_child(_rank_top_btn)

	_lore_top_btn = Button.new()
	_lore_top_btn.custom_minimum_size = Vector2(88, 32)
	_lore_top_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_lore_top_btn, MenuTheme.GOLD, 8, 10, 4)
	_lore_top_btn.pressed.connect(_on_lore_top_pressed)
	right_row.add_child(_lore_top_btn)

	_more_top_btn = Button.new()
	_more_top_btn.text = "⋯"
	_more_top_btn.custom_minimum_size = Vector2(40, 32)
	_more_top_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_button(_more_top_btn, MenuTheme.GOLD, 8, 8, 2)
	_more_top_btn.pressed.connect(_toggle_more_popover)
	right_row.add_child(_more_top_btn)

	# Compact dropdown popover for secondary utilities (Updates, Bug Report, Language, Exit)
	_more_popover = PanelContainer.new()
	_more_popover.anchor_left = 1.0
	_more_popover.anchor_right = 1.0
	_more_popover.anchor_top = 0.0
	_more_popover.offset_left = -256
	_more_popover.offset_right = -20
	_more_popover.offset_top = 52
	_more_popover.visible = false
	_more_popover.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(
		Color(0.045, 0.058, 0.108, 0.96),
		MenuTheme.GOLD,
		10,
		12,
		12
	))
	_top_chrome.add_child(_more_popover)

	var pop_col := VBoxContainer.new()
	pop_col.add_theme_constant_override("separation", 8)
	_more_popover.add_child(pop_col)

	var lang_row := HBoxContainer.new()
	lang_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lang_row.add_theme_constant_override("separation", 4)
	for code in Locale.CODES:
		var lbtn := Button.new()
		lbtn.text = Locale.short_name(code)
		lbtn.tooltip_text = Locale.name(code)
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.custom_minimum_size = Vector2(36, 28)
		lbtn.add_theme_font_size_override("font_size", 11)
		lbtn.pressed.connect(_select_lang.bind(code))
		lang_row.add_child(lbtn)
		_lang_buttons[code] = lbtn
	pop_col.add_child(lang_row)

	var sep := ColorRect.new()
	sep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.22)
	sep.custom_minimum_size = Vector2(0, 1)
	pop_col.add_child(sep)

	_updates_top_btn = Button.new()
	_updates_top_btn.custom_minimum_size = Vector2(0, 32)
	_updates_top_btn.add_theme_font_size_override("font_size", 11)
	_updates_top_btn.pressed.connect(func() -> void:
		_more_popover.visible = false
		_open_updates_modal()
	)
	pop_col.add_child(_updates_top_btn)

	_bug_top_btn = Button.new()
	_bug_top_btn.custom_minimum_size = Vector2(0, 32)
	_bug_top_btn.add_theme_font_size_override("font_size", 11)
	_bug_top_btn.pressed.connect(func() -> void:
		_more_popover.visible = false
		_open_bug_report_modal()
	)
	pop_col.add_child(_bug_top_btn)

	_exit_top_btn = Button.new()
	_exit_top_btn.custom_minimum_size = Vector2(0, 32)
	_exit_top_btn.add_theme_font_size_override("font_size", 11)
	_exit_top_btn.pressed.connect(_on_exit_game_pressed)
	pop_col.add_child(_exit_top_btn)


func _toggle_more_popover() -> void:
	AudioDirector.play_ui("ui_click")
	if _more_popover != null:
		_more_popover.visible = not _more_popover.visible


## ============================================================================
## Stage 2: Character Select (Clean Hero Roster + Inspector + Bottom CTA)
## ============================================================================

func _build_char_select_stage(root: Control) -> void:
	_view_char_select = Control.new()
	_view_char_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_char_select.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_view_char_select)

	# FLOATING LEFT CARD: Saved Heroes Roster
	var left_card := PanelContainer.new()
	left_card.anchor_left = 0.0
	left_card.anchor_right = 0.0
	left_card.anchor_top = 0.0
	left_card.anchor_bottom = 1.0
	left_card.offset_left = 22
	left_card.offset_right = 330
	left_card.offset_top = 66
	left_card.offset_bottom = -24
	left_card.add_theme_stylebox_override("panel", MenuTheme.floating_card_box())
	_view_char_select.add_child(left_card)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	left_card.add_child(left_col)

	var roster_hdr := MenuTheme.make_ornate_header("HEROES", 14, MenuTheme.GOLD_BRIGHT)
	_cs_roster_hdr_lbl = roster_hdr.get_node("HeaderLabel") as Label
	left_col.add_child(roster_hdr)

	var slots_scroll := ScrollContainer.new()
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(slots_scroll)

	_cs_slots_list = VBoxContainer.new()
	_cs_slots_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cs_slots_list.add_theme_constant_override("separation", 8)
	slots_scroll.add_child(_cs_slots_list)

	var left_actions := HBoxContainer.new()
	left_actions.add_theme_constant_override("separation", 8)
	left_col.add_child(left_actions)

	_cs_new_btn = Button.new()
	_cs_new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cs_new_btn.custom_minimum_size = Vector2(0, 38)
	_cs_new_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_cta(_cs_new_btn, MenuTheme.GOLD)
	_cs_new_btn.pressed.connect(_open_char_create)
	left_actions.add_child(_cs_new_btn)

	_cs_del_btn = Button.new()
	_cs_del_btn.custom_minimum_size = Vector2(82, 38)
	_cs_del_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cs_del_btn, MenuTheme.DANGER, 8, 10, 6)
	_cs_del_btn.pressed.connect(_open_delete_modal)
	left_actions.add_child(_cs_del_btn)

	var left_filigree := MenuTheme.FiligreeFrame.new()
	left_filigree.corner_size = 12.0
	left_card.add_child(left_filigree)

	# FLOATING RIGHT CARD: Clean Hero Summary + Compact Skill Strip
	var right_card := PanelContainer.new()
	right_card.anchor_left = 1.0
	right_card.anchor_right = 1.0
	right_card.anchor_top = 0.0
	right_card.anchor_bottom = 1.0
	right_card.offset_left = -356
	right_card.offset_right = -22
	right_card.offset_top = 66
	right_card.offset_bottom = -24
	right_card.add_theme_stylebox_override("panel", MenuTheme.floating_card_box())
	_view_char_select.add_child(right_card)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right_card.add_child(right_col)

	var nat_hdr := MenuTheme.make_ornate_header("ARBONE", 15, MenuTheme.GOLD_BRIGHT)
	_cs_right_nation_hdr = nat_hdr.get_node("HeaderLabel") as Label
	right_col.add_child(nat_hdr)

	var id_row := HBoxContainer.new()
	id_row.alignment = BoxContainer.ALIGNMENT_CENTER
	id_row.add_theme_constant_override("separation", 10)
	right_col.add_child(id_row)

	_cs_right_crest_slot = Control.new()
	_cs_right_crest_slot.custom_minimum_size = Vector2(34, 34)
	_cs_right_crest_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	id_row.add_child(_cs_right_crest_slot)

	var id_txt := VBoxContainer.new()
	id_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_txt.add_theme_constant_override("separation", 2)
	_cs_right_class_lbl = MenuTheme.make_label("Paladin", 18, MenuTheme.TEXT_PRIMARY)
	var dfont := IntroLoreData.resolve_display_font()
	if dfont != null:
		_cs_right_class_lbl.add_theme_font_override("font", dfont)
	_cs_right_stats_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	id_txt.add_child(_cs_right_class_lbl)
	id_txt.add_child(_cs_right_stats_lbl)
	id_row.add_child(id_txt)

	_cs_right_lore_lbl = MenuTheme.make_label("", 12, Color(0.88, 0.89, 0.94, 0.92))
	_cs_right_lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_col.add_child(_cs_right_lore_lbl)

	var rsep := ColorRect.new()
	rsep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.24)
	rsep.custom_minimum_size = Vector2(0, 1)
	right_col.add_child(rsep)

	_cs_skill_strip = MenuSkillStrip.new()
	_cs_skill_strip.skill_preview_requested.connect(_on_skill_preview_requested)
	right_col.add_child(_cs_skill_strip)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(spacer)

	_cs_full_skills_btn = Button.new()
	_cs_full_skills_btn.custom_minimum_size = Vector2(0, 34)
	_cs_full_skills_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cs_full_skills_btn, MenuTheme.GOLD, 8, 10, 6)
	_cs_full_skills_btn.pressed.connect(_open_skills_modal)
	right_col.add_child(_cs_full_skills_btn)

	var stage_ctrls := HBoxContainer.new()
	stage_ctrls.add_theme_constant_override("separation", 8)
	right_col.add_child(stage_ctrls)

	_cs_helmet_btn = Button.new()
	_cs_helmet_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cs_helmet_btn.custom_minimum_size = Vector2(0, 32)
	_cs_helmet_btn.add_theme_font_size_override("font_size", 11)
	_cs_helmet_btn.pressed.connect(_toggle_helmet)
	stage_ctrls.add_child(_cs_helmet_btn)

	_cs_pose_btn = Button.new()
	_cs_pose_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cs_pose_btn.custom_minimum_size = Vector2(0, 32)
	_cs_pose_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cs_pose_btn, MenuTheme.GOLD, 7, 10, 4)
	_cs_pose_btn.pressed.connect(func() -> void:
		if _stage_3d != null:
			_stage_3d.replay_pose()
	)
	stage_ctrls.add_child(_cs_pose_btn)

	var right_filigree := MenuTheme.FiligreeFrame.new()
	right_filigree.corner_size = 12.0
	right_card.add_child(right_filigree)

	# BOTTOM-CENTER: Hero Nameplate + Compact Destination Selector + ENTER THE WORLD CTA
	var bottom_col := VBoxContainer.new()
	bottom_col.anchor_left = 0.5
	bottom_col.anchor_right = 0.5
	bottom_col.anchor_top = 1.0
	bottom_col.anchor_bottom = 1.0
	bottom_col.offset_left = -225
	bottom_col.offset_right = 225
	bottom_col.offset_top = -196
	bottom_col.offset_bottom = -16
	bottom_col.alignment = BoxContainer.ALIGNMENT_END
	bottom_col.add_theme_constant_override("separation", 8)
	_view_char_select.add_child(bottom_col)

	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.038, 0.048, 0.090, 0.90),
		Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.55),
		8,
		1,
		16,
		6
	))
	bottom_col.add_child(plate)

	var plate_col := VBoxContainer.new()
	plate_col.alignment = BoxContainer.ALIGNMENT_CENTER
	plate_col.add_theme_constant_override("separation", 2)
	plate.add_child(plate_col)

	_cs_plate_sub_lbl = MenuTheme.make_label("LEVEL 1 · ARBONE PALADIN", 11, MenuTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	plate_col.add_child(_cs_plate_sub_lbl)

	_cs_plate_name_lbl = MenuTheme.make_label("Hero", 17, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	if dfont != null:
		_cs_plate_name_lbl.add_theme_font_override("font", dfont)
	plate_col.add_child(_cs_plate_name_lbl)

	_cs_offline_name_edit = LineEdit.new()
	_cs_offline_name_edit.max_length = CharacterRosterRules.MAX_NAME_LEN
	_cs_offline_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cs_offline_name_edit.visible = false
	MenuTheme.apply_input(_cs_offline_name_edit)
	plate_col.add_child(_cs_offline_name_edit)

	# Destination pills: dev convenience only. Production always enters the
	# Praça do Castelo; activities open from its NPCs, and the Map offers
	# paid fast travel.
	if not Game.is_strict_online_build():
		var mode_row := HBoxContainer.new()
		mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
		mode_row.add_theme_constant_override("separation", 6)
		bottom_col.add_child(mode_row)

		var visible_modes := ["castle", "tower", "field", "war"]
		for mode_id in visible_modes:
			var mbtn := Button.new()
			mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mbtn.custom_minimum_size = Vector2(0, 30)
			mbtn.add_theme_font_size_override("font_size", 11)
			mbtn.toggle_mode = true
			mbtn.pressed.connect(_select_mode.bind(mode_id, true))
			mode_row.add_child(mbtn)
			_mode_pills[mode_id] = mbtn

	# Dev-only quick host/solo strip (hidden in strict online builds)
	_dev_actions_row = HBoxContainer.new()
	_dev_actions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dev_actions_row.add_theme_constant_override("separation", 6)
	_dev_actions_row.visible = false
	bottom_col.add_child(_dev_actions_row)

	_tower_room_opt = OptionButton.new()
	_tower_room_opt.custom_minimum_size = Vector2(116, 28)
	_tower_room_opt.add_item("PvE · XP 1x", 0)
	_tower_room_opt.add_item("PvP · XP 2x", 1)
	_tower_room_opt.selected = 0
	_tower_room_opt.visible = false
	MenuTheme.apply_button(_tower_room_opt, Color(0.76, 0.56, 1.0), 6, 8, 2)
	_dev_actions_row.add_child(_tower_room_opt)

	_war_host_btn = Button.new()
	_war_host_btn.custom_minimum_size = Vector2(110, 28)
	_war_host_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_war_host_btn, MenuTheme.GOLD, 6, 10, 4)
	_war_host_btn.pressed.connect(_on_serve_pressed)
	_dev_actions_row.add_child(_war_host_btn)

	_tower_host_btn = Button.new()
	_tower_host_btn.custom_minimum_size = Vector2(110, 28)
	_tower_host_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_tower_host_btn, Color(0.76, 0.56, 1.0), 6, 10, 4)
	_tower_host_btn.pressed.connect(_on_tower_host_pressed)
	_dev_actions_row.add_child(_tower_host_btn)

	_tower_solo_btn = Button.new()
	_tower_solo_btn.custom_minimum_size = Vector2(110, 28)
	_tower_solo_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_tower_solo_btn, Color(0.76, 0.56, 1.0), 6, 10, 4)
	_tower_solo_btn.pressed.connect(_on_tower_pressed)
	_dev_actions_row.add_child(_tower_solo_btn)

	# Primary gold CTA
	_enter_world_btn = Button.new()
	_enter_world_btn.custom_minimum_size = Vector2(0, 48)
	_enter_world_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_enter_world_btn, MenuTheme.GOLD)
	_enter_world_btn.pressed.connect(_on_enter_world_pressed)
	bottom_col.add_child(_enter_world_btn)

	_update_btn = Button.new()
	_update_btn.custom_minimum_size = Vector2(0, 48)
	_update_btn.add_theme_font_size_override("font_size", 15)
	_update_btn.visible = false
	MenuTheme.apply_cta(_update_btn, MenuTheme.GOLD)
	_update_btn.pressed.connect(_on_update_pressed)
	bottom_col.add_child(_update_btn)

	_status_label = MenuTheme.make_label("", 11, MenuTheme.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom_col.add_child(_status_label)


## ============================================================================
## Stage 3: New Hero Creation (Reference-Inspired Floating Cards)
## ============================================================================

func _build_char_create_stage(root: Control) -> void:
	_view_char_create = Control.new()
	_view_char_create.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_char_create.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_char_create.visible = false
	root.add_child(_view_char_create)

	# FLOATING LEFT CARD: NEW HERO (Faction, Gender, 6 Classes, Helmet/Camera)
	var left_card := PanelContainer.new()
	left_card.anchor_left = 0.0
	left_card.anchor_right = 0.0
	left_card.anchor_top = 0.0
	left_card.anchor_bottom = 1.0
	left_card.offset_left = 22
	left_card.offset_right = 350
	left_card.offset_top = 66
	left_card.offset_bottom = -22
	left_card.add_theme_stylebox_override("panel", MenuTheme.floating_card_box())
	_view_char_create.add_child(left_card)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	left_card.add_child(left_col)

	var top_hdr_row := HBoxContainer.new()
	top_hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hdr_row.add_theme_constant_override("separation", 6)
	left_col.add_child(top_hdr_row)

	var cc_hdr := MenuTheme.make_ornate_header("NEW HERO", 15, MenuTheme.GOLD_BRIGHT)
	cc_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_hdr_lbl = cc_hdr.get_node("HeaderLabel") as Label
	top_hdr_row.add_child(cc_hdr)

	_cc_back_btn = Button.new()
	_cc_back_btn.text = "✕"
	_cc_back_btn.custom_minimum_size = Vector2(30, 28)
	_cc_back_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_cc_back_btn, MenuTheme.GOLD_DIM, 6, 6, 2)
	_cc_back_btn.pressed.connect(_cancel_char_create)
	top_hdr_row.add_child(_cc_back_btn)

	# Faction picker
	_cc_faction_hdr = MenuTheme.make_label("FACTION", 11, MenuTheme.GOLD)
	left_col.add_child(_cc_faction_hdr)

	var nations_row := HBoxContainer.new()
	nations_row.add_theme_constant_override("separation", 6)
	for code in ["drakhar", "aethor", "uni"]:
		var col := Game.nation_color(code)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.toggle_mode = true
		btn.pressed.connect(_select_create_faction.bind(code, true))
		var inner := HBoxContainer.new()
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 5)
		inner.add_child(MenuIcons.NationCrest.new(code, col, 20.0))
		inner.add_child(MenuTheme.make_label(Game.nation_name(code), 12, col.lerp(Color.WHITE, 0.45)))
		btn.add_child(inner)
		nations_row.add_child(btn)
		_cc_nation_buttons[code] = btn
	left_col.add_child(nations_row)

	# Gender toggle
	_cc_gender_hdr = MenuTheme.make_label("GENDER", 11, MenuTheme.GOLD)
	left_col.add_child(_cc_gender_hdr)

	var gender_row := HBoxContainer.new()
	gender_row.add_theme_constant_override("separation", 6)
	_cc_gender_male_btn = Button.new()
	_cc_gender_male_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_gender_male_btn.custom_minimum_size = Vector2(0, 30)
	_cc_gender_male_btn.add_theme_font_size_override("font_size", 11)
	_cc_gender_male_btn.pressed.connect(_on_create_gender_pressed.bind("male"))
	gender_row.add_child(_cc_gender_male_btn)

	_cc_gender_female_btn = Button.new()
	_cc_gender_female_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_gender_female_btn.custom_minimum_size = Vector2(0, 30)
	_cc_gender_female_btn.add_theme_font_size_override("font_size", 11)
	_cc_gender_female_btn.pressed.connect(_on_create_gender_pressed.bind("female"))
	gender_row.add_child(_cc_gender_female_btn)
	left_col.add_child(gender_row)

	# Class list (clean icon + name + 1-line role)
	_cc_class_hdr = MenuTheme.make_label("CLASS", 11, MenuTheme.GOLD)
	left_col.add_child(_cc_class_hdr)

	var class_scroll := ScrollContainer.new()
	class_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	class_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(class_scroll)

	var class_list := VBoxContainer.new()
	class_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	class_list.add_theme_constant_override("separation", 5)
	class_scroll.add_child(class_list)

	for code in SkillData.CLASSES:
		class_list.add_child(_build_clean_class_card(code))

	# Preview footer (Helmet + Face/Full camera)
	var prev_row := HBoxContainer.new()
	prev_row.add_theme_constant_override("separation", 6)
	left_col.add_child(prev_row)

	_cc_helmet_btn = Button.new()
	_cc_helmet_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_helmet_btn.custom_minimum_size = Vector2(0, 30)
	_cc_helmet_btn.add_theme_font_size_override("font_size", 11)
	_cc_helmet_btn.pressed.connect(_toggle_helmet)
	prev_row.add_child(_cc_helmet_btn)

	_cc_cam_btn = Button.new()
	_cc_cam_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_cam_btn.custom_minimum_size = Vector2(0, 30)
	_cc_cam_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_cc_cam_btn, MenuTheme.GOLD, 6, 8, 4)
	_cc_cam_btn.pressed.connect(_toggle_create_camera)
	prev_row.add_child(_cc_cam_btn)

	var cc_left_filigree := MenuTheme.FiligreeFrame.new()
	cc_left_filigree.corner_size = 12.0
	left_card.add_child(cc_left_filigree)

	# FLOATING RIGHT CARD: Overview | Appearance
	var right_card := PanelContainer.new()
	right_card.anchor_left = 1.0
	right_card.anchor_right = 1.0
	right_card.anchor_top = 0.0
	right_card.anchor_bottom = 1.0
	right_card.offset_left = -366
	right_card.offset_right = -22
	right_card.offset_top = 66
	right_card.offset_bottom = -22
	right_card.add_theme_stylebox_override("panel", MenuTheme.floating_card_box())
	_view_char_create.add_child(right_card)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right_card.add_child(right_col)

	var rtabs := HBoxContainer.new()
	rtabs.add_theme_constant_override("separation", 6)
	_cc_tab_overview = Button.new()
	_cc_tab_overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_tab_overview.custom_minimum_size = Vector2(0, 32)
	_cc_tab_overview.add_theme_font_size_override("font_size", 12)
	_cc_tab_overview.pressed.connect(_set_create_right_tab.bind("overview", true))
	rtabs.add_child(_cc_tab_overview)

	_cc_tab_appearance = Button.new()
	_cc_tab_appearance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cc_tab_appearance.custom_minimum_size = Vector2(0, 32)
	_cc_tab_appearance.add_theme_font_size_override("font_size", 12)
	_cc_tab_appearance.pressed.connect(_set_create_right_tab.bind("appearance", true))
	rtabs.add_child(_cc_tab_appearance)
	right_col.add_child(rtabs)

	# Overview content (reference-style Nation + Class Lore + Compact Skills)
	var ov_box := VBoxContainer.new()
	ov_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov_box.add_theme_constant_override("separation", 10)
	right_col.add_child(ov_box)
	_cc_overview_box = ov_box

	var ov_nat := MenuTheme.make_ornate_header("ARBONE", 15, MenuTheme.GOLD_BRIGHT)
	_cc_ov_nation_hdr = ov_nat.get_node("HeaderLabel") as Label
	ov_box.add_child(ov_nat)

	_cc_ov_faction_lore = MenuTheme.make_label("", 12, Color(0.88, 0.89, 0.95, 0.92))
	_cc_ov_faction_lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_box.add_child(_cc_ov_faction_lore)

	var ov_sep := ColorRect.new()
	ov_sep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.24)
	ov_sep.custom_minimum_size = Vector2(0, 1)
	ov_box.add_child(ov_sep)

	var dfont := IntroLoreData.resolve_display_font()
	_cc_ov_class_lbl = MenuTheme.make_label("PALADIN", 16, MenuTheme.GOLD_BRIGHT)
	if dfont != null:
		_cc_ov_class_lbl.add_theme_font_override("font", dfont)
	ov_box.add_child(_cc_ov_class_lbl)

	_cc_ov_class_lore = MenuTheme.make_label("", 12, Color(0.88, 0.89, 0.95, 0.92))
	_cc_ov_class_lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_box.add_child(_cc_ov_class_lore)

	_cc_ov_stats_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	ov_box.add_child(_cc_ov_stats_lbl)

	var ov_spacer := Control.new()
	ov_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_box.add_child(ov_spacer)

	_cc_skill_strip = MenuSkillStrip.new()
	_cc_skill_strip.skill_preview_requested.connect(_on_skill_preview_requested)
	ov_box.add_child(_cc_skill_strip)

	# Appearance content (embedded MenuCharacterCreator)
	_character_creator = MenuCharacterCreator.new()
	_character_creator.set_embedded(true)
	_character_creator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_creator.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_character_creator.visible = false
	_character_creator.appearance_changed.connect(_on_appearance_changed)
	_character_creator.camera_focus_requested.connect(_on_camera_focus_requested)
	right_col.add_child(_character_creator)

	var cc_right_filigree := MenuTheme.FiligreeFrame.new()
	cc_right_filigree.corner_size = 12.0
	right_card.add_child(cc_right_filigree)

	# BOTTOM-CENTER: LEVEL 1 <FACTION> <CLASS> + Name Input + CREATE HERO CTA
	var bot_col := VBoxContainer.new()
	bot_col.anchor_left = 0.5
	bot_col.anchor_right = 0.5
	bot_col.anchor_top = 1.0
	bot_col.anchor_bottom = 1.0
	bot_col.offset_left = -210
	bot_col.offset_right = 210
	bot_col.offset_top = -168
	bot_col.offset_bottom = -16
	bot_col.alignment = BoxContainer.ALIGNMENT_END
	bot_col.add_theme_constant_override("separation", 8)
	_view_char_create.add_child(bot_col)

	var sub_plate := PanelContainer.new()
	sub_plate.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.038, 0.048, 0.090, 0.90),
		Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.55),
		6,
		1,
		14,
		5
	))
	_cc_plate_sub_lbl = MenuTheme.make_label("LEVEL 1 · ARBONE PALADIN", 12, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	if dfont != null:
		_cc_plate_sub_lbl.add_theme_font_override("font", dfont)
	sub_plate.add_child(_cc_plate_sub_lbl)
	bot_col.add_child(sub_plate)

	_cc_name_edit = LineEdit.new()
	_cc_name_edit.max_length = CharacterRosterRules.MAX_NAME_LEN
	_cc_name_edit.custom_minimum_size = Vector2(0, 38)
	_cc_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuTheme.apply_input(_cc_name_edit)
	_cc_name_edit.text_submitted.connect(func(_t: String) -> void: _confirm_create_character())
	bot_col.add_child(_cc_name_edit)

	_cc_create_btn = Button.new()
	_cc_create_btn.custom_minimum_size = Vector2(0, 46)
	_cc_create_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_cc_create_btn, MenuTheme.GOLD)
	_cc_create_btn.pressed.connect(_confirm_create_character)
	bot_col.add_child(_cc_create_btn)

	_cc_status_lbl = MenuTheme.make_label("", 11, MenuTheme.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	_cc_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bot_col.add_child(_cc_status_lbl)


func _build_clean_class_card(code: String) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 50)
	btn.toggle_mode = true
	btn.pressed.connect(_select_create_class.bind(code, true))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	btn.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(row)

	var emblem := MenuIcons.ClassEmblem.new(code, 34.0)
	emblem.accent = MenuIcons.skill_accent(code, {})
	row.add_child(emblem)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)

	var title_lbl := MenuTheme.make_label(SkillData.display_name(code), 14, MenuTheme.TEXT_PRIMARY)
	col.add_child(title_lbl)

	var role_lbl := MenuTheme.make_label("", 10, MenuTheme.TEXT_MUTED)
	col.add_child(role_lbl)

	_cc_class_cards[code] = {
		"btn": btn,
		"emblem": emblem,
		"title": title_lbl,
		"role": role_lbl,
	}
	return btn


## ============================================================================
## Secondary Overlays: Map, Tower Ranking & Full Skills Modal
## ============================================================================

func _build_map_overlay(root: Control) -> void:
	_map_overlay = ColorRect.new()
	_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.color = Color(0.025, 0.032, 0.062, 0.96)
	_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_overlay.visible = false
	root.add_child(_map_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 18)
	_map_overlay.add_child(margin)

	_view_map = MenuMagnoliaMap.new()
	_view_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_map.nation_selected.connect(func(code: String) -> void:
		if _active_stage == "char_create":
			_select_create_faction(code, false)
	)
	_view_map.mode_selected.connect(_on_map_mode_selected)
	_view_map.fast_travel = Game.is_strict_online_build()
	_view_map.travel_requested.connect(_on_map_travel_requested)
	margin.add_child(_view_map)

	_map_back_btn = Button.new()
	_map_back_btn.anchor_left = 1.0
	_map_back_btn.anchor_right = 1.0
	_map_back_btn.anchor_top = 0.0
	_map_back_btn.offset_left = -148
	_map_back_btn.offset_right = -20
	_map_back_btn.offset_top = 14
	_map_back_btn.offset_bottom = 48
	_map_back_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_map_back_btn, MenuTheme.GOLD, 8, 12, 6)
	_map_back_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_map_overlay.visible = false
	)
	_map_overlay.add_child(_map_back_btn)


func _build_rank_overlay(root: Control) -> void:
	_rank_overlay = ColorRect.new()
	_rank_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rank_overlay.color = Color(0.02, 0.026, 0.052, 0.84)
	_rank_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_rank_overlay.visible = false
	root.add_child(_rank_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rank_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 490)
	panel.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 22, 18))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var hdr_row := HBoxContainer.new()
	_rank_title_label = MenuTheme.make_label("", 20, MenuTheme.GOLD_BRIGHT)
	_rank_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(_rank_title_label)

	_rank_back_btn = Button.new()
	_rank_back_btn.custom_minimum_size = Vector2(96, 32)
	_rank_back_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_rank_back_btn, MenuTheme.GOLD, 8, 10, 4)
	_rank_back_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_rank_overlay.visible = false
	)
	hdr_row.add_child(_rank_back_btn)
	box.add_child(hdr_row)

	var div := ColorRect.new()
	div.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.28)
	div.custom_minimum_size = Vector2(0, 1)
	box.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_rank_rows = VBoxContainer.new()
	_rank_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank_rows.add_theme_constant_override("separation", 8)
	scroll.add_child(_rank_rows)
	_refresh_rank()


func _build_skills_modal(root: Control) -> void:
	_skills_modal = ColorRect.new()
	_skills_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skills_modal.color = Color(0.018, 0.024, 0.048, 0.78)
	_skills_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_skills_modal.visible = false
	root.add_child(_skills_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skills_modal.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 560)
	box.add_theme_constant_override("separation", 8)
	center.add_child(box)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	_skills_close_btn = Button.new()
	_skills_close_btn.custom_minimum_size = Vector2(104, 32)
	_skills_close_btn.add_theme_font_size_override("font_size", 12)
	MenuTheme.apply_button(_skills_close_btn, MenuTheme.GOLD, 8, 12, 4)
	_skills_close_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_skills_modal.visible = false
	)
	top_row.add_child(_skills_close_btn)
	box.add_child(top_row)

	_skill_cards = MenuSkillCards.new()
	_skill_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skill_cards.skill_preview_requested.connect(_on_skill_preview_requested)
	box.add_child(_skill_cards)


func _open_map_overlay() -> void:
	AudioDirector.play_ui("ui_click")
	if _more_popover != null:
		_more_popover.visible = false
	if _view_map != null:
		_view_map.set_selected_nation(selected_faction)
	if _map_overlay != null:
		_map_overlay.visible = true


func _open_rank_overlay() -> void:
	AudioDirector.play_ui("ui_click")
	if _more_popover != null:
		_more_popover.visible = false
	_refresh_rank()
	if _rank_overlay != null:
		_rank_overlay.visible = true


func _open_skills_modal() -> void:
	AudioDirector.play_ui("ui_click")
	if _skill_cards != null:
		_skill_cards.set_class(selected_class, true)
		var locked := _active_stage == "char_select" and not Game.my_char_id.is_empty()
		_skill_cards.set_character(Game.my_evolutions if locked else "", Game.my_level if locked else 0)
	if _skills_modal != null:
		_skills_modal.visible = true


## ============================================================================
## Stage State Transitions & Synchronizers
## ============================================================================

func _on_change_server_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	_set_stage("server_select")


func _on_server_region_confirmed(region_id: String, custom_host: String) -> void:
	Game.select_server_region(region_id, custom_host)
	_refresh_server_chip()
	if not Game.autotest and (Game.has_client_auth() or Game.is_strict_online_build()):
		call_deferred("_sync_online_roster")
	if Game.account_roster.is_empty():
		_auto_entered_create = true
		_set_stage("char_create")
	else:
		_set_stage("char_select")


func _on_server_select_back() -> void:
	if Game.account_roster.is_empty():
		_set_stage("char_create")
	else:
		_set_stage("char_select")


func _sync_selected_slot_state() -> void:
	if not Game.account_roster.is_empty():
		var slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
		if slot.is_empty():
			slot = Game.account_roster[0]
		Game.apply_character_slot(slot)
	selected_faction = Game.my_faction if Game.FACTIONS.has(Game.my_faction) else "aethor"
	selected_class = SkillData.normalize_class(Game.my_class)
	_sync_active_hero_to_stage(false)


func _sync_active_hero_to_stage(with_sound: bool) -> void:
	if _stage_3d != null:
		_stage_3d.set_nation(selected_faction)
		_stage_3d.set_appearance(Game.my_appearance)
		_stage_3d.set_class(selected_class, with_sound)
		_stage_3d.refresh_eth_companion(Game.eth_equipped)


func _refresh_char_select_ui() -> void:
	var lang := Game.lang
	var count := Game.account_roster.size()
	if _cs_roster_hdr_lbl != null:
		_cs_roster_hdr_lbl.text = Locale.line(lang, "roster_title") % count

	if _cs_slots_list != null:
		for child in _cs_slots_list.get_children():
			_cs_slots_list.remove_child(child)
			child.queue_free()
		for i in count:
			var slot: Dictionary = Game.account_roster[i]
			_cs_slots_list.add_child(_build_roster_slot_card(slot))

	var can_add := CharacterRosterRules.can_create(Game.account_roster)
	if _cs_new_btn != null:
		_cs_new_btn.text = "+ " + Locale.line(lang, "btn_new_hero")
		_cs_new_btn.disabled = not can_add
		_cs_new_btn.tooltip_text = "" if can_add else Locale.line(lang, "roster_full_notice")
	if _cs_del_btn != null:
		_cs_del_btn.text = Locale.line(lang, "roster_delete")
		_cs_del_btn.disabled = Game.my_char_id.is_empty() or count == 0

	var ncol := Game.nation_color(selected_faction)
	if _cs_right_nation_hdr != null:
		_cs_right_nation_hdr.text = Game.nation_name(selected_faction).to_upper()
	if _cs_right_crest_slot != null:
		for c in _cs_right_crest_slot.get_children():
			c.queue_free()
		_cs_right_crest_slot.add_child(MenuIcons.NationCrest.new(selected_faction, ncol, 32.0))
	if _cs_right_class_lbl != null:
		_cs_right_class_lbl.text = SkillData.display_name(selected_class)
	if _cs_right_stats_lbl != null:
		var role := Locale.line(lang, "class_role_" + selected_class)
		_cs_right_stats_lbl.text = "%s  ·  HP %d  ·  MP %d" % [role, ClassData.max_hp(selected_class), ClassData.max_mp(selected_class)]
	if _cs_right_lore_lbl != null:
		_cs_right_lore_lbl.text = Locale.line(lang, "class_lore_" + selected_class)
	if _cs_skill_strip != null:
		_cs_skill_strip.set_class(selected_class, Game.my_level)

	# Bottom hero nameplate
	var active_slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
	var hero_lvl := int(active_slot.get("level", active_slot.get("tower_level", max(1, Game.my_level)))) if not active_slot.is_empty() else 1
	var hero_name := str(active_slot.get("name", Game.my_name)) if not active_slot.is_empty() else (Game.my_name if not Game.my_name.is_empty() else "Ralph")
	if _cs_plate_sub_lbl != null:
		_cs_plate_sub_lbl.text = (Locale.line(lang, "hero_level_banner") % [hero_lvl, Game.nation_name(selected_faction), SkillData.display_name(selected_class)]).to_upper()
	var show_offline_input := active_slot.is_empty() and not (Game.is_strict_online_build() or Game.has_client_auth())
	if _cs_plate_name_lbl != null:
		_cs_plate_name_lbl.visible = not show_offline_input
		_cs_plate_name_lbl.text = hero_name
	if _cs_offline_name_edit != null:
		_cs_offline_name_edit.visible = show_offline_input
		if show_offline_input and _cs_offline_name_edit.text.is_empty():
			_cs_offline_name_edit.text = hero_name

	_refresh_helmet_buttons()


func _build_roster_slot_card(slot: Dictionary) -> Button:
	var sid := str(slot.get("id", ""))
	var sname := str(slot.get("name", "Hero"))
	var scls := SkillData.normalize_class(str(slot.get("class", "paladin")))
	var sfaction := str(slot.get("faction", "aethor"))
	var slvl := int(slot.get("level", slot.get("tower_level", 1)))
	var is_sel := sid == Game.my_char_id
	var ncol := Game.nation_color(sfaction)

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 62)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg := Color(ncol.r * 0.20 + 0.06, ncol.g * 0.18 + 0.06, ncol.b * 0.18 + 0.09, 0.96) if is_sel else Color(0.056, 0.068, 0.112, 0.88)
	var border := MenuTheme.GOLD if is_sel else Color(ncol.r, ncol.g, ncol.b, 0.34)
	var st := MenuTheme.flat_box(bg, border, 9, 2 if is_sel else 1, 0, 0)
	var hover := MenuTheme.flat_box(Color(ncol.r * 0.18 + 0.09, ncol.g * 0.16 + 0.09, ncol.b * 0.16 + 0.12, 0.96), MenuTheme.GOLD_BRIGHT, 9, 1, 0, 0)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("pressed", st)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.pressed.connect(_select_roster_slot.bind(sid))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	pad.add_child(row)

	var emb := MenuIcons.ClassEmblem.new(scls, 38.0)
	emb.accent = MenuIcons.skill_accent(scls, {})
	emb.active = is_sel
	row.add_child(emb)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	col.add_child(MenuTheme.make_label(sname, 14, MenuTheme.GOLD_BRIGHT if is_sel else MenuTheme.TEXT_PRIMARY))
	col.add_child(MenuTheme.make_label("Lv %d · %s · %s" % [slvl, SkillData.display_name(scls), Game.nation_name(sfaction)], 10, ncol.lerp(Color.WHITE, 0.45)))

	return btn


func _select_roster_slot(char_id: String) -> void:
	AudioDirector.play_ui("ui_click")
	var slot := CharacterRosterRules.find_slot(Game.account_roster, char_id)
	if slot.is_empty():
		return
	Game.apply_character_slot(slot)
	selected_faction = Game.my_faction
	selected_class = Game.my_class
	_sync_active_hero_to_stage(true)
	_refresh_char_select_ui()


func _open_char_create() -> void:
	if not CharacterRosterRules.can_create(Game.account_roster):
		_set_status(Locale.line(Game.lang, "roster_full_notice"), true)
		return
	AudioDirector.play_ui("ui_click")
	_auto_entered_create = false
	_set_stage("char_create")


func _prepare_char_create_ui() -> void:
	if _cc_back_btn != null:
		_cc_back_btn.visible = not Game.account_roster.is_empty()
	if _cc_name_edit != null:
		_cc_name_edit.text = ""
	if _cc_status_lbl != null:
		_cc_status_lbl.text = ""
	Game.my_appearance = CharacterAppearance.defaults("male")
	_cc_cam_is_face = false
	if _stage_3d != null:
		_stage_3d.set_camera_focus("full")
	_select_create_faction(selected_faction, false)
	_select_create_class(selected_class, false)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)
	_set_create_right_tab("overview", false)
	_refresh_create_gender_buttons()
	_refresh_helmet_buttons()


func _cancel_char_create() -> void:
	if Game.account_roster.is_empty():
		return
	AudioDirector.play_ui("ui_click")
	_auto_entered_create = false
	_set_stage("char_select")


func _select_create_faction(faction: String, with_sound: bool) -> void:
	var wanted := faction if Game.FACTIONS.has(faction) else "aethor"
	if with_sound:
		AudioDirector.play_ui("ui_click")
	selected_faction = wanted
	var col := Game.nation_color(selected_faction)
	if _stage_3d != null:
		_stage_3d.set_nation(selected_faction)
	if _character_creator != null:
		_character_creator.set_accent(col)
	for code in _cc_nation_buttons:
		var btn := _cc_nation_buttons[code] as Button
		var c := Game.nation_color(str(code))
		var is_sel := str(code) == selected_faction
		btn.button_pressed = is_sel
		var bg := Color(c.r * 0.28 + 0.05, c.g * 0.26 + 0.05, c.b * 0.26 + 0.07, 0.96) if is_sel else Color(0.055, 0.068, 0.112, 0.88)
		var st := MenuTheme.flat_box(bg, c if is_sel else Color(c.r, c.g, c.b, 0.26), 8, 2 if is_sel else 1, 4, 4)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.add_theme_stylebox_override("hover_pressed", st)
		btn.add_theme_stylebox_override("hover", MenuTheme.flat_box(Color(c.r * 0.20 + 0.08, c.g * 0.20 + 0.08, c.b * 0.20 + 0.10, 0.96), c, 8, 1, 4, 4))
	_refresh_create_overview()


func _select_create_class(class_code: String, with_sound: bool) -> void:
	var wanted := SkillData.normalize_class(class_code)
	if with_sound:
		AudioDirector.play_ui("ui_click")
	selected_class = wanted
	for code in _cc_class_cards:
		var info: Dictionary = _cc_class_cards[code]
		var btn := info["btn"] as Button
		var emblem := info["emblem"] as MenuIcons.ClassEmblem
		var title_lbl := info["title"] as Label
		var is_sel := str(code) == selected_class
		var accent := MenuIcons.skill_accent(str(code), {})
		btn.button_pressed = is_sel
		emblem.active = is_sel
		emblem.queue_redraw()
		title_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT if is_sel else MenuTheme.TEXT_PRIMARY)
		var bg := Color(accent.r * 0.20 + 0.06, accent.g * 0.18 + 0.06, accent.b * 0.18 + 0.10, 0.96) if is_sel else Color(0.052, 0.064, 0.108, 0.85)
		var st := MenuTheme.flat_box(bg, MenuTheme.GOLD if is_sel else Color(0.75, 0.80, 0.94, 0.14), 8, 2 if is_sel else 1, 0, 0)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.add_theme_stylebox_override("hover_pressed", st)
		btn.add_theme_stylebox_override("hover", MenuTheme.flat_box(Color(0.11, 0.13, 0.20, 0.94), accent, 8, 1, 0, 0))
	if _stage_3d != null:
		_stage_3d.set_class(selected_class, with_sound)
	_refresh_create_overview()


func _refresh_create_overview() -> void:
	var lang := Game.lang
	if _cc_ov_nation_hdr != null:
		_cc_ov_nation_hdr.text = Game.nation_name(selected_faction).to_upper()
	if _cc_ov_faction_lore != null:
		var lore_key := "map_lore_arbone"
		if selected_faction == "drakhar":
			lore_key = "map_lore_rocket"
		elif selected_faction == "uni":
			lore_key = "map_lore_uni"
		_cc_ov_faction_lore.text = Locale.line(lang, lore_key)
	if _cc_ov_class_lbl != null:
		_cc_ov_class_lbl.text = SkillData.display_name(selected_class).to_upper()
	if _cc_ov_class_lore != null:
		_cc_ov_class_lore.text = Locale.line(lang, "class_lore_" + selected_class)
	if _cc_ov_stats_lbl != null:
		_cc_ov_stats_lbl.text = "%s  ·  HP %d  ·  MP %d" % [
			Locale.line(lang, "class_role_" + selected_class),
			ClassData.max_hp(selected_class),
			ClassData.max_mp(selected_class),
		]
	if _cc_skill_strip != null:
		_cc_skill_strip.set_class(selected_class, 0)
	if _cc_plate_sub_lbl != null:
		_cc_plate_sub_lbl.text = (Locale.line(lang, "hero_level_banner") % [
			1,
			Game.nation_name(selected_faction),
			SkillData.display_name(selected_class),
		]).to_upper()


func _set_create_right_tab(tab: String, with_sound: bool) -> void:
	if with_sound:
		AudioDirector.play_ui("ui_click")
	_create_right_tab = "appearance" if tab == "appearance" else "overview"
	var show_app := _create_right_tab == "appearance"
	if _cc_overview_box != null:
		_cc_overview_box.visible = not show_app
	if _character_creator != null:
		_character_creator.visible = show_app
		if show_app:
			_character_creator.set_appearance(Game.my_appearance)
	if _cc_tab_overview != null:
		MenuTheme.apply_pill(_cc_tab_overview, not show_app, MenuTheme.GOLD)
	if _cc_tab_appearance != null:
		MenuTheme.apply_pill(_cc_tab_appearance, show_app, MenuTheme.GOLD)
	if _stage_3d != null and not show_app:
		_cc_cam_is_face = false
		_stage_3d.set_camera_focus("full")
		_refresh_create_camera_btn()


func _on_create_gender_pressed(gender: String) -> void:
	AudioDirector.play_ui("ui_click")
	var next := CharacterAppearance.sanitize(Game.my_appearance)
	next["gender"] = "female" if gender == "female" else "male"
	if next["gender"] == "female":
		next["facial_hair"] = 0
	Game.my_appearance = CharacterAppearance.sanitize(next)
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)
	_refresh_create_gender_buttons()


func _refresh_create_gender_buttons() -> void:
	var is_male := str(Game.my_appearance.get("gender", "male")) == "male"
	if _cc_gender_male_btn != null:
		_cc_gender_male_btn.text = Locale.line(Game.lang, "gender_male")
		MenuTheme.apply_pill(_cc_gender_male_btn, is_male, MenuTheme.GOLD)
	if _cc_gender_female_btn != null:
		_cc_gender_female_btn.text = Locale.line(Game.lang, "gender_female")
		MenuTheme.apply_pill(_cc_gender_female_btn, not is_male, MenuTheme.GOLD)


func _toggle_helmet() -> void:
	AudioDirector.play_ui("ui_click")
	Game.my_appearance = CharacterAppearance.sanitize(Game.my_appearance)
	Game.my_appearance["hide_helmet"] = not bool(Game.my_appearance.get("hide_helmet", false))
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)
	if _active_stage == "char_select" and not Game.my_char_id.is_empty():
		var idx := CharacterRosterRules.find_index(Game.account_roster, Game.my_char_id)
		if idx >= 0:
			var saved: Dictionary = Game.account_roster[idx]
			Game.my_appearance = CharacterRosterRules.merge_locked_appearance(saved.get("appearance", {}), Game.my_appearance)
			Game.account_roster[idx]["appearance"] = Game.my_appearance
			Game.save_local_roster()
	_refresh_helmet_buttons()


func _refresh_helmet_buttons() -> void:
	var hidden := bool(Game.my_appearance.get("hide_helmet", false))
	var txt := Locale.line(Game.lang, "stage_helmet_off" if hidden else "stage_helmet_on")
	var accent := MenuTheme.SUCCESS if hidden else MenuTheme.GOLD
	for btn in [_cs_helmet_btn, _cc_helmet_btn]:
		if btn != null:
			(btn as Button).text = txt
			MenuTheme.apply_pill(btn as Button, hidden, accent)


func _toggle_create_camera() -> void:
	AudioDirector.play_ui("ui_click")
	_cc_cam_is_face = not _cc_cam_is_face
	if _stage_3d != null:
		_stage_3d.set_camera_focus("face" if _cc_cam_is_face else "full")
	_refresh_create_camera_btn()


func _refresh_create_camera_btn() -> void:
	if _cc_cam_btn != null:
		_cc_cam_btn.text = Locale.line(Game.lang, "creator_cam_body" if _cc_cam_is_face else "creator_cam_face")


func _on_appearance_changed(appearance: Dictionary) -> void:
	if _active_stage != "char_create":
		return
	Game.my_appearance = CharacterAppearance.sanitize(appearance)
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)
	_refresh_create_gender_buttons()
	_refresh_helmet_buttons()


func _on_camera_focus_requested(mode: String) -> void:
	_cc_cam_is_face = mode == "face"
	if _stage_3d != null:
		_stage_3d.set_camera_focus(mode)
	_refresh_create_camera_btn()


func _on_skill_preview_requested(skill_key: String, skill: Dictionary) -> void:
	if _stage_3d != null:
		_stage_3d.preview_skill(skill_key, skill)


func _confirm_create_character() -> void:
	if _cc_name_edit == null:
		return
	var raw := _cc_name_edit.text.strip_edges()
	var chk := CharacterRosterRules.validate_name(raw)
	if not bool(chk["ok"]):
		if _cc_status_lbl != null:
			_cc_status_lbl.text = Locale.line(Game.lang, "roster_name_short")
		AudioDirector.play_ui("ui_fail")
		return
	# Name, class and nation are permanent forever (only the look changes
	# later). Confirm before the request leaves the client.
	_open_create_confirm_modal(str(chk["name"]))


func _open_create_confirm_modal(hero_name: String) -> void:
	AudioDirector.play_ui("ui_click")
	_create_confirm_pending_name = hero_name
	_refresh_create_confirm_text()
	_create_confirm_modal.visible = true


func _refresh_create_confirm_text() -> void:
	var lang := Game.lang
	_create_confirm_body_lbl.text = Locale.line(lang, "create_confirm_body")
	_create_confirm_summary_lbl.text = "\"%s\" · %s · %s" % [
		_create_confirm_pending_name,
		SkillData.display_name(selected_class),
		Game.nation_name(selected_faction),
	]
	_create_confirm_ok_btn.text = Locale.line(lang, "create_confirm_yes")
	_create_confirm_cancel_btn.text = Locale.line(lang, "roster_create_cancel")


func _do_create_character() -> void:
	_create_confirm_modal.visible = false
	AudioDirector.play_ui("ui_confirm")
	if _cc_status_lbl != null:
		_cc_status_lbl.text = ""
	_awaiting_create_result = true
	_auto_entered_create = false
	Game.request_roster_create(
		_current_roster_host(),
		_create_confirm_pending_name,
		selected_faction,
		selected_class,
		CharacterAppearance.sanitize(Game.my_appearance)
	)


func _build_create_confirm_modal(root: Control) -> void:
	_create_confirm_modal = ColorRect.new()
	_create_confirm_modal.color = Color(0.02, 0.02, 0.04, 0.78)
	_create_confirm_modal.visible = false
	root.add_child(_create_confirm_modal)
	_create_confirm_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_create_confirm_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 240)
	panel.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 22, 18))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := MenuTheme.make_label("", 18, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	title.text = Locale.line(Game.lang, "create_confirm_title")
	box.add_child(title)

	_create_confirm_summary_lbl = MenuTheme.make_label("", 14, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_create_confirm_summary_lbl)

	_create_confirm_body_lbl = MenuTheme.make_label("", 13, Color(1.0, 0.82, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_create_confirm_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_create_confirm_body_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	box.add_child(btns)

	_create_confirm_ok_btn = Button.new()
	_create_confirm_ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_confirm_ok_btn.custom_minimum_size = Vector2(0, 40)
	_create_confirm_ok_btn.add_theme_font_size_override("font_size", 13)
	MenuTheme.apply_cta(_create_confirm_ok_btn, MenuTheme.GOLD)
	_create_confirm_ok_btn.pressed.connect(_do_create_character)
	btns.add_child(_create_confirm_ok_btn)

	_create_confirm_cancel_btn = Button.new()
	_create_confirm_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_confirm_cancel_btn.custom_minimum_size = Vector2(0, 40)
	_create_confirm_cancel_btn.add_theme_font_size_override("font_size", 13)
	MenuTheme.apply_button(_create_confirm_cancel_btn)
	_create_confirm_cancel_btn.pressed.connect(func() -> void: _create_confirm_modal.visible = false)
	btns.add_child(_create_confirm_cancel_btn)


## ============================================================================
## Destination Mode & Launch Actions
## ============================================================================

func _select_mode(mode_id: String, with_sound: bool = true) -> void:
	# Online production flow: the Praça do Castelo is the only entry point.
	if Game.is_strict_online_build():
		mode_id = "castle"
	if with_sound:
		AudioDirector.play_ui("ui_click")
	active_mode = mode_id
	for id in _mode_pills:
		var btn := _mode_pills[id] as Button
		var is_sel := str(id) == mode_id
		btn.button_pressed = is_sel
		var accent := MenuTheme.GOLD
		if str(id) == "tower":
			accent = Color(0.76, 0.56, 1.0)
		elif str(id) == "field":
			accent = Color(0.45, 0.85, 0.65)
		MenuTheme.apply_pill(btn, is_sel, accent)

	var strict_online := Game.is_strict_online_build()
	var locked := strict_online and not Game.has_client_auth()
	var is_war := mode_id == "war"
	var is_tower := mode_id == "tower"
	var is_castle := mode_id == "castle"

	if _dev_actions_row != null:
		_dev_actions_row.visible = (not strict_online) and (is_war or is_tower)
	if _war_host_btn != null:
		_war_host_btn.visible = is_war and not strict_online
	if _tower_host_btn != null:
		_tower_host_btn.visible = is_tower and not strict_online
	if _tower_solo_btn != null:
		_tower_solo_btn.visible = is_tower and not strict_online

	if _enter_world_btn != null:
		_enter_world_btn.visible = not _update_pending
		_enter_world_btn.disabled = locked and (is_war or is_tower or is_castle)
		if is_castle:
			_enter_world_btn.text = Locale.line(Game.lang, "btn_enter_world")
		elif is_tower:
			_enter_world_btn.text = Locale.line(Game.lang, "tower_join")
		elif is_war:
			_enter_world_btn.text = Locale.line(Game.lang, "btn_join_war")
		else:
			_enter_world_btn.text = Locale.line(Game.lang, "btn_view_field")
	if _update_btn != null:
		_update_btn.visible = _update_pending
	if not _update_pending and locked and (is_war or is_tower or is_castle):
		_set_status(Locale.line(Game.lang, "auth_gate_notice"), true)


func _on_enter_world_pressed() -> void:
	# Online production flow: always enter through the Praça do Castelo.
	if Game.is_strict_online_build() or active_mode == "castle":
		_on_castle_pressed()
	elif active_mode == "tower":
		_on_tower_join_pressed()
	elif active_mode == "war":
		_on_join_pressed()
	else:
		_on_preview_pressed()


func _on_map_mode_selected(mode_id: String, launch_now: bool) -> void:
	if _map_overlay != null:
		_map_overlay.visible = false
	if Game.is_strict_online_build():
		# Online flow never launches a mode straight from the map; travel is
		# offered by the map's own paid fast-travel card (TravelRules).
		return
	_select_mode(mode_id, false)
	if not launch_now:
		return
	_on_enter_world_pressed()


func _on_map_travel_requested(zone_id: String) -> void:
	# Paid fast travel: join the unified server, then the world hops to the
	# zone once the pawn spawns. The server charges TravelRules cost there.
	if _map_overlay != null:
		_map_overlay.visible = false
	if Game.is_strict_online_build() and not Game.has_client_auth():
		_set_status(Locale.line(Game.lang, "auth_gate_notice"), true)
		return
	AudioDirector.play_ui("ui_confirm")
	Game.pending_fast_travel_zone = zone_id
	_remember_player()
	Game.castle_preview = false
	_begin_menu_join(false)


func _remember_player() -> void:
	var active_slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id) if not Game.my_char_id.is_empty() else {}
	if not active_slot.is_empty():
		Game.my_name = str(active_slot.get("name", Game.my_name)).strip_edges().substr(0, 16)
	else:
		var typed := _cs_offline_name_edit.text.strip_edges().substr(0, 16) if _cs_offline_name_edit != null else ""
		if not typed.is_empty():
			Game.my_name = typed
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	var bound_nation := CharacterRosterRules.locked_faction(Game.account_roster, Game.my_char_id, false)
	if not bound_nation.is_empty():
		selected_faction = bound_nation
	Game.my_faction = selected_faction
	var bound_cls := CharacterRosterRules.locked_class(Game.account_roster, Game.my_char_id, false)
	if not bound_cls.is_empty():
		selected_class = bound_cls
	Game.my_class = selected_class
	if active_slot.is_empty():
		Game.my_evolutions = ""
	if Game.my_char_id.is_empty() and Game.account_roster.is_empty():
		var created := CharacterRosterRules.create_slot(
			Game.account_roster,
			Game.my_name,
			Game.my_faction,
			Game.my_class,
			Game.my_appearance,
			int(Time.get_unix_time_from_system())
		)
		if bool(created.get("ok", false)):
			Game.account_roster = created["roster"]
			Game.my_char_id = str((created["slot"] as Dictionary)["id"])
			Game.save_local_roster()
	elif not Game.my_char_id.is_empty():
		var idx := CharacterRosterRules.find_index(Game.account_roster, Game.my_char_id)
		if idx >= 0:
			var saved: Dictionary = Game.account_roster[idx]
			Game.my_evolutions = str(saved.get("evolutions", ""))
			Game.my_appearance = CharacterRosterRules.merge_locked_appearance(saved.get("appearance", {}), Game.my_appearance)
			Game.account_roster[idx]["appearance"] = Game.my_appearance
			Game.save_local_roster()


func _on_preview_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_open_war_choice_modal()


func _open_war_choice_modal() -> void:
	if _war_choice_modal != null and is_instance_valid(_war_choice_modal):
		_war_choice_modal.queue_free()
	var overlay := ColorRect.new()
	overlay.name = "WarChoiceModal"
	overlay.color = Color(0.02, 0.03, 0.06, 0.78)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 90
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_war_choice_modal = overlay

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.065, 0.078, 0.125, 0.98), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.85), 14, 2, 24, 20
	))
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var title := MenuTheme.make_label(Locale.line(Game.lang, "war_choice_title"), 20, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(title)

	var desc := MenuTheme.make_label(Locale.line(Game.lang, "war_choice_desc"), 12, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)

	var solo_btn := Button.new()
	solo_btn.custom_minimum_size = Vector2(0, 56)
	solo_btn.text = "%s\n%s" % [Locale.line(Game.lang, "war_choice_solo"), Locale.line(Game.lang, "war_choice_solo_sub")]
	MenuTheme.apply_cta(solo_btn, Color(0.35, 0.82, 0.62))
	solo_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		_close_war_choice_modal()
		Game.castle_preview = true
		_start_preview(false)
	)
	box.add_child(solo_btn)

	var demo_btn := Button.new()
	demo_btn.custom_minimum_size = Vector2(0, 56)
	demo_btn.text = "%s\n%s" % [Locale.line(Game.lang, "war_choice_demo"), Locale.line(Game.lang, "war_choice_demo_sub")]
	MenuTheme.apply_cta(demo_btn, MenuTheme.GOLD)
	demo_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		var host := Game.server_address
		if _war_choice_addr_edit != null and not _war_choice_addr_edit.text.strip_edges().is_empty():
			host = _war_choice_addr_edit.text.strip_edges()
		_close_war_choice_modal()
		_begin_war_demo_join(host)
	)
	box.add_child(demo_btn)

	if not Game.is_strict_online_build():
		var dev_row := HBoxContainer.new()
		dev_row.add_theme_constant_override("separation", 8)
		dev_row.add_child(MenuTheme.make_label("%s:" % Locale.line(Game.lang, "label_server"), 12, MenuTheme.TEXT_MUTED))
		_war_choice_addr_edit = LineEdit.new()
		_war_choice_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_war_choice_addr_edit.text = _current_roster_host()
		MenuTheme.apply_input(_war_choice_addr_edit)
		dev_row.add_child(_war_choice_addr_edit)
		var host_btn := Button.new()
		host_btn.text = Locale.line(Game.lang, "war_choice_host")
		MenuTheme.apply_button(host_btn, Color(0.55, 0.72, 0.98))
		host_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			_close_war_choice_modal()
			_start_server(false, false, false, true)
		)
		dev_row.add_child(host_btn)
		box.add_child(dev_row)
	else:
		_war_choice_addr_edit = null

	var cancel_btn := Button.new()
	cancel_btn.text = Locale.line(Game.lang, "war_choice_cancel")
	cancel_btn.custom_minimum_size = Vector2(0, 34)
	MenuTheme.apply_button(cancel_btn, MenuTheme.TEXT_MUTED)
	cancel_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		_close_war_choice_modal()
	)
	box.add_child(cancel_btn)


func _close_war_choice_modal() -> void:
	if _war_choice_modal != null and is_instance_valid(_war_choice_modal):
		_war_choice_modal.queue_free()
	_war_choice_modal = null
	_war_choice_addr_edit = null


func _begin_war_demo_join(host: String) -> void:
	if Game.is_strict_online_build() and not Game.has_client_auth():
		_set_status(Locale.line(Game.lang, "auth_gate_notice"), true)
		return
	Game.preview = false
	Game.castle_preview = false
	var address := host.strip_edges()
	if address.is_empty():
		address = Game.DEFAULT_SERVER_HOST
	_join_target_host = address
	_tower_auto_scan = false
	_tower_scan_offset = 0
	_join_attempt_id += 1
	var attempt := _join_attempt_id
	Game.show_loading(Locale.line(Game.lang, "loading_connecting"))
	var err := Game.start_war_demo_client(address, Game.WAR_DEMO_PORT)
	if err != OK:
		Game.hide_loading()
		_set_status(Locale.line(Game.lang, "status_no_server"), true)
		return
	join_waiting = true
	_set_status(Locale.line(Game.lang, "status_connecting"), false)
	if not multiplayer.connection_failed.is_connected(_on_menu_failed):
		multiplayer.connection_failed.connect(_on_menu_failed, CONNECT_ONE_SHOT)
	get_tree().create_timer(5.0).timeout.connect(_on_menu_timeout.bind(attempt))


func _on_exit_game_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	get_tree().quit()


func _on_castle_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	Game.castle_preview = false
	_begin_menu_join(false)


func _on_serve_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_start_server(false)


func _on_tower_host_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_start_server(true, _selected_tower_pvp())


func _on_tower_join_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_begin_menu_join(true)


func _on_join_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_begin_menu_join(false)


func _begin_menu_join(tower_mode: bool) -> void:
	if Game.is_strict_online_build() and not Game.has_client_auth():
		_set_status(Locale.line(Game.lang, "auth_gate_notice"), true)
		return
	Game.preview = false
	var address := _current_roster_host()
	_join_target_host = address
	var port := Game.PORT
	_tower_auto_scan = false
	_tower_scan_offset = 0
	if tower_mode:
		port = TowerData.port_for_mode(_selected_tower_pvp())
	_start_menu_connect(address, tower_mode, port)


func _selected_tower_pvp() -> bool:
	return _tower_room_opt != null and _tower_room_opt.get_selected_id() == 1


func _start_menu_connect(address: String, tower_mode: bool, port: int) -> void:
	_join_attempt_id += 1
	var attempt := _join_attempt_id
	Game.show_loading(Locale.line(Game.lang, "loading_connecting"))
	var err := Game.start_tower_client(address, port) if tower_mode else Game.start_client(address, false, port)
	if err != OK:
		_tower_auto_scan = false
		Game.hide_loading()
		_set_status(Locale.line(Game.lang, "status_no_server"), true)
		return
	join_waiting = true
	_set_status(Locale.line(Game.lang, "status_connecting"), false)
	if not multiplayer.connection_failed.is_connected(_on_menu_failed):
		multiplayer.connection_failed.connect(_on_menu_failed, CONNECT_ONE_SHOT)
	get_tree().create_timer(5.0).timeout.connect(_on_menu_timeout.bind(attempt))


func _on_join_accepted() -> void:
	if not join_waiting:
		return
	join_waiting = false
	_tower_auto_scan = false
	Game.set_loading_status(Locale.line(Game.lang, "loading_tower" if Game.tower else "loading_world"))
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _on_join_rejected(reason: String) -> void:
	_tower_auto_scan = false
	join_waiting = false
	Game.pending_fast_travel_zone = ""
	Game.hide_loading()
	if reason.begins_with("update_required"):
		_offer_update(ChangelogData.update_required_server_build(reason))
		return
	var line := Locale.line(Game.lang, reason)
	if line.is_empty():
		line = reason
	_set_status(line, true)
	Game.tower_join_error = ""


func _offer_update(server_build: String = "") -> void:
	_update_pending = true
	Game.tower_join_error = ""
	var msg := Locale.line(Game.lang, "update_required")
	if server_build.is_empty():
		msg += "\n" + Locale.line(Game.lang, "update_builds_unknown") % Game.BUILD_ID
	else:
		msg += "\n" + Locale.line(Game.lang, "update_builds") % [Game.BUILD_ID, server_build]
	_set_status(msg, true)
	_select_mode(active_mode, false)


func _on_update_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	get_tree().quit(Game.UPDATE_EXIT)


func _open_updates_modal() -> void:
	AudioDirector.play_ui("ui_click")
	if _updates_modal != null:
		_updates_modal.open_modal()


func _open_bug_report_modal() -> void:
	AudioDirector.play_ui("ui_click")
	if _bug_report_modal != null:
		_bug_report_modal.open_panel(_current_roster_host())


func _on_lore_top_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if _more_popover != null:
		_more_popover.visible = false
	_open_intro()


func _open_intro() -> void:
	if _intro_overlay != null:
		_intro_overlay.play_intro(true)


func _on_intro_finished(_completed: bool) -> void:
	if not Game.has_confirmed_server_region():
		_set_stage("server_select")
	elif _active_stage == "server_select":
		_set_stage("server_select")
	elif Game.account_roster.is_empty():
		_set_stage("char_create")
	else:
		_set_stage("char_select")
	_mouse_only_focus(self)


func _on_check_updates_requested() -> void:
	if Game.request_check_updates():
		return
	if _updates_modal != null:
		_updates_modal.set_feedback(Locale.line(Game.lang, "updates_need_launcher"), true)


## castle_hub: solo peacetime Castle hub (South Plaza Masters, Comandante quests).
func _start_preview(peacetime_castle: bool = false, castle_hub: bool = false) -> void:
	join_waiting = false
	_tower_auto_scan = false
	Game.close_peer()
	Game.tower = false
	Game.war_demo = false
	Game.preview = true
	Game.is_server = false
	if Game.castle_preview and peacetime_castle:
		Game.mmorpg = true
		Game.my_zone_id = ZoneRules.ZONE_CASTLE
		Game.match_phase = "aguardando"
		Game.peacetime_left = CastleLayout.PEACETIME_DEFAULT_SECONDS
		if Game.gold < 1000:
			Game.gold = 1000
		if int(Game.potions.get("hp5", 0)) == 0:
			Game.potions["hp5"] = 3
			Game.potions["mp5"] = 3
		if Game.eth_spares.is_empty():
			Game.eth_spares.append(EthRelicRules.new_relic(4, "holy"))
		Game.init_solo_castle_war_sandbox()
		Game.wallet_changed.emit()
	elif Game.castle_preview:
		Game.mmorpg = false
		Game.my_zone_id = ZoneRules.ZONE_WAR
		Game.match_phase = "em_jogo"
		if Game.gold < 1000:
			Game.gold = 1000
		if int(Game.potions.get("hp5", 0)) == 0:
			Game.potions["hp5"] = 3
			Game.potions["mp5"] = 3
		if Game.eth_spares.is_empty():
			Game.eth_spares.append(EthRelicRules.new_relic(4, "holy"))
		Game.init_solo_war_castle()
		Game.wallet_changed.emit()
	elif castle_hub:
		Game.mmorpg = true
		Game.my_zone_id = ZoneRules.ZONE_CASTLE
		Game.match_phase = "aguardando"
		Game.peacetime_left = CastleLayout.PEACETIME_DEFAULT_SECONDS
		if Game.gold < 1000:
			Game.gold = 1000
		Game.wallet_changed.emit()
	else:
		Game.mmorpg = false
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _on_tower_pressed() -> void:
	AudioDirector.play_ui("ui_confirm")
	_remember_player()
	_start_tower()


func _start_tower() -> void:
	join_waiting = false
	_tower_auto_scan = false
	Game.close_peer()
	Game.begin_tower()
	if not OS.has_feature("template"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--tower-level="):
				var parsed := int(arg.substr(14))
				if parsed >= 1:
					Game.tower_level = parsed
			elif arg.begins_with("--tower-floor="):
				var parsed_f := int(arg.substr(14))
				if parsed_f >= 1:
					Game.tower_floor = parsed_f
			elif arg.begins_with("--eth-preview=") and not Game.autotest:
				_apply_eth_preview_arg(arg.substr(14))
			elif arg == "--tower-pvp":
				Game.tower_pvp = true
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	get_tree().call_deferred("change_scene_to_file", "res://scenes/world.tscn")


func _apply_eth_preview_arg(spec_text: String) -> void:
	var parts := spec_text.split(":")
	var refine := clampi(int(parts[0]) if parts.size() >= 1 else 7, 0, EthRelicRules.MAX_REFINE)
	var elem := parts[1].strip_edges().to_lower() if parts.size() >= 2 else "ether"
	Game.eth_equipped = EthRelicRules.sanitize_relic({"refine": refine, "element": elem})
	Game.eth_shards = maxi(Game.eth_shards, 25)
	Game.gold = maxi(Game.gold, 300)


## ============================================================================
## Localization & Ranking
## ============================================================================

func _select_lang(code: String) -> void:
	AudioDirector.play_ui("ui_click")
	Game.update_settings({"lang": Locale.normalize(code)}, true)
	_apply_language()


func _refresh_server_chip() -> void:
	if _server_chip_btn == null:
		return
	var entry := ServerRegionRules.get_region(Game.server_region)
	var rname := Locale.line(Game.lang, str(entry["name_key"]))
	_server_chip_btn.text = "● %s" % rname
	_server_chip_btn.tooltip_text = Locale.line(Game.lang, "server_select_change")


func _apply_language() -> void:
	var lang := Game.lang
	for key in _lang_buttons:
		MenuTheme.apply_pill(_lang_buttons[key] as Button, str(key) == lang, MenuTheme.GOLD)
	_refresh_server_chip()
	if _auth_badge_lbl != null:
		_auth_badge_lbl.text = "● " + Locale.line(lang, "auth_badge_active")
	if _map_top_btn != null:
		_map_top_btn.text = Locale.line(lang, "tab_map_short")
	if _rank_top_btn != null:
		_rank_top_btn.text = Locale.line(lang, "tab_rank_short")
	if _lore_top_btn != null:
		_lore_top_btn.text = Locale.line(lang, "intro_chronicle_btn")
	if _updates_top_btn != null:
		var has_new := Game.remote_update_available or ChangelogData.is_newer_build(Game.BUILD_ID, Game.remote_build_id)
		if has_new and not Game.remote_build_id.is_empty():
			_updates_top_btn.text = Locale.line(lang, "btn_updates_top_new") % Game.remote_build_id
			MenuTheme.apply_cta(_updates_top_btn, MenuTheme.GOLD)
		else:
			_updates_top_btn.text = Locale.line(lang, "btn_updates_top") % Game.BUILD_ID
			MenuTheme.apply_button(_updates_top_btn, MenuTheme.GOLD, 8, 10, 4)
	if _bug_top_btn != null:
		_bug_top_btn.text = Locale.line(lang, "bug_top_btn")
		MenuTheme.apply_button(_bug_top_btn, MenuTheme.GOLD, 8, 10, 4)
	if _exit_top_btn != null:
		_exit_top_btn.text = Locale.line(lang, "esc_exit")
		MenuTheme.apply_button(_exit_top_btn, MenuTheme.DANGER, 8, 10, 4)

	if _server_select != null:
		_server_select.set_language(lang)
	if _updates_modal != null:
		_updates_modal.set_language(lang)
	if _bug_report_modal != null:
		_bug_report_modal.refresh()
	if _create_confirm_modal != null and _create_confirm_modal.visible:
		_refresh_create_confirm_text()
	if _stage_3d != null:
		_stage_3d.set_language(lang)
	if _skill_cards != null:
		_skill_cards.set_language(lang)
	if _cs_skill_strip != null:
		_cs_skill_strip.set_language(lang)
	if _cc_skill_strip != null:
		_cc_skill_strip.set_language(lang)
	if _character_creator != null:
		_character_creator.set_language(lang)
	if _view_map != null:
		_view_map.set_language(lang)

	# Character Select labels
	if _cs_full_skills_btn != null:
		_cs_full_skills_btn.text = Locale.line(lang, "btn_full_skills")
	if _cs_pose_btn != null:
		_cs_pose_btn.text = Locale.line(lang, "stage_replay")
	if _mode_pills.has("castle"):
		(_mode_pills["castle"] as Button).text = Locale.line(lang, "mode_castle")
	if _mode_pills.has("tower"):
		(_mode_pills["tower"] as Button).text = Locale.line(lang, "title")
	if _mode_pills.has("field"):
		(_mode_pills["field"] as Button).text = Locale.line(lang, "mode_field")
	if _mode_pills.has("war"):
		(_mode_pills["war"] as Button).text = Locale.line(lang, "mode_war")
	if _war_host_btn != null:
		_war_host_btn.text = Locale.line(lang, "btn_host_war")
	if _tower_host_btn != null:
		_tower_host_btn.text = Locale.line(lang, "tower_host")
	if _tower_solo_btn != null:
		_tower_solo_btn.text = Locale.line(lang, "btn_tower_solo")
	if _update_btn != null:
		_update_btn.text = Locale.line(lang, "btn_update")

	# New Hero Creation labels
	if _cc_hdr_lbl != null:
		_cc_hdr_lbl.text = Locale.line(lang, "new_hero_title")
	if _cc_faction_hdr != null:
		_cc_faction_hdr.text = Locale.line(lang, "label_nation").to_upper()
	if _cc_gender_hdr != null:
		_cc_gender_hdr.text = Locale.line(lang, "creator_gender").to_upper()
	if _cc_class_hdr != null:
		_cc_class_hdr.text = Locale.line(lang, "label_class").to_upper()
	for code in _cc_class_cards:
		var info: Dictionary = _cc_class_cards[code]
		(info["role"] as Label).text = Locale.line(lang, "class_role_" + str(code))
	if _cc_tab_overview != null:
		_cc_tab_overview.text = Locale.line(lang, "tab_overview")
	if _cc_tab_appearance != null:
		_cc_tab_appearance.text = Locale.line(lang, "tab_appearance")
	if _cc_name_edit != null:
		_cc_name_edit.placeholder_text = Locale.line(lang, "new_hero_name_placeholder")
	if _cc_create_btn != null:
		_cc_create_btn.text = Locale.line(lang, "btn_create_hero")

	# Overlay labels
	if _map_back_btn != null:
		_map_back_btn.text = "← " + Locale.line(lang, "btn_back")
	if _rank_back_btn != null:
		_rank_back_btn.text = Locale.line(lang, "updates_close")
	if _skills_close_btn != null:
		_skills_close_btn.text = Locale.line(lang, "updates_close")
	if _rank_title_label != null:
		_rank_title_label.text = Locale.line(lang, "rank_title")

	_refresh_create_gender_buttons()
	_refresh_create_camera_btn()
	_refresh_helmet_buttons()
	_select_mode(active_mode, false)
	_refresh_char_select_ui()
	_refresh_create_overview()
	_refresh_rank()


func _refresh_rank() -> void:
	if _rank_rows == null:
		return
	for child in _rank_rows.get_children():
		child.queue_free()
	var entries := TowerRank.sorted_entries(Game.tower_records)
	if entries.is_empty():
		var empty_box := PanelContainer.new()
		empty_box.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, MenuTheme.BORDER_SUBTLE, 10, 1, 16, 28))
		var empty_lbl := MenuTheme.make_label(Locale.line(Game.lang, "rank_empty"), 15, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		empty_box.add_child(empty_lbl)
		_rank_rows.add_child(empty_box)
		return
	var floor_short := Locale.line(Game.lang, "rank_floor_short")
	for idx in entries.size():
		var entry: Dictionary = entries[idx]
		var is_top := idx == 0
		var is_perfect := bool(entry.get("perfect_party", false))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
			Color(0.12, 0.10, 0.06, 0.92) if is_top else MenuTheme.PANEL_INNER,
			MenuTheme.GOLD if is_top else MenuTheme.BORDER_SUBTLE,
			10,
			1,
			14,
			10
		))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var pos_lbl := MenuTheme.make_label("#%d" % (idx + 1), 16, MenuTheme.GOLD_BRIGHT if is_top else MenuTheme.TEXT_MUTED)
		pos_lbl.custom_minimum_size = Vector2(40, 0)
		row.add_child(pos_lbl)
		var cls_code := str(entry.get("class", "paladin"))
		var emblem := MenuIcons.ClassEmblem.new(cls_code, 30.0)
		emblem.accent = MenuIcons.skill_accent(cls_code, {})
		row.add_child(emblem)
		var name_lbl := MenuTheme.make_label("%s  ·  %s" % [str(entry.get("name", "?")), SkillData.display_name(cls_code)], 15, MenuTheme.TEXT_PRIMARY)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		var badge := "★ " if is_perfect else ""
		if bool(entry.get("pvp", false)):
			badge = Locale.line(Game.lang, "rank_pvp_badge") + " " + badge
		var stat_lbl := MenuTheme.make_label(
			"%s%s %d  (%d/%d)" % [badge, floor_short, int(entry.get("floor", 1)), int(entry.get("party_size", 1)), TowerData.MAX_PLAYERS],
			14,
			MenuTheme.GOLD_BRIGHT if is_perfect else Color(0.72, 0.84, 1.0)
		)
		row.add_child(stat_lbl)
		card.add_child(row)
		_rank_rows.add_child(card)


## ============================================================================
## Roster Sync, Delete Modal & Connection Callbacks
## ============================================================================

func _current_roster_host() -> String:
	return Game.server_address if not Game.server_address.is_empty() else Game.DEFAULT_SERVER_HOST


func _sync_online_roster() -> void:
	if join_waiting:
		return
	Game.request_roster_sync(_current_roster_host())


func _build_delete_modal(root: Control) -> void:
	_delete_modal = ColorRect.new()
	_delete_modal.color = Color(0.02, 0.02, 0.04, 0.78)
	_delete_modal.visible = false
	root.add_child(_delete_modal)
	_delete_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_delete_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 210)
	panel.add_theme_stylebox_override("panel", MenuTheme.floating_card_box(MenuTheme.PANEL_BG, Color(0.85, 0.28, 0.28, 0.9), 14, 22, 18))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	_delete_title_lbl = MenuTheme.make_label("", 18, Color(1.0, 0.45, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_delete_title_lbl)

	_delete_prompt_lbl = MenuTheme.make_label("", 13, MenuTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	_delete_prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_delete_prompt_lbl)

	_delete_confirm_edit = LineEdit.new()
	_delete_confirm_edit.max_length = CharacterRosterRules.MAX_NAME_LEN
	_delete_confirm_edit.custom_minimum_size = Vector2(0, 36)
	MenuTheme.apply_input(_delete_confirm_edit)
	_delete_confirm_edit.text_changed.connect(_on_delete_text_changed)
	box.add_child(_delete_confirm_edit)

	_delete_err_lbl = MenuTheme.make_label("", 12, Color(1.0, 0.45, 0.42), HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_delete_err_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(btns)

	_delete_ok_btn = Button.new()
	_delete_ok_btn.custom_minimum_size = Vector2(165, 36)
	_delete_ok_btn.disabled = true
	_delete_ok_btn.pressed.connect(_confirm_delete_character)
	MenuTheme.apply_button(_delete_ok_btn, MenuTheme.DANGER, 8, 12, 6)
	btns.add_child(_delete_ok_btn)

	_delete_cancel_btn = Button.new()
	_delete_cancel_btn.custom_minimum_size = Vector2(110, 36)
	_delete_cancel_btn.pressed.connect(func() -> void: _delete_modal.visible = false)
	MenuTheme.apply_button(_delete_cancel_btn)
	btns.add_child(_delete_cancel_btn)


func _open_delete_modal() -> void:
	var slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
	if slot.is_empty():
		return
	AudioDirector.play_ui("ui_click")
	_delete_target_id = str(slot["id"])
	_delete_target_name = str(slot["name"])
	_delete_confirm_edit.text = ""
	_delete_err_lbl.text = ""
	_delete_ok_btn.disabled = true
	_refresh_delete_modal_text()
	_delete_modal.visible = true
	_delete_confirm_edit.grab_focus()


func _refresh_delete_modal_text() -> void:
	var lang := Game.lang
	_delete_title_lbl.text = Locale.line(lang, "roster_delete_title")
	_delete_prompt_lbl.text = Locale.line(lang, "roster_delete_prompt") % ("\"%s\"" % _delete_target_name)
	_delete_ok_btn.text = Locale.line(lang, "roster_delete_confirm")
	_delete_cancel_btn.text = Locale.line(lang, "roster_create_cancel")


func _on_delete_text_changed(new_text: String) -> void:
	var matched := new_text.strip_edges() == _delete_target_name
	_delete_ok_btn.disabled = not matched
	_delete_err_lbl.text = "" if (new_text.is_empty() or matched) else Locale.line(Game.lang, "roster_delete_mismatch")


func _confirm_delete_character() -> void:
	if _delete_confirm_edit.text.strip_edges() != _delete_target_name:
		_delete_err_lbl.text = Locale.line(Game.lang, "roster_delete_mismatch")
		return
	AudioDirector.play_ui("ui_confirm")
	_delete_modal.visible = false
	Game.request_roster_delete(_current_roster_host(), _delete_target_id, _delete_confirm_edit.text.strip_edges())


func _on_roster_changed() -> void:
	if _awaiting_create_result and not Game.account_roster.is_empty():
		_awaiting_create_result = false
		_set_stage("char_select")
		return
	if _active_stage == "char_create" and _auto_entered_create and not Game.account_roster.is_empty():
		var typed := _cc_name_edit.text.strip_edges() if _cc_name_edit != null else ""
		if typed.is_empty():
			_auto_entered_create = false
			_set_stage("char_select")
			return
	if _active_stage == "char_select":
		if Game.account_roster.is_empty():
			_auto_entered_create = true
			_set_stage("char_create")
		else:
			_sync_selected_slot_state()
			_refresh_char_select_ui()
	elif _active_stage == "char_create" and _cc_back_btn != null:
		_cc_back_btn.visible = not Game.account_roster.is_empty()


func _on_roster_feedback(err_code: String) -> void:
	_awaiting_create_result = false
	var key := ""
	if err_code == "roster_full":
		key = "roster_full_notice"
	elif err_code == "name_too_short" or err_code == "name_invalid":
		key = "roster_name_short"
	elif err_code == "name_duplicate" or err_code == "name_taken":
		key = "roster_name_dup"
	elif err_code == "name_mismatch":
		key = "roster_delete_mismatch"
	var msg := Locale.line(Game.lang, key) if not key.is_empty() else err_code
	if _active_stage == "char_create" and _cc_status_lbl != null:
		_cc_status_lbl.text = msg
		AudioDirector.play_ui("ui_fail")
	else:
		_set_status(msg, true)


func _on_menu_failed() -> void:
	if _tower_auto_scan:
		_tower_scan_offset += 1
		if _tower_scan_offset < Game.TOWER_PORT_COUNT:
			_start_menu_connect(_join_target_host, true, Game.TOWER_PORT_START + _tower_scan_offset)
			return
		_tower_auto_scan = false
	_stop_join(Locale.line(Game.lang, "status_no_server"))


func _on_menu_timeout(attempt: int = -1) -> void:
	if not join_waiting or (attempt >= 0 and attempt != _join_attempt_id):
		return
	if _tower_auto_scan:
		_tower_scan_offset += 1
		if _tower_scan_offset < Game.TOWER_PORT_COUNT:
			_start_menu_connect(_join_target_host, true, Game.TOWER_PORT_START + _tower_scan_offset)
			return
		_tower_auto_scan = false
	if Game.is_client_connected():
		join_waiting = false
		Game.close_peer()
		Game.hide_loading()
		_offer_update()
		return
	_stop_join(Locale.line(Game.lang, "status_no_server"))


func _stop_join(message: String) -> void:
	join_waiting = false
	_tower_auto_scan = false
	Game.pending_fast_travel_zone = ""
	Game.close_peer()
	Game.hide_loading()
	_set_status(message, true)


func _set_status(message: String, is_error: bool = true) -> void:
	if is_error and not message.is_empty():
		AudioDirector.play_ui("ui_fail")
	if _status_label != null:
		_status_label.text = message
		_status_label.add_theme_color_override("font_color", MenuTheme.DANGER if is_error else MenuTheme.GOLD)


func _exit_tree() -> void:
	if Game.tower_rank_changed.is_connected(_refresh_rank):
		Game.tower_rank_changed.disconnect(_refresh_rank)
	if Game.join_accepted.is_connected(_on_join_accepted):
		Game.join_accepted.disconnect(_on_join_accepted)
	if Game.join_rejected.is_connected(_on_join_rejected):
		Game.join_rejected.disconnect(_on_join_rejected)
	if Game.roster_changed.is_connected(_on_roster_changed):
		Game.roster_changed.disconnect(_on_roster_changed)
	if Game.roster_feedback.is_connected(_on_roster_feedback):
		Game.roster_feedback.disconnect(_on_roster_feedback)
