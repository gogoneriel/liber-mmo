extends Node
## Entry scene: Dark Arcane Fantasy Hub featuring a live 3D character selection
## turntable, interactive skill & evolution showcase, illustrated Magnolia
## continent map, Tower leaderboard, and contextual Play bar.
## Headless / CLI modes stay identical before any UI is built:
##   godot --headless -- --server            -> server, no window
##   godot --headless -- --client --autotest -> selftest client
##   godot -- --tower                        -> solo Torre Infinita
##   godot -- --preview                      -> solo battlefield view
## Client args: --address=, --faction=, --name= (16-char cut), --class=,
## --scenario=, --expect-players=, --lang=. Server args: --match-seconds=N.

var selected_faction := "aethor"
var selected_class := "paladin"
var active_tab := "hero"
var active_mode := "castle"
var join_waiting := false

var _backdrop: MenuTheme.EtherBackdrop
var _name_edit: LineEdit
var _address_edit: LineEdit
var _status_label: Label
var _tab_buttons := {}
var _lang_buttons := {}
var _nation_buttons := {}
var _class_cards := {}
var _mode_cards := {}

var _view_hero: Control
var _view_map: MenuMagnoliaMap
var _view_rank: Control
var _stage_3d: MenuCharacterStage
var _skill_cards: MenuSkillCards
var _character_creator: MenuCharacterCreator
var _right_mode := "skills"
var _right_tab_skills: Button
var _right_tab_creator: Button
var _rank_title_label: Label
var _rank_rows: VBoxContainer

var _lbl_nation_hdr: Label
var _lbl_class_hdr: Label
var _lbl_name_hdr: Label
var _lbl_server_hdr: Label
var _lbl_tower_room_hdr: Label
var _auth_badge_lbl: Label
var _mode_actions_host: HBoxContainer
var _war_join_btn: Button
var _war_host_btn: Button
var _tower_solo_btn: Button
var _tower_join_btn: Button
var _tower_host_btn: Button
var _tower_room_box: HBoxContainer
var _tower_room_opt: OptionButton
var _field_launch_btn: Button
var _field_desc_lbl: Label
var _castle_launch_btn: Button
var _update_btn: Button
var _updates_top_btn: Button
var _bug_top_btn: Button
var _lore_top_btn: Button
var _war_choice_modal: Control
var _war_choice_addr_edit: LineEdit
var _exit_top_btn: Button
var _updates_modal: UpdatesModalUI
var _bug_report_modal: BugReportUI
var _intro_overlay: IntroCinematicUI
var _replay_intro_flag := false
var _update_pending := false
var _server_box: HBoxContainer
var _join_attempt_id := 0
var _tower_auto_scan := false
var _tower_scan_offset := 0
var _join_target_host := ""
## 6-character account roster strip & modals
var _roster_bar_panel: PanelContainer
var _roster_title_lbl: Label
var _roster_slots_row: HBoxContainer
var _roster_new_btn: Button
var _roster_del_btn: Button
var _roster_create_bar: HBoxContainer
var _roster_create_name: LineEdit
var _roster_create_ok: Button
var _roster_create_cancel: Button
var _roster_creating := false
var _delete_modal: Control
var _delete_title_lbl: Label
var _delete_prompt_lbl: Label
var _delete_confirm_edit: LineEdit
var _delete_err_lbl: Label
var _delete_ok_btn: Button
var _delete_cancel_btn: Button
var _delete_target_id := ""
var _delete_target_name := ""


func _ready() -> void:
	# Play captures the cursor for camera look. Coming back must show it,
	# including when the button-up was eaten by the HUD before the scene swap.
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
			# Scenario rows start with ETH Shards because the ultimate spends one.
			Game.eth_shards = clampi(int(arg.substr(9)), 0, EthRelicRules.SHARDS_CAP)
	# Hunting zones stay closed unless a dev/test process opts in.
	ZoneRules.hunt_enabled = "--hunt-zones" in args
	_replay_intro_flag = "--replay-intro" in args
	if "--server" in args:
		_start_server("--tower" in args, "--tower-pvp" in args, "--mmorpg" in args, "--war-demo" in args)
		return
	if "--preview" in args and not Game.is_strict_online_build():
		Game.castle_preview = not ("--field" in args)
		_start_preview("--castle" in args)
		return
	# A finished visit or rejected join returns here; CLI auto-start must not loop.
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


func _build_menu() -> void:
	Game.hide_loading()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	_backdrop = MenuTheme.EtherBackdrop.new()
	_backdrop.set_nation_color(Game.nation_color(selected_faction))
	root.add_child(_backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	root.add_child(margin)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(shell)

	_build_top_bar(shell)
	_build_roster_bar(shell)

	# Central stacked view host (Hero 3D / Magnolia Map / Tower Ranking)
	var content_host := Control.new()
	content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(content_host)

	_build_hero_view(content_host)
	_build_map_view(content_host)
	_build_rank_view(content_host)

	_build_play_bar(shell)
	_build_delete_modal(root)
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
		_set_status(Locale.line(Game.lang, Game.tower_join_error))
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
	_refresh_roster_bar()
	_select_faction(selected_faction, false)
	_select_class(selected_class, false)
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)
	_set_right_mode("skills", false)
	_switch_tab("hero", false)
	_select_mode("castle" if Game.is_strict_online_build() else "war", false)
	if not Game.last_disconnect_error.is_empty():
		_set_status(Game.last_disconnect_error, true)
		Game.last_disconnect_error = ""
	_mouse_only_focus(self)
	var should_play_intro := DisplayServer.get_name() != "headless" and not Game.autotest and (_replay_intro_flag or not Game.has_seen_intro())
	if should_play_intro:
		_replay_intro_flag = false
		_open_intro()
	else:
		AudioDirector.open_menu()
	if not Game.autotest and (Game.has_client_auth() or Game.is_strict_online_build()):
		call_deferred("_sync_online_roster")


## Tab is the battle target key. Buttons stay clickable and never take it.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and (key.keycode == KEY_TAB or key.keycode == KEY_BACKTAB or key.physical_keycode == KEY_TAB):
		get_viewport().set_input_as_handled()


func _mouse_only_focus(node: Node) -> void:
	if node is Control and not (node is LineEdit) and not (node is TextEdit):
		(node as Control).focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_mouse_only_focus(child)


