import sys
import unittest
from pathlib import Path
from unittest.mock import mock_open, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.houses import choose, detect, find_saved_variables, read_addon_prices, score


class HouseTests(unittest.TestCase):
    def test_saved_variables_parsing_and_detection(self):
        saved_variables = "\n".join([
            'GoldPilotDB = {',
            '["prices"] = {',
            '["Alliance"] = {',
            '[1] = "500000:10:12:4|||",',
            '["2:5-6"] = "500001:20:22:4|||",',
            '[3] = "200000:30:32:4|||",',
            '["Horde"] = {',
            '[1] = "500000:10:12:4|||",',
            '["settings"] = {',
            '["Alliance"] = {',
            '[9] = "999999:1:1:1|||",',
            '}',
            '}',
        ])
        with patch("builtins.open", mock_open(read_data=saved_variables)):
            prices = read_addon_prices(["fixture.lua"])
        self.assertEqual(find_saved_variables(Path("missing-game-dir")), [])
        self.assertEqual(prices["Alliance"], {"1": (500000, 10), "2:5-6": (500001, 20)})
        self.assertEqual(prices["Horde"], {"1": (500000, 10)})
        self.assertEqual(score({"1": 10}, {"1": (1, 10)}), (1, 1))
        many = {str(i): 10 for i in range(100)}
        addon = {str(i): (1, 10) for i in range(100)}
        self.assertEqual(choose({1: score(many, addon), 2: (0.2, 100)}), 1)
        self.assertIsNone(choose({1: (0.7, 100), 2: (0.6, 100)}))
        self.assertIsNone(choose({1: (1.0, 99)}))
        calls = []
        index = {"auctions": [{"id": 1, "name": "Alliance Auction House"}, {"id": 2, "name": "Alliance Auction House"}]}
        broad_prices = {"Alliance": {str(i): (500000, 10) for i in range(100)}, "Horde": prices["Horde"]}
        def fetch(house):
            calls.append(house)
            return many if house == 1 else {}

        selected, report = detect({"Horde": 9}, index, broad_prices, fetch)
        self.assertEqual(selected, {"Alliance": 1})
        self.assertEqual(calls, [1, 2])
        self.assertNotIn("Horde", report)

    def test_fixed_faction_does_not_fetch_its_candidate_houses(self):
        index = {
            "auctions": [
                {"id": 1, "name": "Alliance Auction House"},
                {"id": 2, "name": "Horde Auction House"},
            ]
        }
        prices = {
            "Alliance": {str(i): (500000, 10) for i in range(100)},
            "Horde": {str(i): (500000, 10) for i in range(100)},
        }
        calls = []

        def fetch(house_id):
            calls.append(house_id)
            return {str(i): 10 for i in range(100)}

        selected, report = detect({"Alliance": 99}, index, prices, fetch)
        self.assertEqual(selected, {"Horde": 2})
        self.assertEqual(calls, [2])
        self.assertNotIn("Alliance", report)


if __name__ == "__main__":
    unittest.main()
