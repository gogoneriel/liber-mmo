class_name MenuCharacterStage
extends Control
## Full-bleed atmospheric 3D hero stage behind the floating start-screen cards:
## renders the selected class's shipped tripo_* GLB + ClassGear weapons on a
## grand marble-and-gold Netheriel sanctuary dais against a twilight mountain
## horizon with nation-tinted rim lighting, 360-degree drag rotation, zoom,
## face close-up focus, and live skill animation + 3D VFX previews.

signal helmet_toggled(hide_helmet: bool)
signal gender_toggled(gender: String)

const MIN_ZOOM := 1.02
const MAX_ZOOM := 5.20
const DEFAULT_ZOOM := 4.45
const FACE_ZOOM := 1.28

const STAGE_BACKDROP_PATH := "res://assets/lore/spread_06_call.jpg"

var _backdrop_tex: TextureRect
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

var _yaw := 0.16
var _target_yaw := 0.16
var _zoom := DEFAULT_ZOOM
var _target_zoom := DEFAULT_ZOOM
var _cam_y := 1.48
var _look_y := 0.96
var _cam_focus := "full"
var _dragging := false
var _last_drag_x := 0.0
var _idle_resume_at := 0.0
var _vfx_timer := 0.0
var _vfx_duration := 0.75
var _vfx_color := MenuTheme.GOLD
var _time := 0.0

var _skill_banner_panel: PanelContainer
var _skill_banner_lbl: Label
var _skill_banner_timer := 0.0
var _lang := "pt-BR"
var _last_preview_key := ""
var _last_preview_skill: Dictionary = {}
var _identity_locked := false
var _hero_visible := true


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()


