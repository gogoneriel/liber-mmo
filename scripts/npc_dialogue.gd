class_name NpcDialogue
extends RefCounted
## Pure static PT-BR dialogue catalog for the first-person NPC talk view.
## Every spoken line lives here so quest logic (QuestRules) stays data-only
## and the dialogue UI stays layout-only. Lore follows docs/design/vision.md:
## -1500 Netheriel, Mythallars, Trama de Ether, Libertação dos Gnomos,
## Torre Infinita, Castelo Magnolia, factions Rocket / Arbone / Uni.
##
## Line states: "intro" (quest available), "accept" (spoken on accepting),
## "active" (in progress), "ready" (ready to turn in), "done" (after turn-in).
## Voice assets ship as assets/audio/voices/<npc_code>/<key>.ogg|mp3 with
## keys "greet" and "<qid>_intro" / "<qid>_accept" / "<qid>_done"; missing
## files simply leave the line unvoiced (AudioCues.voice_path returns "").

const GREETINGS := {
	"comandante_guarda": [
		"Pé firme, recruta. Um século depois da Libertação dos Gnomos, e a Guarda ainda segura esta cidade no ar.",
		"Os Mythallars cantam hoje. Bom presságio para uma lâmina afiada.",
	],
	"guardiao_torre": [
		"Eu vigio estas masmorras desde antes de os picos serem invertidos. Diga-me, jovem: qual escuridão o traz?",
		"Os portais do Pátio Norte respiram Ether. Eles sempre respiraram.",
	],
	"arauto_guerra": [
		"OUÇA! A guerra chama, e Castelo Magnolia aguarda heróis! Fale, e saiba das batalhas!",
		"Três estandartes, um Mythallar Primordial! Assim é a guerra de Netheriel!",
	],
	"mestre_arcano": [
		"Ah, um estudante das artes. Sinto o Ether estremecer em suas mãos. Sente-se... metaforicamente.",
		"Os pergaminhos sussurram hoje. Eles sempre sussurram, na verdade.",
	],
	"alquimista": [
		"Ah, cliente! Poções, lâminas, Relíquias ETH — e conversa boa de graça. O que precisa hoje?",
		"O Ether está espesso hoje. Ótimo para destilar. Péssimo para dormir.",
	],
	"mestre_guerra": [
		"Postura reta, respiração firme. O que a lâmina procura hoje?",
		"Aço e fé. É disso que Netheriel é feita.",
	],
	"mestre_sombras": [
		"Psssiu. Chegue perto, mas sem fazer barulho. O que os olhos não veem...",
		"Nas sombras, a paciência é uma arma. Afie a sua.",
	],
	"leiloeiro": [
		"Bem-vindo à casa dos lances! Relíquias raras, preços... negociáveis.",
	],
	"mestre_arena": [
		"A Arena espera! Sangue, glória e aposta justa. O que vai ser?",
	],
	"batedor_prado": [
		"O Prado do Ether é bonito, né? Até os brutos deixam. Diz aí o que precisa.",
	],
	"erudito_ruinas": [
		"Nas Ruínas Cinéreas, até as cinzas contam histórias. Qual você veio buscar?",
	],
	"vigia_abismo": [
		"O Abismo olha de volta, sabia? Fale baixo aqui.",
	],
}

