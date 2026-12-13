class_name CharacterHead
extends Node3D
## Modular 3D head+hair bust mounted on a class skeleton's `mixamorig:Head` bone.
##
## Loads sculpted AAA Tripo PBR Head+Hair busts from
## `res://assets/characters/heads/{gender}_{face}.glb` when present and applies
## a code-defined luminance-preserving PBR ShaderMaterial (preserving Tripo's
## Normal + ORM textures while recoloring Skin, Hair, and Eyes via baked vertex
## COLOR_0 masks). The tapered anatomical neck seats inside the cleaned Body
## armor neckline with no procedural Cylinder/Torus gorget. Falls back to a
## parametric procedural sculpt if a GLB asset is not yet imported.

const HEAD_SCENE_DIR := "res://assets/characters/heads"
const PRESERVE_ALBEDO_HEADS := ["male_6"]

## Per-(class) anatomical head center Y (normalized 0..1 GLB space) and forward
## / scale so the bare head sits lower inside every class armor neckline at
## heroic MMO proportions (~7.2-7.5 heads male, ~7.5-7.8 female). Gender-aware
## overrides live in CLASS_ANCHORS_GENDER when opposite-gender bodies ship.
const CLASS_ANCHORS := {
	"tripo_paladin": {"head_y": 0.878, "fwd": 0.006, "scale": 0.98},
	"tripo_warrior": {"head_y": 0.900, "fwd": 0.008, "scale": 1.00},
	"tripo_assassin": {"head_y": 0.894, "fwd": 0.006, "scale": 0.97},
	"tripo_archer": {"head_y": 0.890, "fwd": 0.006, "scale": 0.97},
	"tripo_white_mage": {"head_y": 0.898, "fwd": 0.010, "scale": 0.97},
	"tripo_black_mage": {"head_y": 0.894, "fwd": 0.008, "scale": 0.98},
}

## Optional per-gender overrides (key = "tripo_<class>|<male|female>").
const CLASS_ANCHORS_GENDER := {
	"tripo_paladin|female": {"head_y": 0.866, "fwd": 0.006, "scale": 0.99},
	"tripo_warrior|female": {"head_y": 0.892, "fwd": 0.008, "scale": 0.99},
	"tripo_assassin|male": {"head_y": 0.890, "fwd": 0.006, "scale": 0.99},
	"tripo_archer|male": {"head_y": 0.886, "fwd": 0.006, "scale": 0.99},
	"tripo_white_mage|male": {"head_y": 0.894, "fwd": 0.010, "scale": 0.99},
	"tripo_black_mage|female": {"head_y": 0.878, "fwd": 0.008, "scale": 0.99},
}

## Per-face fit on top of class anchors. Likeness busts (mustache / fuller jaw)
## need a smaller scale and higher seat so the chin clears armor collars.
## scale is a multiplier; head_y / fwd are additive deltas in rig units.
const FACE_FIT := {
	"male_6": {"scale": 0.90, "head_y": -0.004, "fwd": 0.0},
}

static var _shared_pbr_shader_opaque: Shader
static var _shared_pbr_shader_alpha: Shader

var _mesh_code := ""
var _appearance: Dictionary = CharacterAppearance.defaults()
var _content_root: Node3D
var _loaded_key := ""
var _tripo_shader_mats: Array[ShaderMaterial] = []
var _is_alpha_shader := false
var _body_root: Node3D
var _slot: BoneAttachment3D
var _base_local_unit_xform := Transform3D.IDENTITY
var _anchor_scale := 0.88

# Procedural fallback materials (used only when Tripo head GLB is missing)
var _skin_mat: StandardMaterial3D
var _lip_mat: StandardMaterial3D
var _hair_mat: StandardMaterial3D
var _brow_mat: StandardMaterial3D
var _iris_mat: StandardMaterial3D
var _sclera_mat: StandardMaterial3D
var _pupil_mat: StandardMaterial3D


static func tripo_head_path(gender: String, face_idx: int) -> String:
	var g := "female" if gender == "female" else "male"
	var f := clampi(face_idx, 0, CharacterAppearance.face_count_for_gender(g) - 1)
	return "%s/%s_%d.glb" % [HEAD_SCENE_DIR, g, f]


static func has_tripo_head(gender: String, face_idx: int) -> bool:
	return ResourceLoader.exists(tripo_head_path(gender, face_idx))


static func preserves_albedo(gender: String, face_idx: int) -> bool:
	var g := "female" if gender == "female" else "male"
	var f := clampi(face_idx, 0, CharacterAppearance.face_count_for_gender(g) - 1)
	return ("%s_%d" % [g, f]) in PRESERVE_ALBEDO_HEADS

static func resolve_anchor(mesh_code: String, gender: String = "male", face_idx: int = 0) -> Dictionary:
	var g := "female" if gender == "female" else "male"
	var keyed := "%s|%s" % [mesh_code, g]
	var base: Dictionary
	if CLASS_ANCHORS_GENDER.has(keyed):
		base = CLASS_ANCHORS_GENDER[keyed]
	else:
		base = CLASS_ANCHORS.get(mesh_code, {"head_y": 0.890, "fwd": 0.006, "scale": 0.98})
	var face_i := clampi(face_idx, 0, CharacterAppearance.face_count_for_gender(g) - 1)
	var fit_key := "%s_%d" % [g, face_i]
	if not FACE_FIT.has(fit_key):
		return base
	var fit: Dictionary = FACE_FIT[fit_key]
	var out := {
		"head_y": float(base.get("head_y", 0.890)) + float(fit.get("head_y", 0.0)),
		"fwd": float(base.get("fwd", 0.006)) + float(fit.get("fwd", 0.0)),
		"scale": float(base.get("scale", 0.98)) * float(fit.get("scale", 1.0)),
	}
	return out

