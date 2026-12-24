class_name ItemRules
extends RefCounted
## Pure static rules for RPG equipment, stackable mob-drop materials,
## rarities, stat aggregation, bag capacity, and vendor buy/sell pricing.
## Works alongside EthRelicRules (the 6th paperdoll slot) and PotionRules.
## No scene tree, no disk I/O, no network.

const EQUIP_SLOTS := ["weapon", "armor", "helm", "boots", "accessory"]
const RARITIES := ["common", "uncommon", "rare", "epic"]
const MAX_BAG_ITEMS := 36
const MAX_MATERIAL_STACK := 999
const SELL_RATIO := 0.45

const RARITY_COLORS := {
	"common": Color(0.84, 0.86, 0.90),
	"uncommon": Color(0.32, 0.88, 0.48),
	"rare": Color(0.30, 0.66, 1.00),
	"epic": Color(0.76, 0.40, 1.00),
	"quest": Color(1.00, 0.88, 0.28),
}

const RARITY_MULT := {
	"common": 1.0,
	"uncommon": 1.25,
	"rare": 1.55,
	"epic": 1.95,
}

## Base item catalog: starter/tier gear across all 5 equipment slots and 6 classes.
## `classes`: empty array means usable by every class.
const GEAR_CATALOG := {
	# --- Tier 1 (Lv 1) Starter / Meadow gear ---
	"iron_blade": {
		"name": "Iron Blade", "slot": "weapon", "tier": 1, "req_level": 1,
		"classes": ["paladin", "warrior"], "buy_gold": 35,
		"stats": {"atk": 5, "hp": 10},
	},
	"shadow_fang": {
		"name": "Shadow Fang", "slot": "weapon", "tier": 1, "req_level": 1,
		"classes": ["assassin"], "buy_gold": 35,
		"stats": {"atk": 6, "crit": 0.03},
	},
	"oak_longbow": {
		"name": "Oak Longbow", "slot": "weapon", "tier": 1, "req_level": 1,
		"classes": ["archer"], "buy_gold": 35,
		"stats": {"atk": 5, "crit": 0.03},
	},
	"ether_rod": {
		"name": "Ether Rod", "slot": "weapon", "tier": 1, "req_level": 1,
		"classes": ["white_mage", "black_mage"], "buy_gold": 35,
		"stats": {"atk": 5, "mp": 20},
	},
	"scout_cuirass": {
		"name": "Scout Cuirass", "slot": "armor", "tier": 1, "req_level": 1,
		"classes": [], "buy_gold": 30,
		"stats": {"hp": 20, "def": 4},
	},
	"iron_cap": {
		"name": "Iron Cap", "slot": "helm", "tier": 1, "req_level": 1,
		"classes": [], "buy_gold": 22,
		"stats": {"hp": 12, "def": 3},
	},
	"wanderer_boots": {
		"name": "Wanderer Boots", "slot": "boots", "tier": 1, "req_level": 1,
		"classes": [], "buy_gold": 22,
		"stats": {"hp": 10, "def": 2, "crit": 0.01},
	},
	"amber_signet": {
		"name": "Amber Signet", "slot": "accessory", "tier": 1, "req_level": 1,
		"classes": [], "buy_gold": 28,
		"stats": {"hp": 10, "mp": 12, "atk": 2},
	},

	# --- Tier 2 (Lv 8) Meadow Elite / Ruins Entry gear ---
	"crypt_greatsword": {
		"name": "Crypt Greatsword", "slot": "weapon", "tier": 2, "req_level": 8,
		"classes": ["paladin", "warrior"], "buy_gold": 110,
		"stats": {"atk": 12, "hp": 25, "def": 3},
	},
	"obsidian_dirk": {
		"name": "Obsidian Dirk", "slot": "weapon", "tier": 2, "req_level": 8,
		"classes": ["assassin"], "buy_gold": 110,
		"stats": {"atk": 13, "crit": 0.05},
	},
	"fletcher_bow": {
		"name": "Ether Fletcher Bow", "slot": "weapon", "tier": 2, "req_level": 8,
		"classes": ["archer"], "buy_gold": 110,
		"stats": {"atk": 12, "crit": 0.05},
	},
	"ash_scepter": {
		"name": "Ash Scepter", "slot": "weapon", "tier": 2, "req_level": 8,
		"classes": ["white_mage", "black_mage"], "buy_gold": 110,
		"stats": {"atk": 12, "mp": 40},
	},
	"stoneguard_plate": {
		"name": "Stoneguard Plate", "slot": "armor", "tier": 2, "req_level": 8,
		"classes": [], "buy_gold": 95,
		"stats": {"hp": 45, "def": 9},
	},
	"warden_visage": {
		"name": "Warden Visage", "slot": "helm", "tier": 2, "req_level": 8,
		"classes": [], "buy_gold": 75,
		"stats": {"hp": 26, "def": 6, "mp": 10},
	},
	"stalker_greaves": {
		"name": "Stalker Greaves", "slot": "boots", "tier": 2, "req_level": 8,
		"classes": [], "buy_gold": 75,
		"stats": {"hp": 22, "def": 5, "crit": 0.02},
	},
	"teal_crystal_band": {
		"name": "Teal Crystal Band", "slot": "accessory", "tier": 2, "req_level": 8,
		"classes": [], "buy_gold": 90,
		"stats": {"hp": 22, "mp": 25, "atk": 5, "crit": 0.02},
	},

	# --- Tier 3 (Lv 16) Ruins / Abyss gear ---
	"sunseal_warblade": {
		"name": "Sunseal Warblade", "slot": "weapon", "tier": 3, "req_level": 16,
		"classes": ["paladin", "warrior"], "buy_gold": 260,
		"stats": {"atk": 22, "hp": 45, "def": 6},
	},
	"nightshard_blades": {
		"name": "Nightshard Blades", "slot": "weapon", "tier": 3, "req_level": 16,
		"classes": ["assassin"], "buy_gold": 260,
		"stats": {"atk": 24, "crit": 0.07},
	},
	"kintsugi_recurve": {
		"name": "Kintsugi Recurve", "slot": "weapon", "tier": 3, "req_level": 16,
		"classes": ["archer"], "buy_gold": 260,
		"stats": {"atk": 22, "crit": 0.07},
	},
	"lumen_staff": {
		"name": "Lumen Oracle Staff", "slot": "weapon", "tier": 3, "req_level": 16,
		"classes": ["white_mage", "black_mage"], "buy_gold": 260,
		"stats": {"atk": 22, "mp": 65, "crit": 0.03},
	},
	"gilded_aegis_mail": {
		"name": "Gilded Aegis Mail", "slot": "armor", "tier": 3, "req_level": 16,
		"classes": [], "buy_gold": 230,
		"stats": {"hp": 80, "def": 16},
	},
	"crowned_helm": {
		"name": "Crowned Warden Helm", "slot": "helm", "tier": 3, "req_level": 16,
		"classes": [], "buy_gold": 180,
		"stats": {"hp": 48, "def": 11, "mp": 20},
	},
	"etherstride_boots": {
		"name": "Etherstride Boots", "slot": "boots", "tier": 3, "req_level": 16,
		"classes": [], "buy_gold": 180,
		"stats": {"hp": 40, "def": 10, "crit": 0.04},
	},
	"oracle_eye_amulet": {
		"name": "Oracle Eye Amulet", "slot": "accessory", "tier": 3, "req_level": 16,
		"classes": [], "buy_gold": 210,
		"stats": {"hp": 45, "mp": 45, "atk": 10, "crit": 0.04},
	},

	# --- Tier 4 (Lv 24) Abyss / Boss Epic gear ---
	"sovereign_ether_blade": {
		"name": "Sovereign Ether Blade", "slot": "weapon", "tier": 4, "req_level": 24,
		"classes": ["paladin", "warrior"], "buy_gold": 520,
		"stats": {"atk": 34, "hp": 70, "def": 10, "crit": 0.04},
	},
	"void_reaper_fangs": {
		"name": "Void Reaper Fangs", "slot": "weapon", "tier": 4, "req_level": 24,
		"classes": ["assassin"], "buy_gold": 520,
		"stats": {"atk": 38, "crit": 0.10},
	},
	"starfall_ether_bow": {
		"name": "Starfall Ether Bow", "slot": "weapon", "tier": 4, "req_level": 24,
		"classes": ["archer"], "buy_gold": 520,
		"stats": {"atk": 35, "crit": 0.09},
	},
	"astral_dominion_staff": {
		"name": "Astral Dominion Staff", "slot": "weapon", "tier": 4, "req_level": 24,
		"classes": ["white_mage", "black_mage"], "buy_gold": 520,
		"stats": {"atk": 36, "mp": 100, "crit": 0.05},
	},
	"abyssal_plate": {
		"name": "Abyssal Sanctum Plate", "slot": "armor", "tier": 4, "req_level": 24,
		"classes": [], "buy_gold": 460,
		"stats": {"hp": 125, "def": 24},
	},
	"eye_crown_relic": {
		"name": "Crown of the Tower Eye", "slot": "helm", "tier": 4, "req_level": 24,
		"classes": [], "buy_gold": 380,
		"stats": {"hp": 72, "def": 16, "mp": 35},
	},
	"astral_greaves": {
		"name": "Astral War Greaves", "slot": "boots", "tier": 4, "req_level": 24,
		"classes": [], "buy_gold": 380,
		"stats": {"hp": 60, "def": 15, "crit": 0.05},
	},
	"ether_heart_pendant": {
		"name": "Ether Heart Pendant", "slot": "accessory", "tier": 4, "req_level": 24,
		"classes": [], "buy_gold": 440,
		"stats": {"hp": 70, "mp": 70, "atk": 16, "crit": 0.06},
	},
}

