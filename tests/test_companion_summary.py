import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.summary import summarize


class SummaryTests(unittest.TestCase):
    def test_weighted_low_price_summary(self):
        self.assertEqual(summarize([(1, 1), (10, 100), (20, 100)]), {"min": 1, "p50": 10, "qty": 201})

    def test_empty_and_integer_flooring(self):
        self.assertIsNone(summarize([]))
        self.assertEqual(summarize([(0.9, 1)]), {"min": 1, "p50": 1, "qty": 1})


if __name__ == "__main__":
    unittest.main()