## Per-quest spoken lines. Keys mirror QuestRules.NPC_CATALOG quest ids.
const LINES := {
	"comandante_guarda": {
		"q_meet_trainer": {
			"intro": "Toda lâmina de Netheriel nasce de um mestre. Procure seu Mestre de Classe na Praça Sul e desperte o que os Mythallars energizam em você.",
			"accept": "Vá, então. O mestre não gosta de esperar.",
			"active": "Seu mestre espera na Praça Sul. Não o deixe esperando.",
			"ready": "Então o mestre o aceitou. A cidade tem olhos para quem treina.",
			"done": "A aura dos Mythallars já o reconhece. Bom começo, recruta.",
		},
		"q_combat_drill": {
			"intro": "Antes de enfrentar os túneis, prove que domina o aço e a Trama de Ether. Entre nas Minas Inferiores, trave alvo com Tab e acerte três golpes ou habilidades.",
			"accept": "Trave o alvo, mantenha a guarda alta e deixe o Ether fluir pelas mãos.",
			"active": "Três golpes ou habilidades em combate nas Minas Inferiores. Use Tab para travar alvo e as teclas 1 a 6.",
			"ready": "Mão firme e mira precisa! Você já luta como um veterano da Guarda.",
			"done": "Este sinete de âmbar pertence aos recrutas que passam no primeiro juramento de aço.",
		},
		"q_mines_hunt": {
			"intro": "Goblins abriram túneis sob nossos alicerces. Desça pelas Minas Inferiores, no portal do Pátio Norte, e mostre a eles de quem é esta cidade.",
			"accept": "Cinco criaturas. Vá e volte inteiro.",
			"active": "Cinco criaturas, recruta. As minas não se limpam sozinhas.",
			"ready": "Ouvi os sinos da guarda. Você deu trabalho aos goblins. Venha cá.",
			"done": "Isso foi um batismo de verdade. A Guarda registra o seu nome.",
		},
		"q_mines_drops": {
			"intro": "Os goblins roubaram amuletos dos nossos altares. Traga-me três Amuletos dos Goblins e devolva a honra dos sacerdotes.",
			"accept": "Três amuletos. Os cristais dourados mostram onde caíram.",
			"active": "Três amuletos, recruta. Passe sobre os cristais dourados quando brilharem.",
			"ready": "Esses amuletos brilham com Ether velho. Excelente trabalho.",
			"done": "Os altares agradecem. O que é roubado de Netheriel volta para Netheriel.",
		},
		"q_visit_alchemist": {
			"intro": "Há uma mente brilhante no Mercado Oeste. Converse com o Alquimista e conheça as Relíquias ETH forjadas na Trama de Ether.",
			"accept": "O Mercado Oeste, como o nome promete. Vá com os olhos abertos.",
			"active": "O Alquimista aguarda no Mercado Oeste. Ele sempre aguarda.",
			"ready": "Falou com o Alquimista, hein? Aquilo que ele destila muda guerras.",
			"done": "Agora você conhece o trabalho do Ether. Use isso com sabedoria.",
		},
		"q_mines_boss": {
			"intro": "O chefe deles acampou no quinto andar das minas. O Chefe de Guerra das Minas cai, ou a cidade sente o tremor. Vá.",
			"accept": "Quinto andar. Não pedi para você pedir quartel.",
			"active": "Quinto andar das minas. O Chefe de Guerra não pede quartel, e você não vai pedir.",
			"ready": "O Chefe de Guerra caiu? Os túneis ficaram silenciosos. Venha receber o que ganhou.",
			"done": "Um senhor da guerra a menos sob nossos pés. A Guarda não esquece — leve esta arma forjada em nossa armeria.",
		},
		"q_learn_skill": {
			"intro": "Nível cinco, e a aura cresce em você. Volte ao seu Mestre de Classe e aprenda uma habilidade nova na Árvore.",
			"accept": "A Árvore espera. Poder parado é poder desperdiçado.",
			"active": "A Árvore de Habilidades espera na Praça Sul. Poder parado é poder desperdiçado.",
			"ready": "Sinto o novo poder daqui. Apresente-se.",
			"done": "Agora sim você parece um guerreiro de Netheriel.",
		},
		"q_castle_trials": {
			"intro": "Chegou a hora de conhecer a guerra. Fale com o Arauto da Guerra no Terraço Norte: Rocket, Arbone e Uni disputam o Mythallar Primordial em Castelo Magnolia.",
			"accept": "Toda guerra começa com uma conversa. Vá tê-la.",
			"active": "O Arauto espera no Terraço Norte. Toda guerra começa com uma conversa.",
			"ready": "Conheceu o Arauto? Então você já sabe o preço da glória.",
			"done": "Você conhece a Guerra de Facções. Que seu estandarte voe alto.",
		},
		"q_rep_mines_kill": {
			"intro": "O trabalho da Guarda nunca acaba. Limpe seis criaturas nas Minas Inferiores e volte para o pagamento.",
			"accept": "A paga é boa, o perigo também. Vá.",
			"active": "Seis criaturas nas minas. A paga é boa, o perigo também.",
			"ready": "Pronto para receber? Sempre há mais túneis amanhã.",
			"done": "Pagamento em dia. Volte quando quiser.",
		},
		"q_rep_mines_drop": {
			"intro": "Os saqueadores continuam com nossos amuletos. Traga quatro Amuletos dos Goblins e a Guarda paga por cada um.",
			"accept": "Quatro amuletos. Os cristais dourados mostram o caminho.",
			"active": "Quatro amuletos. Os cristais dourados mostram o caminho.",
			"ready": "Amuletos suficientes. A cidade agradece.",
			"done": "Contado e pago. Até a próxima ronda.",
		},
	},
	"mestre_arena": {
		"q_arena_duel": {
			"intro": "Três nações dividem esta praça, mas só na Arena descobrimos quem segura o estandarte sem tremer! Venha conferir o Quadro de Duelos ou encare um duelo na Praça.",
			"accept": "Honra, aço e plateia! Mostre a Rocket, Arbone e Uni do que você é feito.",
			"active": "Abra o Quadro da Arena comigo ou enfrente um rival em duelo na Praça.",
			"ready": "Isso sim é espírito de campeão! Venha buscar seu elmo de aço.",
			"done": "Seu nome já ecoa na Arena das Três Nações. Volte quando quiser provar seu valor outra vez!",
		},
	},
	"guardiao_torre": {
		"q_warstone_oath": {
			"intro": "Os portais do Pátio Norte escondem mais do que o primeiro andar. Toque a Pedra de Guerra se ousar o dobro de experiência em PvP, e desça até o terceiro andar de qualquer masmorra.",
			"accept": "Cada andar testa a mente tanto quanto a lâmina. Alcance o terceiro andar e volte.",
			"active": "Alcance o terceiro andar de qualquer masmorra — em PvE seguro ou sob o juramento PvP da Pedra de Guerra.",
			"ready": "Você caminhou pelas profundezas e voltou inteiro. Os antigos selos o reconhecem.",
			"done": "Tome este anel de cristal. Em breve, o Bosque de Contenção Élfico precisará de alguém como você.",
		},
		"q_elven_hunt": {
			"intro": "Os selos élficos enfraqueceram e o Bosque de Contenção Élfico vaza criaturas. Entre no portal e cace seis delas.",
			"accept": "Que os selos guiem seus passos.",
			"active": "Seis criaturas no Bosque de Contenção Élfico. Os selos agradecem cada uma.",
			"ready": "O bosque respira mais leve. Venha, guardião de si mesmo.",
			"done": "A contenção agradece. Você tem olhos de guardião.",
		},
		"q_elven_drops": {
			"intro": "Cada criatura do bosque carrega um Selo Élfico. Traga-me quatro, para que eu refaça os vínculos antigos.",
			"accept": "Quatro selos. Eles brilham em ouro etéreo quando caem.",
			"active": "Quatro selos. Eles brilham em ouro etéreo quando caem.",
			"ready": "Selos suficientes. Os vínculos serão reatados ainda hoje.",
			"done": "O bosque dorme tranquilo. Por enquanto.",
		},
		"q_elven_boss": {
			"intro": "No quinto andar do bosque, o Ent Guardião enlouqueceu com o excesso de Ether. Derrube o guardião das raízes.",
			"accept": "Ele foi bom, um dia. Dê a ele o descanso que resta.",
			"active": "O Ent Guardião espera no quinto andar. Ele foi bom, um dia.",
			"ready": "As raízes se aquietaram. Você fez o que era preciso.",
			"done": "Um guardião caiu para que a cidade continue de pé. Assim é Netheriel.",
		},
		"q_forges_drops": {
			"intro": "Nas Forjas de Construtos, cada criatura carrega um Núcleo da Forja. Traga-me quatro desses corações ardentes.",
			"accept": "Cuidado com o fogo. Ele não escolhe lado.",
			"active": "Quatro núcleos, das mãos dos construtos. Cuidado com o fogo.",
			"ready": "Núcleos quentes nas suas mãos. A Forja também tem mestres.",
			"done": "O bronze cantou hoje. Bom trabalho.",
		},
		"q_forges_boss": {
			"intro": "O Colosso da Forja despertou com um Mythallar aceso no peito. No quinto andar, apague essa luz.",
			"accept": "Um Mythallar no peito errado é um perigo para todos. Vá.",
			"active": "O Colosso da Forja espera no quinto andar. Um Mythallar no peito errado é um perigo para todos.",
			"ready": "A luz no peito do Colosso se apagou. Netheriel respira.",
			"done": "Você apagou um Mythallar roubado. Poucos podem dizer isso.",
		},
		"q_rep_elven_kill": {
			"intro": "O bosque sempre tenta vazar. Cace seis criaturas do Bosque de Contenção Élfico e receba sua recompensa.",
			"accept": "A ronda é sua. Volte são.",
			"active": "Seis criaturas na contenção. Os selos agradecem.",
			"ready": "A ronda terminou? Bom.",
			"done": "Até a próxima patrulha, guardião.",
		},
		"q_rep_forges_kill": {
			"intro": "As forjas nunca esfriam. Destrua seis construtos e eu pago em nome da cidade.",
			"accept": "O metal é duro, a paga também. Vá.",
			"active": "Seis construtos. O metal é duro, a paga também.",
			"ready": "Metal suficiente derretido hoje.",
			"done": "A forja agradece o serviço.",
		},
	},
	"arauto_guerra": {
		"q_breach_hunt": {
			"intro": "UMA FENDA RASGOU OS ALICERCES DA CIDADE! Criaturas do Subterrâneo sobem pela Fenda do Subterrâneo. Destrua seis invasores!",
			"accept": "QUE OS MYTHALLARS GUIEM SUA LÂMINA!",
			"active": "Seis invasores, guerreiro! A fenda não se fecha sozinha!",
			"ready": "OS SINOS TOCAM SUA GLÓRIA! Venha receber o que ganhou!",
			"done": "Uma vitória digna de canção! A cidade deve a você uma noite de sono.",
		},
		"q_breach_drops": {
			"intro": "Cada criatura da fenda carrega Icor da Brecha — o veneno que corrói a Trama de Ether. Traga-me quatro!",
			"accept": "QUATRO ICORES! O veneno não pode tocar nossos Mythallars!",
			"active": "Quatro Icores! O veneno psônico não pode tocar nossos Mythallars!",
			"ready": "ICOR SUFICIENTE! Os arcanistas vão querer estudar isso!",
			"done": "A Trama de Ether está mais segura hoje. GLÓRIA A VOCÊ!",
		},
		"q_breach_boss": {
			"intro": "NO QUINTO ANDAR DA FENDA, UM PARASITA FLUTUANTE DEVORA NOSSA AURA! A Goela da Fenda cai, ou Netheriel definha!",
			"accept": "A GOELA DA FENDA ESPERA! MOSTRE A ELA O AÇO!",
			"active": "A Goela da Fenda espera no quinto andar! Mostre a ela o gosto do aço quasimágico!",
			"ready": "O PARASITA CAIU! Os Mythallars cantam seu nome!",
			"done": "HERÓI DE NETHERIEL! A Guarda Eterna registrará este dia!",
		},
		"q_rep_breach_kill": {
			"intro": "A fenda sempre sussurra de novo. Expurgue seis criaturas do Subterrâneo e o Arauto paga em ouro!",
			"accept": "A VIGÍLIA CONTINUA! VÁ!",
			"active": "Seis criaturas! A vigília nunca termina!",
			"ready": "Sua vigília rendeu frutos, guerreiro!",
			"done": "OUÇA! Mais uma vitória para os anais!",
		},
	},
	"mestre_arcano": {
		"q_vault_hunt": {
			"intro": "Os Cofres dos Pergaminhos guardam conhecimento proibido — e seus construtos despertaram. Silencie seis sentinelas de basalto.",
			"accept": "Anote tudo. E sobreviva para me contar.",
			"active": "Seis sentinelas nos Cofres. Cada uma protege uma página que não devia existir.",
			"ready": "Os construtos silenciaram? Os pergaminhos agradecem.",
			"done": "Conhecimento salvo é conhecimento que não vira arma. Obrigado.",
		},
		"q_vault_drops": {
			"intro": "As criaturas dos Cofres carregam Pergaminhos Rúnicos. Traga-me quatro — há runas ali que só eu decifro.",
			"accept": "As runas brilham em dourado. Não se distraia.",
			"active": "Quatro pergaminhos. As runas brilham em dourado quando caem.",
			"ready": "Pergaminhos suficientes! A decifração começa hoje.",
			"done": "Runas antigas, verdades antigas. Você fez bem.",
		},
		"q_vault_boss": {
			"intro": "No quinto andar dos Cofres, o Guardião Sem Face bloqueia o arquivo mais profundo. O Colosso dos Cofres precisa cair.",
			"accept": "Leve pergaminho em branco. Nunca se sabe.",
			"active": "O Colosso dos Cofres espera. Sua goela cheia de runas engole arcanistas inteiros.",
			"ready": "O Guardião caiu? Então o arquivo é nosso!",
			"done": "Você abriu o arquivo mais profundo dos Cofres. Use o que aprendeu com parcimônia.",
		},
		"q_rep_vault_kill": {
			"intro": "Os construtos voltam a despertar toda semana. Desmonte seis nos Cofres, e eu pago com generosidade acadêmica.",
			"accept": "A academia financia. Vá.",
			"active": "Seis construtos, por favor. A academia financia.",
			"ready": "Trabalho de campo concluído!",
			"done": "Publicarei isso nos anais. Sem o seu nome, claro. Protocolo.",
		},
	},
	"alquimista": {
		"q_alchemist_brew": {
			"intro": "Aventureiro sem poção ou Relíquia ETH não dura dois andares! Abra sua Bolsa com B para beber uma poção de vida, ou junte Fragmentos ETH e forje sua primeira Relíquia comigo.",
			"accept": "Poção na cintura e Ether no peito — essa é a receita de quem volta vivo!",
			"active": "Beba uma poção pela Bolsa [B] ou forje uma Relíquia ETH na minha bancada.",
			"ready": "Aha! Senti o cheiro de alquimia fresca daqui! Venha pegar seu prêmio.",
			"done": "Estas botas de viajante vão manter seu passo leve nas masmorras. Volte sempre que precisar de frascos ou refino!",
		},
		"q_sanctum_hunt": {
			"intro": "Escute bem: o Sanctum do Mythallar virou ninho de sombras e demônios. Expurgue seis criaturas lá, antes que a corrupção alcance o coração da cidade.",
			"accept": "Leve uma poção. Por conta da casa. Digo... da cidade.",
			"active": "Seis criaturas no Sanctum. Cada uma a menos é um ano a mais para Netheriel.",
			"ready": "Sinto o ar mais limpo daqui. Você esteve no Sanctum, não foi?",
			"done": "O coração da cidade bate mais forte. E o seu também, hein?",
		},
		"q_sanctum_drops": {
			"intro": "As criaturas do Sanctum carregam Essência de Mythallar cristalizada. Traga-me quatro — quero destilar o que ninguém destilou.",
			"accept": "Elas brilham como estrelas presas em vidro. Vá buscá-las.",
			"active": "Quatro essências. Elas brilham como estrelas presas em vidro.",
			"ready": "ESSÊNCIAS! Com isso eu faço maravilhas. E talvez uma poção ou duas.",
			"done": "A destilação vai entrar para a história. E você também, como fornecedor.",
		},
		"q_sanctum_boss": {
			"intro": "Chegou a hora, cliente. No quinto andar do Sanctum, o Horror do Sanctum devora o Primordial. Derrube-o, e Netheriel respira por mais um século.",
			"accept": "Leve poções. Muitas poções. E volte vivo para eu cobrar.",
			"active": "O Horror do Sanctum espera no coração do quinto andar. Leve poções. Muitas poções.",
			"ready": "VOCÊ CONSEGUIU?! O Horror caiu?! Deixe-me olhar para você!",
			"done": "O Mythallar Primordial está salvo. A cidade deve a você a própria existência. Volte sempre — com desconto, claro.",
		},
		"q_rep_sanctum_kill": {
			"intro": "O Sanctum nunca dorme. Expurgue seis criaturas por lá e eu pago em ouro e gratidão.",
			"accept": "E leve uma poção, por precaução.",
			"active": "Seis criaturas no Sanctum. E leve uma poção, por precaução.",
			"ready": "De volta são e salvo! Adoro clientes vivos.",
			"done": "Ouro na mão, gratidão no coração. Até a próxima!",
		},
		"npc_alquimista_shards": {
			"intro": "Traga-me dois Estilhaços de Obsidiana e eu sintetizo Ether puro para você. Simples e lucrativo.",
			"accept": "O Prado do Ether está cheio deles. Digo, cheio de brutos também.",
			"active": "Dois estilhaços, cliente. O Prado do Ether está cheio deles.",
			"ready": "Estilhaços de primeira! A síntese começa agora.",
			"done": "Ether fresquinho, como prometido. Negócio é negócio.",
		},
	},
}