func _build_top_bar(parent: VBoxContainer) -> void:
	var bar_panel := PanelContainer.new()
	bar_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 12, 1, 14, 8))
	parent.add_child(bar_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_panel.add_child(row)

	# Brand crest
	var brand_logo := MenuTheme.make_logo(40)
	brand_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(brand_logo)
	var brand_col := VBoxContainer.new()
	brand_col.add_theme_constant_override("separation", 0)
	var title := MenuTheme.make_label("LIBERETHER MMO", 20, MenuTheme.GOLD_BRIGHT)
	var sub := MenuTheme.make_label("NETHERIEL · -1500", 10, MenuTheme.TEXT_MUTED)
	brand_col.add_child(title)
	brand_col.add_child(sub)
	row.add_child(brand_col)

	var vsep := ColorRect.new()
	vsep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25)
	vsep.custom_minimum_size = Vector2(1, 32)
	row.add_child(vsep)

	# Navigation tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tab_id in ["hero", "map", "rank"]:
		var btn := Button.new()
		btn.add_theme_font_size_override("font_size", 13)
		btn.custom_minimum_size = Vector2(148, 36)
		btn.pressed.connect(_switch_tab.bind(tab_id, true))
		tabs.add_child(btn)
		_tab_buttons[tab_id] = btn
	row.add_child(tabs)

	# Player name input
	var name_box := HBoxContainer.new()
	name_box.add_theme_constant_override("separation", 6)
	_lbl_name_hdr = MenuTheme.make_label("Nome", 12, MenuTheme.TEXT_MUTED)
	name_box.add_child(_lbl_name_hdr)
	_name_edit = LineEdit.new()
	var initial_name := Game.my_name
	if not Game.my_char_id.is_empty():
		var active_slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
		if not active_slot.is_empty():
			initial_name = str(active_slot.get("name", initial_name))
	if initial_name.is_empty():
		initial_name = Game.auth_display_name if Game.has_client_auth() else "Ralph"
	_name_edit.text = initial_name
	_name_edit.max_length = 16
	_name_edit.editable = not (Game.is_strict_online_build() or Game.has_client_auth())
	_name_edit.custom_minimum_size = Vector2(138, 34)
	MenuTheme.apply_input(_name_edit)
	name_box.add_child(_name_edit)
	if Game.has_client_auth():
		_auth_badge_lbl = MenuTheme.make_label("", 11, Color(0.45, 0.92, 0.58))
		name_box.add_child(_auth_badge_lbl)
	row.add_child(name_box)

	# Updates & Community Patch Notes button (always accessible)
	_updates_top_btn = Button.new()
	_updates_top_btn.custom_minimum_size = Vector2(146, 32)
	_updates_top_btn.add_theme_font_size_override("font_size", 11)
	_updates_top_btn.pressed.connect(_open_updates_modal)
	row.add_child(_updates_top_btn)

	# Early-stage Bug Report button (works right from Character Select)
	_bug_top_btn = Button.new()
	_bug_top_btn.custom_minimum_size = Vector2(114, 32)
	_bug_top_btn.add_theme_font_size_override("font_size", 11)
	_bug_top_btn.pressed.connect(_open_bug_report_modal)
	row.add_child(_bug_top_btn)

	# Magnolia Chronicle (Lore Book & Intro replay) button
	_lore_top_btn = Button.new()
	_lore_top_btn.custom_minimum_size = Vector2(96, 32)
	_lore_top_btn.add_theme_font_size_override("font_size", 11)
	_lore_top_btn.pressed.connect(_on_lore_top_pressed)
	row.add_child(_lore_top_btn)

	# Language pills (5 languages)
	var langs := HBoxContainer.new()
	langs.add_theme_constant_override("separation", 4)
	for code in Locale.CODES:
		var lbtn := Button.new()
		lbtn.text = Locale.short_name(code)
		lbtn.tooltip_text = Locale.name(code)
		lbtn.custom_minimum_size = Vector2(34, 30)
		lbtn.add_theme_font_size_override("font_size", 11)
		lbtn.pressed.connect(_select_lang.bind(code))
		langs.add_child(lbtn)
		_lang_buttons[code] = lbtn
	row.add_child(langs)

	# Exit Game button (always available from Main Menu)
	_exit_top_btn = Button.new()
	_exit_top_btn.custom_minimum_size = Vector2(72, 32)
	_exit_top_btn.add_theme_font_size_override("font_size", 11)
	_exit_top_btn.pressed.connect(_on_exit_game_pressed)
	row.add_child(_exit_top_btn)


func _build_hero_view(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 12)
	parent.add_child(split)
	_view_hero = split

	# LEFT COLUMN: Nation crests + 6 Class selector cards
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(300, 0)
	left_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 14, 1, 12, 10))
	split.add_child(left_panel)

	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_box)

	_lbl_nation_hdr = MenuTheme.make_label("Nação", 13, MenuTheme.GOLD)
	left_box.add_child(_lbl_nation_hdr)

	var nations_row := HBoxContainer.new()
	nations_row.add_theme_constant_override("separation", 6)
	for code in ["drakhar", "aethor", "uni"]:
		var col := Game.nation_color(code)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.toggle_mode = true
		btn.pressed.connect(_select_faction.bind(code, true))
		var inner := HBoxContainer.new()
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 5)
		inner.add_child(MenuIcons.NationCrest.new(code, col, 22.0))
		var nlbl := MenuTheme.make_label(Game.nation_name(code), 12, col.lerp(Color.WHITE, 0.45))
		inner.add_child(nlbl)
		btn.add_child(inner)
		nations_row.add_child(btn)
		_nation_buttons[code] = btn
	left_box.add_child(nations_row)

	var div := ColorRect.new()
	div.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.22)
	div.custom_minimum_size = Vector2(0, 1)
	left_box.add_child(div)

	_lbl_class_hdr = MenuTheme.make_label("Classe", 13, MenuTheme.GOLD)
	left_box.add_child(_lbl_class_hdr)

	var class_scroll := ScrollContainer.new()
	class_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	class_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_box.add_child(class_scroll)

	var class_list := VBoxContainer.new()
	class_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	class_list.add_theme_constant_override("separation", 6)
	class_scroll.add_child(class_list)

	for code in SkillData.CLASSES:
		var card := _build_class_card(code)
		class_list.add_child(card)

	# CENTER COLUMN: Live 3D Character Turntable Stage
	_stage_3d = MenuCharacterStage.new()
	_stage_3d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_3d.size_flags_stretch_ratio = 1.25
	_stage_3d.helmet_toggled.connect(_on_stage_helmet_toggled)
	_stage_3d.gender_toggled.connect(_on_stage_gender_toggled)
	split.add_child(_stage_3d)

	# RIGHT COLUMN: Segmented switcher between Skills & Character Creator
	var right_col := VBoxContainer.new()
	right_col.custom_minimum_size = Vector2(410, 0)
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.05
	right_col.add_theme_constant_override("separation", 8)
	split.add_child(right_col)

	var right_tabs := HBoxContainer.new()
	right_tabs.add_theme_constant_override("separation", 6)
	_right_tab_skills = Button.new()
	_right_tab_skills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_tab_skills.custom_minimum_size = Vector2(0, 34)
	_right_tab_skills.add_theme_font_size_override("font_size", 12)
	_right_tab_skills.pressed.connect(_set_right_mode.bind("skills", true))
	right_tabs.add_child(_right_tab_skills)

	_right_tab_creator = Button.new()
	_right_tab_creator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_tab_creator.custom_minimum_size = Vector2(0, 34)
	_right_tab_creator.add_theme_font_size_override("font_size", 12)
	_right_tab_creator.pressed.connect(_set_right_mode.bind("creator", true))
	right_tabs.add_child(_right_tab_creator)
	right_col.add_child(right_tabs)

	_skill_cards = MenuSkillCards.new()
	_skill_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skill_cards.skill_preview_requested.connect(_on_skill_preview_requested)
	right_col.add_child(_skill_cards)

	_character_creator = MenuCharacterCreator.new()
	_character_creator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_creator.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_character_creator.visible = false
	_character_creator.appearance_changed.connect(_on_appearance_changed)
	_character_creator.camera_focus_requested.connect(_on_camera_focus_requested)
	right_col.add_child(_character_creator)


