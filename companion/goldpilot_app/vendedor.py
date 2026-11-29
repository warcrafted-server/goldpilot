"""Cálculo de la pestaña Vendedor a partir de las fotos y el libro del addon.

below_vendor() recorre una foto completa y agrupa por clave las subastas que
están por debajo del precio de vendedor. history() resume las fotos horarias y
own_sales() busca en el libro ventas que se hicieron por menos de lo que valían.
"""

import math

DESCUENTO_SUBASTA = 0.95
RECARGO_VENTA = 1.2
EN_VENTA_MINIMO = 5


def _number(value):
    if value is None or isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    return number if math.isfinite(number) else None


def _plain(value):
    number = float(value)
    return int(number) if number.is_integer() else number


def _base(key):
    base = str(key).split(":", 1)[0]
    return int(base) if base.isdigit() else None


def _precio(value):
    """Precio en cobre: número positivo, o None."""
    number = _number(value)
    if number is None or number <= 0:
        return None
    return int(number) if number.is_integer() else number


def _vendor_of(vendor, item_id):
    if not isinstance(vendor, dict) or item_id is None:
        return None
    for key in (item_id, str(item_id)):
        price = _precio(vendor.get(key))
        if price is not None:
            return price
    return None


def _mapas(value):
    """Acepta {nombre: id} o {id: nombre} y devuelve ambos sentidos."""
    by_name, by_id = {}, {}
    if not isinstance(value, dict):
        return by_name, by_id
    for key, item in value.items():
        if isinstance(key, int) and not isinstance(key, bool):
            if isinstance(item, str) and item:
                by_id.setdefault(key, item)
            continue
        if not isinstance(key, str):
            continue
        if key.isdigit():
            if isinstance(item, str) and item:
                by_id.setdefault(int(key), item)
        elif isinstance(item, int) and not isinstance(item, bool):
            by_name.setdefault(key, item)
    for item_id, name in by_id.items():
        by_name.setdefault(name, item_id)
    return by_name, by_id


def _entry_id(entry, by_name):
    number = _number(entry.get("itemID"))
    if number is not None and number > 0 and number.is_integer():
        return int(number)
    name = entry.get("name")
    if isinstance(name, str):
        found = by_name.get(name)
        if isinstance(found, int) and not isinstance(found, bool):
            return found
    return None


def _entry_name(entry, item_id, by_id):
    name = entry.get("name")
    if isinstance(name, str) and name:
        return name
    if item_id is not None:
        name = by_id.get(item_id)
        if isinstance(name, str) and name:
            return name
    return None


def below_vendor(listings, vendor):
    """Subastas de la foto por debajo del precio de vendedor, por clave."""
    rows = {}
    if not isinstance(listings, dict):
        return []
    for listing in listings.values():
        if not isinstance(listing, (list, tuple)) or len(listing) < 3:
            continue
        key = str(listing[0])
        item_id = _base(key)
        price = _vendor_of(vendor, item_id)
        if price is None:
            continue
        quantity = _number(listing[1])
        unit = _number(listing[2])
        if quantity is None or unit is None or quantity <= 0 or unit <= 0:
            continue
        if unit >= price:
            continue
        row = rows.get(key)
        if row is None:
            row = {"clave": key, "id": item_id, "unidades": 0.0, "subastas": 0,
                   "minimo": unit, "vendedor": price, "coste": 0.0, "ganancia": 0.0}
            rows[key] = row
        row["unidades"] += quantity
        row["subastas"] += 1
        row["minimo"] = min(row["minimo"], unit)
        row["coste"] += unit * quantity
        row["ganancia"] += (price - unit) * quantity
    result = list(rows.values())
    for row in result:
        row["unidades"] = _plain(row["unidades"])
        row["minimo"] = _plain(row["minimo"])
        row["coste"] = _plain(row["coste"])
        row["ganancia"] = _plain(row["ganancia"])
    result.sort(key=lambda row: (-row["ganancia"], row["clave"]))
    return result


