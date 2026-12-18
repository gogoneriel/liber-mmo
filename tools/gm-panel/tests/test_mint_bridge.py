import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "vps"))
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import godot_cfg  # noqa: E402
import mmo_mint_bridge  # noqa: E402


class TestMmoMintBridge(unittest.TestCase):
    def test_sign_body_deterministic_hmac_sha256(self):
        sig1 = mmo_mint_bridge.sign_body(1700000000, '{"wallet":"0xabc"}', "super-secret")
        sig2 = mmo_mint_bridge.sign_body(1700000000, '{"wallet":"0xabc"}', "super-secret")
        self.assertEqual(sig1, sig2)
        self.assertEqual(len(sig1), 64)
        self.assertNotEqual(sig1, mmo_mint_bridge.sign_body(1700000001, '{"wallet":"0xabc"}', "super-secret"))

    def test_normalize_wallet_strips_prefix_and_validates(self):
        w = "0x65b5de0251f553b2208762a4724303e750294d96"
        self.assertEqual(mmo_mint_bridge.normalize_wallet("w_" + w.upper()), w)
        self.assertEqual(mmo_mint_bridge.normalize_wallet("  " + w + " "), w)
        self.assertEqual(mmo_mint_bridge.normalize_wallet("l_guest"), "")
        self.assertEqual(mmo_mint_bridge.normalize_wallet("0x1234"), "")

    def test_process_once_sends_unsent_grants_and_persists_state(self):
        with tempfile.TemporaryDirectory() as td:
            grants_path = Path(td) / "server_mint_grants.cfg"
            state_path = Path(td) / "server_mint_grants.sent.json"
            grants_path.write_text(
                '[grants]\n\n'
                'eth_abc={\n'
                '"char_id": "c1",\n'
                '"created_at": 1700000000,\n'
                '"item_key": "eth_abc",\n'
                '"relic_label": "Ethereum +5",\n'
                '"sent": false,\n'
                '"wallet": "0x0000000000000000000000000000000000000042"\n'
                '}\n',
                encoding="utf-8",
            )
            calls = []

            def fake_post(base_url, secret, grant):
                calls.append((base_url, secret, grant["item_key"], grant["wallet"]))
                return True

            with mock.patch.object(mmo_mint_bridge, "post_mint_grant", side_effect=fake_post):
                first = mmo_mint_bridge.process_once(grants_path, state_path, "https://wallet.liberether.com", "sec")
                second = mmo_mint_bridge.process_once(grants_path, state_path, "https://wallet.liberether.com", "sec")

            self.assertEqual(first, 1)
            self.assertEqual(second, 0)
            self.assertEqual(len(calls), 1)
            self.assertEqual(calls[0][2], "eth_abc")
            self.assertEqual(json.loads(state_path.read_text(encoding="utf-8")), ["eth_abc"])

    def test_discover_online_wallets_reads_fresh_heartbeats_only(self):
        w1 = "0x0000000000000000000000000000000000000001"
        w2 = "0x0000000000000000000000000000000000000002"
        w_stale = "0x0000000000000000000000000000000000000003"
        with tempfile.TemporaryDirectory() as td:
            ud = Path(td)
            godot_cfg.write_cfg_atomic(
                ud / "server_heartbeat_7777.cfg",
                {
                    "port_7777": {
                        "port": 7777,
                        "updated_at": 1000,
                        "online": {
                            f"w_{w1}:c1": {"account_key": f"w_{w1}", "char_id": "c1", "port": 7777},
                        },
                    }
                },
            )
            godot_cfg.write_cfg_atomic(
                ud / "server_heartbeat_7778.cfg",
                {
                    "port_7778": {
                        "port": 7778,
                        "updated_at": 1005,
                        "online": {
                            f"w_{w2}:c2": {"account_key": f"w_{w2}", "wallet": w2, "char_id": "c2", "port": 7778},
                        },
                    }
                },
            )
            godot_cfg.write_cfg_atomic(
                ud / "server_heartbeat_7779.cfg",
                {
                    "port_7779": {
                        "port": 7779,
                        "updated_at": 900,  # stale (>30s)
                        "online": {
                            f"w_{w_stale}:c3": {"account_key": f"w_{w_stale}", "char_id": "c3", "port": 7779},
                        },
                    }
                },
            )
            found = mmo_mint_bridge.discover_online_wallets(ud, now_unix=1010)
            self.assertEqual(found, {w1, w2})

    def test_sync_wallets_once_serves_priority_and_preserves_prior_on_error(self):
        w1 = "0x0000000000000000000000000000000000000011"
        w2 = "0x0000000000000000000000000000000000000022"
        with tempfile.TemporaryDirectory() as td:
            ud = Path(td)
            godot_cfg.write_cfg_atomic(
                ud / "server_heartbeat_7778.cfg",
                {
                    "port_7778": {
                        "port": 7778,
                        "updated_at": 2000,
                        "online": {
                            f"w_{w1}:c1": {"account_key": f"w_{w1}", "wallet": w1, "char_id": "c1"},
                            f"w_{w2}:c2": {"account_key": f"w_{w2}", "wallet": w2, "char_id": "c2"},
                        },
                    }
                },
            )
            godot_cfg.write_cfg_atomic(
                ud / "server_wallet_sync_req.cfg",
                {"requests": {w1: {"requested_at": 2001}}},
            )

            handled: dict[str, int] = {}
            last_synced: dict[str, int] = {}
            batches: list[list[str]] = []

            def fake_sync(base_url, secret, wallets):
                batches.append(list(wallets))
                return {
                    "configured": True,
                    "syncedAt": 2002,
                    "wallets": {
                        w1: {
                            "ok": True,
                            "claim": "v1.claim1.sig",
                            "syncedAt": 2002,
                            "mintedKeys": ["key1"],
                            "slethHundredths": 5712,
                            "lockedCount": 1,
                            "unlockedCount": 0,
                        },
                        w2: {"ok": False, "error": "rpc_unavailable", "syncedAt": 2002},
                    },
                }

            with mock.patch.object(mmo_mint_bridge, "post_sync_wallets", side_effect=fake_sync):
                updated = mmo_mint_bridge.sync_wallets_once(
                    ud, "https://wallet.liberether.com", "sec", handled, last_synced, passive_interval_sec=8, now_unix=2002
                )
            self.assertEqual(updated, 1)
            self.assertEqual(batches[0][0], w1)  # priority wallet first
            self.assertEqual(handled[w1], 2001)
            self.assertEqual(last_synced[w1], 2002)
            self.assertNotIn(w2, last_synced)

            snap = godot_cfg.load_cfg(ud / "server_wallet_nfts.cfg")
            self.assertEqual(snap["wallets"][w1]["claim"], "v1.claim1.sig")
            self.assertEqual(snap["wallets"][w1]["synced_at"], 2002)
            self.assertEqual(snap["wallets"][w1]["minted_keys"], ["key1"])
            self.assertEqual(snap["wallets"][w1]["sleth"], 5712)

            # A second call within passive_interval_sec skips w1 (already handled),
            # but still retries w2 which failed transiently!
            with mock.patch.object(mmo_mint_bridge, "post_sync_wallets", return_value={"configured": True, "syncedAt": 2005, "wallets": {w2: {"ok": True, "claim": "v1.claim2.sig", "syncedAt": 2005, "mintedKeys": [], "slethHundredths": 0, "lockedCount": 0, "unlockedCount": 0}}}) as mocked:
                updated2 = mmo_mint_bridge.sync_wallets_once(
                    ud, "https://wallet.liberether.com", "sec", handled, last_synced, passive_interval_sec=8, now_unix=2005
                )
            self.assertEqual(updated2, 1)
            self.assertEqual(mocked.call_args[0][2], [w2])
            snap2 = godot_cfg.load_cfg(ud / "server_wallet_nfts.cfg")
            self.assertIn(w1, snap2["wallets"])
            self.assertIn(w2, snap2["wallets"])

    def test_sync_wallets_once_ignores_unconfigured_response_without_wiping_state(self):
        w1 = "0x0000000000000000000000000000000000000033"
        with tempfile.TemporaryDirectory() as td:
            ud = Path(td)
            godot_cfg.write_cfg_atomic(
                ud / "server_heartbeat_7777.cfg",
                {
                    "port_7777": {
                        "port": 7777,
                        "updated_at": 3000,
                        "online": {f"w_{w1}:c1": {"account_key": f"w_{w1}", "wallet": w1}},
                    }
                },
            )
            godot_cfg.write_cfg_atomic(
                ud / "server_wallet_nfts.cfg",
                {"wallets": {w1: {"claim": "v1.existing.sig", "synced_at": 2900, "minted_keys": []}}},
            )
            handled: dict[str, int] = {}
            last_synced: dict[str, int] = {}
            with mock.patch.object(
                mmo_mint_bridge,
                "post_sync_wallets",
                return_value={"configured": False, "syncedAt": 3001, "slethPriceUsd": None, "wallets": {}},
            ):
                updated = mmo_mint_bridge.sync_wallets_once(
                    ud, "https://wallet.liberether.com", "sec", handled, last_synced, passive_interval_sec=8, now_unix=3001
                )
            self.assertEqual(updated, 0)
            self.assertNotIn(w1, last_synced)
            snap = godot_cfg.load_cfg(ud / "server_wallet_nfts.cfg")
            self.assertEqual(snap["wallets"][w1]["claim"], "v1.existing.sig")


if __name__ == "__main__":
    unittest.main()
