import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.store import Store


class StoreTests(unittest.TestCase):
    def test_purge_uses_supplied_clock_and_reports_changes(self):
        store = Store(":memory:")
        try:
            now = 500 * 86400
            store.connection.execute("INSERT INTO hourly VALUES (1, 'old', ?, 'objects', 1, 1, 1, 0, 0)", (now - 31 * 86400,))
            store.connection.execute("INSERT INTO hourly VALUES (1, 'new', ?, 'objects', 1, 1, 1, 0, 0)", (now - 29 * 86400,))
            store.connection.execute("INSERT INTO snapshot VALUES (1, 'objects', ?, 0)", (now - 31 * 86400,))
            store.connection.execute("INSERT INTO snapshot VALUES (1, 'objects', ?, 0)", (now - 29 * 86400,))
            store.connection.execute("INSERT INTO daily VALUES (1, 'old', ?, 1, 1, 1, 0, 0)", (now // 86400 - 8,))
            store.connection.execute("INSERT INTO daily VALUES (1, 'new', ?, 1, 1, 1, 0, 0)", (now // 86400 - 6,))
            store.connection.commit()
            self.assertTrue(store.purge(now))
            self.assertFalse(store.purge(now))
            self.assertEqual(store.connection.execute("SELECT key FROM hourly").fetchall(), [("new",)])
            self.assertEqual(store.connection.execute("SELECT t FROM snapshot").fetchall(), [(now - 29 * 86400,)])
            self.assertEqual(store.connection.execute("SELECT key FROM daily").fetchall(), [("new",)])
        finally:
            store.close()

    def test_idempotence_daily_aggregation_rates_and_pruning(self):
        store = Store(":memory:")
        try:
            base = 100 * 86400
            self.assertTrue(store.add(1, "objects", base, {"x": {"min": 8, "p50": 9, "qty": 4}}, {"x": [2, 1]}, 3600))
            self.assertFalse(store.add(1, "objects", base, {"x": {"min": 1, "p50": 1, "qty": 99}}, {"x": [9, 9]}, 3600))
            self.assertTrue(store.add(1, "objects", base + 3600, {"x": {"min": 5, "p50": 6, "qty": 3}}, {"x": [1, 0]}, 3600))
            self.assertEqual(store.rates(1, base + 3600)["x"], (48.0, 2.0))
            self.assertEqual(store.connection.execute("SELECT min,p50,qty,sold,likely FROM daily").fetchone(), (5, 6, 3, 3, 1))
            store.add(1, "objects", base + 2 * 86400, {"y": {"min": 3, "p50": 3, "qty": 1}}, None, 0)
            store.add(1, "objects", base + 31 * 86400, {}, None, 0)
            retained = store.connection.execute("SELECT t FROM hourly").fetchall()
            self.assertEqual(retained, [])
            self.assertEqual(store.connection.execute("SELECT day FROM daily").fetchall(), [])
        finally:
            store.close()

    def test_missing_names_use_base_ids_order_limit_and_recent_rows(self):
        store = Store(":memory:")
        try:
            now = 1000 * 86400
            rows = [(1, "123:1-2", now), (1, "123:2-3", now - 100), (2, "456", now - 50),
                    (2, "789", now - 10000)]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, 'objects', 1, 1, 1, 0, 0)",
                [(house, key, t) for house, key, t in rows])
            store.connection.commit()
            self.assertEqual(store.missing_names(now, 10), [123, 456, 789])
            self.assertEqual(store.missing_names(now, 2), [123, 456])
            store.save_item(123, {"name": "Madera simple", "quality": "COMMON", "class": 12,
                                  "subclass": 0, "vendor": 2}, now)
            store.save_item(456, None, now)
            self.assertEqual(store.missing_names(now, 10), [789])
            self.assertEqual(store.missing_names(now + 31 * 86400, 10), [123, 456, 789])
            self.assertEqual(store.item_names([123, 456, 789, 999]), {123: "Madera simple"})
            self.assertEqual(store.item_names([]), {})
        finally:
            store.close()

    def test_purge_removes_old_item_names(self):
        store = Store(":memory:")
        try:
            now = 500 * 86400
            store.save_item(1, {"name": "Viejo", "quality": None, "class": None,
                                "subclass": None, "vendor": None}, now - 31 * 86400)
            store.save_item(2, {"name": "Nuevo", "quality": None, "class": None,
                                "subclass": None, "vendor": None}, now - 29 * 86400)
            self.assertTrue(store.purge(now))
            self.assertEqual(store.connection.execute("SELECT id FROM items").fetchall(), [(2,)])
        finally:
            store.close()

    def test_rates_cover_snapshot_hours_when_key_has_no_hourly_row(self):
        store = Store(":memory:")
        try:
            now = 200 * 86400
            store.add(1, "objects", now - 3600, {"ore": {"min": 10, "p50": 10, "qty": 5}}, {"ore": [2, 0]}, 3600)
            store.add(1, "objects", now, {}, None, 3600)
            rate, cover = store.rates(1, now)["ore"]
            self.assertEqual(rate, 24.0)
            self.assertEqual(cover, 2.0)
        finally:
            store.close()

    def test_sales_last_thirty_days_and_daily_prices_seven(self):
        store = Store(":memory:")
        try:
            now = 400 * 86400
            price = {"ore": {"min": 10, "p50": 10, "qty": 5}}
            store.add(1, "objects", now - 31 * 86400, price, {"ore": [100, 0]}, 3600)
            store.add(1, "objects", now - 29 * 86400, price, {"ore": [6, 0]}, 3600)
            store.add(1, "objects", now - 7 * 86400, price, None, 0)
            store.add(1, "objects", now - 6 * 86400, price, None, 0)
            store.add(1, "objects", now, price, {"ore": [0, 0]}, 3600)
            self.assertEqual(store.rates(1, now)["ore"], (72.0, 2.0))
            days = [row[0] for row in store.connection.execute("SELECT day FROM daily ORDER BY day")]
            self.assertEqual(days, [394, 400])
            kept = [row[0] for row in store.connection.execute("SELECT t FROM hourly ORDER BY t")]
            self.assertEqual(kept, [now - 29 * 86400, now])
        finally:
            store.close()

    def test_current_zero_sales_item_keeps_rate_and_observation_cover(self):
        store = Store(":memory:")
        try:
            now = 300 * 86400
            store.add(1, "objects", now - 3600, {"ore": {"min": 10, "p50": 10, "qty": 5}}, {"ore": [0, 0]}, 0)
            store.add(1, "objects", now, {"ore": {"min": 12, "p50": 12, "qty": 3}}, {"ore": [0, 0]}, 3600)
            self.assertEqual(store.rates(1, now)["ore"], (0, 1))
        finally:
            store.close()

    def test_search_items_by_name_without_accents_case_digits_and_limit(self):
        store = Store(":memory:")
        try:
            for item_id, name in ((1, "Paño de lino"), (2, "Paño de seda"), (3, "Madera simple")):
                store.save_item(item_id, {"name": name, "quality": "COMMON", "class": 7,
                                          "subclass": 0, "vendor": 3}, 100)
            self.assertEqual([row["id"] for row in store.search_items("pano")], [1, 2])
            self.assertEqual([row["id"] for row in store.search_items("PAÑO")], [1, 2])
            self.assertEqual([row["id"] for row in store.search_items("Paño de Lino")], [1])
            self.assertEqual(store.search_items("pano")[0],
                             {"id": 1, "name": "Paño de lino", "quality": "COMMON"})
            self.assertEqual(len(store.search_items("paño", limit=1)), 1)
            self.assertEqual(store.search_items("paño", limit=0), [])
            self.assertEqual(store.search_items("3"), [{"id": 3, "name": "Madera simple",
                                                        "quality": "COMMON"}])
            self.assertEqual(store.search_items("999"), [])
            self.assertEqual(store.search_items(""), [])
            self.assertEqual(store.search_items("%"), [])
            self.assertEqual(store.search_items("_"), [])
            store.connection.execute("INSERT INTO hourly VALUES (1, '77:1-2', 100, 'objects', 1, 2, 3, 0, 0)")
            store.connection.commit()
            self.assertEqual(store.search_items("77"), [{"id": 77, "name": None, "quality": None}])
        finally:
            store.close()

    def test_vendor_prices_prefer_addon_and_fall_back_to_api(self):
        store = Store(":memory:")
        try:
            store.save_item(1, {"name": "Uno", "quality": None, "class": None,
                                "subclass": None, "vendor": 30}, 100)
            store.save_item(2, {"name": "Dos", "quality": None, "class": None,
                                "subclass": None, "vendor": 0}, 100)
            store.save_item(3, None, 100)
            addon = {1: 50, 2: 20, 4: 10, 5: 0, "6": 10, 7: True}
            self.assertEqual(store.vendor_prices([1, 2, 3, 4, 5, "6", 7], addon),
                             {1: 50, 2: 20, 4: 10})
            self.assertEqual(store.vendor_prices([1, 2, 3]), {1: 30})
            self.assertEqual(store.vendor_prices([1], None), {1: 30})
            self.assertEqual(store.vendor_prices([]), {})
            self.assertEqual(store.vendor_prices([1, 1], {1: 50}), {1: 50})
        finally:
            store.close()

    def test_database_without_folded_column_is_migrated(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "old.sqlite"
            connection = sqlite3.connect(path)
            try:
                connection.execute(
                    "CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, quality TEXT,"
                    " class INTEGER, subclass INTEGER, vendor INTEGER, t INTEGER, missing INTEGER DEFAULT 0)")
                connection.execute(
                    "INSERT INTO items VALUES (1, 'Paño de lino', 'COMMON', 7, 0, 3, 100, 0)")
                connection.commit()
            finally:
                connection.close()
            store = Store(path)
            try:
                self.assertEqual([row["id"] for row in store.search_items("pano")], [1])
            finally:
                store.close()

    def test_sold_since_sums_sold_and_likely_in_window(self):
        store = Store(":memory:")
        try:
            now = 300 * 86400
            rows = [
                (1, "a", now - 7200, "objects", 1, 1, 1, 1, 1),
                (1, "a", now - 3600, "objects", 1, 1, 1, 3, 0),
                (1, "b", now - 3600, "commodities", 1, 1, 1, 0, 4),
                (2, "a", now - 3600, "objects", 1, 1, 1, 90, 0),
                (1, "a", now - 86400, "objects", 1, 1, 1, 99, 0),
            ]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", rows)
            store.connection.commit()
            self.assertEqual(store.sold_since(1, now - 86400), {"a": 5, "b": 4})
            self.assertEqual(store.sold_since(1, now - 7200), {"a": 3, "b": 4})
            self.assertEqual(store.sold_since(2, now - 86400), {"a": 90})
            self.assertEqual(store.sold_since(1, now + 1), {})
        finally:
            store.close()

    def test_latest_prices_merge_flows_and_skip_rows_without_median(self):
        store = Store(":memory:")
        try:
            store.connection.executemany(
                "INSERT INTO snapshot VALUES (?, ?, ?, 0)",
                [(1, "objects", 100), (1, "commodities", 200)])
            rows = [
                (1, "a", 100, "objects", 1, 2, 3, 0, 0),
                (1, "a", 99, "objects", 9, 9, 9, 0, 0),
                (1, "b", 100, "objects", 4, 5, 6, 0, 0),
                (1, "c", 200, "commodities", 7, 8, 9, 0, 0),
                (1, "d", 200, "commodities", 1, None, 2, 0, 0),
                (2, "e", 200, "commodities", 1, 2, 3, 0, 0),
            ]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", rows)
            store.connection.commit()
            self.assertEqual(store.latest_prices(1),
                             {"a": (1, 2, 3), "b": (4, 5, 6), "c": (7, 8, 9)})
            self.assertEqual(store.latest_prices(2), {})
        finally:
            store.close()

    def test_hourly_since_groups_prices_and_photo_times_are_distinct_and_sorted(self):
        store = Store(":memory:")
        try:
            now = 300 * 86400
            rows = [
                (1, "a", now - 7200, "objects", 10, 1, 1, 0, 0),
                (1, "a", now - 3600, "objects", 12, 1, 1, 0, 0),
                (1, "b", now - 3600, "objects", 5, 1, 1, 0, 0),
                (1, "a", now - 50 * 3600, "objects", 1, 1, 1, 0, 0),
                (2, "a", now - 3600, "objects", 7, 1, 1, 0, 0),
            ]
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", rows)
            store.connection.executemany("INSERT INTO snapshot VALUES (?, ?, ?, 0)", [
                (1, "objects", now - 7200), (1, "commodities", now - 7200),
                (1, "objects", now - 3600), (1, "objects", now - 50 * 3600),
                (2, "objects", now - 3600)])
            store.connection.commit()
            since = now - 48 * 3600
            self.assertEqual(store.hourly_since(1, since),
                             {"a": ("objects", [(now - 7200, 10, 1), (now - 3600, 12, 1)]),
                              "b": ("objects", [(now - 3600, 5, 1)])})
            self.assertEqual(store.hourly_since(2, since), {"a": ("objects", [(now - 3600, 7, 1)])})
            self.assertEqual(store.hourly_since(1, now + 1), {})
            self.assertEqual(store.photo_times(1, since), [now - 7200, now - 3600])
            self.assertEqual(store.photo_times(1, since, "objects"), [now - 7200, now - 3600])
            self.assertEqual(store.photo_times(1, since, "commodities"), [now - 7200])
            self.assertEqual(store.photo_times(2, now), [])
            self.assertEqual(store.photo_times(2, now, "objects"), [])
        finally:
            store.close()

    def test_item_history_daily_and_latest(self):
        store = Store(":memory:")
        try:
            now = 400 * 86400 + 7200
            store.add(1, "objects", now - 3600, {"ore": {"min": 10, "p50": 12, "qty": 5}}, {"ore": [2, 0]}, 0)
            store.add(1, "objects", now, {"ore": {"min": 8, "p50": 11, "qty": 3}}, {"ore": [1, 0]}, 0)
            store.add(1, "objects", now + 3600, {"ore": None}, None, 0)
            self.assertEqual(store.item_history(1, "ore", now - 86400),
                             [(now - 3600, 10, 12, 5), (now, 8, 11, 3), (now + 3600, None, None, 0)])
            self.assertEqual(store.item_history(1, "ore", now), [(now, 8, 11, 3), (now + 3600, None, None, 0)])
            self.assertEqual(store.item_history(1, "otro", 0), [])
            self.assertEqual(store.item_latest(1, "ore"), (now, 8, 11, 3))
            self.assertIsNone(store.item_latest(1, "otro"))
            self.assertEqual(store.item_daily(1, "ore", now // 86400),
                             [(now // 86400, 8, 11, 0, 3, 0)])
            self.assertEqual(store.item_daily(1, "ore", now // 86400 + 1), [])
        finally:
            store.close()

    def test_hourly_rows_returns_raw_rows_ordered_by_key_and_time(self):
        store = Store(":memory:")
        try:
            now = 300 * 86400
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, 'objects', ?, ?, ?, 0, 0)",
                [(1, "b", now - 3600, 5, 6, 2), (1, "a", now - 3600, 1, 2, 3),
                 (1, "a", now, 3, 4, 1), (2, "a", now, 7, 8, 9)])
            store.connection.commit()
            self.assertEqual(store.hourly_rows(1, now - 3600),
                             [(now - 3600, "a", 1, 2, 3), (now, "a", 3, 4, 1),
                              (now - 3600, "b", 5, 6, 2)])
            self.assertEqual(store.hourly_rows(1, now + 1), [])
            self.assertEqual(store.hourly_rows(2, now), [(now, "a", 7, 8, 9)])
        finally:
            store.close()

    def test_hourly_detail_adds_the_flow_to_hourly_rows(self):
        store = Store(":memory:")
        try:
            now = 300 * 86400
            store.connection.executemany(
                "INSERT INTO hourly VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0)",
                [(1, "b", now - 3600, "materials", 5, 6, 2),
                 (1, "a", now, "objects", 3, 4, 1)])
            store.connection.commit()
            self.assertEqual(store.hourly_detail(1, now - 3600),
                             [(now, "a", 3, 4, 1, "objects"),
                              (now - 3600, "b", 5, 6, 2, "materials")])
            self.assertEqual(store.hourly_detail(1, now + 1), [])
        finally:
            store.close()

    def test_item_classes_skips_unknown_items_and_chunks_many_ids(self):
        store = Store(":memory:")
        try:
            store.save_item(1, {"name": "Espada", "quality": "RARE", "class": 2,
                                "subclass": 7, "vendor": 1}, 100)
            store.save_item(2, {"name": "Sin clase", "quality": None, "class": None,
                                "subclass": None, "vendor": None}, 100)
            store.save_item(3, None, 100)
            self.assertEqual(store.item_classes([1, 2, 3, 999]), {1: 2})
            self.assertEqual(store.item_classes([]), {})
            store.connection.executemany(
                "INSERT OR REPLACE INTO items (id, name, class, t, missing) VALUES (?, NULL, ?, 100, 0)",
                [(1000 + number, number % 17) for number in range(600)])
            store.connection.commit()
            clases = store.item_classes(range(1000, 1600))
            self.assertEqual(len(clases), 600)
            self.assertEqual(clases[1000], 0)
            self.assertEqual(clases[1599], 599 % 17)
        finally:
            store.close()


if __name__ == "__main__":
    unittest.main()
