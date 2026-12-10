class_name ClassBodies
extends RefCounted
## Resolves the shipped Tripo class body GLB for a (class, gender) pair.
##
## Native gender for each class keeps the original hero mesh path so
## liber-scenario `mesh=tripo_<class>` contracts stay unchanged. Opposite-
## gender bodies live beside them as `*_female.glb` / `*_male.glb` and are
## used when present; otherwise the native body is the fallback (bone morph
## only) until the opposite-gender mesh ships.

const NATIVE_GENDER := {
	"paladin": "male",
	"warrior": "male",
	"black_mage": "male",
	"assassin": "female",
	"archer": "female",
	"white_mage": "female",
}

const BODY_SPECS := {
	"paladin": {
		"code": "tripo_paladin",
		"male": "res://assets/characters/paladin/Paladin.glb",
		"female": "res://assets/characters/paladin/Paladin_female.glb",
		"clips_male": "res://assets/characters/paladin/Paladin_clips.tres",
		"clips_female": "res://assets/characters/paladin/Paladin_female_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
	"warrior": {
		"code": "tripo_warrior",
		"male": "res://assets/characters/warrior/Warrior.glb",
		"female": "res://assets/characters/warrior/Warrior_female.glb",
		"clips_male": "res://assets/characters/warrior/Warrior_clips.tres",
		"clips_female": "res://assets/characters/warrior/Warrior_female_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
	"assassin": {
		"code": "tripo_assassin",
		"female": "res://assets/characters/assassin/Assassin.glb",
		"male": "res://assets/characters/assassin/Assassin_male.glb",
		"clips_female": "res://assets/characters/assassin/Assassin_clips.tres",
		"clips_male": "res://assets/characters/assassin/Assassin_male_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
	"archer": {
		"code": "tripo_archer",
		"female": "res://assets/characters/archer/Archer.glb",
		"male": "res://assets/characters/archer/Archer_male.glb",
		"clips_female": "res://assets/characters/archer/Archer_clips.tres",
		"clips_male": "res://assets/characters/archer/Archer_male_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
	"white_mage": {
		"code": "tripo_white_mage",
		"female": "res://assets/characters/white_mage/WhiteMage.glb",
		"male": "res://assets/characters/white_mage/WhiteMage_male.glb",
		"clips_female": "res://assets/characters/white_mage/WhiteMage_clips.tres",
		"clips_male": "res://assets/characters/white_mage/WhiteMage_male_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
	"black_mage": {
		"code": "tripo_black_mage",
		"male": "res://assets/characters/black_mage/BlackMage.glb",
		"female": "res://assets/characters/black_mage/BlackMage_female.glb",
		"clips_male": "res://assets/characters/black_mage/BlackMage_clips.tres",
		"clips_female": "res://assets/characters/black_mage/BlackMage_female_clips.tres",
		"yaw": -PI / 2.0,
		"y": -0.9,
		"scale": Vector3(2.2, 2.2, 2.2),
		"height": 2.2,
	},
}


static func normalize_class(class_or_mesh: String) -> String:
	var s := class_or_mesh.strip_edges().to_lower()
	if s.begins_with("tripo_"):
		s = s.substr(6)
	if BODY_SPECS.has(s):
		return s
	return "paladin"


static func mesh_code_for(class_or_mesh: String) -> String:
	var cls := normalize_class(class_or_mesh)
	return str(BODY_SPECS[cls]["code"])


static func native_gender(class_or_mesh: String) -> String:
	var cls := normalize_class(class_or_mesh)
	return str(NATIVE_GENDER.get(cls, "male"))


static func has_gender_body(class_or_mesh: String, gender: String) -> bool:
	var cls := normalize_class(class_or_mesh)
	var g := "female" if gender == "female" else "male"
	var spec: Dictionary = BODY_SPECS[cls]
	var path := str(spec.get(g, ""))
	return not path.is_empty() and ResourceLoader.exists(path)


## Returns a MESH_BODIES-compatible dictionary for the chosen gender.
## Falls back to the native-gender body when the opposite-gender GLB is absent.
static func resolve(class_or_mesh: String, gender: String = "male") -> Dictionary:
	var cls := normalize_class(class_or_mesh)
	var spec: Dictionary = BODY_SPECS[cls]
	var requested := "female" if gender == "female" else "male"
	var g := requested
	var native := native_gender(cls)
	var scene_path := str(spec.get(g, ""))
	var clips_path := str(spec.get("clips_" + g, ""))
	var fell_back := false
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		g = native
		fell_back = (g != requested)
		scene_path = str(spec.get(g, ""))
		clips_path = str(spec.get("clips_" + g, ""))
	if clips_path.is_empty() or not ResourceLoader.exists(clips_path):
		# Prefer native clips when the opposite-gender sidecar is not shipped yet.
		clips_path = str(spec.get("clips_" + native, ""))
	return {
		"code": str(spec["code"]),
		"class": cls,
		"gender": g,
		"scene": scene_path,
		"clips": clips_path,
		"yaw": float(spec.get("yaw", -PI / 2.0)),
		"y": float(spec.get("y", -0.9)),
		"scale": spec.get("scale", Vector3(2.2, 2.2, 2.2)) as Vector3,
		"height": float(spec.get("height", 2.2)),
		"uses_native_fallback": fell_back,
	}