## Button label for the NPC's service panel, "" when the NPC has none.
const SERVICE_LABELS := {
	"alquimista": "Abrir a Loja",
	"leiloeiro": "Abrir o Leilão",
	"mestre_arena": "Abrir a Arena",
	"arauto_guerra": "Painel da Guerra",
	"guardiao_torre": "Painel da Torre",
	"mestre_guerra": "Árvore de Habilidades",
	"mestre_sombras": "Árvore de Habilidades",
	"mestre_arcano": "Árvore de Habilidades",
}


static func greeting(npc_code: String) -> String:
	var rows: Array = GREETINGS.get(npc_code, [])
	if rows.is_empty():
		return "Saúde, viajante."
	# When a voiced greeting ships, it voices the first line: keep text and
	# voice in sync instead of rolling a variant the audio never says.
	if not voice_cue(npc_code, "greet").is_empty():
		return str(rows[0])
	return str(rows[Time.get_ticks_msec() % rows.size()])


static func quest_line(npc_code: String, qid: String, state: String) -> String:
	var per_npc: Dictionary = LINES.get(npc_code, {})
	var quest: Dictionary = per_npc.get(qid, {})
	if quest.has(state):
		return str(quest[state])
	return _fallback_line(qid, state)


## Voice cue path for a spoken line, "" when no asset ships for it.
static func voice_cue(npc_code: String, line_key: String) -> String:
	return AudioCues.voice_path(npc_code, line_key)


static func service_label(npc_code: String) -> String:
	return str(SERVICE_LABELS.get(npc_code, ""))


static func has_service(npc_code: String) -> bool:
	return SERVICE_LABELS.has(npc_code)


## Generic lines for quests without bespoke dialogue (hunt-zone chain).
static func _fallback_line(qid: String, state: String) -> String:
	if not QuestRules.NPC_CATALOG.has(qid):
		return "Saúde, viajante."
	var def: Dictionary = QuestRules.NPC_CATALOG[qid]
	var title := str(def.get("title", qid))
	match state:
		"intro":
			return str(def.get("desc", ""))
		"accept":
			return "Que os Mythallars guiem seus passos."
		"active":
			return "Os objetivos aguardam: %s" % str(def.get("desc", ""))
		"ready":
			return "Você concluiu: %s. Receba sua recompensa." % title
		"done":
			return "A cidade de Netheriel agradece."
	return str(def.get("desc", ""))
