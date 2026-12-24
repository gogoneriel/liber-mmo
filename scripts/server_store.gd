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
const DEFAULT_GM_QUEUE_PATH := "user://server_gm_queue.cfg"
const DEFAULT_GM_RECEIPTS_PATH := "user://server_gm_receipts.cfg"
const DEFAULT_GM_NOTICES_PATH := "user://server_gm_notices.cfg"
const DEFAULT_PRESENCE_PATH := "user://server_heartbeat.cfg"
const DEFAULT_BUG_REPORTS_PATH := "user://server_bug_reports.cfg"
const DEFAULT_BUG_CLIPS_PATH := "user://server_bug_clips.cfg"
const DEFAULT_ACTIVITY_PATH := "user://server_activity.cfg"
const DEFAULT_MINT_GRANTS_PATH := "user://server_mint_grants.cfg"
const DEFAULT_WALLET_NFTS_PATH := "user://server_wallet_nfts.cfg"
const DEFAULT_WALLET_SYNC_REQ_PATH := "user://server_wallet_sync_req.cfg"
const DEFAULT_CASTLE_WAR_PATH := "user://server_castle_war.cfg"
const FLUSH_INTERVAL_SECONDS := 15.0
const PRESENCE_STALE_SECONDS := 15
const KNOWN_SERVER_PORTS := [7777, 7778, 7779]

var roster_path := DEFAULT_ROSTER_PATH
var auction_path := DEFAULT_AUCTION_PATH
var names_path := DEFAULT_NAMES_PATH
var economy_path := DEFAULT_ECONOMY_PATH
var gm_queue_path := DEFAULT_GM_QUEUE_PATH
var gm_receipts_path := DEFAULT_GM_RECEIPTS_PATH
var gm_notices_path := DEFAULT_GM_NOTICES_PATH
var presence_path := DEFAULT_PRESENCE_PATH
var bug_reports_path := DEFAULT_BUG_REPORTS_PATH
var bug_clips_path := DEFAULT_BUG_CLIPS_PATH
var activity_path := DEFAULT_ACTIVITY_PATH
var mint_grants_path := DEFAULT_MINT_GRANTS_PATH
var wallet_nfts_path := DEFAULT_WALLET_NFTS_PATH
var wallet_sync_req_path := DEFAULT_WALLET_SYNC_REQ_PATH
var castle_war_path := DEFAULT_CASTLE_WAR_PATH

var _rosters := {}         # account_key -> Array[slot_dict]
var _name_index := {}      # lower(name) -> {"account": String, "char_id": String, "name": String}
var _auction_state := {}   # AuctionRules state dict
var _castle_war_state := {} # CastleWarRules state dict

## Server wide pools that must survive a restart: {"castle_box": int, "sleth_staker_pool": int}.
var _economy := {"castle_box": 0, "sleth_staker_pool": 0}

var _loaded := false
var _dirty_economy := false
var _dirty_castle_war := false
var _dirty_roster := false
var _dirty_accounts := {}  # accounts this process changed since its last flush
var _dirty_auction := false
var _dirty_names := false
var _flush_accum := 0.0
var _enabled := true

## Background WorkerThreadPool I/O state (keeps server _physics_process stall-free).
var _bg_mutex := Mutex.new()
var _bg_flush_task := -1
var _bg_flush_snap := {}   # the snapshot the running flush task writes; it reports failures in it
var _bg_presence_task := -1
var _bg_gm_task := -1
var _bg_gm_ready := false
var _bg_gm_cache: Array = []
var _bg_nft_task := -1
var _bg_nft_ready := false
var _bg_nft_cache: Dictionary = {}


