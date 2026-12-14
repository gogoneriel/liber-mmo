class_name ServerStore
extends RefCounted
## Gate-1 compliant structured ConfigFile persistence for the unified MMORPG
## server: in-memory cache, dirty-tracking, periodic flush (15 s) + immediate
## flush on critical mutations, rotating .bak.cfg backups with automatic
## recovery, persistent Auction House ledger, and global character name index.
## Uses ConfigFile only (zero FileAccess/DirAccess/HTTP/TCP calls).

const DEFAULT_ROSTER_PATH := "user://server_roster.cfg"
const DEFAULT_AUCTION_PATH := "user://server_auction.cfg"
const DEFAULT_NAMES_PATH := "user://server_names.cfg"
const DEFAULT_ECONOMY_PATH := "user://server_economy.cfg"
const FLUSH_INTERVAL_SECONDS := 15.0

var roster_path := DEFAULT_ROSTER_PATH
var auction_path := DEFAULT_AUCTION_PATH
var names_path := DEFAULT_NAMES_PATH
var economy_path := DEFAULT_ECONOMY_PATH

var _rosters := {}         # account_key -> Array[slot_dict]
var _name_index := {}      # lower(name) -> {"account": String, "char_id": String, "name": String}
var _auction_state := {}   # AuctionRules state dict

## Server wide pools that must survive a restart: {"castle_box": int, "sleth_staker_pool": int}.
var _economy := {"castle_box": 0, "sleth_staker_pool": 0}

var _loaded := false
var _dirty_economy := false
var _dirty_roster := false
var _dirty_accounts := {}  # accounts this process changed since its last flush
var _dirty_auction := false
var _dirty_names := false
var _flush_accum := 0.0
var _enabled := true


func _init(
	p_roster_path: String = DEFAULT_ROSTER_PATH,
	p_auction_path: String = DEFAULT_AUCTION_PATH,
	p_names_path: String = DEFAULT_NAMES_PATH,
	p_enabled: bool = true,
	p_economy_path: String = DEFAULT_ECONOMY_PATH
) -> void:
	roster_path = p_roster_path
	auction_path = p_auction_path
	names_path = p_names_path
	economy_path = p_economy_path
	_enabled = p_enabled
	_auction_state = AuctionRules.create_state()


static func _bak_path(path: String) -> String:
	if path.ends_with(".cfg"):
		return path.substr(0, path.length() - 4) + ".bak.cfg"
	return path + ".bak"


