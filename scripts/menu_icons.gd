class_name MenuIcons
extends RefCounted
## Custom procedural vector emblems for classes, nations, game modes, and all
## 36+ skills in LiberEther MMO. Pure _draw() Controls with zero external deps.


## Class emblem drawn cleanly at any square size (28..64px).
class ClassEmblem:
	extends Control

	var class_code := "paladin"
	var accent := MenuTheme.GOLD
	var active := false

	func _init(code: String = "paladin", sz: float = 38.0) -> void:
		class_code = code
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		var bg := Color(accent.r * 0.22, accent.g * 0.19, accent.b * 0.12, 0.95) if active else Color(0.08, 0.095, 0.145, 0.95)
		var ring := accent if active else Color(accent.r, accent.g, accent.b, 0.42)
		draw_circle(c, r, bg)
		draw_arc(c, r, 0.0, TAU, 32, ring, 1.8 if active else 1.3, true)
		var fg := MenuTheme.GOLD_BRIGHT if active else Color(0.92, 0.92, 0.96, 0.92)
		var s := r * 0.62
		match class_code:
			"paladin":
				# Sword behind kite shield
				draw_line(c + Vector2(0, -s * 1.15), c + Vector2(0, s * 1.05), fg, 2.2, true)
				draw_line(c + Vector2(-s * 0.55, -s * 0.45), c + Vector2(s * 0.55, -s * 0.45), fg, 2.0, true)
				var pts := PackedVector2Array([
					c + Vector2(0, -s * 0.72),
					c + Vector2(s * 0.78, -s * 0.35),
					c + Vector2(s * 0.62, s * 0.42),
					c + Vector2(0, s * 0.95),
					c + Vector2(-s * 0.62, s * 0.42),
					c + Vector2(-s * 0.78, -s * 0.35),
				])
				draw_colored_polygon(pts, Color(accent.r * 0.32, accent.g * 0.24, accent.b * 0.14, 0.85))
				draw_polyline(pts + PackedVector2Array([pts[0]]), fg, 2.0, true)
			"warrior":
				# Broad two-handed greatsword
				var blade := PackedVector2Array([
					c + Vector2(s * 0.95, -s * 0.95),
					c + Vector2(s * 0.32, -s * 0.72),
					c + Vector2(-s * 0.65, s * 0.25),
					c + Vector2(-s * 0.25, s * 0.65),
					c + Vector2(s * 0.72, -s * 0.32),
				])
				draw_colored_polygon(blade, Color(fg.r, fg.g, fg.b, 0.88))
				draw_line(c + Vector2(-s * 0.75, -s * 0.05), c + Vector2(s * 0.05, s * 0.75), accent, 2.6, true)
				draw_line(c + Vector2(-s * 0.45, s * 0.45), c + Vector2(-s * 0.92, s * 0.92), fg, 2.6, true)
			"assassin":
				# Crossed twin reverse-grip crystal daggers
				draw_line(c + Vector2(-s * 0.9, -s * 0.85), c + Vector2(s * 0.85, s * 0.85), fg, 2.2, true)
				draw_line(c + Vector2(s * 0.9, -s * 0.85), c + Vector2(-s * 0.85, s * 0.85), fg, 2.2, true)
				draw_line(c + Vector2(-s * 0.65, s * 0.15), c + Vector2(-s * 0.15, s * 0.65), accent, 2.0, true)
				draw_line(c + Vector2(s * 0.65, s * 0.15), c + Vector2(s * 0.15, s * 0.65), accent, 2.0, true)
				draw_circle(c, s * 0.22, accent)
			"archer":
				# Curved recurve bow & nocked arrow
				draw_arc(c + Vector2(-s * 0.25, 0), s * 0.92, -1.25, 1.25, 20, fg, 2.3, true)
				draw_line(c + Vector2(s * 0.05, -s * 0.88), c + Vector2(s * 0.05, s * 0.88), Color(fg.r, fg.g, fg.b, 0.55), 1.2, true)
				draw_line(c + Vector2(-s * 0.85, 0), c + Vector2(s * 0.98, 0), accent, 2.1, true)
				draw_polyline(PackedVector2Array([
					c + Vector2(s * 0.55, -s * 0.35),
					c + Vector2(s * 0.98, 0),
					c + Vector2(s * 0.55, s * 0.35),
				]), accent, 2.0, true)
			"white_mage":
				# Radiant ringed staff & halo rays
				draw_line(c + Vector2(-s * 0.72, s * 0.88), c + Vector2(s * 0.35, -s * 0.25), fg, 2.3, true)
				var orb := c + Vector2(s * 0.45, -s * 0.45)
				draw_arc(orb, s * 0.50, 0.0, TAU, 20, accent, 2.0, true)
				draw_circle(orb, s * 0.26, Color(1.0, 0.98, 0.82, 0.95))
				for k in 4:
					var a := float(k) * PI * 0.5
					draw_line(orb + Vector2(cos(a), sin(a)) * (s * 0.58), orb + Vector2(cos(a), sin(a)) * (s * 0.85), accent, 1.5, true)
			"black_mage":
				# Dark thorn crescent staff & shadow violet orb
				draw_line(c + Vector2(-s * 0.72, s * 0.88), c + Vector2(s * 0.30, -s * 0.20), fg, 2.3, true)
				var vorb := c + Vector2(s * 0.42, -s * 0.42)
				draw_arc(vorb, s * 0.52, 0.65, 5.25, 20, fg, 2.1, true)
				draw_circle(vorb, s * 0.30, Color(0.68, 0.35, 1.0, 0.95))
				draw_circle(vorb, s * 0.14, Color(0.95, 0.82, 1.0, 0.95))


