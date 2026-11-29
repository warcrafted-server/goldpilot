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


if __name__ == "__main__":
    unittest.main()