func _build_class_card(code: String) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 62)
	btn.toggle_mode = true
	btn.pressed.connect(_select_class.bind(code, true))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 5)
	pad.add_theme_constant_override("margin_bottom", 5)
	btn.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 9)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(row)

	var emblem := MenuIcons.ClassEmblem.new(code, 42.0)
	emblem.accent = MenuIcons.skill_accent(code, {})
	row.add_child(emblem)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)

	var title_lbl := MenuTheme.make_label(SkillData.display_name(code), 14, MenuTheme.TEXT_PRIMARY)
	col.add_child(title_lbl)

	var role_lbl := MenuTheme.make_label("", 10, MenuTheme.TEXT_MUTED)
	col.add_child(role_lbl)

	# Compact HP & MP bars
	var bars := HBoxContainer.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_theme_constant_override("separation", 8)
	var hp := ClassData.max_hp(code)
	var mp := ClassData.max_mp(code)
	bars.add_child(_mini_stat_bar("HP %d" % hp, float(hp) / 130.0, MenuTheme.HP_RED))
	bars.add_child(_mini_stat_bar("MP %d" % mp, float(mp) / 150.0, MenuTheme.MP_BLUE))
	col.add_child(bars)

	_class_cards[code] = {
		"btn": btn,
		"emblem": emblem,
		"title": title_lbl,
		"role": role_lbl,
	}
	return btn


func _mini_stat_bar(text: String, ratio: float, color: Color) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	var lbl := MenuTheme.make_label(text, 9, color.lerp(Color.WHITE, 0.45))
	box.add_child(lbl)
	var track := ColorRect.new()
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.color = Color(0.05, 0.06, 0.09, 0.9)
	track.custom_minimum_size = Vector2(0, 4)
	var fill := ColorRect.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.color = color
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(ratio, 0.1, 1.0)
	track.add_child(fill)
	box.add_child(track)
	return box


func _build_map_view(parent: Control) -> void:
	_view_map = MenuMagnoliaMap.new()
	_view_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_map.visible = false
	_view_map.nation_selected.connect(func(code: String) -> void:
		_select_faction(code, false)
	)
	_view_map.mode_selected.connect(_on_map_mode_selected)
	parent.add_child(_view_map)


func _build_rank_view(parent: Control) -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.visible = false
	parent.add_child(center)
	_view_rank = center

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 470)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 1, 22, 18))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	_rank_title_label = MenuTheme.make_label("", 22, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_rank_title_label)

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


func _build_play_bar(parent: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_ELEVATED, MenuTheme.GOLD_DIM, 14, 1, 14, 10))
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(row)

	# Mode selector cards (strict online builds hide offline Solo Field)
	var modes_row := HBoxContainer.new()
	modes_row.add_theme_constant_override("separation", 8)
	# Online builds: Praça (hub), Campo Solo (offline training), Torre.
	var visible_modes := ["castle", "field", "tower"] if Game.is_strict_online_build() else ["war", "tower", "field", "castle"]
	for mode_id in visible_modes:
		var mbtn := Button.new()
		mbtn.custom_minimum_size = Vector2(148, 54)
		mbtn.toggle_mode = true
		mbtn.pressed.connect(_select_mode.bind(mode_id, true))
		var pad := MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override("margin_left", 10)
		pad.add_theme_constant_override("margin_right", 8)
		pad.add_theme_constant_override("margin_top", 6)
		pad.add_theme_constant_override("margin_bottom", 6)
		mbtn.add_child(pad)
		var mrow := HBoxContainer.new()
		mrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mrow.add_theme_constant_override("separation", 8)
		mrow.alignment = BoxContainer.ALIGNMENT_CENTER
		var accent := MenuTheme.GOLD
		if mode_id == "tower":
			accent = Color(0.76, 0.56, 1.0)
		elif mode_id == "field":
			accent = Color(0.45, 0.85, 0.65)
		elif mode_id == "castle":
			accent = Color(0.82, 0.64, 0.38)
		mrow.add_child(MenuIcons.ModeEmblem.new(mode_id, accent, 26.0))
		var mtxt := VBoxContainer.new()
		mtxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mtxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mtxt.add_theme_constant_override("separation", 1)
		var mtitle := MenuTheme.make_label("", 13, MenuTheme.TEXT_PRIMARY)
		var msub := MenuTheme.make_label("", 10, MenuTheme.TEXT_MUTED)
		mtxt.add_child(mtitle)
		mtxt.add_child(msub)
		mrow.add_child(mtxt)
		pad.add_child(mrow)
		modes_row.add_child(mbtn)
		_mode_cards[mode_id] = {"btn": mbtn, "title": mtitle, "sub": msub, "accent": accent}
	row.add_child(modes_row)

	var vsep := ColorRect.new()
	vsep.color = Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25)
	vsep.custom_minimum_size = Vector2(1, 44)
	row.add_child(vsep)

	# Contextual action strip + status label
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 4)
	row.add_child(right_col)

	_mode_actions_host = HBoxContainer.new()
	_mode_actions_host.add_theme_constant_override("separation", 8)
	_mode_actions_host.alignment = BoxContainer.ALIGNMENT_END
	right_col.add_child(_mode_actions_host)

	# Shared Server IP field (visible in War & Tower modes in local/dev builds)
	_server_box = HBoxContainer.new()
	_server_box.add_theme_constant_override("separation", 6)
	_lbl_server_hdr = MenuTheme.make_label("Servidor", 11, MenuTheme.TEXT_MUTED)
	_server_box.add_child(_lbl_server_hdr)
	_address_edit = LineEdit.new()
	_address_edit.text = Game.server_address
	_address_edit.custom_minimum_size = Vector2(158, 36)
	MenuTheme.apply_input(_address_edit)
	_server_box.add_child(_address_edit)
	_mode_actions_host.add_child(_server_box)

	# Two Tower servers: PvE on UDP 7778, PvP on UDP 7779 (open climb; no private rooms).
	_tower_room_box = HBoxContainer.new()
	_tower_room_box.add_theme_constant_override("separation", 6)
	_lbl_tower_room_hdr = MenuTheme.make_label("Torre", 11, MenuTheme.TEXT_MUTED)
	_tower_room_box.add_child(_lbl_tower_room_hdr)
	_tower_room_opt = OptionButton.new()
	_tower_room_opt.custom_minimum_size = Vector2(150, 36)
	_tower_room_opt.add_item("PvE · XP 1x", 0)
	_tower_room_opt.add_item("PvP · XP 2x", 1)
	_tower_room_opt.selected = 0
	MenuTheme.apply_button(_tower_room_opt, Color(0.76, 0.56, 1.0), 8, 10, 6)
	_tower_room_box.add_child(_tower_room_opt)
	_mode_actions_host.add_child(_tower_room_box)

	# War contextual buttons
	_war_host_btn = Button.new()
	_war_host_btn.custom_minimum_size = Vector2(124, 38)
	MenuTheme.apply_button(_war_host_btn, MenuTheme.GOLD, 8, 12, 6)
	_war_host_btn.pressed.connect(_on_serve_pressed)
	_mode_actions_host.add_child(_war_host_btn)

	_war_join_btn = Button.new()
	_war_join_btn.custom_minimum_size = Vector2(174, 42)
	_war_join_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_war_join_btn, MenuTheme.GOLD)
	_war_join_btn.pressed.connect(_on_join_pressed)
	_mode_actions_host.add_child(_war_join_btn)

	# Tower contextual buttons (VPS Join is the primary CTA)
	_tower_host_btn = Button.new()
	_tower_host_btn.custom_minimum_size = Vector2(126, 38)
	MenuTheme.apply_button(_tower_host_btn, Color(0.76, 0.56, 1.0), 8, 10, 6)
	_tower_host_btn.pressed.connect(_on_tower_host_pressed)
	_mode_actions_host.add_child(_tower_host_btn)

	_tower_solo_btn = Button.new()
	_tower_solo_btn.custom_minimum_size = Vector2(126, 38)
	MenuTheme.apply_button(_tower_solo_btn, Color(0.76, 0.56, 1.0), 8, 10, 6)
	_tower_solo_btn.pressed.connect(_on_tower_pressed)
	_mode_actions_host.add_child(_tower_solo_btn)

	_tower_join_btn = Button.new()
	_tower_join_btn.custom_minimum_size = Vector2(174, 42)
	_tower_join_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_tower_join_btn, MenuTheme.GOLD)
	_tower_join_btn.pressed.connect(_on_tower_join_pressed)
	_mode_actions_host.add_child(_tower_join_btn)

	# Solo Field contextual controls
	_field_desc_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_field_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_actions_host.add_child(_field_desc_lbl)

	_field_launch_btn = Button.new()
	_field_launch_btn.custom_minimum_size = Vector2(174, 42)
	_field_launch_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_field_launch_btn, MenuTheme.GOLD)
	_field_launch_btn.pressed.connect(_on_preview_pressed)
	_mode_actions_host.add_child(_field_launch_btn)

	_castle_launch_btn = Button.new()
	_castle_launch_btn.custom_minimum_size = Vector2(174, 42)
	_castle_launch_btn.add_theme_font_size_override("font_size", 15)
	MenuTheme.apply_cta(_castle_launch_btn, Color(0.82, 0.64, 0.38))
	_castle_launch_btn.pressed.connect(_on_castle_pressed)
	_mode_actions_host.add_child(_castle_launch_btn)

	_update_btn = Button.new()
	_update_btn.custom_minimum_size = Vector2(174, 42)
	_update_btn.add_theme_font_size_override("font_size", 15)
	_update_btn.visible = false
	MenuTheme.apply_cta(_update_btn, MenuTheme.GOLD)
	_update_btn.pressed.connect(_on_update_pressed)
	_mode_actions_host.add_child(_update_btn)

	_status_label = MenuTheme.make_label("", 12, MenuTheme.DANGER, HORIZONTAL_ALIGNMENT_RIGHT)
	right_col.add_child(_status_label)


