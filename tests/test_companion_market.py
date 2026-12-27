import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import __version__
from goldpilot_app.market import write_market
from goldpilot_app.store import Store


class MarketTests(unittest.TestCase):
    def test_generated_lua_data_and_dev_interface_fallback(self):
        try:
            from lupa.lua51 import LuaRuntime
        except ImportError:
            self.skipTest("lupa no instalado")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            addons = root / "Interface" / "AddOns"
            dev = addons / "GoldPilotDev"
            dev.mkdir(parents=True)
            (dev / "GoldPilotDev.toc").write_text("## Interface: 12345\n", encoding="utf-8")
            store = Store(root / "data.sqlite")
            try:
                store.add(1, "objects", 1_800_000_000, {"123": {"min": 10, "p50": 20, "qty": 4}, "456:1-2": {"min": 30, "p50": 40, "qty": 5}}, None, 0)
                store.add(1, "objects", 1_800_003_600, {"123": {"min": 11, "p50": 21, "qty": 6},
                                                       "456:1-2": {"min": 30, "p50": 40, "qty": 5}}, {"123": (2, 1)}, 3600)
                store.connection.execute("INSERT INTO daily VALUES (1, '123', ?, 10, 15, 1, 0, 0)", (1_800_003_600 // 86400 - 3,))
                store.connection.execute("INSERT INTO daily VALUES (1, '123', ?, 10, 25, 1, 0, 0)", (1_800_003_600 // 86400 - 2,))
                store.connection.execute("INSERT INTO daily VALUES (1, '123', ?, 10, 900, 1, 0, 0)", (1_800_003_600 // 86400 - 7,))
                store.connection.commit()
                counts, folder = write_market(root, {"houses": {"Alliance": 1, "Horde": 2}}, store, 1_800_003_600)
                self.assertEqual(counts, {"Alliance": 2})
                toc = (folder / "GoldPilot_Market.toc").read_text(encoding="utf-8")
                self.assertIn("## Interface: 12345", toc)
                self.assertIn("## Group: GoldPilotDev\n", toc)
                self.assertIn("## IconTexture: Interface\\AddOns\\GoldPilotDev\\Media\\Icon\n", toc)
                lua = LuaRuntime()
                lua.execute((folder / "Market.lua").read_text(encoding="utf-8"))
                market = lua.globals().GoldPilotMarket
                self.assertEqual(market.format, 1)
                self.assertEqual(market.app, __version__)
                house = market.houses.Alliance
                self.assertEqual(house.t, 1_800_003_600)
                self.assertEqual(house["items"][123], "11:21:6:21:72.0:1")
                self.assertEqual(house["items"]["456:1-2"], "30:40:5:0:0.0:1")
                self.assertFalse(list(folder.glob("*.tmp")))
            finally:
                store.close()

    def test_missing_addons_does_not_create_game_tree(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            game = root / "game"
            data = root / "data"
            data.mkdir()
            store = Store(data / "data.sqlite")
            try:
                with self.assertRaises(Exception):
                    write_market(game, {"houses": {}}, store, 1)
                self.assertFalse(game.exists())
            finally:
                store.close()

    def test_goldpilot_interface_precedes_dev_and_missing_toc_creates_nothing(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            addons = root / "Interface" / "AddOns"
            (addons / "GoldPilot").mkdir(parents=True)
            (addons / "GoldPilot" / "GoldPilot.toc").write_text("## Interface: 120000\n", encoding="utf-8")
            (addons / "GoldPilotDev").mkdir()
            (addons / "GoldPilotDev" / "GoldPilotDev.toc").write_text("## Interface: 110000\n", encoding="utf-8")
            store = Store(root / "data.sqlite")
            try:
                store.add(1, "objects", 100, {"1": {"min": 1, "p50": 2, "qty": 3}}, None, 0)
                _, folder = write_market(root, {"houses": {"Alliance": 1}}, store, 100)
                toc = (folder / "GoldPilot_Market.toc").read_text(encoding="utf-8")
                self.assertIn("## Interface: 120000", toc)
                self.assertIn("## Group: GoldPilot\n", toc)
            finally:
                store.close()

        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            addons = root / "Interface" / "AddOns"
            addons.mkdir(parents=True)
            (addons / "OtherAddon").mkdir()
            store = Store(root / "data.sqlite")
            try:
                store.add(1, "objects", 100, {"1": {"min": 1, "p50": 2, "qty": 3}}, None, 0)
                with self.assertRaises(Exception):
                    write_market(root, {"houses": {"Alliance": 1}}, store, 100)
                self.assertFalse((addons / "GoldPilot_Market").exists())
            finally:
                store.close()

    def test_latest_snapshot_without_price_is_not_emitted(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            addon = root / "Interface" / "AddOns" / "GoldPilot"
            addon.mkdir(parents=True)
            (addon / "GoldPilot.toc").write_text("## Interface: 120000\n", encoding="utf-8")
            store = Store(root / "data.sqlite")
            try:
                store.add(1, "objects", 100, {"1": {"min": 1, "p50": 2, "qty": 3}}, None, 0)
                store.add(1, "objects", 200, {"2": {"min": 4, "p50": 5, "qty": 6}}, {"1": (0, 0)}, 100)
                _, folder = write_market(root, {"houses": {"Alliance": 1}}, store, 200)
                try:
                    from lupa.lua51 import LuaRuntime
                except ImportError:
                    self.skipTest("lupa no instalado")
                lua = LuaRuntime()
                lua.execute((folder / "Market.lua").read_text(encoding="utf-8"))
                items = lua.globals().GoldPilotMarket.houses.Alliance["items"]
                self.assertIsNone(items[1])
                self.assertEqual(items[2], "4:5:6:0:0.0:0")
            finally:
                store.close()

    def test_lua_loads_30000_keys_in_each_of_two_houses(self):
        try:
            from lupa.lua51 import LuaRuntime
        except ImportError:
            self.skipTest("lupa no instalado")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            addon = root / "Interface" / "AddOns" / "GoldPilot"
            addon.mkdir(parents=True)
            (addon / "GoldPilot.toc").write_text("## Interface: 120000\n", encoding="utf-8")
            store = Store(root / "data.sqlite")
            try:
                for house in (1, 2):
                    store.connection.execute("INSERT INTO snapshot VALUES (?, 'objects', 100, 0)", (house,))
                    store.connection.executemany(
                        "INSERT INTO hourly VALUES (?, ?, 100, 'objects', 1, 2, 3, 0, 0)",
                        ((house, str(key)) for key in range(1, 30001)))
                store.connection.commit()
                write_market(root, {"houses": {"Alliance": 1, "Horde": 2}}, store, 100)
                lua = LuaRuntime()
                lua.execute(((root / "Interface" / "AddOns" / "GoldPilot_Market" / "Market.lua")).read_text(encoding="utf-8"))
                houses = lua.globals().GoldPilotMarket.houses
                self.assertEqual(len(houses.Alliance["items"]), 30000)
                self.assertEqual(len(houses.Horde["items"]), 30000)
            finally:
                store.close()


if __name__ == "__main__":
    unittest.main()