func _build_ui() -> void:
	# Painted twilight Netheriel vista behind the transparent 3D hero stage
	var bg_base := ColorRect.new()
	bg_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_base.color = Color(0.04, 0.05, 0.10, 1.0)
	bg_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_base)

	_backdrop_tex = TextureRect.new()
	_backdrop_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(STAGE_BACKDROP_PATH):
		_backdrop_tex.texture = load(STAGE_BACKDROP_PATH) as Texture2D
	add_child(_backdrop_tex)

	# Subtle atmospheric dark-indigo veil so the 3D hero silhouette pops cleanly
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.045, 0.048, 0.095, 0.24)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_vp_container.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_vp_container.gui_input.connect(_on_stage_input)
	add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp_container.add_child(_viewport)

	_build_3d_scene()

	# Subtle top-center skill preview pill (only visible while previewing a skill)
	var banner_anchor := HBoxContainer.new()
	banner_anchor.anchor_left = 0.0
	banner_anchor.anchor_right = 1.0
	banner_anchor.anchor_top = 0.0
	banner_anchor.anchor_bottom = 0.0
	banner_anchor.offset_top = 62
	banner_anchor.offset_bottom = 96
	banner_anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner_anchor)

	_skill_banner_panel = PanelContainer.new()
	_skill_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_banner_panel.visible = false
	_skill_banner_panel.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.055, 0.068, 0.115, 0.88),
		MenuTheme.GOLD,
		16,
		1,
		16,
		5
	))
	_skill_banner_lbl = MenuTheme.make_label("", 12, MenuTheme.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_skill_banner_panel.add_child(_skill_banner_lbl)
	banner_anchor.add_child(_skill_banner_panel)


func _build_3d_scene() -> void:
	_stage_root = Node3D.new()
	_viewport.add_child(_stage_root)

	# Atmospheric Netheriel twilight sky (indigo zenith -> warm rose-gold horizon)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.085, 0.105, 0.255)
	sky_mat.sky_horizon_color = Color(0.64, 0.36, 0.42)
	sky_mat.sky_curve = 0.22
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.ground_bottom_color = Color(0.045, 0.052, 0.10)
	sky_mat.ground_horizon_color = Color(0.32, 0.22, 0.33)
	sky_mat.ground_curve = 0.18
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_color = Color(0.48, 0.46, 0.62, 1.0)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.30
	env.glow_bloom = 0.06
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage_root.add_child(world_env)

	# Camera framing hero + grand sanctuary dais with space for floating panels
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.position = Vector3(0.0, _cam_y, DEFAULT_ZOOM)
	_camera.look_at_from_position(_camera.position, Vector3(0.0, _look_y, 0.0), Vector3.UP)
	_stage_root.add_child(_camera)

	# Horizon sunset sun (drives the sky sun glow behind the hero + warm golden rim)
	var horizon_sun := DirectionalLight3D.new()
	horizon_sun.light_color = Color(1.0, 0.78, 0.52)
	horizon_sun.light_energy = 0.75
	horizon_sun.rotation_degrees = Vector3(-9.0, 166.0, 0.0)
	_stage_root.add_child(horizon_sun)

	# Primary front-right hero key light (light-only so it does not draw a second sun)
	var key := DirectionalLight3D.new()
	key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.light_color = Color(1.0, 0.94, 0.86)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-34.0, 30.0, 0.0)
	_stage_root.add_child(key)

	# Cool twilight front-left fill light
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.62, 0.74, 1.0)
	fill.light_energy = 0.78
	fill.omni_range = 10.0
	fill.position = Vector3(-2.8, 2.4, 2.4)
	_stage_root.add_child(fill)

	# Nation-colored rim light behind hero
	_rim_light = OmniLight3D.new()
	_rim_light.light_color = _nation_color.lerp(Color.WHITE, 0.25)
	_rim_light.light_energy = 2.8
	_rim_light.omni_range = 9.0
	_rim_light.position = Vector3(2.0, 2.1, -2.0)
	_stage_root.add_child(_rim_light)

	# Subtle nation dais floor glow
	_floor_light = OmniLight3D.new()
	_floor_light.light_color = _nation_color
	_floor_light.light_energy = 1.35
	_floor_light.omni_range = 6.5
	_floor_light.position = Vector3(0.0, 0.4, 1.2)
	_stage_root.add_child(_floor_light)

	# Soft 3/4 portrait beauty light (fades in during Face close-up)
	_face_light = OmniLight3D.new()
	_face_light.light_color = Color(1.0, 0.93, 0.86)
	_face_light.light_energy = 0.0
	_face_light.omni_range = 3.8
	_face_light.position = Vector3(0.72, 2.02, 0.95)
	_stage_root.add_child(_face_light)

	# Skill VFX transient flash light
	_vfx_light = OmniLight3D.new()
	_vfx_light.light_color = MenuTheme.GOLD
	_vfx_light.light_energy = 0.0
	_vfx_light.omni_range = 7.5
	_vfx_light.position = Vector3(0.0, 1.25, 0.85)
	_stage_root.add_child(_vfx_light)

	# Turntable pivot
	_turntable = Node3D.new()
	_stage_root.add_child(_turntable)

	_build_sanctuary_pedestal()

	# Skill preview VFX shockwave ring + arcane energy pillar
	_vfx_ring_mat = StandardMaterial3D.new()
	_vfx_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfx_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfx_ring_mat.albedo_color = Color(1.0, 0.85, 0.4, 0.0)
	_vfx_ring = MeshInstance3D.new()
	var vr := TorusMesh.new()
	vr.inner_radius = 0.78
	vr.outer_radius = 0.92
	vr.rings = 32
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
	vp.top_radius = 0.88
	vp.bottom_radius = 0.78
	vp.height = 2.4
	vp.cap_top = false
	vp.cap_bottom = false
	_vfx_pillar.mesh = vp
	_vfx_pillar.material_override = _vfx_pillar_mat
	_vfx_pillar.position = Vector3(0.0, 1.2, 0.0)
	_vfx_pillar.visible = false
	_stage_root.add_child(_vfx_pillar)

	# Floating 3D golden/ether motes drifting around the dais
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.013
	mote_mesh.height = 0.026
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in 18:
		var m := MeshInstance3D.new()
		m.mesh = mote_mesh
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.albedo_color = Color(1.0, 0.90, 0.58, 0.72) if i % 2 == 0 else Color(0.70, 0.84, 1.0, 0.58)
		m.material_override = mm
		_stage_root.add_child(m)
		_motes.append({
			"node": m,
			"angle": rng.randf_range(0.0, TAU),
			"radius": rng.randf_range(1.65, 2.85),
			"y": rng.randf_range(0.25, 2.35),
			"speed": rng.randf_range(0.14, 0.40),
			"phase": rng.randf_range(0.0, TAU),
		})

	_hero_holder = Node3D.new()
	_turntable.add_child(_hero_holder)
	refresh_eth_companion(Game.eth_equipped)