func _init(
	p_roster_path: String = DEFAULT_ROSTER_PATH,
	p_auction_path: String = DEFAULT_AUCTION_PATH,
	p_names_path: String = DEFAULT_NAMES_PATH,
	p_enabled: bool = true,
	p_economy_path: String = DEFAULT_ECONOMY_PATH,
	p_gm_queue_path: String = DEFAULT_GM_QUEUE_PATH,
	p_gm_notices_path: String = DEFAULT_GM_NOTICES_PATH,
	p_presence_path: String = DEFAULT_PRESENCE_PATH,
	p_bug_reports_path: String = DEFAULT_BUG_REPORTS_PATH,
	p_activity_path: String = DEFAULT_ACTIVITY_PATH,
	p_gm_receipts_path: String = DEFAULT_GM_RECEIPTS_PATH,
	p_castle_war_path: String = DEFAULT_CASTLE_WAR_PATH,
	p_bug_clips_path: String = DEFAULT_BUG_CLIPS_PATH
) -> void:
	roster_path = p_roster_path
	auction_path = p_auction_path
	names_path = p_names_path
	economy_path = p_economy_path
	gm_queue_path = p_gm_queue_path
	gm_receipts_path = p_gm_receipts_path
	gm_notices_path = p_gm_notices_path
	presence_path = p_presence_path
	bug_reports_path = p_bug_reports_path
	bug_clips_path = p_bug_clips_path
	activity_path = p_activity_path
	castle_war_path = p_castle_war_path
	_enabled = p_enabled
	_auction_state = AuctionRules.create_state()
	_castle_war_state = CastleWarRules.create_state()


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

	_castle_war_state = CastleWarRules.create_state()
	var cwcfg := _load_cfg_with_backup(castle_war_path)
	if cwcfg.has_section_key("castle_war", "state"):
		var raw_cw: Variant = cwcfg.get_value("castle_war", "state", {})
		if typeof(raw_cw) == TYPE_DICTIONARY:
			_castle_war_state = CastleWarRules.sanitize_state(raw_cw)

	_loaded = true
	_dirty_roster = false
	_dirty_auction = false
	_dirty_names = false
	_dirty_economy = false
	_dirty_castle_war = false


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


func get_castle_war_state() -> Dictionary:
	_ensure_loaded()
	return _castle_war_state.duplicate(true)


## Persist the Sunday Castle War state (enlistments, locked rosters, mid-war
## scores/relic/participants, weekly champion buff, and last war recap).
func set_castle_war_state(state: Dictionary, flush_now: bool = false) -> void:
	_ensure_loaded()
	_castle_war_state = CastleWarRules.sanitize_state(state)
	_dirty_castle_war = true
	if flush_now:
		flush(false)


## Credit gold to an offline (or persisted) character slot safely across
## server processes, clamped to `gold_cap`. Returns {"ok": bool, "before": int, "after": int}.
func credit_character_gold(acc_key: String, char_id: String, amount: int, gold_cap: int = 99999, flush_now: bool = true) -> Dictionary:
	if amount <= 0 or acc_key.strip_edges().is_empty() or char_id.strip_edges().is_empty():
		return {"ok": false, "before": 0, "after": 0}
	_ensure_loaded()
	refresh_account(acc_key)
	var roster := get_roster(acc_key)
	var idx := CharacterRosterRules.find_index(roster, char_id)
	if idx < 0:
		return {"ok": false, "before": 0, "after": 0}
	var slot: Dictionary = (roster[idx] as Dictionary).duplicate(true)
	var before := int(slot.get("gold", 0))
	var after := mini(gold_cap, before + amount)
	slot["gold"] = after
	roster[idx] = CharacterRosterRules.sanitize_slot(slot, char_id)
	set_roster(acc_key, roster, flush_now)
	return {"ok": true, "before": before, "after": after}


func all_account_keys() -> Array:
	_ensure_loaded()
	return _rosters.keys()


func tick(delta: float) -> void:
	if not _enabled:
		return
	if _bg_flush_task != -1 and WorkerThreadPool.is_task_completed(_bg_flush_task):
		_collect_bg_flush()
	if _bg_presence_task != -1 and WorkerThreadPool.is_task_completed(_bg_presence_task):
		WorkerThreadPool.wait_for_task_completion(_bg_presence_task)
		_bg_presence_task = -1
	if not (_dirty_roster or _dirty_auction or _dirty_names or _dirty_economy or _dirty_castle_war):
		_flush_accum = 0.0
		return
	_flush_accum += delta
	if _flush_accum >= FLUSH_INTERVAL_SECONDS:
		flush_async()


## Wait for the background flush, if one runs, and take its result. What it
## could not save is marked dirty again so the next flush retries it.
func _collect_bg_flush() -> void:
	if _bg_flush_task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_bg_flush_task)
	_bg_flush_task = -1
	var snap := _bg_flush_snap
	_bg_flush_snap = {}
	if bool(snap.get("failed_roster", false)):
		_dirty_roster = true
		var lost: Dictionary = snap.get("dirty_accounts", {})
		for acc_key in lost.keys():
			_dirty_accounts[acc_key] = true
	if bool(snap.get("failed_names", false)):
		_dirty_names = true
	if bool(snap.get("failed_auction", false)):
		_dirty_auction = true
	if bool(snap.get("failed_economy", false)):
		_dirty_economy = true
	if bool(snap.get("failed_castle_war", false)):
		_dirty_castle_war = true


