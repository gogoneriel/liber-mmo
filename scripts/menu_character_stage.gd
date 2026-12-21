class_name MenuCharacterStage
extends PanelContainer
## Live 3D character selection turntable inside a SubViewport:
## renders the selected class's shipped tripo_* GLB + ClassGear weapons on an
## obsidian-and-gold pedestal with nation-tinted rim lighting, 360-degree drag
## rotation, zoom, and live skill animation + 3D VFX previews.



signal helmet_toggled(hide_helmet: bool)
signal gender_toggled(gender: String)

const MIN_ZOOM := 0.96
const MAX_ZOOM := 4.65
const DEFAULT_ZOOM := 3.88
const FACE_ZOOM := 1.24

var _vp_container: SubViewportContainer
var _viewport: SubViewport
var _stage_root: Node3D
var _turntable: Node3D
var _hero_holder: Node3D
var _camera: Camera3D
var _rim_light: OmniLight3D
var _floor_light: OmniLight3D
var _face_light: OmniLight3D
var _vfx_light: OmniLight3D
var _rune_ring_mat: StandardMaterial3D
var _inner_ring: MeshInstance3D
var _vfx_ring: MeshInstance3D
var _vfx_ring_mat: StandardMaterial3D
var _vfx_pillar: MeshInstance3D
var _vfx_pillar_mat: StandardMaterial3D
var _motes: Array[Dictionary] = []

var _model: Node3D
var _rig: CharacterRig
var _eth_companion: EthCompanion
var _anim: AnimationPlayer
var _anim_idle := ""
var _anim_strike := ""
var _anim_strikes: Array[String] = []
var _golpe_idx := 0

var _current_class := ""
var _appearance: Dictionary = CharacterAppearance.defaults()
var _nation_color := Color(0.25, 0.5, 1.0)
var _target_nation_color := Color(0.25, 0.5, 1.0)

var _yaw := 0.22
var _target_yaw := 0.22
var _zoom := DEFAULT_ZOOM
var _target_zoom := DEFAULT_ZOOM
var _cam_y := 1.36
var _look_y := 0.98
var _cam_focus := "full"
var _dragging := false
var _last_drag_x := 0.0
var _idle_resume_at := 0.0
var _vfx_timer := 0.0
var _vfx_duration := 0.75
var _vfx_color := MenuTheme.GOLD
var _time := 0.0

var _hero_title_lbl: Label
var _hero_sub_lbl: Label
var _skill_banner_panel: PanelContainer
var _skill_banner_lbl: Label
var _hint_lbl: Label
var _gender_male_btn: Button
var _gender_female_btn: Button
var _helmet_btn: Button
var _replay_btn: Button
var _nation_crest_slot: Control
var _nation_badge_lbl: Label
var _lang := "pt-BR"
var _last_preview_key := ""
var _last_preview_skill: Dictionary = {}
var _identity_locked := false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(360, 420)
	add_theme_stylebox_override("panel", MenuTheme.panel_box(Color(0.04, 0.048, 0.082, 0.96), MenuTheme.GOLD_DIM, 14, 1, 2, 2))
	_build_ui()


