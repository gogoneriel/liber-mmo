extends RefCounted
## Unit tests for CharacterAppearance schema, sanitization, bounds, palettes,
## cosmetic scale calculation, and compact encode/decode serialization.


static func run() -> Dictionary:
	var failures: Array[String] = []

	var def := CharacterAppearance.defaults()
	if def["gender"] != "male":
		failures.append("default gender must be male")
	if bool(def["hide_helmet"]) != true:
		failures.append("default hide_helmet must be true (Show Face)")
	if not is_equal_approx(float(def["height"]), 1.0) or not is_equal_approx(float(def["weight"]), 1.0):
		failures.append("default height/weight must be 1.0")

	# Sanitize clamps hostile / out-of-range RPC values cleanly.
	var bad := {
		"gender": "alien",
		"face": 999,
		"hair": -5,
		"skin": 99,
		"hair_color": -2,
		"eye_color": 42,
		"facial_hair": 99,
		"height": 50.0,
		"weight": 0.01,
		"hide_helmet": true,
	}
	var clean := CharacterAppearance.sanitize(bad)
	if clean["gender"] != "male":
		failures.append("unknown gender did not normalize to male")
	if int(clean["face"]) != CharacterAppearance.MALE_FACE_COUNT - 1:
		failures.append("face upper clamp failed for male")
	if int(clean["hair"]) != 0:
		failures.append("hair lower clamp failed")
	if int(clean["skin"]) != CharacterAppearance.SKIN_PALETTE.size() - 1:
		failures.append("skin upper clamp failed")
	if int(clean["hair_color"]) != 0:
		failures.append("hair_color lower clamp failed")
	if int(clean["eye_color"]) != CharacterAppearance.EYE_PALETTE.size() - 1:
		failures.append("eye_color upper clamp failed")
	if not is_equal_approx(float(clean["height"]), CharacterAppearance.HEIGHT_MAX):
		failures.append("height upper clamp failed: %.2f" % float(clean["height"]))
	if not is_equal_approx(float(clean["weight"]), CharacterAppearance.WEIGHT_MIN):
		failures.append("weight lower clamp failed: %.2f" % float(clean["weight"]))
	if not bool(clean["hide_helmet"]):
		failures.append("hide_helmet true did not survive sanitize")

	# Female appearance forces facial_hair to 0 and clamps Madara face index.
	var fem := CharacterAppearance.sanitize({"gender": "female", "facial_hair": 3, "face": 6, "height": 1.08, "weight": 0.92, "hide_helmet": true})
	if fem["gender"] != "female" or int(fem["facial_hair"]) != 0:
		failures.append("female facial_hair must sanitize to 0")
	if int(fem["face"]) != CharacterAppearance.FEMALE_FACE_COUNT - 1:
		failures.append("female face must clamp Madara index 6 -> %d" % (CharacterAppearance.FEMALE_FACE_COUNT - 1))
	if CharacterAppearance.face_count_for_gender("male") != 7:
		failures.append("male face_count_for_gender must be 7")
	if CharacterAppearance.face_count_for_gender("female") != 6:
		failures.append("female face_count_for_gender must be 6")

	# Madara (male face 6) round-trips encode/decode and preserves albedo.
	var madara := CharacterAppearance.sanitize({"gender": "male", "face": 6, "hide_helmet": true})
	if int(madara["face"]) != 6:
		failures.append("male Madara face 6 must be accepted")
	var madara_decoded := CharacterAppearance.decode(CharacterAppearance.encode(madara))
	if not CharacterAppearance.equals(madara, madara_decoded):
		failures.append("Madara encode/decode roundtrip failed")
	if not CharacterHead.preserves_albedo("male", 6):
		failures.append("CharacterHead.preserves_albedo must be true for male/6")
	if CharacterHead.preserves_albedo("female", 0):
		failures.append("CharacterHead.preserves_albedo must be false for female/0")
	if not CharacterHead.has_tripo_head("male", 6):
		failures.append("CharacterHead.has_tripo_head missing male_6.glb")

	# Cosmetic scale and visual height math across wide anatomical bounds.
	var base_scale := Vector3(2.2, 2.2, 2.2)
	var tall_heavy := CharacterAppearance.body_scale(base_scale, {"gender": "male", "height": 1.22, "weight": 1.30})
	var short_slim := CharacterAppearance.body_scale(base_scale, {"gender": "female", "height": 0.80, "weight": 0.78})
	if not (tall_heavy.y > base_scale.y * 1.20 and tall_heavy.x > base_scale.x * 1.05):
		failures.append("tall_heavy scale should exceed base cleanly")
	if not (short_slim.y < base_scale.y * 0.82 and short_slim.x < base_scale.x * 0.96):
		failures.append("short_slim scale should be smaller than base")
	var vh := CharacterAppearance.visual_height(2.2, {"height": 1.20})
	if not is_equal_approx(vh, 2.64):
		failures.append("visual_height mismatch: %.3f" % vh)

	# Encode / decode round-trip.
	var sample := CharacterAppearance.sanitize({
		"gender": "female",
		"face": 4,
		"hair": 3,
		"skin": 2,
		"hair_color": 5,
		"eye_color": 0,
		"facial_hair": 2,
		"height": 1.07,
		"weight": 0.94,
		"hide_helmet": true,
	})
	var decoded := CharacterAppearance.decode(CharacterAppearance.encode(sample))
	if not CharacterAppearance.equals(sample, decoded):
		failures.append("encode/decode roundtrip mismatch: %s vs %s" % [str(sample), str(decoded)])

	# Randomizer always returns valid, sanitized entries.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for _i in 12:
		var r := CharacterAppearance.randomize_appearance(rng, true)
		if not CharacterAppearance.equals(r, CharacterAppearance.sanitize(r)):
			failures.append("randomize_appearance produced unsanitized output")
		if not bool(r["hide_helmet"]):
			failures.append("randomize_appearance did not honor keep_helmet_hidden=true")

	# All 12 (class x gender) body GLBs and clip libraries must ship with no fallback.
	var all_classes := ["paladin", "warrior", "assassin", "archer", "white_mage", "black_mage"]
	var all_genders := ["male", "female"]
	for cls in all_classes:
		for g in all_genders:
			if not ClassBodies.has_gender_body(cls, g):
				failures.append("ClassBodies.has_gender_body missing for %s/%s" % [cls, g])
			var resolved := ClassBodies.resolve(cls, g)
			if str(resolved.get("gender", "")) != g:
				failures.append("ClassBodies.resolve gender mismatch for %s/%s: got %s" % [cls, g, str(resolved.get("gender", ""))])
			if bool(resolved.get("uses_native_fallback", true)):
				failures.append("ClassBodies.resolve used native fallback for %s/%s" % [cls, g])
			var clips_path := str(resolved.get("clips", ""))
			if clips_path.is_empty() or not ResourceLoader.exists(clips_path):
				failures.append("ClassBodies.resolve missing clips library for %s/%s: %s" % [cls, g, clips_path])

	return {"pass": failures.is_empty(), "failures": failures}
