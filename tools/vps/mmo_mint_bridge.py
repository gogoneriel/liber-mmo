#!/usr/bin/env python3
"""
LiberEther MMO <-> LiberWallet Bidirectional Onchain Sync Sidecar.

1. Outbound (Game -> Wallet):
   Watches Godot's Gate-1 ConfigFile queue (`server_mint_grants.cfg`) written by
   `ServerStore.append_mint_grant(...)` whenever an off-chain relic reaches +5,
   and posts HMAC-SHA256 authenticated mint grants to:
     POST https://wallet.liberether.com/api/game/items/mint-grant

2. Inbound (Wallet / Arbitrum One -> Game):
   Discovers all online player wallets from `server_heartbeat_*.cfg` and
   priority sync requests from `server_wallet_sync_req.cfg`, queries:
     POST https://wallet.liberether.com/api/game/items/sync-wallets
   and atomically writes verified `WalletNftClaim` snapshots + minted item keys
   to `server_wallet_nfts.cfg` so all running Godot servers (7777, 7778, 7779)
   live-sync sLETH balances, USD prices, and +5..+20 Arbitrum NFTs without
   relogging and without violating Gate 1 (zero HTTP inside Godot).

Required env:
  LIBER_MMO_AUTH_SECRET     - shared HMAC secret (same as LiberWallet & Godot server)
Optional env:
  LIBER_MINT_GRANTS_PATH    - path to server_mint_grants.cfg
  LIBER_WALLET_BASE_URL     - default https://wallet.liberether.com
  POLL_INTERVAL_SEC         - loop tick interval, default 1
  WALLET_SYNC_INTERVAL_SEC  - passive refresh cadence per online wallet, default 8
"""
import hashlib
import hmac
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "gm-panel"))
import godot_cfg  # noqa: E402

WALLET_RE = re.compile(r"^0x[a-f0-9]{40}$")
KNOWN_PORTS = (7777, 7778, 7779)
MAX_BATCH_WALLETS = 50
PRESENCE_STALE_SEC = 30
SYNC_SNAPSHOT_FILENAME = "server_wallet_nfts.cfg"
SYNC_REQ_FILENAME = "server_wallet_sync_req.cfg"