func _build_ui() -> void:
	var stack := Control.new()
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.clip_contents = true
	add_child(stack)

	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_vp_container.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_vp_container.gui_input.connect(_on_stage_input)
	stack.add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp_container.add_child(_viewport)

	_build_3d_scene()

	# Top hero header overlay (class name + weapon silhouette + nation crest)
	var top_bar := HBoxContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.offset_left = 14
	top_bar.offset_right = -14
	top_bar.offset_top = 12
	top_bar.offset_bottom = 66
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(top_bar)

	var name_col := VBoxContainer.new()
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_theme_constant_override("separation", 1)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_title_lbl = MenuTheme.make_label("Paladin", 24, MenuTheme.GOLD_BRIGHT)
	_hero_title_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_hero_title_lbl.add_theme_constant_override("outline_size", 4)
	_hero_sub_lbl = MenuTheme.make_label("", 12, MenuTheme.TEXT_MUTED)
	name_col.add_child(_hero_title_lbl)
	name_col.add_child(_hero_sub_lbl)
	top_bar.add_child(name_col)

	var nation_pill := PanelContainer.new()
	nation_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nation_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	nation_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.05, 0.06, 0.10, 0.86), MenuTheme.GOLD_DIM, 18, 1, 10, 4))
	var nrow := HBoxContainer.new()
	nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nrow.add_theme_constant_override("separation", 6)
	nrow.alignment = BoxContainer.ALIGNMENT_CENTER
	_nation_crest_slot = Control.new()
	_nation_crest_slot.custom_minimum_size = Vector2(24, 24)
	_nation_crest_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nrow.add_child(_nation_crest_slot)
	_nation_badge_lbl = MenuTheme.make_label("Arbone", 13, MenuTheme.TEXT_PRIMARY)
	nrow.add_child(_nation_badge_lbl)
	nation_pill.add_child(nrow)
	top_bar.add_child(nation_pill)

	# Bottom bar overlay (skill preview banner + drag/zoom hint + Replay button)
	var bottom_col := VBoxContainer.new()
	bottom_col.anchor_left = 0.0
	bottom_col.anchor_right = 1.0
	bottom_col.anchor_top = 1.0
	bottom_col.anchor_bottom = 1.0
	bottom_col.offset_left = 14
	bottom_col.offset_right = -14
	bottom_col.offset_top = -78
	bottom_col.offset_bottom = -12
	bottom_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_col.add_theme_constant_override("separation", 6)
	stack.add_child(bottom_col)

	var banner_center := HBoxContainer.new()
	banner_center.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_banner_panel = PanelContainer.new()
	_skill_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_banner_panel.visible = false
	_skill_banner_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.08, 0.07, 0.05, 0.90), MenuTheme.GOLD, 16, 1, 14, 4))
	_skill_banner_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_skill_banner_panel.add_child(_skill_banner_lbl)
	banner_center.add_child(_skill_banner_panel)
	bottom_col.add_child(banner_center)

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 8)
	var hint_pill := PanelContainer.new()
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_pill.add_theme_stylebox_override("panel", MenuTheme.flat_box(Color(0.035, 0.042, 0.072, 0.82), Color(MenuTheme.GOLD.r, MenuTheme.GOLD.g, MenuTheme.GOLD.b, 0.25), 12, 1, 10, 3))
	_hint_lbl = MenuTheme.make_label("", 11, MenuTheme.TEXT_MUTED)
	hint_pill.add_child(_hint_lbl)
	footer.add_child(hint_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)

	_gender_male_btn = Button.new()
	_gender_male_btn.text = "Masculino"
	_gender_male_btn.add_theme_font_size_override("font_size", 11)
	_gender_male_btn.pressed.connect(_on_gender_btn_pressed.bind("male"))
	footer.add_child(_gender_male_btn)

	_gender_female_btn = Button.new()
	_gender_female_btn.text = "Feminino"
	_gender_female_btn.add_theme_font_size_override("font_size", 11)
	_gender_female_btn.pressed.connect(_on_gender_btn_pressed.bind("female"))
	footer.add_child(_gender_female_btn)

	_helmet_btn = Button.new()
	_helmet_btn.text = "Elmo: ON"
	_helmet_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_helmet_btn, MenuTheme.GOLD, 6, 10, 4)
	_helmet_btn.pressed.connect(_on_helmet_btn_pressed)
	footer.add_child(_helmet_btn)

	_replay_btn = Button.new()
	_replay_btn.text = "Pose"
	_replay_btn.add_theme_font_size_override("font_size", 11)
	MenuTheme.apply_button(_replay_btn, MenuTheme.GOLD, 6, 10, 4)
	_replay_btn.pressed.connect(_on_replay_pressed)
	footer.add_child(_replay_btn)
	bottom_col.add_child(footer)

	var filigree := MenuTheme.FiligreeFrame.new()
	stack.add_child(filigree)


