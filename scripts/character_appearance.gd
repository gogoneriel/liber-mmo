class_name CharacterAppearance
extends RefCounted
## Pure appearance model for LiberEther MMO character creation.
##
## Strictly cosmetic: height and weight scale only the visual mesh and
## overhead nameplate offset. The gameplay collision capsule stays
## radius 0.4 and height 1.8 for every class, gender, and build.
## All fields are validated with sanitize() before crossing ENet RPCs.

const GENDERS := ["male", "female"]
const MALE_FACE_COUNT := 7
const FEMALE_FACE_COUNT := 6
## Max face index span across genders (FACE_KEYS length). Prefer face_count_for_gender().
const FACE_COUNT := MALE_FACE_COUNT
const HAIR_COUNT := 6
const FACIAL_HAIR_COUNT := 4

const HEIGHT_MIN := 0.80
const HEIGHT_MAX := 1.22
const HEIGHT_DEFAULT := 1.00

const WEIGHT_MIN := 0.78
const WEIGHT_MAX := 1.30
const WEIGHT_DEFAULT := 1.00

## 6 curated skin tones (porcelain -> warm fair -> olive -> golden bronze -> rich umber -> deep obsidian-bronze).
const SKIN_PALETTE: Array[Color] = [
	Color(0.95, 0.82, 0.74),
	Color(0.89, 0.72, 0.60),
	Color(0.80, 0.62, 0.48),
	Color(0.67, 0.47, 0.34),
	Color(0.49, 0.32, 0.22),
	Color(0.31, 0.20, 0.14),
]

## 8 curated hair colors.
const HAIR_PALETTE: Array[Color] = [
	Color(0.09, 0.09, 0.11), # Obsidian
	Color(0.28, 0.17, 0.10), # Chestnut
	Color(0.76, 0.64, 0.41), # Ash Blonde
	Color(0.56, 0.14, 0.11), # Crimson
	Color(0.84, 0.87, 0.92), # Silver-White
	Color(0.36, 0.20, 0.56), # Arcane Violet
	Color(0.62, 0.30, 0.13), # Copper
	Color(0.11, 0.18, 0.34), # Midnight Blue
]

## 6 curated eye colors (iris tint with slight arcane catchlight).
const EYE_PALETTE: Array[Color] = [
	Color(0.94, 0.70, 0.22), # Amber Gold
	Color(0.24, 0.56, 0.96), # Sapphire
	Color(0.22, 0.78, 0.44), # Emerald
	Color(0.90, 0.22, 0.24), # Crimson
	Color(0.68, 0.38, 0.96), # Violet
	Color(0.76, 0.88, 0.96), # Ice Silver
]

const FACE_KEYS := [
	"face_heroic",
	"face_sharp",
	"face_noble",
	"face_weathered",
	"face_youthful",
	"face_mystic",
	"face_madara",
]

const HAIR_KEYS := [
	"hair_swept",
	"hair_braid",
	"hair_long",
	"hair_undercut",
	"hair_ponytail",
	"hair_cropped",
]

const FACIAL_HAIR_KEYS := [
	"beard_none",
	"beard_stubble",
	"beard_short",
	"beard_full",
]

