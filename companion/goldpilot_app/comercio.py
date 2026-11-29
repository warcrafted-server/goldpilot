"""Cálculos de la pestaña Mi comercio a partir de los datos del addon.

summary() e items() replican Ledger.summary y Ledger.items. trading() replica
Trading.analyze y usa las mismas claves que el addon: en cada objeto, name,
itemID, last, bought, spent, sold, income, resold, vendorSold, vendorIncome,
resaleProfit, other, otherIncome, stock, stockCost, personal, avgBuy y avgSell;
en los totales, spent, income, balance, resaleProfit, otherIncome, stockCost y
personalSpent. Los importes van redondeados como en el addon.

by_day() reparte las operaciones por día local, cumulative() acumula su balance y
by_char() las reparte por personaje.
sessions() usa la fórmula de Sessions.rate y agrega las zonas de las sesiones;
el botín se valora con la mediana de los precios recibidos (clave de objeto a
(min, mediana, cantidad)) o, si no hay, con el precio de venta al vendedor.
"""

import math
import time

MAX_SESIONES = 30


def _number(value):
    if value is None or isinstance(value, bool):
        return 0.0
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def _tonumber(value):
    """Como tonumber de Lua: None si el valor no es un número."""
    if value is None or isinstance(value, bool):
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def _plain(value):
    number = float(value)
    return int(number) if number.is_integer() else number


def _rounded(value):
    # El addon suma 0,5 antes de truncar; no es round() para los negativos.
    return int(math.floor(_number(value) + 0.5))


def _included(entry, since, char):
    return (_number(entry.get("t")) >= _number(since)
            and (char is None or entry.get("char") == char))


def _rows(value):
    return value.items() if isinstance(value, dict) else ()


def summary(ledger, since=0, char=None):
    """Totales del libro, como Ledger.summary: sales, gross, cut, deposit, net,
    purchases, spent, returns y balance."""
    result = {"sales": 0.0, "gross": 0.0, "cut": 0.0, "deposit": 0.0, "net": 0.0,
              "purchases": 0.0, "spent": 0.0, "returns": 0.0, "balance": 0.0}
    for entry in ledger or []:
        if not isinstance(entry, dict) or not _included(entry, since, char):
            continue
        kind = entry.get("kind")
        if kind == "sell":
            result["sales"] += _number(entry.get("qty"))
            result["gross"] += _number(entry.get("gross"))
            result["cut"] += _number(entry.get("cut"))
            result["deposit"] += _number(entry.get("deposit"))
            result["net"] += _number(entry.get("net"))
        elif kind == "buy":
            result["purchases"] += _number(entry.get("qty"))
            result["spent"] += _number(entry.get("gross"))
        elif kind == "return":
            result["returns"] += _number(entry.get("qty"))
        result["balance"] += _number(entry.get("net"))
    return {key: _plain(value) for key, value in result.items()}


def items(ledger, since=0, char=None):
    """Objetos del libro, como Ledger.items, ordenados por balance absoluto."""
    by_name = {}
    for entry in ledger or []:
        if not isinstance(entry, dict) or not _included(entry, since, char):
            continue
        name = entry.get("name")
        if not isinstance(name, str) or not name:
            continue
        item = by_name.get(name)
        if item is None:
            item = {"name": name, "itemID": None, "sold": 0.0, "gross": 0.0, "deposit": 0.0,
                    "cut": 0.0, "net": 0.0, "bought": 0.0, "spent": 0.0, "returned": 0.0,
                    "balance": 0.0, "last": 0.0, "chars": {}}
            by_name[name] = item
        if item["itemID"] is None:
            item_id = _tonumber(entry.get("itemID"))
            if item_id is not None:
                item["itemID"] = _plain(item_id)
        timestamp, net = _number(entry.get("t")), _number(entry.get("net"))
        if timestamp > item["last"]:
            item["last"] = timestamp
        item["balance"] += net
        entry_char = entry.get("char")
        if entry_char is not None:
            item["chars"][entry_char] = item["chars"].get(entry_char, 0.0) + net
        kind = entry.get("kind")
        if kind == "sell":
            item["sold"] += _number(entry.get("qty"))
            item["gross"] += _number(entry.get("gross"))
            item["deposit"] += _number(entry.get("deposit"))
            item["cut"] += _number(entry.get("cut"))
            item["net"] += net
        elif kind == "buy":
            item["bought"] += _number(entry.get("qty"))
            item["spent"] += _number(entry.get("gross"))
        elif kind == "return":
            item["returned"] += _number(entry.get("qty"))
    result = []
    for item in by_name.values():
        item["chars"] = {key: _plain(value) for key, value in item["chars"].items()}
        item["last"] = _plain(item["last"])
        result.append(item)
    result.sort(key=lambda item: (-abs(item["balance"]), -item["last"], item["name"]))
    return result