def history(rows, vendor):
    """Cuántas fotos horarias estuvieron por debajo del vendedor y la mejor diferencia."""
    result = {}
    for row in rows or ():
        if not isinstance(row, (list, tuple)) or len(row) < 3:
            continue
        key = str(row[0])
        item_id = _base(key)
        price = _vendor_of(vendor, item_id)
        timestamp = _number(row[1])
        minimum = _number(row[2])
        if price is None or timestamp is None or minimum is None or minimum >= price:
            continue
        item = result.get(key)
        if item is None:
            item = {"clave": key, "id": item_id, "horas": 0, "ultima": timestamp,
                    "mejor": 0, "fotos": set()}
            result[key] = item
        item["fotos"].add(timestamp)
        item["ultima"] = max(item["ultima"], timestamp)
        item["mejor"] = max(item["mejor"], price - minimum)
    result_rows = []
    for item in result.values():
        item["horas"] = len(item.pop("fotos"))
        item["ultima"] = _plain(item["ultima"])
        item["mejor"] = _plain(item["mejor"])
        result_rows.append(item)
    result_rows.sort(key=lambda row: (-row["horas"], -row["mejor"], row["clave"]))
    return result_rows


def _current_price(prices, item_id):
    """Mediana y unidades en venta de un objeto, incluidas sus variantes de equipo."""
    if not isinstance(prices, dict) or item_id is None:
        return None, None
    price = prices.get(str(item_id))
    if price is None:
        price = prices.get(item_id)
    if price is None:
        # Equipo con variante: si no hay clave base, la variante con más unidades.
        candidates = [value for key, value in prices.items()
                      if _base(key) == item_id and isinstance(value, (list, tuple))
                      and len(value) >= 3]
        if candidates:
            price = max(candidates, key=lambda value: _number(value[2]) or 0.0)
    if not isinstance(price, (list, tuple)) or len(price) < 3:
        return None, None
    return _number(price[1]), _number(price[2])


def own_sales(ledger, prices, vendor, ids_by_name):
    """Ventas propias que dejaron oro sobre la mesa, al vendedor o en la subasta."""
    by_name, by_id = _mapas(ids_by_name)
    al_vendedor, en_subasta = {}, {}
    for entry in ledger or []:
        if not isinstance(entry, dict) or entry.get("kind") != "sell":
            continue
        quantity = _number(entry.get("qty"))
        if quantity is None or quantity <= 0:
            continue
        item_id = _entry_id(entry, by_name)
        name = _entry_name(entry, item_id, by_id)
        if name is None and item_id is None:
            continue
        collected = _number(entry.get("net"))
        if collected is None:
            collected = (_number(entry.get("gross")) or 0.0) - (_number(entry.get("cut")) or 0.0)
        key = item_id if item_id is not None else name
        if entry.get("venue") == "vendor":
            row = al_vendedor.get(key)
            if row is None:
                row = {"nombre": name, "id": item_id, "unidades": 0.0, "cobrado": 0.0}
                al_vendedor[key] = row
            row["unidades"] += quantity
            row["cobrado"] += collected
        else:
            price = _vendor_of(vendor, item_id)
            if price is None:
                continue
            row = en_subasta.get(key)
            if row is None:
                row = {"nombre": name, "id": item_id, "unidades": 0.0, "neto": 0.0,
                       "vendedor": price}
                en_subasta[key] = row
            row["unidades"] += quantity
            row["neto"] += collected

    perdidas_vendedor = []
    for row in al_vendedor.values():
        units = _plain(row["unidades"])
        collected = _plain(row["cobrado"])
        row["unidades"], row["cobrado"] = units, collected
        if units <= 0:
            continue
        median, available = _current_price(prices, row["id"])
        if median is None or available is None or available < EN_VENTA_MINIMO:
            continue
        unit = median * DESCUENTO_SUBASTA
        sold_unit = collected / units
        if not unit > sold_unit * RECARGO_VENTA:
            continue
        row["mediana"] = _plain(median)
        row["en_venta"] = _plain(available)
        row["perdido"] = int((unit - sold_unit) * units)
        perdidas_vendedor.append(row)

    perdidas_subasta = []
    for row in en_subasta.values():
        units = _plain(row["unidades"])
        total = row.pop("neto")
        row["unidades"] = units
        if units <= 0:
            continue
        unit = total / units
        price = row["vendedor"]
        if unit >= price:
            continue
        row["neto_unitario"] = _plain(unit)
        row["perdido"] = int((price - unit) * units)
        perdidas_subasta.append(row)

    return {
        "al_vendedor": sorted(perdidas_vendedor,
                              key=lambda row: (-row["perdido"], row["nombre"] or "",
                                               row["id"] or 0)),
        "en_subasta": sorted(perdidas_subasta,
                             key=lambda row: (-row["perdido"], row["nombre"] or "",
                                              row["id"] or 0)),
    }
