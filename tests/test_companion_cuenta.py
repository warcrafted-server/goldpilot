import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import cuenta


def write_saved_variables(root, text, mtime=1000):
    saved = root / "WTF" / "Account" / "Cuenta" / "SavedVariables"
    saved.mkdir(parents=True, exist_ok=True)
    path = saved / "GoldPilot.lua"
    path.write_text(text, encoding="utf-8")
    return path


class NamesByIdTests(unittest.TestCase):
    def setUp(self):
        cuenta._CACHE.clear()

    def tearDown(self):
        cuenta._CACHE.clear()

    def load(self, text):
        temporary = tempfile.TemporaryDirectory(prefix="goldpilot-test-")
        self.addCleanup(temporary.cleanup)
        write_saved_variables(Path(temporary.name), text)
        data = cuenta.load_account(Path(temporary.name))
        self.assertIsNotNone(data)
        return data

    def test_item_names_are_inverted_and_kept(self):
        data = self.load(
            'GoldPilotDB = { itemNames = { ["Bocanegra graso"] = 6358, Piedra = 1234 } }\n')
        self.assertEqual(data["itemNames"], {"Bocanegra graso": 6358, "Piedra": 1234})
        self.assertEqual(data["namesById"], {6358: "Bocanegra graso", 1234: "Piedra"})

    def test_names_by_id_is_deterministic_with_several_names(self):
        data = self.load(
            'GoldPilotDB = { itemNames = { Zorro = 5, ["Álce"] = 5, Alce = 5, '
            '["Otro"] = "7", [9] = "Cadena", [10] = 11, [12] = 0 } }\n')
        self.assertEqual(data["namesById"], {5: "Alce"})

    def test_vendor_prices_keep_only_positive_integer_entries(self):
        data = self.load(
            'GoldPilotDB = { vendorPrices = { [6358] = 125, [1] = 0, [2] = -3, '
            '[3] = 1.5, ["4"] = 9, [5] = "10", [6] = 7 } }\n')
        self.assertEqual(data["vendorPrices"], {6358: 125, 6: 7})

    def test_missing_sections_give_empty_dicts(self):
        data = self.load("GoldPilotDB = {}\n")
        self.assertEqual(data["itemNames"], {})
        self.assertEqual(data["namesById"], {})
        self.assertEqual(data["vendorPrices"], {})
        self.assertEqual(data["profit"], {"stock": {}, "days": {}})

    def test_profit_is_read_and_sanitized(self):
        data = self.load(
            'GoldPilotDB = { profit = {\n'
            '  stock = { Ana = { [111] = { qty = 5, cost = 500 }, [0] = { qty = 1, cost = 1 },\n'
            '                     ["2"] = { qty = 1, cost = 1 }, [222] = { qty = "x", cost = 1 },\n'
            '                     [333] = { qty = 2, cost = "x" } } },\n'
            '  days = {\n'
            '    ["2026-12-01"] = { bought = 10, spent = 1000, sold = 4, revenue = 2000,\n'
            '      profit = 1400, cost = 400, lost = 50, lostQty = 1, failed = 2,\n'
            '      items = { [111] = { bought = 6, spent = 600, sold = 4 }, [0] = { bought = 1 },\n'
            '                ["9"] = { bought = 1 } } },\n'
            '    ["2026-11-15"] = { bought = 3, spent = 30, sold = 3, revenue = 60, profit = 30 },\n'
            '    ["2026-13-01"] = { bought = 1 },\n'
            '    ["01-12-2026"] = { bought = 1 },\n'
            '    [20261201] = { bought = 1 },\n'
            '  },\n'
            '} }\n')
        self.assertEqual(data["profit"]["stock"], {"Ana": {111: {"qty": 5, "cost": 500}}})
        days = data["profit"]["days"]
        self.assertEqual(set(days), {"2026-12-01", "2026-11-15"})
        self.assertEqual(days["2026-12-01"], {
            "bought": 10, "spent": 1000, "sold": 4, "revenue": 2000, "profit": 1400,
            "cost": 400, "lost": 50, "lostQty": 1, "failed": 2,
            "items": {111: {
                "bought": 6, "spent": 600, "sold": 4, "revenue": 0, "profit": 0,
                "cost": 0, "lost": 0, "lostQty": 0, "failed": 0,
            }},
        })
        self.assertEqual(days["2026-11-15"], {
            "bought": 3, "spent": 30, "sold": 3, "revenue": 60, "profit": 30,
            "cost": 0, "lost": 0, "lostQty": 0, "failed": 0, "items": {},
        })


if __name__ == "__main__":
    unittest.main()