## Per-face geometric sculpt factors read by CharacterHead.
const FACE_SCULPTS: Array[Dictionary] = [
	# 0: Heroic — balanced jaw, steady brow, noble nose
	{"jaw_w": 1.00, "jaw_h": 1.00, "cheek": 1.00, "eye_size": 1.00, "eye_tilt": 0.00, "brow": 0.00, "nose_l": 1.00, "lip_w": 1.00},
	# 1: Sharp — angular cheekbones, fierce narrowed eyes, pronounced chin
	{"jaw_w": 0.88, "jaw_h": 1.06, "cheek": 1.10, "eye_size": 0.90, "eye_tilt": 0.14, "brow": -0.06, "nose_l": 1.08, "lip_w": 0.92},
	# 2: Noble — refined oval jaw, high brows, poised eyes
	{"jaw_w": 0.92, "jaw_h": 1.03, "cheek": 1.05, "eye_size": 1.06, "eye_tilt": 0.04, "brow": 0.05, "nose_l": 1.02, "lip_w": 0.96},
	# 3: Weathered — broader jaw, strong brow ridge, stern gaze
	{"jaw_w": 1.12, "jaw_h": 0.96, "cheek": 1.04, "eye_size": 0.86, "eye_tilt": -0.04, "brow": -0.10, "nose_l": 1.05, "lip_w": 1.06},
	# 4: Youthful — softer rounded jaw, larger bright eyes, light brow
	{"jaw_w": 0.94, "jaw_h": 0.93, "cheek": 0.96, "eye_size": 1.16, "eye_tilt": 0.02, "brow": 0.07, "nose_l": 0.90, "lip_w": 0.94},
	# 5: Mystic — slender elongated face, arched brows, luminous almond eyes
	{"jaw_w": 0.84, "jaw_h": 1.08, "cheek": 1.08, "eye_size": 1.12, "eye_tilt": 0.18, "brow": 0.08, "nose_l": 1.04, "lip_w": 0.90},
	# 6: Madara — male portrait likeness bust
	{"jaw_w": 0.98, "jaw_h": 1.02, "cheek": 1.04, "eye_size": 1.02, "eye_tilt": 0.02, "brow": -0.02, "nose_l": 1.05, "lip_w": 1.00},
]


static func face_count_for_gender(gender: String) -> int:
	return FEMALE_FACE_COUNT if gender == "female" else MALE_FACE_COUNT


static func defaults(gender: String = "male") -> Dictionary:
	var g := gender if gender in GENDERS else "male"
	return {
		"gender": g,
		"face": 0,
		"hair": 0,
		"skin": 1,
		"hair_color": 0,
		"eye_color": 1,
		"facial_hair": 0,
		"height": HEIGHT_DEFAULT,
		"weight": WEIGHT_DEFAULT,
		# Character creation defaults to Show Face so players see custom heads first.
		"hide_helmet": true,
	}


static func sanitize(raw: Variant) -> Dictionary:
	var out := defaults()
	if not (raw is Dictionary):
		return out
	var d := raw as Dictionary
	var g := str(d.get("gender", "male")).strip_edges().to_lower()
	out["gender"] = g if g in GENDERS else "male"
	out["face"] = clampi(int(d.get("face", 0)), 0, face_count_for_gender(str(out["gender"])) - 1)
	out["hair"] = clampi(int(d.get("hair", 0)), 0, HAIR_COUNT - 1)
	out["skin"] = clampi(int(d.get("skin", 1)), 0, SKIN_PALETTE.size() - 1)
	out["hair_color"] = clampi(int(d.get("hair_color", 0)), 0, HAIR_PALETTE.size() - 1)
	out["eye_color"] = clampi(int(d.get("eye_color", 1)), 0, EYE_PALETTE.size() - 1)
	var fh := clampi(int(d.get("facial_hair", 0)), 0, FACIAL_HAIR_COUNT - 1)
	out["facial_hair"] = 0 if out["gender"] == "female" else fh
	var h := float(d.get("height", HEIGHT_DEFAULT))
	if is_nan(h) or is_inf(h):
		h = HEIGHT_DEFAULT
	out["height"] = snappedf(clampf(h, HEIGHT_MIN, HEIGHT_MAX), 0.01)
	var w := float(d.get("weight", WEIGHT_DEFAULT))
	if is_nan(w) or is_inf(w):
		w = WEIGHT_DEFAULT
	out["weight"] = snappedf(clampf(w, WEIGHT_MIN, WEIGHT_MAX), 0.01)
	if d.has("hide_helmet"):
		out["hide_helmet"] = bool(d["hide_helmet"])
	return out


static func equals(a: Dictionary, b: Dictionary) -> bool:
	var ca := sanitize(a)
	var cb := sanitize(b)
	return ca["gender"] == cb["gender"] \
		and int(ca["face"]) == int(cb["face"]) \
		and int(ca["hair"]) == int(cb["hair"]) \
		and int(ca["skin"]) == int(cb["skin"]) \
		and int(ca["hair_color"]) == int(cb["hair_color"]) \
		and int(ca["eye_color"]) == int(cb["eye_color"]) \
		and int(ca["facial_hair"]) == int(cb["facial_hair"]) \
		and is_equal_approx(float(ca["height"]), float(cb["height"])) \
		and is_equal_approx(float(ca["weight"]), float(cb["weight"])) \
		and bool(ca["hide_helmet"]) == bool(cb["hide_helmet"])


