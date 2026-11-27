"""Resúmenes de precios por cantidad."""

import math


def summarize(listings, share=0.15):
    valid = [(float(price), int(quantity)) for price, quantity in listings if quantity is not None and int(quantity) > 0]
    total = sum(quantity for _, quantity in valid)
    if total <= 0:
        return None
    valid.sort(key=lambda listing: listing[0])
    target = max(1, math.ceil(total * share))
    median_position = math.ceil(target / 2)
    covered = 0
    p50 = None
    for price, quantity in valid:
        covered += quantity
        if p50 is None and covered >= median_position:
            p50 = price
        if covered >= target:
            break
    return {"min": max(1, math.floor(valid[0][0])), "p50": max(1, math.floor(p50)), "qty": max(1, math.floor(total))}