def sign_body(timestamp_sec: int, raw_body: str, secret: str) -> str:
    msg = f"{timestamp_sec}.{raw_body}".encode("utf-8")
    return hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def normalize_wallet(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    s = raw.strip().lower()
    if s.startswith("w_"):
        s = s[2:]
    return s if WALLET_RE.match(s) else ""


def post_mint_grant(base_url: str, secret: str, grant: dict) -> bool:
    payload = {
        "wallet": grant["wallet"],
        "itemKey": grant["item_key"],
        "characterId": grant.get("character_id", ""),
        "relicLabel": grant.get("relic_label", "Ethereum +5"),
    }
    raw_body = json.dumps(payload, separators=(",", ":"))
    ts = int(time.time())
    sig = sign_body(ts, raw_body, secret)
    url = f"{base_url.rstrip('/')}/api/game/items/mint-grant"
    req = urllib.request.Request(
        url,
        data=raw_body.encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-Liber-Mmo-Timestamp": str(ts),
            "X-Liber-Mmo-Signature": sig,
            "User-Agent": "LiberEtherMintBridge/2.0",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return 200 <= resp.status < 300
    except urllib.error.HTTPError as err:
        print(f"[mint-bridge] HTTP {err.code} for {grant.get('item_key')}: {err.read().decode('utf-8', 'ignore')}", flush=True)
        return False
    except Exception as err:
        print(f"[mint-bridge] request error for {grant.get('item_key')}: {err}", flush=True)
        return False


def post_sync_wallets(base_url: str, secret: str, wallets: list[str]) -> dict[str, Any] | None:
    if not wallets:
        return {"configured": True, "syncedAt": int(time.time()), "wallets": {}}
    payload = {"wallets": wallets}
    raw_body = json.dumps(payload, separators=(",", ":"))
    ts = int(time.time())
    sig = sign_body(ts, raw_body, secret)
    url = f"{base_url.rstrip('/')}/api/game/items/sync-wallets"
    req = urllib.request.Request(
        url,
        data=raw_body.encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-Liber-Mmo-Timestamp": str(ts),
            "X-Liber-Mmo-Signature": sig,
            "User-Agent": "LiberEtherMintBridge/2.0",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            if not (200 <= resp.status < 300):
                return None
            parsed = json.loads(resp.read().decode("utf-8"))
            return parsed if isinstance(parsed, dict) else None
    except urllib.error.HTTPError as err:
        print(f"[wallet-sync] HTTP {err.code} syncing {len(wallets)} wallets: {err.read().decode('utf-8', 'ignore')}", flush=True)
        return None
    except Exception as err:
        print(f"[wallet-sync] request error syncing {len(wallets)} wallets: {err}", flush=True)
        return None


def discover_online_wallets(userdata_dir: Path, now_unix: int, stale_sec: int = PRESENCE_STALE_SEC) -> set[str]:
    wallets: set[str] = set()
    candidates = [userdata_dir / f"server_heartbeat_{p}.cfg" for p in KNOWN_PORTS]
    candidates.append(userdata_dir / "server_heartbeat.cfg")
    for path in candidates:
        if not path.exists():
            continue
        try:
            parsed = godot_cfg.load_cfg(path)
        except Exception:
            continue
        for sec_data in parsed.values():
            if not isinstance(sec_data, dict):
                continue
            updated_at = sec_data.get("updated_at", 0)
            if not isinstance(updated_at, int) or updated_at <= 0 or (now_unix - updated_at) > stale_sec:
                continue
            online = sec_data.get("online", {})
            if not isinstance(online, dict):
                continue
            for entry in online.values():
                if not isinstance(entry, dict):
                    continue
                w = normalize_wallet(entry.get("wallet")) or normalize_wallet(entry.get("account_key"))
                if w:
                    wallets.add(w)
    return wallets


def read_priority_sync_requests(sync_req_path: Path, handled_reqs: dict[str, int]) -> tuple[set[str], dict[str, int]]:
    due: set[str] = set()
    latest_ts: dict[str, int] = {}
    if not sync_req_path.exists():
        return due, latest_ts
    try:
        parsed = godot_cfg.load_cfg(sync_req_path)
    except Exception:
        return due, latest_ts
    requests = parsed.get("requests", {})
    if not isinstance(requests, dict):
        return due, latest_ts
    for raw_key, val in requests.items():
        w = normalize_wallet(raw_key)
        if not w:
            continue
        req_ts = 0
        if isinstance(val, dict):
            raw_ts = val.get("requested_at", 0)
            if isinstance(raw_ts, (int, float)):
                req_ts = int(raw_ts)
        elif isinstance(val, (int, float)):
            req_ts = int(val)
        if req_ts <= 0:
            continue
        latest_ts[w] = req_ts
        if req_ts > handled_reqs.get(w, 0):
            due.add(w)
    return due, latest_ts


def sync_wallets_once(
    userdata_dir: Path,
    base_url: str,
    secret: str,
    handled_reqs: dict[str, int],
    last_synced: dict[str, int],
    passive_interval_sec: int = 8,
    now_unix: int | None = None,
) -> int:
    now = int(time.time()) if now_unix is None else int(now_unix)
    sync_req_path = userdata_dir / SYNC_REQ_FILENAME
    nfts_path = userdata_dir / SYNC_SNAPSHOT_FILENAME

    priority_wallets, req_timestamps = read_priority_sync_requests(sync_req_path, handled_reqs)
    online_wallets = discover_online_wallets(userdata_dir, now)

    to_sync: list[str] = sorted(priority_wallets)
    seen = set(to_sync)
    for w in sorted(online_wallets):
        if w in seen:
            continue
        if (now - last_synced.get(w, 0)) >= passive_interval_sec:
            to_sync.append(w)
            seen.add(w)

    if not to_sync:
        return 0

    existing: dict[str, dict[str, Any]] = {}
    if nfts_path.exists():
        try:
            existing = godot_cfg.load_cfg(nfts_path)
        except Exception:
            existing = {}
    wallet_section = existing.get("wallets", {})
    if not isinstance(wallet_section, dict):
        wallet_section = {}

    updated_count = 0
    for i in range(0, len(to_sync), MAX_BATCH_WALLETS):
        batch = to_sync[i : i + MAX_BATCH_WALLETS]
        resp = post_sync_wallets(base_url, secret, batch)
        if not resp:
            continue
        if resp.get("configured") is not True:
            print("[wallet-sync] LiberWallet items contract is not configured (configured != true); skipping batch", flush=True)
            continue
        if not isinstance(resp.get("wallets"), dict):
            continue
        wallets_map: dict[str, Any] = resp["wallets"]
        for w in batch:
            row = wallets_map.get(w)
            if not isinstance(row, dict) or not row.get("ok"):
                continue
            claim = row.get("claim", "")
            if not isinstance(claim, str) or not claim:
                continue
            synced_at = int(row.get("syncedAt", now) or now)
            raw_keys = row.get("mintedKeys", [])
            minted_keys = [str(k) for k in raw_keys if isinstance(k, str) and k.strip()] if isinstance(raw_keys, list) else []
            wallet_section[w] = {
                "claim": claim,
                "synced_at": synced_at,
                "minted_keys": minted_keys,
                "sleth": int(row.get("slethHundredths", 0) or 0),
                "locked": int(row.get("lockedCount", 0) or 0),
                "unlocked": int(row.get("unlockedCount", 0) or 0),
            }
            last_synced[w] = now
            if w in req_timestamps:
                handled_reqs[w] = max(handled_reqs.get(w, 0), req_timestamps[w])
            updated_count += 1

    if updated_count > 0:
        existing["wallets"] = wallet_section
        existing["meta"] = {"updated_at": now}
        godot_cfg.write_cfg_atomic(nfts_path, existing)
        print(f"[wallet-sync] updated {updated_count} wallet snapshot(s)", flush=True)

    return updated_count


def process_once(grants_path: Path, state_path: Path, base_url: str, secret: str) -> int:
    if not grants_path.exists():
        return 0
    sent_keys = set()
    if state_path.exists():
        try:
            sent_keys = set(json.loads(state_path.read_text(encoding="utf-8")))
        except Exception:
            sent_keys = set()

    parsed = godot_cfg.load_cfg(grants_path)
    grants = parsed.get("grants", {})
    if not isinstance(grants, dict):
        return 0

    delivered = 0
    for key, val in grants.items():
        if key in sent_keys or not isinstance(val, dict):
            continue
        if val.get("sent") is True:
            sent_keys.add(key)
            continue
        if post_mint_grant(base_url, secret, val):
            sent_keys.add(key)
            delivered += 1
            print(f"[mint-bridge] granted +5 mint {key} -> {val.get('wallet')}", flush=True)

    if delivered > 0:
        state_path.parent.mkdir(parents=True, exist_ok=True)
        state_path.write_text(json.dumps(sorted(sent_keys)), encoding="utf-8")
    return delivered


def main() -> int:
    secret = os.environ.get("LIBER_MMO_AUTH_SECRET", "").strip()
    if not secret:
        print("[mint-bridge] LIBER_MMO_AUTH_SECRET is required", file=sys.stderr)
        return 1

    default_cfg = Path.home() / ".local/share/godot/app_userdata/Dungeons and Wars/server_mint_grants.cfg"
    grants_path = Path(os.environ.get("LIBER_MINT_GRANTS_PATH", str(default_cfg)))
    userdata_dir = grants_path.parent
    state_path = grants_path.with_suffix(".sent.json")
    base_url = os.environ.get("LIBER_WALLET_BASE_URL", "https://wallet.liberether.com")
    poll_sec = max(1, int(os.environ.get("POLL_INTERVAL_SEC", "1")))
    wallet_sync_sec = max(3, int(os.environ.get("WALLET_SYNC_INTERVAL_SEC", "8")))

    handled_reqs: dict[str, int] = {}
    last_synced: dict[str, int] = {}

    print(
        f"[mint-bridge] watching {userdata_dir} <-> {base_url} (tick={poll_sec}s, passive_sync={wallet_sync_sec}s)",
        flush=True,
    )
    if "--once" in sys.argv:
        process_once(grants_path, state_path, base_url, secret)
        sync_wallets_once(userdata_dir, base_url, secret, handled_reqs, last_synced, wallet_sync_sec)
        return 0

    while True:
        try:
            process_once(grants_path, state_path, base_url, secret)
        except Exception as err:
            print(f"[mint-bridge] grant loop error: {err}", flush=True)
        try:
            sync_wallets_once(userdata_dir, base_url, secret, handled_reqs, last_synced, wallet_sync_sec)
        except Exception as err:
            print(f"[wallet-sync] sync loop error: {err}", flush=True)
        time.sleep(poll_sec)


if __name__ == "__main__":
    raise SystemExit(main())