func wait_pending_io() -> void:
	_collect_bg_flush()
	if _bg_presence_task != -1:
		WorkerThreadPool.wait_for_task_completion(_bg_presence_task)
		_bg_presence_task = -1
	if _bg_gm_task != -1:
		WorkerThreadPool.wait_for_task_completion(_bg_gm_task)
		_bg_gm_task = -1
	if _bg_nft_task != -1:
		WorkerThreadPool.wait_for_task_completion(_bg_nft_task)
		_bg_nft_task = -1


## Non-blocking flush for periodic server ticks: snapshots dirty state on the
## main thread and runs ConfigFile backup + save on WorkerThreadPool.
func flush_async() -> void:
	if not _enabled:
		return
	_ensure_loaded()
	if _bg_flush_task != -1:
		if not WorkerThreadPool.is_task_completed(_bg_flush_task):
			return
		_collect_bg_flush()
	if not (_dirty_roster or _dirty_names or _dirty_auction or _dirty_economy or _dirty_castle_war):
		_flush_accum = 0.0
		return
	_flush_accum = 0.0
	var snap := {
		"roster_path": roster_path,
		"names_path": names_path,
		"auction_path": auction_path,
		"economy_path": economy_path,
		"castle_war_path": castle_war_path,
		"do_roster": _dirty_roster,
		"do_names": _dirty_names or _dirty_roster,
		"do_auction": _dirty_auction,
		"do_economy": _dirty_economy,
		"do_castle_war": _dirty_castle_war,
		"rosters": {},
		"dirty_accounts": {},
		"name_index": {},
		"auction_state": {},
		"economy": {},
		"castle_war": {},
	}
	if _dirty_roster:
		var r_copy := {}
		for acc_key in _rosters.keys():
			r_copy[str(acc_key)] = CharacterRosterRules.sanitize_roster(_rosters[acc_key])
		snap["rosters"] = r_copy
		snap["dirty_accounts"] = _dirty_accounts.duplicate(true)
		_dirty_roster = false
		_dirty_accounts.clear()
		_dirty_names = false
		snap["name_index"] = _name_index.duplicate(true)
	elif _dirty_names:
		snap["name_index"] = _name_index.duplicate(true)
		_dirty_names = false
	if _dirty_auction:
		snap["auction_state"] = _auction_state.duplicate(true)
		_dirty_auction = false
	if _dirty_economy:
		snap["economy"] = _economy.duplicate(true)
		_dirty_economy = false
	if _dirty_castle_war:
		snap["castle_war"] = _castle_war_state.duplicate(true)
		_dirty_castle_war = false
	_bg_flush_snap = snap
	_bg_flush_task = WorkerThreadPool.add_task(_flush_snapshot_worker.bind(snap), false, "ServerStoreFlush")


static func _flush_snapshot_worker(snap: Dictionary) -> void:
	if bool(snap.get("do_roster", false)):
		var rpath := str(snap["roster_path"])
		var rcfg := _load_cfg_with_backup(rpath)
		var write_all := rcfg.get_sections().is_empty()
		var rosters: Dictionary = snap["rosters"]
		var dirty_acc: Dictionary = snap["dirty_accounts"]
		for acc_key in rosters.keys():
			var k := str(acc_key)
			if write_all or dirty_acc.has(k) or not rcfg.has_section(k):
				rcfg.set_value(k, "slots", rosters[acc_key])
		if _save_cfg_with_backup(rpath, rcfg) != OK:
			snap["failed_roster"] = true
	if bool(snap.get("do_names", false)):
		var ncfg := ConfigFile.new()
		var nidx: Dictionary = snap["name_index"]
		for low in nidx.keys():
			ncfg.set_value("names", str(low), nidx[low])
		if _save_cfg_with_backup(str(snap["names_path"]), ncfg) != OK:
			snap["failed_names"] = true
	if bool(snap.get("do_auction", false)):
		var acfg := ConfigFile.new()
		acfg.set_value("auction", "state", snap["auction_state"])
		if _save_cfg_with_backup(str(snap["auction_path"]), acfg) != OK:
			snap["failed_auction"] = true
	if bool(snap.get("do_economy", false)):
		var ecfg := ConfigFile.new()
		var econ: Dictionary = snap["economy"]
		ecfg.set_value("economy", "castle_box", int(econ.get("castle_box", 0)))
		ecfg.set_value("economy", "sleth_staker_pool", int(econ.get("sleth_staker_pool", 0)))
		if _save_cfg_with_backup(str(snap["economy_path"]), ecfg) != OK:
			snap["failed_economy"] = true
	if bool(snap.get("do_castle_war", false)):
		var cwcfg := ConfigFile.new()
		cwcfg.set_value("castle_war", "state", snap["castle_war"])
		if _save_cfg_with_backup(str(snap["castle_war_path"]), cwcfg) != OK:
			snap["failed_castle_war"] = true


