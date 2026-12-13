class_name ChangelogData
extends RefCounted
## Built-in localized community release notes + merge logic for live remote
## release entries passed in by the LiberEther Launcher via LIBER_UPDATE_STATE.
## Pure data/helpers only — zero filesystem or network access.

const BUILTIN_RELEASES := [
	{
		"build": "10",
		"date": "2026-12-11",
		"title": {
			"pt-BR": "Social, Grupos na Torre & Atualizações Rápidas",
			"en": "Social System, Tower Parties & Fast Patch Updates",
			"es": "Social, Grupos en la Torre y Actualizaciones Rápidas",
			"fr": "Social, Groupes de Tour et Mises à jour Rapides",
			"de": "Soziales, Turm-Gruppen & Schnelle Patch-Updates",
		},
		"summary": {
			"pt-BR": "Jogue com amigos de qualquer nação, gerencie até 6 heróis na conta e receba atualizações em segundos.",
			"en": "Team up with friends across nations, manage up to 6 heroes per account, and receive updates in seconds.",
			"es": "Jugá con amigos de cualquier nación, administrá hasta 6 héroes por cuenta y recibí actualizaciones en segundos.",
			"fr": "Jouez avec vos amis de toutes les nations, gérez jusqu'à 6 héros et profitez de mises à jour rapides.",
			"de": "Spiele mit Freunden jeder Nation, verwalte bis zu 6 Helden pro Konto und lade Updates in Sekunden.",
		},
		"highlights": {
			"pt-BR": [
				"Amigos, grupos multi-nação na mesma sala da Torre Infinita, sussurros e menu de clique direito no jogador",
				"Menu ESC completo, 6 slots de personagem por conta e janelas de Herói, Mochila, Missões e Guilda",
				"Launcher redesenhado: verifica atualizações antes do LiberPass e baixa só o pacote leve de código",
				"Novo botão Atualizações no menu principal com histórico da comunidade e verificação em 1 clique",
				"Correção na sincronização de personagens e detecção clara de versão ao entrar na Praça do Castelo",
			],
			"en": [
				"Friends list, mixed-nation parties sharing one Infinity Tower room, whispers, and right-click player menu",
				"Full ESC menu, 6-character account roster, and Hero, Bag, Quests & Guild windows",
				"Upgraded Launcher: checks updates before LiberPass and downloads only the lightweight code pack",
				"New Updates button in the main menu with community patch notes and 1-click update checks",
				"Fixed roster sync race and clear version mismatch detection when entering the Castle Square",
			],
			"es": [
				"Lista de amigos, grupos multi-nación en la misma sala de la Torre Infinita, susurros y menú contextual",
				"Menú ESC completo, 6 ranuras de personaje por cuenta y ventanas de Héroe, Bolsa, Misiones y Gremio",
				"Launcher renovado: verifica actualizaciones antes de LiberPass y descarga solo el paquete liviano de código",
				"Nuevo botón Actualizaciones en el menú principal con historial comunitario y verificación en 1 clic",
				"Corrección de sincronización de personajes y detección clara de versión al entrar a la Plaza",
			],
			"fr": [
				"Liste d'amis, groupes multi-nations partageant une salle de la Tour, chuchotements et menu contextuel",
				"Menu ESC complet, 6 emplacements de personnage et fenêtres Héros, Sac, Quêtes et Guilde",
				"Launcher modernisé : vérifie les mises à jour avant LiberPass et télécharge uniquement le pack léger de code",
				"Bouton Mises à jour dans le menu principal avec notes de version et vérification en 1 clic",
				"Correction de la synchronisation du roster et détection claire des versions sur la Place du Château",
			],
			"de": [
				"Freundesliste, nationsübergreifende Gruppen im Turm, Flüstern und Rechtsklick-Spielermenü",
				"Vollständiges ESC-Menü, 6 Charakter-Slots pro Konto sowie Held-, Taschen-, Quest- und Gildenfenster",
				"Neuer Launcher: prüft Updates vor LiberPass und lädt nur das schlanke Code-Paket",
				"Neuer Updates-Button im Hauptmenü mit Community-Patchnotes und 1-Klick-Prüfung",
				"Roster-Synchronisierung und klare Versionsprüfung beim Betreten des Schlossplatzes behoben",
			],
		},
	},
	{
		"build": "9",
		"date": "2026-12-11",
		"title": {
			"pt-BR": "Praça do Castelo, Duelos 1v1, Trocas & Casa de Leilões",
			"en": "Castle Square, 1v1 Duels, Trading & Auction House",
			"es": "Plaza del Castillo, Duelos 1v1, Intercambios y Subastas",
			"fr": "Place du Château, Duels 1v1, Échanges et Hôtel des Ventes",
			"de": "Schlossplatz, 1v1-Duelle, Handel & Auktionshaus",
		},
		"summary": {
			"pt-BR": "A Praça do Castelo ganhou vida com economia entre jogadores, NPCs interativos e melhor desempenho.",
			"en": "The Castle Main Square came alive with player-to-player economy, interactive NPCs, and smoother FPS.",
			"es": "La Plaza del Castillo cobró vida con economía entre jugadores, NPCs interactivos y mejor rendimiento.",
			"fr": "La Place du Château s'anime avec une économie entre joueurs, des PNJ interactifs et de meilleures performances.",
			"de": "Der Schlossplatz erwacht mit Spielerhandel, interaktiven NPCs und flüssigerer Framerate zum Leben.",
		},
		"highlights": {
			"pt-BR": [
				"Duelos 1v1 com aposta de Ouro, trocas seguras em 2 etapas e Casa de Leilões cronometrada",
				"Entrada mais rápida na Praça e melhor taxa de quadros no Windows, macOS e Linux",
				"Atualizações parciais verificadas por SHA-256 no Launcher",
			],
			"en": [
				"1v1 PvP duels with Gold wagers, safe 2-step player trades, and timed Auction House",
				"Faster first entry into Castle Square and smoother frame times across Windows, macOS, and Linux",
				"SHA-256 verified partial file updates in the desktop Launcher",
			],
			"es": [
				"Duelos 1v1 con apuesta de Oro, intercambios en 2 pasos y Casa de Subastas cronometrada",
				"Entrada más rápida a la Plaza y mejor rendimiento en Windows, macOS y Linux",
				"Actualizaciones parciales verificadas con SHA-256 en el Launcher",
			],
			"fr": [
				"Duels 1v1 avec mise en Or, échanges sécurisés en 2 étapes et Hôtel des Ventes chronométré",
				"Entrée plus rapide sur la Place et meilleure fluidité sur Windows, macOS et Linux",
				"Mises à jour partielles vérifiées par SHA-256 dans le Launcher",
			],
			"de": [
				"1v1-Duelle mit Goldeinsatz, sicherer 2-Stufen-Handel und zeitgesteuertes Auktionshaus",
				"Schnellerer Einstieg auf dem Schlossplatz und bessere Performance auf Windows, macOS und Linux",
				"SHA-256-geprüfte Teilupdates im Desktop-Launcher",
			],
		},
	},
	{
		"build": "8",
		"date": "2026-12-10",
		"title": {
			"pt-BR": "Criador de Personagens, LiberPass & Torre Cooperativa",
			"en": "Character Creator, LiberPass & Co-op Infinity Tower",
			"es": "Creador de Personajes, LiberPass y Torre Cooperativa",
			"fr": "Créateur de Personnage, LiberPass et Tour Coopérative",
			"de": "Charakter-Editor, LiberPass & Koop-Turm",
		},
		"summary": {
			"pt-BR": "Personalize o visual do seu herói e desafie as 12 salas dedicadas da Torre Infinita com seu grupo.",
			"en": "Customize your hero's appearance and challenge 12 dedicated Infinity Tower rooms with your squad.",
			"es": "Personalizá tu héroe y desafiá las 12 salas dedicadas de la Torre Infinita con tu grupo.",
			"fr": "Personnalisez votre héros et relevez le défi des 12 salles dédiées de la Tour Infinie.",
			"de": "Gestalte deinen Helden und fordere 12 dedizierte Räume des Endlosen Turms mit deinem Team heraus.",
		},
		"highlights": {
			"pt-BR": [
				"Criador 3D de personagem com gênero, rosto, cabelo, cores, proporções e opção de elmo",
				"Login em 1 clique com LiberWallet + LiberPass no Launcher conectado ao servidor em Campinas",
				"12 salas cooperativas da Torre Infinita com placar de andares e refinamento de Relíquias ETH",
			],
			"en": [
				"3D character creator with gender, face, hair, palettes, proportions, and helmet toggle",
				"1-click LiberWallet + LiberPass login in the Launcher connected to the Campinas dedicated server",
				"12 co-op Infinity Tower rooms with floor rankings and ETH Relic refinement",
			],
			"es": [
				"Creador 3D de personaje con género, rostro, cabello, paletas, proporciones y opción de yelmo",
				"Inicio de sesión en 1 clic con LiberWallet + LiberPass en el servidor dedicado de Campinas",
				"12 salas cooperativas de la Torre Infinita con ranking de pisos y refinamiento de Reliquias ETH",
			],
			"fr": [
				"Créateur 3D de personnage avec genre, visage, coiffure, palettes, proportions et casque",
				"Connexion en 1 clic avec LiberWallet + LiberPass vers le serveur dédié de Campinas",
				"12 salles coopératives de la Tour Infinie avec classement et raffinage des Reliques ETH",
			],
			"de": [
				"3D-Charakter-Editor mit Geschlecht, Gesicht, Frisur, Farben, Proportionen und Helm-Option",
				"1-Klick-Anmeldung mit LiberWallet + LiberPass auf dem dedizierten Server in Campinas",
				"12 Koop-Räume im Endlosen Turm mit Rangliste und ETH-Relikt-Veredelung",
			],
		},
	},
]