## Heraldic Nation Crest for Rocket (drakhar), Arbone (aethor), and Uni (uni).
class NationCrest:
	extends Control

	var nation_code := "aethor"
	var nation_color := Color(0.25, 0.5, 1.0)

	func _init(code: String = "aethor", col: Color = Color(0.25, 0.5, 1.0), sz: float = 28.0) -> void:
		nation_code = code
		nation_color = col
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		draw_circle(c, r, Color(nation_color.r * 0.26, nation_color.g * 0.26, nation_color.b * 0.26, 0.95))
		draw_arc(c, r, 0.0, TAU, 24, nation_color, 1.8, true)
		MenuIcons.draw_nation_glyph(self, nation_code, c, r, nation_color)


## Shared procedural glyph helpers for map pins & card crests.
static func draw_nation_glyph(canvas: CanvasItem, nation_code: String, c: Vector2, r: float, nation_color: Color) -> void:
	var bright := nation_color.lerp(Color.WHITE, 0.55)
	match nation_code:
		"drakhar":
			# Rocket: forge flame crown
			var flame := PackedVector2Array([
				c + Vector2(0, -r * 0.72),
				c + Vector2(r * 0.42, 0.0),
				c + Vector2(r * 0.22, -r * 0.18),
				c + Vector2(r * 0.55, r * 0.55),
				c + Vector2(0, r * 0.38),
				c + Vector2(-r * 0.55, r * 0.55),
				c + Vector2(-r * 0.22, -r * 0.18),
				c + Vector2(-r * 0.42, 0.0),
			])
			canvas.draw_colored_polygon(flame, bright)
		"aethor":
			# Arbone: sapphire bastion chevron shield
			var sh := PackedVector2Array([
				c + Vector2(0, -r * 0.66),
				c + Vector2(r * 0.58, -r * 0.30),
				c + Vector2(r * 0.45, r * 0.35),
				c + Vector2(0, r * 0.70),
				c + Vector2(-r * 0.45, r * 0.35),
				c + Vector2(-r * 0.58, -r * 0.30),
			])
			canvas.draw_colored_polygon(sh, Color(nation_color.r, nation_color.g, nation_color.b, 0.65))
			canvas.draw_polyline(sh + PackedVector2Array([sh[0]]), bright, 1.7, true)
			canvas.draw_polyline(PackedVector2Array([
				c + Vector2(-r * 0.30, 0),
				c + Vector2(0, -r * 0.26),
				c + Vector2(r * 0.30, 0),
			]), bright, 1.8, true)
		"uni":
			# Uni: sakura lotus diamond
			var gem := PackedVector2Array([
				c + Vector2(0, -r * 0.72),
				c + Vector2(r * 0.52, 0),
				c + Vector2(0, r * 0.72),
				c + Vector2(-r * 0.52, 0),
			])
			canvas.draw_colored_polygon(gem, Color(nation_color.r, nation_color.g, nation_color.b, 0.72))
			canvas.draw_polyline(gem + PackedVector2Array([gem[0]]), bright, 1.7, true)
			canvas.draw_circle(c, r * 0.18, Color.WHITE)


