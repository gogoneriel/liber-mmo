#!/usr/bin/env python3
"""Authenticated HTTP JSON API & Web GM Dashboard for LiberEther MMO.

Zero external dependencies (Python 3 stdlib only). Reads from the local SQLite
index maintained by GmIndexer and queues live/offline GM mutations into
server_gm_queue.cfg via atomic file replacement.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import mimetypes
import os
import secrets
import shutil
import sqlite3
import subprocess
import tempfile
import threading
import time
from http import cookies
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, unquote, urlparse

from gm_race import (
    confirm_winner,
    limited_granted,
    limited_token_hash,
    mark_limited_granted,
    owner_payload,
    public_payload,
    tick as gm_race_tick,
)
from godot_cfg import load_cfg, write_cfg_atomic
from indexer import GmIndexer, snapshot_diff

LIMITED_GET_PREFIXES = (
    "/api/catalog",
    "/api/bugs",
    "/api/gm-race",
    "/api/auth/me",
)
LIMITED_POST_PATHS = {
    "/api/auth/logout",
}

STATIC_DIR = Path(__file__).resolve().parent / "static"
COOKIE_NAME = "liber_gm_session"
SESSION_TTL_SECONDS = 12 * 3600

VALID_GM_ACTION_TYPES = {
    "set_level_exp",
    "adjust_gold",
    "adjust_shards_safeguards",
    "grant_item",
    "remove_item",
    "grant_relic",
    "remove_relic",
    "set_best_floor",
    "rename_character",
    "change_nation",
    "rollback_snapshot",
    "send_notice",
}

VALID_NATIONS = {"drakhar", "aethor", "uni"}

VALID_BUG_STATUSES = {"open", "investigating", "resolved", "wontfix"}

CATALOG = {
    "nations": [
        {"code": "drakhar", "name": "Rocket", "color": "#f27a1f"},
        {"code": "aethor", "name": "Arbone", "color": "#4080ff"},
        {"code": "uni", "name": "Uni", "color": "#f573b3"},
    ],
    "classes": [
        {"code": "paladin", "name": "Paladin"},
        {"code": "warrior", "name": "Warrior"},
        {"code": "assassin", "name": "Assassin"},
        {"code": "archer", "name": "Archer"},
        {"code": "white_mage", "name": "White Mage"},
        {"code": "black_mage", "name": "Black Mage"},
    ],
    "rarities": ["common", "uncommon", "rare", "epic"],
    "elements": ["", "fire", "ice", "lightning", "ether"],
    "gear": [
        {"id": "iron_blade", "name": "Iron Blade", "slot": "weapon", "tier": 1},
        {"id": "shadow_fang", "name": "Shadow Fang", "slot": "weapon", "tier": 1},
        {"id": "oak_longbow", "name": "Oak Longbow", "slot": "weapon", "tier": 1},
        {"id": "ether_rod", "name": "Ether Rod", "slot": "weapon", "tier": 1},
        {"id": "scout_cuirass", "name": "Scout Cuirass", "slot": "armor", "tier": 1},
        {"id": "iron_cap", "name": "Iron Cap", "slot": "helm", "tier": 1},
        {"id": "wanderer_boots", "name": "Wanderer Boots", "slot": "boots", "tier": 1},
        {"id": "amber_signet", "name": "Amber Signet", "slot": "accessory", "tier": 1},
        {"id": "crypt_greatsword", "name": "Crypt Greatsword", "slot": "weapon", "tier": 2},
        {"id": "obsidian_dirk", "name": "Obsidian Dirk", "slot": "weapon", "tier": 2},
        {"id": "fletcher_bow", "name": "Ether Fletcher Bow", "slot": "weapon", "tier": 2},
        {"id": "ash_scepter", "name": "Ash Scepter", "slot": "weapon", "tier": 2},
        {"id": "stoneguard_plate", "name": "Stoneguard Plate", "slot": "armor", "tier": 2},
        {"id": "warden_visage", "name": "Warden Visage", "slot": "helm", "tier": 2},
        {"id": "stalker_greaves", "name": "Stalker Greaves", "slot": "boots", "tier": 2},
        {"id": "teal_crystal_band", "name": "Teal Crystal Band", "slot": "accessory", "tier": 2},
        {"id": "sunseal_warblade", "name": "Sunseal Warblade", "slot": "weapon", "tier": 3},
        {"id": "nightshard_blades", "name": "Nightshard Blades", "slot": "weapon", "tier": 3},
        {"id": "kintsugi_recurve", "name": "Kintsugi Recurve", "slot": "weapon", "tier": 3},
        {"id": "lumen_staff", "name": "Lumen Oracle Staff", "slot": "weapon", "tier": 3},
        {"id": "gilded_aegis_mail", "name": "Gilded Aegis Mail", "slot": "armor", "tier": 3},
        {"id": "crowned_helm", "name": "Crowned Warden Helm", "slot": "helm", "tier": 3},
        {"id": "etherstride_boots", "name": "Etherstride Boots", "slot": "boots", "tier": 3},
        {"id": "oracle_eye_amulet", "name": "Oracle Eye Amulet", "slot": "accessory", "tier": 3},
        {"id": "sovereign_ether_blade", "name": "Sovereign Ether Blade", "slot": "weapon", "tier": 4},
        {"id": "void_reaper_fangs", "name": "Void Reaper Fangs", "slot": "weapon", "tier": 4},
        {"id": "starfall_ether_bow", "name": "Starfall Ether Bow", "slot": "weapon", "tier": 4},
        {"id": "astral_dominion_staff", "name": "Astral Dominion Staff", "slot": "weapon", "tier": 4},
        {"id": "abyssal_plate", "name": "Abyssal Sanctum Plate", "slot": "armor", "tier": 4},
        {"id": "eye_crown_relic", "name": "Crown of the Tower Eye", "slot": "helm", "tier": 4},
        {"id": "astral_greaves", "name": "Astral War Greaves", "slot": "boots", "tier": 4},
        {"id": "ether_heart_pendant", "name": "Ether Heart Pendant", "slot": "accessory", "tier": 4},
    ],
    "materials": [
        {"id": "crypt_stone", "name": "Crypt Stone"},
        {"id": "obsidian_shard", "name": "Obsidian Shard"},
        {"id": "ether_feather", "name": "Ether Feather"},
        {"id": "ash_cinder", "name": "Ash Cinder"},
        {"id": "sunseal_fragment", "name": "Sunseal Fragment"},
        {"id": "lumen_essence", "name": "Lumen Essence"},
        {"id": "warden_core", "name": "Warden Core"},
        {"id": "oracle_lens", "name": "Oracle Lens"},
    ],
    "potions": [
        {"id": "hp5", "name": "HP 5%"},
        {"id": "hp20", "name": "HP 20%"},
        {"id": "hp30", "name": "HP 30%"},
        {"id": "mp5", "name": "MP 5%"},
        {"id": "mp20", "name": "MP 20%"},
        {"id": "mp30", "name": "MP 30%"},
    ],
}


def verify_auth_ticket(ticket: str, secret: str, allowed_wallets: set[str], now_unix: int | None = None) -> str | None:
    """Verify a LiberWallet v1.<b64url>.<hmac> ticket against an admin wallet allowlist."""
    if not ticket or not secret or not allowed_wallets:
        return None
    parts = ticket.strip().split(".")
    if len(parts) != 3 or parts[0] != "v1":
        return None
    b64_payload, provided_sig = parts[1], parts[2].lower()
    expected_sig = hmac.new(secret.encode("utf-8"), f"v1.{b64_payload}".encode("utf-8"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(provided_sig, expected_sig):
        return None
    pad = "=" * ((4 - len(b64_payload) % 4) % 4)
    try:
        payload = json.loads(base64.urlsafe_b64decode(b64_payload + pad).decode("utf-8"))
    except Exception:
        return None
    if not isinstance(payload, dict):
        return None
    wallet = str(payload.get("w", "")).strip().lower()
    exp = int(payload.get("te", 0))
    now = int(time.time()) if now_unix is None else int(now_unix)
    if not wallet or wallet not in allowed_wallets:
        return None
    if exp > 0 and now > exp:
        return None
    return wallet


class GmApp:
    def __init__(
        self,
        indexer: GmIndexer,
        gm_token: str,
        auth_secret: str = "",
        admin_wallets: set[str] | None = None,
    ) -> None:
        self.indexer = indexer
        self.gm_token = gm_token.strip()
        self.auth_secret = auth_secret.strip()
        self.admin_wallets = {w.strip().lower() for w in (admin_wallets or set()) if w.strip()}
        self._cookie_secret = secrets.token_bytes(32)
        self._queue_lock = threading.Lock()
        self._mp4_cache: dict[str, bytes] = {}
        self._mp4_lock = threading.Lock()

    def transcode_clip_mp4(self, ticket_id: str, clip: dict[str, Any]) -> bytes | None:
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            return None
        with self._mp4_lock:
            cached = self._mp4_cache.get(ticket_id)
            if cached is not None:
                return cached
        frames = clip.get("frames", [])
        if not isinstance(frames, list) or not frames:
            return None
        fps = max(1, min(10, int(clip.get("fps", 4))))
        with tempfile.TemporaryDirectory(prefix="liber_bug_mp4_") as tmpdir:
            tmp = Path(tmpdir)
            written = 0
            for idx, b64 in enumerate(frames):
                if not isinstance(b64, str) or not b64:
                    continue
                try:
                    raw = base64.b64decode(b64, validate=True)
                except Exception:
                    continue
                (tmp / f"frame_{written:04d}.jpg").write_bytes(raw)
                written += 1
            if written == 0:
                return None
            out_path = tmp / "clip.mp4"
            cmd = [
                ffmpeg,
                "-y",
                "-loglevel",
                "error",
                "-framerate",
                str(fps),
                "-i",
                str(tmp / "frame_%04d.jpg"),
                "-vf",
                "pad=ceil(iw/2)*2:ceil(ih/2)*2",
                "-c:v",
                "libx264",
                "-pix_fmt",
                "yuv420p",
                "-movflags",
                "+faststart",
                str(out_path),
            ]
            proc = subprocess.run(cmd, capture_output=True, timeout=20)
            if proc.returncode != 0 or not out_path.is_file():
                return None
            mp4_bytes = out_path.read_bytes()
        with self._mp4_lock:
            if len(self._mp4_cache) >= 20:
                oldest = next(iter(self._mp4_cache))
                self._mp4_cache.pop(oldest, None)
            self._mp4_cache[ticket_id] = mp4_bytes
        return mp4_bytes

    def sign_session(self, actor: str, role: str = "owner") -> str:
        exp = int(time.time()) + SESSION_TTL_SECONDS
        body = base64.urlsafe_b64encode(
            json.dumps({"actor": actor, "exp": exp, "role": role}).encode("utf-8")
        ).decode("ascii").rstrip("=")
        sig = hmac.new(self._cookie_secret, body.encode("ascii"), hashlib.sha256).hexdigest()
        return f"{body}.{sig}"

    def verify_session_data(self, cookie_val: str) -> dict[str, str] | None:
        if not cookie_val or "." not in cookie_val:
            return None
        body, sig = cookie_val.split(".", 1)
        expected = hmac.new(self._cookie_secret, body.encode("ascii"), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return None
        pad = "=" * ((4 - len(body) % 4) % 4)
        try:
            data = json.loads(base64.urlsafe_b64decode(body + pad).decode("utf-8"))
        except Exception:
            return None
        if int(data.get("exp", 0)) < int(time.time()):
            return None
        role = str(data.get("role", "owner") or "owner")
        if role not in {"owner", "limited"}:
            role = "owner"
        return {"actor": str(data.get("actor", "gm")), "role": role}

    def verify_session(self, cookie_val: str) -> str | None:
        data = self.verify_session_data(cookie_val)
        if data is None:
            return None
        return data["actor"]

    def _limited_token_matches(self, token: str) -> bool:
        if not token:
            return False
        conn = self.indexer.connect()
        try:
            if not limited_granted(conn):
                return False
            stored = limited_token_hash(conn)
        finally:
            conn.close()
        if not stored:
            return False
        digest = hashlib.sha256(token.encode("utf-8")).hexdigest()
        return hmac.compare_digest(digest, stored)

    def authenticate_identity(self, headers: Any) -> dict[str, str] | None:
        auth = str(headers.get("Authorization", "")).strip()
        if auth.lower().startswith("bearer "):
            tok = auth[7:].strip()
            if self.gm_token and hmac.compare_digest(tok, self.gm_token):
                return {"actor": "gm:token", "role": "owner"}
            if self._limited_token_matches(tok):
                return {"actor": "gm:limited", "role": "limited"}
            wallet = verify_auth_ticket(tok, self.auth_secret, self.admin_wallets)
            if wallet:
                return {"actor": f"gm:{wallet[:10]}", "role": "owner"}
        raw_cookie = headers.get("Cookie", "")
        if raw_cookie:
            jar = cookies.SimpleCookie()
            try:
                jar.load(raw_cookie)
            except cookies.CookieError:
                return None
            if COOKIE_NAME in jar:
                return self.verify_session_data(jar[COOKIE_NAME].value)
        return None

    def authenticate_headers(self, headers: Any) -> str | None:
        ident = self.authenticate_identity(headers)
        if ident is None:
            return None
        return ident["actor"]

    def enqueue_gm_action(
        self,
        account_key: str,
        char_id: str,
        action_type: str,
        reason: str,
        params: dict[str, Any],
        gm_actor: str,
    ) -> dict[str, Any]:
        action_type = action_type.strip().lower()
        reason = reason.strip()[:200]
        if action_type not in VALID_GM_ACTION_TYPES:
            raise ValueError(f"Unknown action type: {action_type}")
        if len(reason) < 3:
            raise ValueError("A reason of at least 3 characters is required")
        if not account_key.strip() or not char_id.strip():
            raise ValueError("account_key and char_id are required")

        # Resolve snapshot payload if rollback_snapshot passed snapshot_id.
        clean_params = dict(params or {})
        if action_type == "change_nation":
            faction = str(clean_params.get("faction", clean_params.get("nation", ""))).strip().lower()
            if faction not in VALID_NATIONS:
                raise ValueError("Invalid nation; must be drakhar (Rocket), aethor (Arbone), or uni (Uni)")
            clean_params = {"faction": faction}
        if action_type == "rollback_snapshot" and "snapshot" not in clean_params and "snapshot_id" in clean_params:
            snap_id = int(clean_params["snapshot_id"])
            conn = self.indexer.connect()
            try:
                row = conn.execute(
                    "SELECT slot_json FROM character_snapshots WHERE id=? AND account_key=? AND char_id=?",
                    (snap_id, account_key, char_id),
                ).fetchone()
            finally:
                conn.close()
            if row is None:
                raise ValueError("Snapshot not found for this character")
            clean_params["snapshot"] = json.loads(row["slot_json"])

        now = int(time.time())
        action_id = f"gm_{now}_{secrets.token_hex(4)}"
        char_name = ""
        conn = self.indexer.connect()
        try:
            crow = conn.execute(
                "SELECT name FROM characters WHERE account_key=? AND char_id=?",
                (account_key, char_id),
            ).fetchone()
            if crow is not None:
                char_name = str(crow["name"])
        finally:
            conn.close()

        entry = {
            "action_id": action_id,
            "account_key": account_key.strip(),
            "char_id": char_id.strip(),
            "char_name": char_name,
            "type": action_type,
            "reason": reason,
            "gm_actor": gm_actor[:64],
            "params": clean_params,
            "status": "pending",
            "created_at": now,
        }

        queue_path = self.indexer.userdata_dir / "server_gm_queue.cfg"
        with self._queue_lock:
            cfg = load_cfg(queue_path)
            actions = cfg.setdefault("actions", {})
            actions[action_id] = entry
            write_cfg_atomic(queue_path, cfg)

        conn = self.indexer.connect()
        try:
            conn.execute(
                """
                INSERT INTO gm_actions (
                    action_id, created_at, account_key, char_id, char_name,
                    type, reason, gm_actor, params_json, status
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending')
                """,
                (
                    action_id,
                    now,
                    entry["account_key"],
                    entry["char_id"],
                    char_name,
                    action_type,
                    reason,
                    entry["gm_actor"],
                    json.dumps(clean_params, sort_keys=True, ensure_ascii=False),
                ),
            )
            conn.commit()
        finally:
            conn.close()
        return entry


def _public_json_response(handler: BaseHTTPRequestHandler, status: int, payload: Any) -> None:
    _json_response(
        handler,
        status,
        payload,
        {
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET, OPTIONS",
            "Cache-Control": "no-store",
        },
    )


def _json_response(handler: BaseHTTPRequestHandler, status: int, payload: Any, extra_headers: dict[str, str] | None = None) -> None:
    raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    handler.send_response(status)
    handler.send_header("Content-Type", "application/json; charset=utf-8")
    handler.send_header("Content-Length", str(len(raw)))
    handler.send_header("Cache-Control", "no-store")
    handler.send_header("X-Content-Type-Options", "nosniff")
    if extra_headers:
        for k, v in extra_headers.items():
            handler.send_header(k, v)
    handler.end_headers()
    handler.wfile.write(raw)


def _read_json_body(handler: BaseHTTPRequestHandler) -> dict[str, Any]:
    length = int(handler.headers.get("Content-Length", "0") or "0")
    if length <= 0:
        return {}
    if length > 2 * 1024 * 1024:
        raise ValueError("Payload too large")
    raw = handler.rfile.read(length)
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise ValueError("JSON body must be an object")
    return data


def make_handler(app: GmApp) -> type[BaseHTTPRequestHandler]:
    class GmRequestHandler(BaseHTTPRequestHandler):
        def log_message(self, fmt: str, *args: Any) -> None:
            # Keep stdout/stderr concise under systemd journald.
            pass

        def _require_auth(self) -> dict[str, str] | None:
            ident = app.authenticate_identity(self.headers)
            if ident is None:
                _json_response(self, 401, {"error": "unauthorized"})
                return None
            return ident

        def _limited_get_allowed(self, path: str) -> bool:
            return path == "/api/catalog" or path.startswith("/api/bugs") or path.startswith("/api/gm-race")

        def do_OPTIONS(self) -> None:
            parsed = urlparse(self.path)
            if parsed.path == "/api/public/gm-race":
                self.send_response(204)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Access-Control-Allow-Methods", "GET, OPTIONS")
                self.send_header("Access-Control-Allow-Headers", "Content-Type")
                self.end_headers()
                return
            self.send_response(404)
            self.end_headers()

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path
            qs = parse_qs(parsed.query)

            if path == "/health":
                _json_response(self, 200, {"ok": True, "ts": int(time.time())})
                return

            if path == "/api/public/gm-race":
                now = int(time.time())
                conn = app.indexer.connect()
                try:
                    gm_race_tick(conn, now)
                    conn.commit()
                    payload = public_payload(conn, now)
                finally:
                    conn.close()
                _public_json_response(self, 200, payload)
                return

            if path == "/api/auth/me":
                ident = app.authenticate_identity(self.headers)
                if ident is None:
                    _json_response(self, 200, {"authenticated": False})
                else:
                    _json_response(self, 200, {"authenticated": True, "actor": ident["actor"], "role": ident["role"]})
                return

            if path.startswith("/api/"):
                ident = self._require_auth()
                if ident is None:
                    return
                if ident["role"] == "limited" and not self._limited_get_allowed(path):
                    _json_response(self, 403, {"error": "limited_gm"})
                    return
                self._handle_api_get(path, qs)
                return

            self._serve_static(path)

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path

            if path == "/api/auth/login":
                try:
                    body = _read_json_body(self)
                except Exception as exc:
                    _json_response(self, 400, {"error": str(exc)})
                    return
                token = str(body.get("token", "")).strip()
                ticket = str(body.get("ticket", "")).strip()
                actor: str | None = None
                role = "owner"
                if token and app.gm_token and hmac.compare_digest(token, app.gm_token):
                    actor = str(body.get("actor", "gm")).strip()[:40] or "gm"
                elif token and app._limited_token_matches(token):
                    actor = str(body.get("actor", "gm-race")).strip()[:40] or "gm-race"
                    role = "limited"
                elif ticket:
                    wallet = verify_auth_ticket(ticket, app.auth_secret, app.admin_wallets)
                    if wallet:
                        actor = f"gm:{wallet[:10]}"
                if actor is None:
                    _json_response(self, 401, {"error": "invalid_credentials"})
                    return
                sess = app.sign_session(actor, role)
                cookie_hdr = f"{COOKIE_NAME}={sess}; HttpOnly; SameSite=Strict; Path=/; Max-Age={SESSION_TTL_SECONDS}"
                _json_response(self, 200, {"ok": True, "actor": actor, "role": role}, {"Set-Cookie": cookie_hdr})
                return

            if path == "/api/auth/logout":
                cookie_hdr = f"{COOKIE_NAME}=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0"
                _json_response(self, 200, {"ok": True}, {"Set-Cookie": cookie_hdr})
                return

            if path.startswith("/api/"):
                ident = self._require_auth()
                if ident is None:
                    return
                if ident["role"] == "limited":
                    allowed_notice = path == "/api/gm/actions"
                    allowed_bug = path.startswith("/api/bugs/") and path.endswith("/resolve")
                    if not (allowed_notice or allowed_bug or path in LIMITED_POST_PATHS):
                        _json_response(self, 403, {"error": "limited_gm"})
                        return
                self._handle_api_post(path, ident["actor"], ident["role"])
                return

            _json_response(self, 404, {"error": "not_found"})

        def _handle_api_get(self, path: str, qs: dict[str, list[str]]) -> None:
            conn = app.indexer.connect()
            try:
                if path == "/api/catalog":
                    _json_response(self, 200, CATALOG)
                    return

                if path == "/api/gm-race":
                    now = int(time.time())
                    gm_race_tick(conn, now)
                    conn.commit()
                    _json_response(self, 200, owner_payload(conn, now))
                    return

                if path == "/api/overview":
                    # Refresh live state if requested.
                    if qs.get("refresh", ["0"])[0] == "1":
                        app.indexer.scan_once()
                    totals = conn.execute(
                        """
                        SELECT
                            COUNT(*) AS characters,
                            COUNT(DISTINCT account_key) AS accounts,
                            COALESCE(SUM(gold), 0) AS total_gold,
                            COALESCE(SUM(eth_shards), 0) AS total_shards,
                            COALESCE(SUM(safeguards), 0) AS total_sleth,
                            SUM(CASE WHEN online_port > 0 THEN 1 ELSE 0 END) AS online_count
                        FROM characters
                        """
                    ).fetchone()
                    econ = conn.execute("SELECT * FROM economy_snapshots ORDER BY ts DESC LIMIT 1").fetchone()
                    econ_hist = [
                        dict(r) for r in conn.execute("SELECT * FROM economy_snapshots ORDER BY ts DESC LIMIT 48")
                    ]
                    open_bugs = conn.execute("SELECT COUNT(*) AS n FROM bug_tickets WHERE status IN ('open','investigating')").fetchone()["n"]
                    active_auctions = conn.execute("SELECT COUNT(*) AS n FROM auction_listings").fetchone()["n"]
                    recent_gm = [
                        dict(r) for r in conn.execute("SELECT * FROM gm_actions ORDER BY created_at DESC LIMIT 12")
                    ]
                    _json_response(
                        self,
                        200,
                        {
                            "totals": dict(totals) if totals else {},
                            "economy": dict(econ) if econ else {"castle_box": 0, "sleth_staker_pool": 0},
                            "economy_history": list(reversed(econ_hist)),
                            "open_bugs": open_bugs,
                            "active_auctions": active_auctions,
                            "servers": app.indexer.server_presence,
                            "recent_gm_actions": recent_gm,
                        },
                    )
                    return

                if path == "/api/characters":
                    q = (qs.get("q", [""])[0] or "").strip().lower()
                    faction = (qs.get("faction", [""])[0] or "").strip().lower()
                    cls = (qs.get("class", [""])[0] or "").strip().lower()
                    online = (qs.get("online", [""])[0] or "").strip()
                    item = (qs.get("item", [""])[0] or "").strip().lower()
                    min_lvl = int(qs.get("min_level", ["0"])[0] or "0")
                    max_lvl = int(qs.get("max_level", ["999"])[0] or "999")
                    limit = min(200, max(1, int(qs.get("limit", ["100"])[0] or "100")))
                    offset = max(0, int(qs.get("offset", ["0"])[0] or "0"))

                    where = ["level >= ?", "level <= ?"]
                    args: list[Any] = [min_lvl, max_lvl]
                    if q:
                        where.append("(lower(name) LIKE ? OR lower(account_key) LIKE ? OR lower(char_id) LIKE ? OR lower(guild_id) LIKE ?)")
                        like = f"%{q}%"
                        args.extend([like, like, like, like])
                    if faction:
                        where.append("faction = ?")
                        args.append(faction)
                    if cls:
                        where.append("class_code = ?")
                        args.append(cls)
                    if online == "1":
                        where.append("online_port > 0")
                    if item:
                        where.append("lower(slot_json) LIKE ?")
                        args.append(f"%{item}%")

                    clause = " AND ".join(where)
                    total = conn.execute(f"SELECT COUNT(*) AS n FROM characters WHERE {clause}", args).fetchone()["n"]
                    rows = conn.execute(
                        f"""
                        SELECT account_key, char_id, name, faction, class_code, level, exp,
                               gold, eth_shards, safeguards, best_floor, zone_id, guild_id,
                               duel_wins, duel_losses, online_port, online_zone, updated_ts
                        FROM characters
                        WHERE {clause}
                        ORDER BY online_port DESC, level DESC, gold DESC, name ASC
                        LIMIT ? OFFSET ?
                        """,
                        args + [limit, offset],
                    ).fetchall()
                    _json_response(self, 200, {"total": total, "items": [dict(r) for r in rows]})
                    return

                if path.startswith("/api/characters/"):
                    rest = path[len("/api/characters/") :].strip("/").split("/")
                    if len(rest) == 2:
                        acc_key, char_id = unquote(rest[0]), unquote(rest[1])
                        row = conn.execute(
                            "SELECT * FROM characters WHERE account_key=? AND char_id=?",
                            (acc_key, char_id),
                        ).fetchone()
                        if row is None:
                            _json_response(self, 404, {"error": "character_not_found"})
                            return
                        char = dict(row)
                        char["slot"] = json.loads(char.pop("slot_json"))
                        audit = [
                            self._decode_audit_row(dict(r))
                            for r in conn.execute(
                                "SELECT * FROM audit_events WHERE account_key=? AND char_id=? ORDER BY ts DESC, id DESC LIMIT 60",
                                (acc_key, char_id),
                            )
                        ]
                        snaps = [
                            dict(r)
                            for r in conn.execute(
                                """
                                SELECT id, ts, state_hash, level, exp, gold, eth_shards, safeguards
                                FROM character_snapshots
                                WHERE account_key=? AND char_id=?
                                ORDER BY id DESC LIMIT 40
                                """,
                                (acc_key, char_id),
                            )
                        ]
                        actions = [
                            dict(r)
                            for r in conn.execute(
                                "SELECT * FROM gm_actions WHERE account_key=? AND char_id=? ORDER BY created_at DESC LIMIT 25",
                                (acc_key, char_id),
                            )
                        ]
                        bugs = [
                            dict(r)
                            for r in conn.execute(
                                "SELECT ticket_id, status, created_at, category, title FROM bug_tickets WHERE account_key=? AND char_id=? ORDER BY created_at DESC LIMIT 20",
                                (acc_key, char_id),
                            )
                        ]
                        _json_response(
                            self,
                            200,
                            {
                                "character": char,
                                "audit": audit,
                                "snapshots": snaps,
                                "gm_actions": actions,
                                "bug_tickets": bugs,
                            },
                        )
                        return
                    if len(rest) == 3 and rest[2] == "snapshots":
                        acc_key, char_id = unquote(rest[0]), unquote(rest[1])
                        diff_a = qs.get("diff_a", [""])[0]
                        diff_b = qs.get("diff_b", [""])[0]
                        if diff_a and diff_b:
                            ra = conn.execute(
                                "SELECT * FROM character_snapshots WHERE id=? AND account_key=? AND char_id=?",
                                (int(diff_a), acc_key, char_id),
                            ).fetchone()
                            rb = conn.execute(
                                "SELECT * FROM character_snapshots WHERE id=? AND account_key=? AND char_id=?",
                                (int(diff_b), acc_key, char_id),
                            ).fetchone()
                            if ra is None or rb is None:
                                _json_response(self, 404, {"error": "snapshot_not_found"})
                                return
                            diffs = snapshot_diff(json.loads(ra["slot_json"]), json.loads(rb["slot_json"]))
                            _json_response(
                                self,
                                200,
                                {
                                    "before": {"id": ra["id"], "ts": ra["ts"], "level": ra["level"], "gold": ra["gold"]},
                                    "after": {"id": rb["id"], "ts": rb["ts"], "level": rb["level"], "gold": rb["gold"]},
                                    "diffs": diffs,
                                },
                            )
                            return
                        snaps = [
                            dict(r)
                            for r in conn.execute(
                                "SELECT id, ts, state_hash, level, exp, gold, eth_shards, safeguards FROM character_snapshots WHERE account_key=? AND char_id=? ORDER BY id DESC LIMIT 60",
                                (acc_key, char_id),
                            )
                        ]
                        _json_response(self, 200, {"items": snaps})
                        return

                if path == "/api/audit":
                    q = (qs.get("q", [""])[0] or "").strip().lower()
                    kind = (qs.get("kind", [""])[0] or "").strip().lower()
                    acc_key = (qs.get("account_key", [""])[0] or "").strip()
                    char_id = (qs.get("char_id", [""])[0] or "").strip()
                    since = int(qs.get("since", ["0"])[0] or "0")
                    limit = min(300, max(1, int(qs.get("limit", ["100"])[0] or "100")))
                    offset = max(0, int(qs.get("offset", ["0"])[0] or "0"))

                    where = ["ts >= ?"]
                    args = [since]
                    if q:
                        where.append("(lower(char_name) LIKE ? OR lower(account_key) LIKE ? OR lower(reason) LIKE ? OR lower(delta_json) LIKE ?)")
                        like = f"%{q}%"
                        args.extend([like, like, like, like])
                    if kind:
                        where.append("kind = ?")
                        args.append(kind)
                    if acc_key:
                        where.append("account_key = ?")
                        args.append(acc_key)
                    if char_id:
                        where.append("char_id = ?")
                        args.append(char_id)
                    clause = " AND ".join(where)
                    rows = conn.execute(
                        f"SELECT * FROM audit_events WHERE {clause} ORDER BY ts DESC, id DESC LIMIT ? OFFSET ?",
                        args + [limit, offset],
                    ).fetchall()
                    _json_response(self, 200, {"items": [self._decode_audit_row(dict(r)) for r in rows]})
                    return

                if path == "/api/auctions":
                    listings = []
                    for r in conn.execute("SELECT * FROM auction_listings ORDER BY price_gold DESC, listing_id ASC"):
                        d = dict(r)
                        d["raw"] = json.loads(d.pop("raw_json"))
                        listings.append(d)
                    mailboxes = []
                    for r in conn.execute("SELECT * FROM auction_mailboxes ORDER BY entry_count DESC"):
                        d = dict(r)
                        d["entries"] = json.loads(d.pop("entries_json"))
                        mailboxes.append(d)
                    _json_response(self, 200, {"listings": listings, "mailboxes": mailboxes})
                    return

                if path == "/api/economy":
                    hist = [dict(r) for r in conn.execute("SELECT * FROM economy_snapshots ORDER BY ts DESC LIMIT 120")]
                    _json_response(self, 200, {"latest": hist[0] if hist else {}, "history": list(reversed(hist))})
                    return

                if path == "/api/bugs":
                    status_f = (qs.get("status", [""])[0] or "").strip().lower()
                    cat_f = (qs.get("category", [""])[0] or "").strip().lower()
                    q = (qs.get("q", [""])[0] or "").strip().lower()
                    where = ["1=1"]
                    args = []
                    if status_f:
                        where.append("status = ?")
                        args.append(status_f)
                    if cat_f:
                        where.append("category = ?")
                        args.append(cat_f)
                    if q:
                        where.append("(lower(title) LIKE ? OR lower(body) LIKE ? OR lower(char_name) LIKE ? OR lower(ticket_id) LIKE ?)")
                        like = f"%{q}%"
                        args.extend([like, like, like, like])
                    rows = conn.execute(
                        f"SELECT * FROM bug_tickets WHERE {' AND '.join(where)} ORDER BY created_at DESC LIMIT 200",
                        args,
                    ).fetchall()
                    out = []
                    for r in rows:
                        d = dict(r)
                        d["snapshot"] = json.loads(d.pop("snapshot_json"))
                        shot = d.pop("screenshot_b64", "") or ""
                        vjson = d.pop("video_json", "") or ""
                        d["has_screenshot"] = bool(shot)
                        d["has_video"] = bool(vjson)
                        d["video_frames"] = int(d.get("video_frames", 0) or 0)
                        d["video_fps"] = int(d.get("video_fps", 0) or 0)
                        out.append(d)
                    _json_response(self, 200, {"items": out, "ffmpeg_available": bool(shutil.which("ffmpeg"))})
                    return

                if path.startswith("/api/bugs/") and path.endswith("/video"):
                    ticket_id = unquote(path[len("/api/bugs/") : -len("/video")]).strip("/")
                    row = conn.execute(
                        "SELECT video_json FROM bug_tickets WHERE ticket_id=?",
                        (ticket_id,),
                    ).fetchone()
                    vjson = str(row["video_json"]).strip() if row is not None else ""
                    if not vjson:
                        _json_response(self, 404, {"error": "video_not_found"})
                        return
                    try:
                        clip = json.loads(vjson)
                    except Exception:
                        _json_response(self, 404, {"error": "invalid_video"})
                        return
                    if not isinstance(clip, dict) or not isinstance(clip.get("frames"), list) or not clip["frames"]:
                        _json_response(self, 404, {"error": "invalid_video"})
                        return
                    _json_response(
                        self,
                        200,
                        {
                            "ticket_id": ticket_id,
                            "fps": max(1, min(10, int(clip.get("fps", 4)))),
                            "w": int(clip.get("w", 426)),
                            "h": int(clip.get("h", 240)),
                            "frames": clip["frames"],
                        },
                        {"Cache-Control": "private, max-age=300"},
                    )
                    return

                if path.startswith("/api/bugs/") and path.endswith("/video.mp4"):
                    if not shutil.which("ffmpeg"):
                        _json_response(self, 501, {"error": "ffmpeg_unavailable"})
                        return
                    ticket_id = unquote(path[len("/api/bugs/") : -len("/video.mp4")]).strip("/")
                    row = conn.execute(
                        "SELECT video_json FROM bug_tickets WHERE ticket_id=?",
                        (ticket_id,),
                    ).fetchone()
                    vjson = str(row["video_json"]).strip() if row is not None else ""
                    if not vjson:
                        _json_response(self, 404, {"error": "video_not_found"})
                        return
                    try:
                        clip = json.loads(vjson)
                    except Exception:
                        _json_response(self, 404, {"error": "invalid_video"})
                        return
                    mp4_bytes = app.transcode_clip_mp4(ticket_id, clip)
                    if not mp4_bytes:
                        _json_response(self, 500, {"error": "transcode_failed"})
                        return
                    safe_name = "".join(c for c in ticket_id if c.isalnum() or c in ("-", "_")) or "bug_clip"
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp4")
                    self.send_header("Content-Length", str(len(mp4_bytes)))
                    self.send_header("Content-Disposition", f'attachment; filename="{safe_name}.mp4"')
                    self.send_header("Cache-Control", "private, max-age=300")
                    self.end_headers()
                    self.wfile.write(mp4_bytes)
                    return

                if path.startswith("/api/bugs/") and path.endswith("/screenshot"):
                    ticket_id = unquote(path[len("/api/bugs/") : -len("/screenshot")]).strip("/")
                    row = conn.execute(
                        "SELECT screenshot_b64 FROM bug_tickets WHERE ticket_id=?",
                        (ticket_id,),
                    ).fetchone()
                    b64 = str(row["screenshot_b64"]).strip() if row is not None else ""
                    if not b64:
                        _json_response(self, 404, {"error": "screenshot_not_found"})
                        return
                    try:
                        img_bytes = base64.b64decode(b64, validate=True)
                    except Exception:
                        _json_response(self, 404, {"error": "invalid_screenshot"})
                        return
                    ctype = "image/png" if img_bytes.startswith(b"\x89PNG\r\n\x1a\n") else "image/jpeg"
                    self.send_response(200)
                    self.send_header("Content-Type", ctype)
                    self.send_header("Content-Length", str(len(img_bytes)))
                    self.send_header("Cache-Control", "private, max-age=300")
                    self.end_headers()
                    self.wfile.write(img_bytes)
                    return

                if path == "/api/gm/actions":
                    rows = conn.execute("SELECT * FROM gm_actions ORDER BY created_at DESC LIMIT 100").fetchall()
                    out = []
                    for r in rows:
                        d = dict(r)
                        d["params"] = json.loads(d.pop("params_json"))
                        d["before"] = json.loads(d.pop("before_json") or "{}")
                        d["after"] = json.loads(d.pop("after_json") or "{}")
                        out.append(d)
                    _json_response(self, 200, {"items": out})
                    return

                _json_response(self, 404, {"error": "not_found"})
            finally:
                conn.close()

        def _handle_api_post(self, path: str, actor: str, role: str = "owner") -> None:
            try:
                body = _read_json_body(self)
            except Exception as exc:
                _json_response(self, 400, {"error": str(exc)})
                return

            if path == "/api/gm-race/confirm":
                if role != "owner":
                    _json_response(self, 403, {"error": "owner_only"})
                    return
                now = int(time.time())
                conn = app.indexer.connect()
                try:
                    gm_race_tick(conn, now)
                    result = confirm_winner(conn, now)
                    token = secrets.token_urlsafe(24)
                    mark_limited_granted(conn, hashlib.sha256(token.encode("utf-8")).hexdigest())
                    conn.commit()
                except ValueError as exc:
                    conn.rollback()
                    _json_response(self, 400, {"error": str(exc)})
                    return
                finally:
                    conn.close()
                _json_response(self, 200, {"ok": True, "winner_name": result["winner_name"], "limited_token": token})
                return

            if path == "/api/scan":
                stats = app.indexer.scan_once()
                _json_response(self, 200, {"ok": True, "stats": stats})
                return

            if path == "/api/gm/actions":
                action_type = str(body.get("type", "")).strip().lower()
                if role == "limited" and action_type != "send_notice":
                    _json_response(self, 403, {"error": "limited_gm"})
                    return
                try:
                    entry = app.enqueue_gm_action(
                        account_key=str(body.get("account_key", "")),
                        char_id=str(body.get("char_id", "")),
                        action_type=action_type,
                        reason=str(body.get("reason", "")),
                        params=body.get("params", {}) if isinstance(body.get("params"), dict) else {},
                        gm_actor=actor,
                    )
                except ValueError as exc:
                    _json_response(self, 400, {"error": str(exc)})
                    return
                _json_response(self, 201, {"ok": True, "action": entry})
                return

            if path.startswith("/api/bugs/") and path.endswith("/resolve"):
                ticket_id = unquote(path[len("/api/bugs/") : -len("/resolve")]).strip("/")
                status = str(body.get("status", "resolved")).strip().lower()
                if status not in VALID_BUG_STATUSES:
                    _json_response(self, 400, {"error": "invalid_status"})
                    return
                note = str(body.get("resolution_note", "")).strip()[:400]
                notify = bool(body.get("notify_player", False))
                now = int(time.time())
                conn = app.indexer.connect()
                try:
                    row = conn.execute("SELECT * FROM bug_tickets WHERE ticket_id=?", (ticket_id,)).fetchone()
                    if row is None:
                        _json_response(self, 404, {"error": "ticket_not_found"})
                        return
                    conn.execute(
                        "UPDATE bug_tickets SET status=?, updated_at=?, resolution_note=?, resolved_by=? WHERE ticket_id=?",
                        (status, now, note, actor, ticket_id),
                    )
                    conn.commit()
                    acc_key = str(row["account_key"])
                    char_id = str(row["char_id"])
                finally:
                    conn.close()
                queued_notice = None
                if notify and acc_key and char_id:
                    msg = note or f"Bug ticket {ticket_id} marked as {status}."
                    queued_notice = app.enqueue_gm_action(
                        account_key=acc_key,
                        char_id=char_id,
                        action_type="send_notice",
                        reason=f"Bug ticket {ticket_id} ({status})",
                        params={"message": f"[{ticket_id}] {msg}"[:240]},
                        gm_actor=actor,
                    )
                _json_response(self, 200, {"ok": True, "ticket_id": ticket_id, "status": status, "notice_action": queued_notice})
                return

            _json_response(self, 404, {"error": "not_found"})

        def _decode_audit_row(self, row: dict[str, Any]) -> dict[str, Any]:
            row["delta"] = json.loads(row.pop("delta_json") or "{}")
            row["after"] = json.loads(row.pop("after_json") or "{}")
            return row

        def _serve_static(self, path: str) -> None:
            rel = "index.html" if path in ("", "/") else path.lstrip("/")
            if ".." in rel or rel.startswith("/"):
                _json_response(self, 403, {"error": "forbidden"})
                return
            target = (STATIC_DIR / rel).resolve()
            if not str(target).startswith(str(STATIC_DIR.resolve())) or not target.is_file():
                target = STATIC_DIR / "index.html"
            ctype, _ = mimetypes.guess_type(str(target))
            data = target.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", (ctype or "application/octet-stream") + ("; charset=utf-8" if (ctype or "").startswith("text/") or ctype == "application/javascript" else ""))
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            self.wfile.write(data)

    return GmRequestHandler


def main() -> None:
    parser = argparse.ArgumentParser(description="LiberEther MMO GM Panel & Audit Ledger Server")
    parser.add_argument("--bind", default=os.environ.get("LIBER_GM_BIND", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("LIBER_GM_PORT", "8787")))
    parser.add_argument(
        "--userdata-dir",
        default=os.environ.get(
            "LIBER_USERDATA_DIR",
            "/opt/liber-mmo/.local/share/godot/app_userdata/Dungeons and Wars",
        ),
    )
    parser.add_argument(
        "--db-path",
        default=os.environ.get("LIBER_GM_DB_PATH", "/var/lib/liber-mmo/gm_panel.db"),
    )
    parser.add_argument("--poll-seconds", type=float, default=5.0)
    parser.add_argument("--no-journal", action="store_true")
    args = parser.parse_args()

    gm_token = os.environ.get("LIBER_GM_TOKEN", "").strip()
    if not gm_token:
        raise SystemExit("LIBER_GM_TOKEN must be set in the environment")

    auth_secret = os.environ.get("LIBER_MMO_AUTH_SECRET", "").strip()
    admin_wallets = {w for w in os.environ.get("LIBER_GM_ADMIN_WALLETS", "").split(",") if w.strip()}

    indexer = GmIndexer(Path(args.userdata_dir), Path(args.db_path))
    indexer.scan_once()
    indexer.start_background(poll_seconds=args.poll_seconds, tail_journal=not args.no_journal)

    app = GmApp(indexer=indexer, gm_token=gm_token, auth_secret=auth_secret, admin_wallets=admin_wallets)
    httpd = ThreadingHTTPServer((args.bind, args.port), make_handler(app))
    print(f"[gm-panel] listening on http://{args.bind}:{args.port} userdata={args.userdata_dir} db={args.db_path}", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        indexer.stop_background()
        httpd.server_close()


if __name__ == "__main__":
    main()
