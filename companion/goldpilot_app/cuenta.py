"""Lectura de los datos que el addon guarda en las SavedVariables del juego."""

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