func _switch_tab(tab_id: String, with_sound: bool = true) -> void:
	if with_sound:
		AudioDirector.play_ui("ui_click")
	active_tab = tab_id
	if _view_hero != null:
		_view_hero.visible = tab_id == "hero"
	if _view_map != null:
		_view_map.visible = tab_id == "map"
	if _view_rank != null:
		_view_rank.visible = tab_id == "rank"
	for id in _tab_buttons:
		MenuTheme.apply_tab(_tab_buttons[id] as Button, str(id) == tab_id)


func _select_mode(mode_id: String, with_sound: bool = true) -> void:
	if with_sound:
		AudioDirector.play_ui("ui_click")
	active_mode = mode_id
	for id in _mode_cards:
		var info: Dictionary = _mode_cards[id]
		var btn := info["btn"] as Button
		var accent := info["accent"] as Color
		var is_sel := str(id) == mode_id
		btn.button_pressed = is_sel
		var bg := Color(accent.r * 0.20 + 0.05, accent.g * 0.18 + 0.05, accent.b * 0.16 + 0.07, 0.98) if is_sel else MenuTheme.PANEL_INNER
		var border := accent if is_sel else Color(0.75, 0.80, 0.94, 0.16)
		var st := MenuTheme.flat_box(bg, border, 10, 2 if is_sel else 1, 0, 0)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.add_theme_stylebox_override("hover_pressed", st)
		var hover := MenuTheme.flat_box(Color(accent.r * 0.16 + 0.08, accent.g * 0.15 + 0.08, accent.b * 0.15 + 0.11, 0.98), accent, 10, 1, 0, 0)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("focus", hover)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		(info["title"] as Label).add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT if is_sel else MenuTheme.TEXT_PRIMARY)

	var strict_online := Game.is_strict_online_build()
	var locked := strict_online and not Game.has_client_auth()
	var is_war := mode_id == "war"
	var is_tower := mode_id == "tower"
	var is_field := mode_id == "field"
	var is_castle := mode_id == "castle"
	_server_box.visible = (is_war or is_tower) and not strict_online
	# One shared world — no room picker in the live menu.
	_tower_room_box.visible = false
	_war_host_btn.visible = is_war and not strict_online
	_war_join_btn.visible = is_war
	_war_join_btn.disabled = locked
	_tower_host_btn.visible = is_tower and not strict_online
	_tower_join_btn.visible = is_tower
	_tower_join_btn.disabled = locked
	_tower_solo_btn.visible = is_tower and not strict_online
	_field_desc_lbl.visible = is_field
	_field_launch_btn.visible = is_field
	_castle_launch_btn.visible = is_castle
	_castle_launch_btn.disabled = locked
	if _update_btn != null:
		_update_btn.visible = false
	if _update_pending:
		_war_join_btn.visible = false
		_war_host_btn.visible = false
		_tower_join_btn.visible = false
		_tower_host_btn.visible = false
		_tower_solo_btn.visible = false
		_field_launch_btn.visible = false
		_castle_launch_btn.visible = false
		_update_btn.visible = true
	elif locked and (is_war or is_tower or is_castle):
		_set_status(Locale.line(Game.lang, "auth_gate_notice"), true)


func _on_map_mode_selected(mode_id: String, launch_now: bool) -> void:
	_select_mode(mode_id, false)
	if not launch_now:
		return
	if mode_id == "war":
		_on_join_pressed()
	elif mode_id == "tower":
		_on_tower_join_pressed()
	elif mode_id == "field":
		_on_preview_pressed()
	elif mode_id == "castle":
		_on_castle_pressed()


