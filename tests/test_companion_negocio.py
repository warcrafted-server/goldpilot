import sys
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.negocio import item_ids, report

TODAY = date(2026, 12, 1)


def profit_data():
    return {
        "stock": {
            "Ana": {
                111: {"qty": 5, "cost": 500},
                222: {"qty": 2, "cost": 100},
                333: {"qty": 1, "cost": 50},
            },
        },
        "days": {
            "2026-12-01": {
                "bought": 10, "spent": 1000, "sold": 4, "revenue": 2000,
                "profit": 1400, "cost": 400, "lost": 50, "lostQty": 1, "failed": 2,
                "items": {
                    111: {"bought": 6, "spent": 600, "sold": 4, "revenue": 2000,
                          "profit": 1400, "cost": 400},
                    222: {"bought": 4, "spent": 400, "sold": 0, "revenue": 0,
                          "profit": 0, "cost": 0, "lost": 50, "lostQty": 1},
                },
            },
            "2026-11-30": {
                "bought": 2, "spent": 200, "sold": 0, "revenue": 0,
                "profit": 0, "cost": 0, "lost": 0, "lostQty": 0, "failed": 0,
                "items": {
                    111: {"bought": 2, "spent": 200, "sold": 0, "revenue": 0,
                          "profit": 0, "cost": 0},
                },
            },
            "2026-11-29": {
                "bought": 1, "spent": 100, "sold": 1, "revenue": 150,
                "profit": 50, "cost": 100, "lost": 0, "lostQty": 0, "failed": 0,
                "items": {
                    111: {"bought": 1, "spent": 100, "sold": 1, "revenue": 150,
                          "profit": 50, "cost": 100},
                },
            },
            # Día antiguo, sin items, cost, lost ni failed.
            "2026-11-15": {
                "bought": 3, "spent": 30, "sold": 3, "revenue": 60, "profit": 30,
            },
        },
    }


class TotalsTests(unittest.TestCase):
    def setUp(self):
        self.report = report(profit_data(), TODAY, {111: 150, 333: 999},
                             {111: "Espada", 333: "Gema"})

    def test_today_and_week_start_on_monday(self):
        hoy = self.report["periodos"]["hoy"]
        self.assertEqual(hoy, {
            "invertido": 1000, "vendido": 2000, "ganancia": 1400,
            "coste_vendido": 400, "rendimiento": 350, "perdidas": 50,
            "perdidas_uds": 1, "fallidas": 2, "compradas": 10, "vendidas": 4,
        })
        semana = self.report["periodos"]["semana"]
        self.assertEqual(semana["invertido"], 1200)
        self.assertEqual(semana["compradas"], 12)
        self.assertEqual(semana["vendidas"], 4)
        self.assertEqual(semana["ganancia"], 1400)

    def test_month_starts_on_the_first(self):
        mes = self.report["periodos"]["mes"]
        self.assertEqual(mes, self.report["periodos"]["hoy"])

    def test_seven_and_thirty_days_include_older_days(self):
        d7 = self.report["periodos"]["d7"]
        self.assertEqual((d7["invertido"], d7["vendido"], d7["ganancia"]),
                         (1300, 2150, 1450))
        self.assertEqual((d7["coste_vendido"], d7["rendimiento"]), (500, 290))
        self.assertEqual((d7["perdidas"], d7["perdidas_uds"], d7["fallidas"]), (50, 1, 2))
        d30 = self.report["periodos"]["d30"]
        self.assertEqual((d30["invertido"], d30["vendido"], d30["ganancia"]),
                         (1330, 2210, 1480))
        self.assertEqual((d30["coste_vendido"], d30["rendimiento"]), (500, 296))
        self.assertEqual((d30["compradas"], d30["vendidas"]), (16, 8))

    def test_old_day_without_new_fields_counts_zeros(self):
        dia = self.report["semanas"][3]
        self.assertEqual(dia["etiqueta"], "2026-11-09")
        self.assertEqual((dia["invertido"], dia["vendido"], dia["ganancia"]), (30, 60, 30))
        self.assertEqual((dia["coste_vendido"], dia["rendimiento"]), (0, None))
        self.assertEqual((dia["perdidas"], dia["perdidas_uds"], dia["fallidas"]), (0, 0, 0))


