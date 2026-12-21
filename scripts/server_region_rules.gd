class_name ServerRegionRules
extends RefCounted
## Pure region catalog and validation rules for the Server Location selection step.
## Brazil (South America) is live on play.liberether.com; North America and Europe
## are listed as Coming Soon until dedicated regional servers come online.

const DEFAULT_REGION_ID := "br"
const DEFAULT_HOST := "play.liberether.com"

const REGIONS := [
	{
		"id": "br",
		"name_key": "region_br_name",
		"sub_key": "region_br_sub",
		"badge_key": "region_status_online",
		"host": DEFAULT_HOST,
		"online": true,
		"code_tag": "BR · SA",
	},
	{
		"id": "na",
		"name_key": "region_na_name",
		"sub_key": "region_na_sub",
		"badge_key": "region_status_soon",
		"host": "",
		"online": false,
		"code_tag": "NA",
	},
	{
		"id": "eu",
		"name_key": "region_eu_name",
		"sub_key": "region_eu_sub",
		"badge_key": "region_status_soon",
		"host": "",
		"online": false,
		"code_tag": "EU",
	},
]

const UI_LOCALE_KEYS := [
	"server_select_title",
	"server_select_sub",
	"server_select_continue",
	"server_select_custom_host",
	"server_select_change",
	"region_status_online",
	"region_status_soon",
	"region_br_name",
	"region_br_sub",
	"region_na_name",
	"region_na_sub",
	"region_eu_name",
	"region_eu_sub",
]


static func regions() -> Array:
	return REGIONS


static func default_region_id() -> String:
	return DEFAULT_REGION_ID


static func get_region(region_id: String) -> Dictionary:
	var wanted := region_id.strip_edges().to_lower()
	for entry in REGIONS:
		if str(entry.get("id", "")) == wanted:
			return entry
	return REGIONS[0]


static func is_online(region_id: String) -> bool:
	var wanted := region_id.strip_edges().to_lower()
	for entry in REGIONS:
		if str(entry.get("id", "")) == wanted:
			return bool(entry.get("online", false))
	return false


static func sanitize_region_id(raw: Variant) -> String:
	var wanted := str(raw).strip_edges().to_lower()
	if is_online(wanted):
		return wanted
	return DEFAULT_REGION_ID


static func host_for_region(region_id: String, fallback: String = DEFAULT_HOST) -> String:
	var clean_id := sanitize_region_id(region_id)
	var entry := get_region(clean_id)
	var host := str(entry.get("host", "")).strip_edges()
	if host.is_empty():
		return fallback.strip_edges() if not fallback.strip_edges().is_empty() else DEFAULT_HOST
	return host


static func all_locale_keys() -> Array[String]:
	var out: Array[String] = []
	for key in UI_LOCALE_KEYS:
		out.append(str(key))
	return out