func _select_faction(faction: String, with_sound: bool = true) -> void:
	var wanted := faction if Game.FACTIONS.has(faction) else "aethor"
	var bound := _bound_faction()
	if not bound.is_empty() and wanted != bound:
		if with_sound:
			_set_status(Locale.line(Game.lang, "nation_locked_notice"), true)
		wanted = bound
	elif with_sound:
		AudioDirector.play_ui("ui_click")
	selected_faction = wanted
	var col := Game.nation_color(selected_faction)
	if _backdrop != null:
		_backdrop.set_nation_color(col)
	if _stage_3d != null:
		_stage_3d.set_nation(selected_faction)
	if _character_creator != null:
		_character_creator.set_accent(col)
	if _view_map != null:
		_view_map.set_selected_nation(selected_faction)
	for code in _nation_buttons:
		var btn := _nation_buttons[code] as Button
		var c := Game.nation_color(str(code))
		var is_sel := str(code) == selected_faction
		btn.button_pressed = is_sel
		var bg := Color(c.r * 0.28 + 0.05, c.g * 0.26 + 0.05, c.b * 0.26 + 0.07, 0.98) if is_sel else MenuTheme.PANEL_INNER
		var st := MenuTheme.flat_box(bg, c if is_sel else Color(c.r, c.g, c.b, 0.26), 8, 2 if is_sel else 1, 4, 4)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.add_theme_stylebox_override("hover_pressed", st)
		btn.add_theme_stylebox_override("hover", MenuTheme.flat_box(Color(c.r * 0.20 + 0.08, c.g * 0.20 + 0.08, c.b * 0.20 + 0.10, 0.98), c, 8, 1, 4, 4))
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


## The class the active saved character is bound to, or "" when the cards are
## free (create form open, or no saved character yet).
func _bound_class() -> String:
	return CharacterRosterRules.locked_class(Game.account_roster, Game.my_char_id, _roster_creating)


func _bound_faction() -> String:
	return CharacterRosterRules.locked_faction(Game.account_roster, Game.my_char_id, _roster_creating)


## A saved character is active: its nation, class and look are fixed.
func _identity_locked() -> bool:
	return CharacterRosterRules.is_character_locked(Game.account_roster, Game.my_char_id, _roster_creating)


func _select_class(class_code: String, with_sound: bool = true) -> void:
	var bound := _bound_class()
	var wanted := SkillData.normalize_class(class_code)
	if not bound.is_empty() and wanted != bound:
		# The server plays the slot's class. A click on another card must not
		# move the HUD, the stage, or the skill cards away from it.
		if with_sound:
			_set_status(Locale.line(Game.lang, "class_locked_notice"), true)
		wanted = bound
	elif with_sound:
		AudioDirector.play_ui("ui_click")
	selected_class = wanted
	for code in _class_cards:
		var info: Dictionary = _class_cards[code]
		var btn := info["btn"] as Button
		var emblem := info["emblem"] as MenuIcons.ClassEmblem
		var title_lbl := info["title"] as Label
		var is_sel := str(code) == selected_class
		var accent := MenuIcons.skill_accent(str(code), {})
		btn.button_pressed = is_sel
		emblem.active = is_sel
		emblem.queue_redraw()
		title_lbl.add_theme_color_override("font_color", MenuTheme.GOLD_BRIGHT if is_sel else MenuTheme.TEXT_PRIMARY)
		var bg := Color(accent.r * 0.18 + 0.06, accent.g * 0.16 + 0.06, accent.b * 0.16 + 0.09, 0.98) if is_sel else MenuTheme.PANEL_INNER
		var st := MenuTheme.flat_box(bg, MenuTheme.GOLD if is_sel else Color(0.75, 0.80, 0.94, 0.14), 10, 2 if is_sel else 1, 0, 0)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.add_theme_stylebox_override("hover_pressed", st)
		btn.add_theme_stylebox_override("hover", MenuTheme.flat_box(Color(0.11, 0.125, 0.185, 0.96), accent, 10, 1, 0, 0))
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _stage_3d != null:
		_stage_3d.set_class(selected_class, with_sound)
	if _skill_cards != null:
		_skill_cards.set_class(selected_class, true)
	_refresh_class_lock()


## Cards of the other classes go dim and inert while a saved character is
## active. The create form and a first run with no character unlock them.
func _refresh_class_lock() -> void:
	var bound := _bound_class()
	if not bound.is_empty() and selected_class != bound:
		_select_class(bound, false)
		return
	var tip := Locale.line(Game.lang, "class_locked_tip") if not bound.is_empty() else ""
	for code in _class_cards:
		var btn := (_class_cards[code] as Dictionary)["btn"] as Button
		var other := not bound.is_empty() and str(code) != bound
		btn.disabled = other
		btn.modulate = Color(1, 1, 1, 0.5) if other else Color.WHITE
		btn.tooltip_text = tip
	var bound_nation := _bound_faction()
	if not bound_nation.is_empty() and selected_faction != bound_nation:
		_select_faction(bound_nation, false)
	var nation_tip := Locale.line(Game.lang, "nation_locked_tip") if not bound_nation.is_empty() else ""
	for code in _nation_buttons:
		var nbtn := _nation_buttons[code] as Button
		var other_nation := not bound_nation.is_empty() and str(code) != bound_nation
		nbtn.disabled = other_nation
		nbtn.modulate = Color(1, 1, 1, 0.5) if other_nation else Color.WHITE
		nbtn.tooltip_text = nation_tip
	var locked := _identity_locked()
	var look_tip := Locale.line(Game.lang, "appearance_locked_tip") if locked else ""
	if _right_tab_creator != null:
		_right_tab_creator.disabled = locked
		_right_tab_creator.tooltip_text = look_tip
		_right_tab_creator.modulate = Color(1, 1, 1, 0.5) if locked else Color.WHITE
	if locked and _right_mode == "creator":
		_set_right_mode("skills", false)
	if _stage_3d != null:
		_stage_3d.set_identity_locked(locked, look_tip)
	if _skill_cards != null:
		_skill_cards.set_character(Game.my_evolutions if locked else "", Game.my_level if locked else 0)


func _on_skill_preview_requested(skill_key: String, skill: Dictionary) -> void:
	if _stage_3d != null:
		_stage_3d.preview_skill(skill_key, skill)


func _set_right_mode(mode: String, with_sound: bool = true) -> void:
	if mode == "creator" and _identity_locked():
		if with_sound:
			_set_status(Locale.line(Game.lang, "appearance_locked_tip"), true)
		mode = "skills"
	elif with_sound:
		AudioDirector.play_ui("ui_click")
	_right_mode = "creator" if mode == "creator" else "skills"
	var show_creator := _right_mode == "creator"
	if _skill_cards != null:
		_skill_cards.visible = not show_creator
	if _character_creator != null:
		_character_creator.visible = show_creator
		if show_creator:
			_character_creator.set_appearance(Game.my_appearance)
	if _right_tab_skills != null:
		MenuTheme.apply_pill(_right_tab_skills, not show_creator, MenuTheme.GOLD)
	if _right_tab_creator != null:
		MenuTheme.apply_pill(_right_tab_creator, show_creator, MenuTheme.GOLD)
	if _stage_3d != null and not show_creator:
		_stage_3d.set_camera_focus("full")


func _on_appearance_changed(appearance: Dictionary) -> void:
	if _identity_locked():
		return
	Game.my_appearance = CharacterAppearance.sanitize(appearance)
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)


func _on_stage_helmet_toggled(hide_helmet: bool) -> void:
	Game.my_appearance = CharacterAppearance.sanitize(Game.my_appearance)
	Game.my_appearance["hide_helmet"] = hide_helmet
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)