func _build_3d_scene() -> void:
	_stage_root = Node3D.new()
	_viewport.add_child(_stage_root)

	# Dark arcane WorldEnvironment
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.032, 0.038, 0.068, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.32, 0.48, 1.0)
	env.ambient_light_energy = 0.52
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.glow_bloom = 0.06
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.048, 0.088, 1.0)
	env.fog_density = 0.045
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage_root.add_child(world_env)

	# Camera framing full 2.2m hero + pedestal
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.position = Vector3(0.0, 1.42, DEFAULT_ZOOM)
	_camera.look_at_from_position(_camera.position, Vector3(0.0, 1.08, 0.0), Vector3.UP)
	_stage_root.add_child(_camera)

	# Key directional light (warm gold-white) — kept moderate so fair skin never blows out
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.86)
	key.light_energy = 1.28
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-36.0, 32.0, 0.0)
	_stage_root.add_child(key)

	# Cool arcane front-left fill light (softened for portrait skin)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.58, 0.72, 1.0)
	fill.light_energy = 0.72
	fill.omni_range = 9.0
	fill.position = Vector3(-2.6, 2.3, 2.2)
	_stage_root.add_child(fill)

	# Nation-colored rim light behind hero
	_rim_light = OmniLight3D.new()
	_rim_light.light_color = _nation_color.lerp(Color.WHITE, 0.25)
	_rim_light.light_energy = 3.2
	_rim_light.omni_range = 8.0
	_rim_light.position = Vector3(1.9, 2.1, -1.9)
	_stage_root.add_child(_rim_light)

	# Subtle nation floor glow
	_floor_light = OmniLight3D.new()
	_floor_light.light_color = _nation_color
	_floor_light.light_energy = 1.5
	_floor_light.omni_range = 5.5
	_floor_light.position = Vector3(0.0, 0.35, 1.1)
	_stage_root.add_child(_floor_light)

	# Soft 3/4 portrait beauty light (fades in during Zoom Rosto; never frontal blow-out)
	_face_light = OmniLight3D.new()
	_face_light.light_color = Color(1.0, 0.93, 0.86)
	_face_light.light_energy = 0.0
	_face_light.omni_range = 3.6
	_face_light.position = Vector3(0.72, 2.02, 0.95)
	_stage_root.add_child(_face_light)

	# Skill VFX transient flash light
	_vfx_light = OmniLight3D.new()
	_vfx_light.light_color = MenuTheme.GOLD
	_vfx_light.light_energy = 0.0
	_vfx_light.omni_range = 7.0
	_vfx_light.position = Vector3(0.0, 1.25, 0.85)
	_stage_root.add_child(_vfx_light)

	# Background sanctuary stone pillars (subtle depth framing)
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.09, 0.10, 0.15)
	pillar_mat.roughness = 0.85
	for px in [-2.6, 2.6]:
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.22
		pm.bottom_radius = 0.26
		pm.height = 5.0
		pm.radial_segments = 8
		pillar.mesh = pm
		pillar.material_override = pillar_mat
		pillar.position = Vector3(px, 1.9, -2.6)
		_stage_root.add_child(pillar)

	# Turntable pivot
	_turntable = Node3D.new()
	_stage_root.add_child(_turntable)

	# Sculpted obsidian stone pedestal (top sits cleanly at y = 0.0)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.10, 0.11, 0.15)
	stone_mat.roughness = 0.72
	stone_mat.metallic = 0.18

	var top_dais := MeshInstance3D.new()
	var top_cyl := CylinderMesh.new()
	top_cyl.top_radius = 1.08
	top_cyl.bottom_radius = 1.16
	top_cyl.height = 0.18
	top_cyl.radial_segments = 16
	top_dais.mesh = top_cyl
	top_dais.material_override = stone_mat
	top_dais.position = Vector3(0.0, -0.09, 0.0)
	_turntable.add_child(top_dais)

	var base_dais := MeshInstance3D.new()
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 1.32
	base_cyl.bottom_radius = 1.46
	base_cyl.height = 0.22
	base_cyl.radial_segments = 16
	base_dais.mesh = base_cyl
	base_dais.material_override = stone_mat
	base_dais.position = Vector3(0.0, -0.29, 0.0)
	_turntable.add_child(base_dais)

	# Burnished gold pedestal rim
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.92, 0.75, 0.32)
	gold_mat.metallic = 0.85
	gold_mat.roughness = 0.28
	var gold_rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.03
	torus.outer_radius = 1.11
	torus.rings = 32
	torus.ring_segments = 12
	gold_rim.mesh = torus
	gold_rim.material_override = gold_mat
	gold_rim.position = Vector3(0.0, -0.01, 0.0)
	_turntable.add_child(gold_rim)

	# Glowing nation rune aura ring
	_rune_ring_mat = StandardMaterial3D.new()
	_rune_ring_mat.albedo_color = _nation_color
	_rune_ring_mat.emission_enabled = true
	_rune_ring_mat.emission = _nation_color
	_rune_ring_mat.emission_energy_multiplier = 2.1
	_rune_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rune_ring_mat.albedo_color.a = 0.85
	_inner_ring = MeshInstance3D.new()
	var inner_t := TorusMesh.new()
	inner_t.inner_radius = 0.82
	inner_t.outer_radius = 0.86
	inner_t.rings = 32
	inner_t.ring_segments = 8
	_inner_ring.mesh = inner_t
	_inner_ring.material_override = _rune_ring_mat
	_inner_ring.position = Vector3(0.0, 0.015, 0.0)
	_turntable.add_child(_inner_ring)

	# Skill preview VFX shockwave ring + arcane energy pillar
	_vfx_ring_mat = StandardMaterial3D.new()
	_vfx_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfx_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfx_ring_mat.albedo_color = Color(1.0, 0.85, 0.4, 0.0)
	_vfx_ring = MeshInstance3D.new()
	var vr := TorusMesh.new()
	vr.inner_radius = 0.72
	vr.outer_radius = 0.86
	vr.rings = 28
	vr.ring_segments = 8
	_vfx_ring.mesh = vr
	_vfx_ring.material_override = _vfx_ring_mat
	_vfx_ring.position = Vector3(0.0, 0.08, 0.0)
	_vfx_ring.visible = false
	_stage_root.add_child(_vfx_ring)

	_vfx_pillar_mat = StandardMaterial3D.new()
	_vfx_pillar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfx_pillar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfx_pillar_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vfx_pillar_mat.albedo_color = Color(1.0, 0.85, 0.4, 0.0)
	_vfx_pillar = MeshInstance3D.new()
	var vp := CylinderMesh.new()
	vp.top_radius = 0.85
	vp.bottom_radius = 0.75
	vp.height = 2.4
	vp.cap_top = false
	vp.cap_bottom = false
	_vfx_pillar.mesh = vp
	_vfx_pillar.material_override = _vfx_pillar_mat
	_vfx_pillar.position = Vector3(0.0, 1.2, 0.0)
	_vfx_pillar.visible = false
	_stage_root.add_child(_vfx_pillar)

	# Floating 3D ether motes around hero (subtle arcane dust orbiting outside silhouette)
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.011
	mote_mesh.height = 0.022
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in 14:
		var m := MeshInstance3D.new()
		m.mesh = mote_mesh
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.albedo_color = Color(1.0, 0.90, 0.58, 0.65) if i % 2 == 0 else Color(0.62, 0.82, 1.0, 0.55)
		m.material_override = mm
		_stage_root.add_child(m)
		_motes.append({
			"node": m,
			"angle": rng.randf_range(0.0, TAU),
			"radius": rng.randf_range(1.40, 2.05),
			"y": rng.randf_range(0.20, 2.05),
			"speed": rng.randf_range(0.18, 0.48),
			"phase": rng.randf_range(0.0, TAU),
		})

	_hero_holder = Node3D.new()
	_turntable.add_child(_hero_holder)
	refresh_eth_companion(Game.eth_equipped)


