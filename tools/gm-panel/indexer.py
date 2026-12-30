"""SQLite indexer & systemd journald audit tailer for the LiberEther MMO GM Panel.

Reads Godot ConfigFile saves read-only (server_roster.cfg, server_presence.cfg,
server_auction.cfg, server_economy.cfg, server_bug_reports.cfg, server_gm_receipts.cfg),
records automatic immutable character snapshots whenever character state changes,
and tails systemd journald for LIBER_AUDIT JSON lines.
"""

from __future__ import annotations

import hashlib
import json
import sqlite3
import subprocess
import threading
import time
from pathlib import Path
from typing import Any

from gm_race import tick as gm_race_tick
from godot_cfg import load_cfg, load_cfg_with_backup

AUDIT_PREFIX = "LIBER_AUDIT "
PRESENCE_STALE_SECONDS = 20
SYSTEMD_UNITS = ["liber-mmorpg", "liber-tower@7778", "liber-tower-pvp"]


def canonical_hash(obj: Any) -> str:
    raw = json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:24]


def snapshot_diff(before_slot: dict[str, Any], after_slot: dict[str, Any]) -> list[dict[str, Any]]:
    """Compute a concise list of human-readable field diffs between two character slots."""
    scalar_fields = [
        "name",
        "faction",
        "class",
        "level",
        "exp",
        "gold",
        "eth_shards",
        "safeguards",
        "best_floor",
        "zone_id",
        "guild_id",
        "duel_wins",
        "duel_losses",
    ]
    diffs: list[dict[str, Any]] = []
    for field in scalar_fields:
        a = before_slot.get(field)
        b = after_slot.get(field)
        if a != b:
            diffs.append({"field": field, "before": a, "after": b})
    for complex_field in ("equipment", "inventory", "materials", "potions", "eth_equipped", "eth_spares"):
        a = before_slot.get(complex_field)
        b = after_slot.get(complex_field)
        if a != b:
            diffs.append({"field": complex_field, "before": a, "after": b})
    return diffs