func _on_stage_gender_toggled(gender: String) -> void:
	if _identity_locked():
		return
	var next := CharacterAppearance.sanitize(Game.my_appearance)
	next["gender"] = "female" if gender == "female" else "male"
	if next["gender"] == "female":
		next["facial_hair"] = 0
	Game.my_appearance = CharacterAppearance.sanitize(next)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)


func _on_camera_focus_requested(mode: String) -> void:
	if _stage_3d != null:
		_stage_3d.set_camera_focus(mode)


func _select_lang(code: String) -> void:
	AudioDirector.play_ui("ui_click")
	Game.update_settings({"lang": Locale.normalize(code)}, true)
	_apply_language()


func _apply_language() -> void:
	var lang := Game.lang
	for key in _lang_buttons:
		MenuTheme.apply_pill(_lang_buttons[key] as Button, str(key) == lang, MenuTheme.GOLD)
	if _tab_buttons.has("hero"):
		(_tab_buttons["hero"] as Button).text = Locale.line(lang, "tab_hero")
	if _tab_buttons.has("map"):
		(_tab_buttons["map"] as Button).text = Locale.line(lang, "tab_map")
	if _tab_buttons.has("rank"):
		(_tab_buttons["rank"] as Button).text = Locale.line(lang, "tab_rank")
	if _lbl_name_hdr != null:
		_lbl_name_hdr.text = Locale.line(lang, "label_name")
	if _lbl_nation_hdr != null:
		_lbl_nation_hdr.text = Locale.line(lang, "label_nation")
	if _lbl_class_hdr != null:
		_lbl_class_hdr.text = Locale.line(lang, "label_class")
	if _lbl_server_hdr != null:
		_lbl_server_hdr.text = Locale.line(lang, "label_server")
	if _lbl_tower_room_hdr != null:
		_lbl_tower_room_hdr.text = Locale.line(lang, "tower_room_label")
	if _tower_room_opt != null and _tower_room_opt.item_count >= 2:
		_tower_room_opt.set_item_text(0, Locale.line(lang, "tower_mode_pve"))
		_tower_room_opt.set_item_text(1, Locale.line(lang, "tower_mode_pvp"))
	if _auth_badge_lbl != null:
		_auth_badge_lbl.text = "● " + Locale.line(lang, "auth_badge_active")
	for code in _class_cards:
		var info: Dictionary = _class_cards[code]
		(info["role"] as Label).text = Locale.line(lang, "class_role_" + str(code))
	if _mode_cards.has("war"):
		(_mode_cards["war"]["title"] as Label).text = Locale.line(lang, "mode_war")
		(_mode_cards["war"]["sub"] as Label).text = Locale.line(lang, "mode_war_sub")
	if _mode_cards.has("tower"):
		(_mode_cards["tower"]["title"] as Label).text = Locale.line(lang, "title")
		(_mode_cards["tower"]["sub"] as Label).text = Locale.line(lang, "mode_tower_sub")
	if _mode_cards.has("field"):
		(_mode_cards["field"]["title"] as Label).text = Locale.line(lang, "mode_field")
		(_mode_cards["field"]["sub"] as Label).text = Locale.line(lang, "mode_field_sub")
	if _mode_cards.has("castle"):
		(_mode_cards["castle"]["title"] as Label).text = Locale.line(lang, "mode_castle")
		(_mode_cards["castle"]["sub"] as Label).text = Locale.line(lang, "mode_castle_sub")
	if _war_join_btn != null:
		_war_join_btn.text = Locale.line(lang, "btn_join_war")
	if _war_host_btn != null:
		_war_host_btn.text = Locale.line(lang, "btn_host_war")
	if _tower_solo_btn != null:
		_tower_solo_btn.text = Locale.line(lang, "btn_tower_solo")
	if _tower_join_btn != null:
		_tower_join_btn.text = Locale.line(lang, "tower_join")
	if _tower_host_btn != null:
		_tower_host_btn.text = Locale.line(lang, "tower_host")
	if _field_launch_btn != null:
		_field_launch_btn.text = Locale.line(lang, "btn_view_field")
	if _castle_launch_btn != null:
		_castle_launch_btn.text = Locale.line(lang, "btn_enter_castle")
	if _update_btn != null:
		_update_btn.text = Locale.line(lang, "btn_update")
	if _updates_top_btn != null:
		var has_new := Game.remote_update_available or ChangelogData.is_newer_build(Game.BUILD_ID, Game.remote_build_id)
		if has_new and not Game.remote_build_id.is_empty():
			_updates_top_btn.text = Locale.line(lang, "btn_updates_top_new") % Game.remote_build_id
			MenuTheme.apply_cta(_updates_top_btn, MenuTheme.GOLD)
		else:
			_updates_top_btn.text = Locale.line(lang, "btn_updates_top") % Game.BUILD_ID
			MenuTheme.apply_button(_updates_top_btn, MenuTheme.GOLD, 8, 10, 4)
	if _updates_modal != null:
		_updates_modal.set_language(lang)
	if _bug_top_btn != null:
		_bug_top_btn.text = Locale.line(lang, "bug_top_btn")
		MenuTheme.apply_button(_bug_top_btn, MenuTheme.GOLD, 8, 10, 4)
	if _lore_top_btn != null:
		_lore_top_btn.text = Locale.line(lang, "intro_chronicle_btn")
		MenuTheme.apply_button(_lore_top_btn, MenuTheme.GOLD, 8, 10, 4)
	if _exit_top_btn != null:
		_exit_top_btn.text = Locale.line(lang, "btn_exit_short")
		_exit_top_btn.tooltip_text = Locale.line(lang, "esc_exit")
		MenuTheme.apply_button(_exit_top_btn, MenuTheme.DANGER, 8, 10, 4)
	if _bug_report_modal != null:
		_bug_report_modal.refresh()
	if _field_desc_lbl != null:
		_field_desc_lbl.text = Locale.line(lang, "field_desc")
	if _rank_title_label != null:
		_rank_title_label.text = Locale.line(lang, "rank_title")
	if _stage_3d != null:
		_stage_3d.set_language(lang)
	if _skill_cards != null:
		_skill_cards.set_language(lang)
	if _character_creator != null:
		_character_creator.set_language(lang)
	if _right_tab_skills != null:
		_right_tab_skills.text = Locale.line(lang, "panel_skills")
	if _right_tab_creator != null:
		_right_tab_creator.text = Locale.line(lang, "panel_creator")
	if _view_map != null:
		_view_map.set_language(lang)
	_refresh_roster_bar()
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


