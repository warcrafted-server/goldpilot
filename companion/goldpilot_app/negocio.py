"""Informe del negocio de comprar en la subasta y vender al vendedor.

report() resume GoldPilotDB.profit (Engine/Profit.lua) por periodos, semanas,
meses y objetos. Los importes van en cobres, como los guarda el addon; los días
antiguos sin items, cost, lost ni failed cuentan como ceros.
"""

import math
import re
from datetime import date, timedelta

_DIA = re.compile(r"^\d{4}-\d{2}-\d{2}$")
_CAMPOS = ("bought", "spent", "sold", "revenue", "profit", "cost", "lost", "lostQty", "failed")


def _number(value):
    """Número finito, o None; los booleanos no cuentan como números."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    return value if math.isfinite(value) else None


def _plain(value):
    number = float(value)
    return int(number) if number.is_integer() else number


def _entry(value):
    """Totales de un día u objeto con los campos que falten a cero."""
    if not isinstance(value, dict):
        value = {}
    return {field: _number(value.get(field)) or 0 for field in _CAMPOS}


def _accumulate(target, entry):
    for field in _CAMPOS:
        target[field] += entry[field]


def _totals(total):
    # El addon redondea la rentabilidad con floor(x + 0.5).
    roi = None
    if total["cost"] != 0:
        roi = int(math.floor(total["profit"] * 100 / total["cost"] + 0.5))
    return {
        "invertido": _plain(total["spent"]),
        "vendido": _plain(total["revenue"]),
        "ganancia": _plain(total["profit"]),
        "coste_vendido": _plain(total["cost"]),
        "rendimiento": roi,
        "perdidas": _plain(total["lost"]),
        "perdidas_uds": _plain(total["lostQty"]),
        "fallidas": _plain(total["failed"]),
        "compradas": _plain(total["bought"]),
        "vendidas": _plain(total["sold"]),
    }


def _dias(profit):
    """Días saneados: clave AAAA-MM-DD válida, totales por día y por objeto."""
    if not isinstance(profit, dict):
        return {}
    days = profit.get("days")
    if not isinstance(days, dict):
        return {}
    result = {}
    for key, value in days.items():
        if not isinstance(key, str) or not _DIA.match(key):
            continue
        try:
            date.fromisoformat(key)
        except ValueError:
            continue
        if not isinstance(value, dict):
            continue
        row = _entry(value)
        items = {}
        raw_items = value.get("items")
        if isinstance(raw_items, dict):
            for item_id, item in raw_items.items():
                if (isinstance(item_id, int) and not isinstance(item_id, bool)
                        and item_id > 0 and isinstance(item, dict)):
                    items[item_id] = _entry(item)
        row["items"] = items
        result[key] = row
    return result


def item_ids(profit):
    """Identificadores de objeto que aparecen en el registro, para ponerles nombre."""
    ids = set()
    for row in _dias(profit).values():
        ids.update(row["items"])
    stock = profit.get("stock") if isinstance(profit, dict) else None
    if isinstance(stock, dict):
        for entries in stock.values():
            if not isinstance(entries, dict):
                continue
            for item_id, value in entries.items():
                if (isinstance(item_id, int) and not isinstance(item_id, bool)
                        and item_id > 0 and isinstance(value, dict)):
                    ids.add(item_id)
    return ids


def _suma(dias, start, end):
    total = dict.fromkeys(_CAMPOS, 0)
    for key, row in dias.items():
        day = date.fromisoformat(key)
        if start <= day <= end:
            _accumulate(total, row)
    return total


def _periodo(dias, start, end):
    return _totals(_suma(dias, start, end))


def _semanas(dias, today, count=56):
    monday = today - timedelta(days=today.weekday())
    rows = []
    for index in range(count):
        start = monday - timedelta(days=7 * index)
        end = today if index == 0 else start + timedelta(days=6)
        row = {"etiqueta": start.isoformat()}
        row.update(_periodo(dias, start, end))
        rows.append(row)
    return rows


def _meses(dias, today, count=13):
    rows = []
    for index in range(count):
        number = today.year * 12 + today.month - 1 - index
        year, month = divmod(number, 12)
        month += 1
        start = date(year, month, 1)
        if index == 0:
            end = today
        else:
            end = date(year + (month == 12), month % 12 + 1, 1) - timedelta(days=1)
        row = {"etiqueta": "%04d-%02d" % (year, month)}
        row.update(_periodo(dias, start, end))
        rows.append(row)
    return rows


def _por_objeto(dias, start, end, names):
    acumulado = {}
    for key, row in dias.items():
        if not start <= date.fromisoformat(key) <= end:
            continue
        for item_id, item in row["items"].items():
            target = acumulado.setdefault(item_id, dict.fromkeys(_CAMPOS, 0))
            for field in _CAMPOS:
                target[field] += item[field]
    rows = []
    for item_id, total in acumulado.items():
        row = {"id": item_id, "nombre": names.get(item_id)}
        row.update(_totals(total))
        rows.append(row)
    rows.sort(key=lambda row: (-row["ganancia"], row["id"]))
    return rows


def _sin_vender(profit, vendor_prices, names):
    stock = profit.get("stock") if isinstance(profit, dict) else None
    if not isinstance(stock, dict):
        stock = {}
    prices = vendor_prices if isinstance(vendor_prices, dict) else {}
    acumulado = {}
    for entries in stock.values():
        if not isinstance(entries, dict):
            continue
        for item_id, entry in entries.items():
            if not isinstance(item_id, int) or isinstance(item_id, bool) or item_id <= 0:
                continue
            if not isinstance(entry, dict):
                continue
            qty = _number(entry.get("qty"))
            cost = _number(entry.get("cost"))
            if qty is None or qty <= 0 or cost is None or cost < 0:
                continue
            item = acumulado.setdefault(item_id, {"unidades": 0, "coste": 0, "valor": 0})
            item["unidades"] += qty
            item["coste"] += cost
            price = _number(prices.get(item_id))
            if price is not None and price > 0:
                item["valor"] += price * qty
    objetos = []
    for item_id, item in acumulado.items():
        objetos.append({
            "id": item_id,
            "nombre": names.get(item_id),
            "unidades": _plain(item["unidades"]),
            "coste": _plain(item["coste"]),
            "valor": _plain(item["valor"]),
        })
    objetos.sort(key=lambda row: (-row["valor"], row["id"]))
    return {
        "unidades": _plain(sum(row["unidades"] for row in objetos)),
        "coste": _plain(sum(row["coste"] for row in objetos)),
        "valor_vendedor": _plain(sum(row["valor"] for row in objetos)),
        "objetos": objetos,
    }


def report(profit, today, vendor_prices, names):
    """Informe del negocio con el vendedor a partir de GoldPilotDB.profit."""
    if isinstance(today, date):
        today = date(today.year, today.month, today.day)
    else:
        raise TypeError("today debe ser una fecha")
    names = names if isinstance(names, dict) else {}
    dias = _dias(profit)
    monday = today - timedelta(days=today.weekday())
    first = today.replace(day=1)
    d7 = today - timedelta(days=6)
    d30 = today - timedelta(days=29)
    return {
        "periodos": {
            "hoy": _periodo(dias, today, today),
            "semana": _periodo(dias, monday, today),
            "mes": _periodo(dias, first, today),
            "d7": _periodo(dias, d7, today),
            "d30": _periodo(dias, d30, today),
        },
        "semanas": _semanas(dias, today),
        "meses": _meses(dias, today),
        "por_objeto": _por_objeto(dias, d30, today, names),
        "sin_vender": _sin_vender(profit, vendor_prices, names),
    }
