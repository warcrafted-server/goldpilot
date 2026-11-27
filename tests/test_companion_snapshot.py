import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.snapshot import group, normalize


class SnapshotTests(unittest.TestCase):
    def test_normalizes_and_groups_listings(self):
        rows = normalize([
            {"id": 1, "item": {"id": 99, "bonus_lists": [9, 2]}, "quantity": 2, "buyout": 11, "time_left": "LONG"},
            {"id": 2, "item": {"id": 82800}, "unit_price": 10},
            {"id": 3, "item": {"id": 7}, "bid": 1},
            {"id": 4, "item": {"id": 7}, "quantity": 0, "unit_price": 1},
        ])
        self.assertEqual(rows, {"1": ["99:2-9", 2, 5.5, "LONG"]})
        self.assertEqual(group(rows), {"99:2-9": [(5.5, 2)]})


if __name__ == "__main__":
    unittest.main()