static func attach(body: Node3D, mesh_code: String, appearance: Dictionary) -> CharacterHead:
	if body == null:
		return null
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return null
	var head_bone := _find_bone(skel, "Head")
	if head_bone < 0:
		return null
	var neck_bone := _find_bone(skel, "Neck")

	var slot := skel.get_node_or_null("CharacterHeadSlot") as BoneAttachment3D
	if slot == null:
		slot = BoneAttachment3D.new()
		slot.name = "CharacterHeadSlot"
		skel.add_child(slot)
	slot.bone_name = skel.get_bone_name(head_bone)
	slot.bone_idx = head_bone

	var existing := slot.get_node_or_null("CharacterHead") as CharacterHead
	if existing != null:
		existing._mesh_code = mesh_code
		existing._body_root = body
		existing._slot = slot
		existing.apply_appearance(appearance)
		return existing

	var head := CharacterHead.new()
	head.name = "CharacterHead"
	head._mesh_code = mesh_code
	head._body_root = body
	head._slot = slot
	head.process_priority = 100
	var clean_app := CharacterAppearance.sanitize(appearance)
	var gender := str(clean_app.get("gender", "male"))
	var face_i := int(clean_app.get("face", 0))
	var anchor_cfg: Dictionary = resolve_anchor(mesh_code, gender, face_i)
	head._anchor_scale = float(anchor_cfg.get("scale", 0.98))
	head._base_local_unit_xform = _head_local_frame(skel, head_bone, neck_bone, mesh_code, gender, 1.0, face_i)
	head.transform = _head_local_frame(skel, head_bone, neck_bone, mesh_code, gender, head._anchor_scale, face_i)
	slot.add_child(head)
	head.apply_appearance(appearance)
	head._sync_isotropic_transform()
	return head


func _process(_delta: float) -> void:
	_sync_isotropic_transform()


## Keep the Tripo head strictly orthonormal with 1:1:1 isotropic world scale
## regardless of non-uniform Height/Weight/Gender torso bone scaling so faces
## never squash, stretch, or shear on any slider combination or animation frame.
func _sync_isotropic_transform() -> void:
	if _slot == null or not is_instance_valid(_slot) or not is_inside_tree():
		return
	var raw_xform := _slot.global_transform * _base_local_unit_xform
	var ortho := raw_xform.basis.orthonormalized()
	var h := clampf(float(_appearance.get("height", 1.0)), CharacterAppearance.HEIGHT_MIN, CharacterAppearance.HEIGHT_MAX)
	var world_base := 1.0
	if _body_root != null and is_instance_valid(_body_root) and _body_root.is_inside_tree():
		world_base = _body_root.global_transform.basis.y.length() / maxf(0.1, h)
	else:
		world_base = raw_xform.basis.y.length()
	var head_h_curve := clampf(pow(h, 0.52), 0.88, 1.12)
	var uniform_s := maxf(0.05, world_base * _anchor_scale * head_h_curve)
	global_transform = Transform3D(ortho.scaled(Vector3(uniform_s, uniform_s, uniform_s)), raw_xform.origin)


static func _find_bone(skel: Skeleton3D, short_name: String) -> int:
	var idx := skel.find_bone("mixamorig:" + short_name)
	if idx < 0:
		idx = skel.find_bone("mixamorig_" + short_name)
	return idx


## Canonical model-space head frame transformed into mixamorig:Head bone space:
## +Z faces forward (model +X), +Y points straight up, +X points to character's left.
static func _head_local_frame(skel: Skeleton3D, head_bone: int, neck_bone: int, mesh_code: String, gender: String = "male", scale_override: float = -1.0, face_idx: int = 0) -> Transform3D:
	var head_rest := skel.get_bone_global_rest(head_bone)
	var neck_origin := skel.get_bone_global_rest(neck_bone).origin if neck_bone >= 0 else head_rest.origin
	var anchor_cfg: Dictionary = resolve_anchor(mesh_code, gender, face_idx)
	var head_y := float(anchor_cfg.get("head_y", 0.890))
	var fwd := float(anchor_cfg.get("fwd", 0.006))
	var s := scale_override if scale_override > 0.0 else float(anchor_cfg.get("scale", 0.98))

	var origin := Vector3(neck_origin.x + fwd, head_y, neck_origin.z)
	var basis := Basis(
		Vector3(0.0, 0.0, -1.0) * s,
		Vector3(0.0, 1.0, 0.0) * s,
		Vector3(1.0, 0.0, 0.0) * s
	)
	return head_rest.affine_inverse() * Transform3D(basis, origin)


## Code-defined PBR region-tinting shader (keeps scripts/ strictly .gd-only).
## Uses a strictly opaque shader by default (zero ALPHA token, guaranteeing
## hardware Z-buffer depth sorting on Vulkan, D3D11/12, and OpenGL/Compatibility)
## and swaps to an alpha-blended variant only while stealth/invuln is active.
static func _get_pbr_shader(with_alpha: bool = false) -> Shader:
	if with_alpha and _shared_pbr_shader_alpha != null:
		return _shared_pbr_shader_alpha
	if not with_alpha and _shared_pbr_shader_opaque != null:
		return _shared_pbr_shader_opaque
	var render_line := (
		"render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;"
		if with_alpha
		else "render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;"
	)
	var alpha_block := "\n\tALPHA = clamp(u_alpha, 0.0, 1.0);" if with_alpha else ""
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
%s

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_g, filter_linear_mipmap, repeat_enable;
uniform sampler2D metallic_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_tex = false;
uniform bool has_roughness_tex = false;
uniform bool has_metallic_tex = false;
uniform float base_roughness = 0.68;
uniform float base_metallic = 0.0;
uniform float normal_strength = 0.85;