func _build_sanctuary_pedestal() -> void:
	# Light carved sanctuary marble top + deep obsidian lower tiers + burnished gold trim
	var marble_mat := StandardMaterial3D.new()
	marble_mat.albedo_color = Color(0.80, 0.78, 0.74)
	marble_mat.roughness = 0.42
	marble_mat.metallic = 0.08

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.14, 0.15, 0.21)
	stone_mat.roughness = 0.65
	stone_mat.metallic = 0.16

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.94, 0.77, 0.34)
	gold_mat.metallic = 0.86
	gold_mat.roughness = 0.24

	# Top carved dais (top sits flush at y = 0.0)
	var top_dais := MeshInstance3D.new()
	var top_cyl := CylinderMesh.new()
	top_cyl.top_radius = 1.62
	top_cyl.bottom_radius = 1.70
	top_cyl.height = 0.20
	top_cyl.radial_segments = 36
	top_dais.mesh = top_cyl
	top_dais.material_override = marble_mat
	top_dais.position = Vector3(0.0, -0.10, 0.0)
	_turntable.add_child(top_dais)

	# Mid tier
	var mid_dais := MeshInstance3D.new()
	var mid_cyl := CylinderMesh.new()
	mid_cyl.top_radius = 1.98
	mid_cyl.bottom_radius = 2.08
	mid_cyl.height = 0.26
	mid_cyl.radial_segments = 36
	mid_dais.mesh = mid_cyl
	mid_dais.material_override = stone_mat
	mid_dais.position = Vector3(0.0, -0.33, 0.0)
	_turntable.add_child(mid_dais)

	# Deep foundation plinth
	var base_dais := MeshInstance3D.new()
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 2.38
	base_cyl.bottom_radius = 2.58
	base_cyl.height = 0.44
	base_cyl.radial_segments = 36
	base_dais.mesh = base_cyl
	base_dais.material_override = stone_mat
	base_dais.position = Vector3(0.0, -0.68, 0.0)
	_turntable.add_child(base_dais)

	# Burnished gold pedestal rims (top + mid step)
	for rim_spec in [Vector3(1.56, 1.64, -0.01), Vector3(1.94, 2.02, -0.21)]:
		var gold_rim := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = float(rim_spec.x)
		torus.outer_radius = float(rim_spec.y)
		torus.rings = 48
		torus.ring_segments = 12
		gold_rim.mesh = torus
		gold_rim.material_override = gold_mat
		gold_rim.position = Vector3(0.0, float(rim_spec.z), 0.0)
		_turntable.add_child(gold_rim)

	# Glowing nation rune aura ring inset on the sanctuary floor
	_rune_ring_mat = StandardMaterial3D.new()
	_rune_ring_mat.albedo_color = _nation_color
	_rune_ring_mat.emission_enabled = true
	_rune_ring_mat.emission = _nation_color
	_rune_ring_mat.emission_energy_multiplier = 1.9
	_rune_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rune_ring_mat.albedo_color.a = 0.85
	_inner_ring = MeshInstance3D.new()
	var inner_t := TorusMesh.new()
	inner_t.inner_radius = 1.18
	inner_t.outer_radius = 1.24
	inner_t.rings = 48
	inner_t.ring_segments = 8
	_inner_ring.mesh = inner_t
	_inner_ring.material_override = _rune_ring_mat
	_inner_ring.position = Vector3(0.0, 0.012, 0.0)
	_turntable.add_child(_inner_ring)


func set_hero_visible(show_hero: bool) -> void:
	_hero_visible = show_hero
	if _hero_holder != null:
		_hero_holder.visible = show_hero
	if _skill_banner_panel != null and not show_hero:
		_skill_banner_panel.visible = false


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


func set_appearance(raw: Dictionary) -> void:
	var next := CharacterAppearance.sanitize(raw)
	var gender_changed := str(next.get("gender", "male")) != str(_appearance.get("gender", "male"))
	_appearance = next
	if gender_changed and not _current_class.is_empty():
		_mount_class_model(_current_class)
	elif _model != null and is_instance_valid(_model):
		_model.scale = CharacterAppearance.body_scale(Vector3(2.2, 2.2, 2.2), _appearance)
		if _rig != null and is_instance_valid(_rig):
			_rig.apply_appearance(_appearance)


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
		_target_yaw = 0.16
		_idle_resume_at = _time + 3.0


func set_identity_locked(locked: bool, _tip: String = "") -> void:
	_identity_locked = locked


