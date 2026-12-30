"""GM tester race: 7-day wait, 100-day season, snapshot deltas, top-3 lottery.

Public payloads never include account keys, wallets, or save blobs.
"""

from __future__ import annotations

import hashlib
import json
import os
import sqlite3
from datetime import datetime, timezone
from typing import Any

# Pinned UTC instants. Keep in sync with liber-mmo-portal constants and
# scripts/gm_race_rules.gd.
GM_RACE_STARTS_AT = os.environ.get("LIBER_GM_RACE_STARTS_AT", "2027-01-06T17:00:00Z")
GM_RACE_ENDS_AT = os.environ.get("LIBER_GM_RACE_ENDS_AT", "2027-04-16T17:00:00Z")

WEIGHT_LEVEL = 100
WEIGHT_QUEST = 15
WEIGHT_FLOOR = 8
GOLD_PER_POINT = 50
WEIGHT_BUG = 25

NATION_NAME = {"drakhar": "Rocket", "aethor": "Arbone", "uni": "Uni"}
CLASS_NAME = {
    "paladin": "Paladin",
    "warrior": "Warrior",
    "assassin": "Assassin",
    "archer": "Archer",
    "white_mage": "White Mage",
    "black_mage": "Black Mage",
}

GM_LEVEL_KINDS = {"level_change", "set_level_exp"}
GM_GOLD_KINDS = {"gold_change", "adjust_gold"}
GM_FLOOR_KINDS = {"set_best_floor"}


def parse_iso_unix(value: str) -> int:
    raw = value.strip()
    if raw.endswith("Z"):
        raw = raw[:-1] + "+00:00"
    return int(datetime.fromisoformat(raw).timestamp())


START_UNIX = parse_iso_unix(GM_RACE_STARTS_AT)
END_UNIX = parse_iso_unix(GM_RACE_ENDS_AT)