uniform vec4 u_skin_tint : source_color = vec4(0.89, 0.72, 0.60, 1.0);
uniform vec4 u_hair_tint : source_color = vec4(0.18, 0.14, 0.11, 1.0);
uniform vec4 u_eye_tint : source_color = vec4(0.24, 0.56, 0.96, 1.0);
uniform float u_preserve_albedo = 0.0;
uniform float u_damage_tint = 0.0;
uniform float u_dead_darken = 0.0;
uniform float u_alpha = 1.0;
uniform float u_clone_rim = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-5;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	// Convert linear texture sample to sRGB before HSV classification so hue/sat match source art
	vec3 base_srgb = pow(max(base, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 hsv = rgb2hsv(base_srgb);
	float hue = hsv.x;
	float sat = hsv.y;
	float val = hsv.z;

	// Spatial vertex priors baked by tools/prep_tripo_head.py:
	//   COLOR.r = skin, COLOR.g = hair, COLOR.b = eye zone, COLOR.a = neck-clean (1=keep albedo, 0=force skin)
	vec3 prior = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	float neck_clean = clamp(COLOR.a, 0.0, 1.0);
	float eye_zone = prior.b;

	// 1. Razor-sharp 2K per-pixel sapphire iris detection inside orbital eye zone
	float blue_hue = smoothstep(0.49, 0.55, hue) * (1.0 - smoothstep(0.69, 0.75, hue));
	float eye_m = eye_zone * blue_hue * smoothstep(0.18, 0.34, sat) * smoothstep(0.16, 0.30, val);
	float sclera_m = eye_zone * (1.0 - smoothstep(0.12, 0.22, sat)) * smoothstep(0.56, 0.76, val);
	float keep_eye = clamp(eye_m + sclera_m, 0.0, 1.0);

	// 2. Per-pixel hairline refinement gated by spatial hair prior
	float is_warm = clamp((1.0 - smoothstep(0.10, 0.16, hue)) + smoothstep(0.90, 0.96, hue), 0.0, 1.0);
	float px_skin = is_warm * smoothstep(0.10, 0.22, sat) * smoothstep(0.16, 0.30, val);
	float px_hair = (1.0 - smoothstep(0.12, 0.24, sat)) * smoothstep(0.08, 0.22, val);

	float hair_m = clamp(prior.g * mix(0.62, 1.0, px_hair) + smoothstep(0.16, 0.55, prior.g) * px_hair * 0.42, 0.0, 1.0);
	float skin_m = clamp(max(prior.r, (1.0 - prior.g) * px_skin) * (1.0 - hair_m), 0.0, 1.0);
	// Force lower-neck / collar rim into skin (eliminates baked white shirt / mannequin rim)
	float force_skin = (1.0 - neck_clean) * (1.0 - keep_eye);
	skin_m = clamp(max(skin_m, force_skin), 0.0, 1.0);
	hair_m *= (1.0 - keep_eye) * (1.0 - force_skin);
	skin_m *= (1.0 - keep_eye);

	// Soft highlight compression so fair skins never blow out under studio lights
	float base_luma = max(0.015, dot(base, vec3(0.2126, 0.7152, 0.0722)));
	float soft_luma = base_luma / (base_luma + 0.55);
	vec3 ref_skin_lin = vec3(0.64, 0.43, 0.33);
	vec3 skin_ratio = clamp(base / ref_skin_lin, vec3(0.18), vec3(1.18));
	vec3 skin_shade = mix(vec3(soft_luma * 1.35), skin_ratio * soft_luma * 1.55, 0.55);
	// Warm shadow depth under jaw / cheek hollows
	skin_shade = mix(skin_shade, skin_shade * vec3(0.92, 0.78, 0.70), clamp(1.0 - soft_luma * 1.6, 0.0, 0.35));
	vec3 skin_col = u_skin_tint.rgb * skin_shade;

	float hair_shade = clamp(soft_luma * 2.2, 0.12, 1.35);
	vec3 hair_col = u_hair_tint.rgb * hair_shade;

	float iris_luma = clamp(base_luma / 0.28, 0.22, 1.35);
	vec3 eye_col = u_eye_tint.rgb * iris_luma;

	float sum_m = skin_m + hair_m + eye_m;
	vec3 col = base;
	if (u_preserve_albedo < 0.5) {
		if (sum_m > 0.001) {
			float w_sum = max(1.0, sum_m);
			vec3 blended = (skin_col * skin_m + hair_col * hair_m + eye_col * eye_m) / w_sum;
			col = mix(base, blended, clamp(sum_m, 0.0, 1.0));
		}
		// Extra neck-clean pass: replace residual bright collar albedo with tinted skin
		col = mix(u_skin_tint.rgb * soft_luma * 1.15, col, mix(0.35, 1.0, neck_clean));
	}

	// Combat states (low-HP blood stain & death darkening)
	col = mix(col, vec3(0.42, 0.04, 0.04), clamp(u_damage_tint, 0.0, 1.0) * 0.55);
	col *= mix(1.0, 0.25, clamp(u_dead_darken, 0.0, 1.0));

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));

	// Velvety matte skin roughness & soft specular (no wet plastic sheen)
	float r_val = base_roughness;
	if (has_roughness_tex) {
		r_val = texture(roughness_tex, UV).g * base_roughness;
	}
	if (u_preserve_albedo > 0.5) {
		r_val = clamp(max(r_val, 0.62), 0.52, 0.90);
		ROUGHNESS = r_val;
		SPECULAR = 0.24;
	} else {
		r_val = mix(r_val, clamp(max(r_val, 0.64), 0.64, 0.92), skin_m);
		r_val = mix(r_val, clamp(max(r_val, 0.48), 0.48, 0.80), hair_m);
		r_val = mix(r_val, 0.18, keep_eye);
		ROUGHNESS = clamp(r_val, 0.14, 0.96);
		SPECULAR = mix(0.34, 0.22, skin_m);
	}

	float m_val = base_metallic;
	if (has_metallic_tex) {
		m_val = texture(metallic_tex, UV).b * base_metallic;
	}
	METALLIC = u_preserve_albedo > 0.5 ? 0.0 : clamp(m_val * (1.0 - clamp(skin_m + hair_m, 0.0, 1.0)), 0.0, 1.0);

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}

	vec3 em = (u_preserve_albedo > 0.5 ? vec3(0.0) : (u_eye_tint.rgb * 0.24 * eye_m * (1.0 - u_dead_darken)));
	em += vec3(0.28, 0.34, 0.52) * 0.12 * clamp(u_clone_rim, 0.0, 1.0);
	EMISSION = em;%s
}
""" % [render_line, alpha_block]
	if with_alpha:
		_shared_pbr_shader_alpha = sh
	else:
		_shared_pbr_shader_opaque = sh
	return sh


func apply_appearance(raw: Dictionary) -> void:
	_appearance = CharacterAppearance.sanitize(raw)
	_ensure_materials()
	_update_material_colors()
	var gender := str(_appearance["gender"])
	var face_idx := int(_appearance["face"])
	var anchor_cfg: Dictionary = resolve_anchor(_mesh_code, gender, face_idx)
	_anchor_scale = float(anchor_cfg.get("scale", 0.98))
	if _slot != null and is_instance_valid(_slot):
		var skel := _slot.get_parent() as Skeleton3D
		if skel != null:
			var head_bone := _find_bone(skel, "Head")
			var neck_bone := _find_bone(skel, "Neck")
			if head_bone >= 0:
				_base_local_unit_xform = _head_local_frame(skel, head_bone, neck_bone, _mesh_code, gender, 1.0, face_idx)

	var tripo_path := tripo_head_path(gender, face_idx)
	var use_tripo := ResourceLoader.exists(tripo_path)
	var next_key := ("tripo:" + tripo_path) if use_tripo else ("proc:%s:%d:%d:%d" % [
		gender, face_idx, int(_appearance["hair"]), int(_appearance["facial_hair"]),
	])

	if next_key == _loaded_key and _content_root != null and is_instance_valid(_content_root):
		_update_tripo_shader_uniforms()
		_sync_isotropic_transform()
		return

	_loaded_key = next_key
	_rebuild_geometry(use_tripo, tripo_path)
	_sync_isotropic_transform()


func set_combat_visual(alive: bool, ghost: bool, invuln: bool, damage_lost: float, ally_clone_rim: bool) -> void:
	var dead_f := 0.0 if alive else 1.0
	var alpha_f := 1.0
	if alive and ghost:
		alpha_f = 0.35
	elif alive and invuln:
		alpha_f = 0.55
	var dmg_f := clampf(damage_lost, 0.0, 1.0) if (alive and not ghost and not invuln) else 0.0
	var rim_f := 1.0 if ally_clone_rim else 0.0
	var want_alpha := alpha_f < 0.99
	var swap_shader := (want_alpha != _is_alpha_shader)
	_is_alpha_shader = want_alpha
	var target_sh := _get_pbr_shader(_is_alpha_shader) if swap_shader else null

	for sm in _tripo_shader_mats:
		if sm == null:
			continue
		if swap_shader and target_sh != null:
			sm.shader = target_sh
		sm.set_shader_parameter("u_dead_darken", dead_f)
		sm.set_shader_parameter("u_alpha", alpha_f)
		sm.set_shader_parameter("u_damage_tint", dmg_f)
		sm.set_shader_parameter("u_clone_rim", rim_f)


func _ensure_materials() -> void:
	if _skin_mat != null:
		return
	_skin_mat = StandardMaterial3D.new()
	_skin_mat.roughness = 0.58
	_skin_mat.metallic = 0.02

	_lip_mat = StandardMaterial3D.new()
	_lip_mat.roughness = 0.42
	_lip_mat.metallic = 0.02

	_hair_mat = StandardMaterial3D.new()
	_hair_mat.roughness = 0.46
	_hair_mat.metallic = 0.10

	_brow_mat = StandardMaterial3D.new()
	_brow_mat.roughness = 0.65
	_brow_mat.metallic = 0.04

	_iris_mat = StandardMaterial3D.new()
	_iris_mat.roughness = 0.18
	_iris_mat.metallic = 0.12
	_iris_mat.emission_enabled = true
	_iris_mat.emission_energy_multiplier = 0.35

	_sclera_mat = StandardMaterial3D.new()
	_sclera_mat.albedo_color = Color(0.95, 0.94, 0.92)
	_sclera_mat.roughness = 0.22

	_pupil_mat = StandardMaterial3D.new()
	_pupil_mat.albedo_color = Color(0.04, 0.04, 0.06)
	_pupil_mat.roughness = 0.12


func _update_material_colors() -> void:
	var skin := CharacterAppearance.skin_color(_appearance)
	var hair := CharacterAppearance.hair_color(_appearance)
	var eyes := CharacterAppearance.eye_color(_appearance)
	var is_female := str(_appearance["gender"]) == "female"

	_skin_mat.albedo_color = skin
	var lip_target := Color(0.68, 0.26, 0.28) if is_female else Color(0.56, 0.30, 0.27)
	_lip_mat.albedo_color = skin.lerp(lip_target, 0.50 if is_female else 0.30)
	_hair_mat.albedo_color = hair
	_brow_mat.albedo_color = hair.darkened(0.22)
	_iris_mat.albedo_color = eyes
	_iris_mat.emission = eyes
	_update_tripo_shader_uniforms()


func _update_tripo_shader_uniforms() -> void:
	var skin := CharacterAppearance.skin_color(_appearance)
	var hair := CharacterAppearance.hair_color(_appearance)
	var eyes := CharacterAppearance.eye_color(_appearance)
	var keep_albedo := 1.0 if preserves_albedo(str(_appearance["gender"]), int(_appearance["face"])) else 0.0
	for sm in _tripo_shader_mats:
		if sm == null:
			continue
		sm.set_shader_parameter("u_skin_tint", skin)
		sm.set_shader_parameter("u_hair_tint", hair)
		sm.set_shader_parameter("u_eye_tint", eyes)
		sm.set_shader_parameter("u_preserve_albedo", keep_albedo)


func _rebuild_geometry(use_tripo: bool, tripo_path: String) -> void:
	_tripo_shader_mats.clear()
	if _content_root != null:
		remove_child(_content_root)
		_content_root.queue_free()
	_content_root = Node3D.new()
	_content_root.name = "HeadContent"
	add_child(_content_root)

	var gender := str(_appearance["gender"])
	var is_female := gender == "female"

	if use_tripo:
		var packed := load(tripo_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			inst.name = "TripoHead"
			_content_root.add_child(inst)
			_apply_pbr_recolor_shader(inst)
			_update_tripo_shader_uniforms()
			return

	# Graceful procedural fallback if a Tripo head GLB is not present yet.
	var sculpt := CharacterAppearance.face_sculpt(_appearance)
	_build_procedural_neck(is_female)
	_build_sculpted_head(is_female, sculpt)
	_build_ears(is_female)
	_build_eyes_and_brows(is_female, sculpt)
	_build_lips(is_female, sculpt)
	if not is_female:
		_build_facial_hair(int(_appearance["facial_hair"]), sculpt)
	_build_hairstyle(int(_appearance["hair"]), is_female)


func _apply_pbr_recolor_shader(root: Node) -> void:
	var sh := _get_pbr_shader(_is_alpha_shader)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf_idx in range(mi.mesh.get_surface_count()):
			var src_mat := mi.get_active_material(surf_idx)
			var sm := ShaderMaterial.new()
			sm.shader = sh
			if src_mat is StandardMaterial3D:
				var std := src_mat as StandardMaterial3D
				if std.albedo_texture != null:
					sm.set_shader_parameter("albedo_tex", std.albedo_texture)
				if std.normal_enabled and std.normal_texture != null:
					sm.set_shader_parameter("normal_tex", std.normal_texture)
					sm.set_shader_parameter("has_normal_tex", true)
					sm.set_shader_parameter("normal_strength", minf(std.normal_scale, 0.85))
				if std.roughness_texture != null:
					sm.set_shader_parameter("roughness_tex", std.roughness_texture)
					sm.set_shader_parameter("has_roughness_tex", true)
				sm.set_shader_parameter("base_roughness", maxf(std.roughness, 0.68))
				if std.metallic_texture != null:
					sm.set_shader_parameter("metallic_tex", std.metallic_texture)
					sm.set_shader_parameter("has_metallic_tex", true)
				sm.set_shader_parameter("base_metallic", std.metallic)
			mi.set_surface_override_material(surf_idx, sm)
			_tripo_shader_mats.append(sm)



func _build_procedural_neck(is_female: bool) -> void:
	var neck_r := 0.020 if is_female else 0.025
	var neck := MeshInstance3D.new()
	neck.name = "Neck"
	var cyl := CylinderMesh.new()
	cyl.top_radius = neck_r * 0.96
	cyl.bottom_radius = neck_r * 1.15
	cyl.height = 0.056
	cyl.radial_segments = 16
	neck.mesh = cyl
	neck.material_override = _skin_mat
	neck.position = Vector3(0.0, -0.052, -0.005)
	_content_root.add_child(neck)


## Parametric smooth anatomical head sculpt fallback.
func _build_sculpted_head(is_female: bool, sculpt: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var jaw_w := float(sculpt.get("jaw_w", 1.0)) * (0.87 if is_female else 1.04)
	var jaw_h := float(sculpt.get("jaw_h", 1.0)) * (0.96 if is_female else 1.02)
	var cheek := float(sculpt.get("cheek", 1.0)) * (1.06 if is_female else 0.98)
	var nose_l := float(sculpt.get("nose_l", 1.0)) * (0.90 if is_female else 1.04)

	var rx := 0.043 if is_female else 0.046
	var ry := 0.058 * jaw_h
	var rz := 0.049 if is_female else 0.052

	var rings := 22
	var segs := 30
	var grid: Array = []

	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI
		var sp := sin(phi)
		var cp := cos(phi)
		var row: Array[Vector3] = []
		for s in range(segs + 1):
			var u := float(s) / float(segs)
			var theta := u * TAU
			var x := sin(theta) * sp * rx
			var y := cp * ry
			var z := cos(theta) * sp * rz

			var front := maxf(0.0, cos(theta))
			var side := absf(sin(theta))

			if y > 0.01:
				var back := maxf(0.0, -cos(theta))
				z -= back * 0.0045 * sp

			if y < 0.0:
				var lower := clampf(-y / ry, 0.0, 1.0)
				var taper := lerpf(1.0, 0.44 * jaw_w, pow(lower, 1.35))
				if not is_female and lower > 0.25 and lower < 0.72:
					taper += 0.11 * jaw_w * sin((lower - 0.25) / 0.47 * PI)
				x *= taper
				if lower > 0.55:
					var chin_t := clampf((lower - 0.55) / 0.45, 0.0, 1.0)
					z += front * (0.0055 if not is_female else 0.0035) * sin(chin_t * PI)

			var cheek_y := exp(-pow((y + 0.003) / 0.015, 2.0))
			var cheek_ang := exp(-pow((absf(sin(theta)) - 0.58) / 0.28, 2.0)) * front
			var cheek_bump := (0.0042 if is_female else 0.0032) * cheek * cheek_y * cheek_ang
			x += signf(x) * cheek_bump * 0.75
			z += cheek_bump * 0.65

			var brow_y := exp(-pow((y - 0.014) / 0.007, 2.0))
			var brow_push := (0.0018 if is_female else 0.0044) * front * brow_y * (1.0 - side * 0.4)
			z += brow_push

			var socket_y := exp(-pow((y - 0.005) / 0.008, 2.0))
			var socket_x := exp(-pow((absf(x) - 0.016) / 0.009, 2.0))
			z -= 0.0048 * front * socket_y * socket_x

			var nose_x := exp(-pow(x / 0.0065, 2.0))
			if front > 0.7 and y > -0.018 and y < 0.013:
				var ny := (y + 0.016) / 0.029
				var profile := sin(clampf(ny, 0.0, 1.0) * PI * 0.85)
				var tip_boost := exp(-pow((y + 0.009) / 0.0055, 2.0)) * 0.0055
				z += (0.0085 * profile + tip_boost) * nose_l * nose_x * front

			var mouth_y := exp(-pow((y + 0.023) / 0.008, 2.0))
			var mouth_x := exp(-pow(x / 0.016, 2.0))
			z += 0.0035 * front * mouth_y * mouth_x

			row.append(Vector3(x, y, z))
		grid.append(row)

	for r in range(rings):
		for s in range(segs):
			var p00: Vector3 = grid[r][s]
			var p10: Vector3 = grid[r + 1][s]
			var p11: Vector3 = grid[r + 1][s + 1]
			var p01: Vector3 = grid[r][s + 1]
			st.add_vertex(p00)
			st.add_vertex(p01)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p10)

	st.generate_normals()
	var head_mesh := MeshInstance3D.new()
	head_mesh.name = "FaceSculpt"
	head_mesh.mesh = st.commit()
	head_mesh.material_override = _skin_mat
	_content_root.add_child(head_mesh)


func _build_ears(is_female: bool) -> void:
	var ear_scale := Vector3(0.0055, 0.0125, 0.0085) * (0.90 if is_female else 1.02)
	var x_off := 0.041 if is_female else 0.044
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		ear.name = "Ear_L" if side > 0.0 else "Ear_R"
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 10
		sm.rings = 6
		ear.mesh = sm
		ear.material_override = _skin_mat
		ear.scale = ear_scale
		ear.position = Vector3(side * x_off, 0.001, -0.004)
		ear.rotation_degrees = Vector3(0.0, side * -16.0, side * -8.0)
		_content_root.add_child(ear)


func _build_eyes_and_brows(is_female: bool, sculpt: Dictionary) -> void:
	var eye_sz := float(sculpt.get("eye_size", 1.0)) * (1.10 if is_female else 0.96)
	var eye_tilt := float(sculpt.get("eye_tilt", 0.0))
	var brow_dy := float(sculpt.get("brow", 0.0))

	var ex := 0.0142 if is_female else 0.0154
	var ey := 0.0055
	var ez := 0.0410 if is_female else 0.0430

	for side in [-1.0, 1.0]:
		var eye_root := Node3D.new()
		eye_root.name = "Eye_L" if side > 0.0 else "Eye_R"
		eye_root.position = Vector3(side * ex, ey, ez)
		eye_root.rotation_degrees = Vector3(0.0, side * 14.0, side * rad_to_deg(eye_tilt))
		_content_root.add_child(eye_root)

		var sclera := MeshInstance3D.new()
		var sc_m := SphereMesh.new()
		sc_m.radius = 0.0068 * eye_sz
		sc_m.height = 0.0115 * eye_sz
		sc_m.radial_segments = 12
		sc_m.rings = 8
		sclera.mesh = sc_m
		sclera.scale = Vector3(1.12, 0.85, 0.65)
		sclera.material_override = _sclera_mat
		eye_root.add_child(sclera)

		var iris := MeshInstance3D.new()
		var ir_m := SphereMesh.new()
		ir_m.radius = 0.0041 * eye_sz
		ir_m.height = 0.0082 * eye_sz
		ir_m.radial_segments = 12
		ir_m.rings = 6
		iris.mesh = ir_m
		iris.scale = Vector3(1.0, 1.0, 0.45)
		iris.position = Vector3(0.0, 0.0, 0.0031 * eye_sz)
		iris.material_override = _iris_mat
		eye_root.add_child(iris)

		var pupil := MeshInstance3D.new()
		var pu_m := SphereMesh.new()
		pu_m.radius = 0.0021 * eye_sz
		pu_m.height = 0.0042 * eye_sz
		pu_m.radial_segments = 10
		pu_m.rings = 6
		pupil.mesh = pu_m
		pupil.scale = Vector3(1.0, 1.0, 0.35)
		pupil.position = Vector3(0.0, 0.0, 0.0046 * eye_sz)
		pupil.material_override = _pupil_mat
		eye_root.add_child(pupil)

		var lid := MeshInstance3D.new()
		var lid_m := CapsuleMesh.new()
		lid_m.radius = 0.0014 if is_female else 0.0011
		lid_m.height = 0.0155 * eye_sz
		lid.mesh = lid_m
		lid.rotation_degrees = Vector3(0.0, 0.0, 90.0 + side * -6.0)
		lid.position = Vector3(0.0, 0.0038 * eye_sz, 0.0028 * eye_sz)
		lid.material_override = _pupil_mat if is_female else _brow_mat
		eye_root.add_child(lid)

		var brow := MeshInstance3D.new()
		var br_m := CapsuleMesh.new()
		br_m.radius = 0.0015 if is_female else 0.0023
		br_m.height = 0.0185
		brow.mesh = br_m
		brow.position = Vector3(side * ex, ey + 0.0098 + brow_dy * 0.012, ez + 0.0032)
		var arch_deg := (8.0 if is_female else -3.0) + brow_dy * 45.0
		brow.rotation_degrees = Vector3(0.0, side * 16.0, 90.0 + side * arch_deg)
		brow.material_override = _brow_mat
		_content_root.add_child(brow)


func _build_lips(is_female: bool, sculpt: Dictionary) -> void:
	var lw := float(sculpt.get("lip_w", 1.0)) * (0.94 if is_female else 1.04)
	var lz := 0.0430 if is_female else 0.0455
	var ly := -0.0235

	var upper := MeshInstance3D.new()
	upper.name = "LipUpper"
	var um := CapsuleMesh.new()
	um.radius = 0.0022 if is_female else 0.0019
	um.height = 0.0165 * lw
	upper.mesh = um
	upper.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	upper.scale = Vector3(1.0, 1.0, 0.72)
	upper.position = Vector3(0.0, ly + 0.0012, lz)
	upper.material_override = _lip_mat
	_content_root.add_child(upper)

	var lower := MeshInstance3D.new()
	lower.name = "LipLower"
	var lm := CapsuleMesh.new()
	lm.radius = 0.0025 if is_female else 0.0021
	lm.height = 0.0145 * lw
	lower.mesh = lm
	lower.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	lower.scale = Vector3(1.0, 1.0, 0.78)
	lower.position = Vector3(0.0, ly - 0.0015, lz - 0.0005)
	lower.material_override = _lip_mat
	_content_root.add_child(lower)


func _build_facial_hair(style: int, sculpt: Dictionary) -> void:
	if style <= 0:
		return
	var jaw_w := float(sculpt.get("jaw_w", 1.0))
	if style == 1:
		var stub := MeshInstance3D.new()
		stub.name = "Stubble"
		var sm := SphereMesh.new()
		sm.radius = 0.036 * jaw_w
		sm.height = 0.040
		sm.radial_segments = 14
		sm.rings = 8
		stub.mesh = sm
		stub.scale = Vector3(1.0, 0.85, 0.92)
		stub.position = Vector3(0.0, -0.036, 0.015)
		var mat := _hair_mat.duplicate() as StandardMaterial3D
		mat.albedo_color = CharacterAppearance.skin_color(_appearance).lerp(CharacterAppearance.hair_color(_appearance), 0.45)
		mat.roughness = 0.85
		stub.material_override = mat
		_content_root.add_child(stub)
		return

	for side in [-1.0, 1.0]:
		var stache := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.0032 if style == 2 else 0.0044
		cm.height = 0.018 if style == 2 else 0.023
		stache.mesh = cm
		stache.position = Vector3(side * 0.009, -0.019, 0.044)
		stache.rotation_degrees = Vector3(0.0, side * 18.0, 90.0 + side * -18.0)
		stache.material_override = _hair_mat
		_content_root.add_child(stache)

	var beard := MeshInstance3D.new()
	beard.name = "Beard"
	var bm := SphereMesh.new()
	bm.radius = (0.034 if style == 2 else 0.040) * jaw_w
	bm.height = 0.052 if style == 2 else 0.088
	bm.radial_segments = 14
	bm.rings = 10
	beard.mesh = bm
	beard.scale = Vector3(1.0, 1.0, 0.88 if style == 2 else 0.95)
	beard.position = Vector3(0.0, -0.040 if style == 2 else -0.052, 0.020 if style == 2 else 0.024)
	beard.material_override = _hair_mat
	_content_root.add_child(beard)


func _build_hairstyle(style: int, is_female: bool) -> void:
	var hair_root := Node3D.new()
	hair_root.name = "Hair"
	_content_root.add_child(hair_root)

	var cap := MeshInstance3D.new()
	var cap_m := SphereMesh.new()
	cap_m.radius = 0.0470 if is_female else 0.0490
	cap_m.height = 0.088
	cap_m.radial_segments = 18
	cap_m.rings = 12
	cap.mesh = cap_m
	cap.scale = Vector3(1.01, 1.00, 1.02)
	cap.position = Vector3(0.0, 0.023, -0.013)
	cap.material_override = _hair_mat
	hair_root.add_child(cap)

	match style:
		0:
			_add_hair_lock(hair_root, Vector3(0.0, 0.052, 0.010), Vector3(0.042, 0.020, 0.044), Vector3(-16, 0, 0))
			_add_hair_lock(hair_root, Vector3(0.016, 0.035, 0.033), Vector3(0.024, 0.014, 0.022), Vector3(24, 18, -22))
			_add_hair_lock(hair_root, Vector3(-0.022, 0.032, 0.030), Vector3(0.018, 0.013, 0.020), Vector3(20, -22, 18))
			for side in [-1.0, 1.0]:
				_add_hair_lock(hair_root, Vector3(side * 0.043, 0.008, -0.004), Vector3(0.011, 0.034 if is_female else 0.024, 0.022), Vector3(6, 0, side * -6))
			_add_hair_lock(hair_root, Vector3(0.0, -0.012, -0.044), Vector3(0.038, 0.042 if is_female else 0.030, 0.020), Vector3(12, 0, 0))
		1:
			_add_hair_lock(hair_root, Vector3(0.0, 0.046, 0.006), Vector3(0.040, 0.018, 0.040), Vector3(-10, 0, 0))
			for side in [-1.0, 1.0]:
				_add_hair_lock(hair_root, Vector3(side * 0.036, -0.002, 0.022), Vector3(0.008, 0.042, 0.010), Vector3(-8, side * 12, side * -8))
			for idx in range(5):
				var t := float(idx)
				var r := lerpf(0.017, 0.009, t / 4.0)
				_add_hair_lock(hair_root, Vector3(0.0, -0.016 - t * 0.022, -0.052 - t * 0.004), Vector3(r, 0.016, r), Vector3(12, 0, 0))
		2:
			_add_hair_lock(hair_root, Vector3(0.0, 0.044, -0.004), Vector3(0.046, 0.018, 0.048), Vector3(-8, 0, 0))
			for side in [-1.0, 1.0]:
				_add_hair_lock(hair_root, Vector3(side * 0.036, 0.026, 0.020), Vector3(0.015, 0.022, 0.022), Vector3(14, side * 18, side * -18))
				_add_hair_lock(hair_root, Vector3(side * 0.043, -0.022, 0.004), Vector3(0.014, 0.068, 0.024), Vector3(-4, side * 6, side * -9))
				_add_hair_lock(hair_root, Vector3(side * 0.034, -0.032, -0.026), Vector3(0.018, 0.072, 0.024), Vector3(10, side * 12, side * -6))
			_add_hair_lock(hair_root, Vector3(0.0, -0.036, -0.044), Vector3(0.042, 0.076, 0.022), Vector3(14, 0, 0))
		3:
			_add_hair_lock(hair_root, Vector3(0.0, 0.058, 0.012), Vector3(0.028, 0.028, 0.050), Vector3(-22, 0, 0))
			_add_hair_lock(hair_root, Vector3(0.006, 0.052, 0.034), Vector3(0.022, 0.018, 0.026), Vector3(18, 12, -10))
			_add_hair_lock(hair_root, Vector3(0.0, 0.028, -0.036), Vector3(0.028, 0.028, 0.026), Vector3(24, 0, 0))
		4:
			_add_hair_lock(hair_root, Vector3(0.0, 0.046, 0.002), Vector3(0.042, 0.016, 0.042), Vector3(-8, 0, 0))
			for side in [-1.0, 1.0]:
				_add_hair_lock(hair_root, Vector3(side * 0.035, 0.006, 0.026), Vector3(0.007, 0.030, 0.009), Vector3(-6, side * 15, side * -12))
			var band := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.010
			torus.outer_radius = 0.016
			torus.rings = 14
			torus.ring_segments = 8
			band.mesh = torus
			var gmat := StandardMaterial3D.new()
			gmat.albedo_color = Color(0.92, 0.75, 0.32)
			gmat.metallic = 0.85
			gmat.roughness = 0.25
			band.material_override = gmat
			band.position = Vector3(0.0, 0.026, -0.052)
			band.rotation_degrees = Vector3(72.0, 0.0, 0.0)
			hair_root.add_child(band)
			_add_hair_lock(hair_root, Vector3(0.0, 0.016, -0.068), Vector3(0.019, 0.026, 0.022), Vector3(36, 0, 0))
			_add_hair_lock(hair_root, Vector3(0.0, -0.032, -0.078), Vector3(0.022, 0.056, 0.018), Vector3(12, 0, 0))
		_:
			if is_female:
				_add_hair_lock(hair_root, Vector3(0.0, 0.048, 0.008), Vector3(0.044, 0.018, 0.044), Vector3(-12, 0, 0))
				for side in [-1.0, 1.0]:
					_add_hair_lock(hair_root, Vector3(side * 0.044, -0.006, 0.006), Vector3(0.013, 0.048, 0.026), Vector3(-4, 0, side * -5))
				_add_hair_lock(hair_root, Vector3(0.0, -0.014, -0.042), Vector3(0.042, 0.046, 0.020), Vector3(10, 0, 0))
			else:
				_add_hair_lock(hair_root, Vector3(0.0, 0.046, 0.010), Vector3(0.042, 0.016, 0.042), Vector3(-10, 0, 0))
				_add_hair_lock(hair_root, Vector3(0.0, 0.002, -0.040), Vector3(0.038, 0.026, 0.016), Vector3(8, 0, 0))


func _add_hair_lock(parent: Node3D, pos: Vector3, radii: Vector3, rot_deg: Vector3) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 8
	m.mesh = sm
	m.scale = radii
	m.position = pos
	m.rotation_degrees = rot_deg
	m.material_override = _hair_mat
	parent.add_child(m)
