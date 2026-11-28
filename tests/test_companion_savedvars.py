import os
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import cuenta
from goldpilot_app.savedvars import SavedVarsError, parse


SAMPLE = r'''
GoldPilotDB = {
["settings"] = { ["volume"] = 0.5, ["on"] = true, ["off"] = false, ["none"] = nil },
["list"] = {
"uno", -- [1]
"dos\nlinea", -- [2]
},
["mixed"] = { "primero", ["k"] = -3, 1e+20 },
["nested"] = { ["a"] = { ["b"] = { -12.5 } } },
["numbers"] = { [1] = 10, [2] = -7, [3] = 1.5e-3 },
["quoted"] = "di \"hola\" y \\ y \n",
["accent"] = "Poci\195\179n",
["long"] = [[dos
líneas]],
["print"] = "print('hola')",
["hex"] = { [16] = 0x1F },
}
Other = { 1, 2, 3 }
'''


class SavedVarsTests(unittest.TestCase):
    def test_tables_lists_keys_values_and_escapes(self):
        values = parse(SAMPLE)
        database = values["GoldPilotDB"]
        self.assertEqual(database["settings"], {"volume": 0.5, "on": True, "off": False, "none": None})
        self.assertEqual(database["list"], ["uno", "dos\nlinea"])
        self.assertEqual(database["mixed"], {1: "primero", "k": -3, 2: 1e+20})
        self.assertEqual(database["nested"], {"a": {"b": [-12.5]}})
        self.assertEqual(database["numbers"], {1: 10, 2: -7, 3: 0.0015})
        self.assertEqual(database["quoted"], 'di "hola" y \\ y \n')
        self.assertEqual(database["accent"], "Poción")
        self.assertEqual(database["long"], "dos\nlíneas")
        self.assertEqual(database["hex"], {16: 31})
        self.assertEqual(values["Other"], [1, 2, 3])

    def test_lua_code_in_a_string_is_only_data(self):
        values = parse('GoldPilotDB = { ["x"] = "print(\'hola\')" }')
        self.assertEqual(values["GoldPilotDB"]["x"], "print('hola')")

    def test_syntax_error_reports_line_and_column(self):
        text = 'GoldPilotDB = {\n    ["x"] = 1\n    "y"\n}'
        with self.assertRaises(SavedVarsError) as caught:
            parse(text)
        self.assertEqual(caught.exception.line, 3)
        self.assertGreater(caught.exception.column, 1)
        self.assertIn("línea 3", str(caught.exception))

    def test_unclosed_table_reports_the_line(self):
        with self.assertRaises(SavedVarsError) as caught:
            parse('GoldPilotDB = {\n["x"] = 1,\n')
        self.assertIsNotNone(caught.exception.line)
        self.assertIn("tabla sin cerrar", str(caught.exception))

    def test_large_file_is_parsed_quickly(self):
        lines = ['GoldPilotDB = {', '["prices"] = {']
        for index in range(50_000):
            lines.append(f'["{index}:1-2"] = "1795825852:28000:28000:2|20785:28000:28000:2|",')
        lines.append("},")
        lines.append('["ledger"] = {')
        for index in range(5_000):
            lines.append('{ t = %d, char = "Personaje", kind = "sell", name = "Objeto %d", qty = 1, gross = 100, net = 95 },'
                         % (1_700_000_000 + index, index))
        lines.append("},")
        lines.append("}")
        text = "\n".join(lines)
        started = time.perf_counter()
        values = parse(text)
        elapsed = time.perf_counter() - started
        self.assertLess(elapsed, 3.0)
        self.assertEqual(len(values["GoldPilotDB"]["prices"]), 50_000)
        self.assertEqual(len(values["GoldPilotDB"]["ledger"]), 5_000)


def write_saved_variables(root, account, name, text, mtime):
    saved = root / "WTF" / "Account" / account / "SavedVariables"
    saved.mkdir(parents=True, exist_ok=True)
    path = saved / name
    path.write_text(text, encoding="utf-8", newline="\n")
    os.utime(path, (mtime, mtime))
    return path


ACCOUNT_TEXT = """GoldPilotDB = {
["ledger"] = { ["2026"] = { { t = 1, kind = "sell", name = "Uno" }, { t = 2, kind = "buy", name = "Dos" } } },
["sessions"] = { { char = "Personaje" } },
["shopping"] = { [123] = { itemID = 123, max = 500 } },
["chars"] = { ["%s"] = { gold = 10 } },
["itemNames"] = { ["Uno"] = 1 },
["personal"] = { ["Uno"] = true },
["houses"] = { ["Alliance"] = { cut = 0.05 } },
}
"""


class AccountTests(unittest.TestCase):
    def setUp(self):
        cuenta._CACHE.clear()

    def tearDown(self):
        cuenta._CACHE.clear()

    def test_find_saved_variables_orders_by_mtime(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            old = write_saved_variables(root, "CuentaA", "GoldPilot.lua", "", 1_000)
            new = write_saved_variables(root, "CuentaB", "GoldPilotDev.lua", "", 2_000)
            write_saved_variables(root, "CuentaB", "Other.lua", "", 3_000)
            self.assertEqual(cuenta.find_saved_variables(root), [new, old])
            self.assertEqual(cuenta.find_saved_variables(root / "sin-juego"), [])

    def test_load_newest_account_with_sections_and_cache(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            write_saved_variables(root, "CuentaA", "GoldPilot.lua", ACCOUNT_TEXT % "Viejo", 1_000)
            newest = write_saved_variables(root, "CuentaB", "GoldPilot.lua", ACCOUNT_TEXT % "Nuevo", 2_000)

            data = cuenta.load_account(root)
            self.assertEqual(data["path"], str(newest))
            self.assertEqual(data["mtime"], 2_000)
            self.assertEqual(data["ledger"], [
                {"t": 1, "kind": "sell", "name": "Uno"},
                {"t": 2, "kind": "buy", "name": "Dos"},
            ])
            self.assertEqual(data["sessions"], [{"char": "Personaje"}])
            self.assertEqual(data["shopping"], {123: {"itemID": 123, "max": 500}})
            self.assertEqual(data["chars"], {"Nuevo": {"gold": 10}})
            self.assertEqual(data["itemNames"], {"Uno": 1})
            self.assertEqual(data["personal"], {"Uno": True})
            self.assertEqual(data["houses"], {"Alliance": {"cut": 0.05}})

            self.assertIs(cuenta.load_account(root), data)

            # Mismo mtime: no se vuelve a leer aunque el contenido haya cambiado.
            newest.write_text('GoldPilotDB = { ["chars"] = { ["Otro"] = {} } }', encoding="utf-8")
            os.utime(newest, (2_000, 2_000))
            self.assertIs(cuenta.load_account(root), data)

    def test_broken_file_returns_last_good_result(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = write_saved_variables(root, "CuentaA", "GoldPilot.lua", ACCOUNT_TEXT % "Nuevo", 1_000)
            good = cuenta.load_account(root)
            self.assertIsNotNone(good)

            path.write_text('GoldPilotDB = { ["chars"] = {', encoding="utf-8")
            os.utime(path, (2_000, 2_000))
            self.assertIs(cuenta.load_account(root), good)

    def test_broken_file_without_cache_returns_none(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            write_saved_variables(root, "CuentaA", "GoldPilot.lua", "GoldPilotDB = {", 1_000)
            self.assertIsNone(cuenta.load_account(root))
            self.assertIsNone(cuenta.load_account(root / "sin-juego"))


if __name__ == "__main__":
    unittest.main()
