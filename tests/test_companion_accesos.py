import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
import crear_accesos


class ShortcutTests(unittest.TestCase):
    def test_creates_four_shortcuts_with_escaped_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "carpeta d'Ana"
            root.mkdir()
            (root / "pythonw.exe").touch()
            calls = []
            with redirect_stdout(StringIO()):
                crear_accesos.main([], desktop=root, runner=lambda arguments, **kwargs: calls.append(arguments),
                                   executable=root / "python.exe")
            self.assertEqual(len(calls), 4)
            self.assertEqual(len(calls[0]), 5)
            script = calls[0][-1]
            self.assertIn("carpeta d''Ana", script)
            self.assertIn("$s.Arguments='-m goldpilot_app iniciar --aviso'", script)
            self.assertIn("$s.Arguments='-m goldpilot_app panel'", calls[-1][-1])

    def test_remove_deletes_only_its_shortcuts(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "Parar GoldPilot.lnk").touch()
            (root / "Otro.lnk").touch()
            with redirect_stdout(StringIO()):
                self.assertEqual(crear_accesos.main(["--quitar"], desktop=root), 0)
            self.assertEqual([path.name for path in root.iterdir()], ["Otro.lnk"])


if __name__ == "__main__":
    unittest.main()
