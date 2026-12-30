PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
PRAGMA busy_timeout = 5000;

CREATE TABLE IF NOT EXISTS accounts (
    account_key TEXT PRIMARY KEY,
    first_seen_ts INTEGER NOT NULL,
    last_seen_ts INTEGER NOT NULL,
    character_count INTEGER NOT NULL DEFAULT 0,
    total_gold INTEGER NOT NULL DEFAULT 0,
    max_level INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS characters (
    account_key TEXT NOT NULL,
    char_id TEXT NOT NULL,
    name TEXT NOT NULL,
    faction TEXT NOT NULL DEFAULT 'aethor',
    class_code TEXT NOT NULL DEFAULT 'paladin',
    level INTEGER NOT NULL DEFAULT 1,
    exp INTEGER NOT NULL DEFAULT 0,
    gold INTEGER NOT NULL DEFAULT 0,
    eth_shards INTEGER NOT NULL DEFAULT 0,
    safeguards INTEGER NOT NULL DEFAULT 0,
    best_floor INTEGER NOT NULL DEFAULT 0,
    zone_id TEXT NOT NULL DEFAULT 'castle',
    guild_id TEXT NOT NULL DEFAULT '',
    duel_wins INTEGER NOT NULL DEFAULT 0,
    duel_losses INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL DEFAULT 0,
    online_port INTEGER NOT NULL DEFAULT 0,
    online_zone TEXT NOT NULL DEFAULT '',
    state_hash TEXT NOT NULL DEFAULT '',
    slot_json TEXT NOT NULL,
    updated_ts INTEGER NOT NULL,
    PRIMARY KEY (account_key, char_id)
);

CREATE INDEX IF NOT EXISTS idx_characters_name ON characters (lower(name));
CREATE INDEX IF NOT EXISTS idx_characters_level ON characters (level DESC);
CREATE INDEX IF NOT EXISTS idx_characters_online ON characters (online_port);

CREATE TABLE IF NOT EXISTS character_snapshots (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    account_key TEXT NOT NULL,
    char_id TEXT NOT NULL,
    char_name TEXT NOT NULL,
    ts INTEGER NOT NULL,
    state_hash TEXT NOT NULL,
    level INTEGER NOT NULL,
    exp INTEGER NOT NULL DEFAULT 0,
    gold INTEGER NOT NULL DEFAULT 0,
    eth_shards INTEGER NOT NULL DEFAULT 0,
    safeguards INTEGER NOT NULL DEFAULT 0,
    slot_json TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_snapshots_char ON character_snapshots (account_key, char_id, ts DESC);

CREATE TABLE IF NOT EXISTS audit_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ts INTEGER NOT NULL,
    port INTEGER NOT NULL DEFAULT 0,
    account_key TEXT NOT NULL DEFAULT '',
    char_id TEXT NOT NULL DEFAULT '',
    char_name TEXT NOT NULL DEFAULT '',
    kind TEXT NOT NULL,
    reason TEXT NOT NULL DEFAULT '',
    delta_json TEXT NOT NULL DEFAULT '{}',
    after_json TEXT NOT NULL DEFAULT '{}',
    dedupe_key TEXT NOT NULL UNIQUE
);

CREATE INDEX IF NOT EXISTS idx_audit_ts ON audit_events (ts DESC);
CREATE INDEX IF NOT EXISTS idx_audit_char ON audit_events (account_key, char_id, ts DESC);
CREATE INDEX IF NOT EXISTS idx_audit_kind ON audit_events (kind, ts DESC);

CREATE TABLE IF NOT EXISTS auction_listings (
    listing_id TEXT PRIMARY KEY,
    seller_key TEXT NOT NULL DEFAULT '',
    seller_name TEXT NOT NULL DEFAULT '',
    item_kind TEXT NOT NULL DEFAULT '',
    item_name TEXT NOT NULL DEFAULT '',
    price_gold INTEGER NOT NULL DEFAULT 0,
    expires_at INTEGER NOT NULL DEFAULT 0,
    raw_json TEXT NOT NULL,
    updated_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS auction_mailboxes (
    account_key TEXT PRIMARY KEY,
    entry_count INTEGER NOT NULL DEFAULT 0,
    entries_json TEXT NOT NULL,
    updated_ts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS economy_snapshots (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ts INTEGER NOT NULL,
    castle_box INTEGER NOT NULL DEFAULT 0,
    sleth_staker_pool INTEGER NOT NULL DEFAULT 0,
    total_gold INTEGER NOT NULL DEFAULT 0,
    total_accounts INTEGER NOT NULL DEFAULT 0,
    total_characters INTEGER NOT NULL DEFAULT 0,
    online_count INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS idx_economy_ts ON economy_snapshots (ts DESC);

CREATE TABLE IF NOT EXISTS bug_tickets (
    ticket_id TEXT PRIMARY KEY,
    status TEXT NOT NULL DEFAULT 'open',
    created_at INTEGER NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL DEFAULT 0,
    account_key TEXT NOT NULL DEFAULT '',
    char_id TEXT NOT NULL DEFAULT '',
    char_name TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT 'ui_other',
    title TEXT NOT NULL DEFAULT '',
    body TEXT NOT NULL DEFAULT '',
    snapshot_json TEXT NOT NULL DEFAULT '{}',
    screenshot_b64 TEXT NOT NULL DEFAULT '',
    video_json TEXT NOT NULL DEFAULT '',
    video_frames INTEGER NOT NULL DEFAULT 0,
    video_fps INTEGER NOT NULL DEFAULT 0,
    resolution_note TEXT NOT NULL DEFAULT '',
    resolved_by TEXT NOT NULL DEFAULT ''
);

CREATE INDEX IF NOT EXISTS idx_bugs_status ON bug_tickets (status, created_at DESC);

CREATE TABLE IF NOT EXISTS gm_actions (
    action_id TEXT PRIMARY KEY,
    created_at INTEGER NOT NULL,
    account_key TEXT NOT NULL,
    char_id TEXT NOT NULL,
    char_name TEXT NOT NULL DEFAULT '',
    type TEXT NOT NULL,
    reason TEXT NOT NULL,
    gm_actor TEXT NOT NULL DEFAULT 'gm',
    params_json TEXT NOT NULL DEFAULT '{}',
    status TEXT NOT NULL DEFAULT 'pending',
    applied_at INTEGER NOT NULL DEFAULT 0,
    applied_port INTEGER NOT NULL DEFAULT 0,
    result_summary TEXT NOT NULL DEFAULT '',
    result_error TEXT NOT NULL DEFAULT '',
    before_json TEXT NOT NULL DEFAULT '{}',
    after_json TEXT NOT NULL DEFAULT '{}'
);

CREATE INDEX IF NOT EXISTS idx_gm_actions_created ON gm_actions (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_gm_actions_char ON gm_actions (account_key, char_id, created_at DESC);

CREATE TABLE IF NOT EXISTS gm_race_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS gm_race_baselines (
    account_key TEXT NOT NULL,
    char_id TEXT NOT NULL,
    name TEXT NOT NULL,
    faction TEXT NOT NULL,
    class_code TEXT NOT NULL,
    level INTEGER NOT NULL,
    gold INTEGER NOT NULL,
    best_floor INTEGER NOT NULL,
    quests INTEGER NOT NULL,
    peak_gold INTEGER NOT NULL,
    created_after_start INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (account_key, char_id)
);
