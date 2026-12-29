import gzip
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import cli
from goldpilot_app.api import ApiError
from goldpilot_app.store import Store

HOUR = 3600
START = 1795795200
SECRETS = ("fake-id", "fake-secret", "fake-token")


class FakeApi:
    """Dos candidatas de la Alianza (1 y 2); solo los precios de la 2 coinciden con los del addon."""

    def __init__(self):
        self.calls = []
        self.t = START
        self.quantity = 5
        self.unchanged = False
        self.match = True
        self.failing = set()
        self.index_fails = False
        self.item_calls = []
        self.failing_items = set()
        self.missing_items = set()

    def __call__(self, client_id, secret):
        return self

    def index(self):
        if self.index_fails:
            raise ApiError("La API de Blizzard devolvió un error.")
        return {"auctions": [{"id": 1, "name": "Alliance Auction House"},
                             {"id": 2, "name": "Alliance Auction House"},
                             {"id": 3, "name": "Horde Auction House"}]}

    def auctions(self, house, flow, modified=None):
        self.calls.append((house, flow))
        if (house, flow) in self.failing:
            raise RuntimeError("fake-token fake-secret")
        if self.unchanged:
            return None
        price = 10 if house == 2 and self.match else 500
        first = 1 if flow == "objects" else 61
        auctions = [{"id": item, "item": {"id": item}, "quantity": self.quantity,
                     "unit_price": price, "time_left": "SHORT"} for item in range(first, first + 60)]
        return {"modified": str(self.t), "t": self.t, "auctions": auctions}

    def item(self, item_id, locale):
        self.item_calls.append((item_id, locale))
        if item_id in self.failing_items:
            raise ApiError("La API de Blizzard devolvió un error.")
        if item_id in self.missing_items:
            return None
        return {"name": f"Objeto {item_id}", "quality": "COMMON", "class": 12,
                "subclass": 0, "vendor": item_id}


