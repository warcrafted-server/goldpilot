"""Generación del addon de datos que consume GoldPilot."""

import os
import re
import statistics
import tempfile
from pathlib import Path

from . import __version__


MIN_D7_DAYS = 3


class MarketError(Exception):
    pass


def _lua_key(key):
    if re.fullmatch(r"\d+", key):
        return f"[{int(key)}]"
    return f'[{_lua_string(key)}]'


def _lua_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def _atomic_write(path, content):
    temporary = None
    try:
        fd, temporary = tempfile.mkstemp(prefix=path.name + "-", suffix=".tmp", dir=path.parent)
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as output:
            output.write(content)
        os.replace(temporary, path)
        temporary = None
    finally:
        if temporary and os.path.exists(temporary):
            os.unlink(temporary)


def write_market(game, config, store, generated):
    game = Path(game)
    addons = game / "Interface" / "AddOns"
    if not addons.is_dir():
        raise MarketError("no existe Interface/AddOns en la carpeta del juego")
    interface = None
    for addon, toc in (("GoldPilot", "GoldPilot.toc"), ("GoldPilotDev", "GoldPilotDev.toc")):
        toc_path = addons / addon / toc
        try:
            text = toc_path.read_text(encoding="utf-8") if toc_path.is_file() else ""
        except OSError as error:
            raise MarketError(f"no se pudo leer {toc}") from error
        match = re.search(r"^## Interface:\s*(.+?)\s*$", text, re.M)
        if match:
            interface, principal = match.group(1), addon
            break
    if interface is None:
        raise MarketError("no se encontró ## Interface: en GoldPilot.toc ni GoldPilotDev.toc")

    houses = {}
    for faction in ("Alliance", "Horde"):
        house_id = config.get("houses", {}).get(faction)
        if house_id is None:
            continue
        flows = store.market_flows(house_id)
        if not flows:
            continue
        timestamp = max(value[0] for value in flows.values())
        medians = store.market_daily_medians(house_id, timestamp // 86400)
        rates = store.rates(house_id, timestamp)
        items = {}
        for flow_time, rows in flows.values():
            for key, minimum, p50, quantity in rows:
                rate, cover = rates.get(key, (0, 0))
                daily = medians.get(key, [])
                # Con menos días la mediana es casi el precio de hoy y no sirve para comparar.
                d7 = int(statistics.median(daily)) if len(daily) >= MIN_D7_DAYS else 0
                items[key] = f"{minimum}:{p50}:{quantity}:{d7}:{rate:.1f}:{round(cover)}"
        if items:
            houses[faction] = (timestamp, items)
    if not houses:
        return None

    folder = addons / "GoldPilot_Market"
    folder.mkdir(exist_ok=True)
    toc_text = (f"## Interface: {interface}\n## Title: GoldPilot Market (datos)\n"
                f"## Notes: datos de la API de Blizzard Entertainment generados por el programa de GoldPilot; solo para uso personal, no compartir\n## Version: {__version__}\n"
                f"## Category: Campfire Addons\n## IconTexture: Interface\\AddOns\\{principal}\\Media\\Icon\n## Group: {principal}\nMarket.lua\n")
    lines = ["-- Datos de la API de Blizzard Entertainment. Blizzard no avala GoldPilot. Solo para uso personal: no compartas este archivo.",
             f"GoldPilotMarket = {{ format = 1, generated = {int(generated)}, app = {_lua_string(__version__)}, houses = {{}} }}"]
    for faction, (timestamp, items) in houses.items():
        lines.append(f"  GoldPilotMarket.houses.{faction} = (function() return {{ t = {timestamp}, items = {{")
        for key, value in items.items():
            lines.append(f"    {_lua_key(key)} = {_lua_string(value)},")
        lines.append(f"  }} }} end)()")
    _atomic_write(folder / "GoldPilot_Market.toc", toc_text)
    _atomic_write(folder / "Market.lua", "\n".join(lines) + "\n")
    return {faction: len(items) for faction, (_, items) in houses.items()}, folder
