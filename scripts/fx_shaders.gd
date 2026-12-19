class_name FxShaders
extends RefCounted
## Cached inline GLSL spatial shaders for LiberEther MMO combat VFX.
## All shaders live in GDScript (no .gdshader files) to satisfy repo gates
## and compile once per shader kind to prevent runtime hitches.

static var _cache: Dictionary = {}


static func _get_shader(key: String, code: String) -> Shader:
	if _cache.has(key):
		return _cache[key] as Shader
	var shader := Shader.new()
	shader.code = code
	_cache[key] = shader
	return shader


## Curved slash sweep with white-hot leading edge, noise erosion, and HDR glow.
static func slash_material(core: Color, mid: Color, rim: Color, energy := 4.0, progress := 0.0, alpha := 1.0) -> ShaderMaterial:
	var shader := _get_shader("slash_arc", """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.85, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.72, 0.25, 1.0);
uniform vec4 rim_color : source_color = vec4(0.65, 0.2, 0.05, 1.0);
uniform float energy = 4.0;
uniform float progress = 0.0;
uniform float alpha = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// UV.x runs along the arc (0 = tail, 1 = leading tip).
	// UV.y runs radially across the blade width (0 = inner edge, 1 = outer cutting edge).
	float sweep = UV.x;
	float radial = UV.y;
	float head = smoothstep(progress - 0.15, progress + 0.02, sweep);
	float tail_cut = 1.0 - smoothstep(progress + 0.05, progress + 0.85, sweep);
	float arc_mask = smoothstep(0.0, 0.18, sweep) * (1.0 - smoothstep(0.86, 1.0, sweep));
	float n = noise(vec2(sweep * 8.0 - TIME * 4.5, radial * 4.5));
	float streaks = noise(vec2(sweep * 16.0 - TIME * 8.0, radial * 2.0));
	float width_fade = smoothstep(0.0, 0.42, radial) * (1.0 - smoothstep(0.86, 1.0, radial));
	float hot_edge = smoothstep(0.58, 0.92, radial) * (0.65 + 0.35 * streaks);
	float body = width_fade * arc_mask * clamp(head + (1.0 - progress) * 0.5, 0.0, 1.0);
	float dissolve = smoothstep(progress * 0.85 - 0.1, progress * 0.85 + 0.35, n * 0.65 + radial * 0.45);
	float mask = clamp(body * dissolve * (0.55 + 0.45 * tail_cut + hot_edge), 0.0, 1.0);
	vec3 col = mix(rim_color.rgb, mid_color.rgb, smoothstep(0.15, 0.7, radial));
	col = mix(col, core_color.rgb, clamp(hot_edge * 0.9 + streaks * 0.25, 0.0, 1.0));
	float eff_e = min(energy, 2.8) + max(0.0, energy - 2.8) * 0.25;
	ALBEDO = col * eff_e;
	ALPHA = clamp(mask * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("progress", progress)
	mat.set_shader_parameter("alpha", alpha)
	return mat


## Procedural arcane ground rune ring with rotating ticks, soft interior glow, and optional hostile rim.
static func rune_ring_material(core: Color, mid: Color, rim: Color, energy := 3.2, alpha := 0.9, hostile := false, spin_speed := 0.85) -> ShaderMaterial:
	var shader := _get_shader("rune_ring", """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform vec4 mid_color : source_color = vec4(0.95, 0.8, 0.35, 1.0);
uniform vec4 rim_color : source_color = vec4(0.9, 0.25, 0.15, 1.0);
uniform float energy = 3.2;
uniform float alpha = 0.9;
uniform float hostile_mix = 0.0;
uniform float spin_speed = 0.85;
uniform float fill_strength = 0.06;
uniform float center_cutout = 0.44;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float pulse = 0.9 + 0.1 * sin(TIME * 5.0 - r * 8.0);
	// Keep the character silhouette clear in the middle of ground runes.
	float cutout = smoothstep(center_cutout * 0.65, center_cutout, r);

	// Outer crisp ring and secondary inner ring.
	float outer_ring = smoothstep(0.97, 0.93, r) * smoothstep(0.84, 0.91, r);
	float inner_ring = smoothstep(0.76, 0.73, r) * smoothstep(0.67, 0.71, r);
	float center_ring = smoothstep(0.46, 0.43, r) * smoothstep(0.38, 0.41, r) * cutout;

	// Rotating geometric rune glyphs between 0.74 and 0.89.
	float rot_a = a + TIME * spin_speed;
	float seg = fract(rot_a * 12.0 / 6.2831853);
	float glyph_band = smoothstep(0.74, 0.77, r) * smoothstep(0.90, 0.86, r);
	float glyph = glyph_band * smoothstep(0.18, 0.3, seg) * (1.0 - smoothstep(0.68, 0.82, seg));
	float tick_band = smoothstep(0.62, 0.65, r) * smoothstep(0.72, 0.69, r);
	float rot_b = a - TIME * spin_speed * 1.4;
	float ticks = tick_band * step(0.55, fract(rot_b * 24.0 / 6.2831853));

	// Subtle radial starburst spokes outside the cutout.
	float spokes = pow(abs(cos((a + TIME * spin_speed * 0.45) * 3.0)), 14.0) * smoothstep(0.38, 0.56, r) * (1.0 - smoothstep(0.68, 0.88, r)) * cutout;

	// Soft glowing fill strictly outside the center cutout.
	float soft_fill = (1.0 - smoothstep(0.35, 0.96, r)) * fill_strength * pulse * cutout;
	float edge_glow = smoothstep(0.76, 0.96, r) * (1.0 - smoothstep(0.96, 1.0, r)) * 0.55;

	float pattern = clamp(outer_ring * 1.1 + inner_ring * 0.8 + center_ring * 0.45 + glyph * 0.85 + ticks * 0.5 + spokes * 0.4 + soft_fill + edge_glow, 0.0, 1.25);

	vec3 base_col = mix(mid_color.rgb, core_color.rgb, clamp(outer_ring * 0.8 + glyph * 0.5 + center_ring * 0.35, 0.0, 1.0));
	// Hostile AoE warning rim hugs the outer edge without hiding class identity.
	float danger_edge = smoothstep(0.84, 0.97, r) * hostile_mix;
	vec3 final_col = mix(base_col, rim_color.rgb * 1.15, clamp(danger_edge, 0.0, 0.95));

	float eff_e = min(energy, 2.5) + max(0.0, energy - 2.5) * 0.22;
	ALBEDO = final_col * eff_e * pulse;
	ALPHA = clamp(pattern * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("hostile_mix", 1.0 if hostile else 0.0)
	mat.set_shader_parameter("spin_speed", spin_speed)
	return mat


## Fresnel energy dome / hexagonal shield barrier for Aegis, Sanctum, Bastion, Sanctuary, Mana Shield.
static func energy_dome_material(core: Color, mid: Color, rim: Color, energy := 3.0, alpha := 0.72, hex_scale := 9.0) -> ShaderMaterial:
	var shader := _get_shader("energy_dome", """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.85, 1.0);
uniform vec4 mid_color : source_color = vec4(0.45, 0.72, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.25, 0.35, 0.95, 1.0);
uniform float energy = 3.0;
uniform float alpha = 0.72;
uniform float hex_scale = 9.0;

float hex_dist(vec2 p) {
	p = abs(p);
	float c = dot(p, normalize(vec2(1.0, 1.73205)));
	return max(c, p.x);
}

float hex_grid(vec2 uv) {
	vec2 r = vec2(1.0, 1.73205);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float d = hex_dist(gv);
	return smoothstep(0.41, 0.49, d);
}

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.8);
	vec2 grid_uv = UV * vec2(hex_scale * 2.0, hex_scale) + vec2(TIME * 0.18, -TIME * 0.32);
	float hex = hex_grid(grid_uv);
	float scan = 0.5 + 0.5 * sin(UV.y * 28.0 - TIME * 5.0);
	float band = smoothstep(0.75, 0.98, scan) * 0.3;
	float bottom_rim = smoothstep(0.86, 0.99, UV.y) * 0.55;
	float mask = clamp(fresnel * 1.1 + hex * (0.14 + fresnel * 0.55) + band * (0.25 + fresnel * 0.75) + bottom_rim, 0.0, 1.05);
	vec3 col = mix(rim_color.rgb, mid_color.rgb, clamp(fresnel + hex * 0.35, 0.0, 1.0));
	col = mix(col, core_color.rgb, clamp(pow(fresnel, 2.2) + hex * band, 0.0, 1.0));
	float eff_e = min(energy, 2.4) + max(0.0, energy - 2.4) * 0.22;
	ALBEDO = col * eff_e;
	ALPHA = clamp(mask * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("hex_scale", hex_scale)
	return mat


## Volumetric beam / sky pillar / chain tether with scrolling energy sheath.
static func beam_material(core: Color, mid: Color, rim: Color, energy := 4.2, alpha := 0.9, scroll_speed := 3.5, repeats := 4.0) -> ShaderMaterial:
	var shader := _get_shader("beam_tether", """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.82, 0.35, 1.0);
uniform vec4 rim_color : source_color = vec4(0.7, 0.35, 0.1, 1.0);
uniform float energy = 4.2;
uniform float alpha = 0.9;
uniform float scroll_speed = 3.5;
uniform float repeats = 4.0;

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float core_f = pow(ndv, 1.6);
	float ends = smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.86, UV.y);
	float wave = 0.5 + 0.5 * sin((UV.y * repeats - TIME * scroll_speed) * 6.2831853 + UV.x * 12.566);
	float spiral = 0.5 + 0.5 * sin((UV.y * repeats * 1.5 + TIME * scroll_speed * 0.7) * 6.2831853 - UV.x * 6.2831853);
	float strength = (core_f * 0.85 + wave * 0.35 + spiral * 0.25) * ends;
	vec3 col = mix(rim_color.rgb, mid_color.rgb, clamp(wave * 0.5 + core_f * 0.6, 0.0, 1.0));
	col = mix(col, core_color.rgb, clamp(core_f * 0.85 + spiral * 0.2, 0.0, 1.0));
	float eff_e = min(energy, 2.6) + max(0.0, energy - 2.6) * 0.22;
	ALBEDO = col * eff_e;
	ALPHA = clamp(strength * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("scroll_speed", scroll_speed)
	mat.set_shader_parameter("repeats", repeats)
	return mat


## Procedural FBM noise dissolve for magma craters, dark clouds, smoke bombs, sleep mist, poison pools.
static func dissolve_material(core: Color, mid: Color, rim: Color, energy := 2.8, alpha := 0.85, additive := true, threshold := 0.25, flow_speed := 1.4) -> ShaderMaterial:
	var key := "dissolve_add" if additive else "dissolve_mix"
	var blend_line := "render_mode unshaded, cull_disabled, blend_add, depth_draw_never;" if additive else "render_mode unshaded, cull_disabled, depth_draw_never;"
	var shader := _get_shader(key, """
shader_type spatial;
""" + blend_line + """

uniform vec4 core_color : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 mid_color : source_color = vec4(0.85, 0.3, 0.1, 1.0);
uniform vec4 rim_color : source_color = vec4(0.25, 0.05, 0.15, 1.0);
uniform float energy = 2.8;
uniform float alpha = 0.85;
uniform float threshold = 0.25;
uniform float flow_speed = 1.4;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	float radial = 1.0 - smoothstep(0.35, 1.0, dist);
	vec2 uv_flow = UV * 4.2 + vec2(TIME * flow_speed * 0.25, -TIME * flow_speed * 0.35);
	float n = fbm(uv_flow);
	float n2 = fbm(uv_flow * 1.8 - vec2(TIME * flow_speed * 0.4, 0.0));
	float combined = n * 0.65 + n2 * 0.35;
	float mask = smoothstep(threshold, threshold + 0.32, combined * radial * 1.45);
	float hot_vein = smoothstep(0.58, 0.82, combined) * radial;
	vec3 col = mix(rim_color.rgb, mid_color.rgb, smoothstep(0.15, 0.6, combined));
	col = mix(col, core_color.rgb, clamp(hot_vein * 1.1, 0.0, 1.0));
	ALBEDO = col * energy;
	ALPHA = clamp(mask * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("threshold", threshold)
	mat.set_shader_parameter("flow_speed", flow_speed)
	return mat


## Tapered HDR ribbon trail shader for WeaponTrail and flying projectiles.
static func ribbon_material(core: Color, mid: Color, energy := 3.6, alpha := 0.92) -> ShaderMaterial:
	var shader := _get_shader("ribbon_trail", """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec4 mid_color : source_color = vec4(0.95, 0.78, 0.35, 1.0);
uniform float energy = 3.6;
uniform float alpha = 0.92;

void fragment() {
	// COLOR.a holds the length fade (1.0 at weapon/nose, 0.0 at tail).
	// UV.y is 0..1 across ribbon width.
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float core_line = pow(clamp(across, 0.0, 1.0), 2.4);
	float shimmer = 0.8 + 0.2 * sin(UV.x * 20.0 - TIME * 14.0);
	vec3 col = mix(mid_color.rgb, core_color.rgb, core_line * 0.85);
	ALBEDO = col * energy * shimmer;
	ALPHA = clamp(COLOR.a * pow(clamp(across, 0.0, 1.0), 0.75) * alpha, 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	return mat


## Spectral shadow silhouette for Assassin Shadow Clones & Shadow Blink afterimages.
static func spectral_clone_material(core: Color, mid: Color, rim: Color, energy := 2.4, alpha := 0.74) -> ShaderMaterial:
	var shader := _get_shader("spectral_clone", """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 core_color : source_color = vec4(0.92, 0.65, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.32, 0.08, 0.52, 1.0);
uniform vec4 rim_color : source_color = vec4(0.06, 0.02, 0.12, 1.0);
uniform float energy = 2.4;
uniform float alpha = 0.74;

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.0);
	float wisp = 0.5 + 0.5 * sin(UV.y * 18.0 - TIME * 6.5 + UV.x * 8.0);
	vec3 col = mix(rim_color.rgb, mid_color.rgb, 0.45 + 0.35 * wisp);
	col = mix(col, core_color.rgb * energy, clamp(fresnel * 1.15, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp((0.35 + fresnel * 0.65) * alpha, 0.0, 0.92);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("alpha", alpha)
	return mat


## Clean animated reticle material for AimIndicator shapes and ground AreaMarks.
static func aim_reticle_material(tint: Color, energy := 1.85, pulse_speed := 5.0) -> ShaderMaterial:
	var shader := _get_shader("aim_reticle", """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 tint_color : source_color = vec4(1.0, 0.85, 0.3, 1.0);
uniform float energy = 1.85;
uniform float pulse_speed = 5.0;
uniform float alpha_scale = 1.0;

void fragment() {
	float pulse = 0.88 + 0.12 * sin(TIME * pulse_speed);
	vec3 col = COLOR.rgb * tint_color.rgb;
	// Rim lines carry higher vertex alpha (0.72) than fill (0.16); boost rims into subtle HDR glow.
	float rim_boost = smoothstep(0.3, 0.65, COLOR.a);
	ALBEDO = col * mix(1.0, energy * pulse, rim_boost);
	ALPHA = clamp(COLOR.a * alpha_scale * mix(0.85, 1.0, rim_boost), 0.0, 1.0);
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("pulse_speed", pulse_speed)
	mat.set_shader_parameter("alpha_scale", 1.0)
	return mat


## Pre-compile all combat VFX shaders on world entry (while loading screen is up)
## so the first cast of any class skill never triggers a Vulkan pipeline hitch.
static func prewarm_all(parent: Node) -> void:
	if parent == null or DisplayServer.get_name() == "headless":
		return
	var holder := Node3D.new()
	holder.name = "_FxShaderPrewarm"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.02, 0.02)
	var mats: Array[Material] = [
		slash_material(Color.WHITE, Color.GOLD, Color.RED),
		rune_ring_material(Color.WHITE, Color.GOLD, Color.RED),
		energy_dome_material(Color.WHITE, Color.CYAN, Color.BLUE),
		beam_material(Color.WHITE, Color.CYAN, Color.BLUE),
		dissolve_material(Color.WHITE, Color.ORANGE, Color.RED, 2.0, 0.5, true),
		dissolve_material(Color.WHITE, Color.ORANGE, Color.RED, 2.0, 0.5, false),
		ribbon_material(Color.WHITE, Color.GOLD),
		spectral_clone_material(Color.WHITE, Color.MAGENTA, Color.PURPLE),
		aim_reticle_material(Color.GOLD),
	]
	for i in mats.size():
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		mi.position = Vector3(float(i) * 0.05, -500.0, 0.0)
		holder.add_child(mi)
	parent.add_child(holder)
	var tree := parent.get_tree()
	if tree != null:
		var timer := tree.create_timer(0.25)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(holder):
				holder.queue_free()
		)