## Stackable mob-drop materials (used in Gather Quests, Trade, Auction, Vendor).
const MATERIAL_CATALOG := {
	"crypt_stone": {"name": "Crypt Stone", "sell_gold": 6, "tier": 1},
	"obsidian_shard": {"name": "Obsidian Shard", "sell_gold": 8, "tier": 1},
	"ether_feather": {"name": "Ether Feather", "sell_gold": 8, "tier": 1},
	"ash_cinder": {"name": "Ash Cinder", "sell_gold": 14, "tier": 2},
	"sunseal_fragment": {"name": "Sunseal Fragment", "sell_gold": 16, "tier": 2},
	"lumen_essence": {"name": "Lumen Essence", "sell_gold": 18, "tier": 2},
	"warden_core": {"name": "Warden Core", "sell_gold": 35, "tier": 3},
	"oracle_lens": {"name": "Oracle Lens", "sell_gold": 45, "tier": 4},
	"mine_trinket": {"name": "Amuleto dos Goblins", "sell_gold": 0, "tier": 1, "quest_only": true},
	"elven_seal": {"name": "Selo Élfico", "sell_gold": 0, "tier": 2, "quest_only": true},
	"forge_spark": {"name": "Núcleo da Forja", "sell_gold": 0, "tier": 3, "quest_only": true},
	"breach_ichor": {"name": "Icor da Brecha", "sell_gold": 0, "tier": 4, "quest_only": true},
	"vault_scroll": {"name": "Pergaminho Rúnico", "sell_gold": 0, "tier": 5, "quest_only": true},
	"sanctum_ether": {"name": "Essência de Mythallar", "sell_gold": 0, "tier": 6, "quest_only": true},
}