class GmIndexer:
    def __init__(self, userdata_dir: Path, db_path: Path, schema_path: Path | None = None) -> None:
        self.userdata_dir = Path(userdata_dir)
        self.db_path = Path(db_path)
        self.schema_path = schema_path or (Path(__file__).resolve().parent / "schema.sql")
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self._last_econ_ts = 0
        self.server_presence: dict[int, dict[str, Any]] = {}
        self.init_db()

    def connect(self) -> sqlite3.Connection:
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        conn = sqlite3.connect(str(self.db_path), timeout=10.0)
        conn.row_factory = sqlite3.Row
        return conn

    def init_db(self) -> None:
        sql = self.schema_path.read_text(encoding="utf-8")
        with self._lock:
            conn = self.connect()
            try:
                conn.executescript(sql)
                cols = {row["name"] for row in conn.execute("PRAGMA table_info(bug_tickets)").fetchall()}
                if "screenshot_b64" not in cols:
                    conn.execute("ALTER TABLE bug_tickets ADD COLUMN screenshot_b64 TEXT NOT NULL DEFAULT ''")
                if "video_json" not in cols:
                    conn.execute("ALTER TABLE bug_tickets ADD COLUMN video_json TEXT NOT NULL DEFAULT ''")
                if "video_frames" not in cols:
                    conn.execute("ALTER TABLE bug_tickets ADD COLUMN video_frames INTEGER NOT NULL DEFAULT 0")
                if "video_fps" not in cols:
                    conn.execute("ALTER TABLE bug_tickets ADD COLUMN video_fps INTEGER NOT NULL DEFAULT 0")
                conn.commit()
            finally:
                conn.close()

    def ingest_audit_line(self, line: str) -> bool:
        idx = line.find(AUDIT_PREFIX)
        if idx < 0:
            return False
        payload_str = line[idx + len(AUDIT_PREFIX) :].strip()
        if not payload_str:
            return False
        try:
            ev = json.loads(payload_str)
        except json.JSONDecodeError:
            return False
        if not isinstance(ev, dict):
            return False
        ts = int(ev.get("ts", int(time.time())))
        port = int(ev.get("port", 0))
        acc_key = str(ev.get("account_key", ""))
        char_id = str(ev.get("char_id", ""))
        char_name = str(ev.get("char_name", ""))
        kind = str(ev.get("kind", "char_lifecycle"))
        reason = str(ev.get("reason", ""))
        delta_json = json.dumps(ev.get("delta", {}), sort_keys=True, ensure_ascii=False)
        after_json = json.dumps(ev.get("after", {}), sort_keys=True, ensure_ascii=False)
        dedupe = hashlib.sha256(
            f"{ts}|{port}|{acc_key}|{char_id}|{kind}|{reason}|{delta_json}|{after_json}".encode("utf-8")
        ).hexdigest()
        with self._lock:
            conn = self.connect()
            try:
                cur = conn.execute(
                    """
                    INSERT OR IGNORE INTO audit_events
                    (ts, port, account_key, char_id, char_name, kind, reason, delta_json, after_json, dedupe_key)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (ts, port, acc_key, char_id, char_name, kind, reason, delta_json, after_json, dedupe),
                )
                conn.commit()
                return cur.rowcount > 0
            finally:
                conn.close()

    def scan_once(self, now_unix: int | None = None) -> dict[str, int]:
        now = int(time.time()) if now_unix is None else int(now_unix)
        roster_cfg = load_cfg_with_backup(self.userdata_dir / "server_roster.cfg")
        presence_cfg: dict[str, dict[str, Any]] = {}
        for hb_path in sorted(self.userdata_dir.glob("server_heartbeat_*.cfg")):
            presence_cfg.update(load_cfg(hb_path))
        if not presence_cfg:
            presence_cfg.update(load_cfg(self.userdata_dir / "server_heartbeat.cfg"))
        if not presence_cfg:
            presence_cfg.update(load_cfg(self.userdata_dir / "server_presence.cfg"))
        auction_cfg = load_cfg_with_backup(self.userdata_dir / "server_auction.cfg")
        econ_cfg = load_cfg_with_backup(self.userdata_dir / "server_economy.cfg")
        bugs_cfg = load_cfg_with_backup(self.userdata_dir / "server_bug_reports.cfg")
        clips_cfg = load_cfg_with_backup(self.userdata_dir / "server_bug_clips.cfg")
        queue_cfg = load_cfg(self.userdata_dir / "server_gm_queue.cfg")
        receipts_cfg = load_cfg(self.userdata_dir / "server_gm_receipts.cfg")

        # Parse active online presence across 7777 / 7778 / 7779.
        online_map: dict[tuple[str, str], tuple[int, str]] = {}
        port_status: dict[int, dict[str, Any]] = {}
        for sec, kv in presence_cfg.items():
            port = int(kv.get("port", 0))
            updated = int(kv.get("updated_at", 0))
            online = kv.get("online", {})
            fresh = updated > 0 and (now - updated) <= PRESENCE_STALE_SECONDS
            if port > 0:
                port_status[port] = {
                    "port": port,
                    "updated_at": updated,
                    "alive": fresh,
                    "online_count": len(online) if (fresh and isinstance(online, dict)) else 0,
                }
            if fresh and isinstance(online, dict):
                for _key, entry in online.items():
                    if not isinstance(entry, dict):
                        continue
                    ak = str(entry.get("account_key", ""))
                    cid = str(entry.get("char_id", ""))
                    if ak and cid:
                        online_map[(ak, cid)] = (port, str(entry.get("zone_id", "")))
        self.server_presence = port_status

        stats = {"accounts": 0, "characters": 0, "snapshots_added": 0, "bugs_added": 0, "clips_synced": 0, "receipts_synced": 0}

        with self._lock:
            conn = self.connect()
            try:
                existing_hashes: dict[tuple[str, str], str] = {}
                for row in conn.execute("SELECT account_key, char_id, state_hash FROM characters"):
                    existing_hashes[(row["account_key"], row["char_id"])] = row["state_hash"]

                seen_chars: set[tuple[str, str]] = set()
                total_gold = 0
                total_accounts = 0
                total_characters = 0

                for acc_key, kv in roster_cfg.items():
                    slots = kv.get("slots", [])
                    if not isinstance(slots, list):
                        continue
                    total_accounts += 1
                    acc_gold = 0
                    acc_max_lvl = 1
                    acc_count = 0
                    for slot in slots:
                        if not isinstance(slot, dict):
                            continue
                        cid = str(slot.get("id", "")).strip()
                        if not cid:
                            continue
                        acc_count += 1
                        total_characters += 1
                        seen_chars.add((acc_key, cid))
                        name = str(slot.get("name", "Hero"))
                        faction = str(slot.get("faction", "aethor"))
                        cls = str(slot.get("class", "paladin"))
                        level = int(slot.get("level", slot.get("tower_level", 1)))
                        exp = int(slot.get("exp", slot.get("tower_exp", 0)))
                        gold = int(slot.get("gold", 0))
                        eth_shards = int(slot.get("eth_shards", 0))
                        safeguards = int(slot.get("safeguards", 0))
                        best_floor = int(slot.get("best_floor", 0))
                        zone_id = str(slot.get("zone_id", "castle"))
                        guild_id = str(slot.get("guild_id", ""))
                        duel_wins = int(slot.get("duel_wins", 0))
                        duel_losses = int(slot.get("duel_losses", 0))
                        created_at = int(slot.get("created_at", 0))
                        acc_gold += gold
                        total_gold += gold
                        acc_max_lvl = max(acc_max_lvl, level)

                        online_port, online_zone = online_map.get((acc_key, cid), (0, ""))
                        shash = canonical_hash(slot)
                        slot_json = json.dumps(slot, sort_keys=True, ensure_ascii=False)

                        conn.execute(
                            """
                            INSERT INTO characters (
                                account_key, char_id, name, faction, class_code,
                                level, exp, gold, eth_shards, safeguards, best_floor,
                                zone_id, guild_id, duel_wins, duel_losses, created_at,
                                online_port, online_zone, state_hash, slot_json, updated_ts
                            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                            ON CONFLICT(account_key, char_id) DO UPDATE SET
                                name=excluded.name,
                                faction=excluded.faction,
                                class_code=excluded.class_code,
                                level=excluded.level,
                                exp=excluded.exp,
                                gold=excluded.gold,
                                eth_shards=excluded.eth_shards,
                                safeguards=excluded.safeguards,
                                best_floor=excluded.best_floor,
                                zone_id=excluded.zone_id,
                                guild_id=excluded.guild_id,
                                duel_wins=excluded.duel_wins,
                                duel_losses=excluded.duel_losses,
                                created_at=excluded.created_at,
                                online_port=excluded.online_port,
                                online_zone=excluded.online_zone,
                                state_hash=excluded.state_hash,
                                slot_json=excluded.slot_json,
                                updated_ts=excluded.updated_ts
                            """,
                            (
                                acc_key, cid, name, faction, cls,
                                level, exp, gold, eth_shards, safeguards, best_floor,
                                zone_id, guild_id, duel_wins, duel_losses, created_at,
                                online_port, online_zone, shash, slot_json, now,
                            ),
                        )
                        if existing_hashes.get((acc_key, cid)) != shash:
                            conn.execute(
                                """
                                INSERT INTO character_snapshots (
                                    account_key, char_id, char_name, ts, state_hash,
                                    level, exp, gold, eth_shards, safeguards, slot_json
                                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                                """,
                                (acc_key, cid, name, now, shash, level, exp, gold, eth_shards, safeguards, slot_json),
                            )
                            stats["snapshots_added"] += 1

                    conn.execute(
                        """
                        INSERT INTO accounts (account_key, first_seen_ts, last_seen_ts, character_count, total_gold, max_level)
                        VALUES (?, ?, ?, ?, ?, ?)
                        ON CONFLICT(account_key) DO UPDATE SET
                            last_seen_ts=excluded.last_seen_ts,
                            character_count=excluded.character_count,
                            total_gold=excluded.total_gold,
                            max_level=excluded.max_level
                        """,
                        (acc_key, now, now, acc_count, acc_gold, acc_max_lvl),
                    )

                # Remove deleted characters if roster_cfg was non-empty.
                if roster_cfg:
                    for key in list(existing_hashes.keys()):
                        if key not in seen_chars:
                            conn.execute("DELETE FROM characters WHERE account_key=? AND char_id=?", key)

                stats["accounts"] = total_accounts
                stats["characters"] = total_characters

                # Sync Auction House listings & mailboxes.
                au_state = auction_cfg.get("auction", {}).get("state", {})
                if isinstance(au_state, dict):
                    conn.execute("DELETE FROM auction_listings")
                    listings = au_state.get("listings", {})
                    if isinstance(listings, dict):
                        for lid, row in listings.items():
                            if not isinstance(row, dict):
                                continue
                            conn.execute(
                                """
                                INSERT OR REPLACE INTO auction_listings (
                                    listing_id, seller_key, seller_name, item_kind, item_name,
                                    price_gold, expires_at, raw_json, updated_ts
                                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                                """,
                                (
                                    str(lid),
                                    str(row.get("seller_key", row.get("seller", ""))),
                                    str(row.get("seller_name", "")),
                                    str(row.get("kind", row.get("item_kind", ""))),
                                    str(row.get("label", row.get("item_name", ""))),
                                    int(row.get("price", row.get("price_gold", 0))),
                                    int(row.get("expires_at", 0)),
                                    json.dumps(row, sort_keys=True, ensure_ascii=False),
                                    now,
                                ),
                            )
                    conn.execute("DELETE FROM auction_mailboxes")
                    mailboxes = au_state.get("mailboxes", {})
                    if isinstance(mailboxes, dict):
                        for mk, entries in mailboxes.items():
                            el = entries if isinstance(entries, list) else []
                            conn.execute(
                                """
                                INSERT OR REPLACE INTO auction_mailboxes (account_key, entry_count, entries_json, updated_ts)
                                VALUES (?, ?, ?, ?)
                                """,
                                (str(mk), len(el), json.dumps(el, sort_keys=True, ensure_ascii=False), now),
                            )

                # Economy snapshot (record at most once every 60 s or on first scan).
                econ_sec = econ_cfg.get("economy", {})
                castle_box = int(econ_sec.get("castle_box", 0)) if isinstance(econ_sec, dict) else 0
                staker_pool = int(econ_sec.get("sleth_staker_pool", 0)) if isinstance(econ_sec, dict) else 0
                if self._last_econ_ts == 0 or (now - self._last_econ_ts) >= 60:
                    conn.execute(
                        """
                        INSERT INTO economy_snapshots (
                            ts, castle_box, sleth_staker_pool, total_gold,
                            total_accounts, total_characters, online_count
                        ) VALUES (?, ?, ?, ?, ?, ?, ?)
                        """,
                        (now, castle_box, staker_pool, total_gold, total_accounts, total_characters, len(online_map)),
                    )
                    self._last_econ_ts = now

                # Sync Bug Reports & short video clips (never overwrite GM status/resolution_note once present).
                clips_raw = clips_cfg.get("clips", {})
                clip_by_tid: dict[str, tuple[str, int, int]] = {}
                if isinstance(clips_raw, dict):
                    for ctid, cval in clips_raw.items():
                        cjson = ""
                        if isinstance(cval, dict):
                            cjson = str(cval.get("clip_json", "")).strip()
                            ctid = str(cval.get("ticket_id", ctid)).strip()
                        elif isinstance(cval, str):
                            cjson = cval.strip()
                        if not ctid or not cjson:
                            continue
                        try:
                            parsed_clip = json.loads(cjson)
                        except Exception:
                            continue
                        if isinstance(parsed_clip, dict) and isinstance(parsed_clip.get("frames"), list) and parsed_clip["frames"]:
                            cfps = max(1, min(10, int(parsed_clip.get("fps", 4))))
                            cframes = len(parsed_clip["frames"])
                            clip_by_tid[ctid] = (cjson, cframes, cfps)

                tickets = bugs_cfg.get("tickets", {})
                if isinstance(tickets, dict):
                    for tid, t in tickets.items():
                        if not isinstance(t, dict):
                            continue
                        ticket_id = str(t.get("ticket_id", tid))
                        shot_b64 = str(t.get("screenshot_b64", "")).strip()
                        cjson, cframes, cfps = clip_by_tid.get(
                            ticket_id,
                            ("", int(t.get("video_frames", 0)), int(t.get("video_fps", 0))),
                        )
                        cur = conn.execute(
                            """
                            INSERT OR IGNORE INTO bug_tickets (
                                ticket_id, status, created_at, updated_at,
                                account_key, char_id, char_name, category,
                                title, body, snapshot_json, screenshot_b64,
                                video_json, video_frames, video_fps,
                                resolution_note, resolved_by
                            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                            """,
                            (
                                ticket_id,
                                str(t.get("status", "open")),
                                int(t.get("created_at", now)),
                                int(t.get("updated_at", now)),
                                str(t.get("account_key", "")),
                                str(t.get("char_id", "")),
                                str(t.get("char_name", "")),
                                str(t.get("category", "ui_other")),
                                str(t.get("title", "")),
                                str(t.get("body", "")),
                                json.dumps(t.get("snapshot", {}), sort_keys=True, ensure_ascii=False),
                                shot_b64,
                                cjson,
                                cframes,
                                cfps,
                                str(t.get("resolution_note", "")),
                                str(t.get("resolved_by", "")),
                            ),
                        )
                        if cur.rowcount > 0:
                            stats["bugs_added"] += 1
                            if cjson:
                                stats["clips_synced"] += 1
                        else:
                            if shot_b64:
                                conn.execute(
                                    "UPDATE bug_tickets SET screenshot_b64=? WHERE ticket_id=? AND screenshot_b64=''",
                                    (shot_b64, ticket_id),
                                )
                            if cjson:
                                ucur = conn.execute(
                                    "UPDATE bug_tickets SET video_json=?, video_frames=?, video_fps=? WHERE ticket_id=? AND video_json=''",
                                    (cjson, cframes, cfps, ticket_id),
                                )
                                if ucur.rowcount > 0:
                                    stats["clips_synced"] += 1
                # Also backfill clips whose tickets were indexed on an earlier scan.
                for ctid, (cjson, cframes, cfps) in clip_by_tid.items():
                    ucur = conn.execute(
                        "UPDATE bug_tickets SET video_json=?, video_frames=?, video_fps=? WHERE ticket_id=? AND video_json=''",
                        (cjson, cframes, cfps, ctid),
                    )
                    if ucur.rowcount > 0:
                        stats["clips_synced"] += 1

                # Sync queued GM actions + Godot server receipts.
                actions_sec = queue_cfg.get("actions", {})
                if isinstance(actions_sec, dict):
                    for aid, act in actions_sec.items():
                        if not isinstance(act, dict):
                            continue
                        conn.execute(
                            """
                            INSERT OR IGNORE INTO gm_actions (
                                action_id, created_at, account_key, char_id, char_name,
                                type, reason, gm_actor, params_json, status
                            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                            """,
                            (
                                str(act.get("action_id", aid)),
                                int(act.get("created_at", now)),
                                str(act.get("account_key", "")),
                                str(act.get("char_id", "")),
                                str(act.get("char_name", "")),
                                str(act.get("type", "")),
                                str(act.get("reason", "")),
                                str(act.get("gm_actor", "gm")),
                                json.dumps(act.get("params", {}), sort_keys=True, ensure_ascii=False),
                                str(act.get("status", "pending")),
                            ),
                        )

                receipts_sec = receipts_cfg.get("receipts", {})
                if isinstance(receipts_sec, dict):
                    for aid, rec in receipts_sec.items():
                        if not isinstance(rec, dict):
                            continue
                        cur = conn.execute(
                            """
                            UPDATE gm_actions SET
                                status = ?,
                                applied_at = ?,
                                applied_port = ?,
                                result_summary = ?,
                                result_error = ?,
                                before_json = ?,
                                after_json = ?
                            WHERE action_id = ? AND status = 'pending'
                            """,
                            (
                                str(rec.get("status", "applied")),
                                int(rec.get("applied_at", now)),
                                int(rec.get("applied_port", 0)),
                                str(rec.get("result_summary", "")),
                                str(rec.get("result_error", "")),
                                json.dumps(rec.get("before", {}), sort_keys=True, ensure_ascii=False),
                                json.dumps(rec.get("after", {}), sort_keys=True, ensure_ascii=False),
                                str(rec.get("action_id", aid)),
                            ),
                        )
                        if cur.rowcount > 0:
                            stats["receipts_synced"] += 1

                gm_race_tick(conn, now)
                conn.commit()
            finally:
                conn.close()
        return stats

    def start_background(self, poll_seconds: float = 5.0, tail_journal: bool = True) -> None:
        self._stop.clear()
        t_poll = threading.Thread(target=self._poll_loop, args=(poll_seconds,), daemon=True, name="gm-indexer-poll")
        t_poll.start()
        if tail_journal:
            t_log = threading.Thread(target=self._journal_loop, daemon=True, name="gm-indexer-journal")
            t_log.start()

    def stop_background(self) -> None:
        self._stop.set()

    def _poll_loop(self, poll_seconds: float) -> None:
        while not self._stop.is_set():
            try:
                self.scan_once()
            except Exception as exc:
                print(f"[gm-indexer] scan error: {exc}", flush=True)
            self._stop.wait(poll_seconds)

    def _journal_loop(self) -> None:
        cmd = ["journalctl", "-o", "cat", "-f", "--since", "24 hours ago"]
        for unit in SYSTEMD_UNITS:
            cmd.extend(["-u", unit])
        while not self._stop.is_set():
            try:
                proc = subprocess.Popen(
                    cmd,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                )
                assert proc.stdout is not None
                for line in proc.stdout:
                    if self._stop.is_set():
                        break
                    if AUDIT_PREFIX in line:
                        self.ingest_audit_line(line)
                proc.terminate()
            except FileNotFoundError:
                return
            except Exception as exc:
                print(f"[gm-indexer] journal tail error: {exc}", flush=True)
                self._stop.wait(5.0)