func set_nation(faction_code: String) -> void:
	_target_nation_color = Game.nation_color(faction_code)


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
	if play_flourish:
		_trigger_vfx(MenuIcons.skill_accent(normalized, {}), 0.65)
		_play_clip(_anim_strike)


func preview_skill(skill_key: String, skill: Dictionary) -> void:
	# Clicking a skill plays its effect on the stage. It does not equip,
	# unlock, or choose a branch. Those happen in game, by level, and a
	# branch stays until a gold respec.
	_last_preview_key = skill_key
	_last_preview_skill = skill.duplicate(true)
	var accent := MenuIcons.skill_accent(_current_class, skill)
	_trigger_vfx(accent, 0.85)
	if _eth_companion != null and is_instance_valid(_eth_companion):
		_eth_companion.pulse_attack(true)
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
	if skill_key == "golpe":
		AudioDirector.play_ui(AudioDirector.golpe_cue(_current_class))
	else:
		AudioDirector.play_ui(AudioDirector.cast_cue(_current_class, skill_key))
	if _skill_banner_panel != null and _skill_banner_lbl != null and _hero_visible:
		var sname := str(skill.get("name", "Golpe"))
		_skill_banner_lbl.text = "%s  ·  %s" % [Locale.line(_lang, "skill_previewing"), sname]
		_skill_banner_panel.visible = true
		_skill_banner_timer = 2.8


func replay_pose() -> void:
	AudioDirector.play_ui("ui_click")
	if not _last_preview_key.is_empty():
		preview_skill(_last_preview_key, _last_preview_skill)
	else:
		_trigger_vfx(MenuIcons.skill_accent(_current_class, {}), 0.65)
		_play_clip(_anim_strike)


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

	ClassGear.attach(_model, str(spec["code"]))
	_rig = CharacterRig.attach(_model, str(spec["code"]), _appearance)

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


func _on_stage_input(event: InputEvent) -> void:
	if not _hero_visible:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_x = mb.position.x
			_idle_resume_at = _time + 3.0
			if mb.double_click:
				_cam_focus = "full"
				_target_yaw = 0.16
				_target_zoom = DEFAULT_ZOOM
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_zoom = clampf(_target_zoom - 0.24, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_zoom = clampf(_target_zoom + 0.24, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_cam_focus = "full"
			_target_yaw = 0.16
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

	if _skill_banner_timer > 0.0:
		_skill_banner_timer = maxf(0.0, _skill_banner_timer - delta)
		if _skill_banner_timer <= 0.0 and _skill_banner_panel != null:
			_skill_banner_panel.visible = false

	# Smooth nation lighting & rune aura transition
	_nation_color = _nation_color.lerp(_target_nation_color, clampf(delta * 5.0, 0.0, 1.0))
	if _rim_light != null:
		_rim_light.light_color = _nation_color.lerp(Color.WHITE, 0.22)
	if _floor_light != null:
		_floor_light.light_color = _nation_color
	if _rune_ring_mat != null:
		var pulse := 1.65 + 0.45 * sin(_time * 2.2)
		_rune_ring_mat.albedo_color = Color(_nation_color.r, _nation_color.g, _nation_color.b, 0.85)
		_rune_ring_mat.emission = _nation_color
		_rune_ring_mat.emission_energy_multiplier = pulse

	# Gentle idle turntable drift when not dragging (paused during face close-up)
	if not _dragging and _cam_focus != "face" and _time > _idle_resume_at:
		_target_yaw += delta * 0.11
	_yaw = lerpf(_yaw, _target_yaw, clampf(delta * 10.0, 0.0, 1.0))
	if _turntable != null:
		_turntable.rotation.y = _yaw

	# Smooth camera zoom & face/body vertical framing
	_zoom = lerpf(_zoom, _target_zoom, clampf(delta * 8.0, 0.0, 1.0))
	if _camera != null:
		var h_mult := float(_appearance.get("height", 1.0))
		var close_t := clampf((DEFAULT_ZOOM - _zoom) / (DEFAULT_ZOOM - MIN_ZOOM), 0.0, 1.0)
		var target_cam_y := lerpf(1.48, 1.98 * h_mult, close_t)
		var target_look_y := lerpf(0.96 * h_mult, 1.93 * h_mult, close_t)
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
			var sc := lerpf(0.55, 2.05, p)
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
