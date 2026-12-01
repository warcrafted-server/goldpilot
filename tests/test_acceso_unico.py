"""Un único punto de acceso a la subasta: solo State/Scanner.lua lanza consultas al servidor."""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CALLS = ("ReplicateItems", "SendSearchQuery", "SendBrowseQuery", "RequestMoreBrowseResults")
# Una llamada real: el nombre seguido de comillas de cierre o paréntesis (Compat.call("...X", ...)
# o C_AuctionHouse.X(...)); los comentarios y las listas de diagnóstico no cuentan.
PATTERN = re.compile(r"C_AuctionHouse\.(%s)\s*(\(|\"\s*[,)])" % "|".join(CALLS))
ALLOWED = {"State/Scanner.lua"}
# El diagnóstico solo comprueba si la función existe (Compat.has), no la llama.
IGNORED = {"Core/Diag.lua"}


def addon_files():
    toc = (ROOT / "GoldPilot.toc").read_text(encoding="utf-8").splitlines()
    return [line.strip() for line in toc if line.strip().endswith(".lua") and not line.startswith("#")]


class AccesoUnico(unittest.TestCase):
    def test_solo_el_scanner_consulta_la_subasta(self):
        offenders = []
        for name in addon_files():
            if name in ALLOWED or name in IGNORED:
                continue
            for number, line in enumerate((ROOT / name).read_text(encoding="utf-8").splitlines(), 1):
                code = line.split("--", 1)[0]
                if PATTERN.search(code) or re.search(r"Compat\.(call|has)\(\"C_AuctionHouse\.(%s)\"" % "|".join(CALLS), code) and "Compat.call" in code:
                    offenders.append(f"{name}:{number}: {line.strip()}")
        self.assertEqual(offenders, [], "Solo State/Scanner.lua puede consultar la subasta")

    def test_el_scanner_hace_las_cuatro_consultas(self):
        code = (ROOT / "State/Scanner.lua").read_text(encoding="utf-8")
        for call in CALLS:
            self.assertIn(f"C_AuctionHouse.{call}", code)


if __name__ == "__main__":
    unittest.main()