def _personal_names(personal):
    if isinstance(personal, dict):
        return {name for name, value in personal.items() if value is True}
    if isinstance(personal, (list, tuple, set, frozenset)):
        return {name for name in personal if isinstance(name, str)}
    return set()


def trading(ledger, personal=None):
    """Objetos y totales de compraventa, como Trading.analyze.

    Las existencias se consumen por lotes FIFO y la ganancia de reventa es
    unidades revendidas por (ingreso unitario neto de comisión - coste unitario
    del lote). Las ventas sin compra previa quedan en other/otherIncome.
    Devuelve (items, totals).
    """
    personales = _personal_names(personal)
    groups = {}
    for index, entry in enumerate(ledger or []):
        if not isinstance(entry, dict) or not isinstance(entry.get("name"), str) or not entry["name"]:
            continue
        if entry.get("kind") not in ("buy", "sell") or _number(entry.get("qty")) <= 0:
            continue
        item = groups.get(entry["name"])
        if item is None:
            item = {"name": entry["name"], "events": [], "itemID": None, "last": None,
                    "bought": 0.0, "spent": 0.0, "sold": 0.0, "income": 0.0, "resold": 0,
                    "vendorSold": 0, "vendorIncome": 0.0, "resaleProfit": 0.0, "other": 0,
                    "otherIncome": 0.0, "stock": 0, "stockCost": 0.0}
            groups[entry["name"]] = item
        item["events"].append((entry, index))
        timestamp = _number(entry.get("t"))
        if item["last"] is None or timestamp > item["last"]:
            item["last"] = timestamp
        item_id = _tonumber(entry.get("itemID"))
        if item_id is not None:
            item["itemID"] = item_id

    result = []
    totals = {"spent": 0.0, "income": 0.0, "balance": 0.0, "resaleProfit": 0.0,
              "otherIncome": 0.0, "stockCost": 0.0, "personalSpent": 0.0}
    for item in groups.values():
        item["events"].sort(key=lambda event: (_number(event[0].get("t")),
                                               0 if event[0].get("kind") == "buy" else 1,
                                               event[1]))
        lots, lot_head = [], 0
        for entry, _index in item["events"]:
            qty, gross = _number(entry.get("qty")), _number(entry.get("gross"))
            if entry.get("kind") == "buy":
                item["bought"] += qty
                item["spent"] += gross
                lots.append([qty, gross / qty])
                continue
            income = gross - _number(entry.get("cut"))
            unit_income = income / qty
            item["sold"] += qty
            item["income"] += income
            if entry.get("venue") == "vendor":
                item["vendorSold"] += qty
                item["vendorIncome"] += income
            left = qty
            while left > 0 and lot_head < len(lots):
                lot = lots[lot_head]
                used = min(left, lot[0])
                item["resold"] += used
                item["resaleProfit"] += used * (unit_income - lot[1])
                lot[0] -= used
                left -= used
                if lot[0] <= 0:
                    lot_head += 1
            if left > 0:
                item["other"] += left
                item["otherIncome"] += left * unit_income
        for lot in lots[lot_head:]:
            item["stock"] += lot[0]
            item["stockCost"] += lot[0] * lot[1]
        item["personal"] = item["name"] in personales
        average_buy = item["spent"] / item["bought"] if item["bought"] > 0 else None
        average_sell = item["income"] / item["sold"] if item["sold"] > 0 else None
        if item["personal"]:
            totals["personalSpent"] += item["spent"]
        else:
            totals["spent"] += item["spent"]
            totals["income"] += item["income"]
            totals["resaleProfit"] += item["resaleProfit"]
            totals["otherIncome"] += item["otherIncome"]
            totals["stockCost"] += item["stockCost"]
        item["spent"] = _rounded(item["spent"])
        item["income"] = _rounded(item["income"])
        item["resaleProfit"] = _rounded(item["resaleProfit"])
        item["otherIncome"] = _rounded(item["otherIncome"])
        item["stockCost"] = _rounded(item["stockCost"])
        item["avgBuy"] = _rounded(average_buy) if average_buy is not None else None
        item["avgSell"] = _rounded(average_sell) if average_sell is not None else None
        # Margen entre el ingreso unitario neto y el coste unitario; sin ambos no hay margen.
        if average_buy and average_sell is not None:
            item["margen"] = _rounded((average_sell - average_buy) * 100 / average_buy)
        else:
            item["margen"] = None
        item["last"] = _plain(item["last"])
        item["itemID"] = _plain(item["itemID"]) if item["itemID"] is not None else None
        item["bought"] = _plain(item["bought"])
        item["sold"] = _plain(item["sold"])
        item["resold"] = _plain(item["resold"])
        item["vendorSold"] = _plain(item["vendorSold"])
        item["vendorIncome"] = _plain(item["vendorIncome"])
        item["other"] = _plain(item["other"])
        item["stock"] = _plain(item["stock"])
        del item["events"]
        result.append(item)
    for key in totals:
        totals[key] = _rounded(totals[key])
    totals["balance"] = _rounded(totals["income"] - totals["spent"])
    return result, totals