func refresh_eth_companion(relic: Dictionary) -> void:
	if _hero_holder == null:
		return
	var clean := EthRelicRules.sanitize_relic(relic)
	if not EthRelicRules.has_relic(clean):
		if _eth_companion != null and is_instance_valid(_eth_companion):
			_eth_companion.queue_free()
		_eth_companion = null
		return
	if _eth_companion == null or not is_instance_valid(_eth_companion):
		_eth_companion = EthCompanion.new()
		_eth_companion.name = "MenuEthCompanion"
		_eth_companion.local_offset = Vector3(0.76, 1.58, -0.12)
		_hero_holder.add_child(_eth_companion)
		_eth_companion.setup(clean, false)
	else:
		_eth_companion.update_relic(clean)


func set_language(lang: String) -> void:
	_lang = lang
	if _hint_lbl != null:
		_hint_lbl.text = Locale.line(_lang, "stage_hint")
	if _replay_btn != null:
		_replay_btn.text = Locale.line(_lang, "stage_replay")
	_refresh_gender_buttons()
	_refresh_helmet_button()
	_refresh_hero_labels()


func set_appearance(raw: Dictionary) -> void:
	var next := CharacterAppearance.sanitize(raw)
	var gender_changed := str(next.get("gender", "male")) != str(_appearance.get("gender", "male"))
	_appearance = next
	if gender_changed and not _current_class.is_empty():
		# Swap to the true male/female class body when gender flips.
		_mount_class_model(_current_class)
	elif _model != null and is_instance_valid(_model):
		_model.scale = CharacterAppearance.body_scale(Vector3(2.2, 2.2, 2.2), _appearance)
		if _rig != null and is_instance_valid(_rig):
			_rig.apply_appearance(_appearance)
	_refresh_gender_buttons()
	_refresh_helmet_button()


