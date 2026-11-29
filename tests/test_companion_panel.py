import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from contextlib import redirect_stdout
from http.client import HTTPConnection
from io import StringIO
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import cli, panel
from goldpilot_app.store import Store

START = 1795795200


class PanelServerTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="goldpilot-test-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.home = self.root / "data"
        self.home.mkdir()
        cli.save_config(self.home, {"game": str(self.root / "game"), "region": "eu", "houses": {"Alliance": 2}})
        self.server = panel.make_server(self.home, 0)
        self.port = self.server.server_address[1]
        self.addCleanup(self._stop)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def _stop(self):
        self.server.shutdown()
        self.server.server_close()

    def get(self, path, host=None):
        connection = HTTPConnection("127.0.0.1", self.port, timeout=5)
        self.addCleanup(connection.close)
        if host is None:
            connection.request("GET", path)
        else:
            connection.putrequest("GET", path, skip_host=True)
            connection.putheader("Host", host)
            connection.endheaders()
        return connection.getresponse()

    def post(self, path, headers=None):
        connection = HTTPConnection("127.0.0.1", self.port, timeout=5)
        self.addCleanup(connection.close)
        connection.request("POST", path, body=b"", headers=headers or {})
        return connection.getresponse()

    def test_a_busy_port_is_not_reused(self):
        port = self.server.server_address[1]
        with self.assertRaises(OSError):
            panel.make_server(self.home, port).server_close()

    def test_server_only_listens_on_loopback(self):
        self.assertEqual(self.server.server_address[0], "127.0.0.1")

    def test_serves_only_files_of_the_web_folder_with_security_headers(self):
        for path, kind in (("/", "text/html"), ("/web/app.js", "text/javascript"),
                           ("/web/estilo.css", "text/css")):
            response = self.get(path)
            self.assertEqual(response.status, 200)
            self.assertEqual(response.getheader("Content-Type").split(";")[0], kind)
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertEqual(response.getheader("Referrer-Policy"), "no-referrer")
            self.assertEqual(response.getheader("Cache-Control"), "no-store")
            self.assertIn("default-src 'self'", response.getheader("Content-Security-Policy"))
            self.assertIsNone(response.getheader("Access-Control-Allow-Origin"))
            self.assertTrue(response.read())
        for path in ("/web/../cli.py", "/web/%2e%2e/cli.py", "/web/no-existe.js", "/otra"):
            response = self.get(path)
            self.assertEqual(response.status, 404)
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertIsNone(response.getheader("Access-Control-Allow-Origin"))
            response.read()

    def test_rejects_a_foreign_host_in_get_and_post(self):
        response = self.get("/", host=f"evil.com:{self.port}")
        self.assertEqual(response.status, 403)
        response.read()
        response = self.post("/api/actualizar", headers={"Host": f"evil.com:{self.port}", "X-GoldPilot": "1"})
        self.assertEqual(response.status, 403)
        response.read()

    def test_rejects_requests_without_host(self):
        for request in (b"GET / HTTP/1.0\r\n\r\n",
                        b"POST /api/actualizar HTTP/1.0\r\nX-GoldPilot: 1\r\n\r\n"):
            probe = socket.create_connection(("127.0.0.1", self.port), timeout=5)
            self.addCleanup(probe.close)
            probe.sendall(request)
            self.assertTrue(probe.recv(1024).startswith(b"HTTP/1.0 403"))

    def test_state_json_without_full_paths(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.add(2, "objects", START, {"1": {"min": 10, "p50": 20, "qty": 1}}, None, 0)
            store.save_item(1, {"name": "Objeto", "quality": "COMMON", "class": 12, "subclass": 0,
                                "vendor": 1}, START)
        finally:
            store.close()
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text("GoldPilotDB = {\n}\n", encoding="utf-8")
        response = self.get("/api/estado")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        text = response.read().decode("utf-8")
        state = json.loads(text)
        self.assertEqual(state["version"], "0.9.0")
        self.assertFalse(state["en_marcha"])
        self.assertEqual(state["casas"], [{"faccion": "Alliance", "id": 2}])
        self.assertEqual(state["fotos"], [{"casa": 2, "flujo": "objects", "t": START, "horas": 0.0}])
        self.assertEqual(state["nombres"], 1)
        self.assertGreater(state["base_mb"], 0)
        self.assertEqual(state["cuenta"]["archivo"], "GoldPilot.lua")
        self.assertIsInstance(state["cuenta"]["actualizado"], float)
        self.assertNotIn(str(self.home), text)
        self.assertNotIn(str(self.root), text)
        self.assertNotIn("GoldPilotDB", text)

    def test_update_requires_header_and_launches_once_in_background(self):
        calls = []
        self.server.launcher = lambda argv, **options: calls.append((argv, options))
        response = self.post("/api/actualizar")
        self.assertEqual(response.status, 403)
        response.read()
        self.assertEqual(calls, [])
        response = self.post("/api/actualizar", headers={"X-GoldPilot": "1"})
        self.assertEqual(response.status, 202)
        self.assertEqual(json.loads(response.read().decode("utf-8")), {"lanzado": True})
        self.assertEqual(len(calls), 1)
        arguments, options = calls[0]
        self.assertEqual(arguments[1:], ["-m", "goldpilot_app", "once"])
        self.assertEqual(options["cwd"], str(Path(panel.__file__).resolve().parents[1]))
        self.assertEqual(options["stdin"], subprocess.DEVNULL)

    def test_update_is_refused_while_once_is_running(self):
        calls = []
        self.server.launcher = lambda *arguments, **options: calls.append(arguments)
        with cli._once_lock(self.home) as acquired:
            self.assertTrue(acquired)
            response = self.post("/api/actualizar", headers={"X-GoldPilot": "1"})
            self.assertEqual(response.status, 409)
            response.read()
        self.assertEqual(calls, [])

    def test_other_methods_and_routes(self):
        response = self.get("/api/actualizar")
        self.assertEqual(response.status, 404)
        response.read()
        response = self.post("/")
        self.assertEqual(response.status, 405)
        response.read()
        response = self.post("/nada")
        self.assertEqual(response.status, 404)
        response.read()
        response = self.get("/web/cli.py")
        self.assertEqual(response.status, 404)
        response.read()


class PanelCommandTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="goldpilot-test-")
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name) / "data"
        self.home.mkdir()
        cli.save_config(self.home, {"region": "eu", "houses": {}})
        self.output = StringIO()

    def start_panel(self):
        server = panel.make_server(self.home, 0)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        return server.server_address[1]

    def test_existing_panel_only_opens_the_browser(self):
        port = self.start_panel()
        (self.home / "panel.json").write_text(json.dumps({"puerto": port, "pid": 1}), encoding="utf-8")
        opened = []
        with patch.object(panel, "make_server", side_effect=AssertionError("no debe arrancar otro panel")), \
                redirect_stdout(self.output):
            code = cli.main(["panel"], home=self.home, opener=opened.append)
        self.assertEqual(code, 0)
        self.assertEqual(opened, [f"http://127.0.0.1:{port}/"])
        self.assertIn("ya está en marcha", self.output.getvalue())
        self.assertTrue((self.home / "panel.json").exists())

    def test_existing_panel_without_browser(self):
        port = self.start_panel()
        (self.home / "panel.json").write_text(json.dumps({"puerto": port, "pid": 1}), encoding="utf-8")
        opened = []
        with redirect_stdout(self.output):
            code = cli.main(["panel", "--sin-navegador"], home=self.home, opener=opened.append)
        self.assertEqual(code, 0)
        self.assertEqual(opened, [])

    def test_picks_the_next_port_and_keeps_panel_json_while_running(self):
        busy = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        busy.bind(("127.0.0.1", 0))
        busy.listen(1)
        self.addCleanup(busy.close)
        occupied = busy.getsockname()[1]
        if occupied > 65524:
            self.skipTest("puerto efímero demasiado alto para probar el siguiente")
        opened, written = [], []

        def opener(url):
            opened.append(url)
            written.append(json.loads((self.home / "panel.json").read_text(encoding="utf-8")))
            raise KeyboardInterrupt

        with redirect_stdout(self.output):
            code = cli.main(["panel", "--puerto", str(occupied)], home=self.home, opener=opener,
                            launcher=lambda *arguments, **options: None)
        self.assertEqual(code, 0)
        self.assertEqual(len(opened), 1)
        self.assertNotEqual(opened[0], f"http://127.0.0.1:{occupied}/")
        chosen = written[0]["puerto"]
        self.assertGreater(chosen, occupied)
        self.assertLessEqual(chosen, occupied + 10)
        self.assertEqual(opened[0], f"http://127.0.0.1:{chosen}/")
        self.assertEqual(written[0]["pid"], os.getpid())
        self.assertFalse((self.home / "panel.json").exists())


if __name__ == "__main__":
    unittest.main()