def by_day(ledger, since=0, char=None):
    """Ventas netas y gastado de cada día local del equipo, del más antiguo al más nuevo."""
    days = {}
    for entry in ledger or []:
        if not isinstance(entry, dict) or not _included(entry, since, char):
            continue
        kind = entry.get("kind")
        if kind not in ("sell", "buy"):
            continue
        day = time.strftime("%Y-%m-%d", time.localtime(_number(entry.get("t"))))
        row = days.setdefault(day, {"dia": day, "ventas_netas": 0.0, "gastado": 0.0})
        if kind == "sell":
            row["ventas_netas"] += _number(entry.get("net"))
        else:
            row["gastado"] += _number(entry.get("gross"))
    return [{"dia": row["dia"], "ventas_netas": _plain(row["ventas_netas"]),
             "gastado": _plain(row["gastado"])} for row in (days[day] for day in sorted(days))]


def cumulative(by_day_rows):
    """Balance de cada día y el acumulado hasta el final de ese día."""
    result, total = [], 0.0
    for row in by_day_rows or ():
        if not isinstance(row, dict):
            continue
        balance = _number(row.get("ventas_netas")) - _number(row.get("gastado"))
        total += balance
        result.append({"dia": row.get("dia"), "balance_dia": _plain(balance),
                       "acumulado": _plain(total)})
    return result


def by_char(ledger, since=0):
    """Ventas netas, gastado y balance de cada personaje del libro."""
    chars = {}
    for entry in ledger or []:
        if not isinstance(entry, dict) or not _included(entry, since, None):
            continue
        name = entry.get("char")
        name = name if isinstance(name, str) else ""
        row = chars.setdefault(name, {"pj": name, "ventas_netas": 0.0, "gastado": 0.0,
                                      "balance": 0.0})
        kind = entry.get("kind")
        if kind == "sell":
            row["ventas_netas"] += _number(entry.get("net"))
        elif kind == "buy":
            row["gastado"] += _number(entry.get("gross"))
        row["balance"] += _number(entry.get("net"))
    return [{"pj": row["pj"], "ventas_netas": _plain(row["ventas_netas"]),
             "gastado": _plain(row["gastado"]), "balance": _plain(row["balance"])}
            for row in (chars[name] for name in sorted(chars))]


