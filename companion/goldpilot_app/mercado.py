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
FOTOS_DE_RESERVA = 24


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


def usuales(medians):
    """Mediana habitual por clave: solo con al menos 3 días de historia y precio positivo."""
    result = {}
    for key, values in (medians or {}).items():
        if len(values) >= DIAS_MINIMOS:
            usual = statistics.median(values)
            if usual > 0:
                result[key] = usual
    return result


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
    habituales = usuales(medians)

    subidas, bajadas = [], []
    for key, usual in habituales.items():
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
    for key, usual in habituales.items():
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


def lasting(rows, usual, photos, rates, now):
    """Gangas que aguantaron varias fotos horarias seguidas y cuánto suelen durar.

    Cada clave se compara solo con las fotos de su flujo: objetos y materiales se
    fotografían con un segundo de diferencia y mezclar ambos cortaría las rachas.
    Una racha son fotos consecutivas en las que el mínimo de la clave está al menos
    un 30 % por debajo de su precio habitual; una foto sin la clave (o por encima del
    umbral) corta la racha. Sin tres días de historia se usa la mediana de los p50 de
    la ventana como habitual de reserva, si la clave aparece en 24 fotos o más.
    Solo entra en duran lo que además se vende (misma rotación que las reventas).
    """
    rows = rows or {}
    usual = usual or {}
    rates = rates or {}
    photos = {flow: [timestamp for timestamp in (times or ()) if timestamp <= now]
              for flow, times in (photos or {}).items()}
    duran, duracion = [], []
    for key in set(usual) | set(rows):
        flow, prices = rows.get(key, (None, ()))
        habitual = usual.get(key)
        reserva = habitual is None
        if reserva:
            medianas = [p50 for _t, _min, p50 in prices if p50 is not None]
            if len(prices) < FOTOS_DE_RESERVA or not medianas:
                continue
            habitual = statistics.median(medianas)
            if habitual <= 0:
                continue
        prices = {timestamp: minimum for timestamp, minimum, _p50 in prices}
        times = photos.get(flow, ())
        rachas = []
        inicio = None
        minimo = None
        for index, timestamp in enumerate(times):
            price = prices.get(timestamp)
            if price is not None and price <= habitual * DESCUENTO_REVENTA:
                if inicio is None:
                    inicio, minimo = index, price
                else:
                    minimo = min(minimo, price)
            elif inicio is not None:
                rachas.append((index - inicio, times[inicio], times[index - 1], False, minimo))
                inicio = None
        if inicio is not None:
            rachas.append((len(times) - inicio, times[inicio], times[-1], True, minimo))
        if not rachas:
            continue
        rate = rates.get(key)
        sold_day, observed_hours = rate if rate is not None else (0, 0)
        larga = max(rachas, key=lambda racha: (racha[0], racha[1]))
        if larga[0] >= 2 and observed_hours >= COBERTURA_MINIMA and sold_day > 0:
            horas, desde, hasta, sigue, mejor = larga
            fila = {
                "clave": key, "id": _base(key), "horas": horas, "desde": desde,
                "hasta": hasta, "sigue": sigue, "mejor_min": mejor, "habitual": habitual,
                "ganancia": math.floor(habitual * COMISION) - mejor,
                "ventas_dia": sold_day,
                "unidades": max(1, math.floor(sold_day * DIAS_DE_VENTA)),
            }
            if reserva:
                fila["reserva"] = True
            duran.append(fila)
        if len(rachas) >= 2:
            duracion.append({
                "clave": key, "id": _base(key), "rachas": len(rachas),
                "media_horas": sum(racha[0] for racha in rachas) / len(rachas),
                "max_horas": max(racha[0] for racha in rachas),
            })
    duran.sort(key=lambda row: (not row["sigue"], -row["ganancia"], str(row["clave"])))
    duracion.sort(key=lambda row: (-row["media_horas"], -row["max_horas"], str(row["clave"])))
    return {"duran": duran[:LIMITE], "duracion": duracion[:LIMITE]}