class WeeksAndMonthsTests(unittest.TestCase):
    def setUp(self):
        self.report = report(profit_data(), TODAY, {}, {})

    def test_fifty_six_weeks_newest_first_labelled_by_monday(self):
        semanas = self.report["semanas"]
        self.assertEqual(len(semanas), 56)
        self.assertEqual([row["etiqueta"] for row in semanas[:4]],
                         ["2026-11-30", "2026-11-23", "2026-11-16", "2026-11-09"])
        self.assertEqual(semanas[0]["compradas"], 12)
        self.assertEqual(semanas[1]["ganancia"], 50)
        self.assertEqual(semanas[2]["compradas"], 0)
        self.assertEqual(semanas[3]["ganancia"], 30)

    def test_thirteen_months_newest_first(self):
        meses = self.report["meses"]
        self.assertEqual(len(meses), 13)
        self.assertEqual([row["etiqueta"] for row in meses[:3]],
                         ["2026-12", "2026-11", "2026-10"])
        self.assertEqual(meses[-1]["etiqueta"], "2025-12")
        self.assertEqual(meses[0]["compradas"], 10)
        self.assertEqual(meses[1]["compradas"], 6)
        self.assertEqual(meses[1]["ganancia"], 80)
        self.assertEqual(meses[1]["rendimiento"], 80)
        self.assertEqual(meses[2]["invertido"], 0)


class ItemsTests(unittest.TestCase):
    def setUp(self):
        self.report = report(profit_data(), TODAY, {111: 150, 333: 999},
                             {111: "Espada", 333: "Gema"})

    def test_items_of_the_last_thirty_days_sorted_by_profit(self):
        filas = self.report["por_objeto"]
        self.assertEqual([row["id"] for row in filas], [111, 222])
        espada = filas[0]
        self.assertEqual(espada["nombre"], "Espada")
        self.assertEqual((espada["compradas"], espada["vendidas"]), (9, 5))
        self.assertEqual((espada["invertido"], espada["vendido"]), (900, 2150))
        self.assertEqual((espada["ganancia"], espada["coste_vendido"]), (1450, 500))
        self.assertEqual(espada["rendimiento"], 290)
        perdido = filas[1]
        self.assertEqual((perdido["nombre"], perdido["ganancia"]), (None, 0))
        self.assertEqual((perdido["perdidas"], perdido["perdidas_uds"]), (50, 1))
        self.assertIsNone(perdido["rendimiento"])

    def test_unsold_stock_with_vendor_prices(self):
        sin_vender = self.report["sin_vender"]
        self.assertEqual(sin_vender["unidades"], 8)
        self.assertEqual(sin_vender["coste"], 650)
        self.assertEqual(sin_vender["valor_vendedor"], 1749)
        self.assertEqual(sin_vender["objetos"], [
            {"id": 333, "nombre": "Gema", "unidades": 1, "coste": 50, "valor": 999},
            {"id": 111, "nombre": "Espada", "unidades": 5, "coste": 500, "valor": 750},
            {"id": 222, "nombre": None, "unidades": 2, "coste": 100, "valor": 0},
        ])

    def test_item_ids_of_stock_and_days(self):
        self.assertEqual(item_ids(profit_data()), {111, 222, 333})


class EmptyAndMalformedTests(unittest.TestCase):
    def test_without_profit_everything_is_zero(self):
        datos = report(None, TODAY, {}, {})
        for periodo in datos["periodos"].values():
            self.assertEqual(periodo, {
                "invertido": 0, "vendido": 0, "ganancia": 0, "coste_vendido": 0,
                "rendimiento": None, "perdidas": 0, "perdidas_uds": 0, "fallidas": 0,
                "compradas": 0, "vendidas": 0,
            })
        self.assertEqual(datos["por_objeto"], [])
        self.assertEqual(datos["sin_vender"],
                         {"unidades": 0, "coste": 0, "valor_vendedor": 0, "objetos": []})
        self.assertEqual(len(datos["semanas"]), 56)
        self.assertEqual(len(datos["meses"]), 13)

    def test_no_sales_gives_no_roi(self):
        datos = report({"days": {"2026-12-01": {"bought": 2, "spent": 300}}}, TODAY, {}, {})
        self.assertIsNone(datos["periodos"]["hoy"]["rendimiento"])
        self.assertEqual(datos["periodos"]["hoy"]["invertido"], 300)


if __name__ == "__main__":
    unittest.main()