## Items sold directly by the Castle Square Alquimista/Quartermaster NPC.
const VENDOR_GEAR_ORDER := [
	"iron_blade", "shadow_fang", "oak_longbow", "ether_rod",
	"scout_cuirass", "iron_cap", "wanderer_boots", "amber_signet",
	"crypt_greatsword", "obsidian_dirk", "fletcher_bow", "ash_scepter",
	"stoneguard_plate", "warden_visage", "stalker_greaves", "teal_crystal_band",
]


static func empty_equipment() -> Dictionary:
	return {
		"weapon": {},
		"armor": {},
		"helm": {},
		"boots": {},
		"accessory": {},
	}


static func known_gear(item_id: String) -> bool:
	return GEAR_CATALOG.has(item_id)


static func known_material(mat_id: String) -> bool:
	return MATERIAL_CATALOG.has(mat_id)


static func is_quest_material(mat_id: String) -> bool:
	if not MATERIAL_CATALOG.has(mat_id):
		return false
	return bool((MATERIAL_CATALOG[mat_id] as Dictionary).get("quest_only", false))


static func normalize_rarity(raw: String) -> String:
	var r := raw.strip_edges().to_lower()
	return r if RARITIES.has(r) else "common"


static func rarity_color(rarity: String) -> Color:
	var key := rarity.strip_edges().to_lower()
	if RARITY_COLORS.has(key):
		return RARITY_COLORS[key]
	return RARITY_COLORS["common"]