## Pull accounts other processes wrote, keeping this process's unflushed ones.
func refresh_from_disk() -> void:
	if not _enabled:
		return
	_collect_bg_flush()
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
	_collect_bg_flush()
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
	if _dirty_castle_war or force:
		var cwcfg := ConfigFile.new()
		cwcfg.set_value("castle_war", "state", _castle_war_state)
		if _save_cfg_with_backup(castle_war_path, cwcfg) == OK:
			_dirty_castle_war = false


static func _sanitize_auction_state(raw: Dictionary) -> Dictionary:
	var out := AuctionRules.create_state()
	out["next_id"] = maxi(1, int(raw.get("next_id", 1)))
	if typeof(raw.get("listings")) == TYPE_DICTIONARY:
		out["listings"] = (raw["listings"] as Dictionary).duplicate(true)
	if typeof(raw.get("mailboxes")) == TYPE_DICTIONARY:
		out["mailboxes"] = (raw["mailboxes"] as Dictionary).duplicate(true)
	return out


## --- Per-character rolling player activity log ------------------------------
func append_activity(acc_key: String, char_id: String, entry: Dictionary) -> void:
	if not _enabled or acc_key.is_empty() or char_id.is_empty():
		return
	var cfg := _load_cfg_with_backup(activity_path)
	var existing: Variant = cfg.get_value(acc_key, char_id, [])
	var updated := AuditRules.append_activity(existing, entry, AuditRules.MAX_ACTIVITY_ENTRIES)
	cfg.set_value(acc_key, char_id, updated)
	_save_cfg_with_backup(activity_path, cfg)