## Build 20+ clients read the server build out of "update_required:<build>".
## Older clients only know the bare reason, so they still get that.
static func update_required_reason(client_build: String, server_build: String) -> String:
	if build_number(client_build) >= 20:
		return "update_required:%s" % server_build
	return "update_required"


## "update_required" or "update_required:<server build>" -> the server build ("" if unknown).
static func update_required_server_build(reason: String) -> String:
	if not reason.begins_with("update_required:"):
		return ""
	return reason.substr("update_required:".length()).strip_edges()


static func build_number(build_id: String) -> int:
	var clean := build_id.strip_edges()
	if clean.is_valid_int():
		return int(clean)
	return -1


static func is_newer_build(local_build: String, remote_build: String) -> bool:
	var loc := local_build.strip_edges()
	var rem := remote_build.strip_edges()
	if rem.is_empty():
		return false
	if loc.is_empty():
		return true
	var loc_n := build_number(loc)
	var rem_n := build_number(rem)
	if loc_n >= 0 and rem_n >= 0:
		return rem_n > loc_n
	return rem != loc


static func pick_localized(value: Variant, lang: String) -> String:
	if typeof(value) == TYPE_STRING:
		return str(value).strip_edges()
	if typeof(value) != TYPE_DICTIONARY:
		return ""
	var dict: Dictionary = value
	var norm := Locale.normalize(lang)
	if dict.has(norm) and not str(dict[norm]).strip_edges().is_empty():
		return str(dict[norm]).strip_edges()
	if dict.has("en") and not str(dict["en"]).strip_edges().is_empty():
		return str(dict["en"]).strip_edges()
	if dict.has("pt-BR") and not str(dict["pt-BR"]).strip_edges().is_empty():
		return str(dict["pt-BR"]).strip_edges()
	for key in dict.keys():
		var s := str(dict[key]).strip_edges()
		if not s.is_empty():
			return s
	return ""


