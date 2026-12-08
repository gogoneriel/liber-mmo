class_name Locale
extends RefCounted
## The five languages of the tower visit. Class names and nation names stay
## the words in vision.md. Nothing here is written to disk.


const DEFAULT := "pt-BR"
const CODES := ["pt-BR", "en", "es-AR", "fr", "de"]

const NAMES := {
	"pt-BR": "Português",
	"en": "English",
	"es-AR": "Español (AR)",
	"fr": "Français",
	"de": "Deutsch",
}

const LINES := {
	"pt-BR": {
		"title": "Torre Infinita",
		"floor": "Andar",
		"level": "Nível",
		"fell": "Você caiu",
		"bonus": "+5% de HP, MP e dano",
		"enter": "Entrando na Torre Ether",
		"stair": "A escada do próximo andar",
		"leave": "Você deixou a Torre Ether",
	},
	"en": {
		"title": "Infinity Tower",
		"floor": "Floor",
		"level": "Level",
		"fell": "You fell",
		"bonus": "+5% HP, MP, and damage",
		"enter": "Entering the Ether Tower",
		"stair": "The stair to the next floor",
		"leave": "You left the Ether Tower",
	},
	"es-AR": {
		"title": "Torre infinita",
		"floor": "Piso",
		"level": "Nivel",
		"fell": "Te caiste",
		"bonus": "+5% de HP, MP y daño",
		"enter": "Entrando a la Torre Ether",
		"stair": "La escalera del próximo piso",
		"leave": "Dejaste la Torre Ether",
	},
	"fr": {
		"title": "Tour infinie",
		"floor": "Étage",
		"level": "Niveau",
		"fell": "Vous êtes tombé",
		"bonus": "+5 % de PV, de PM et de dégâts",
		"enter": "Entrée dans la Tour Ether",
		"stair": "L'escalier du prochain étage",
		"leave": "Vous avez quitté la Tour Ether",
	},
	"de": {
		"title": "Endloser Turm",
		"floor": "Stock",
		"level": "Stufe",
		"fell": "Du bist gefallen",
		"bonus": "+5 % LP, MP und Schaden",
		"enter": "Eintritt in den Ether-Turm",
		"stair": "Die Treppe zum nächsten Stock",
		"leave": "Du hast den Ether-Turm verlassen",
	},
}


static func normalize(code: String) -> String:
	if LINES.has(code):
		return code
	return DEFAULT


static func name(code: String) -> String:
	return str(NAMES[normalize(code)])


static func line(code: String, key: String) -> String:
	var table: Dictionary = LINES[normalize(code)]
	return str(table.get(key, ""))

