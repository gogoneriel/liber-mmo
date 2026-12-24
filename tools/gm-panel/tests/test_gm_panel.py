import base64
import hashlib
import hmac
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

from godot_cfg import dump_cfg, load_cfg, parse_cfg, write_cfg_atomic
from indexer import GmIndexer, snapshot_diff
from server import GmApp, make_handler, verify_auth_ticket


class GodotCfgTests(unittest.TestCase):
    def test_roundtrip_nested_godot_variant(self) -> None:
        sample = {
            "w_owner": {
                "slots": [
                    {
                        "id": "c2",
                        "name": "Erza",
                        "faction": "drakhar",
                        "class": "warrior",
                        "level": 5,
                        "exp": 12,
                        "gold": 450,
                        "eth_equipped": {"refine": 7, "element": "fire", "sleth": 80},
                        "inventory": [{"uid": "u1", "item_id": "iron_blade", "rarity": "rare", "slot": "weapon"}],
                        "hide_helmet": False,
                        "note": 'Line1\n"Quoted"\\Slash',
                    }
                ]
            }
        }
        txt = dump_cfg(sample)
        parsed = parse_cfg(txt)
        self.assertEqual(parsed["w_owner"]["slots"][0]["name"], "Erza")
        self.assertEqual(parsed["w_owner"]["slots"][0]["level"], 5)
        self.assertEqual(parsed["w_owner"]["slots"][0]["note"], 'Line1\n"Quoted"\\Slash')
        self.assertFalse(parsed["w_owner"]["slots"][0]["hide_helmet"])

    def test_parse_godot_constructors(self) -> None:
        raw = '[s]\npos=Vector3(1.5, 2, -3.25)\ntags=PackedStringArray("a", "b")\n'
        parsed = parse_cfg(raw)
        self.assertEqual(parsed["s"]["pos"]["__type__"], "Vector3")
        self.assertEqual(parsed["s"]["tags"], ["a", "b"])


class IndexerAndApiTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.userdata = self.root / "userdata"
        self.userdata.mkdir()
        self.db_path = self.root / "gm_panel.db"

        # Seed realistic Godot ConfigFiles (including Erza at Lv 1).
        write_cfg_atomic(
            self.userdata / "server_roster.cfg",
            {
                "w_owner": {
                    "slots": [
                        {
                            "id": "c1",
                            "name": "Fernando",
                            "faction": "drakhar",
                            "class": "assassin",
                            "level": 3,
                            "exp": 10,
                            "gold": 120,
                            "eth_shards": 4,
                            "safeguards": 1,
                            "best_floor": 2,
                            "zone_id": "castle",
                            "equipment": {},
                            "inventory": [],
                            "materials": {},
                            "potions": {},
                            "eth_equipped": {},
                            "eth_spares": [],
                        },
                        {
                            "id": "c2",
                            "name": "Erza",
                            "faction": "drakhar",
                            "class": "warrior",
                            "level": 1,
                            "exp": 0,
                            "gold": 50,
                            "eth_shards": 0,
                            "safeguards": 0,
                            "best_floor": 1,
                            "zone_id": "castle",
                            "equipment": {},
                            "inventory": [],
                            "materials": {},
                            "potions": {},
                            "eth_equipped": {},
                            "eth_spares": [],
                        },
                    ]
                }
            },
        )
        write_cfg_atomic(
            self.userdata / "server_economy.cfg",
            {"economy": {"castle_box": 800, "sleth_staker_pool": 240}},
        )
        for port in (7777, 7778, 7779):
            write_cfg_atomic(
                self.userdata / f"server_heartbeat_{port}.cfg",
                {f"port_{port}": {"port": port, "updated_at": 1700000198, "online": {}}},
            )
        write_cfg_atomic(
            self.userdata / "server_bug_reports.cfg",
            {
                "tickets": {
                    "bug_100": {
                        "ticket_id": "bug_100",
                        "status": "open",
                        "created_at": 1700000100,
                        "updated_at": 1700000100,
                        "account_key": "w_owner",
                        "char_id": "c2",
                        "char_name": "Erza",
                        "category": "level_progress",
                        "title": "Erza reverted to Lv 1",
                        "body": "Leveled Erza to Lv 5 and came back Lv 1.",
                        "snapshot": {"level": 1, "gold": 50},
                        "screenshot_b64": "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AVN//2Q==",
                    }
                }
            },
        )

        self.indexer = GmIndexer(self.userdata, self.db_path)
        self.indexer.scan_once(now_unix=1700000200)
        self.token = "test-gm-secret-token"
        self.auth_secret = "wallet-hmac-secret"
        self.app = GmApp(
            self.indexer,
            gm_token=self.token,
            auth_secret=self.auth_secret,
            admin_wallets={"0x1111111111111111111111111111111111111111"},
        )
        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.app))
        self.port = self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self) -> None:
        self.httpd.shutdown()
        self.httpd.server_close()
        self.tmp.cleanup()

    def _req(self, path: str, method: str = "GET", body: dict | None = None, auth: bool = True) -> tuple[int, dict]:
        url = f"http://127.0.0.1:{self.port}{path}"
        headers = {"Content-Type": "application/json"}
        if auth:
            headers["Authorization"] = f"Bearer {self.token}"
        data = json.dumps(body).encode("utf-8") if body is not None else None
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            return exc.code, json.loads(exc.read().decode("utf-8"))

    def test_auth_required_and_ticket_verify(self) -> None:
        code, _ = self._req("/api/overview", auth=False)
        self.assertEqual(code, 401)
        code, data = self._req("/api/overview", auth=True)
        self.assertEqual(code, 200)
        self.assertEqual(data["totals"]["characters"], 2)
        self.assertEqual(data["economy"]["castle_box"], 800)
        for p in ("7777", "7778", "7779"):
            self.assertIn(p, data["servers"])
            self.assertTrue(data["servers"][p]["alive"])

        # Verify LiberWallet HMAC ticket auth for admin wallet
        payload = {"w": "0x1111111111111111111111111111111111111111", "te": int(time.time()) + 300}
        b64 = base64.urlsafe_b64encode(json.dumps(payload).encode("utf-8")).decode("ascii").rstrip("=")
        sig = hmac.new(self.auth_secret.encode("utf-8"), f"v1.{b64}".encode("utf-8"), hashlib.sha256).hexdigest()
        wallet = verify_auth_ticket(f"v1.{b64}.{sig}", self.auth_secret, self.app.admin_wallets)
        self.assertEqual(wallet, "0x1111111111111111111111111111111111111111")

    def test_audit_ingestion_dedupe_and_snapshots_diff(self) -> None:
        line = 'LIBER_AUDIT {"ts":1700000300,"port":7777,"account_key":"w_owner","char_id":"c2","char_name":"Erza","kind":"level_change","reason":"gm","delta":{"from_level":1,"to_level":5},"after":{"level":5}}'
        self.assertTrue(self.indexer.ingest_audit_line(line))
        self.assertFalse(self.indexer.ingest_audit_line(line))  # idempotent dedupe

        # Simulate Erza leveling to 5 and rescanning to create a second snapshot
        roster = load_cfg(self.userdata / "server_roster.cfg")
        roster["w_owner"]["slots"][1]["level"] = 5
        roster["w_owner"]["slots"][1]["gold"] = 300
        write_cfg_atomic(self.userdata / "server_roster.cfg", roster)
        stats = self.indexer.scan_once(now_unix=1700000350)
        self.assertEqual(stats["snapshots_added"], 1)

        code, detail = self._req("/api/characters/w_owner/c2")
        self.assertEqual(code, 200)
        self.assertEqual(detail["character"]["level"], 5)
        self.assertEqual(len(detail["snapshots"]), 2)
        snaps = detail["snapshots"]
        code, diff_res = self._req(f"/api/characters/w_owner/c2/snapshots?diff_a={snaps[1]['id']}&diff_b={snaps[0]['id']}")
        self.assertEqual(code, 200)
        fields = {d["field"] for d in diff_res["diffs"]}
        self.assertIn("level", fields)
        self.assertIn("gold", fields)

    def test_gm_action_queue_receipt_and_bug_resolve(self) -> None:
        # Missing reason rejected
        code, _ = self._req(
            "/api/gm/actions",
            method="POST",
            body={"account_key": "w_owner", "char_id": "c2", "type": "set_level_exp", "reason": "", "params": {"level": 5}},
        )
        self.assertEqual(code, 400)

        # Valid GM action queued into server_gm_queue.cfg
        code, res = self._req(
            "/api/gm/actions",
            method="POST",
            body={
                "account_key": "w_owner",
                "char_id": "c2",
                "type": "set_level_exp",
                "reason": "Restore Erza Lv 5",
                "params": {"level": 5, "exp": 0},
            },
        )
        self.assertEqual(code, 201)
        aid = res["action"]["action_id"]
        qcfg = load_cfg(self.userdata / "server_gm_queue.cfg")
        self.assertIn(aid, qcfg["actions"])

        # Simulate Godot writing receipt to server_gm_receipts.cfg
        write_cfg_atomic(
            self.userdata / "server_gm_receipts.cfg",
            {
                "receipts": {
                    aid: {
                        "action_id": aid,
                        "status": "applied",
                        "applied_at": 1700000400,
                        "applied_port": 7777,
                        "result_summary": "Level 1 -> 5 (XP 0)",
                        "result_error": "",
                    }
                }
            },
        )
        stats = self.indexer.scan_once(now_unix=1700000410)
        self.assertEqual(stats["receipts_synced"], 1)

        code, actions = self._req("/api/gm/actions")
        self.assertEqual(code, 200)
        self.assertEqual(actions["items"][0]["status"], "applied")

        # change_nation validates faction and queues cleanly
        code, _ = self._req(
            "/api/gm/actions",
            method="POST",
            body={
                "account_key": "w_owner",
                "char_id": "c2",
                "type": "change_nation",
                "reason": "Invalid nation check",
                "params": {"faction": "bogus"},
            },
        )
        self.assertEqual(code, 400)

        code, cn_res = self._req(
            "/api/gm/actions",
            method="POST",
            body={
                "account_key": "w_owner",
                "char_id": "c2",
                "type": "change_nation",
                "reason": "Move Erza to Arbone",
                "params": {"faction": "aethor"},
            },
        )
        self.assertEqual(code, 201)
        cn_aid = cn_res["action"]["action_id"]
        qcfg_cn = load_cfg(self.userdata / "server_gm_queue.cfg")
        self.assertEqual(qcfg_cn["actions"][cn_aid]["params"]["faction"], "aethor")

        # Bug list reports has_screenshot=True and screenshot endpoint streams JPEG bytes
        code, bugs_res = self._req("/api/bugs")
        self.assertEqual(code, 200)
        self.assertEqual(len(bugs_res["items"]), 1)
        self.assertTrue(bugs_res["items"][0]["has_screenshot"])
        self.assertNotIn("screenshot_b64", bugs_res["items"][0])

        req = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/bugs/bug_100/screenshot",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        with urllib.request.urlopen(req, timeout=5) as resp:
            self.assertEqual(resp.status, 200)
            self.assertEqual(resp.headers.get("Content-Type"), "image/jpeg")
            raw_img = resp.read()
            self.assertTrue(raw_img.startswith(b"\xff\xd8\xff"))

        # Resolve bug ticket & notify player
        code, bres = self._req(
            "/api/bugs/bug_100/resolve",
            method="POST",
            body={"status": "resolved", "resolution_note": "Restored Erza to Lv 5!", "notify_player": True},
        )
        self.assertEqual(code, 200)
        self.assertEqual(bres["status"], "resolved")
        self.assertIsNotNone(bres["notice_action"])

    def test_bug_clip_indexing_video_endpoint_and_quests_category(self) -> None:
        sample_jpg = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AVN//2Q=="
        clip_payload = json.dumps({"fps": 4, "w": 426, "h": 240, "frames": [sample_jpg, sample_jpg]})
        bugs_cfg = load_cfg(self.userdata / "server_bug_reports.cfg")
        bugs_cfg["tickets"]["bug_101"] = {
            "ticket_id": "bug_101",
            "status": "open",
            "created_at": 1700000150,
            "updated_at": 1700000150,
            "account_key": "w_owner",
            "char_id": "c2",
            "char_name": "Erza",
            "category": "quests",
            "title": "Lower Mines quest compass",
            "body": "Clip shows stairs indicator on floor 2.",
            "snapshot": {"zone_id": "dungeon_lower_mines", "dungeon_floor": 2, "player_pos": {"x": 1.0, "y": 0.0, "z": 2.0}},
            "screenshot_b64": sample_jpg,
            "has_video": True,
            "video_frames": 2,
            "video_fps": 4,
        }
        write_cfg_atomic(self.userdata / "server_bug_reports.cfg", bugs_cfg)
        write_cfg_atomic(
            self.userdata / "server_bug_clips.cfg",
            {
                "clips": {
                    "bug_101": {
                        "ticket_id": "bug_101",
                        "created_at": 1700000150,
                        "clip_json": clip_payload,
                    }
                }
            },
        )
        stats = self.indexer.scan_once(now_unix=1700000500)
        self.assertEqual(stats["bugs_added"], 1)
        self.assertEqual(stats["clips_synced"], 1)

        # Category filter returns only the quests ticket with video metadata (no inline video_json)
        code, q_bugs = self._req("/api/bugs?category=quests")
        self.assertEqual(code, 200)
        self.assertEqual(len(q_bugs["items"]), 1)
        item = q_bugs["items"][0]
        self.assertEqual(item["ticket_id"], "bug_101")
        self.assertTrue(item["has_video"])
        self.assertEqual(item["video_frames"], 2)
        self.assertEqual(item["video_fps"], 4)
        self.assertNotIn("video_json", item)

        # /api/bugs/<id>/video returns frames JSON; ticket without video returns 404
        code, v_res = self._req("/api/bugs/bug_101/video")
        self.assertEqual(code, 200)
        self.assertEqual(v_res["fps"], 4)
        self.assertEqual(len(v_res["frames"]), 2)

        code_404, _ = self._req("/api/bugs/bug_100/video")
        self.assertEqual(code_404, 404)


if __name__ == "__main__":
    unittest.main()