func get_activity(acc_key: String, char_id: String, limit: int = 30) -> Array:
	if not _enabled or acc_key.is_empty() or char_id.is_empty():
		return []
	var cfg := _load_cfg_with_backup(activity_path)
	var raw: Variant = cfg.get_value(acc_key, char_id, [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var arr: Array = raw
	var cap := maxi(1, mini(limit, AuditRules.MAX_ACTIVITY_ENTRIES))
	var start := maxi(0, arr.size() - cap)
	var out: Array = []
	for i in range(start, arr.size()):
		if typeof(arr[i]) == TYPE_DICTIONARY:
			out.append((arr[i] as Dictionary).duplicate(true))
	return out


## --- Cross-process online presence heartbeats -------------------------------
## Each server process exclusively owns its own per-port heartbeat file so
## Castle (7777), Tower PvE (7778), and Tower PvP (7779) never clobber each
## other's writes or collide with the social friend presence file.
func _presence_port_path(port: int) -> String:
	if presence_path.ends_with(".cfg"):
		return "%s_%d.cfg" % [presence_path.substr(0, presence_path.length() - 4), port]
	return "%s_%d.cfg" % [presence_path, port]


func write_presence(port: int, online_entries: Dictionary, now_unix: int) -> void:
	if not _enabled or port <= 0:
		return
	var cfg := ConfigFile.new()
	var sec := "port_%d" % port
	cfg.set_value(sec, "port", port)
	cfg.set_value(sec, "updated_at", maxi(0, now_unix))
	cfg.set_value(sec, "online", online_entries.duplicate(true))
	cfg.save(_presence_port_path(port))


func write_presence_async(port: int, online_entries: Dictionary, now_unix: int) -> void:
	if not _enabled or port <= 0:
		return
	if _bg_presence_task != -1:
		if not WorkerThreadPool.is_task_completed(_bg_presence_task):
			return
		WorkerThreadPool.wait_for_task_completion(_bg_presence_task)
		_bg_presence_task = -1
	var snap := {
		"path": _presence_port_path(port),
		"port": port,
		"now": maxi(0, now_unix),
		"online": online_entries.duplicate(true),
	}
	_bg_presence_task = WorkerThreadPool.add_task(_write_presence_worker.bind(snap), false, "ServerStorePresence")


static func _write_presence_worker(snap: Dictionary) -> void:
	var cfg := ConfigFile.new()
	var p := int(snap["port"])
	var sec := "port_%d" % p
	cfg.set_value(sec, "port", p)
	cfg.set_value(sec, "updated_at", int(snap["now"]))
	cfg.set_value(sec, "online", snap["online"])
	cfg.save(str(snap["path"]))


func is_character_online_elsewhere(acc_key: String, char_id: String, my_port: int, now_unix: int) -> bool:
	if not _enabled or acc_key.is_empty() or char_id.is_empty():
		return false
	var needle := "%s:%s" % [acc_key, char_id]
	var candidate_paths: Array[String] = []
	for p in KNOWN_SERVER_PORTS:
		if int(p) != my_port:
			candidate_paths.append(_presence_port_path(int(p)))
	candidate_paths.append(presence_path)
	for path in candidate_paths:
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK:
			continue
		for sec in cfg.get_sections():
			var p := int(cfg.get_value(sec, "port", 0))
			if p == my_port:
				continue
			var updated := int(cfg.get_value(sec, "updated_at", 0))
			if updated <= 0 or (now_unix - updated) > PRESENCE_STALE_SECONDS:
				continue
			var online: Variant = cfg.get_value(sec, "online", {})
			if typeof(online) == TYPE_DICTIONARY and (online as Dictionary).has(needle):
				return true
	return false


func rename_character_index(acc_key: String, char_id: String, old_name: String, new_name: String, flush_now: bool = true) -> void:
	if not _loaded:
		load_all()
	var clean_new := CharacterRosterRules.sanitize_name(new_name)
	if clean_new.is_empty():
		return
	var old_lower := CharacterRosterRules.sanitize_name(old_name).to_lower()
	if not old_lower.is_empty() and _name_index.has(old_lower):
		var cur: Variant = _name_index[old_lower]
		if typeof(cur) == TYPE_DICTIONARY and str((cur as Dictionary).get("char_id", "")) == char_id:
			_name_index.erase(old_lower)
			# If another character on the same account still owns old_lower, restore its index entry.
			for s in get_roster(acc_key, false):
				if typeof(s) == TYPE_DICTIONARY:
					var sd: Dictionary = s
					if str(sd.get("id", "")) != char_id and CharacterRosterRules.sanitize_name(str(sd.get("name", ""))).to_lower() == old_lower:
						_name_index[old_lower] = {"account": acc_key, "char_id": str(sd.get("id", "")), "name": str(sd.get("name", ""))}
						break
	_name_index[clean_new.to_lower()] = {"account": acc_key, "char_id": char_id, "name": clean_new}
	_dirty_names = true
	if flush_now and _enabled:
		flush(true)


func request_gm_poll_async() -> void:
	if not _enabled:
		return
	if _bg_gm_task != -1:
		if not WorkerThreadPool.is_task_completed(_bg_gm_task):
			return
		WorkerThreadPool.wait_for_task_completion(_bg_gm_task)
		_bg_gm_task = -1
	# A result nobody read yet holds actions that have no receipt. A new read
	# now would return them a second time.
	_bg_mutex.lock()
	var unread := _bg_gm_ready
	_bg_mutex.unlock()
	if unread:
		return
	var qpath := gm_queue_path
	var rpath := gm_receipts_path
	_bg_gm_task = WorkerThreadPool.add_task(func() -> void:
		var out: Array = _read_pending_gm_actions_from_paths(qpath, rpath)
		_bg_mutex.lock()
		_bg_gm_cache = out
		_bg_gm_ready = true
		_bg_mutex.unlock()
	, false, "ServerStoreGmPoll")


func consume_gm_poll_results() -> Dictionary:
	if _bg_gm_task != -1 and WorkerThreadPool.is_task_completed(_bg_gm_task):
		WorkerThreadPool.wait_for_task_completion(_bg_gm_task)
		_bg_gm_task = -1
	_bg_mutex.lock()
	var ready := _bg_gm_ready
	var rows: Array = _bg_gm_cache if ready else []
	_bg_gm_ready = false
	_bg_gm_cache = []
	_bg_mutex.unlock()
	return {"ready": ready, "rows": rows}


static func _read_pending_gm_actions_from_paths(qpath: String, rpath: String) -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(qpath) != OK or not cfg.has_section("actions"):
		return []
	var rcfg := ConfigFile.new()
	rcfg.load(rpath)
	var out: Array = []
	for aid in cfg.get_section_keys("actions"):
		if rcfg.has_section_key("receipts", aid):
			continue
		var raw: Variant = cfg.get_value("actions", aid, {})
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		if str(d.get("status", "pending")).strip_edges().to_lower() != "pending":
			continue
		if not d.has("action_id"):
			d = d.duplicate(true)
			d["action_id"] = str(aid)
		out.append(d.duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(a.get("created_at", 0))
		var tb := int(b.get("created_at", 0))
		if ta != tb:
			return ta < tb
		return str(a.get("action_id", "")) < str(b.get("action_id", ""))
	)
	return out


## --- Live/offline GM action queue (sidecar writes queue, servers write receipts)
func list_pending_gm_actions() -> Array:
	if not _enabled:
		return []
	return _read_pending_gm_actions_from_paths(gm_queue_path, gm_receipts_path)


func enqueue_gm_action(action: Dictionary) -> Dictionary:
	var checked := AuditRules.validate_gm_action(action)
	if not bool(checked.get("ok", false)):
		return checked
	if not _enabled:
		return checked
	var clean: Dictionary = checked["action"]
	var cfg := ConfigFile.new()
	cfg.load(gm_queue_path)
	cfg.set_value("actions", str(clean["action_id"]), clean)
	cfg.save(gm_queue_path)
	return checked


func get_gm_receipt(action_id: String) -> Dictionary:
	if not _enabled or action_id.is_empty():
		return {}
	var rcfg := ConfigFile.new()
	if rcfg.load(gm_receipts_path) != OK or not rcfg.has_section_key("receipts", action_id):
		return {}
	var v: Variant = rcfg.get_value("receipts", action_id, {})
	return (v as Dictionary).duplicate(true) if typeof(v) == TYPE_DICTIONARY else {}


func complete_gm_action(
	action_id: String,
	status: String,
	applied_port: int,
	now_unix: int,
	result_summary: String,
	result_error: String = "",
	before_summary: Dictionary = {},
	after_summary: Dictionary = {}
) -> void:
	if not _enabled or action_id.is_empty():
		return
	var rcfg := ConfigFile.new()
	rcfg.load(gm_receipts_path)
	var row := {
		"action_id": action_id,
		"status": status,
		"applied_at": maxi(0, now_unix),
		"applied_port": maxi(0, applied_port),
		"result_summary": AuditRules.sanitize_text(result_summary, 200),
		"result_error": AuditRules.sanitize_text(result_error, 160),
	}
	if not before_summary.is_empty():
		row["before"] = before_summary.duplicate(true)
	if not after_summary.is_empty():
		row["after"] = after_summary.duplicate(true)
	rcfg.set_value("receipts", action_id, row)
	rcfg.save(gm_receipts_path)


## --- Offline GM notices delivered on next login -----------------------------
func queue_gm_notice(acc_key: String, char_id: String, notice: Dictionary) -> void:
	if not _enabled or acc_key.is_empty():
		return
	var key := char_id if not char_id.is_empty() else "*"
	var cfg := ConfigFile.new()
	cfg.load(gm_notices_path)
	var raw: Variant = cfg.get_value(acc_key, key, [])
	var list: Array = raw.duplicate(true) if typeof(raw) == TYPE_ARRAY else []
	list.append(notice.duplicate(true))
	while list.size() > 20:
		list.remove_at(0)
	cfg.set_value(acc_key, key, list)
	cfg.save(gm_notices_path)


func pop_gm_notices(acc_key: String, char_id: String) -> Array:
	if not _enabled or acc_key.is_empty():
		return []
	var cfg := ConfigFile.new()
	if cfg.load(gm_notices_path) != OK:
		return []
	var out: Array = []
	var changed := false
	for k in [char_id, "*"]:
		if str(k).is_empty() or not cfg.has_section_key(acc_key, str(k)):
			continue
		var raw: Variant = cfg.get_value(acc_key, str(k), [])
		if typeof(raw) == TYPE_ARRAY:
			for item in (raw as Array):
				if typeof(item) == TYPE_DICTIONARY:
					out.append((item as Dictionary).duplicate(true))
		cfg.erase_section_key(acc_key, str(k))
		changed = true
	if changed:
		cfg.save(gm_notices_path)
	return out


## --- Player bug reports -----------------------------------------------------
func add_bug_report(ticket: Dictionary) -> void:
	if not _enabled:
		return
	var tid := str(ticket.get("ticket_id", "")).strip_edges()
	if tid.is_empty():
		return
	var cfg := _load_cfg_with_backup(bug_reports_path)
	cfg.set_value("tickets", tid, ticket.duplicate(true))
	# Trim oldest tickets if above cap while preserving open tickets first.
	var keys := cfg.get_section_keys("tickets") if cfg.has_section("tickets") else PackedStringArray()
	if keys.size() > BugReportRules.MAX_TICKETS:
		var rows: Array = []
		for k in keys:
			var v: Variant = cfg.get_value("tickets", k, {})
			if typeof(v) == TYPE_DICTIONARY:
				rows.append({"id": str(k), "ts": int((v as Dictionary).get("created_at", 0)), "open": str((v as Dictionary).get("status", "open")) == "open"})
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a["open"]) != bool(b["open"]):
				return not bool(a["open"])
			return int(a["ts"]) < int(b["ts"])
		)
		var to_drop := keys.size() - BugReportRules.MAX_TICKETS
		for i in mini(to_drop, rows.size()):
			cfg.erase_section_key("tickets", str((rows[i] as Dictionary)["id"]))
	_save_cfg_with_backup(bug_reports_path, cfg)