func set_camera_focus(mode: String) -> void:
	_cam_focus = "face" if mode == "face" else "full"
	if _cam_focus == "face":
		_target_zoom = FACE_ZOOM
		_yaw = wrapf(_yaw, -PI, PI)
		_target_yaw = 0.0
		_idle_resume_at = _time + 12.0
	else:
		_target_zoom = DEFAULT_ZOOM
		_yaw = wrapf(_yaw, -PI, PI)
		_target_yaw = 0.22
		_idle_resume_at = _time + 3.0


func _refresh_gender_buttons() -> void:
	var is_male := str(_appearance.get("gender", "male")) == "male"
	var accent := MenuIcons.skill_accent(_current_class, {}) if not _current_class.is_empty() else MenuTheme.GOLD
	if _gender_male_btn != null:
		_gender_male_btn.text = Locale.line(_lang, "gender_male")
		MenuTheme.apply_pill(_gender_male_btn, is_male, accent)
	if _gender_female_btn != null:
		_gender_female_btn.text = Locale.line(_lang, "gender_female")
		MenuTheme.apply_pill(_gender_female_btn, not is_male, accent)


## A saved character's body is fixed. Hide Helmet and the pose replay stay live.
func set_identity_locked(locked: bool, tip: String = "") -> void:
	_identity_locked = locked
	for btn in [_gender_male_btn, _gender_female_btn]:
		if btn != null:
			(btn as Button).disabled = locked
			(btn as Button).tooltip_text = tip if locked else ""
			(btn as Button).modulate = Color(1, 1, 1, 0.55) if locked else Color.WHITE


func _on_gender_btn_pressed(gender: String) -> void:
	if _identity_locked:
		return
	AudioDirector.play_ui("ui_click")
	var target := "female" if gender == "female" else "male"
	if str(_appearance.get("gender", "male")) == target:
		return
	_appearance["gender"] = target
	if target == "female":
		_appearance["facial_hair"] = 0
	_appearance = CharacterAppearance.sanitize(_appearance)
	if not _current_class.is_empty():
		_mount_class_model(_current_class)
	_refresh_gender_buttons()
	_refresh_helmet_button()
	gender_toggled.emit(target)


func _refresh_helmet_button() -> void:
	if _helmet_btn == null:
		return
	var hidden := bool(_appearance.get("hide_helmet", false))
	_helmet_btn.text = Locale.line(_lang, "stage_helmet_off" if hidden else "stage_helmet_on")
	MenuTheme.apply_pill(_helmet_btn, hidden, MenuTheme.SUCCESS if hidden else MenuTheme.GOLD)


func _on_helmet_btn_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	var next_hidden := not bool(_appearance.get("hide_helmet", false))
	_appearance["hide_helmet"] = next_hidden
	if _rig != null and is_instance_valid(_rig):
		_rig.set_helmet_hidden(next_hidden)
	_refresh_helmet_button()
	helmet_toggled.emit(next_hidden)


