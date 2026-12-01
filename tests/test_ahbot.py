#!/usr/bin/env python3
"""Simulación de las pruebas de AHBot corrida contra GoldPilot (paso 8 de la migración).

Carga todo el addon con el arnés de tests/ahbot, ejecuta los escenarios y hace además una
recarga con las SavedVariables que quedan. Falla si alguna comprobación imprime FAIL o si
no hay al menos 230 PASS.
"""
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HERE = os.path.join(ROOT, "tests", "ahbot")
MIN_PASS = 230


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def toc_files():
    return [line.strip().replace("\\", "/")
            for line in read(os.path.join(ROOT, "GoldPilot.toc")).splitlines()
            if line.strip() and not line.startswith("#")]


class AHBotSimulation(unittest.TestCase):
    def test_ahbot_completo(self):
        try:
            from lupa.lua51 import LuaRuntime
        except ImportError:
            self.skipTest("Falta lupa (Lua 5.1) para ejecutar las pruebas.")

        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(read(os.path.join(HERE, "harness.lua")))
        sources = [(name, read(os.path.join(ROOT, name))) for name in toc_files()]
        load = lua.eval("function(code, name) local f, err = loadstring(code, name); "
                        "if not f then error(err) end; f('GoldPilot', NS) end")

        def load_addon():
            lua.execute("NS = {}")
            for name, source in sources:
                load(source, name)

        load_addon()
        lua.execute(read(os.path.join(HERE, "scenarios.lua")))

        # Recarga: nuevo espacio del addon con las SavedVariables que quedaron (como run_tests.py).
        lua.execute("AuctionHouseFrame.Tabs = { CreateFrame('Button'), CreateFrame('Button'), "
                    "CreateFrame('Button') }")
        load_addon()
        reloaded = lua.execute("""
            fire('ADDON_LOADED', 'GoldPilot'); fire('PLAYER_LOGIN')
            local n = 0
            for _ in pairs(NS.Deals.items) do n = n + 1 end
            return n
        """)

        # Cada comprobación sale dos veces, como en el original: en vivo y en el volcado del
        # chat. Con las dos salidas el conjunto da las ~246 líneas PASS del run_tests.py de AHBot.
        lines = [str(x) for x in lua.eval("LIVE").values()]
        lines += [str(x) for x in lua.eval("CHAT").values()]
        lines.append(("PASS " if reloaded > 0 else "FAIL ")
                     + "tras /reload las gangas guardadas vuelven -> " + str(reloaded))

        failures = [line for line in lines if line.startswith("FAIL")]
        passes = sum(1 for line in lines if line.startswith("PASS"))
        if failures:
            self.fail("Comprobaciones fallidas:\n" + "\n".join(failures))
        if passes < MIN_PASS:
            self.fail("Solo %d PASS (se esperaban al menos %d)." % (passes, MIN_PASS))


if __name__ == "__main__":
    unittest.main()