func list_bug_reports() -> Array:
	if not _enabled:
		return []
	var cfg := _load_cfg_with_backup(bug_reports_path)
	if not cfg.has_section("tickets"):
		return []
	var out: Array = []
	for k in cfg.get_section_keys("tickets"):
		var v: Variant = cfg.get_value("tickets", k, {})
		if typeof(v) == TYPE_DICTIONARY:
			out.append((v as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("created_at", 0)) > int(b.get("created_at", 0))
	)
	return out


func save_bug_clip(ticket_id: String, clip_json: String, created_at: int = 0) -> bool:
	if not _enabled:
		return false
	var tid := ticket_id.strip_edges()
	if tid.is_empty():
		return false
	var decoded := BugClipRules.decode_clip_json(clip_json)
	var clean_json := BugClipRules.encode_clip_json(decoded)
	if clean_json.is_empty():
		return false
	var ts := created_at if created_at > 0 else int(Time.get_unix_time_from_system())
	var cfg := _load_cfg_with_backup(bug_clips_path)
	cfg.set_value("clips", tid, {
		"ticket_id": tid,
		"created_at": ts,
		"clip_json": clean_json,
	})
	var keys := cfg.get_section_keys("clips") if cfg.has_section("clips") else PackedStringArray()
	if keys.size() > BugClipRules.MAX_STORED_CLIPS:
		var rows: Array = []
		for k in keys:
			var v: Variant = cfg.get_value("clips", k, {})
			var kts := int((v as Dictionary).get("created_at", 0)) if typeof(v) == TYPE_DICTIONARY else 0
			rows.append({"id": str(k), "ts": kts})
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["ts"]) < int(b["ts"])
		)
		var to_drop := keys.size() - BugClipRules.MAX_STORED_CLIPS
		for i in mini(to_drop, rows.size()):
			cfg.erase_section_key("clips", str((rows[i] as Dictionary)["id"]))
	_save_cfg_with_backup(bug_clips_path, cfg)
	return true


