class_name QuestRules
extends RefCounted
## Pure static quest catalog, progress tracking, reward calculation, and
## HUD pinning rules (up to 3 pinned quests). Covers the real gameplay loops:
## Ethereum Knowledge / ETH Relics, Praça Duels, Torre Infinita, and War of Nations.
## No scene tree, no disk I/O, no network.

const MAX_PINNED := 3

const ORDER := [
	"eth_shards_1",
	"eth_forge_1",
	"eth_refine_3",
	"eth_awaken_7",
	"duel_first",
	"duel_wins_3",
	"tower_floor_3",
	"tower_floor_6",
	"tower_floor_10",
	"war_skills_15",
	"war_kills_3",
	"war_relic_1",
]

## mode: "inc" adds amount cumulatively, "max" keeps highest milestone reached.
const CATALOG := {
	"eth_shards_1": {
		"category": "eth",
		"event": "eth_shards",
		"mode": "inc",
		"target": 10,
		"reward_gold": 40,
		"reward_shards": 0,
		"reward_exp": 50,
		"title_key": "q_eth_shards_1_title",
		"desc_key": "q_eth_shards_1_desc",
	},
	"eth_forge_1": {
		"category": "eth",
		"event": "eth_forge",
		"mode": "inc",
		"target": 1,
		"reward_gold": 60,
		"reward_shards": 2,
		"reward_exp": 80,
		"title_key": "q_eth_forge_1_title",
		"desc_key": "q_eth_forge_1_desc",
	},
	"eth_refine_3": {
		"category": "eth",
		"event": "eth_refine",
		"mode": "max",
		"target": 3,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 120,
		"title_key": "q_eth_refine_3_title",
		"desc_key": "q_eth_refine_3_desc",
	},
	"eth_awaken_7": {
		"category": "eth",
		"event": "eth_refine",
		"mode": "max",
		"target": 7,
		"reward_gold": 300,
		"reward_shards": 10,
		"reward_exp": 250,
		"title_key": "q_eth_awaken_7_title",
		"desc_key": "q_eth_awaken_7_desc",
	},
	"duel_first": {
		"category": "duel",
		"event": "duel_complete",
		"mode": "inc",
		"target": 1,
		"reward_gold": 35,
		"reward_shards": 0,
		"reward_exp": 40,
		"title_key": "q_duel_first_title",
		"desc_key": "q_duel_first_desc",
	},
	"duel_wins_3": {
		"category": "duel",
		"event": "duel_win",
		"mode": "inc",
		"target": 3,
		"reward_gold": 110,
		"reward_shards": 3,
		"reward_exp": 100,
		"title_key": "q_duel_wins_3_title",
		"desc_key": "q_duel_wins_3_desc",
	},
	"tower_floor_3": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 3,
		"reward_gold": 50,
		"reward_shards": 2,
		"reward_exp": 60,
		"title_key": "q_tower_floor_3_title",
		"desc_key": "q_tower_floor_3_desc",
	},
	"tower_floor_6": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 6,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 140,
		"title_key": "q_tower_floor_6_title",
		"desc_key": "q_tower_floor_6_desc",
	},
	"tower_floor_10": {
		"category": "tower",
		"event": "tower_floor",
		"mode": "max",
		"target": 10,
		"reward_gold": 260,
		"reward_shards": 8,
		"reward_exp": 260,
		"title_key": "q_tower_floor_10_title",
		"desc_key": "q_tower_floor_10_desc",
	},
	"war_skills_15": {
		"category": "war",
		"event": "war_skill_hit",
		"mode": "inc",
		"target": 15,
		"reward_gold": 60,
		"reward_shards": 2,
		"reward_exp": 70,
		"title_key": "q_war_skills_15_title",
		"desc_key": "q_war_skills_15_desc",
	},
	"war_kills_3": {
		"category": "war",
		"event": "war_kill",
		"mode": "inc",
		"target": 3,
		"reward_gold": 120,
		"reward_shards": 4,
		"reward_exp": 120,
		"title_key": "q_war_kills_3_title",
		"desc_key": "q_war_kills_3_desc",
	},
	"war_relic_1": {
		"category": "war",
		"event": "war_relic",
		"mode": "inc",
		"target": 1,
		"reward_gold": 150,
		"reward_shards": 5,
		"reward_exp": 160,
		"title_key": "q_war_relic_1_title",
		"desc_key": "q_war_relic_1_desc",
	},
}


static func default_state() -> Dictionary:
	var out := {}
	for qid in ORDER:
		out[qid] = {"progress": 0, "claimed": false}
	return out


static func default_pinned() -> Array:
	return ["eth_shards_1", "duel_first", "tower_floor_3"]


static func sanitize_state(raw: Variant) -> Dictionary:
	var out := default_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for qid in ORDER:
		var def: Dictionary = CATALOG[qid]
		var target := int(def["target"])
		var row: Variant = d.get(qid, {})
		if typeof(row) == TYPE_DICTIONARY:
			var prog := clampi(int((row as Dictionary).get("progress", 0)), 0, target)
			var claimed := bool((row as Dictionary).get("claimed", false))
			if claimed:
				prog = target
			out[qid] = {"progress": prog, "claimed": claimed}
	return out