static func pick_localized_list(value: Variant, lang: String) -> Array:
	var out: Array = []
	if typeof(value) == TYPE_ARRAY:
		for item in value as Array:
			var s := str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
		return out
	if typeof(value) != TYPE_DICTIONARY:
		return out
	var dict: Dictionary = value
	var norm := Locale.normalize(lang)
	var chosen: Variant = null
	if dict.has(norm):
		chosen = dict[norm]
	elif dict.has("en"):
		chosen = dict["en"]
	elif dict.has("pt-BR"):
		chosen = dict["pt-BR"]
	else:
		for key in dict.keys():
			chosen = dict[key]
			break
	if typeof(chosen) == TYPE_ARRAY:
		for item in chosen as Array:
			var s := str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


static func normalize_entry(raw: Variant, lang: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var b := str(d.get("build", "")).strip_edges()
	if b.is_empty():
		return {}
	var title := pick_localized(d.get("title", ""), lang)
	var summary := pick_localized(d.get("summary", ""), lang)
	var highlights := pick_localized_list(d.get("highlights", []), lang)
	if title.is_empty():
		title = "Build %s" % b
	return {
		"build": b,
		"date": str(d.get("date", "")).strip_edges(),
		"title": title,
		"summary": summary,
		"highlights": highlights,
	}


static func merged_releases(remote_releases: Array, lang: String) -> Array:
	var by_build := {}
	for item in BUILTIN_RELEASES:
		var norm := normalize_entry(item, lang)
		if not norm.is_empty():
			by_build[str(norm["build"])] = norm
	for item in remote_releases:
		var norm := normalize_entry(item, lang)
		if norm.is_empty():
			continue
		var b := str(norm["build"])
		if by_build.has(b):
			# Keep localized built-in text when the user's language is non-PT/EN and remote lacks it.
			var existing: Dictionary = by_build[b]
			var raw_dict: Dictionary = item if typeof(item) == TYPE_DICTIONARY else {}
			var norm_lang := Locale.normalize(lang)
			var raw_title: Variant = raw_dict.get("title", null)
			var has_exact_lang := typeof(raw_title) == TYPE_DICTIONARY and (raw_title as Dictionary).has(norm_lang)
			if has_exact_lang or existing.is_empty():
				by_build[b] = norm
		else:
			by_build[b] = norm
	var list: Array = []
	for key in by_build.keys():
		list.append(by_build[key])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var na := build_number(str(a.get("build", "")))
		var nb := build_number(str(b.get("build", "")))
		if na != nb:
			return na > nb
		return str(a.get("build", "")) > str(b.get("build", ""))
	)
	return list
