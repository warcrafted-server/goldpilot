"""Detección de la casa de subastas mediante precios observados."""

import re
from pathlib import Path


_SECTION = re.compile(r'^\["([A-Za-z]+)"\]\s*=\s*\{')
_ENTRY = re.compile(r'^\[(?:"([^"]+)"|(\d+))\]\s*=\s*"(\d+):(\d+):')


def candidates(index, faction):
    expected = {"Alliance": "Alliance Auction House", "Horde": "Horde Auction House"}.get(faction)
    if expected is None:
        return []
    return [(auction["id"], auction["name"]) for auction in index.get("auctions", []) if auction.get("name") == expected]


def read_addon_prices(paths):
    result = {"Alliance": {}, "Horde": {}}
    for path in paths:
        with open(path, encoding="utf-8", errors="replace") as source:
            in_prices = False
            faction = None
            for raw_line in source:
                line = raw_line.strip()
                if not in_prices:
                    if line == '["prices"] = {':
                        in_prices = True
                    continue
                section = _SECTION.match(line)
                if section:
                    name = section.group(1)
                    if name in result:
                        faction = name
                    else:
                        faction = None
                        in_prices = False
                    continue
                if faction:
                    entry = _ENTRY.match(line)
                    if entry:
                        key = entry.group(1) if entry.group(1) is not None else entry.group(2)
                        timestamp, minimum = int(entry.group(3)), int(entry.group(4))
                        previous = result[faction].get(key)
                        if previous is None or timestamp > previous[0]:
                            result[faction][key] = (timestamp, minimum)
    for faction, prices in result.items():
        if prices:
            cutoff = max(value[0] for value in prices.values()) - 72 * 3600
            result[faction] = {key: value for key, value in prices.items() if value[0] >= cutoff}
    return result


def find_saved_variables(game_dir):
    root = Path(game_dir) / "WTF" / "Account"
    if not root.is_dir():
        return []
    found = []
    for account in root.iterdir():
        saved = account / "SavedVariables"
        for name in ("GoldPilot.lua", "GoldPilotDev.lua"):
            path = saved / name
            if path.is_file():
                found.append(path)
    return found


def score(api_mins, addon_prices):
    common_keys = api_mins.keys() & addon_prices.keys()
    common = len(common_keys)
    hits = sum(abs(api_mins[key] - addon_prices[key][1]) <= max(1, 0.05 * addon_prices[key][1]) for key in common_keys)
    return (hits / common if common else 0, common)


def choose(scores):
    ordered = sorted(scores.items(), key=lambda pair: pair[1][0], reverse=True)
    if not ordered:
        return None
    house_id, (best_score, common) = ordered[0]
    second_score = ordered[1][1][0] if len(ordered) > 1 else 0
    if common >= 100 and best_score >= 0.5 and best_score >= 2 * second_score:
        return house_id
    return None


def detect(config_houses, index, addon_prices, fetch_mins):
    new_houses, report = {}, {}
    for faction in ("Alliance", "Horde"):
        if faction in config_houses:
            continue
        prices = addon_prices.get(faction) or {}
        possible = candidates(index, faction)
        if not prices:
            report[faction] = {"scores": {}, "reason": "No hay precios observados en el addon."}
            continue
        if not possible:
            report[faction] = {"scores": {}, "reason": "No hay casas candidatas en el índice."}
            continue
        scores = {house_id: score(fetch_mins(house_id), prices) for house_id, _ in possible}
        selected = choose(scores)
        reason = None if selected is not None else "Las puntuaciones no permiten una elección clara."
        if selected is not None:
            new_houses[faction] = selected
        report[faction] = {"scores": scores, "reason": reason}
    return new_houses, report