static func draw_castle_glyph(canvas: CanvasItem, c: Vector2, s: float, accent: Color) -> void:
	# Fortified three-tower castle citadel with glowing golden keep gem
	var wall := PackedVector2Array([
		c + Vector2(-s * 0.85, s * 0.75),
		c + Vector2(-s * 0.85, -s * 0.35),
		c + Vector2(-s * 0.52, -s * 0.35),
		c + Vector2(-s * 0.52, -s * 0.10),
		c + Vector2(-s * 0.26, -s * 0.10),
		c + Vector2(-s * 0.26, -s * 0.78),
		c + Vector2(0.0, -s * 1.05),
		c + Vector2(s * 0.26, -s * 0.78),
		c + Vector2(s * 0.26, -s * 0.10),
		c + Vector2(s * 0.52, -s * 0.10),
		c + Vector2(s * 0.52, -s * 0.35),
		c + Vector2(s * 0.85, -s * 0.35),
		c + Vector2(s * 0.85, s * 0.75),
	])
	canvas.draw_colored_polygon(wall, Color(accent.r, accent.g, accent.b, 0.48))
	canvas.draw_polyline(wall + PackedVector2Array([wall[0]]), accent.lerp(Color.WHITE, 0.45), 1.8, true)
	# Arched castle gate
	canvas.draw_rect(Rect2(c.x - s * 0.20, c.y + s * 0.22, s * 0.40, s * 0.52), Color(0.05, 0.06, 0.10, 0.92))
	canvas.draw_circle(c + Vector2(0, -s * 0.42), s * 0.18, MenuTheme.GOLD_BRIGHT)


static func draw_tower_glyph(canvas: CanvasItem, c: Vector2, s: float, accent: Color) -> void:
	# Soaring Ether Tower spire with luminous crown ring
	var spire := PackedVector2Array([
		c + Vector2(0, -s * 1.12),
		c + Vector2(s * 0.54, s * 0.82),
		c + Vector2(-s * 0.54, s * 0.82),
	])
	canvas.draw_colored_polygon(spire, Color(accent.r, accent.g, accent.b, 0.45))
	canvas.draw_polyline(spire + PackedVector2Array([spire[0]]), accent.lerp(Color.WHITE, 0.35), 1.8, true)
	canvas.draw_arc(c + Vector2(0, -s * 0.16), s * 0.30, 0.0, TAU, 18, MenuTheme.GOLD_BRIGHT, 1.4, true)
	canvas.draw_circle(c + Vector2(0, -s * 0.16), s * 0.16, Color(1.0, 0.96, 0.86, 0.95))