func _remember_player() -> void:
	var active_slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id) if not Game.my_char_id.is_empty() else {}
	if not active_slot.is_empty():
		# A saved character keeps its own character name rather than the account display name.
		Game.my_name = str(active_slot.get("name", Game.my_name)).strip_edges().substr(0, 16)
		if _name_edit != null:
			_name_edit.text = Game.my_name
	else:
		var typed := _name_edit.text.strip_edges().substr(0, 16)
		if not typed.is_empty():
			Game.my_name = typed
	if Game.my_name.is_empty():
		Game.my_name = "Ralph"
	# A saved character plays its own nation and class, whatever was last shown.
	var bound_nation := _bound_faction()
	if not bound_nation.is_empty():
		selected_faction = bound_nation
	Game.my_faction = selected_faction
	var bound := _bound_class()
	if not bound.is_empty():
		selected_class = bound
	Game.my_class = selected_class
	if active_slot.is_empty():
		# A brand-new character starts with no picks; they are made in game.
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
			# Only Hide Helmet may differ from the saved look.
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

	var title := MenuTheme.make_label(Locale.line(Game.lang, "war_choice_title"), 20, MenuTheme.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var desc := MenuTheme.make_label(Locale.line(Game.lang, "war_choice_desc"), 12, MenuTheme.TEXT_MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(desc)

	# Option 1: Offline Solo Castle Battle Preview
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

	# Option 2: Dedicated War Demo Waiting Room (UDP 7780)
	var demo_btn := Button.new()
	demo_btn.custom_minimum_size = Vector2(0, 56)
	demo_btn.text = "%s\n%s" % [Locale.line(Game.lang, "war_choice_demo"), Locale.line(Game.lang, "war_choice_demo_sub")]
	MenuTheme.apply_cta(demo_btn, MenuTheme.GOLD)
	demo_btn.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_confirm")
		var host := Game.server_address
		if _war_choice_addr_edit != null and not _war_choice_addr_edit.text.strip_edges().is_empty():
			host = _war_choice_addr_edit.text.strip_edges()
		elif _address_edit != null and not _address_edit.text.strip_edges().is_empty():
			host = _address_edit.text.strip_edges()
		_close_war_choice_modal()
		_begin_war_demo_join(host)
	)
	box.add_child(demo_btn)

	if not Game.is_strict_online_build():
		var dev_row := HBoxContainer.new()
		dev_row.add_theme_constant_override("separation", 8)
		var host_lbl := MenuTheme.make_label("%s:" % Locale.line(Game.lang, "label_server"), 12, MenuTheme.TEXT_MUTED)
		dev_row.add_child(host_lbl)
		_war_choice_addr_edit = LineEdit.new()
		_war_choice_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_war_choice_addr_edit.text = _address_edit.text.strip_edges() if _address_edit != null else Game.DEFAULT_SERVER_HOST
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
	# Online: join the War server peacetime hub (Praça do Castelo).
	# Solo inspection stays on --castle --preview.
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
	var address := Game.server_address if Game.is_strict_online_build() else _address_edit.text.strip_edges()
	if address.is_empty():
		address = Game.DEFAULT_SERVER_HOST
	_join_target_host = address
	var port := Game.PORT
	_tower_auto_scan = false
	_tower_scan_offset = 0
	if tower_mode:
		port = TowerData.port_for_mode(_selected_tower_pvp())
		_tower_auto_scan = false
	_start_menu_connect(address, tower_mode, port)


## True when the PvE / PvP selector sits on the PvP Tower (UDP 7779).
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
		var host := _address_edit.text.strip_edges() if _address_edit != null else Game.DEFAULT_SERVER_HOST
		if host.is_empty():
			host = Game.server_address if not Game.server_address.is_empty() else Game.DEFAULT_SERVER_HOST
		_bug_report_modal.open_panel(host)


func _on_lore_top_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	_open_intro()


func _open_intro() -> void:
	if _intro_overlay != null:
		_intro_overlay.play_intro(true)


func _on_intro_finished(completed: bool) -> void:
	if completed:
		_switch_tab("map", false)
	else:
		_switch_tab("hero", false)
	_mouse_only_focus(self)


func _on_check_updates_requested() -> void:
	if Game.request_check_updates():
		return
	if _updates_modal != null:
		_updates_modal.set_feedback(Locale.line(Game.lang, "updates_need_launcher"), true)


func _start_preview(peacetime_castle: bool = false) -> void:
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
		# Solo Castle Battle preview: 2-ring castle map, 3 open gates, 0 NPCs,
		# full 10s/5s Relic Carry & Steal loop + optional 2 enemy war bots.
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
				# Dev-only look at the PvP rules (2x XP, Safe Zone ring, badges).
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


## ============================================================================
## 6-Character Account Roster Bar, Creation Flow & Type-Name Delete Modal
## ============================================================================

func _current_roster_host() -> String:
	if _address_edit != null and not _address_edit.text.strip_edges().is_empty():
		return _address_edit.text.strip_edges()
	return Game.server_address if not Game.server_address.is_empty() else Game.DEFAULT_SERVER_HOST


func _sync_online_roster() -> void:
	if join_waiting:
		return
	Game.request_roster_sync(_current_roster_host())


func _build_roster_bar(parent: VBoxContainer) -> void:
	_roster_bar_panel = PanelContainer.new()
	_roster_bar_panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD_DIM, 10, 1, 12, 6))
	parent.add_child(_roster_bar_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_roster_bar_panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	_roster_title_lbl = MenuTheme.make_label("Personagens (0/6)", 12, MenuTheme.GOLD)
	_roster_title_lbl.custom_minimum_size = Vector2(138, 0)
	top_row.add_child(_roster_title_lbl)

	_roster_slots_row = HBoxContainer.new()
	_roster_slots_row.add_theme_constant_override("separation", 6)
	_roster_slots_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_roster_slots_row)

	_roster_new_btn = Button.new()
	_roster_new_btn.custom_minimum_size = Vector2(88, 34)
	_roster_new_btn.add_theme_font_size_override("font_size", 12)
	_roster_new_btn.pressed.connect(_begin_create_character)
	MenuTheme.apply_cta(_roster_new_btn, MenuTheme.GOLD)
	top_row.add_child(_roster_new_btn)

	_roster_del_btn = Button.new()
	_roster_del_btn.custom_minimum_size = Vector2(82, 34)
	_roster_del_btn.add_theme_font_size_override("font_size", 12)
	_roster_del_btn.pressed.connect(_open_delete_modal)
	MenuTheme.apply_button(_roster_del_btn, MenuTheme.DANGER, 8, 10, 4)
	top_row.add_child(_roster_del_btn)

	_roster_create_bar = HBoxContainer.new()
	_roster_create_bar.add_theme_constant_override("separation", 8)
	_roster_create_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_roster_create_bar.visible = false
	vbox.add_child(_roster_create_bar)

	var create_hint := MenuTheme.make_label("", 12, MenuTheme.GOLD_BRIGHT)
	create_hint.name = "CreateHint"
	_roster_create_bar.add_child(create_hint)

	_roster_create_name = LineEdit.new()
	_roster_create_name.max_length = CharacterRosterRules.MAX_NAME_LEN
	_roster_create_name.custom_minimum_size = Vector2(210, 32)
	_roster_create_name.placeholder_text = "Nome (3–16)…"
	MenuTheme.apply_input(_roster_create_name)
	_roster_create_bar.add_child(_roster_create_name)

	_roster_create_ok = Button.new()
	_roster_create_ok.custom_minimum_size = Vector2(110, 32)
	_roster_create_ok.add_theme_font_size_override("font_size", 12)
	_roster_create_ok.pressed.connect(_confirm_create_character)
	MenuTheme.apply_cta(_roster_create_ok, MenuTheme.GOLD)
	_roster_create_bar.add_child(_roster_create_ok)

	_roster_create_cancel = Button.new()
	_roster_create_cancel.custom_minimum_size = Vector2(96, 32)
	_roster_create_cancel.add_theme_font_size_override("font_size", 12)
	_roster_create_cancel.pressed.connect(_cancel_create_character)
	MenuTheme.apply_button(_roster_create_cancel)
	_roster_create_bar.add_child(_roster_create_cancel)