func set_nation(faction_code: String) -> void:
	_target_nation_color = Game.nation_color(faction_code)
	if _nation_badge_lbl != null:
		_nation_badge_lbl.text = Game.nation_name(faction_code)
		_nation_badge_lbl.add_theme_color_override("font_color", _target_nation_color.lerp(Color.WHITE, 0.45))
	if _nation_crest_slot != null:
		for c in _nation_crest_slot.get_children():
			c.queue_free()
		var crest := MenuIcons.NationCrest.new(faction_code, _target_nation_color, 24.0)
		_nation_crest_slot.add_child(crest)


func set_class(class_code: String, play_flourish: bool = true) -> void:
	var normalized := SkillData.normalize_class(class_code)
	if normalized == _current_class and _model != null:
		return
	_current_class = normalized
	_last_preview_key = ""
	_last_preview_skill = {}
	if _skill_banner_panel != null:
		_skill_banner_panel.visible = false
	_mount_class_model(normalized)
	_refresh_hero_labels()
	if play_flourish:
		_trigger_vfx(MenuIcons.skill_accent(normalized, {}), 0.65)
		_play_clip(_anim_strike)


func _refresh_hero_labels() -> void:
	if _hero_title_lbl == null or _current_class.is_empty():
		return
	_hero_title_lbl.text = SkillData.display_name(_current_class)
	var hp := ClassData.max_hp(_current_class)
	var mp := ClassData.max_mp(_current_class)
	var role := Locale.line(_lang, "class_role_" + _current_class)
	_hero_sub_lbl.text = "%s  ·  HP %d  ·  MP %d" % [role, hp, mp]


func preview_skill(skill_key: String, skill: Dictionary) -> void:
	_last_preview_key = skill_key
	_last_preview_skill = skill.duplicate(true)
	var accent := MenuIcons.skill_accent(_current_class, skill)
	_trigger_vfx(accent, 0.85)
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(true)
	# Play exact skill clip when shipped (Paladin/Warrior), else strike/cast clip
	var chosen := ""
	if _anim != null:
		if skill_key == "golpe":
			if not _anim_strikes.is_empty():
				chosen = _anim_strikes[_golpe_idx % _anim_strikes.size()]
				_golpe_idx += 1
			else:
				chosen = _anim_strike
		elif _anim.has_animation(skill_key):
			chosen = skill_key
		else:
			chosen = _anim_strike
	if not chosen.is_empty():
		_play_clip(chosen)
	# Matching SFX preview
	if skill_key == "golpe":
		AudioDirector.play_ui(AudioDirector.golpe_cue(_current_class))
	else:
		AudioDirector.play_ui(AudioDirector.cast_cue(_current_class, skill_key))
	if _skill_banner_panel != null and _skill_banner_lbl != null:
		var sname := str(skill.get("name", "Golpe"))
		_skill_banner_lbl.text = "%s  ·  %s" % [Locale.line(_lang, "skill_previewing"), sname]
		_skill_banner_panel.visible = true


func _mount_class_model(class_code: String) -> void:
	if _model != null:
		_hero_holder.remove_child(_model)
		_model.queue_free()
		_model = null
	_anim = null
	_anim_idle = ""
	_anim_strike = ""
	_anim_strikes = []

	var gender := str(_appearance.get("gender", "male"))
	var spec: Dictionary = ClassBodies.resolve(class_code, gender)
	var scene_path := str(spec["scene"])
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return
	var packed: PackedScene = load(scene_path)
	if packed == null:
		return
	_model = packed.instantiate()
	_model.position = Vector3.ZERO
	_model.rotation.y = float(spec.get("yaw", -PI / 2.0))
	_model.scale = CharacterAppearance.body_scale(spec.get("scale", Vector3(2.2, 2.2, 2.2)) as Vector3, _appearance)
	_hero_holder.add_child(_model)

	# Attach authentic rigid weapons / kite shield onto skeleton bones
	ClassGear.attach(_model, str(spec["code"]))
	# Attach modular head, face, hair, height/weight morph, and helmet toggle
	_rig = CharacterRig.attach(_model, str(spec["code"]), _appearance)
	_refresh_gender_buttons()
	_refresh_helmet_button()

	# Resolve AnimationPlayer + sidecar clips fallback (Godot 4.3 / 4.6 parity)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_attach_sidecar_clips(str(spec.get("clips", "")))
		_resolve_clips()
		if not _anim.animation_finished.is_connected(_on_anim_finished):
			_anim.animation_finished.connect(_on_anim_finished)
		if not _anim_idle.is_empty():
			_anim.play(_anim_idle)


