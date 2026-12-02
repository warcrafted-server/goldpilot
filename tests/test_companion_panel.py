import gzip
import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from contextlib import redirect_stdout
from http.client import HTTPConnection
from io import StringIO
from pathlib import Path
from unittest.mock import patch
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import __version__, categorias, cli, panel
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
                           ("/web/precios.js", "text/javascript"),
                           ("/web/mercado.js", "text/javascript"),
                           ("/web/vendedor.js", "text/javascript"),
                           ("/web/comercio.js", "text/javascript"),
                           ("/web/resumen.js", "text/javascript"),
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
        self.assertEqual(state["version"], __version__)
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

    def test_search_ignores_accents_case_and_merges_addon_names(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(4470, {"name": "Paño de lino", "quality": "COMMON", "class": 7,
                                   "subclass": 0, "vendor": 5}, START)
            store.save_item(123, {"name": "Madera simple", "quality": "COMMON", "class": 12,
                                  "subclass": 0, "vendor": 2}, START)
            for number in range(40):
                store.save_item(1000 + number, {"name": "Tela %02d" % number, "quality": None,
                                                "class": None, "subclass": None, "vendor": None}, START)
            store.connection.execute(
                "INSERT INTO hourly VALUES (2, '999:1-2', ?, 'objects', 1, 2, 3, 0, 0)", (START,))
            store.connection.commit()
        finally:
            store.close()
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text(
            'GoldPilotDB = { itemNames = { ["Paño de lino fino"] = 4471, ["Otro nombre"] = 4470 } }\n',
            encoding="utf-8")
        for text in ("pano", "PAÑO", "Paño de Lino"):
            response = self.get("/api/buscar?q=" + quote(text))
            self.assertEqual(response.status, 200)
            self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertEqual(json.loads(response.read().decode("utf-8")), {"resultados": [
                {"id": 4470, "nombre": "Paño de lino", "calidad": "COMMON"},
                {"id": 4471, "nombre": "Paño de lino fino", "calidad": None},
            ]})
        response = self.get("/api/buscar?q=tela")
        resultados = json.loads(response.read().decode("utf-8"))["resultados"]
        self.assertEqual(len(resultados), 30)
        self.assertTrue(all(resultado["nombre"].startswith("Tela") for resultado in resultados))
        response = self.get("/api/buscar?q=999")
        self.assertEqual(json.loads(response.read().decode("utf-8")),
                         {"resultados": [{"id": 999, "nombre": None, "calidad": None}]})
        for text in ("", "%", "_", "' OR 1=1 --", "x" * 61):
            response = self.get("/api/buscar?q=" + quote(text))
            self.assertEqual(response.status, 200)
            self.assertEqual(json.loads(response.read().decode("utf-8")), {"resultados": []})
        response = self.get("/api/objeto?clave=4471&casa=Alliance")
        card = json.loads(response.read().decode("utf-8"))
        self.assertEqual(card["nombre"], "Paño de lino fino")
        self.assertIsNone(card["calidad"])
        self.assertIsNone(card["vendedor"])
        self.assertIsNone(card["actual"])
        self.assertEqual(card["variantes"], [])

    def test_search_finds_item_that_only_the_addon_knows(self):
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text(
            'GoldPilotDB = { itemNames = { ["Bocanegra graso"] = 6358 } }\n', encoding="utf-8")
        response = self.get("/api/buscar?q=bocanegra")
        self.assertEqual(response.status, 200)
        self.assertEqual(json.loads(response.read().decode("utf-8")),
                         {"resultados": [{"id": 6358, "nombre": "Bocanegra graso",
                                          "calidad": None}]})

    def test_item_card_uses_addon_name_and_vendor_when_api_has_404(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(6358, None, START)
        finally:
            store.close()
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text(
            'GoldPilotDB = {\n'
            '  itemNames = { ["Bocanegra graso"] = 6358 },\n'
            '  vendorPrices = { [6358] = 125 },\n'
            '}\n', encoding="utf-8")
        response = self.get("/api/objeto?clave=6358&casa=Alliance")
        self.assertEqual(response.status, 200)
        card = json.loads(response.read().decode("utf-8"))
        self.assertEqual(card["nombre"], "Bocanegra graso")
        self.assertEqual(card["vendedor"], 125)
        self.assertIsNone(card["calidad"])
        self.assertIsNone(card["actual"])

    def test_item_card_prefers_addon_vendor_price_over_api(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(123, {"name": "Espada", "quality": "RARE", "class": 2,
                                  "subclass": 7, "vendor": 42}, START)
        finally:
            store.close()
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text(
            'GoldPilotDB = { vendorPrices = { [123] = 77 } }\n', encoding="utf-8")
        card = json.loads(self.get("/api/objeto?clave=123&casa=Alliance")
                          .read().decode("utf-8"))
        self.assertEqual(card["nombre"], "Espada")
        self.assertEqual(card["vendedor"], 77)

    def test_routes_work_without_account(self):
        for path in ("/api/buscar?q=pano", "/api/objeto?clave=1&casa=Alliance",
                     "/api/mercado?casa=Alliance", "/api/vendedor?casa=Alliance",
                     "/api/comercio?periodo=7", "/api/resumen?casa=Alliance"):
            response = self.get(path)
            self.assertEqual(response.status, 200, path)
            response.read()
        self.assertEqual(json.loads(self.get("/api/comercio?periodo=7")
                                    .read().decode("utf-8")), {"sin_datos": True})

    def test_item_card_with_current_price_days_variants_and_rotation(self):
        now = int(time.time())
        day = now // 86400
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(123, {"name": "Espada", "quality": "RARE", "class": 2,
                                  "subclass": 7, "vendor": 42}, now)
            store.add(2, "objects", now - 3600, {"123:1-2": {"min": 100, "p50": 120, "qty": 4}},
                      {"123:1-2": [2, 0]}, 3600)
            store.add(2, "objects", now, {"123:1-2": {"min": 90, "p50": 110, "qty": 3},
                                          "123:2-1": {"min": 95, "p50": 115, "qty": 1},
                                          "123": {"min": 80, "p50": 100, "qty": 5}},
                      {"123:1-2": [1, 0]}, 3600)
        finally:
            store.close()
        response = self.get("/api/objeto?clave=123:1-2&casa=Alliance")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(response.getheader("Referrer-Policy"), "no-referrer")
        card = json.loads(response.read().decode("utf-8"))
        self.assertEqual(card["clave"], "123:1-2")
        self.assertEqual(card["id"], 123)
        self.assertEqual(card["nombre"], "Espada")
        self.assertEqual(card["calidad"], "RARE")
        self.assertEqual(card["vendedor"], 42)
        self.assertEqual(card["actual"], {"t": now, "min": 90, "mediana": 110, "cantidad": 3})
        self.assertEqual(card["horas"], [
            {"t": now - 3600, "min": 100, "mediana": 120, "cantidad": 4},
            {"t": now, "min": 90, "mediana": 110, "cantidad": 3},
        ])
        self.assertEqual(card["dias"], [{"dia": time.strftime("%Y-%m-%d", time.gmtime(day * 86400)),
                                         "min": 90, "mediana": 110, "cantidad": 3, "ventas": 3}])
        self.assertEqual(card["rotacion"], {"ventas_dia": 36.0, "horas_observadas": 2.0})
        self.assertEqual(card["variantes"], ["123", "123:2-1"])

    def test_item_card_includes_hour_and_weekday_patterns(self):
        now = int(time.time())
        base = (now // 3600) * 3600 - 6 * 86400
        instantes = []
        store = Store(self.home / "goldpilot.sqlite")
        try:
            for offset in range(8):
                for minuto in (0, 10, 20):
                    instante = base + offset * 3600 + minuto * 60
                    instantes.append(instante)
                    store.connection.execute(
                        "INSERT INTO hourly VALUES (2, '123', ?, 'objects', ?, 120, 4, 0, 0)",
                        (instante, 100 + offset))
            store.connection.commit()
        finally:
            store.close()
        card = json.loads(self.get("/api/objeto?clave=123&casa=Alliance")
                          .read().decode("utf-8"))
        patrones = card["patrones"]
        self.assertIsNone(card["otra_casa"])
        self.assertEqual(sum(fila["fotos"] for fila in patrones["por_hora"]), len(instantes))
        self.assertEqual({time.localtime(instante).tm_hour for instante in instantes},
                         {fila["hora"] for fila in patrones["por_hora"]})
        self.assertTrue(all(fila["fotos"] >= 3 for fila in patrones["por_hora"]))
        self.assertIsNotNone(patrones["mejor_compra"])
        self.assertEqual(sum(fila["fotos"] for fila in patrones["por_dia"]), len(instantes))

    def test_item_card_compares_with_the_other_faction(self):
        cli.save_config(self.home, {"game": str(self.root / "game"), "region": "eu",
                                    "houses": {"Alliance": 2, "Horde": 4}})
        ahora = int(time.time())
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.add(2, "objects", ahora - 3600,
                      {"123": {"min": 100, "p50": 120, "qty": 3}}, None, 3600)
            store.add(4, "objects", ahora - 3600,
                      {"123": {"min": 70, "p50": 80, "qty": 2}}, None, 3600)
        finally:
            store.close()
        card = json.loads(self.get("/api/objeto?clave=123&casa=Alliance")
                          .read().decode("utf-8"))
        self.assertEqual(card["otra_casa"], {
            "casa": "Horde",
            "actual": {"t": ahora - 3600, "min": 70, "mediana": 80, "cantidad": 2},
            "horas": [{"t": ahora - 3600, "min": 70, "mediana": 80, "cantidad": 2}],
        })
        card = json.loads(self.get("/api/objeto?clave=123&casa=Horde")
                          .read().decode("utf-8"))
        self.assertEqual(card["otra_casa"]["casa"], "Alliance")
        self.assertEqual(card["otra_casa"]["actual"]["min"], 100)

    def test_item_endpoint_rejects_invalid_key_or_house(self):
        for path in ("/api/objeto?clave=123:1-2&casa=Horde",
                     "/api/objeto?clave=123:1-2&casa=Otra",
                     "/api/objeto?clave=123:1-2",
                     "/api/objeto?clave=abc&casa=Alliance",
                     "/api/objeto?clave=123:x&casa=Alliance",
                     "/api/objeto?casa=Alliance"):
            response = self.get(path)
            self.assertEqual(response.status, 404)
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertIn("error", json.loads(response.read().decode("utf-8")))

    def test_market_endpoint_with_clock_names_and_four_lists(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        day = now // 86400
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(1, {"name": "Espada", "quality": "RARE", "class": 2,
                                "subclass": 7, "vendor": 42}, now)
            store.save_item(2, {"name": "Poción", "quality": "COMMON", "class": 0,
                                "subclass": 0, "vendor": 5}, now)
            store.connection.execute(
                "INSERT INTO snapshot VALUES (2, 'objects', ?, 14400)", (now - 3600,))
            hourly = [("1", 90, 130, 30, 10, 2), ("2", 50, 70, 25, 5, 0),
                      ("3", 60, 80, 25, 1, 0)]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', ?, ?, ?, ?, ?)",
                [(key, now - 3600, minimum, median, quantity, sold, likely)
                 for key, minimum, median, quantity, sold, likely in hourly])
            store.connection.executemany(
                "INSERT INTO daily VALUES (2, ?, ?, 1, 100, 1, 0, 0)",
                [(key, day - offset) for key in ("1", "2", "3") for offset in (3, 2, 1)])
            store.connection.commit()
        finally:
            store.close()
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text(
            'GoldPilotDB = { itemNames = { Tela = 3 } }\n', encoding="utf-8")

        response = self.get("/api/mercado?casa=Alliance")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
        data = json.loads(response.read().decode("utf-8"))
        self.assertEqual([row["clave"] for row in data["subidas"]], ["1"])
        self.assertEqual(data["subidas"][0]["nombre"], "Espada")
        self.assertEqual([row["clave"] for row in data["bajadas"]], ["2", "3"])
        self.assertEqual([row["nombre"] for row in data["bajadas"]], ["Poción", "Tela"])
        self.assertEqual([(row["clave"], row["unidades"], row["valor"])
                          for row in data["vendidos"]],
                         [("1", 12, 1560), ("2", 5, 350), ("3", 1, 80)])
        self.assertEqual([row["clave"] for row in data["reventas"]], ["2", "3"])
        self.assertEqual(data["reventas"][0]["ventas_dia"], 30.0)
        self.assertEqual(data["reventas"][0]["ganancia"], 45)
        self.assertEqual(data["reventas"][0]["unidades"], 25, "limitadas a las que hay en venta")
        self.assertEqual(data["reventas"][1]["ganancia"], 35)
        self.assertEqual(data["reventas"][1]["unidades"], 12)
        self.assertEqual(data["duran"], [])
        self.assertEqual(data["duracion"], [])

    def test_market_endpoint_adds_category_index_for_seven_days(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        fotos = [now - 6 * 86400, now]
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(1, {"name": "Espada", "quality": "RARE", "class": 2,
                                "subclass": 7, "vendor": 1}, now)
            store.save_item(2, {"name": "Poción", "quality": "COMMON", "class": 0,
                                "subclass": 0, "vendor": 1}, now)
            store.save_item(3, {"name": "Tela", "quality": "COMMON", "class": 7,
                                "subclass": 0, "vendor": 1}, now)
            store.save_item(5, {"name": "Mineral", "quality": "COMMON", "class": 5,
                                "subclass": 0, "vendor": 1}, now)
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', 1, ?, ?, 0, 0)",
                [("1", fotos[0], 100, 2), ("1", fotos[1], 150, 2),
                 ("2", fotos[1], 50, 4), ("3", fotos[1], 30, 1),
                 ("4", fotos[1], 70, 1), ("2", now - 8 * 86400, 999, 9)])
            # Los materiales se fotografían un segundo después que los objetos.
            store.connection.execute(
                "INSERT INTO hourly VALUES (2, ?, ?, 'commodities', 1, ?, ?, 0, 0)",
                ("5", now + 1, 50, 3))
            store.connection.commit()
        finally:
            store.close()

        datos = json.loads(self.get("/api/mercado?casa=Alliance").read().decode("utf-8"))
        self.assertEqual(datos["categorias"], [
            {"clase": 2, "nombre": "Arma", "valor_ahora": 300, "subastas_ahora": 2,
             "cambio": 50, "serie": [[fotos[0], 200], [fotos[1], 300]]},
            {"clase": 0, "nombre": "Consumible", "valor_ahora": 200, "subastas_ahora": 4,
             "cambio": None, "serie": [[fotos[1], 200]]},
            {"clase": 5, "nombre": "Componente", "valor_ahora": 150, "subastas_ahora": 3,
             "cambio": None, "serie": [[now + 1, 150]]},
            {"clase": None, "nombre": categorias.SIN_CLASE, "valor_ahora": 70,
             "subastas_ahora": 1, "cambio": None, "serie": [[fotos[1], 70]]},
            {"clase": 7, "nombre": "Objeto comerciable", "valor_ahora": 30,
             "subastas_ahora": 1, "cambio": None, "serie": [[fotos[1], 30]]},
        ])

    def test_market_endpoint_adds_lasting_bargains_and_durations(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        day = now // 86400
        photos = [now - 3 * 3600, now - 2 * 3600, now - 3600, now]
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(1, {"name": "Paño rúnico", "quality": "UNCOMMON", "class": 7,
                                "subclass": 0, "vendor": 1}, now)
            store.save_item(2, {"name": "Tela", "quality": "COMMON", "class": 7,
                                "subclass": 0, "vendor": 1}, now)
            store.connection.executemany(
                "INSERT INTO snapshot VALUES (2, 'objects', ?, 3600)",
                [(timestamp,) for timestamp in photos])
            hourly = [
                ("1", photos[0], 60, 1), ("1", photos[1], 65, 1), ("1", photos[2], 70, 1),
                ("2", photos[0], 50, 1), ("2", photos[1], 75, 1),
                ("2", photos[2], 60, 1), ("2", photos[3], 65, 1),
                ("3", photos[3], 40, 0),
                ("4", photos[2], 50, 0), ("4", photos[3], 50, 0),
            ]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', ?, 100, 10, ?, 0)", hourly)
            store.connection.executemany(
                "INSERT INTO daily VALUES (2, ?, ?, 50, 100, 1, 0, 0)",
                [(key, day - offset) for key in ("1", "2", "3") for offset in (3, 2, 1)])
            store.connection.executemany(
                "INSERT INTO daily VALUES (2, ?, ?, 50, 100, 1, 0, 0)",
                [("4", day - offset) for offset in (3, 2)])
            store.connection.commit()
        finally:
            store.close()

        response = self.get("/api/mercado?casa=Alliance")
        self.assertEqual(response.status, 200)
        data = json.loads(response.read().decode("utf-8"))
        self.assertEqual(data["duran"], [
            {"clave": "2", "id": 2, "nombre": "Tela", "horas": 2, "desde": photos[2],
             "hasta": photos[3], "sigue": True, "mejor_min": 60, "habitual": 100,
             "ganancia": 35, "ventas_dia": 24.0, "unidades": 48},
            {"clave": "1", "id": 1, "nombre": "Paño rúnico", "horas": 3, "desde": photos[0],
             "hasta": photos[2], "sigue": False, "mejor_min": 60, "habitual": 100,
             "ganancia": 35, "ventas_dia": 18.0, "unidades": 36},
        ])
        self.assertEqual(data["duracion"], [
            {"clave": "2", "id": 2, "nombre": "Tela", "rachas": 2,
             "media_horas": 1.5, "max_horas": 2},
        ])

    def test_market_endpoint_with_7000_keys_and_48_photos_answers_in_two_seconds(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        day = now // 86400
        keys = [str(number) for number in range(7000)]
        photos = [now - (47 - index) * 3600 for index in range(48)]
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.connection.executemany(
                "INSERT INTO snapshot VALUES (2, 'objects', ?, 3600)",
                [(timestamp,) for timestamp in photos])
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', 60, 120, 10, 1, 0)",
                ((key, timestamp) for key in keys for timestamp in photos))
            store.connection.executemany(
                "INSERT INTO daily VALUES (2, ?, ?, 90, 100, 1, 0, 0)",
                ((key, day - offset) for key in keys for offset in (3, 2, 1)))
            store.connection.commit()
        finally:
            store.close()
        start = time.perf_counter()
        response = self.get("/api/mercado?casa=Alliance")
        data = json.loads(response.read().decode("utf-8"))
        elapsed = time.perf_counter() - start
        self.assertEqual(response.status, 200)
        self.assertLess(elapsed, 2.0)
        self.assertEqual(len(data["duran"]), 50)
        self.assertEqual(data["duran"][0]["horas"], 48)

    def test_market_endpoint_rejects_unconfigured_house(self):
        for path in ("/api/mercado?casa=Horde", "/api/mercado?casa=Otra", "/api/mercado"):
            response = self.get(path)
            self.assertEqual(response.status, 404)
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertIn("error", json.loads(response.read().decode("utf-8")))

    def _write_seller_photo(self, house, suffix, timestamp, listings):
        path = self.home / f"ultima-{house}-{suffix}.json.gz"
        with gzip.open(path, "wt", encoding="utf-8") as output:
            json.dump({"modified": timestamp, "t": timestamp, "listings": listings},
                      output, ensure_ascii=False)

    def _write_seller_savedvars(self, now):
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text("""GoldPilotDB = {
  ledger = {
    [2026] = {
      { t = %d, char = "Ana", kind = "sell", name = "Espada", itemID = 123, qty = 5,
        gross = 500, cut = 0, net = 500, venue = "vendor" },
      { t = %d, char = "Ana", kind = "sell", name = "Mineral", itemID = 999, qty = 2,
        gross = 10, cut = 0, net = 10 },
    },
  },
  profit = {
    stock = { Ana = { [123] = { qty = 2, cost = 200 } } },
    days = {
      ["%s"] = { bought = 2, spent = 200, sold = 0, revenue = 0, profit = 0, cost = 0,
        lost = 0, lostQty = 0, failed = 1,
        items = { [123] = { bought = 2, spent = 200 } } },
    },
  },
  itemNames = { Espada = 123, Mineral = 999, Rara = 789 },
}
""" % (now - 1000, now - 900, time.strftime("%Y-%m-%d", time.localtime(now))),
            encoding="utf-8")

    def test_seller_endpoint_with_photos_hourly_and_own_sales(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        self._write_seller_photo(2, "objetos", now - 600, {
            "10": ["123:1-2", 2, 100.0, "LONG"],
            "11": ["123:1-2", 3, 120.0, "LONG"],
            "12": ["456", 1, 50.0, "LONG"],
            "13": ["789", 1, 10.0, "LONG"],
        })
        self._write_seller_photo(2, "materiales", now - 300, {
            "20": ["999", 4, 5.0, "SHORT"],
        })
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(123, {"name": "Espada", "quality": "RARE", "class": 2,
                                  "subclass": 7, "vendor": 150}, now)
            store.save_item(456, {"name": "Poción", "quality": "COMMON", "class": 0,
                                  "subclass": 0, "vendor": 50}, now)
            store.save_item(999, {"name": "Mineral", "quality": "COMMON", "class": 7,
                                  "subclass": 0, "vendor": 20}, now)
            store.connection.execute(
                "INSERT INTO snapshot VALUES (2, 'objects', ?, 7200)", (now - 3600,))
            hourly = [("123:1-2", now - 7200, 100, 150, 5),
                      ("123:1-2", now - 3600, 160, 1000, 10),
                      ("999", now - 3600, 5, 18, 4)]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', ?, ?, ?, 0, 0)",
                [(key, timestamp, minimum, median, quantity)
                 for key, timestamp, minimum, median, quantity in hourly])
            store.connection.commit()
        finally:
            store.close()
        self._write_seller_savedvars(now)

        response = self.get("/api/vendedor?casa=Alliance")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
        text = response.read().decode("utf-8")
        datos = json.loads(text)
        self.assertEqual(datos["foto"], now - 300)
        self.assertEqual(datos["ahora"], [
            {"clave": "123:1-2", "id": 123, "nombre": "Espada", "unidades": 5,
             "subastas": 2, "minimo": 100, "vendedor": 150, "coste": 560,
             "ganancia": 190},
            {"clave": "999", "id": 999, "nombre": "Mineral", "unidades": 4,
             "subastas": 1, "minimo": 5, "vendedor": 20, "coste": 20,
             "ganancia": 60},
        ])
        self.assertEqual(datos["total"], {"ganancia": 250, "coste": 580, "claves": 2})
        self.assertEqual(datos["sin_vendedor"], 1)
        self.assertEqual(datos["frecuencia"], [
            {"clave": "123:1-2", "id": 123, "nombre": "Espada", "horas": 1,
             "ultima": now - 7200, "mejor": 50},
            {"clave": "999", "id": 999, "nombre": "Mineral", "horas": 1,
             "ultima": now - 3600, "mejor": 15},
        ])
        self.assertEqual(datos["mias"], {
            "al_vendedor": [{"nombre": "Espada", "id": 123, "unidades": 5,
                             "cobrado": 500, "mediana": 1000, "en_venta": 10,
                             "perdido": 4250}],
            "en_subasta": [{"nombre": "Mineral", "id": 999, "unidades": 2,
                            "neto_unitario": 5, "vendedor": 20, "perdido": 30}],
        })
        negocio = datos["negocio"]
        self.assertEqual(negocio["periodos"]["hoy"]["invertido"], 200)
        self.assertEqual(negocio["periodos"]["hoy"]["compradas"], 2)
        self.assertEqual(negocio["periodos"]["hoy"]["fallidas"], 1)
        self.assertEqual(negocio["sin_vender"], {
            "unidades": 2, "coste": 200, "valor_vendedor": 300,
            "objetos": [{"id": 123, "nombre": "Espada", "unidades": 2, "coste": 200,
                         "valor": 300}],
        })
        self.assertEqual(negocio["por_objeto"][0]["nombre"], "Espada")
        self.assertIsNone(negocio["por_objeto"][0]["rendimiento"])
        self.assertEqual((len(negocio["semanas"]), len(negocio["meses"])), (56, 13))
        self.assertNotIn(str(self.home), text)
        self.assertNotIn(str(self.root), text)

    def test_seller_endpoint_without_or_with_corrupt_photo(self):
        response = self.get("/api/vendedor?casa=Alliance")
        self.assertEqual(response.status, 200)
        datos = json.loads(response.read().decode("utf-8"))
        self.assertIsNone(datos["foto"])
        self.assertEqual(datos["ahora"], [])
        self.assertEqual(datos["total"], {"ganancia": 0, "coste": 0, "claves": 0})
        self.assertEqual(datos["frecuencia"], [])
        self.assertIsNone(datos["mias"])
        self.assertEqual(datos["sin_vendedor"], 0)
        self.assertEqual(datos["negocio"]["periodos"]["hoy"]["invertido"], 0)
        self.assertEqual(datos["negocio"]["sin_vender"]["unidades"], 0)

        (self.home / "ultima-2-objetos.json.gz").write_bytes(b"no es gzip")
        response = self.get("/api/vendedor?casa=Alliance")
        self.assertEqual(response.status, 200)
        datos = json.loads(response.read().decode("utf-8"))
        self.assertIsNone(datos["foto"])
        self.assertEqual(datos["ahora"], [])

    def test_seller_endpoint_rejects_unconfigured_house(self):
        for path in ("/api/vendedor?casa=Horde", "/api/vendedor?casa=Otra",
                     "/api/vendedor"):
            response = self.get(path)
            self.assertEqual(response.status, 404)
            self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
            self.assertIn("error", json.loads(response.read().decode("utf-8")))

    def _write_commerce_savedvars(self, now):
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text("""GoldPilotDB = {
  ledger = {
    [2026] = {
      { t = %d, char = "Ana", kind = "sell", name = "Hierba", qty = 2, gross = 300,
        deposit = 10, cut = 15, net = 295, src = "CONF" },
      { t = %d, char = "Beto", kind = "buy", name = "Hierba", qty = 1, gross = 42,
        net = -42, src = "CONF" },
      { t = %d, char = "Ana", kind = "sell", name = "Vieja", qty = 3, gross = 900,
        cut = 0, net = 900, src = "CONF" },
      { t = %d, char = "Beto", kind = "return", name = "Hierba", qty = 1, net = 0,
        src = "OBS" },
    },
  },
  sessions = {
    { char = "Ana", start = %d, stop = %d, last = %d, active = 3600, coin = 1000,
      loots = 2, nodes = 1, items = { [123] = 2, [456] = 1 }, lastMap = 1,
      maps = { [1] = { active = 3600, coin = 1000, items = { [123] = 2, [456] = 1 } } } },
  },
  itemNames = { Hierba = 123 },
}
""" % (now - 10000, now - 10200, now - 10 * 86400, now - 9000, now - 100000, now - 96400,
       now - 96400), encoding="utf-8")

    def test_commerce_endpoint_with_periods_totals_and_recoleccion(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.save_item(123, {"name": "Hierba", "quality": "COMMON", "class": 7,
                                  "subclass": 0, "vendor": 42}, now)
            store.add(2, "objects", now, {"456": {"min": 400, "p50": 500, "qty": 3}}, None, 0)
        finally:
            store.close()
        self._write_commerce_savedvars(now)

        response = self.get("/api/comercio?periodo=30&pj=&casa=Alliance")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
        datos = json.loads(response.read().decode("utf-8"))
        self.assertEqual(datos["periodo"], "30")
        self.assertEqual(datos["personajes"], ["Ana", "Beto"])
        self.assertEqual(datos["resumen"], {
            "sales": 5, "gross": 1200, "cut": 15, "deposit": 10, "net": 1195,
            "purchases": 1, "spent": 42, "returns": 1, "balance": 1153,
        })
        self.assertEqual([fila["name"] for fila in datos["por_objeto"]], ["Hierba", "Vieja"])
        hierba = datos["por_objeto"][0]
        self.assertEqual(hierba["itemID"], 123)
        self.assertEqual(hierba["sold"], 2)
        self.assertEqual(hierba["income"], 285)
        self.assertEqual(hierba["bought"], 1)
        self.assertEqual(hierba["spent"], 42)
        self.assertEqual(hierba["resold"], 1)
        self.assertEqual(hierba["resaleProfit"], 101)
        self.assertEqual(hierba["margen"], 239)
        self.assertIsNone(datos["por_objeto"][1]["margen"])
        self.assertEqual(hierba["stock"], 0)
        self.assertEqual(datos["totales_reventa"], {
            "spent": 42, "income": 1185, "balance": 1143, "resaleProfit": 101,
            "otherIncome": 1043, "stockCost": 0, "personalSpent": 0,
        })
        self.assertEqual(sum(fila["ventas_netas"] for fila in datos["por_dia"]), 1195)
        self.assertEqual(sum(fila["gastado"] for fila in datos["por_dia"]), 42)
        self.assertEqual([(fila["balance_dia"], fila["acumulado"]) for fila in datos["acumulado"]],
                         [(900, 900), (253, 1153)])
        self.assertEqual(datos["acumulado"][-1]["acumulado"], datos["resumen"]["balance"])
        self.assertEqual(datos["por_pj"], [
            {"pj": "Ana", "ventas_netas": 1195, "gastado": 0, "balance": 1195},
            {"pj": "Beto", "ventas_netas": 0, "gastado": 42, "balance": -42},
        ])
        self.assertEqual(datos["devoluciones"], 1)
        self.assertEqual(datos["recoleccion"]["sesiones"][0], {
            "pj": "Ana", "inicio": now - 100000, "activa_s": 3600, "oro": 1000,
            "valor_botin": 584, "total": 1584, "oro_hora": 1584,
        })
        self.assertEqual(datos["recoleccion"]["zonas"], [
            {"mapa": "Zona 1", "activa_s": 3600, "total": 1584, "oro_hora": 1584},
        ])
        self.assertNotIn(str(self.home), json.dumps(datos))

        siete = json.loads(self.get("/api/comercio?periodo=7").read().decode("utf-8"))
        self.assertEqual(siete["resumen"]["sales"], 2)
        self.assertEqual(siete["resumen"]["spent"], 42)
        self.assertEqual([fila["name"] for fila in siete["por_objeto"]], ["Hierba"])
        todo = json.loads(self.get("/api/comercio?periodo=todo").read().decode("utf-8"))
        self.assertEqual(todo["resumen"]["sales"], 5)
        por_defecto = json.loads(self.get("/api/comercio").read().decode("utf-8"))
        self.assertEqual(por_defecto["periodo"], "30")

    def test_commerce_endpoint_filters_by_character(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        self._write_commerce_savedvars(now)
        datos = json.loads(self.get("/api/comercio?periodo=todo&pj=Ana").read().decode("utf-8"))
        self.assertEqual(datos["resumen"]["sales"], 5)
        self.assertEqual(datos["resumen"]["spent"], 0)
        self.assertEqual(datos["resumen"]["balance"], 1195)
        self.assertEqual(datos["por_pj"][1]["pj"], "Beto")
        self.assertEqual([fila["name"] for fila in datos["por_objeto"]], ["Hierba", "Vieja"])

    def test_commerce_endpoint_rejects_unknown_period(self):
        for periodo in ("5", "abc", "semana"):
            response = self.get("/api/comercio?periodo=" + periodo)
            self.assertEqual(response.status, 400)
            self.assertIn("error", json.loads(response.read().decode("utf-8")))

    def test_commerce_endpoint_without_addon_data(self):
        response = self.get("/api/comercio?periodo=7")
        self.assertEqual(response.status, 200)
        self.assertEqual(json.loads(response.read().decode("utf-8")), {"sin_datos": True})

    def _write_summary_savedvars(self, now):
        saved = self.root / "game" / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        (saved / "GoldPilot.lua").write_text("""GoldPilotDB = {
  ledger = {
    [2026] = {
      { t = %d, char = "Ana", kind = "sell", name = "Espada", itemID = 456, qty = 1, gross = 500,
        cut = 0, net = 500 },
      { t = %d, char = "Ana", kind = "sell", name = "Hierba", itemID = 123, qty = 2, gross = 300,
        cut = 15, net = 295 },
      { t = %d, char = "Beto", kind = "buy", name = "Hierba", itemID = 123, qty = 1, gross = 42,
        net = -42 },
      { t = %d, char = "Ana", kind = "sell", name = "Vieja", itemID = 999, qty = 3, gross = 900,
        cut = 0, net = 900 },
    },
  },
  shopping = {
    [123] = { itemID = 123, max = 100 },
    [456] = { itemID = 456, max = 400 },
    [789] = { itemID = 789, max = 10 },
  },
  itemNames = { Hierba = 123, Espada = 456, Rara = 789 },
}
""" % (now - 10000, now - 9000, now - 8000, now - 40 * 86400), encoding="utf-8")

    def test_summary_endpoint_with_account_and_house(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        day = now // 86400
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.connection.execute(
                "INSERT INTO snapshot VALUES (2, 'objects', ?, 14400)", (now - 3600,))
            hourly = [("123", 90, 100, 10, 2, 0), ("456", 500, 520, 2, 0, 0)]
            hourly += [(str(1000 + number), 50, 100, 30, 10, 0) for number in range(6)]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', ?, ?, ?, ?, ?)",
                [(key, now - 3600, minimum, median, quantity, sold, likely)
                 for key, minimum, median, quantity, sold, likely in hourly])
            store.connection.executemany(
                "INSERT INTO daily VALUES (2, ?, ?, 50, 100, 1, 0, 0)",
                [(key, day - offset) for key in (str(1000 + number) for number in range(6))
                 for offset in (3, 2, 1)])
            store.connection.commit()
        finally:
            store.close()
        self._write_summary_savedvars(now)

        response = self.get("/api/resumen?casa=Alliance")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(response.getheader("X-Content-Type-Options"), "nosniff")
        datos = json.loads(response.read().decode("utf-8"))

        estado = json.loads(self.get("/api/estado").read().decode("utf-8"))
        self.assertEqual(datos["estado"], estado)
        self.assertEqual(datos["balance_30"], {
            "sales": 3, "gross": 800, "cut": 15, "deposit": 0, "net": 795,
            "purchases": 1, "spent": 42, "returns": 0, "balance": 753,
        })
        self.assertEqual(sum(fila["balance_dia"] for fila in datos["acumulado_30"]), 753)
        self.assertEqual(datos["acumulado_30"][-1]["acumulado"], 753)
        self.assertEqual(datos["mejores"], [
            {"nombre": "Espada", "itemID": 456, "balance": 500},
            {"nombre": "Hierba", "itemID": 123, "balance": 253},
        ])
        self.assertEqual(datos["lista"], [
            {"id": 123, "nombre": "Hierba", "max": 100, "ahora": 90, "comprar": True,
             "faltan": None, "compradas": None},
            {"id": 456, "nombre": "Espada", "max": 400, "ahora": 500, "comprar": False,
             "faltan": None, "compradas": None},
            {"id": 789, "nombre": "Rara", "max": 10, "ahora": None, "comprar": False,
             "faltan": None, "compradas": None},
        ])
        self.assertEqual([row["clave"] for row in datos["reventas"]],
                         ["1000", "1001", "1002", "1003", "1004"])
        self.assertEqual(datos["reventas"][0]["ganancia"], 45)
        self.assertEqual(datos["reventas"][0]["unidades"], 30)
        self.assertEqual(datos["foto"], now - 3600)
        self.assertNotIn(str(self.home), json.dumps(datos))

    def test_summary_endpoint_without_house_keeps_list_but_no_house_blocks(self):
        now = 500 * 86400
        self.server.clock = lambda: now
        self._write_summary_savedvars(now)
        datos = json.loads(self.get("/api/resumen?casa=Horde").read().decode("utf-8"))
        self.assertIsNotNone(datos["balance_30"])
        self.assertEqual([(row["id"], row["ahora"], row["comprar"]) for row in datos["lista"]],
                         [(456, None, False), (123, None, False), (789, None, False)])
        self.assertIsNone(datos["reventas"])
        self.assertIsNone(datos["foto"])

    def test_summary_endpoint_without_account(self):
        datos = json.loads(self.get("/api/resumen?casa=Alliance").read().decode("utf-8"))
        self.assertIsNone(datos["balance_30"])
        self.assertEqual(datos["acumulado_30"], [])
        self.assertEqual(datos["mejores"], [])
        self.assertEqual(datos["lista"], [])
        self.assertEqual(datos["reventas"], [])
        self.assertIsNone(datos["foto"])

    def test_lista_accepts_old_and_new_shopping_entries(self):
        account = {
            "shopping": {
                123: {"itemID": 123, "max": 100},
                456: {"itemID": 456, "max": 400, "qty": 25, "bought": 5},
                789: {"itemID": 789, "max": 10, "qty": 0, "bought": 30},
                999: {"itemID": 999, "max": 5, "qty": "3", "bought": "2"},
                111: {"itemID": 111, "max": 5, "qty": "x", "bought": -1},
            },
            "namesById": {123: "Vieja", 456: "Nueva", 789: "Completa", 999: "Texto", 111: "Mala"},
        }
        rows = {row["id"]: row for row in panel._lista(account, {})}
        self.assertEqual((rows[123]["faltan"], rows[123]["compradas"]), (None, None))
        self.assertEqual((rows[456]["faltan"], rows[456]["compradas"]), (25, 5))
        self.assertEqual((rows[789]["faltan"], rows[789]["compradas"]), (0, 30))
        self.assertEqual((rows[999]["faltan"], rows[999]["compradas"]), (3, 2))
        self.assertEqual((rows[111]["faltan"], rows[111]["compradas"]), (None, None))

    def test_new_routes_keep_host_check_and_security_headers(self):
        for path in ("/api/buscar?q=pano", "/api/objeto?clave=1&casa=Alliance",
                     "/api/mercado?casa=Alliance", "/api/vendedor?casa=Alliance",
                     "/api/comercio?periodo=7", "/api/resumen?casa=Alliance"):
            response = self.get(path, host=f"evil.com:{self.port}")
            self.assertEqual(response.status, 403)
            response.read()
            response = self.get(path)
            self.assertIn("default-src 'self'", response.getheader("Content-Security-Policy"))
            self.assertEqual(response.getheader("Cache-Control"), "no-store")
            self.assertIsNone(response.getheader("Access-Control-Allow-Origin"))
            response.read()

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