func _refresh_roster_bar() -> void:
	if _roster_slots_row == null:
		return
	var lang := Game.lang
	var count := Game.account_roster.size()
	if _roster_title_lbl != null:
		_roster_title_lbl.text = Locale.line(lang, "roster_title") % count
	for child in _roster_slots_row.get_children():
		child.queue_free()
	for i in CharacterRosterRules.MAX_SLOTS:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(110, 36)
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		if i < count:
			var slot: Dictionary = Game.account_roster[i]
			var sid := str(slot.get("id", ""))
			var sname := str(slot.get("name", "Hero"))
			var scls := SkillData.display_name(str(slot.get("class", "paladin")))
			var sfaction := str(slot.get("faction", "aethor"))
			var slvl := int(slot.get("level", slot.get("tower_level", 1)))
			var selected := (sid == Game.my_char_id) and not _roster_creating
			var ncol := Game.nation_color(sfaction)
			btn.text = "%s · %s Lv%d" % [sname, scls.substr(0, 5), slvl]
			btn.tooltip_text = "%s — %s (%s) · Lv %d" % [sname, scls, Game.nation_name(sfaction), slvl]
			MenuTheme.apply_pill(btn, selected, ncol)
			btn.pressed.connect(_select_roster_slot.bind(sid))
		else:
			btn.text = "+ %s" % Locale.line(lang, "roster_empty_slot")
			MenuTheme.apply_button(btn, MenuTheme.TEXT_SUBTLE, 8, 8, 4)
			btn.pressed.connect(_begin_create_character)
		_roster_slots_row.add_child(btn)
	var can_add := CharacterRosterRules.can_create(Game.account_roster)
	if _roster_new_btn != null:
		_roster_new_btn.text = Locale.line(lang, "roster_new")
		_roster_new_btn.disabled = not can_add
		_roster_new_btn.tooltip_text = "" if can_add else Locale.line(lang, "roster_full_notice")
	if _roster_del_btn != null:
		_roster_del_btn.text = Locale.line(lang, "roster_delete")
		_roster_del_btn.disabled = Game.my_char_id.is_empty() or count == 0
	if _roster_create_bar != null:
		var ch := _roster_create_bar.get_node_or_null("CreateHint") as Label
		if ch != null:
			ch.text = Locale.line(lang, "roster_create_title") + ":"
		_roster_create_ok.text = Locale.line(lang, "roster_create_confirm")
		_roster_create_cancel.text = Locale.line(lang, "roster_create_cancel")
		_roster_create_bar.visible = _roster_creating
	if _delete_modal != null and _delete_modal.visible:
		_refresh_delete_modal_text()
	_refresh_class_lock()


func _select_roster_slot(char_id: String) -> void:
	AudioDirector.play_ui("ui_click")
	_roster_creating = false
	var slot := CharacterRosterRules.find_slot(Game.account_roster, char_id)
	if slot.is_empty():
		return
	Game.apply_character_slot(slot)
	selected_faction = Game.my_faction
	selected_class = Game.my_class
	if _name_edit != null:
		_name_edit.text = Game.my_name
	_select_faction(selected_faction, false)
	_select_class(selected_class, false)
	if _stage_3d != null:
		_stage_3d.set_appearance(Game.my_appearance)
	if _character_creator != null:
		_character_creator.set_appearance(Game.my_appearance)
	_refresh_roster_bar()


func _begin_create_character() -> void:
	if not CharacterRosterRules.can_create(Game.account_roster):
		_set_status(Locale.line(Game.lang, "roster_full_notice"), true)
		return
	AudioDirector.play_ui("ui_click")
	_roster_creating = true
	if _roster_create_name != null:
		_roster_create_name.text = ""
	_set_right_mode("creator", false)
	_refresh_roster_bar()
	if _roster_create_name != null:
		_roster_create_name.grab_focus()


func _cancel_create_character() -> void:
	AudioDirector.play_ui("ui_click")
	_roster_creating = false
	# Drop whatever the create form changed and show the saved character again.
	var slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
	if not slot.is_empty():
		Game.apply_character_slot(slot)
		selected_faction = Game.my_faction
		selected_class = Game.my_class
		_select_faction(selected_faction, false)
		_select_class(selected_class, false)
		if _stage_3d != null:
			_stage_3d.set_appearance(Game.my_appearance)
		if _character_creator != null:
			_character_creator.set_appearance(Game.my_appearance)
	_set_right_mode("skills", false)
	_refresh_roster_bar()


func _confirm_create_character() -> void:
	if _roster_create_name == null:
		return
	var raw := _roster_create_name.text.strip_edges()
	var chk := CharacterRosterRules.validate_name(raw)
	if not bool(chk["ok"]):
		_set_status(Locale.line(Game.lang, "roster_name_short"), true)
		return
	AudioDirector.play_ui("ui_confirm")
	_roster_creating = false
	Game.request_roster_create(
		_current_roster_host(),
		str(chk["name"]),
		selected_faction,
		selected_class,
		CharacterAppearance.sanitize(Game.my_appearance)
	)
	_refresh_roster_bar()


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
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, Color(0.85, 0.28, 0.28, 0.9), 14, 2, 22, 18))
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
	if not Game.my_char_id.is_empty():
		var slot := CharacterRosterRules.find_slot(Game.account_roster, Game.my_char_id)
		if not slot.is_empty():
			selected_faction = str(slot.get("faction", selected_faction))
			selected_class = str(slot.get("class", selected_class))
			if _name_edit != null:
				_name_edit.text = str(slot.get("name", Game.my_name))
			_select_faction(selected_faction, false)
			_select_class(selected_class, false)
			if _stage_3d != null:
				_stage_3d.set_appearance(Game.my_appearance)
			if _character_creator != null:
				_character_creator.set_appearance(Game.my_appearance)
	_refresh_roster_bar()


func _on_roster_feedback(err_code: String) -> void:
	var key := ""
	if err_code == "roster_full":
		key = "roster_full_notice"
	elif err_code == "name_too_short" or err_code == "name_invalid":
		key = "roster_name_short"
	elif err_code == "name_duplicate" or err_code == "name_taken":
		key = "roster_name_dup"
	elif err_code == "name_mismatch":
		key = "roster_delete_mismatch"
	_set_status(Locale.line(Game.lang, key) if not key.is_empty() else err_code, true)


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
	# ENet connected to the server, so the host is online — a silent register
	# timeout indicates an RPC/build mismatch; guide the player to update.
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
	Game.close_peer()
	Game.hide_loading()
	_set_status(message, true)


func _set_status(message: String, is_error: bool = true) -> void:
	if is_error and not message.is_empty():
		AudioDirector.play_ui("ui_fail")
	if _status_label != null:
		_status_label.text = message
		_status_label.add_theme_color_override("font_color", MenuTheme.DANGER if is_error else MenuTheme.GOLD)