static func skin_color(appearance: Dictionary) -> Color:
	var clean := sanitize(appearance)
	return SKIN_PALETTE[int(clean["skin"])]


static func hair_color(appearance: Dictionary) -> Color:
	var clean := sanitize(appearance)
	return HAIR_PALETTE[int(clean["hair_color"])]


static func eye_color(appearance: Dictionary) -> Color:
	var clean := sanitize(appearance)
	return EYE_PALETTE[int(clean["eye_color"])]


static func face_sculpt(appearance: Dictionary) -> Dictionary:
	var clean := sanitize(appearance)
	return FACE_SCULPTS[int(clean["face"])]


## Cosmetic visual scale multiplier applied on top of a class's base mesh scale.
## Root Y follows height; root XZ follows weight. True male/female silhouettes
## come from ClassBodies GLBs — no gender XZ squash here.
static func body_scale(base_scale: Vector3, appearance: Dictionary) -> Vector3:
	var clean := sanitize(appearance)
	var h := float(clean["height"])
	var w := float(clean["weight"])
	var xz := 1.0 + (w - 1.0) * 0.28
	return Vector3(base_scale.x * xz, base_scale.y * h, base_scale.z * xz)


## Cosmetic visual height used for overhead nameplates and target markers.
static func visual_height(base_height: float, appearance: Dictionary) -> float:
	var clean := sanitize(appearance)
	return base_height * float(clean["height"])


static func randomize_appearance(rng: RandomNumberGenerator = null, keep_helmet_hidden: bool = true) -> Dictionary:
	var r := rng
	if r == null:
		r = RandomNumberGenerator.new()
		r.randomize()
	var g: String = str(GENDERS[r.randi_range(0, GENDERS.size() - 1)])
	return sanitize({
		"gender": g,
		"face": r.randi_range(0, face_count_for_gender(g) - 1),
		"hair": r.randi_range(0, HAIR_COUNT - 1),
		"skin": r.randi_range(0, SKIN_PALETTE.size() - 1),
		"hair_color": r.randi_range(0, HAIR_PALETTE.size() - 1),
		"eye_color": r.randi_range(0, EYE_PALETTE.size() - 1),
		"facial_hair": 0 if g == "female" else r.randi_range(0, FACIAL_HAIR_COUNT - 1),
		"height": snappedf(r.randf_range(0.86, 1.16), 0.01),
		"weight": snappedf(r.randf_range(0.84, 1.20), 0.01),
		"hide_helmet": keep_helmet_hidden,
	})


## Compact CLI / log encoding: "g=female,f=2,hr=3,sk=1,hc=4,ec=2,fh=0,h=1.06,w=0.94,hh=1"
static func encode(appearance: Dictionary) -> String:
	var c := sanitize(appearance)
	return "g=%s,f=%d,hr=%d,sk=%d,hc=%d,ec=%d,fh=%d,h=%.2f,w=%.2f,hh=%d" % [
		str(c["gender"]),
		int(c["face"]),
		int(c["hair"]),
		int(c["skin"]),
		int(c["hair_color"]),
		int(c["eye_color"]),
		int(c["facial_hair"]),
		float(c["height"]),
		float(c["weight"]),
		1 if bool(c["hide_helmet"]) else 0,
	]


static func decode(text: String) -> Dictionary:
	var raw := defaults()
	for part in text.split(",", false):
		var kv := part.split("=", true, 1)
		if kv.size() != 2:
			continue
		var k := kv[0].strip_edges().to_lower()
		var v := kv[1].strip_edges()
		match k:
			"g", "gender":
				raw["gender"] = v
			"f", "face":
				raw["face"] = int(v)
			"hr", "hair":
				raw["hair"] = int(v)
			"sk", "skin":
				raw["skin"] = int(v)
			"hc", "hair_color":
				raw["hair_color"] = int(v)
			"ec", "eye_color":
				raw["eye_color"] = int(v)
			"fh", "facial_hair":
				raw["facial_hair"] = int(v)
			"h", "height":
				raw["height"] = float(v)
			"w", "weight":
				raw["weight"] = float(v)
			"hh", "hide_helmet":
				raw["hide_helmet"] = (v == "1" or v.to_lower() == "true")
	return sanitize(raw)
