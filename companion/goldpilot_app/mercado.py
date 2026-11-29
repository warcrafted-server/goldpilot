"""Cálculo de la pestaña Mercado a partir de los datos ya guardados."""

import math
import statistics

LIMITE = 50
DIAS_MINIMOS = 3
CANTIDAD_MINIMA = 20
CAMBIO_MINIMO = 15
DESCUENTO_REVENTA = 0.7
COMISION = 0.95
COBERTURA_MINIMA = 4
DIAS_DE_VENTA = 2


def _base(key):
    base = str(key).split(":", 1)[0]
    return int(base) if base.isdigit() else None


def _nombre(names, item_id):
    if item_id is None:
        return None
    name = names.get(item_id)
    if name is None:
        name = names.get(str(item_id))
    return name if isinstance(name, str) else None


def _fila(key, latest, names, usual=None, cambio=None, ventas_dia=None,
          ganancia=None, unidades=None, valor=None):
    minimum, median, quantity = latest[key]
    item_id = _base(key)
    row = {
        "clave": key,
        "id": item_id,
        "nombre": _nombre(names, item_id),
        "min": minimum,
        "mediana": median,
        "cantidad": quantity,
    }
    if usual is not None:
        row["habitual"] = usual
    if cambio is not None:
        row["cambio"] = cambio
    if ventas_dia is not None:
        row["ventas_dia"] = ventas_dia
    if ganancia is not None:
        row["ganancia"] = ganancia
    if unidades is not None:
        row["unidades"] = unidades
    if valor is not None:
        row["valor"] = valor
    return row


def market(latest, medians, rates, sold24, names):
    """Listas de subidas, bajadas, lo más vendido y reventas para una casa."""
    names = names or {}
    usuales = {}
    for key, values in medians.items():
        if len(values) >= DIAS_MINIMOS:
            usual = statistics.median(values)
            if usual > 0:
                usuales[key] = usual

    subidas, bajadas = [], []
    for key, usual in usuales.items():
        price = latest.get(key)
        if price is None or (price[2] or 0) < CANTIDAD_MINIMA or price[1] is None:
            continue
        cambio = round((price[1] - usual) * 100 / usual)
        if cambio >= CAMBIO_MINIMO:
            subidas.append(_fila(key, latest, names, usual=usual, cambio=cambio))
        elif cambio <= -CAMBIO_MINIMO:
            bajadas.append(_fila(key, latest, names, usual=usual, cambio=cambio))
    subidas.sort(key=lambda row: (-row["cambio"], str(row["clave"])))
    bajadas.sort(key=lambda row: (row["cambio"], str(row["clave"])))

    vendidos = []
    for key, units in sold24.items():
        price = latest.get(key)
        if not units or units <= 0 or price is None or price[1] is None:
            continue
        vendidos.append(_fila(key, latest, names, unidades=units, valor=units * price[1]))
    vendidos.sort(key=lambda row: (-row["unidades"], str(row["clave"])))

    reventas = []
    for key, usual in usuales.items():
        price = latest.get(key)
        rate = rates.get(key)
        if price is None or rate is None:
            continue
        minimum = price[0]
        sold_day, hours = rate
        if minimum is None or hours < COBERTURA_MINIMA or sold_day <= 0:
            continue
        if minimum > usual * DESCUENTO_REVENTA:
            continue
        profit = math.floor(usual * COMISION) - minimum
        if profit <= 0:
            continue
        units = max(1, math.floor(sold_day * DIAS_DE_VENTA))
        # No se pueden comprar más unidades de las que hay en venta.
        if price[2]:
            units = min(units, price[2])
        reventas.append(_fila(key, latest, names, usual=usual, ventas_dia=sold_day,
                              ganancia=profit, unidades=units))
    reventas.sort(key=lambda row: (-(row["ganancia"] * row["unidades"]), str(row["clave"])))

    return {
        "subidas": subidas[:LIMITE],
        "bajadas": bajadas[:LIMITE],
        "vendidos": vendidos[:LIMITE],
        "reventas": reventas[:LIMITE],
    }
