import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.diff import compare


class DiffTests(unittest.TestCase):
    def test_partial_sales_and_likely_disappearances(self):
        prev = {"a": ["x", 4, 5, "LONG"], "b": ["x", 2, 50, "VERY_LONG"], "c": ["x", 3, 5, "SHORT"], "d": ["x", 2, 5, "MEDIUM"], "e": ["x", 4, 4, "LONG"]}
        new = {"a": ["x", 2, 5, "LONG"]}
        self.assertEqual(compare(prev, new, 10, 20), {"x": [2, 4]})

    def test_invalid_time_gap(self):
        self.assertIsNone(compare({}, {}, 1, 7202))
        self.assertIsNone(compare({}, {}, 2, 1))

    def test_valid_comparison_with_no_changes_returns_empty_dict(self):
        self.assertEqual(compare({}, {}, 10, 20), {})

    def test_valid_gap_at_two_hour_limit(self):
        previous = {"listing": ["item", 1, 10, "LONG"]}
        self.assertEqual(compare(previous, {}, 0, 7200), {"item": [0, 1]})

    def test_expensive_long_disappearance_is_not_likely(self):
        previous = {
            "cheap": ["item", 1, 10, "LONG"],
            "expensive": ["item", 2, 100, "LONG"],
        }
        self.assertEqual(compare(previous, {}, 0, 10), {"item": [0, 1]})


if __name__ == "__main__":
    unittest.main()
