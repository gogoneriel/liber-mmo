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
		"enter": "Rocket, Arbone e Uni estão em guerra pelo direito de taxar o éter.",
		"death": "Você caiu. A guerra segue contratando, e o poço segue sem taxa.",
		"floors": [
			"As companhias livres tomam o primeiro degrau. As coroas pagam. O poço, não.",
			"Arbone manda moeda pela escada. Os mantos sobem mesmo assim.",
			"Uni chama o éter de dádiva. Dádiva com taxa ainda é domínio.",
			"Rocket quer o poço para as forjas. Aço não possui a luz.",
			"As companhias ficam com a moeda e não dobram o joelho.",
			"Acima das bandeiras, o éter continua sem dono.",
		],
	},
	"en": {
		"title": "Infinity Tower",
		"floor": "Floor",
		"level": "Level",
		"fell": "You fell",
		"bonus": "+5% HP, MP, and damage",
		"enter": "Rocket, Arbone, and Uni are at war over the right to tax the ether.",
		"death": "You fell. The war keeps hiring, and the well stays untaxed.",
		"floors": [
			"The free companies take the first stair. The crowns pay. The well does not.",
			"Arbone sends coin up the stair. The cloaks climb anyway.",
			"Uni calls the ether a gift. A taxed gift is still a claim.",
			"Rocket wants the well for its forges. Steel does not own the light.",
			"The companies keep the coin and will not kneel.",
			"Above the banners, the ether still belongs to no one.",
		],
	},
	"es-AR": {
		"title": "Torre infinita",
		"floor": "Piso",
		"level": "Nivel",
		"fell": "Te caiste",
		"bonus": "+5% de HP, MP y daño",
		"enter": "Rocket, Arbone y Uni están en guerra por el derecho a gravar el éter.",
		"death": "Te caiste. La guerra sigue contratando, y el pozo sigue sin impuesto.",
		"floors": [
			"Las compañías libres toman el primer escalón. Las coronas pagan. El pozo, no.",
			"Arbone manda moneda por la escalera. Los mantos suben igual.",
			"Uni llama al éter un don. Un don con impuesto sigue siendo dominio.",
			"Rocket quiere el pozo para sus forjas. El acero no es dueño de la luz.",
			"Las compañías se quedan con la moneda y no hincan la rodilla.",
			"Arriba de las banderas, el éter sigue sin dueño.",
		],
	},
	"fr": {
		"title": "Tour infinie",
		"floor": "Étage",
		"level": "Niveau",
		"fell": "Vous êtes tombé",
		"bonus": "+5 % de PV, de PM et de dégâts",
		"enter": "Rocket, Arbone et Uni se font la guerre pour le droit de taxer l'éther.",
		"death": "Vous êtes tombé. La guerre continue d'engager, et le puits reste libre d'impôt.",
		"floors": [
			"Les compagnies libres prennent la première marche. Les couronnes paient. Le puits, non.",
			"Arbone envoie sa monnaie dans l'escalier. Les manteaux montent quand même.",
			"Uni appelle l'éther un don. Un don taxé reste une prise.",
			"Rocket veut le puits pour ses forges. L'acier ne possède pas la lumière.",
			"Les compagnies gardent la monnaie et ne plient pas le genou.",
			"Au-dessus des bannières, l'éther n'est toujours à personne.",
		],
	},
	"de": {
		"title": "Endloser Turm",
		"floor": "Stock",
		"level": "Stufe",
		"fell": "Du bist gefallen",
		"bonus": "+5 % LP, MP und Schaden",
		"enter": "Rocket, Arbone und Uni führen Krieg um das Recht, den Äther zu besteuern.",
		"death": "Du bist gefallen. Der Krieg wirbt weiter, und der Brunnen bleibt unbesteuert.",
		"floors": [
			"Die freien Kompanien nehmen die erste Stufe. Die Kronen zahlen. Der Brunnen nicht.",
			"Arbone schickt Münze die Treppe hinauf. Die Mäntel steigen trotzdem.",
			"Uni nennt den Äther ein Geschenk. Ein Geschenk mit Steuer bleibt ein Anspruch.",
			"Rocket will den Brunnen für seine Schmieden. Stahl besitzt das Licht nicht.",
			"Die Kompanien behalten die Münze und beugen das Knie nicht.",
			"Über den Bannern gehört der Äther noch immer niemandem.",
		],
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


## The sentence for the floor you are about to fight. Floor 7 repeats floor 1.
static func floor_line(code: String, floor_n: int) -> String:
	var table: Dictionary = LINES[normalize(code)]
	var floors: Array = table["floors"]
	var index := (maxi(floor_n, 1) - 1) % floors.size()
	return str(floors[index])