static func draw_lock_glyph(canvas: CanvasItem, c: Vector2, s: float, accent: Color) -> void:
	# Compact dark-bronze padlock emblem for future open-world regions
	var shackle_c := c + Vector2(0, -s * 0.22)
	canvas.draw_arc(shackle_c, s * 0.42, PI, TAU, 16, accent, 1.9, true)
	canvas.draw_line(shackle_c + Vector2(-s * 0.42, 0), shackle_c + Vector2(-s * 0.42, s * 0.28), accent, 1.9, true)
	canvas.draw_line(shackle_c + Vector2(s * 0.42, 0), shackle_c + Vector2(s * 0.42, s * 0.28), accent, 1.9, true)
	var body := Rect2(c.x - s * 0.62, c.y + s * 0.02, s * 1.24, s * 0.86)
	canvas.draw_rect(body, Color(accent.r * 0.38, accent.g * 0.34, accent.b * 0.28, 0.92))
	canvas.draw_rect(body, accent, false, 1.6)
	canvas.draw_circle(c + Vector2(0, s * 0.42), s * 0.16, accent.lerp(Color.WHITE, 0.35))


## Game mode emblem for the persistent Play bar (war / castle / tower / locked / field).
class ModeEmblem:
	extends Control

	var mode_id := "war"
	var accent := MenuTheme.GOLD

	func _init(id: String = "war", col: Color = MenuTheme.GOLD, sz: float = 28.0) -> void:
		mode_id = id
		accent = col
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y) * 0.38
		match mode_id:
			"war":
				# Crossed swords + central relic diamond
				draw_line(c + Vector2(-s, -s), c + Vector2(s, s), accent, 2.2, true)
				draw_line(c + Vector2(s, -s), c + Vector2(-s, s), accent, 2.2, true)
				var rel := PackedVector2Array([
					c + Vector2(0, -s * 0.55),
					c + Vector2(s * 0.42, 0),
					c + Vector2(0, s * 0.55),
					c + Vector2(-s * 0.42, 0),
				])
				draw_colored_polygon(rel, MenuTheme.GOLD_BRIGHT)
			"castle":
				MenuIcons.draw_castle_glyph(self, c, s, accent)
			"tower":
				MenuIcons.draw_tower_glyph(self, c, s, accent)
			"locked":
				MenuIcons.draw_lock_glyph(self, c, s, accent)
			_:
				# Solo field compass star
				draw_arc(c, s * 0.92, 0.0, TAU, 24, accent, 1.6, true)
				for k in 4:
					var a := float(k) * PI * 0.5
					draw_line(c + Vector2(cos(a), sin(a)) * (s * 0.25), c + Vector2(cos(a), sin(a)) * (s * 0.92), MenuTheme.GOLD_BRIGHT, 1.8, true)


