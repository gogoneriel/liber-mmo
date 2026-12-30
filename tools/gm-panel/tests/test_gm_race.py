import json
import sys
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path

PANEL_DIR = Path(__file__).resolve().parents[1]
if str(PANEL_DIR) not in sys.path:
    sys.path.insert(0, str(PANEL_DIR))

import gm_race
from godot_cfg import write_cfg_atomic
from indexer import GmIndexer
from server import GmApp, make_handler


class GmRaceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.userdata = self.root / "userdata"
        self.userdata.mkdir()
        self.db_path = self.root / "gm_panel.db"
        self._orig_start = gm_race.START_UNIX
        self._orig_end = gm_race.END_UNIX
        now = int(time.time())
        gm_race.START_UNIX = now - 3600
        gm_race.END_UNIX = now + 100 * 86400

        write_cfg_atomic(
            self.userdata / "server_roster.cfg",
            {
                "w_alpha": {
                    "slots": [
                        {
                            "id": "c1",
                            "name": "High",
                            "faction": "aethor",
                            "class": "paladin",
                            "level": 10,
                            "gold": 200,
                            "best_floor": 4,
                            "quests": {"eth_shards_1": {"progress": 10, "claimed": True}},
                            "npc_quests": {"q1": {"status": "completed", "completions": 1}},
                        },
                        {
                            "id": "c2",
                            "name": "Alt",
                            "faction": "uni",
                            "class": "archer",
                            "level": 4,
                            "gold": 20,
                            "best_floor": 1,
                            "quests": {},
                            "npc_quests": {},
                        },
                    ]
                },
                "w_beta": {
                    "slots": [
                        {
                            "id": "c3",
                            "name": "climber",
                            "faction": "drakhar",
                            "class": "warrior",
                            "level": 8,
                            "gold": 80,
                            "best_floor": 3,
                            "quests": {},
                            "npc_quests": {},
                        }
                    ]
                },
                "w_gamma": {
                    "slots": [
                        {
                            "id": "c4",
                            "name": "Helper",
                            "faction": "uni",
                            "class": "white_mage",
                            "level": 6,
                            "gold": 40,
                            "best_floor": 2,
                            "quests": {},
                            "npc_quests": {},
                        }
                    ]
                },
            },
        )
        write_cfg_atomic(self.userdata / "server_economy.cfg", {"economy": {"castle_box": 0, "sleth_staker_pool": 0}})
        write_cfg_atomic(self.userdata / "server_bug_reports.cfg", {"tickets": {}})
        self.indexer = GmIndexer(self.userdata, self.db_path)
        self.indexer.scan_once(now_unix=gm_race.START_UNIX - 10)
        self.token = "owner-token"
        self.app = GmApp(self.indexer, gm_token=self.token)
        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.app))
        self.port = self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self) -> None:
        self.httpd.shutdown()
        self.httpd.server_close()
        gm_race.START_UNIX = self._orig_start
        gm_race.END_UNIX = self._orig_end
        self.tmp.cleanup()

    def _req(self, path: str, method: str = "GET", body: dict | None = None, token: str | None = "owner") -> tuple[int, dict]:
        url = f"http://127.0.0.1:{self.port}{path}"
        headers = {"Content-Type": "application/json"}
        if token == "owner":
            headers["Authorization"] = f"Bearer {self.token}"
        elif token:
            headers["Authorization"] = f"Bearer {token}"
        data = json.dumps(body).encode("utf-8") if body is not None else None
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            return exc.code, json.loads(exc.read().decode("utf-8"))

    def _advance_progress(self) -> None:
        roster = {
            "w_alpha": {
                "slots": [
                    {
                        "id": "c1",
                        "name": "High",
                        "faction": "aethor",
                        "class": "paladin",
                        "level": 14,
                        "gold": 50,
                        "best_floor": 7,
                        "quests": {
                            "eth_shards_1": {"progress": 10, "claimed": True},
                            "eth_forge_1": {"progress": 1, "claimed": True},
                        },
                        "npc_quests": {
                            "q1": {"status": "completed", "completions": 1},
                            "q2": {"status": "completed", "completions": 1},
                        },
                    },
                    {
                        "id": "c2",
                        "name": "Alt",
                        "faction": "uni",
                        "class": "archer",
                        "level": 5,
                        "gold": 20,
                        "best_floor": 1,
                    },
                ]
            },
            "w_beta": {
                "slots": [
                    {
                        "id": "c3",
                        "name": "climber",
                        "faction": "drakhar",
                        "class": "warrior",
                        "level": 12,
                        "gold": 400,
                        "best_floor": 9,
                    }
                ]
            },
            "w_gamma": {
                "slots": [
                    {
                        "id": "c4",
                        "name": "Helper",
                        "faction": "uni",
                        "class": "white_mage",
                        "level": 9,
                        "gold": 90,
                        "best_floor": 5,
                    }
                ]
            },
        }
        write_cfg_atomic(self.userdata / "server_roster.cfg", roster)
        write_cfg_atomic(
            self.userdata / "server_bug_reports.cfg",
            {
                "tickets": {
                    "bug_race": {
                        "ticket_id": "bug_race",
                        "status": "open",
                        "created_at": gm_race.START_UNIX + 50,
                        "updated_at": gm_race.START_UNIX + 50,
                        "account_key": "w_gamma",
                        "char_id": "c4",
                        "char_name": "Helper",
                        "category": "quests",
                        "title": "Quest compass",
                        "body": "Compass stuck",
                    }
                }
            },
        )

    def test_snapshot_delta_one_char_per_account_and_public_privacy(self) -> None:
        self.indexer.scan_once(now_unix=gm_race.START_UNIX)
        self._advance_progress()
        # Peak gold: High reached 900 then spent down to 50.
        roster = json.loads(json.dumps({
            "w_alpha": {
                "slots": [
                    {
                        "id": "c1",
                        "name": "High",
                        "faction": "aethor",
                        "class": "paladin",
                        "level": 14,
                        "gold": 900,
                        "best_floor": 7,
                        "quests": {
                            "eth_shards_1": {"progress": 10, "claimed": True},
                            "eth_forge_1": {"progress": 1, "claimed": True},
                        },
                        "npc_quests": {
                            "q1": {"status": "completed", "completions": 1},
                            "q2": {"status": "completed", "completions": 1},
                        },
                    }
                ]
            }
        }))
        # Keep other accounts from the previous write by scanning twice.
        self.indexer.scan_once(now_unix=gm_race.START_UNIX + 20)
        write_cfg_atomic(self.userdata / "server_roster.cfg", {
            **{
                "w_beta": {"slots": [{"id": "c3", "name": "climber", "faction": "drakhar", "class": "warrior", "level": 12, "gold": 400, "best_floor": 9}]},
                "w_gamma": {"slots": [{"id": "c4", "name": "Helper", "faction": "uni", "class": "white_mage", "level": 9, "gold": 90, "best_floor": 5}]},
            },
            **roster,
        })
        self.indexer.scan_once(now_unix=gm_race.START_UNIX + 30)
        spent = roster["w_alpha"]["slots"][0]
        spent["gold"] = 50
        write_cfg_atomic(self.userdata / "server_roster.cfg", {
            "w_alpha": roster["w_alpha"],
            "w_beta": {"slots": [{"id": "c3", "name": "climber", "faction": "drakhar", "class": "warrior", "level": 12, "gold": 400, "best_floor": 9}]},
            "w_gamma": {"slots": [{"id": "c4", "name": "Helper", "faction": "uni", "class": "white_mage", "level": 9, "gold": 90, "best_floor": 5}]},
        })
        self.indexer.scan_once(now_unix=gm_race.START_UNIX + 40)

        code, payload = self._req("/api/public/gm-race", token=None)
        self.assertEqual(code, 200)
        self.assertEqual(payload["phase"], "season")
        names = [row["name"] for row in payload["board"]]
        self.assertIn("High", names)
        self.assertNotIn("Alt", names)  # same account, lower score
        blob = json.dumps(payload)
        self.assertNotIn("w_alpha", blob)
        self.assertNotIn("account_key", blob)
        self.assertNotIn("slot_json", blob)
        high = next(row for row in payload["board"] if row["name"] == "High")
        self.assertGreaterEqual(high["gold_delta"], 700)
        self.assertEqual(high["nation"], "Arbone")

    def test_gm_grants_do_not_count(self) -> None:
        self.indexer.scan_once(now_unix=gm_race.START_UNIX)
        roster = {
            "w_beta": {
                "slots": [
                    {
                        "id": "c3",
                        "name": "climber",
                        "faction": "drakhar",
                        "class": "warrior",
                        "level": 18,
                        "gold": 80,
                        "best_floor": 3,
                    }
                ]
            }
        }
        write_cfg_atomic(self.userdata / "server_roster.cfg", roster)
        line = (
            'LIBER_AUDIT {"ts":%d,"port":7777,"account_key":"w_beta","char_id":"c3",'
            '"char_name":"climber","kind":"level_change","reason":"gm",'
            '"delta":{"from_level":8,"to_level":18},"after":{"level":18}}'
            % (gm_race.START_UNIX + 15)
        )
        self.assertTrue(self.indexer.ingest_audit_line(line))
        self.indexer.scan_once(now_unix=gm_race.START_UNIX + 20)
        conn = self.indexer.connect()
        try:
            gm_race.tick(conn, gm_race.START_UNIX + 20)
            ranked = gm_race.ranked_accounts(conn)
        finally:
            conn.close()
        climber = next(row for row in ranked if row["name"] == "climber")
        self.assertEqual(climber["level_delta"], 0)

    def test_freeze_lottery_confirm_and_limited_gm(self) -> None:
        self.indexer.scan_once(now_unix=gm_race.START_UNIX)
        self._advance_progress()
        self.indexer.scan_once(now_unix=gm_race.START_UNIX + 80)
        gm_race.END_UNIX = int(time.time()) - 1
        self.indexer.scan_once(now_unix=int(time.time()))
        code, payload = self._req("/api/public/gm-race", token=None)
        self.assertEqual(code, 200)
        self.assertEqual(payload["phase"], "result")
        self.assertEqual(len(payload["finalists"]), 3)
        self.assertIsNotNone(payload["lottery"])
        winner = payload["lottery"]["winner_name"]
        self.assertIn(winner, payload["lottery"]["names"])
        seed = payload["lottery"]["seed"]
        self.assertEqual(len(seed), 64)

        code, denied = self._req("/api/gm-race/confirm", method="POST", body={}, token=None)
        self.assertEqual(code, 401)

        code, confirmed = self._req("/api/gm-race/confirm", method="POST", body={})
        self.assertEqual(code, 200)
        limited = confirmed["limited_token"]
        self.assertTrue(limited)
        self.assertEqual(confirmed["winner_name"], winner)

        code, overview = self._req("/api/overview", token=limited)
        self.assertEqual(code, 403)
        code, bugs = self._req("/api/bugs", token=limited)
        self.assertEqual(code, 200)
        code, notice = self._req(
            "/api/gm/actions",
            method="POST",
            token=limited,
            body={
                "account_key": "w_beta",
                "char_id": "c3",
                "type": "set_level_exp",
                "reason": "should fail",
                "params": {"level": 20},
            },
        )
        self.assertEqual(code, 403)
        code, ok_notice = self._req(
            "/api/gm/actions",
            method="POST",
            token=limited,
            body={
                "account_key": "w_beta",
                "char_id": "c3",
                "type": "send_notice",
                "reason": "race notice",
                "params": {"message": "Hello tester"},
            },
        )
        self.assertEqual(code, 201)
        redraw = gm_race.lottery_draw(int(payload["lottery"]["freeze_ts"]), payload["lottery"]["names"])
        self.assertEqual(redraw["seed"], seed)
        self.assertEqual(redraw["winner_name"], winner)


if __name__ == "__main__":
    unittest.main()
