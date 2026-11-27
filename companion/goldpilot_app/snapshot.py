"""Normalización de anuncios de la API de subastas."""


def normalize(auctions):
    result = {}
    for auction in auctions:
        item = auction.get("item") or {}
        item_id = item.get("id")
        if item_id is None or str(item_id) == "82800":
            continue
        try:
            quantity = int(auction.get("quantity", 1))
            price = auction.get("unit_price")
            if price is None:
                buyout = auction.get("buyout")
                if buyout is None or quantity <= 0:
                    continue
                price = float(buyout) / quantity
            else:
                price = float(price)
        except (TypeError, ValueError, OverflowError):
            continue
        if quantity <= 0 or price <= 0:
            continue
        bonuses = item.get("bonus_lists") or []
        key = str(item_id)
        if bonuses:
            try:
                key += ":" + "-".join(str(value) for value in sorted(int(bonus) for bonus in bonuses))
            except (TypeError, ValueError, OverflowError):
                continue
        listing_id = auction.get("id")
        if listing_id is None:
            continue
        result[str(listing_id)] = [key, quantity, price, auction.get("time_left", "")]
    return result


def group(listings):
    result = {}
    for listing in listings.values():
        key, quantity, price, _ = listing
        result.setdefault(key, []).append((price, quantity))
    return result
