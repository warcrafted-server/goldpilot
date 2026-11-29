"""Patrones por hora y día de la semana de la serie de precios de un objeto."""

import statistics
import time

FOTOS_MINIMAS = 3
HORAS_MINIMAS = 6


def _minimo(valores):
    """Mediana de los mínimos de un grupo; None si el grupo no tiene precios."""
    precios = [minimo for minimo, _cantidad in valores if minimo is not None]
    return statistics.median(precios) if precios else None


def _cantidad(valores):
    cantidades = [cantidad for _minimo, cantidad in valores if cantidad is not None]
    return statistics.median(cantidades) if cantidades else None


def patterns(history):
    """Agrupa las fotos por hora y día locales y busca la hora más barata y la más cara.

    `history` es [(t, min, p50, qty)] y solo cuentan las fotos con mínimo. Un grupo
    necesita FOTOS_MINIMAS fotos para salir, y la comparación de horas necesita
    HORAS_MINIMAS horas distintas: con menos, mejor_compra, mejor_venta y diferencia
    quedan a None aunque por_hora y por_dia sí lleven lo que haya.
    """
    horas, dias = {}, {}
    for t, minimo, _p50, cantidad in history or ():
        if minimo is None:
            continue
        local = time.localtime(t)
        horas.setdefault(local.tm_hour, []).append((minimo, cantidad))
        dias.setdefault(local.tm_wday, []).append((minimo, cantidad))

    por_hora = []
    for hora in sorted(horas):
        valores = horas[hora]
        if len(valores) < FOTOS_MINIMAS:
            continue
        por_hora.append({"hora": hora, "min": _minimo(valores),
                         "cantidad": _cantidad(valores), "fotos": len(valores)})

    por_dia = []
    for dia in sorted(dias):
        valores = dias[dia]
        if len(valores) < FOTOS_MINIMAS:
            continue
        por_dia.append({"dia": dia, "min": _minimo(valores),
                        "cantidad": _cantidad(valores), "fotos": len(valores)})

    result = {"por_hora": por_hora, "por_dia": por_dia,
              "mejor_compra": None, "mejor_venta": None, "diferencia": None}
    if len(por_hora) < HORAS_MINIMAS:
        return result
    barata = min(por_hora, key=lambda fila: (fila["min"], fila["hora"]))
    cara = max(por_hora, key=lambda fila: (fila["min"], -fila["hora"]))
    result["mejor_compra"] = barata["hora"]
    result["mejor_venta"] = cara["hora"]
    if barata["min"]:
        result["diferencia"] = round((cara["min"] - barata["min"]) * 100 / barata["min"])
    return result