static func make_item(item_id: String, rarity: String = "common", uid: String = "") -> Dictionary:
	if not GEAR_CATALOG.has(item_id):
		return {}
	var spec: Dictionary = GEAR_CATALOG[item_id]
	var clean_r := normalize_rarity(rarity)
	var clean_uid := uid.strip_edges()
	if clean_uid.is_empty():
		clean_uid = "%s_%s" % [item_id, clean_r]
	return {
		"uid": clean_uid.substr(0, 40),
		"item_id": item_id,
		"rarity": clean_r,
		"slot": str(spec["slot"]),
	}


static func sanitize_item(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var iid := str(d.get("item_id", ""))
	if not GEAR_CATALOG.has(iid):
		return {}
	var rarity := normalize_rarity(str(d.get("rarity", "common")))
	var uid := str(d.get("uid", "")).strip_edges().substr(0, 40)
	return make_item(iid, rarity, uid)


static func sanitize_equipment(raw: Variant) -> Dictionary:
	var out := empty_equipment()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for slot in EQUIP_SLOTS:
		var item := sanitize_item(d.get(slot, {}))
		if not item.is_empty() and str(item["slot"]) == slot:
			out[slot] = item
	return out


static func sanitize_inventory(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry in (raw as Array):
		if out.size() >= MAX_BAG_ITEMS:
			break
		var item := sanitize_item(entry)
		if not item.is_empty():
			out.append(item)
	return out


static func sanitize_materials(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	for k in d.keys():
		var mid := str(k)
		if MATERIAL_CATALOG.has(mid):
			var qty := clampi(int(d[k]), 0, MAX_MATERIAL_STACK)
			if qty > 0:
				out[mid] = qty
	return out


static func item_spec(item: Dictionary) -> Dictionary:
	var iid := str(item.get("item_id", ""))
	if not GEAR_CATALOG.has(iid):
		return {}
	return GEAR_CATALOG[iid]


static func item_name(item: Dictionary) -> String:
	var spec := item_spec(item)
	if spec.is_empty():
		return ""
	var r := normalize_rarity(str(item.get("rarity", "common")))
	var base := str(spec["name"])
	match r:
		"uncommon":
			return "Fine " + base
		"rare":
			return "Runic " + base
		"epic":
			return "Ether " + base
		_:
			return base


static func material_name(mat_id: String) -> String:
	if not MATERIAL_CATALOG.has(mat_id):
		return mat_id
	return str((MATERIAL_CATALOG[mat_id] as Dictionary)["name"])


static func item_stats(item: Dictionary) -> Dictionary:
	var spec := item_spec(item)
	if spec.is_empty():
		return {"hp": 0, "mp": 0, "atk": 0, "def": 0, "crit": 0.0}
	var mult := float(RARITY_MULT.get(normalize_rarity(str(item.get("rarity", "common"))), 1.0))
	var base: Dictionary = spec.get("stats", {})
	return {
		"hp": int(round(float(base.get("hp", 0)) * mult)),
		"mp": int(round(float(base.get("mp", 0)) * mult)),
		"atk": int(round(float(base.get("atk", 0)) * mult)),
		"def": int(round(float(base.get("def", 0)) * mult)),
		"crit": snappedf(float(base.get("crit", 0.0)) * mult, 0.001),
	}


static func total_equipment_stats(equipment: Dictionary) -> Dictionary:
	var totals := {"hp": 0, "mp": 0, "atk": 0, "def": 0, "crit": 0.0}
	var clean := sanitize_equipment(equipment)
	for slot in EQUIP_SLOTS:
		var item: Dictionary = clean[slot]
		if item.is_empty():
			continue
		var st := item_stats(item)
		totals["hp"] = int(totals["hp"]) + int(st["hp"])
		totals["mp"] = int(totals["mp"]) + int(st["mp"])
		totals["atk"] = int(totals["atk"]) + int(st["atk"])
		totals["def"] = int(totals["def"]) + int(st["def"])
		totals["crit"] = float(totals["crit"]) + float(st["crit"])
	return totals


static func buy_price(item_id: String, rarity: String = "common") -> int:
	if not GEAR_CATALOG.has(item_id):
		return 0
	var base := int((GEAR_CATALOG[item_id] as Dictionary).get("buy_gold", 20))
	var mult := float(RARITY_MULT.get(normalize_rarity(rarity), 1.0))
	return maxi(1, int(round(float(base) * mult)))


static func sell_price(item: Dictionary) -> int:
	var iid := str(item.get("item_id", ""))
	if not GEAR_CATALOG.has(iid):
		return 0
	return maxi(1, int(round(float(buy_price(iid, str(item.get("rarity", "common")))) * SELL_RATIO)))


static func material_sell_price(mat_id: String) -> int:
	if not MATERIAL_CATALOG.has(mat_id):
		return 0
	return maxi(1, int((MATERIAL_CATALOG[mat_id] as Dictionary).get("sell_gold", 1)))


static func can_equip(item: Dictionary, class_code: String, char_level: int) -> Dictionary:
	var clean := sanitize_item(item)
	if clean.is_empty():
		return {"ok": false, "reason": "invalid_item"}
	var spec := item_spec(clean)
	var req_lvl := int(spec.get("req_level", 1))
	if char_level < req_lvl:
		return {"ok": false, "reason": "level_too_low", "req_level": req_lvl}
	var allowed: Array = spec.get("classes", [])
	var norm_cls := SkillData.normalize_class(class_code)
	if not allowed.is_empty() and not allowed.has(norm_cls):
		return {"ok": false, "reason": "wrong_class"}
	return {"ok": true, "reason": ""}


## Equip an inventory item at bag_index into its matching equipment slot,
## swapping any previously equipped item back into the bag.
static func equip_from_bag(
	equipment: Dictionary,
	inventory: Array,
	bag_index: int,
	class_code: String,
	char_level: int
) -> Dictionary:
	var eq := sanitize_equipment(equipment)
	var bag := sanitize_inventory(inventory)
	if bag_index < 0 or bag_index >= bag.size():
		return {"ok": false, "reason": "invalid_index", "equipment": eq, "inventory": bag}
	var item: Dictionary = bag[bag_index]
	var chk := can_equip(item, class_code, char_level)
	if not bool(chk["ok"]):
		return {"ok": false, "reason": str(chk["reason"]), "equipment": eq, "inventory": bag}
	var slot := str(item["slot"])
	var prev: Dictionary = eq[slot]
	eq[slot] = item
	if prev.is_empty():
		bag.remove_at(bag_index)
	else:
		bag[bag_index] = prev
	return {"ok": true, "reason": "", "equipment": eq, "inventory": bag, "slot": slot}


## Unequip an item from a gear slot back into the bag.
static func unequip_to_bag(equipment: Dictionary, inventory: Array, slot: String) -> Dictionary:
	var eq := sanitize_equipment(equipment)
	var bag := sanitize_inventory(inventory)
	if not EQUIP_SLOTS.has(slot):
		return {"ok": false, "reason": "invalid_slot", "equipment": eq, "inventory": bag}
	var cur: Dictionary = eq[slot]
	if cur.is_empty():
		return {"ok": false, "reason": "empty_slot", "equipment": eq, "inventory": bag}
	if bag.size() >= MAX_BAG_ITEMS:
		return {"ok": false, "reason": "bag_full", "equipment": eq, "inventory": bag}
	bag.append(cur)
	eq[slot] = {}
	return {"ok": true, "reason": "", "equipment": eq, "inventory": bag}


static func gear_pool_for_tier(tier: int) -> Array:
	var out: Array = []
	for iid in GEAR_CATALOG.keys():
		if int((GEAR_CATALOG[iid] as Dictionary).get("tier", 1)) == tier:
			out.append(iid)
	out.sort()
	return out


static func describe_stats(item: Dictionary) -> String:
	var st := item_stats(item)
	var parts: Array = []
	if int(st["atk"]) > 0:
		parts.append("+%d ATK" % int(st["atk"]))
	if int(st["def"]) > 0:
		parts.append("+%d DEF" % int(st["def"]))
	if int(st["hp"]) > 0:
		parts.append("+%d HP" % int(st["hp"]))
	if int(st["mp"]) > 0:
		parts.append("+%d MP" % int(st["mp"]))
	if float(st["crit"]) > 0.0:
		parts.append("+%.1f%% CRIT" % (float(st["crit"]) * 100.0))
	return "  ".join(parts)
