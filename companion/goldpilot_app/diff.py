"""Comparación local entre dos snapshots."""

import math

from .summary import summarize


def compare(prev_listings, new_listings, prev_t, new_t):
    elapsed = new_t - prev_t
    if elapsed <= 0 or elapsed > 7200:
        return None
    prev_by_key = {}
    for key, quantity, price, _ in prev_listings.values():
        prev_by_key.setdefault(key, []).append((price, quantity))
    p50s = {key: summarize(listings)["p50"] for key, listings in prev_by_key.items()}
    result = {}
    for listing_id, (key, quantity, price, time_left) in prev_listings.items():
        current = new_listings.get(listing_id)
        if current and current[0] == key and current[2] == price and current[1] < quantity:
            result.setdefault(key, [0, 0])[0] += quantity - current[1]
        elif current is None:
            if time_left in ("LONG", "VERY_LONG") and max(1, math.floor(price)) <= p50s[key]:
                result.setdefault(key, [0, 0])[1] += quantity
    return {key: values for key, values in result.items() if any(values)}