static func _load_cfg_with_backup(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var primary_ok := cfg.load(path) == OK
	if primary_ok and not cfg.get_sections().is_empty():
		return cfg
	# A missing, unparsable, or wiped primary falls back to the last good copy.
	var bak := ConfigFile.new()
	if bak.load(_bak_path(path)) == OK and not bak.get_sections().is_empty():
		return bak
	return cfg if primary_ok else ConfigFile.new()


static func _save_cfg_with_backup(path: String, cfg: ConfigFile) -> Error:
	# Rotate previous good copy to .bak.cfg before writing the primary file.
	var prev := ConfigFile.new()
	if prev.load(path) == OK:
		prev.save(_bak_path(path))
	return cfg.save(path)


func load_all() -> void:
	_rosters.clear()
	_name_index.clear()
	_auction_state = AuctionRules.create_state()
	if not _enabled:
		_loaded = true
		return

	var rcfg := _load_cfg_with_backup(roster_path)
	for section in rcfg.get_sections():
		if rcfg.has_section_key(section, "slots"):
			var clean := CharacterRosterRules.sanitize_roster(rcfg.get_value(section, "slots", []))
			_rosters[section] = clean

	# Rebuild global name index from authoritative rosters so it can never drift.
	rebuild_name_index()

	# Merge any legacy saved names if missing, while keeping roster truth authoritative.
	var acfg := _load_cfg_with_backup(auction_path)
	if acfg.has_section_key("auction", "state"):
		var raw_state: Variant = acfg.get_value("auction", "state", {})
		if typeof(raw_state) == TYPE_DICTIONARY:
			_auction_state = _sanitize_auction_state(raw_state)

	_economy = {"castle_box": 0, "sleth_staker_pool": 0}
	var ecfg := _load_cfg_with_backup(economy_path)
	if ecfg.has_section("economy"):
		_economy = sanitize_economy({
			"castle_box": ecfg.get_value("economy", "castle_box", 0),
			"sleth_staker_pool": ecfg.get_value("economy", "sleth_staker_pool", 0),
		})

	_loaded = true
	_dirty_roster = false
	_dirty_auction = false
	_dirty_names = false
	_dirty_economy = false


func _ensure_loaded() -> void:
	if not _loaded:
		load_all()


func rebuild_name_index() -> void:
	_name_index.clear()
	for acc_key in _rosters.keys():
		var slots: Array = _rosters[acc_key]
		for slot in slots:
			if typeof(slot) != TYPE_DICTIONARY:
				continue
			var n := str((slot as Dictionary).get("name", "")).strip_edges()
			var cid := str((slot as Dictionary).get("id", ""))
			var low := n.to_lower()
			if not low.is_empty() and not _name_index.has(low):
				_name_index[low] = {"account": str(acc_key), "char_id": cid, "name": n}


func is_name_taken(p_name: String, ignore_account: String = "", ignore_char_id: String = "") -> bool:
	_ensure_loaded()
	var low := CharacterRosterRules.sanitize_name(p_name).to_lower()
	if low.is_empty():
		return false
	if not _name_index.has(low):
		return false
	var owner: Dictionary = _name_index[low]
	if not ignore_account.is_empty() and str(owner.get("account", "")) == ignore_account:
		if ignore_char_id.is_empty() or str(owner.get("char_id", "")) == ignore_char_id:
			return false
	return true


func lookup_name_owner(p_name: String) -> Dictionary:
	_ensure_loaded()
	var low := CharacterRosterRules.sanitize_name(p_name).to_lower()
	if not _name_index.has(low):
		return {}
	return (_name_index[low] as Dictionary).duplicate(true)


func _reindex_account_names(acc_key: String, clean: Array) -> void:
	var to_erase: Array = []
	for low in _name_index.keys():
		if str((_name_index[low] as Dictionary).get("account", "")) == acc_key:
			to_erase.append(low)
	for low in to_erase:
		_name_index.erase(low)
	for slot in clean:
		var n := str((slot as Dictionary).get("name", "")).strip_edges()
		var low := n.to_lower()
		if not low.is_empty():
			_name_index[low] = {
				"account": acc_key,
				"char_id": str((slot as Dictionary).get("id", "")),
				"name": n,
			}


## Pull one account's latest roster written by another server process
## (e.g. Tower 7778/7779 -> Castle 7777 or vice versa), keeping unflushed
## local writes in this process intact.
func refresh_account(acc_key: String) -> void:
	if not _enabled or acc_key.is_empty():
		return
	_ensure_loaded()
	if _dirty_accounts.has(acc_key):
		return
	var rcfg := _load_cfg_with_backup(roster_path)
	if rcfg.has_section_key(acc_key, "slots"):
		var clean := CharacterRosterRules.sanitize_roster(rcfg.get_value(acc_key, "slots", []))
		_rosters[acc_key] = clean
		_reindex_account_names(acc_key, clean)
	elif _rosters.has(acc_key) and not rcfg.get_sections().is_empty():
		_rosters.erase(acc_key)
		_reindex_account_names(acc_key, [])


func get_roster(acc_key: String, refresh: bool = false) -> Array:
	_ensure_loaded()
	if refresh:
		refresh_account(acc_key)
	if not _rosters.has(acc_key):
		return []
	return CharacterRosterRules.sanitize_roster(_rosters[acc_key])


func set_roster(acc_key: String, roster: Array, flush_now: bool = false) -> void:
	_ensure_loaded()
	var clean := CharacterRosterRules.sanitize_roster(roster)
	_reindex_account_names(acc_key, clean)
	_rosters[acc_key] = clean
	_dirty_accounts[acc_key] = true
	_dirty_roster = true
	_dirty_names = true
	if flush_now:
		flush(true)


## Merge one updated character slot into the freshest disk copy of its account
## so separate server processes never clobber sibling slots or newer disk state.
func update_slot(acc_key: String, char_id: String, updated_slot: Dictionary, flush_now: bool = false) -> bool:
	_ensure_loaded()
	refresh_account(acc_key)
	var roster := get_roster(acc_key)
	var idx := CharacterRosterRules.find_index(roster, char_id)
	if idx < 0:
		return false
	roster[idx] = CharacterRosterRules.sanitize_slot(updated_slot, char_id)
	set_roster(acc_key, roster, flush_now)
	return true


func create_character(
	acc_key: String,
	p_name: String,
	faction: String,
	class_code: String,
	appearance: Dictionary,
	now_unix: int
) -> Dictionary:
	_ensure_loaded()
	# Other server processes (Tower instances) may have created characters
	# since this one started; name uniqueness must hold across all of them.
	refresh_from_disk()
	var check := CharacterRosterRules.validate_name(p_name)
	if not bool(check.get("ok", false)):
		return {"ok": false, "error": str(check.get("error", "name_invalid")), "roster": get_roster(acc_key), "slot": {}}
	var clean_name := str(check["name"])
	if is_name_taken(clean_name):
		return {"ok": false, "error": "name_taken", "roster": get_roster(acc_key), "slot": {}}
	var roster := get_roster(acc_key)
	var res := CharacterRosterRules.create_slot(roster, clean_name, faction, class_code, appearance, now_unix)
	if not bool(res["ok"]):
		return res
	set_roster(acc_key, res["roster"], true)
	return res


func delete_character(acc_key: String, char_id: String, confirm_name: String) -> Dictionary:
	_ensure_loaded()
	refresh_from_disk()
	var roster := get_roster(acc_key)
	var res := CharacterRosterRules.delete_slot(roster, char_id, confirm_name)
	if not bool(res["ok"]):
		return res
	set_roster(acc_key, res["roster"], true)
	return res


func get_auction_state() -> Dictionary:
	_ensure_loaded()
	return _auction_state


func mark_auction_dirty(state: Dictionary, flush_now: bool = false) -> void:
	_ensure_loaded()
	_auction_state = state
	_dirty_auction = true
	if flush_now:
		flush(true)


static func sanitize_economy(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	return {
		"castle_box": clampi(int(d.get("castle_box", 0)), 0, 2_000_000_000),
		"sleth_staker_pool": clampi(int(d.get("sleth_staker_pool", 0)), 0, 2_000_000_000),
	}


func get_economy() -> Dictionary:
	_ensure_loaded()
	return _economy.duplicate()


## Store the castle box and the staker pool. Skips the write when nothing changed.
func set_economy(castle_box: int, sleth_staker_pool: int, flush_now: bool = false) -> void:
	_ensure_loaded()
	var next := sanitize_economy({"castle_box": castle_box, "sleth_staker_pool": sleth_staker_pool})
	if next != _economy:
		_economy = next
		_dirty_economy = true
	if flush_now and _dirty_economy:
		flush(false)


func all_account_keys() -> Array:
	_ensure_loaded()
	return _rosters.keys()


func tick(delta: float) -> void:
	if not _enabled:
		return
	if not (_dirty_roster or _dirty_auction or _dirty_names or _dirty_economy):
		_flush_accum = 0.0
		return
	_flush_accum += delta
	if _flush_accum >= FLUSH_INTERVAL_SECONDS:
		flush(false)


## Pull accounts other processes wrote, keeping this process's unflushed ones.
func refresh_from_disk() -> void:
	if not _enabled:
		return
	_ensure_loaded()
	var rcfg := _load_cfg_with_backup(roster_path)
	for section in rcfg.get_sections():
		if _dirty_accounts.has(section) or not rcfg.has_section_key(section, "slots"):
			continue
		_rosters[section] = CharacterRosterRules.sanitize_roster(rcfg.get_value(section, "slots", []))
	rebuild_name_index()


func flush(force: bool = false) -> void:
	if not _enabled:
		return
	_ensure_loaded()
	_flush_accum = 0.0
	if _dirty_roster or force:
		# Merge into what is on disk so a second process never loses the
		# accounts it did not touch: only this process's dirty accounts win.
		var rcfg := _load_cfg_with_backup(roster_path)
		var write_all := rcfg.get_sections().is_empty()
		for acc_key in _rosters.keys():
			if write_all or _dirty_accounts.has(acc_key) or not rcfg.has_section(str(acc_key)):
				rcfg.set_value(str(acc_key), "slots", CharacterRosterRules.sanitize_roster(_rosters[acc_key]))
		if _save_cfg_with_backup(roster_path, rcfg) == OK:
			_dirty_roster = false
			_dirty_accounts.clear()
			_dirty_names = true
	if _dirty_names or force:
		var ncfg := ConfigFile.new()
		for low in _name_index.keys():
			ncfg.set_value("names", str(low), _name_index[low])
		if _save_cfg_with_backup(names_path, ncfg) == OK:
			_dirty_names = false
	if _dirty_auction or force:
		var acfg := ConfigFile.new()
		acfg.set_value("auction", "state", _auction_state)
		if _save_cfg_with_backup(auction_path, acfg) == OK:
			_dirty_auction = false
	if _dirty_economy or force:
		var ecfg := ConfigFile.new()
		ecfg.set_value("economy", "castle_box", int(_economy["castle_box"]))
		ecfg.set_value("economy", "sleth_staker_pool", int(_economy["sleth_staker_pool"]))
		if _save_cfg_with_backup(economy_path, ecfg) == OK:
			_dirty_economy = false


static func _sanitize_auction_state(raw: Dictionary) -> Dictionary:
	var out := AuctionRules.create_state()
	out["next_id"] = maxi(1, int(raw.get("next_id", 1)))
	if typeof(raw.get("listings")) == TYPE_DICTIONARY:
		out["listings"] = (raw["listings"] as Dictionary).duplicate(true)
	if typeof(raw.get("mailboxes")) == TYPE_DICTIONARY:
		out["mailboxes"] = (raw["mailboxes"] as Dictionary).duplicate(true)
	return out