func _attach_sidecar_clips(sidecar: String) -> void:
	if _anim == null or sidecar.is_empty() or not _anim.get_animation_list().is_empty():
		return
	if not ResourceLoader.exists(sidecar):
		return
	var loaded := load(sidecar) as AnimationLibrary
	if loaded == null:
		return
	var lib := loaded.duplicate(true) as AnimationLibrary
	if lib == null:
		return
	var err := _anim.add_animation_library("", lib)
	if err == OK:
		return
	var dest := _anim.get_animation_library("")
	if dest == null:
		return
	for clip_name in lib.get_animation_list():
		if not dest.has_animation(str(clip_name)):
			dest.add_animation(str(clip_name), lib.get_animation(str(clip_name)))


func _resolve_clips() -> void:
	var strike_b := ""
	var strike_c := ""
	for clip_name in _anim.get_animation_list():
		var name_s := str(clip_name)
		var lower := name_s.to_lower()
		if _anim_idle.is_empty() and lower.contains("idle"):
			_anim_idle = name_s
		elif lower == "strike":
			_anim_strike = name_s
		elif lower == "strike_b":
			strike_b = name_s
		elif lower == "strike_c":
			strike_c = name_s
	if not _anim_idle.is_empty():
		var idle_a := _anim.get_animation(_anim_idle)
		if idle_a != null:
			idle_a.loop_mode = Animation.LOOP_LINEAR
	for clip_name in _anim.get_animation_list():
		var name_s := str(clip_name)
		if name_s != _anim_idle:
			var act := _anim.get_animation(name_s)
			if act != null:
				act.loop_mode = Animation.LOOP_NONE
	if not _anim_strike.is_empty():
		_anim_strikes.append(_anim_strike)
	if not strike_b.is_empty():
		_anim_strikes.append(strike_b)
	if not strike_c.is_empty():
		_anim_strikes.append(strike_c)


func _play_clip(clip_name: String) -> void:
	if _anim == null or clip_name.is_empty() or not _anim.has_animation(clip_name):
		return
	_anim.stop()
	_anim.play(clip_name, 0.12)


func _on_anim_finished(clip_name: StringName) -> void:
	if _anim == null or _anim_idle.is_empty():
		return
	if str(clip_name) != _anim_idle:
		_anim.play(_anim_idle, 0.22)


func _trigger_vfx(color: Color, duration: float = 0.75) -> void:
	_vfx_color = color
	_vfx_duration = duration
	_vfx_timer = duration
	if _vfx_ring != null:
		_vfx_ring.visible = true
		_vfx_ring.scale = Vector3(0.45, 1.0, 0.45)
	if _vfx_pillar != null:
		_vfx_pillar.visible = true
		_vfx_pillar.scale = Vector3(0.7, 1.0, 0.7)