class CliTests(unittest.TestCase):
    def setUp(self):
        # Los datos de prueba tienen fecha fija: con el reloj real caducarían a los 30 días.
        clock = patch.object(cli.time, "time", return_value=START)
        clock.start()
        self.addCleanup(clock.stop)
        temporary = tempfile.TemporaryDirectory(prefix="goldpilot-test-")
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name) / "data"
        self.home.mkdir()
        self.game = Path(temporary.name) / "game"
        toc = self.game / "Interface" / "AddOns" / "GoldPilot"
        toc.mkdir(parents=True)
        (toc / "GoldPilot.toc").write_text("## Interface: 120000\n", encoding="utf-8")
        environment = patch.dict(os.environ, {"GOLDPILOT_HOME": str(self.home)})
        environment.start()
        self.addCleanup(environment.stop)
        (self.home / "api.env").write_text(
            "BLIZZARD_CLIENT_ID= fake-id \nBLIZZARD_CLIENT_SECRET='fake-secret'\n", encoding="utf-8")
        self.output = StringIO()

    def run_cli(self, *argv, api=None):
        with redirect_stdout(self.output), redirect_stderr(self.output):
            return cli.main(list(argv), api_factory=api, clock=lambda: START)

    def configure(self, house_map):
        cli.save_config(self.home, {"game": str(self.game), "region": "eu", "houses": house_map})

    def houses(self):
        return json.loads((self.home / "config.json").read_text(encoding="utf-8"))["houses"]

    def write_addon_prices(self):
        saved = self.game / "WTF" / "Account" / "1#1" / "SavedVariables"
        saved.mkdir(parents=True)
        lines = ['GoldPilotDB = {', '["prices"] = {', '["Alliance"] = {']
        lines += [f'[{item}] = "{START}:10:10:5||",' for item in range(1, 121)]
        lines += ['},', '},', '}']
        (saved / "GoldPilot.lua").write_text("\n".join(lines), encoding="utf-8")

    def snapshots(self, house, flow="objects"):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            return store.connection.execute(
                "SELECT t, observed FROM snapshot WHERE house=? AND flow=? ORDER BY t", (house, flow)).fetchall()
        finally:
            store.close()

    def assert_no_secrets(self):
        log = (self.home / "registro.log").read_text(encoding="utf-8")
        for secret in SECRETS:
            self.assertNotIn(secret, self.output.getvalue())
            self.assertNotIn(secret, log)

    def test_house_list_fix_and_auto(self):
        self.assertEqual(self.run_cli("casa", "Alliance", "111"), 0)
        self.assertEqual(self.run_cli("casa", "Horde", "113"), 0)
        self.assertEqual(self.run_cli("casa", "Horde", "auto"), 0)
        self.assertEqual(self.houses(), {"Alliance": 111})
        self.assertEqual(cli.DEFAULT_CONFIG["houses"], {})
        self.assertEqual(self.run_cli("casa", api=FakeApi()), 0)
        self.assertIn("Horde: 3 Horde Auction House", self.output.getvalue())
        with self.assertRaises(SystemExit):
            self.run_cli("casa", "Horde", "-1")

    def test_state_without_and_with_database(self):
        self.configure({"Alliance": 2})
        self.assertEqual(self.run_cli("estado"), 0)
        self.assertIn("Sin base de datos", self.output.getvalue())
        self.assertFalse((self.home / "goldpilot.sqlite").exists())
        api = FakeApi()
        self.run_cli("once", api=api)
        api.t += HOUR
        self.run_cli("once", api=api)
        self.assertEqual(self.run_cli("estado"), 0)
        self.assertIn("1.0 h observadas", self.output.getvalue())

    def test_once_saves_item_names_and_state_counts_them(self):
        self.configure({"Alliance": 2})
        api = FakeApi()
        api.missing_items = {1}
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(len(api.item_calls), 120)
        self.assertTrue(all(locale == "es_ES" for _, locale in api.item_calls))
        store = Store(self.home / "goldpilot.sqlite")
        try:
            self.assertEqual(store.connection.execute(
                "SELECT COUNT(*) FROM items WHERE name IS NOT NULL").fetchone()[0], 119)
            self.assertEqual(store.connection.execute(
                "SELECT name, missing FROM items WHERE id=1").fetchone(), (None, 1))
            self.assertEqual(store.item_names([1, 2, 120]), {2: "Objeto 2", 120: "Objeto 120"})
        finally:
            store.close()
        api.item_calls.clear()
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(api.item_calls, [])
        self.assertEqual(self.run_cli("estado"), 0)
        self.assertIn("Nombres de objetos: 119 guardados.", self.output.getvalue())

    def test_once_with_failing_item_requests_keeps_exit_code_zero(self):
        self.configure({"Alliance": 2})
        api = FakeApi()
        api.failing_items = set(range(1, 121))
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(len(api.item_calls), 5)
        self.assertNotIn("Hubo errores", self.output.getvalue())
        self.assert_no_secrets()

    def test_fill_names_caps_at_300_and_continues_after_an_error(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', 1, 1, 1, 0, 0)",
                ((str(item), START + item) for item in range(1, 401)))
            store.connection.commit()
        finally:
            store.close()

        class Logger:
            def __init__(self):
                self.errors = []

            def error(self, message, *args):
                self.errors.append(message % args)

        logger = Logger()
        config = {"locale": "en_US"}
        api = FakeApi()
        api.failing_items = {400}
        cli._fill_names(self.home, config, api, logger, START + 401)
        self.assertEqual(len(api.item_calls), 300)
        self.assertEqual(len(logger.errors), 1)
        self.assertTrue(all(locale == "en_US" for _, locale in api.item_calls))
        api.item_calls.clear()
        api.failing_items.clear()
        cli._fill_names(self.home, config, api, logger, START + 401)
        self.assertEqual(len(api.item_calls), 101)
        self.assertEqual(len(logger.errors), 1)
        store = Store(self.home / "goldpilot.sqlite")
        try:
            self.assertEqual(store.connection.execute(
                "SELECT COUNT(*) FROM items WHERE name IS NOT NULL").fetchone()[0], 400)
        finally:
            store.close()

    def test_fill_names_stops_after_five_consecutive_errors(self):
        store = Store(self.home / "goldpilot.sqlite")
        try:
            store.connection.executemany(
                "INSERT INTO hourly VALUES (2, ?, ?, 'objects', 1, 1, 1, 0, 0)",
                ((str(item), START + item) for item in range(1, 11)))
            store.connection.commit()
        finally:
            store.close()

        class Logger:
            def __init__(self):
                self.errors = []

            def error(self, message, *args):
                self.errors.append(message % args)

        logger = Logger()
        api = FakeApi()
        api.failing_items = set(range(1, 11))
        cli._fill_names(self.home, {"locale": "es_ES"}, api, logger, START + 11)
        self.assertEqual(len(api.item_calls), 5)
        self.assertEqual(len(logger.errors), 5)

    def test_once_detects_house_and_reuses_its_download(self):
        self.write_addon_prices()
        self.configure({})
        api = FakeApi()
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(self.houses(), {"Alliance": 2})
        self.assertEqual(sorted(api.calls), [(1, "commodities"), (1, "objects"), (2, "commodities"), (2, "objects")])
        self.assertIn("Horde: sin casa; juega y escanea", self.output.getvalue())
        self.assertIn("candidatas: 2 100%", self.output.getvalue())
        self.assertEqual(len(list(self.home.glob("ultima-*.json.gz"))), 2)
        self.assert_no_secrets()

    def test_detection_is_cached_until_addon_price_timestamp_changes(self):
        self.write_addon_prices()
        self.configure({})
        api = FakeApi()
        api.match = False
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertTrue((self.home / "deteccion.json").is_file())
        self.assertEqual(sorted(api.calls), [(1, "commodities"), (1, "objects"), (2, "commodities"), (2, "objects")])
        api.calls.clear()
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(api.calls, [])
        prices = self.game / "WTF" / "Account" / "1#1" / "SavedVariables" / "GoldPilot.lua"
        prices.write_text(prices.read_text(encoding="utf-8").replace(f"{START}:10", f"{START + 1}:10"), encoding="utf-8")
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(len(api.calls), 4)

    def test_detection_error_is_not_cached_and_house_command_clears_cache(self):
        self.write_addon_prices()
        self.configure({})
        api = FakeApi()
        api.match = False
        api.failing = {(1, "objects")}
        self.assertEqual(self.run_cli("once", api=api), 1)
        self.assertFalse((self.home / "deteccion.json").exists())
        api.failing.clear()
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertTrue((self.home / "deteccion.json").exists())
        self.assertEqual(self.run_cli("casa", "Alliance", "auto"), 0)
        self.assertNotIn("Alliance", json.loads((self.home / "deteccion.json").read_text(encoding="utf-8")))

    def test_once_lock_skips_before_api_creation(self):
        self.configure({"Alliance": 2})
        made = []

        def factory(*args):
            made.append(args)
            return FakeApi()

        with cli._once_lock(self.home):
            self.assertEqual(self.run_cli("once", api=factory), 0)
        self.assertEqual(made, [])
        self.assertIn("Ya hay una pasada en curso.", self.output.getvalue())

    def test_once_unchanged_then_new_snapshots_count_observed_time(self):
        self.configure({"Alliance": 2})
        api = FakeApi()
        self.assertEqual(self.run_cli("once", api=api), 0)
        api.unchanged = True
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(self.snapshots(2), [(START, 0)])
        api.unchanged, api.t, api.quantity = False, START + HOUR, 4
        self.assertEqual(self.run_cli("once", api=api), 0)
        api.t = START + 2 * HOUR
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(self.snapshots(2), [(START, 0), (START + HOUR, HOUR), (START + 2 * HOUR, HOUR)])
        store = Store(self.home / "goldpilot.sqlite")
        try:
            sold = store.connection.execute(
                "SELECT sold FROM hourly WHERE house=2 AND key='1' AND t=?", (START + HOUR,)).fetchone()
        finally:
            store.close()
        self.assertEqual(sold, (1,))
        with gzip.open(self.home / "ultima-2-objetos.json.gz", "rt", encoding="utf-8") as source:
            self.assertEqual(json.load(source)["listings"]["1"][1], 4)
        self.assert_no_secrets()

    def test_once_generates_market_once_and_regenerates_missing_file(self):
        self.configure({"Alliance": 2})
        api = FakeApi()
        self.assertEqual(self.run_cli("once", api=api), 0)
        addon = self.game / "Interface" / "AddOns" / "GoldPilot_Market"
        market_file = addon / "Market.lua"
        self.assertTrue(market_file.is_file())
        original = market_file.read_bytes()
        api.unchanged = True
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertEqual(market_file.read_bytes(), original)
        market_file.unlink()
        self.assertEqual(self.run_cli("once", api=api), 0)
        self.assertTrue(market_file.is_file())

    def test_market_write_failure_keeps_snapshot_and_fails_once(self):
        self.configure({"Alliance": 2})
        (self.game / "Interface" / "AddOns" / "GoldPilot" / "GoldPilot.toc").unlink()
        (self.game / "Interface" / "AddOns" / "GoldPilot").rmdir()
        result = self.run_cli("once", api=FakeApi())
        self.assertEqual(result, 1)
        self.assertIn("Datos para el juego:", self.output.getvalue())
        self.assertEqual(self.snapshots(2), [(START, 0)])

    def test_failing_flow_does_not_stop_the_other(self):
        self.configure({"Alliance": 2})
        api = FakeApi()
        api.failing = {(2, "objects")}
        self.assertEqual(self.run_cli("once", api=api), 1)
        self.assertEqual(self.snapshots(2, "commodities"), [(START, 0)])
        self.assertIn("objetos error, materiales nuevos", self.output.getvalue())
        self.assert_no_secrets()

    def test_failed_detection_keeps_processing_fixed_house(self):
        self.write_addon_prices()
        self.configure({"Horde": 3})
        for broken in ("index", "candidate"):
            api = FakeApi()
            if broken == "index":
                api.index_fails = True
            else:
                api.failing = {(1, "objects")}
            self.assertEqual(self.run_cli("once", api=api), 1)
            self.assertEqual(self.houses(), {"Horde": 3})
            self.assertIn((3, "commodities"), api.calls)
        self.assertEqual(self.snapshots(3), [(START, 0)])
        self.assertIn("Alliance: sin casa", self.output.getvalue())
        self.assert_no_secrets()

    def test_unexpected_error_is_one_line_without_details(self):
        self.configure({"Alliance": 2})
        (self.home / "goldpilot.sqlite").write_text("no es una base", encoding="utf-8")
        self.assertEqual(self.run_cli("once", api=FakeApi()), 1)
        self.assertEqual(self.output.getvalue().strip(), "Error inesperado: DatabaseError")
        self.assert_no_secrets()

    def pythonw(self):
        (self.home / "pythonw.exe").touch()
        patched = patch.object(cli.sys, "executable", str(self.home / "python.exe"))
        patched.start()
        self.addCleanup(patched.stop)

    def command(self, name, **kwargs):
        kwargs.setdefault("sleep", lambda seconds: None)
        kwargs.setdefault("clock", lambda: START)
        with redirect_stdout(self.output), redirect_stderr(self.output):
            return cli.main([name], **kwargs)

    def test_state_reports_running_only_while_the_lock_is_held(self):
        self.assertEqual(self.command("estado"), 0)
        self.assertIn("Programa parado.", self.output.getvalue())
        with cli._watch_lock(self.home) as acquired:
            self.assertTrue(acquired)
            self.assertEqual(self.command("estado"), 0)
        self.assertIn("Programa en marcha.", self.output.getvalue())

    def test_state_expires_old_files_but_keeps_recent_files_and_reports_source(self):
        self.configure({"Alliance": 2})
        addon = self.game / "Interface" / "AddOns" / "GoldPilot_Market"
        addon.mkdir(parents=True)
        market = addon / "Market.lua"
        toc = addon / "GoldPilot_Market.toc"
        market.write_text("-- old", encoding="utf-8")
        toc.write_text("old", encoding="utf-8")
        photo = self.home / "ultima-1-objetos.json.gz"
        photo.write_bytes(b"photo")
        now = cli.time.time()
        for age in (31,):
            old = now - age * 86400
            os.utime(market, (old, old)); os.utime(photo, (old, old))
        self.assertEqual(self.command("estado", clock=lambda: now), 0)
        self.assertFalse(market.exists())
        self.assertFalse(toc.exists())
        self.assertFalse(photo.exists())
        addon.mkdir(parents=True)
        market.write_text("-- new", encoding="utf-8")
        toc.write_text("new", encoding="utf-8")
        photo.write_bytes(b"photo")
        recent = now - 29 * 86400
        for path in (market, toc, photo): os.utime(path, (recent, recent))
        self.assertEqual(self.command("estado", clock=lambda: now), 0)
        self.assertTrue(market.exists())
        self.assertTrue(toc.exists())
        self.assertTrue(photo.exists())
        self.assertIn("Datos de la casa de subastas: API de Blizzard Entertainment", self.output.getvalue())

    def test_delete_preview_confirm_running_and_missing_game_safety(self):
        self.configure({"Alliance": 2})
        addon = self.game / "Interface" / "AddOns" / "GoldPilot_Market"
        addon.mkdir(parents=True)
        for path in (self.home / "goldpilot.sqlite", self.home / "ultima-1-objetos.json.gz",
                     self.home / "deteccion.json", self.home / "registro.log",
                     self.home / "api.env", self.home / "config.json", addon / "Market.lua"):
            path.touch()
        names = ("goldpilot.sqlite", "ultima-1-objetos.json.gz", "deteccion.json", "registro.log")
        self.assertEqual(self.command("borrar"), 0)
        self.assertTrue(all((self.home / name).exists() for name in names))
        self.assertIn("Se borrarían", self.output.getvalue())
        with cli._watch_lock(self.home) as acquired:
            self.assertTrue(acquired)
            self.assertEqual(self.run_cli("borrar", "--si"), 1)
        self.assertTrue((self.home / "goldpilot.sqlite").exists())
        self.assertEqual(self.run_cli("borrar", "--si"), 0)
        self.assertTrue(all((self.home / name).exists() for name in ("api.env", "config.json")))
        self.assertTrue(all(not (self.home / name).exists() for name in names))
        self.assertFalse(addon.exists())

        original = Path.cwd()
        temporary = tempfile.TemporaryDirectory(prefix="goldpilot-cwd-")
        try:
            cli.save_config(self.home, {"region": "eu", "houses": {}})
            os.chdir(temporary.name)
            unrelated = Path("Interface/AddOns/GoldPilot_Market")
            unrelated.mkdir(parents=True)
            (unrelated / "Market.lua").touch()
            self.assertEqual(self.run_cli("borrar", "--si"), 0)
            self.assertTrue((unrelated / "Market.lua").exists())
        finally:
            os.chdir(original)
            temporary.cleanup()

    def test_start_launches_once_and_confirms(self):
        self.pythonw()
        held, calls = [], []

        def launcher(arguments, **kwargs):
            calls.append(arguments)
            lock = cli._watch_lock(self.home)
            lock.__enter__()
            held.append(lock)

        self.assertEqual(self.command("iniciar", launcher=launcher), 0)
        self.assertIn("GoldPilot iniciado.", self.output.getvalue())
        self.assertEqual(calls[0][1:], ["-m", "goldpilot_app", "vigilar"])
        self.assertEqual(self.command("iniciar", launcher=launcher), 0)
        self.assertIn("ya está en marcha", self.output.getvalue())
        self.assertEqual(len(calls), 1)
        held[0].__exit__(None, None, None)

    def test_start_fails_without_credentials_or_when_nothing_starts(self):
        self.pythonw()
        calls = []
        self.assertEqual(self.command("iniciar", launcher=lambda *a, **k: calls.append(a)), 1)
        self.assertIn("no arrancó", self.output.getvalue())
        (self.home / "api.env").unlink()
        self.assertEqual(self.command("iniciar", launcher=lambda *a, **k: calls.append(a)), 1)
        self.assertEqual(len(calls), 1)

    def test_stop_signals_the_watcher_and_waits(self):
        self.assertEqual(self.command("parar"), 0)
        self.assertIn("ya está parado", self.output.getvalue())
        self.assertFalse((self.home / "parar.flag").exists())
        lock = cli._watch_lock(self.home)
        lock.__enter__()

        def sleep(seconds):
            self.assertTrue((self.home / "parar.flag").exists())
            lock.__exit__(None, None, None)

        self.assertEqual(self.command("parar", sleep=sleep), 0)
        self.assertIn("se ha parado", self.output.getvalue())

    def test_watch_survives_an_error_and_stops_on_signal(self):
        self.configure({"Alliance": 2})
        now, passes = [0], []

        def factory(*args):
            passes.append(now[0])
            if len(passes) == 1:
                raise RuntimeError("sin red")
            (self.home / "parar.flag").touch()
            return FakeApi()

        def sleep(seconds):
            now[0] += seconds

        self.assertEqual(self.command("vigilar", api_factory=factory, sleep=sleep, clock=lambda: now[0]), 0)
        self.assertEqual(passes, [0, 600])
        self.assertFalse((self.home / "parar.flag").exists())
        self.assertFalse(cli.is_running(self.home))

    def test_watch_does_not_start_twice(self):
        made = []
        with cli._watch_lock(self.home):
            self.assertEqual(self.command("vigilar", api_factory=lambda *a: made.append(a)), 0)
        self.assertEqual(made, [])

    def test_notice_shows_the_output_in_a_window(self):
        with patch.object(cli, "_message") as message:
            self.assertEqual(cli.main(["estado", "--aviso"]), 0)
        self.assertIn("Programa parado.", message.call_args[0][0])

    def test_missing_credentials_have_clear_path(self):
        (self.home / "api.env").unlink()
        self.assertEqual(self.run_cli("once"), 1)
        self.assertIn(str(self.home / "api.env"), self.output.getvalue())


if __name__ == "__main__":
    unittest.main()