## Framed 42x42 skill icon emblem keyed to SkillData skill keys and properties.
class SkillEmblem:
	extends Control

	var skill_key := "golpe"
	var skill: Dictionary = {}
	var accent := MenuTheme.GOLD
	var highlighted := false

	func _init(key: String = "golpe", data: Dictionary = {}, col: Color = MenuTheme.GOLD, sz: float = 42.0) -> void:
		skill_key = key
		skill = data
		accent = col
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		# Idle emblems share one neutral look. Per-skill accent borders made
		# untouched icons read as pre-selected buttons.
		var bg := Color(0.07, 0.085, 0.13, 0.96)
		draw_rect(rect, bg)
		draw_rect(Rect2(2, 2, size.x - 4, size.y * 0.44), Color(1.0, 1.0, 1.0, 0.08))
		var border_col := MenuTheme.GOLD_BRIGHT if highlighted else Color(0.75, 0.80, 0.94, 0.30)
		draw_rect(Rect2(1, 1, size.x - 2, size.y - 2), border_col, false, 2.0 if highlighted else 1.4)
		var c := size * 0.5
		var s := minf(size.x, size.y) * 0.30
		var fg := Color(1.0, 0.97, 0.88, 0.96)
		var sh := Color(0.0, 0.0, 0.0, 0.55)
		_draw_glyph(c + Vector2(1.2, 1.2), s, sh)
		_draw_glyph(c, s, fg)

	func _draw_glyph(c: Vector2, s: float, col: Color) -> void:
		match skill_key:
			"golpe":
				draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, 2.6, true)
				draw_line(c + Vector2(-s * 0.65, s * 0.15), c + Vector2(-s * 0.15, s * 0.65), col, 2.2, true)
			"hook":
				draw_line(c + Vector2(-s, s * 0.8), c + Vector2(s * 0.5, -s * 0.5), col, 2.2, true)
				draw_arc(c + Vector2(s * 0.35, -s * 0.35), s * 0.55, -2.5, 0.9, 16, col, 2.3, true)
			"aegis", "sanctum", "bastion":
				var pts := PackedVector2Array([
					c + Vector2(0, -s),
					c + Vector2(s * 0.85, -s * 0.48),
					c + Vector2(s * 0.68, s * 0.42),
					c + Vector2(0, s),
					c + Vector2(-s * 0.68, s * 0.42),
					c + Vector2(-s * 0.85, -s * 0.48),
				])
				draw_polyline(pts + PackedVector2Array([pts[0]]), col, 2.2, true)
				if skill_key == "sanctum":
					draw_circle(c, s * 0.32, col)
			"blood_pact":
				var drop := PackedVector2Array([
					c + Vector2(0, -s),
					c + Vector2(s * 0.68, s * 0.25),
					c + Vector2(s * 0.42, s * 0.88),
					c + Vector2(0, s),
					c + Vector2(-s * 0.42, s * 0.88),
					c + Vector2(-s * 0.68, s * 0.25),
				])
				draw_colored_polygon(drop, col)
			"still_field", "war_stomp", "sanctuary", "unbreakable":
				draw_arc(c, s * 0.95, 0.0, TAU, 24, col, 2.0, true)
				draw_arc(c, s * 0.52, 0.0, TAU, 18, col, 1.8, true)
				draw_circle(c, s * 0.18, col)
			"blade_storm":
				draw_arc(c, s * 0.92, -0.4, 2.5, 20, col, 2.6, true)
				draw_arc(c, s * 0.58, 2.6, 5.5, 18, col, 2.0, true)
			"charge", "shadow_blink", "adrenaline":
				draw_polyline(PackedVector2Array([c + Vector2(-s * 0.85, -s * 0.65), c + Vector2(-s * 0.1, 0), c + Vector2(-s * 0.85, s * 0.65)]), col, 2.4, true)
				draw_polyline(PackedVector2Array([c + Vector2(s * 0.05, -s * 0.65), c + Vector2(s * 0.85, 0), c + Vector2(s * 0.05, s * 0.65)]), col, 2.4, true)
			"crushing_leap", "meteor":
				draw_circle(c + Vector2(s * 0.22, s * 0.22), s * 0.58, col)
				draw_line(c + Vector2(-s, -s), c + Vector2(-s * 0.15, -s * 0.15), col, 2.4, true)
				draw_line(c + Vector2(-s * 0.95, -s * 0.35), c + Vector2(-s * 0.35, -s * 0.05), col, 1.8, true)
			"second_wind", "cure", "cleanse":
				draw_rect(Rect2(c.x - s * 0.28, c.y - s * 0.95, s * 0.56, s * 1.9), col)
				draw_rect(Rect2(c.x - s * 0.95, c.y - s * 0.28, s * 1.9, s * 0.56), col)
			"keen_edge", "killer_instinct", "zeal", "blinding_powder":
				for k in 4:
					var a := float(k) * PI * 0.25
					var v := Vector2(cos(a), sin(a)) * s
					draw_line(c - v, c + v, col, 2.1, true)
				draw_circle(c, s * 0.25, col)
			"vanish", "fade", "predator":
				draw_arc(c + Vector2(0, s * 0.32), s * 0.98, -2.55, -0.59, 16, col, 2.1, true)
				draw_arc(c + Vector2(0, -s * 0.32), s * 0.98, 0.59, 2.55, 16, col, 2.1, true)
				draw_circle(c, s * 0.30, col)
			"shadow_clones":
				draw_circle(c + Vector2(-s * 0.42, -s * 0.28), s * 0.32, col)
				draw_circle(c + Vector2(s * 0.42, -s * 0.28), s * 0.32, col)
				draw_arc(c + Vector2(-s * 0.42, s * 0.72), s * 0.48, PI, TAU, 12, col, 2.0, true)
				draw_arc(c + Vector2(s * 0.42, s * 0.72), s * 0.48, PI, TAU, 12, col, 2.0, true)
			"pinning_shot", "arrow_rain", "backstep_volley":
				draw_line(c + Vector2(-s * 0.9, s * 0.8), c + Vector2(s * 0.9, -s * 0.8), col, 2.2, true)
				draw_polyline(PackedVector2Array([c + Vector2(s * 0.25, -s * 0.8), c + Vector2(s * 0.9, -s * 0.8), c + Vector2(s * 0.9, -s * 0.15)]), col, 2.0, true)
				if skill_key == "arrow_rain":
					draw_line(c + Vector2(-s * 0.95, s * 0.1), c + Vector2(s * 0.15, -s * 0.9), col, 1.8, true)
					draw_line(c + Vector2(-s * 0.1, s * 0.9), c + Vector2(s * 0.95, -s * 0.1), col, 1.8, true)
			"explosive_trap":
				draw_circle(c, s * 0.52, col)
				for k in 6:
					var a := float(k) * TAU / 6.0
					draw_line(c + Vector2(cos(a), sin(a)) * (s * 0.58), c + Vector2(cos(a), sin(a)) * (s * 0.98), col, 2.0, true)
			"mana_shield":
				var hex := PackedVector2Array()
				for k in 6:
					var a := float(k) * TAU / 6.0 - PI * 0.5
					hex.append(c + Vector2(cos(a), sin(a)) * s)
				draw_polyline(hex + PackedVector2Array([hex[0]]), col, 2.1, true)
				draw_circle(c, s * 0.30, col)
			"shrink", "slumber_mist":
				draw_arc(c, s * 0.85, 0.3, 4.9, 20, col, 2.2, true)
				draw_arc(c, s * 0.45, 2.0, 6.1, 16, col, 1.8, true)
			"white_rain", "black_rain":
				for dx in [-s * 0.58, 0.0, s * 0.58]:
					draw_line(c + Vector2(dx, -s * 0.85), c + Vector2(dx, s * 0.85), col, 2.2, true)
			"dark_bolt":
				draw_circle(c, s * 0.52, col)
				draw_arc(c, s * 0.92, 0.0, TAU, 20, col, 1.8, true)
			_:
				draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, 2.4, true)
				draw_circle(c, s * 0.25, col)


static func skill_accent(class_code: String, skill: Dictionary) -> Color:
	if skill.has("heal") or skill.has("sanctuary_hp") or skill.has("cleanse"):
		return Color(0.95, 0.88, 0.48)
	if skill.has("absorb") or skill.has("aegis") or skill.has("mana_shield"):
		return Color(0.36, 0.70, 1.0)
	if skill.has("stealth") or skill.has("clones"):
		return Color(0.72, 0.42, 0.95)
	match class_code:
		"paladin":
			return Color(0.95, 0.78, 0.34)
		"warrior":
			return Color(0.92, 0.40, 0.26)
		"assassin":
			return Color(0.76, 0.36, 0.92)
		"archer":
			return Color(0.36, 0.82, 0.54)
		"white_mage":
			return Color(0.98, 0.90, 0.54)
		"black_mage":
			return Color(0.68, 0.36, 0.98)
		_:
			return MenuTheme.GOLD
