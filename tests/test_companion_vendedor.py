import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.vendedor import below_vendor, history, own_sales

START = 1795795200


class BelowVendorTests(unittest.TestCase):
    def test_groups_variant_equipment_and_excludes_equal_or_unknown_prices(self):
        listings = {
            "10": ["123:1-2", 2, 100.0, "LONG"],
            "11": ["123:1-2", 3, 120.0, "SHORT"],
            "12": ["456", 1, 50.0, "LONG"],
            "13": ["456", 5, 50.0, "LONG"],
            "14": ["789", 1, 10.0, "LONG"],
        }
        self.assertEqual(below_vendor(listings, {123: 150, 456: 50}), [{
            "clave": "123:1-2", "id": 123, "unidades": 5, "subastas": 2,
            "minimo": 100, "vendedor": 150, "coste": 560, "ganancia": 190,
        }])

    def test_orders_every_key_by_total_profit(self):
        listings = {
            "10": ["123", 1, 100.0, "LONG"],
            "11": ["123", 1, 110.0, "LONG"],
            "12": ["999", 4, 10.0, "LONG"],
        }
        rows = below_vendor(listings, {123: 150, 999: 20})
        self.assertEqual([(row["clave"], row["ganancia"]) for row in rows],
                         [("123", 90), ("999", 40)])

    def test_empty_and_malformed_listings(self):
        self.assertEqual(below_vendor({}, {123: 150}), [])
        self.assertEqual(below_vendor(None, {123: 150}), [])
        self.assertEqual(below_vendor({"1": ["123"]}, {123: 150}), [])


class HistoryTests(unittest.TestCase):
    def test_counts_photos_below_vendor_and_orders_by_frequency_then_profit(self):
        rows = [
            ("123:1-2", START, 100),
            ("123:1-2", START + 3600, 160),
            ("123:1-2", START + 7200, 140),
            ("123:1-2", START + 7200, 140),
            ("456", START, 50),
            ("789", START, 1),
            ("999", START + 1800, 10),
            ("999", START + 5400, 5),
        ]
        self.assertEqual(history(rows, {123: 150, 456: 50, 999: 20}), [
            {"clave": "123:1-2", "id": 123, "horas": 2, "ultima": START + 7200, "mejor": 50},
            {"clave": "999", "id": 999, "horas": 2, "ultima": START + 5400, "mejor": 15},
        ])

    def test_empty_history(self):
        self.assertEqual(history([], {123: 150}), [])


class OwnSalesTests(unittest.TestCase):
    def test_vendor_sales_over_20_percent_and_with_five_units_in_stock(self):
        ledger = [
            {"t": START, "kind": "sell", "venue": "vendor", "name": "Hierba",
             "itemID": 123, "qty": 2, "net": 200},
            {"t": START + 1, "kind": "sell", "venue": "vendor", "name": "Hierba",
             "itemID": 123, "qty": 3, "net": 300},
            {"t": START + 2, "kind": "sell", "venue": "vendor", "name": "Tela",
             "itemID": 789, "qty": 1, "net": 10},
            {"t": START + 3, "kind": "sell", "venue": "vendor", "name": "Rara",
             "itemID": 111, "qty": 2, "net": 200},
            {"t": START + 4, "kind": "sell", "venue": "vendor", "name": "Poca",
             "itemID": 222, "qty": 2, "net": 200},
        ]
        prices = {
            "123": (90, 1000, 10),
            "789": (15, 20, 10),
            "111": (100, 110, 10),
            "222": (100, 1000, 4),
        }
        result = own_sales(ledger, prices, {123: 150, 789: 25, 111: 130, 222: 1000},
                           {123: "Hierba", 789: "Tela", 111: "Rara", 222: "Poca"})
        self.assertEqual(result["al_vendedor"], [
            {"nombre": "Hierba", "id": 123, "unidades": 5, "cobrado": 500,
             "mediana": 1000, "en_venta": 10, "perdido": 4250},
            {"nombre": "Tela", "id": 789, "unidades": 1, "cobrado": 10,
             "mediana": 20, "en_venta": 10, "perdido": 9},
        ])
        self.assertEqual(result["en_subasta"], [])

    def test_auction_sales_below_vendor_price(self):
        ledger = [
            {"t": START, "kind": "sell", "name": "Espada", "itemID": 456,
             "qty": 2, "net": 160},
            {"t": START + 1, "kind": "sell", "name": "Otra", "itemID": 333,
             "qty": 1, "net": 60},
            {"t": START + 2, "kind": "buy", "name": "Espada", "itemID": 456,
             "qty": 1, "net": -500},
        ]
        result = own_sales(ledger, {}, {456: 100, 333: 50}, {})
        self.assertEqual(result["al_vendedor"], [])
        self.assertEqual(result["en_subasta"], [{
            "nombre": "Espada", "id": 456, "unidades": 2, "neto_unitario": 80,
            "vendedor": 100, "perdido": 40,
        }])

    def test_resolves_item_id_by_name_and_variant_prices(self):
        ledger = [{"t": START, "kind": "sell", "venue": "vendor", "name": "Cuero",
                   "qty": 5, "net": 500}]
        prices = {"555:1-2": (0, 1000, 10)}
        result = own_sales(ledger, prices, {555: 150}, {"Cuero": 555})
        self.assertEqual(result["al_vendedor"], [{
            "nombre": "Cuero", "id": 555, "unidades": 5, "cobrado": 500,
            "mediana": 1000, "en_venta": 10, "perdido": 4250,
        }])


if __name__ == "__main__":
    unittest.main()