func get_bug_clip(ticket_id: String) -> Dictionary:
	if not _enabled:
		return {}
	var tid := ticket_id.strip_edges()
	if tid.is_empty():
		return {}
	var cfg := _load_cfg_with_backup(bug_clips_path)
	if not cfg.has_section_key("clips", tid):
		return {}
	var v: Variant = cfg.get_value("clips", tid, {})
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return BugClipRules.decode_clip_json(str((v as Dictionary).get("clip_json", "")))


func list_bug_clip_ids() -> Array:
	if not _enabled:
		return []
	var cfg := _load_cfg_with_backup(bug_clips_path)
	if not cfg.has_section("clips"):
		return []
	var out: Array = []
	for k in cfg.get_section_keys("clips"):
		out.append(str(k))
	return out


## --- Onchain +5 Ethereum NFT Mint Grants (consumed by VPS sidecar) ----------
func append_mint_grant(wallet: String, item_key: String, char_id: String, relic_label: String = "Ethereum +5") -> void:
	if not _enabled:
		return
	var w := wallet.strip_edges().to_lower()
	var k := item_key.strip_edges()
	if not AuthTicket.is_valid_wallet(w) or k.is_empty():
		return
	var cfg := _load_cfg_with_backup(mint_grants_path)
	if cfg.has_section_key("grants", k):
		return
	cfg.set_value("grants", k, {
		"wallet": w,
		"item_key": k,
		"character_id": char_id.strip_edges(),
		"relic_label": relic_label.strip_edges(),
		"created_at": int(Time.get_unix_time_from_system()),
		"sent": false,
	})
	_save_cfg_with_backup(mint_grants_path, cfg)


