#!/usr/bin/env python3
"""
LiberEther MMO -> LiberWallet +5 NFT Mint Grant Sidecar.

Watches Godot's Gate-1 ConfigFile queue (`server_mint_grants.cfg`) written by
`ServerStore.append_mint_grant(...)` whenever an off-chain relic reaches +5,
and posts HMAC-SHA256 authenticated mint grants to:
  POST https://wallet.liberether.com/api/game/items/mint-grant

Required env:
  LIBER_MMO_AUTH_SECRET   - shared HMAC secret (same as LiberWallet & Godot server)
Optional env:
  LIBER_MINT_GRANTS_PATH  - path to server_mint_grants.cfg
  LIBER_WALLET_BASE_URL   - default https://wallet.liberether.com
  POLL_INTERVAL_SEC       - default 3
"""
import hashlib
import hmac
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "gm-panel"))
import godot_cfg  # noqa: E402


def sign_body(timestamp_sec: int, raw_body: str, secret: str) -> str:
    msg = f"{timestamp_sec}.{raw_body}".encode("utf-8")
    return hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()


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
            "User-Agent": "LiberEtherMintBridge/1.0",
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

    default_cfg = Path.home() / ".local/share/godot/app_userdata/LiberEther MMO/server_mint_grants.cfg"
    grants_path = Path(os.environ.get("LIBER_MINT_GRANTS_PATH", str(default_cfg)))
    state_path = grants_path.with_suffix(".sent.json")
    base_url = os.environ.get("LIBER_WALLET_BASE_URL", "https://wallet.liberether.com")
    poll_sec = max(1, int(os.environ.get("POLL_INTERVAL_SEC", "3")))

    print(f"[mint-bridge] watching {grants_path} -> {base_url}", flush=True)
    if "--once" in sys.argv:
        process_once(grants_path, state_path, base_url, secret)
        return 0

    while True:
        try:
            process_once(grants_path, state_path, base_url, secret)
        except Exception as err:
            print(f"[mint-bridge] loop error: {err}", flush=True)
        time.sleep(poll_sec)


if __name__ == "__main__":
    raise SystemExit(main())
