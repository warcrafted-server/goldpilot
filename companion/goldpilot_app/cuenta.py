"""Lectura de los datos que el addon guarda en las SavedVariables del juego."""

import re
from datetime import date
from pathlib import Path

from . import savedvars


# Último dato bueno de cada archivo: ruta -> (mtime, datos).
_CACHE = {}


def _mtime(path):
    try:
        return path.stat().st_mtime
    except OSError:
        return -1.0


def find_saved_variables(game):
    """GoldPilot.lua y GoldPilotDev.lua de todas las cuentas, el más reciente primero."""
    root = Path(game) / "WTF" / "Account"
    if not root.is_dir():
        return []
    found = []
    try:
        accounts = list(root.iterdir())
    except OSError:
        return []
    for account in accounts:
        saved = account / "SavedVariables"
        for name in ("GoldPilot.lua", "GoldPilotDev.lua"):
            path = saved / name
            try:
                if path.is_file():
                    found.append(path)
            except OSError:
                continue
    found.sort(key=_mtime, reverse=True)
    return found


def _section_dict(value):
    return value if isinstance(value, dict) else {}


def _section_list(value):
    # El libro se guarda por años; se devuelve una sola lista de operaciones.
    if isinstance(value, list):
        return value
    if not isinstance(value, dict):
        return []
    result = []
    for year in sorted(value, key=str):
        entries = value[year]
        if isinstance(entries, list):
            result.extend(entries)
    return result


def _names_by_id(item_names):
    # itemNames va como {nombre: id}; se invierte y el orden alfabético fija qué nombre gana.
    names = {}
    for name in sorted(item_names, key=str):
        item_id = item_names[name]
        if isinstance(name, str) and isinstance(item_id, int) and not isinstance(item_id, bool):
            names.setdefault(item_id, name)
    return names


def _vendor_prices(value):
    prices = {}
    if not isinstance(value, dict):
        return prices
    for item_id, price in value.items():
        if (isinstance(item_id, int) and not isinstance(item_id, bool)
                and isinstance(price, int) and not isinstance(price, bool) and price > 0):
            prices[item_id] = price
    return prices


_PROFIT_CAMPOS = ("bought", "spent", "sold", "revenue", "profit", "cost", "lost", "lostQty",
                  "failed")
_PROFIT_DIA = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _numero(value):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def _plain(value):
    number = float(value)
    return int(number) if number.is_integer() else number


def _profit_entry(value):
    entry = value if isinstance(value, dict) else {}
    return {field: _plain(_numero(entry.get(field)) or 0) for field in _PROFIT_CAMPOS}


def _profit_stock(value):
    stock = {}
    if not isinstance(value, dict):
        return stock
    for character, entries in value.items():
        if not isinstance(character, str) or not isinstance(entries, dict):
            continue
        items = {}
        for item_id, entry in entries.items():
            if (not isinstance(item_id, int) or isinstance(item_id, bool) or item_id <= 0
                    or not isinstance(entry, dict)):
                continue
            qty, cost = _numero(entry.get("qty")), _numero(entry.get("cost"))
            if qty is None or cost is None:
                continue
            items[item_id] = {"qty": _plain(qty), "cost": _plain(cost)}
        if items:
            stock[character] = items
    return stock


def _profit_days(value):
    # Los días antiguos pueden no traer items, cost, lost ni failed: cuentan como ceros.
    days = {}
    if not isinstance(value, dict):
        return days
    for key, day in value.items():
        if not isinstance(key, str) or not _PROFIT_DIA.match(key):
            continue
        try:
            date.fromisoformat(key)
        except ValueError:
            continue
        if not isinstance(day, dict):
            continue
        row = _profit_entry(day)
        row["items"] = {}
        entries = day.get("items")
        if isinstance(entries, dict):
            for item_id, entry in entries.items():
                if (isinstance(item_id, int) and not isinstance(item_id, bool) and item_id > 0
                        and isinstance(entry, dict)):
                    row["items"][item_id] = _profit_entry(entry)
        days[key] = row
    return days


def _profit(value):
    value = value if isinstance(value, dict) else {}
    return {"stock": _profit_stock(value.get("stock")), "days": _profit_days(value.get("days"))}


def _data(path, mtime, values):
    database = values.get("GoldPilotDB")
    if not isinstance(database, dict):
        database = {}
    item_names = _section_dict(database.get("itemNames"))
    return {
        "path": str(path),
        "mtime": float(mtime),
        "ledger": _section_list(database.get("ledger")),
        "sessions": database.get("sessions"),
        "shopping": _section_dict(database.get("shopping")),
        "chars": _section_dict(database.get("chars")),
        "itemNames": item_names,
        "namesById": _names_by_id(item_names),
        "vendorPrices": _vendor_prices(database.get("vendorPrices")),
        "personal": database.get("personal"),
        "houses": _section_dict(database.get("houses")),
        "profit": _profit(database.get("profit")),
    }


def load_account(game):
    """Datos de la SavedVariables más reciente, o None si no hay ninguna legible."""
    for path in find_saved_variables(game):
        mtime = _mtime(path)
        cached = _CACHE.get(path)
        if cached is not None and cached[0] == mtime:
            return cached[1]
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
            values = savedvars.parse(text)
        except (OSError, savedvars.SavedVarsError):
            return cached[1] if cached is not None else None
        data = _data(path, mtime, values)
        _CACHE[path] = (mtime, data)
        return data
    return None