def _median(price):
    if isinstance(price, (tuple, list)):
        value = price[1] if len(price) > 1 else None
    elif isinstance(price, dict):
        value = price.get("mediana", price.get("p50"))
    else:
        return None
    number = _tonumber(value)
    return number if number and number > 0 else None


def _unit(key, prices, vendor):
    price = prices.get(key)
    if price is None:
        price = prices.get(str(key))
    median = _median(price)
    if median is not None:
        return median
    base = str(key).split(":", 1)[0]
    if base.isdigit():
        amount = vendor.get(int(base))
        if amount is None:
            amount = vendor.get(base)
        number = _tonumber(amount)
        if number and number > 0:
            return number
    return 0


def _value(coin, items, prices, vendor):
    total = float(math.floor(_number(coin)))
    for key, amount in _rows(items):
        quantity = math.floor(_number(amount))
        if quantity > 0:
            total += _unit(key, prices, vendor) * quantity
    return _plain(total)


def _rate(total, active):
    if active <= 0:
        return None
    return int(math.floor(total / active * 3600 + 0.5))


def sessions(sessions_list, prices, vendor=None):
    """Sesiones de recolección y zonas agregadas.

    Cada sesión devuelve pj, inicio, activa_s, oro (cobre), valor_botin, total y
    oro_hora; las 30 más recientes primero. Cada zona devuelve mapa, activa_s,
    total y oro_hora, con el nombre del mapa si la sesión lo trae y si no
    "Zona <id>".
    """
    prices = prices if isinstance(prices, dict) else {}
    vendor = vendor if isinstance(vendor, dict) else {}
    rows, zones = [], {}
    for session in sessions_list or []:
        if not isinstance(session, dict):
            continue
        active = _number(session.get("active"))
        coin = math.floor(_number(session.get("coin")))
        value = _value(0, session.get("items"), prices, vendor)
        rows.append({
            "pj": session.get("char"),
            "inicio": _plain(_number(session.get("start"))),
            "activa_s": _plain(active),
            "oro": _plain(coin),
            "valor_botin": value,
            "total": _plain(coin + value),
            "oro_hora": _rate(coin + value, active),
        })
        for map_id, zone in _rows(session.get("maps")):
            if not isinstance(zone, dict):
                continue
            number = _tonumber(map_id)
            if number is None or number <= 0 or number != int(number):
                continue
            item = zones.setdefault(int(number), {"id": int(number), "nombre": None,
                                                  "activa": 0.0, "oro": 0.0, "items": {}})
            item["activa"] += _number(zone.get("active"))
            item["oro"] += math.floor(_number(zone.get("coin")))
            for key, amount in _rows(zone.get("items")):
                item["items"][key] = item["items"].get(key, 0) + math.floor(_number(amount))
            name = zone.get("name")
            if isinstance(name, str) and name and item["nombre"] is None:
                item["nombre"] = name
    rows.sort(key=lambda row: -_number(row["inicio"]))
    agregadas = []
    for item in zones.values():
        total = _value(item["oro"], item["items"], prices, vendor)
        rate = _rate(total, item["activa"])
        agregadas.append((rate if rate is not None else -1, item["id"], {
            "mapa": item["nombre"] or f"Zona {item['id']}",
            "activa_s": _plain(item["activa"]),
            "total": total,
            "oro_hora": rate,
        }))
    agregadas.sort(key=lambda value: (-value[0], value[1]))
    return {"sesiones": rows[:MAX_SESIONES], "zonas": [value[2] for value in agregadas]}