def iso_utc(ts: int) -> str:
    return datetime.fromtimestamp(int(ts), timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def phase_at(now: int) -> str:
    if now < START_UNIX:
        return "wait"
    if now < END_UNIX:
        return "season"
    return "result"


def season_day(now: int) -> int:
    if now < START_UNIX:
        return 0
    if now >= END_UNIX:
        return 100
    return min(100, ((now - START_UNIX) // 86400) + 1)


def count_quests(slot: dict[str, Any]) -> int:
    total = 0
    quests = slot.get("quests", {})
    if isinstance(quests, dict):
        for row in quests.values():
            if isinstance(row, dict) and bool(row.get("claimed", False)):
                total += 1
    npc = slot.get("npc_quests", {})
    if isinstance(npc, dict):
        for row in npc.values():
            if not isinstance(row, dict):
                continue
            comps = int(row.get("completions", 0) or 0)
            if comps > 0:
                total += comps
            elif str(row.get("status", "")) == "completed":
                total += 1
    return total


def _meta(conn: sqlite3.Connection, key: str, default: str = "") -> str:
    row = conn.execute("SELECT value FROM gm_race_meta WHERE key=?", (key,)).fetchone()
    if row is None:
        return default
    return str(row["value"] if isinstance(row, sqlite3.Row) else row[0])


def _set_meta(conn: sqlite3.Connection, key: str, value: str) -> None:
    conn.execute(
        "INSERT INTO gm_race_meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        (key, value),
    )


def ensure_schema(conn: sqlite3.Connection) -> None:
    conn.executescript(
        """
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
        """
    )


def snapshot_baselines(conn: sqlite3.Connection, now: int) -> int:
    if _meta(conn, "snapshot_taken") == "1":
        return 0
    if now < START_UNIX:
        return 0
    added = 0
    for row in conn.execute(
        "SELECT account_key, char_id, name, faction, class_code, level, gold, best_floor, slot_json FROM characters"
    ):
        slot = json.loads(row["slot_json"] or "{}")
        quests = count_quests(slot if isinstance(slot, dict) else {})
        conn.execute(
            """
            INSERT OR IGNORE INTO gm_race_baselines (
                account_key, char_id, name, faction, class_code,
                level, gold, best_floor, quests, peak_gold, created_after_start
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)
            """,
            (
                row["account_key"],
                row["char_id"],
                row["name"],
                row["faction"],
                row["class_code"],
                int(row["level"]),
                int(row["gold"]),
                int(row["best_floor"]),
                quests,
                int(row["gold"]),
            ),
        )
        added += 1
    _set_meta(conn, "snapshot_taken", "1")
    _set_meta(conn, "snapshot_ts", str(now))
    return added


def touch_peak_gold(conn: sqlite3.Connection) -> None:
    if _meta(conn, "snapshot_taken") != "1":
        return
    for row in conn.execute("SELECT account_key, char_id, name, faction, class_code, gold, level, best_floor, slot_json FROM characters"):
        existing = conn.execute(
            "SELECT peak_gold FROM gm_race_baselines WHERE account_key=? AND char_id=?",
            (row["account_key"], row["char_id"]),
        ).fetchone()
        gold = int(row["gold"])
        if existing is None:
            slot = json.loads(row["slot_json"] or "{}")
            conn.execute(
                """
                INSERT INTO gm_race_baselines (
                    account_key, char_id, name, faction, class_code,
                    level, gold, best_floor, quests, peak_gold, created_after_start
                ) VALUES (?, ?, ?, ?, ?, 1, 0, 0, 0, ?, 1)
                """,
                (
                    row["account_key"],
                    row["char_id"],
                    row["name"],
                    row["faction"],
                    row["class_code"],
                    gold,
                ),
            )
        elif gold > int(existing["peak_gold"]):
            conn.execute(
                "UPDATE gm_race_baselines SET peak_gold=?, name=?, faction=?, class_code=? WHERE account_key=? AND char_id=?",
                (gold, row["name"], row["faction"], row["class_code"], row["account_key"], row["char_id"]),
            )


def _gm_adjustments(conn: sqlite3.Connection, account_key: str, char_id: str) -> dict[str, int]:
    level = 0
    gold = 0
    floor = 0
    rows = conn.execute(
        """
        SELECT kind, reason, delta_json FROM audit_events
        WHERE account_key=? AND char_id=? AND ts>=? AND ts<=?
        """,
        (account_key, char_id, START_UNIX, END_UNIX),
    )
    for row in rows:
        reason = str(row["reason"] or "").lower()
        kind = str(row["kind"] or "")
        if reason != "gm" and not reason.startswith("gm"):
            continue
        try:
            delta = json.loads(row["delta_json"] or "{}")
        except json.JSONDecodeError:
            delta = {}
        if not isinstance(delta, dict):
            delta = {}
        if kind in GM_LEVEL_KINDS or "from_level" in delta:
            level += max(0, int(delta.get("to_level", 0)) - int(delta.get("from_level", 0)))
        if kind in GM_GOLD_KINDS or "gold" in delta or "amount" in delta:
            if "amount" in delta:
                gold += max(0, int(delta.get("amount", 0)))
            elif "to_gold" in delta:
                gold += max(0, int(delta.get("to_gold", 0)) - int(delta.get("from_gold", 0)))
        if kind in GM_FLOOR_KINDS:
            floor += max(0, int(delta.get("to_floor", delta.get("best_floor", 0))) - int(delta.get("from_floor", 0)))
    for row in conn.execute(
        """
        SELECT type, params_json, status FROM gm_actions
        WHERE account_key=? AND char_id=? AND created_at>=? AND created_at<=? AND status='applied'
        """,
        (account_key, char_id, START_UNIX, END_UNIX),
    ):
        try:
            params = json.loads(row["params_json"] or "{}")
        except json.JSONDecodeError:
            params = {}
        if not isinstance(params, dict):
            continue
        action = str(row["type"])
        if action == "adjust_gold":
            gold += max(0, int(params.get("amount", params.get("gold", 0)) or 0))
        elif action == "set_best_floor":
            floor += max(0, int(params.get("best_floor", params.get("floor", 0)) or 0))
    return {"level": level, "gold": gold, "floor": floor}


def _bug_count(conn: sqlite3.Connection, account_key: str) -> int:
    row = conn.execute(
        """
        SELECT COUNT(*) AS n FROM bug_tickets
        WHERE account_key=? AND created_at>=? AND created_at<=? AND status != 'wontfix'
        """,
        (account_key, START_UNIX, END_UNIX),
    ).fetchone()
    return int(row["n"] if row is not None else 0)


def score_character(conn: sqlite3.Connection, row: sqlite3.Row) -> dict[str, Any]:
    slot = json.loads(row["slot_json"] or "{}")
    if not isinstance(slot, dict):
        slot = {}
    base = conn.execute(
        "SELECT * FROM gm_race_baselines WHERE account_key=? AND char_id=?",
        (row["account_key"], row["char_id"]),
    ).fetchone()
    if base is None:
        base_level, base_gold, base_floor, base_quests, peak = 1, 0, 0, 0, int(row["gold"])
    else:
        base_level = int(base["level"])
        base_gold = int(base["gold"])
        base_floor = int(base["best_floor"])
        base_quests = int(base["quests"])
        peak = max(int(base["peak_gold"]), int(row["gold"]))
    grants = _gm_adjustments(conn, row["account_key"], row["char_id"])
    level_delta = max(0, int(row["level"]) - base_level - grants["level"])
    quests_delta = max(0, count_quests(slot) - base_quests)
    floor_delta = max(0, int(row["best_floor"]) - base_floor - grants["floor"])
    gold_delta = max(0, peak - base_gold - grants["gold"])
    bugs = _bug_count(conn, row["account_key"])
    score = (
        level_delta * WEIGHT_LEVEL
        + quests_delta * WEIGHT_QUEST
        + floor_delta * WEIGHT_FLOOR
        + (gold_delta // GOLD_PER_POINT)
        + bugs * WEIGHT_BUG
    )
    faction = str(row["faction"])
    class_code = str(row["class_code"])
    return {
        "account_key": row["account_key"],
        "char_id": row["char_id"],
        "name": str(row["name"]),
        "nation": NATION_NAME.get(faction, faction),
        "class_name": CLASS_NAME.get(class_code, class_code),
        "score": int(score),
        "level_delta": int(level_delta),
        "quests_delta": int(quests_delta),
        "gold_delta": int(gold_delta),
        "floor_delta": int(floor_delta),
        "bugs": int(bugs),
    }


def public_row(rank: int, scored: dict[str, Any]) -> dict[str, Any]:
    return {
        "rank": rank,
        "name": scored["name"],
        "nation": scored["nation"],
        "class_name": scored["class_name"],
        "score": scored["score"],
        "level_delta": scored["level_delta"],
        "quests_delta": scored["quests_delta"],
        "gold_delta": scored["gold_delta"],
        "floor_delta": scored["floor_delta"],
        "bugs": scored["bugs"],
    }


def ranked_accounts(conn: sqlite3.Connection) -> list[dict[str, Any]]:
    best: dict[str, dict[str, Any]] = {}
    for row in conn.execute("SELECT * FROM characters"):
        scored = score_character(conn, row)
        acc = str(scored["account_key"])
        prev = best.get(acc)
        if prev is None or scored["score"] > prev["score"] or (
            scored["score"] == prev["score"] and scored["name"] < prev["name"]
        ):
            best[acc] = scored
    ordered = sorted(best.values(), key=lambda r: (-int(r["score"]), str(r["name"])))
    return ordered


def lottery_draw(freeze_ts: int, names: list[str]) -> dict[str, Any]:
    clean = [str(n) for n in names]
    seed_src = f"{int(freeze_ts)}|{'|'.join(clean)}"
    seed = hashlib.sha256(seed_src.encode("utf-8")).hexdigest()
    if not clean:
        return {"seed": seed, "names": [], "winner_name": "", "index": -1}
    index = int(seed[:8], 16) % len(clean)
    return {"seed": seed, "names": clean, "winner_name": clean[index], "index": index}


def freeze_if_due(conn: sqlite3.Connection, now: int) -> None:
    if now < END_UNIX:
        return
    if _meta(conn, "frozen") == "1":
        return
    ranked = ranked_accounts(conn)
    top = ranked[:3]
    names = [str(r["name"]) for r in top]
    draw = lottery_draw(now, names)
    public_finalists = [public_row(i + 1, row) for i, row in enumerate(top)]
    _set_meta(conn, "frozen", "1")
    _set_meta(conn, "freeze_ts", str(now))
    _set_meta(conn, "finalists_json", json.dumps(public_finalists, ensure_ascii=False))
    _set_meta(conn, "lottery_json", json.dumps({
        "seed": draw["seed"],
        "names": draw["names"],
        "winner_name": draw["winner_name"],
        "freeze_ts": now,
        "confirmed": False,
    }, ensure_ascii=False))
    winner = next((r for r in top if r["name"] == draw["winner_name"]), None)
    if winner is not None:
        _set_meta(conn, "winner_account_key", str(winner["account_key"]))
        _set_meta(conn, "winner_char_id", str(winner["char_id"]))
        _set_meta(conn, "winner_name", str(winner["name"]))


def tick(conn: sqlite3.Connection, now: int) -> None:
    ensure_schema(conn)
    snapshot_baselines(conn, now)
    if START_UNIX <= now:
        touch_peak_gold(conn)
    freeze_if_due(conn, now)


def public_payload(conn: sqlite3.Connection, now: int) -> dict[str, Any]:
    ensure_schema(conn)
    phase = phase_at(now)
    board: list[dict[str, Any]] = []
    if phase != "wait" and _meta(conn, "snapshot_taken") == "1":
        ranked = ranked_accounts(conn)
        board = [public_row(i + 1, row) for i, row in enumerate(ranked[:20])]
    finalists: list[dict[str, Any]] = []
    lottery = None
    raw_finalists = _meta(conn, "finalists_json")
    raw_lottery = _meta(conn, "lottery_json")
    if raw_finalists:
        try:
            parsed = json.loads(raw_finalists)
            if isinstance(parsed, list):
                finalists = parsed
        except json.JSONDecodeError:
            finalists = []
    if raw_lottery:
        try:
            parsed_l = json.loads(raw_lottery)
            if isinstance(parsed_l, dict):
                lottery = {
                    "seed": str(parsed_l.get("seed", "")),
                    "names": list(parsed_l.get("names", [])),
                    "winner_name": str(parsed_l.get("winner_name", "")),
                    "freeze_ts": int(parsed_l.get("freeze_ts", 0) or 0),
                    "confirmed": bool(parsed_l.get("confirmed", False)),
                }
        except json.JSONDecodeError:
            lottery = None
    payload = {
        "phase": phase,
        "starts_at": iso_utc(START_UNIX),
        "ends_at": iso_utc(END_UNIX),
        "season_day": season_day(now),
        "board": board,
        "finalists": finalists,
        "lottery": lottery,
    }
    return payload


def owner_payload(conn: sqlite3.Connection, now: int) -> dict[str, Any]:
    payload = public_payload(conn, now)
    payload["snapshot_taken"] = _meta(conn, "snapshot_taken") == "1"
    payload["frozen"] = _meta(conn, "frozen") == "1"
    payload["winner_name"] = _meta(conn, "winner_name")
    payload["limited_granted"] = _meta(conn, "limited_granted") == "1"
    payload["weights"] = {
        "level": WEIGHT_LEVEL,
        "quest": WEIGHT_QUEST,
        "floor": WEIGHT_FLOOR,
        "gold_per_point": GOLD_PER_POINT,
        "bug": WEIGHT_BUG,
    }
    return payload


def confirm_winner(conn: sqlite3.Connection, now: int) -> dict[str, Any]:
    ensure_schema(conn)
    freeze_if_due(conn, now)
    if _meta(conn, "frozen") != "1":
        raise ValueError("race_not_frozen")
    winner_name = _meta(conn, "winner_name")
    if not winner_name:
        raise ValueError("no_winner")
    raw = _meta(conn, "lottery_json")
    lottery = json.loads(raw) if raw else {}
    if not isinstance(lottery, dict):
        lottery = {}
    lottery["confirmed"] = True
    _set_meta(conn, "lottery_json", json.dumps(lottery, ensure_ascii=False))
    _set_meta(conn, "confirmed_ts", str(now))
    return {"winner_name": winner_name, "confirmed": True}


def mark_limited_granted(conn: sqlite3.Connection, token_hash: str) -> None:
    _set_meta(conn, "limited_granted", "1")
    _set_meta(conn, "limited_token_hash", token_hash)


def limited_token_hash(conn: sqlite3.Connection) -> str:
    return _meta(conn, "limited_token_hash")


def limited_granted(conn: sqlite3.Connection) -> bool:
    return _meta(conn, "limited_granted") == "1"