func _on_replay_pressed() -> void:
	AudioDirector.play_ui("ui_click")
	if not _last_preview_key.is_empty():
		preview_skill(_last_preview_key, _last_preview_skill)
	else:
		_trigger_vfx(MenuIcons.skill_accent(_current_class, {}), 0.65)
		_play_clip(_anim_strike)


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_x = mb.position.x
			_idle_resume_at = _time + 3.0
			if mb.double_click:
				_cam_focus = "full"
				_target_yaw = 0.22
				_target_zoom = DEFAULT_ZOOM
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_zoom = clampf(_target_zoom - 0.22, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_zoom = clampf(_target_zoom + 0.22, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_cam_focus = "full"
			_target_yaw = 0.22
			_target_zoom = DEFAULT_ZOOM
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_drag_x
		_last_drag_x = mm.position.x
		_target_yaw += dx * 0.012
		_idle_resume_at = _time + 3.0


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_time += delta

	# Smooth nation lighting & rune aura transition
	_nation_color = _nation_color.lerp(_target_nation_color, clampf(delta * 5.0, 0.0, 1.0))
	if _rim_light != null:
		_rim_light.light_color = _nation_color.lerp(Color.WHITE, 0.22)
	if _floor_light != null:
		_floor_light.light_color = _nation_color
	if _rune_ring_mat != null:
		var pulse := 1.7 + 0.45 * sin(_time * 2.4)
		_rune_ring_mat.albedo_color = Color(_nation_color.r, _nation_color.g, _nation_color.b, 0.85)
		_rune_ring_mat.emission = _nation_color
		_rune_ring_mat.emission_energy_multiplier = pulse

	# Gentle idle turntable drift when not dragging (paused during face close-up)
	if not _dragging and _cam_focus != "face" and _time > _idle_resume_at:
		_target_yaw += delta * 0.14
	_yaw = lerpf(_yaw, _target_yaw, clampf(delta * 10.0, 0.0, 1.0))
	if _turntable != null:
		_turntable.rotation.y = _yaw

	# Smooth camera zoom & face/body vertical framing
	_zoom = lerpf(_zoom, _target_zoom, clampf(delta * 8.0, 0.0, 1.0))
	if _camera != null:
		var h_mult := float(_appearance.get("height", 1.0))
		var close_t := clampf((DEFAULT_ZOOM - _zoom) / (DEFAULT_ZOOM - MIN_ZOOM), 0.0, 1.0)
		var target_cam_y := lerpf(1.36, 1.98 * h_mult, close_t)
		var target_look_y := lerpf(0.98 * h_mult, 1.93 * h_mult, close_t)
		_cam_y = lerpf(_cam_y, target_cam_y, clampf(delta * 8.0, 0.0, 1.0))
		_look_y = lerpf(_look_y, target_look_y, clampf(delta * 8.0, 0.0, 1.0))
		_camera.position = Vector3(0.0, _cam_y, _zoom)
		_camera.look_at_from_position(_camera.position, Vector3(0.0, _look_y, 0.0), Vector3.UP)
		if _face_light != null:
			_face_light.position = Vector3(0.72, 2.00 * h_mult, 0.95)
			_face_light.light_energy = close_t * 0.55

	# Orbiting 3D ether motes
	for m in _motes:
		var node := m["node"] as Node3D
		var ang := float(m["angle"]) + _time * float(m["speed"])
		var rad := float(m["radius"])
		var y := float(m["y"]) + sin(_time * 1.4 + float(m["phase"])) * 0.14
		node.position = Vector3(cos(ang) * rad, y, sin(ang) * rad)

	# Skill preview 3D VFX decay
	if _vfx_timer > 0.0:
		_vfx_timer = maxf(0.0, _vfx_timer - delta)
		var p := 1.0 - (_vfx_timer / maxf(_vfx_duration, 0.01))
		var fade := sin((1.0 - p) * PI * 0.5)
		if _vfx_ring != null:
			var sc := lerpf(0.55, 1.95, p)
			_vfx_ring.scale = Vector3(sc, 1.0, sc)
			_vfx_ring.position.y = lerpf(0.06, 0.45, p)
			_vfx_ring_mat.albedo_color = Color(_vfx_color.r, _vfx_color.g, _vfx_color.b, fade * 0.85)
		if _vfx_pillar != null:
			var psc := lerpf(0.72, 1.25, p)
			_vfx_pillar.scale = Vector3(psc, 1.0, psc)
			_vfx_pillar_mat.albedo_color = Color(_vfx_color.r, _vfx_color.g, _vfx_color.b, fade * 0.24)
		if _vfx_light != null:
			_vfx_light.light_color = _vfx_color.lerp(Color.WHITE, 0.35)
			_vfx_light.light_energy = fade * 4.2
		if _vfx_timer <= 0.0:
			if _vfx_ring != null:
				_vfx_ring.visible = false
			if _vfx_pillar != null:
				_vfx_pillar.visible = false
			if _vfx_light != null:
				_vfx_light.light_energy = 0.0
