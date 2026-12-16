import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "vps"))
import mmo_mint_bridge  # noqa: E402


class TestMmoMintBridge(unittest.TestCase):
    def test_sign_body_deterministic_hmac_sha256(self):
        sig1 = mmo_mint_bridge.sign_body(1700000000, '{"wallet":"0xabc"}', "super-secret")
        sig2 = mmo_mint_bridge.sign_body(1700000000, '{"wallet":"0xabc"}', "super-secret")
        self.assertEqual(sig1, sig2)
        self.assertEqual(len(sig1), 64)
        self.assertNotEqual(sig1, mmo_mint_bridge.sign_body(1700000001, '{"wallet":"0xabc"}', "super-secret"))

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


if __name__ == "__main__":
    unittest.main()