static func sanitize_pinned(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return default_pinned()
	for item in (raw as Array):
		var qid := str(item)
		if CATALOG.has(qid) and not out.has(qid):
			out.append(qid)
			if out.size() >= MAX_PINNED:
				break
	return out


static func toggle_pin(pinned: Array, qid: String) -> Array:
	var out := sanitize_pinned(pinned)
	if not CATALOG.has(qid):
		return out
	var idx := out.find(qid)
	if idx >= 0:
		out.remove_at(idx)
		return out
	if out.size() >= MAX_PINNED:
		out.pop_front()
	out.append(qid)
	return out


static func progress_of(state: Dictionary, qid: String) -> int:
	if not CATALOG.has(qid):
		return 0
	var row: Dictionary = state.get(qid, {})
	return clampi(int(row.get("progress", 0)), 0, int(CATALOG[qid]["target"]))


static func target_of(qid: String) -> int:
	if not CATALOG.has(qid):
		return 1
	return int(CATALOG[qid]["target"])


static func is_complete(state: Dictionary, qid: String) -> bool:
	if not CATALOG.has(qid):
		return false
	return progress_of(state, qid) >= target_of(qid)


static func is_claimed(state: Dictionary, qid: String) -> bool:
	if not CATALOG.has(qid):
		return false
	var row: Dictionary = state.get(qid, {})
	return bool(row.get("claimed", false))


static func can_claim(state: Dictionary, qid: String) -> bool:
	return is_complete(state, qid) and not is_claimed(state, qid)


## Applies one gameplay event across all matching unclaimed quests.
## Returns {"changed": bool, "newly_completed": Array, "state": Dictionary}.
static func record_event(state: Dictionary, event_kind: String, amount: int = 1) -> Dictionary:
	var next := sanitize_state(state)
	var changed := false
	var newly_completed: Array = []
	if amount <= 0 or event_kind.is_empty():
		return {"changed": false, "newly_completed": newly_completed, "state": next}
	for qid in ORDER:
		var def: Dictionary = CATALOG[qid]
		if str(def["event"]) != event_kind:
			continue
		var row: Dictionary = next[qid]
		if bool(row["claimed"]):
			continue
		var target := int(def["target"])
		var prev := int(row["progress"])
		var updated := prev
		if str(def["mode"]) == "max":
			updated = clampi(maxi(prev, amount), 0, target)
		else:
			updated = clampi(prev + amount, 0, target)
		if updated != prev:
			row["progress"] = updated
			next[qid] = row
			changed = true
			if prev < target and updated >= target:
				newly_completed.append(qid)
	return {"changed": changed, "newly_completed": newly_completed, "state": next}


static func claim(state: Dictionary, qid: String) -> Dictionary:
	var next := sanitize_state(state)
	if not CATALOG.has(qid):
		return {"ok": false, "error": "unknown_quest", "state": next, "reward": {}}
	if is_claimed(next, qid):
		return {"ok": false, "error": "already_claimed", "state": next, "reward": {}}
	if not is_complete(next, qid):
		return {"ok": false, "error": "not_complete", "state": next, "reward": {}}
	var def: Dictionary = CATALOG[qid]
	next[qid] = {"progress": int(def["target"]), "claimed": true}
	return {
		"ok": true,
		"error": "",
		"state": next,
		"reward": {
			"gold": int(def["reward_gold"]),
			"shards": int(def["reward_shards"]),
			"exp": int(def["reward_exp"]),
		},
	}


## ============================================================================
## Interactive NPC Quest Givers (Accept -> Track -> Turn-In + Repeatables)
## ============================================================================

const QUEST_DROP_CHANCE := 0.70

const NPC_QUEST_ORDER := [
	# Campanha de Netheriel — Tier 1: Batismo nas Minas (Comandante da Guarda)
	"q_meet_trainer",
	"q_mines_hunt",
	"q_mines_drops",
	"q_visit_alchemist",
	"q_mines_boss",
	"q_learn_skill",
	"q_castle_trials",
	# Tier 2: Contenção Élfica (Guardião da Torre)
	"q_elven_hunt",
	"q_elven_drops",
	"q_elven_boss",
	# Tier 3: Forjas de Construtos (Guardião da Torre)
	"q_forges_drops",
	"q_forges_boss",
	# Tier 4: Fenda do Subterrâneo (Arauto da Guerra)
	"q_breach_hunt",
	"q_breach_drops",
	"q_breach_boss",
	# Tier 5: Cofres dos Pergaminhos (Mestre Arcano)
	"q_vault_hunt",
	"q_vault_drops",
	"q_vault_boss",
	# Tier 6: Sanctum do Mythallar (Alquimista)
	"q_sanctum_hunt",
	"q_sanctum_drops",
	"q_sanctum_boss",
	# Recompensas repetíveis das masmorras
	"q_rep_mines_kill",
	"q_rep_mines_drop",
	"q_rep_elven_kill",
	"q_rep_forges_kill",
	"q_rep_breach_kill",
	"q_rep_vault_kill",
	"q_rep_sanctum_kill",
	# Legacy Open Hunting Zone Quests (active when --hunt-zones is enabled)
	"npc_welcome_patrol",
	"npc_meadow_stones",
	"npc_stalker_hunt",
	"npc_meadow_boss",
	"npc_ruins_cinders",
	"npc_ruins_warden",
	"npc_abyss_eye",
	"npc_bounty_meadow",
	"npc_bounty_ruins",
	"npc_alquimista_shards",
]

const NPC_CATALOG := {
	"q_meet_trainer": {
		"giver": "comandante_guarda",
		"title": "O Chamado do Mestre",
		"desc": "Um século após a Libertação dos Gnomos, Netheriel ainda flutua sobre os picos invertidos, sustentada pelos Mythallars. Visite seu Mestre de Classe no Pátio de Treino (Praça Sul) e conheça a Árvore de Habilidades que desperta sua arma quasimágica.",
		"min_level": 1,
		"prereq": "",
		"repeatable": false,
		"kind": "visit_trainer",
		"target_code": "own_trainer",
		"zone_id": "castle",
		"target": 1,
		"reward_exp": 40,
		"reward_gold": 40,
		"reward_shards": 0,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_mines_hunt": {
		"giver": "comandante_guarda",
		"title": "Batismo nas Minas",
		"desc": "Goblins saqueadores cavaram túneis sob a cidade arcana. Entre no portal de Lower Mines (Pátio Norte) e derrote 5 criaturas para provar seu valor à Guarda.",
		"min_level": 1,
		"prereq": "q_meet_trainer",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_lower_mines",
		"target": 5,
		"reward_exp": 95,
		"reward_gold": 65,
		"reward_shards": 1,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_mines_drops": {
		"giver": "comandante_guarda",
		"title": "Troféus dos Goblins",
		"desc": "Derrote criaturas em Lower Mines e passe sobre os cristais dourados para coletar 3 Amuletos dos Goblins — relíquias roubadas dos altares de Netheriel.",
		"min_level": 2,
		"prereq": "q_mines_hunt",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "mine_trinket",
		"zone_id": "dungeon_lower_mines",
		"target": 3,
		"reward_exp": 135,
		"reward_gold": 90,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_visit_alchemist": {
		"giver": "comandante_guarda",
		"title": "Segredos do Alquimista",
		"desc": "Converse com o Alquimista no Mercado Oeste para conhecer poções, equipamentos e as Relíquias ETH forjadas com a Trama de Ether.",
		"min_level": 2,
		"prereq": "q_mines_drops",
		"repeatable": false,
		"kind": "visit_npc",
		"target_code": "alquimista",
		"zone_id": "castle",
		"target": 1,
		"reward_exp": 80,
		"reward_gold": 60,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_mines_boss": {
		"giver": "comandante_guarda",
		"title": "O Chefe das Minas",
		"desc": "Alcance o 5º andar de Lower Mines e derrote o chefe Mine Warchief, o senhor da guerra que comanda os saqueadores das minas.",
		"min_level": 4,
		"prereq": "q_visit_alchemist",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_lower_mines",
		"zone_id": "dungeon_lower_mines",
		"target": 1,
		"reward_exp": 240,
		"reward_gold": 180,
		"reward_shards": 4,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_learn_skill": {
		"giver": "comandante_guarda",
		"title": "Despertar do Poder",
		"desc": "Ao alcançar o Nível 5, visite seu Mestre de Classe na Praça Sul e aprenda uma nova habilidade na Árvore — a aura dos Mythallars cresce em você.",
		"min_level": 5,
		"prereq": "q_mines_boss",
		"repeatable": false,
		"kind": "learn_skill",
		"target_code": "any",
		"zone_id": "castle",
		"target": 1,
		"reward_exp": 160,
		"reward_gold": 110,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_castle_trials": {
		"giver": "comandante_guarda",
		"title": "Estandarte de Guerra",
		"desc": "Fale com o Arauto da Guerra no Terraço Norte e conheça a Guerra de Facções de Castelo Magnolia, onde Rocket, Arbone e Uni disputam o Mythallar Primordial.",
		"min_level": 5,
		"prereq": "q_learn_skill",
		"repeatable": false,
		"kind": "visit_npc",
		"target_code": "arauto_guerra",
		"zone_id": "castle",
		"target": 1,
		"reward_exp": 120,
		"reward_gold": 90,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_elven_hunt": {
		"giver": "guardiao_torre",
		"title": "Sombras do Bosque Élfico",
		"desc": "Os selos do Elven Containment Ward (Nv. 9-15) enfraqueceram. Entre pelo portal do Pátio Norte e derrote 6 criaturas da contenção.",
		"min_level": 9,
		"prereq": "",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_elven_ward",
		"target": 6,
		"reward_exp": 300,
		"reward_gold": 220,
		"reward_shards": 3,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_elven_drops": {
		"giver": "guardiao_torre",
		"title": "Selos da Contenção",
		"desc": "Colete 4 Selos Élficos derrubados pelas criaturas do Elven Containment Ward para restaurar os vínculos que mantêm o bosque contido.",
		"min_level": 10,
		"prereq": "q_elven_hunt",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "elven_seal",
		"zone_id": "dungeon_elven_ward",
		"target": 4,
		"reward_exp": 380,
		"reward_gold": 280,
		"reward_shards": 4,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_elven_boss": {
		"giver": "guardiao_torre",
		"title": "Guardião das Raízes",
		"desc": "Derrote o chefe Ward Treant no 5º andar do Elven Containment Ward — o guardião ancestral cujas raízes enlouqueceram com o excesso de Ether.",
		"min_level": 12,
		"prereq": "q_elven_drops",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_elven_ward",
		"zone_id": "dungeon_elven_ward",
		"target": 1,
		"reward_exp": 560,
		"reward_gold": 420,
		"reward_shards": 6,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_forges_drops": {
		"giver": "guardiao_torre",
		"title": "Chama das Forjas",
		"desc": "Colete 4 Núcleos da Forja das criaturas em Construct Forges (Nv. 16-22) — o coração ardente que anima os construtos.",
		"min_level": 16,
		"prereq": "",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "forge_spark",
		"zone_id": "dungeon_construct_forges",
		"target": 4,
		"reward_exp": 680,
		"reward_gold": 520,
		"reward_shards": 6,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_forges_boss": {
		"giver": "guardiao_torre",
		"title": "O Colosso Desperto",
		"desc": "Derrote o chefe Forge Colossus no 5º andar de Construct Forges — um golem de bronze com um núcleo de Mythallar aceso no peito.",
		"min_level": 18,
		"prereq": "q_forges_drops",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_construct_forges",
		"zone_id": "dungeon_construct_forges",
		"target": 1,
		"reward_exp": 850,
		"reward_gold": 650,
		"reward_shards": 8,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_breach_hunt": {
		"giver": "arauto_guerra",
		"title": "A Fenda Sussurra",
		"desc": "Uma fenda do Subterrâneo rasgou os alicerces da cidade flutuante. Entre em Underdark Breach (Nv. 23-28) e derrote 6 invasores.",
		"min_level": 23,
		"prereq": "",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_underdark_breach",
		"target": 6,
		"reward_exp": 900,
		"reward_gold": 700,
		"reward_shards": 5,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_breach_drops": {
		"giver": "arauto_guerra",
		"title": "Icor da Fenda",
		"desc": "Colete 4 Icores da Brecha derrubados pelas criaturas de Underdark Breach — o veneno psônico que corrói a Trama de Ether.",
		"min_level": 24,
		"prereq": "q_breach_hunt",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "breach_ichor",
		"zone_id": "dungeon_underdark_breach",
		"target": 4,
		"reward_exp": 1100,
		"reward_gold": 850,
		"reward_shards": 7,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_breach_boss": {
		"giver": "arauto_guerra",
		"title": "A Goela do Abismo",
		"desc": "Derrote o chefe Breach Maw no 5º andar de Underdark Breach — o parasita flutuante que devora a aura dos Mythallars.",
		"min_level": 26,
		"prereq": "q_breach_drops",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_underdark_breach",
		"zone_id": "dungeon_underdark_breach",
		"target": 1,
		"reward_exp": 1600,
		"reward_gold": 1200,
		"reward_shards": 10,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_vault_hunt": {
		"giver": "mestre_arcano",
		"title": "Sentinelas de Basalto",
		"desc": "Os construtos dos Scroll Vaults (Nv. 29-35) despertaram. Derrote 6 sentinelas que guardam os pergaminhos proibidos dos arcanistas.",
		"min_level": 29,
		"prereq": "",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_scroll_vaults",
		"target": 6,
		"reward_exp": 1300,
		"reward_gold": 1000,
		"reward_shards": 7,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_vault_drops": {
		"giver": "mestre_arcano",
		"title": "Pergaminhos Rúnicos",
		"desc": "Colete 4 Pergaminhos Rúnicos derrubados pelas criaturas de Scroll Vaults — páginas perdidas que os Mestres Arcanos precisam desvendar.",
		"min_level": 30,
		"prereq": "q_vault_hunt",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "vault_scroll",
		"zone_id": "dungeon_scroll_vaults",
		"target": 4,
		"reward_exp": 1600,
		"reward_gold": 1200,
		"reward_shards": 9,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_vault_boss": {
		"giver": "mestre_arcano",
		"title": "O Guardião Sem Face",
		"desc": "Derrote o chefe Vault Maw Colossus no 5º andar de Scroll Vaults — o sentinela de granito com uma goela cheia de runas antigas.",
		"min_level": 32,
		"prereq": "q_vault_drops",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_scroll_vaults",
		"zone_id": "dungeon_scroll_vaults",
		"target": 1,
		"reward_exp": 2300,
		"reward_gold": 1700,
		"reward_shards": 13,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_sanctum_hunt": {
		"giver": "alquimista",
		"title": "Ecos do Mythallar",
		"desc": "Sombras e demônios infestaram o Mythallar Sanctum (Nv. 36-42). Derrote 6 criaturas para silenciar os ecos que corrompem o coração da cidade.",
		"min_level": 36,
		"prereq": "",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_mythallar_sanctum",
		"target": 6,
		"reward_exp": 1900,
		"reward_gold": 1400,
		"reward_shards": 9,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_sanctum_drops": {
		"giver": "alquimista",
		"title": "Essência do Mythallar",
		"desc": "Colete 4 Essências de Mythallar derrubadas pelas criaturas do Sanctum — Ether cristalizado que o Alquimista precisa destilar.",
		"min_level": 37,
		"prereq": "q_sanctum_hunt",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "sanctum_ether",
		"zone_id": "dungeon_mythallar_sanctum",
		"target": 4,
		"reward_exp": 2300,
		"reward_gold": 1700,
		"reward_shards": 12,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_sanctum_boss": {
		"giver": "alquimista",
		"title": "O Horror do Sanctum",
		"desc": "Derrote o chefe Sanctum Horror no 5º andar de Mythallar Sanctum — a batalha que devolverá o Mythallar Primordial a Netheriel.",
		"min_level": 39,
		"prereq": "q_sanctum_drops",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "dungeon_mythallar_sanctum",
		"zone_id": "dungeon_mythallar_sanctum",
		"target": 1,
		"reward_exp": 3200,
		"reward_gold": 2400,
		"reward_shards": 16,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_mines_kill": {
		"giver": "comandante_guarda",
		"title": "[Repetível] Limpeza das Minas",
		"desc": "Derrote 6 criaturas quaisquer em Lower Mines.",
		"min_level": 1,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_lower_mines",
		"target": 6,
		"reward_exp": 110,
		"reward_gold": 75,
		"reward_shards": 1,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_mines_drop": {
		"giver": "comandante_guarda",
		"title": "[Repetível] Amuletos da Mina",
		"desc": "Colete 4 Amuletos dos Goblins derrubados por criaturas em Lower Mines.",
		"min_level": 2,
		"prereq": "",
		"repeatable": true,
		"kind": "gather_item",
		"target_code": "mine_trinket",
		"zone_id": "dungeon_lower_mines",
		"target": 4,
		"reward_exp": 130,
		"reward_gold": 90,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_elven_kill": {
		"giver": "guardiao_torre",
		"title": "[Repetível] Patrulha Élfica",
		"desc": "Derrote 6 criaturas quaisquer em Elven Containment Ward.",
		"min_level": 9,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_elven_ward",
		"target": 6,
		"reward_exp": 240,
		"reward_gold": 150,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_forges_kill": {
		"giver": "guardiao_torre",
		"title": "[Repetível] Fogo na Forja",
		"desc": "Derrote 6 criaturas quaisquer em Construct Forges.",
		"min_level": 16,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_construct_forges",
		"target": 6,
		"reward_exp": 350,
		"reward_gold": 220,
		"reward_shards": 3,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_breach_kill": {
		"giver": "arauto_guerra",
		"title": "[Repetível] Vigília da Fenda",
		"desc": "Derrote 6 criaturas quaisquer em Underdark Breach.",
		"min_level": 23,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_underdark_breach",
		"target": 6,
		"reward_exp": 550,
		"reward_gold": 350,
		"reward_shards": 4,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_vault_kill": {
		"giver": "mestre_arcano",
		"title": "[Repetível] Ronda dos Cofres",
		"desc": "Derrote 6 criaturas quaisquer em Scroll Vaults.",
		"min_level": 29,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_scroll_vaults",
		"target": 6,
		"reward_exp": 800,
		"reward_gold": 500,
		"reward_shards": 5,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"q_rep_sanctum_kill": {
		"giver": "alquimista",
		"title": "[Repetível] Purificação do Sanctum",
		"desc": "Derrote 6 criaturas quaisquer em Mythallar Sanctum.",
		"min_level": 36,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "dungeon_mythallar_sanctum",
		"target": 6,
		"reward_exp": 1150,
		"reward_gold": 700,
		"reward_shards": 7,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_welcome_patrol": {
		"giver": "comandante_guarda",
		"title": "Patrulha do Prado",
		"desc": "Derrote 3 Brutos de Sepulcro no Prado do Ether para proteger os portoes do Castelo.",
		"min_level": 1,
		"prereq": "",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "crypt_brute",
		"zone_id": "hunt_meadow",
		"target": 3,
		"reward_exp": 65,
		"reward_gold": 65,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_meadow_stones": {
		"giver": "batedor_prado",
		"title": "Pedras da Cripta",
		"desc": "Colete 3 Crypt Stones derrubadas pelos Brutos de Sepulcro e entregue ao Batedor.",
		"min_level": 2,
		"prereq": "npc_welcome_patrol",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "crypt_stone",
		"zone_id": "hunt_meadow",
		"target": 3,
		"reward_exp": 90,
		"reward_gold": 80,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_stalker_hunt": {
		"giver": "batedor_prado",
		"title": "Caça aos Espreitadores",
		"desc": "Elimine 4 Espreitadores de Obsidiana no acampamento oeste do Prado.",
		"min_level": 4,
		"prereq": "npc_meadow_stones",
		"repeatable": false,
		"kind": "kill_mob",
		"target_code": "obsidian_stalker",
		"zone_id": "hunt_meadow",
		"target": 4,
		"reward_exp": 140,
		"reward_gold": 115,
		"reward_shards": 3,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_meadow_boss": {
		"giver": "comandante_guarda",
		"title": "Vulto do Prado",
		"desc": "Derrote o mini-chefe Vulto do Andar (Nv. 10) no norte do Prado do Ether.",
		"min_level": 7,
		"prereq": "npc_stalker_hunt",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "hunt_meadow",
		"zone_id": "hunt_meadow",
		"target": 1,
		"reward_exp": 280,
		"reward_gold": 220,
		"reward_shards": 4,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_ruins_cinders": {
		"giver": "erudito_ruinas",
		"title": "Cinzas das Ruínas",
		"desc": "Colete 4 Ash Cinders dos Acólitos Cinéreos nas Ruínas Cinéreas.",
		"min_level": 11,
		"prereq": "",
		"repeatable": false,
		"kind": "gather_item",
		"target_code": "ash_cinder",
		"zone_id": "hunt_ruins",
		"target": 4,
		"reward_exp": 320,
		"reward_gold": 260,
		"reward_shards": 4,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_ruins_warden": {
		"giver": "erudito_ruinas",
		"title": "Guardião Caído",
		"desc": "Derrote o mini-chefe das Ruínas Cinéreas (Nv. 20) e retorne ao Erudito.",
		"min_level": 15,
		"prereq": "npc_ruins_cinders",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "hunt_ruins",
		"zone_id": "hunt_ruins",
		"target": 1,
		"reward_exp": 520,
		"reward_gold": 400,
		"reward_shards": 6,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_abyss_eye": {
		"giver": "vigia_abismo",
		"title": "O Olho do Abismo",
		"desc": "Derrote o chefe Olho da Torre (Nv. 30) no Abismo do Olho.",
		"min_level": 21,
		"prereq": "",
		"repeatable": false,
		"kind": "clear_boss",
		"target_code": "hunt_abyss",
		"zone_id": "hunt_abyss",
		"target": 1,
		"reward_exp": 900,
		"reward_gold": 680,
		"reward_shards": 10,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_bounty_meadow": {
		"giver": "batedor_prado",
		"title": "[Repetível] Limpeza do Prado",
		"desc": "Derrote 5 criaturas quaisquer no Prado do Ether.",
		"min_level": 1,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "hunt_meadow",
		"target": 5,
		"reward_exp": 80,
		"reward_gold": 55,
		"reward_shards": 1,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_bounty_ruins": {
		"giver": "erudito_ruinas",
		"title": "[Repetível] Expurgo das Ruínas",
		"desc": "Derrote 5 criaturas quaisquer nas Ruínas Cinéreas.",
		"min_level": 11,
		"prereq": "",
		"repeatable": true,
		"kind": "kill_mob",
		"target_code": "any",
		"zone_id": "hunt_ruins",
		"target": 5,
		"reward_exp": 220,
		"reward_gold": 130,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
	"npc_alquimista_shards": {
		"giver": "alquimista",
		"title": "[Repetível] Estilhaços de Obsidiana",
		"desc": "Traga 2 Obsidian Shards ao Alquimista para a síntese de Ether.",
		"min_level": 1,
		"prereq": "",
		"repeatable": true,
		"kind": "gather_item",
		"target_code": "obsidian_shard",
		"zone_id": "hunt_meadow",
		"target": 2,
		"reward_exp": 70,
		"reward_gold": 50,
		"reward_shards": 2,
		"reward_item": "",
		"reward_rarity": "common",
	},
}


static func default_npc_state() -> Dictionary:
	return {}


static func sanitize_npc_state(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for qid in NPC_QUEST_ORDER:
		if not d.has(qid) or typeof(d[qid]) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = d[qid]
		var st := str(row.get("status", ""))
		if st != "active" and st != "completed":
			continue
		var target := int((NPC_CATALOG[qid] as Dictionary)["target"])
		var prog := clampi(int(row.get("progress", 0)), 0, target)
		var comps := maxi(0, int(row.get("completions", 1 if st == "completed" else 0)))
		out[qid] = {"status": st, "progress": prog, "completions": comps}
	return out


static func npc_quest_progress(npc_state: Dictionary, qid: String, materials: Dictionary = {}) -> int:
	if not NPC_CATALOG.has(qid):
		return 0
	var def: Dictionary = NPC_CATALOG[qid]
	var target := int(def["target"])
	if str(def["kind"]) == "gather_item":
		var mat_id := str(def["target_code"])
		return clampi(int(materials.get(mat_id, 0)), 0, target)
	var row: Dictionary = npc_state.get(qid, {})
	return clampi(int(row.get("progress", 0)), 0, target)


static func npc_quest_status(npc_state: Dictionary, qid: String, player_level: int = 1, materials: Dictionary = {}) -> String:
	if not NPC_CATALOG.has(qid):
		return "locked"
	var def: Dictionary = NPC_CATALOG[qid]
	var row: Dictionary = npc_state.get(qid, {})
	var st := str(row.get("status", ""))
	if st == "active":
		var prog := npc_quest_progress(npc_state, qid, materials)
		return "ready_to_turn_in" if prog >= int(def["target"]) else "active"
	if st == "completed" and not bool(def.get("repeatable", false)):
		return "completed"
	if player_level < int(def.get("min_level", 1)):
		return "locked"
	var prereq := str(def.get("prereq", ""))
	if not prereq.is_empty():
		var prow: Dictionary = npc_state.get(prereq, {})
		if str(prow.get("status", "")) != "completed" and int(prow.get("completions", 0)) <= 0:
			return "locked"
	return "available"


## False for a quest that needs a hunting zone while those are closed.
static func npc_quest_open(qid: String) -> bool:
	if not NPC_CATALOG.has(qid):
		return false
	if ZoneRules.hunt_enabled:
		return true
	return not ZoneRules.is_hunt_zone(str((NPC_CATALOG[qid] as Dictionary).get("zone_id", "")))


## NPC_QUEST_ORDER without the quests hidden by the hunt-zone flag.
static func open_npc_quest_order() -> Array:
	var out: Array = []
	for qid in NPC_QUEST_ORDER:
		if npc_quest_open(str(qid)):
			out.append(qid)
	return out


static func npc_quests_for_giver(giver_code: String) -> Array:
	var out: Array = []
	for qid in open_npc_quest_order():
		if str((NPC_CATALOG[qid] as Dictionary).get("giver", "")) == giver_code:
			out.append(qid)
	return out


## Display name of a quest giver NPC ("Comandante da Guarda"), falling back
## to the raw code for unknown givers.
static func giver_name(giver_code: String) -> String:
	var spec := CastleLayout.npc_by_code(giver_code)
	if spec.is_empty():
		spec = ZoneRules.zone_npc_by_code(giver_code)
	return str(spec.get("name", giver_code))


## Returns the highest-priority overhead marker for an NPC:
## "turnin" (gold ?), "available" (gold !), "repeatable" (blue !), "active" (gray ?), or "".
static func npc_marker_for(giver_code: String, npc_state: Dictionary, player_level: int = 1, materials: Dictionary = {}) -> String:
	var has_available := false
	var has_repeatable := false
	var has_active := false
	for qid in npc_quests_for_giver(giver_code):
		var st := npc_quest_status(npc_state, qid, player_level, materials)
		if st == "ready_to_turn_in":
			return "turnin"
		elif st == "available":
			if bool((NPC_CATALOG[qid] as Dictionary).get("repeatable", false)):
				has_repeatable = true
			else:
				has_available = true
		elif st == "active":
			has_active = true
	if has_available:
		return "available"
	if has_repeatable:
		return "repeatable"
	if has_active:
		return "active"
	return ""


static func accept_npc_quest(npc_state: Dictionary, qid: String, player_level: int = 1) -> Dictionary:
	var next := sanitize_npc_state(npc_state)
	if not NPC_CATALOG.has(qid):
		return {"ok": false, "error": "unknown_quest", "state": next}
	if not npc_quest_open(qid):
		return {"ok": false, "error": "closed", "state": next}
	var st := npc_quest_status(next, qid, player_level)
	if st != "available":
		return {"ok": false, "error": "not_available", "state": next}
	var prev_comps := int((next.get(qid, {}) as Dictionary).get("completions", 0))
	next[qid] = {"status": "active", "progress": 0, "completions": prev_comps}
	return {"ok": true, "error": "", "state": next}


static func abandon_npc_quest(npc_state: Dictionary, qid: String, materials: Dictionary = {}) -> Dictionary:
	var next := sanitize_npc_state(npc_state)
	var mats := ItemRules.sanitize_materials(materials)
	if not next.has(qid) or str((next[qid] as Dictionary).get("status", "")) != "active":
		return {"ok": false, "error": "not_active", "state": next, "materials": mats}
	var comps := int((next[qid] as Dictionary).get("completions", 0))
	if comps > 0:
		next[qid] = {"status": "completed", "progress": 0, "completions": comps}
	else:
		next.erase(qid)
	mats = cleanup_quest_materials(next, mats, qid)
	return {"ok": true, "error": "", "state": next, "materials": mats}


## Drop quest-only materials for `qid` when no other active quest still needs them.
static func cleanup_quest_materials(npc_state: Dictionary, materials: Dictionary, qid: String) -> Dictionary:
	var mats := ItemRules.sanitize_materials(materials)
	if not NPC_CATALOG.has(qid):
		return mats
	var def: Dictionary = NPC_CATALOG[qid]
	if str(def.get("kind", "")) != "gather_item":
		return mats
	var mat_id := str(def.get("target_code", ""))
	if not ItemRules.is_quest_material(mat_id):
		return mats
	for other_qid in NPC_QUEST_ORDER:
		if str(other_qid) == qid or not npc_state.has(other_qid):
			continue
		var orow: Dictionary = npc_state[other_qid]
		if str(orow.get("status", "")) != "active":
			continue
		var odef: Dictionary = NPC_CATALOG[other_qid]
		if str(odef.get("kind", "")) == "gather_item" and str(odef.get("target_code", "")) == mat_id:
			return mats
	mats.erase(mat_id)
	return mats


## Record a non-combat NPC quest action ("visit_trainer", "visit_npc", "learn_skill").
static func record_npc_action(npc_state: Dictionary, action_kind: String, code: String = "") -> Dictionary:
	var next := sanitize_npc_state(npc_state)
	var changed := false
	var newly_ready: Array = []
	for qid in NPC_QUEST_ORDER:
		if not next.has(qid):
			continue
		var row: Dictionary = next[qid]
		if str(row.get("status", "")) != "active":
			continue
		var def: Dictionary = NPC_CATALOG[qid]
		if str(def.get("kind", "")) != action_kind:
			continue
		var target := int(def.get("target", 1))
		var prev := int(row.get("progress", 0))
		if prev >= target:
			continue
		var want_code := str(def.get("target_code", ""))
		var matched := want_code.is_empty() or want_code == "any" or want_code == code
		if action_kind == "visit_trainer" and want_code == "own_trainer":
			matched = code == "own_trainer"
		if matched:
			row["progress"] = mini(target, prev + 1)
			next[qid] = row
			changed = true
			if int(row["progress"]) >= target:
				newly_ready.append(qid)
	return {"changed": changed, "newly_ready": newly_ready, "state": next}


## Returns the quest-only material ID that should roll as a shining drop in `zone_id`
## for a player whose active gather quest still needs more of it, or "".
static func active_quest_drop_for(npc_state: Dictionary, zone_id: String, materials: Dictionary = {}) -> String:
	for qid in NPC_QUEST_ORDER:
		if not npc_state.has(qid):
			continue
		var row: Dictionary = npc_state[qid]
		if str(row.get("status", "")) != "active":
			continue
		var def: Dictionary = NPC_CATALOG[qid]
		if str(def.get("kind", "")) != "gather_item":
			continue
		var want_zone := str(def.get("zone_id", ""))
		if not want_zone.is_empty() and want_zone != zone_id:
			continue
		var mat_id := str(def.get("target_code", ""))
		if not ItemRules.is_quest_material(mat_id):
			continue
		var target := int(def.get("target", 1))
		if int(materials.get(mat_id, 0)) < target:
			return mat_id
	return ""


## True when an active quest specifically asks the player to visit or train at their Class Master.
static func has_active_trainer_quest(npc_state: Dictionary) -> bool:
	for qid in NPC_QUEST_ORDER:
		if not npc_state.has(qid):
			continue
		var row: Dictionary = npc_state[qid]
		if str(row.get("status", "")) != "active":
			continue
		var def: Dictionary = NPC_CATALOG[qid]
		var kind := str(def.get("kind", ""))
		if (kind == "visit_trainer" or kind == "learn_skill") and int(row.get("progress", 0)) < int(def.get("target", 1)):
			return true
	return false


## Compute the highest-priority guided objective for the HUD directional compass.
## Returns {"kind": "npc"|"portal"|"", "code": String, "label": String, "qid": String, "ready": bool}.
static func tracked_objective(
	npc_state: Dictionary,
	player_level: int,
	materials: Dictionary,
	player_class: String
) -> Dictionary:
	# 1. Any active quest ready to turn in -> point back to its Quest Giver NPC.
	for qid in open_npc_quest_order():
		if npc_quest_status(npc_state, qid, player_level, materials) == "ready_to_turn_in":
			var def: Dictionary = NPC_CATALOG[qid]
			return {
				"kind": "npc",
				"code": str(def.get("giver", "comandante_guarda")),
				"label": "Entregar: " + str(def.get("title", qid)),
				"qid": qid,
				"ready": true,
			}
	# 2. First active in-progress quest -> point to its trainer, NPC, or dungeon portal.
	for qid in open_npc_quest_order():
		if npc_quest_status(npc_state, qid, player_level, materials) == "active":
			var def: Dictionary = NPC_CATALOG[qid]
			var kind := str(def.get("kind", ""))
			var zid := str(def.get("zone_id", ""))
			if kind == "visit_trainer" or kind == "learn_skill":
				var tcode := SkillProgressionRules.trainer_for_class(player_class)
				return {
					"kind": "npc",
					"code": tcode,
					"label": str(def.get("title", qid)),
					"qid": qid,
					"ready": false,
				}
			if kind == "visit_npc":
				return {
					"kind": "npc",
					"code": str(def.get("target_code", "alquimista")),
					"label": str(def.get("title", qid)),
					"qid": qid,
					"ready": false,
				}
			if DungeonRules.is_dungeon_zone(zid):
				return {
					"kind": "portal",
					"code": zid,
					"label": "Portal: " + str(DungeonRules.dungeon_spec(zid).get("name", zid)),
					"qid": qid,
					"ready": false,
				}
	# 3. No active quest, but a non-repeatable quest is available on Comandante da Guarda -> guide to him!
	for qid in open_npc_quest_order():
		var def: Dictionary = NPC_CATALOG[qid]
		if bool(def.get("repeatable", false)):
			continue
		if npc_quest_status(npc_state, qid, player_level, materials) == "available":
			return {
				"kind": "npc",
				"code": str(def.get("giver", "comandante_guarda")),
				"label": "Nova Missão: " + str(def.get("title", qid)),
				"qid": qid,
				"ready": false,
			}
	return {}


## Record a mob/boss kill across all active NPC quests.
static func record_npc_kill(npc_state: Dictionary, creature_code: String, zone_id: String, is_boss: bool = false) -> Dictionary:
	var next := sanitize_npc_state(npc_state)
	var changed := false
	var newly_ready: Array = []
	for qid in NPC_QUEST_ORDER:
		if not next.has(qid):
			continue
		var row: Dictionary = next[qid]
		if str(row.get("status", "")) != "active":
			continue
		var def: Dictionary = NPC_CATALOG[qid]
		var kind := str(def["kind"])
		var target := int(def["target"])
		var prev := int(row.get("progress", 0))
		if prev >= target:
			continue
		var matched := false
		if kind == "kill_mob":
			var want_zone := str(def.get("zone_id", ""))
			var want_code := str(def.get("target_code", ""))
			if (want_zone.is_empty() or want_zone == zone_id) and (want_code == "any" or want_code == creature_code):
				matched = true
		elif kind == "clear_boss" and is_boss:
			var want_code := str(def.get("target_code", ""))
			if want_code.is_empty() or want_code == zone_id or want_code == creature_code:
				matched = true
		if matched:
			row["progress"] = mini(target, prev + 1)
			next[qid] = row
			changed = true
			if int(row["progress"]) >= target:
				newly_ready.append(qid)
	return {"changed": changed, "newly_ready": newly_ready, "state": next}


## Turn in a ready NPC quest, deducting gather materials if required and returning rewards.
static func turnin_npc_quest(npc_state: Dictionary, qid: String, materials: Dictionary = {}) -> Dictionary:
	var next := sanitize_npc_state(npc_state)
	var mats := ItemRules.sanitize_materials(materials)
	if not NPC_CATALOG.has(qid):
		return {"ok": false, "error": "unknown_quest", "state": next, "materials": mats, "reward": {}}
	var def: Dictionary = NPC_CATALOG[qid]
	var row: Dictionary = next.get(qid, {})
	if str(row.get("status", "")) != "active":
		return {"ok": false, "error": "not_active", "state": next, "materials": mats, "reward": {}}
	var target := int(def["target"])
	var prog := npc_quest_progress(next, qid, mats)
	if prog < target:
		return {"ok": false, "error": "not_complete", "state": next, "materials": mats, "reward": {}}
	if str(def["kind"]) == "gather_item":
		var mat_id := str(def["target_code"])
		var left := int(mats.get(mat_id, 0)) - target
		if left <= 0:
			mats.erase(mat_id)
		else:
			mats[mat_id] = left
	var comps := int(row.get("completions", 0)) + 1
	next[qid] = {"status": "completed", "progress": target, "completions": comps}
	mats = cleanup_quest_materials(next, mats, qid)
	return {
		"ok": true,
		"error": "",
		"state": next,
		"materials": mats,
		"reward": {
			"exp": int(def.get("reward_exp", 0)),
			"gold": int(def.get("reward_gold", 0)),
			"shards": int(def.get("reward_shards", 0)),
			"item_id": str(def.get("reward_item", "")),
			"item_rarity": str(def.get("reward_rarity", "common")),
		},
	}

