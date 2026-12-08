extends RefCounted
## The tower speaks five languages. Class names and nation names are not in
## this table.


const KEYS := ["title", "floor", "level", "fell", "bonus", "enter", "death"]

const EXPECTED := {
	"pt-BR": {
		"title": "Torre Infinita",
		"floor": "Andar",
		"level": "Nível",
		"fell": "Você caiu",
		"bonus": "+5% de HP, MP e dano",
		"enter": "Rocket, Arbone e Uni estão em guerra pelo direito de taxar o éter.",
		"death": "Você caiu. A guerra segue contratando, e o poço segue sem taxa.",
	},
	"en": {
		"title": "Infinity Tower",
		"floor": "Floor",
		"level": "Level",
		"fell": "You fell",
		"bonus": "+5% HP, MP, and damage",
		"enter": "Rocket, Arbone, and Uni are at war over the right to tax the ether.",
		"death": "You fell. The war keeps hiring, and the well stays untaxed.",
	},
	"es-AR": {
		"title": "Torre infinita",
		"floor": "Piso",
		"level": "Nivel",
		"fell": "Te caiste",
		"bonus": "+5% de HP, MP y daño",
		"enter": "Rocket, Arbone y Uni están en guerra por el derecho a gravar el éter.",
		"death": "Te caiste. La guerra sigue contratando, y el pozo sigue sin impuesto.",
	},
	"fr": {
		"title": "Tour infinie",
		"floor": "Étage",
		"level": "Niveau",
		"fell": "Vous êtes tombé",
		"bonus": "+5 % de PV, de PM et de dégâts",
		"enter": "Rocket, Arbone et Uni se font la guerre pour le droit de taxer l'éther.",
		"death": "Vous êtes tombé. La guerre continue d'engager, et le puits reste libre d'impôt.",
	},
	"de": {
		"title": "Endloser Turm",
		"floor": "Stock",
		"level": "Stufe",
		"fell": "Du bist gefallen",
		"bonus": "+5 % LP, MP und Schaden",
		"enter": "Rocket, Arbone und Uni führen Krieg um das Recht, den Äther zu besteuern.",
		"death": "Du bist gefallen. Der Krieg wirbt weiter, und der Brunnen bleibt unbesteuert.",
	},
}

const FLOORS := {
	"pt-BR": [
		"As companhias livres tomam o primeiro degrau. As coroas pagam. O poço, não.",
		"Arbone manda moeda pela escada. Os mantos sobem mesmo assim.",
		"Uni chama o éter de dádiva. Dádiva com taxa ainda é domínio.",
		"Rocket quer o poço para as forjas. Aço não possui a luz.",
		"As companhias ficam com a moeda e não dobram o joelho.",
		"Acima das bandeiras, o éter continua sem dono.",
	],
	"en": [
		"The free companies take the first stair. The crowns pay. The well does not.",
		"Arbone sends coin up the stair. The cloaks climb anyway.",
		"Uni calls the ether a gift. A taxed gift is still a claim.",
		"Rocket wants the well for its forges. Steel does not own the light.",
		"The companies keep the coin and will not kneel.",
		"Above the banners, the ether still belongs to no one.",
	],
	"es-AR": [
		"Las compañías libres toman el primer escalón. Las coronas pagan. El pozo, no.",
		"Arbone manda moneda por la escalera. Los mantos suben igual.",
		"Uni llama al éter un don. Un don con impuesto sigue siendo dominio.",
		"Rocket quiere el pozo para sus forjas. El acero no es dueño de la luz.",
		"Las compañías se quedan con la moneda y no hincan la rodilla.",
		"Arriba de las banderas, el éter sigue sin dueño.",
	],
	"fr": [
		"Les compagnies libres prennent la première marche. Les couronnes paient. Le puits, non.",
		"Arbone envoie sa monnaie dans l'escalier. Les manteaux montent quand même.",
		"Uni appelle l'éther un don. Un don taxé reste une prise.",
		"Rocket veut le puits pour ses forges. L'acier ne possède pas la lumière.",
		"Les compagnies gardent la monnaie et ne plient pas le genou.",
		"Au-dessus des bannières, l'éther n'est toujours à personne.",
	],
	"de": [
		"Die freien Kompanien nehmen die erste Stufe. Die Kronen zahlen. Der Brunnen nicht.",
		"Arbone schickt Münze die Treppe hinauf. Die Mäntel steigen trotzdem.",
		"Uni nennt den Äther ein Geschenk. Ein Geschenk mit Steuer bleibt ein Anspruch.",
		"Rocket will den Brunnen für seine Schmieden. Stahl besitzt das Licht nicht.",
		"Die Kompanien behalten die Münze und beugen das Knie nicht.",
		"Über den Bannern gehört der Äther noch immer niemandem.",
	],
}


static func run() -> Dictionary:
	var failures: Array[String] = []
	if Locale.CODES.size() != 5:
		failures.append("there are not five languages")
	if Locale.normalize("nope") != "pt-BR" or Locale.normalize("") != "pt-BR":
		failures.append("an unknown language does not fall back to pt-BR")
	for code in Locale.CODES:
		if not EXPECTED.has(code):
			failures.append("missing expected copy for %s" % code)
			continue
		var want: Dictionary = EXPECTED[code]
		if Locale.name(code).is_empty():
			failures.append("%s has no button name" % code)
		for key in KEYS:
			var got := Locale.line(code, key)
			if got != str(want[key]):
				failures.append("%s %s is %s" % [code, key, got])
		var floors: Array = FLOORS[code]
		if floors.size() != 6:
			failures.append("%s does not have six floor lines" % code)
		for index in floors.size():
			var spoken := Locale.floor_line(code, index + 1)
			if spoken != str(floors[index]):
				failures.append("%s floor %d is %s" % [code, index + 1, spoken])
		if Locale.floor_line(code, 7) != str(floors[0]):
			failures.append("%s floor 7 does not repeat floor 1" % code)
	if Locale.line("es-AR", "fell") != "Te caiste":
		failures.append("Argentine Spanish does not use voseo")
	if Locale.line("es-AR", "death") != "Te caiste. La guerra sigue contratando, y el pozo sigue sin impuesto.":
		failures.append("Argentine Spanish death line does not use voseo")
	return {"pass": failures.is_empty(), "failures": failures}