## --- Live Onchain Wallet NFT Snapshots (written atomically by VPS sidecar) --
func read_wallet_nft_snapshot(wallet: String) -> Dictionary:
	if not _enabled:
		return {}
	var w := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(w):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(wallet_nfts_path) != OK or not cfg.has_section_key("wallets", w):
		return {}
	var raw: Variant = cfg.get_value("wallets", w, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var claim := str(d.get("claim", "")).strip_edges()
	var synced_at := maxi(0, int(d.get("synced_at", 0)))
	var minted_keys: Array = []
	var raw_keys: Variant = d.get("minted_keys", [])
	if typeof(raw_keys) == TYPE_ARRAY:
		for item in (raw_keys as Array):
			var s := str(item).strip_edges()
			if not s.is_empty():
				minted_keys.append(s)
	return {
		"wallet": w,
		"claim": claim,
		"synced_at": synced_at,
		"minted_keys": minted_keys,
	}


func request_wallet_nfts_poll_async(wallets: Array) -> void:
	if not _enabled or wallets.is_empty():
		return
	if _bg_nft_task != -1:
		if not WorkerThreadPool.is_task_completed(_bg_nft_task):
			return
		WorkerThreadPool.wait_for_task_completion(_bg_nft_task)
		_bg_nft_task = -1
	_bg_mutex.lock()
	var unread := _bg_nft_ready
	_bg_mutex.unlock()
	if unread:
		return
	var wpath := wallet_nfts_path
	var want: Array[String] = []
	for item in wallets:
		var w := str(item).strip_edges().to_lower()
		if AuthTicket.is_valid_wallet(w) and not want.has(w):
			want.append(w)
	if want.is_empty():
		return
	_bg_nft_task = WorkerThreadPool.add_task(func() -> void:
		var out: Dictionary = {}
		var cfg := ConfigFile.new()
		if cfg.load(wpath) == OK and cfg.has_section("wallets"):
			for w in want:
				if not cfg.has_section_key("wallets", w):
					continue
				var raw: Variant = cfg.get_value("wallets", w, {})
				if typeof(raw) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = raw
				var claim := str(d.get("claim", "")).strip_edges()
				var synced_at := maxi(0, int(d.get("synced_at", 0)))
				var minted_keys: Array = []
				var raw_keys: Variant = d.get("minted_keys", [])
				if typeof(raw_keys) == TYPE_ARRAY:
					for mitem in (raw_keys as Array):
						var s := str(mitem).strip_edges()
						if not s.is_empty():
							minted_keys.append(s)
				out[w] = {
					"wallet": w,
					"claim": claim,
					"synced_at": synced_at,
					"minted_keys": minted_keys,
				}
		_bg_mutex.lock()
		_bg_nft_cache = out
		_bg_nft_ready = true
		_bg_mutex.unlock()
	, false, "ServerStoreNftPoll")


func consume_wallet_nfts_poll() -> Dictionary:
	if _bg_nft_task != -1 and WorkerThreadPool.is_task_completed(_bg_nft_task):
		WorkerThreadPool.wait_for_task_completion(_bg_nft_task)
		_bg_nft_task = -1
	_bg_mutex.lock()
	var ready := _bg_nft_ready
	var snaps: Dictionary = _bg_nft_cache if ready else {}
	_bg_nft_ready = false
	_bg_nft_cache = {}
	_bg_mutex.unlock()
	return {"ready": ready, "snaps": snaps}


func request_wallet_nft_sync(wallet: String, now_unix: int) -> void:
	if not _enabled:
		return
	var w := wallet.strip_edges().to_lower()
	if not AuthTicket.is_valid_wallet(w):
		return
	var cfg := ConfigFile.new()
	cfg.load(wallet_sync_req_path)
	var ts := maxi(1, now_unix)
	cfg.set_value("requests", w, {"requested_at": ts})
	cfg.save(wallet_sync_req_path)
