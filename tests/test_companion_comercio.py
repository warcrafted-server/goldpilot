import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import comercio


class SummaryAndItemsTests(unittest.TestCase):
    def setUp(self):
        self.entries = [
            {"t": 100, "char": "A", "kind": "sell", "name": "Mixed", "itemID": 24, "qty": 3,
             "gross": 300, "deposit": 30, "cut": 15, "net": 315},
            {"t": 100, "char": "B", "kind": "buy", "name": "Mixed", "itemID": 25, "qty": 2,
             "gross": 100, "net": -100},
            {"t": 120, "char": "A", "kind": "return", "name": "Mixed", "qty": 1, "net": 0},
            {"t": 90, "char": "B", "kind": "sell", "name": "Old", "qty": 1, "gross": 50,
             "cut": 2, "net": 48},
            {"t": 130, "char": "A", "kind": "buy", "name": "Loss", "qty": 1, "gross": 500,
             "net": -500},
            {"t": 140, "char": "A", "kind": "sell", "qty": 1, "gross": 2, "net": 2},
        ]

    def test_summary_filters_by_date_and_character(self):
        resumen = comercio.summary(self.entries, 100, "A")
        self.assertEqual(resumen["sales"], 4)
        self.assertEqual(resumen["gross"], 302)
        self.assertEqual(resumen["cut"], 15)
        self.assertEqual(resumen["deposit"], 30)
        self.assertEqual(resumen["net"], 317)
        self.assertEqual(resumen["purchases"], 1)
        self.assertEqual(resumen["spent"], 500)
        self.assertEqual(resumen["balance"], -183)

    def test_items_group_by_name_and_sort_by_balance(self):
        agrupados = comercio.items(self.entries, 100)
        self.assertEqual([item["name"] for item in agrupados], ["Loss", "Mixed"])
        mixed = agrupados[1]
        self.assertEqual(mixed["itemID"], 24)
        self.assertEqual(mixed["sold"], 3)
        self.assertEqual(mixed["gross"], 300)
        self.assertEqual(mixed["deposit"], 30)
        self.assertEqual(mixed["cut"], 15)
        self.assertEqual(mixed["net"], 315)
        self.assertEqual(mixed["bought"], 2)
        self.assertEqual(mixed["spent"], 100)
        self.assertEqual(mixed["returned"], 1)
        self.assertEqual(mixed["balance"], 215)
        self.assertEqual(mixed["last"], 120)
        self.assertEqual(mixed["chars"], {"A": 315, "B": -100})
        filtrados = comercio.items(self.entries, 100, "A")
        self.assertEqual([item["name"] for item in filtrados], ["Loss", "Mixed"])
        self.assertEqual(filtrados[1]["balance"], 315)


class TradingTests(unittest.TestCase):
    def test_fifo_parcial_venta_externa_orden_temporal_y_deposito_excluido(self):
        items, totals = comercio.trading([
            {"t": 1, "kind": "buy", "name": "Ore", "qty": 2, "gross": 20},
            {"t": 2, "kind": "buy", "name": "Ore", "qty": 3, "gross": 60},
            {"t": 3, "kind": "sell", "name": "Ore", "qty": 4, "gross": 100, "cut": 5, "deposit": 40},
            {"t": 0, "kind": "sell", "name": "Ore", "qty": 2, "gross": 30, "cut": 0},
        ])
        ore = items[0]
        self.assertEqual(ore["name"], "Ore")
        self.assertEqual(ore["sold"], 6)
        self.assertEqual(ore["resold"], 4)
        self.assertEqual(ore["other"], 2)
        self.assertEqual(ore["resaleProfit"], 35)
        self.assertEqual(ore["otherIncome"], 30)
        self.assertEqual(ore["stock"], 1)
        self.assertEqual(ore["stockCost"], 20)
        self.assertEqual(ore["bought"], 5)
        self.assertEqual(ore["spent"], 80)
        self.assertEqual(ore["income"], 125)
        self.assertEqual(totals["spent"], 80)
        self.assertEqual(totals["income"], 125)
        self.assertEqual(totals["balance"], 45)
        self.assertEqual(totals["stockCost"], 20)

    def test_mismo_instante_compra_antes_de_venta_y_devoluciones_no_afectan(self):
        items, _totals = comercio.trading([
            {"t": 10, "kind": "sell", "name": "Same", "qty": 1, "gross": 30, "cut": 2},
            {"t": 10, "kind": "buy", "name": "Same", "qty": 1, "gross": 10},
            {"t": 11, "kind": "return", "name": "Same", "qty": 9, "gross": 900},
            {"t": 12, "kind": "buy", "name": "Ignored", "qty": 0, "gross": 10},
        ])
        self.assertEqual(len(items), 1)
        same = items[0]
        self.assertEqual(same["resold"], 1)
        self.assertEqual(same["other"], 0)
        self.assertEqual(same["resaleProfit"], 18)
        self.assertEqual(same["stock"], 0)

    def test_aparta_compras_personales_de_los_totales(self):
        items, totals = comercio.trading([
            {"t": 1, "kind": "buy", "name": "Personal", "qty": 2, "gross": 50},
            {"t": 2, "kind": "sell", "name": "Personal", "qty": 1, "gross": 40, "cut": 2},
            {"t": 1, "kind": "buy", "name": "Trade", "qty": 1, "gross": 10},
        ], {"Personal": True})
        por_nombre = {item["name"]: item for item in items}
        self.assertTrue(por_nombre["Personal"]["personal"])
        self.assertFalse(por_nombre["Trade"]["personal"])
        self.assertEqual(totals["personalSpent"], 50)
        self.assertEqual(totals["spent"], 10)
        self.assertEqual(totals["income"], 0)
        self.assertEqual(totals["balance"], -10)
        self.assertEqual(totals["resaleProfit"], 0)
        self.assertEqual(totals["stockCost"], 10)

    def test_ventas_al_vendedor_cuentan_como_ingreso(self):
        items, totals = comercio.trading([
            {"t": 1, "kind": "buy", "name": "Ore", "qty": 2, "gross": 40},
            {"t": 2, "kind": "sell", "name": "Ore", "qty": 2, "gross": 100, "cut": 5,
             "venue": "vendor", "net": 100},
        ])
        ore = items[0]
        self.assertEqual(ore["vendorSold"], 2)
        self.assertEqual(ore["vendorIncome"], 95)
        self.assertEqual(ore["resold"], 2)
        self.assertEqual(ore["resaleProfit"], 55)
        self.assertEqual(totals["balance"], 55)


class MarginTests(unittest.TestCase):
    def test_margen_usa_las_medias_unitarias_y_es_nulo_sin_compra_o_venta(self):
        items, _totals = comercio.trading([
            {"t": 1, "kind": "buy", "name": "Ore", "qty": 2, "gross": 20},
            {"t": 2, "kind": "sell", "name": "Ore", "qty": 2, "gross": 100, "cut": 5},
            {"t": 1, "kind": "buy", "name": "Solo compra", "qty": 1, "gross": 30},
            {"t": 1, "kind": "sell", "name": "Solo venta", "qty": 1, "gross": 30},
            {"t": 1, "kind": "buy", "name": "Pérdida", "qty": 1, "gross": 100},
            {"t": 2, "kind": "sell", "name": "Pérdida", "qty": 1, "gross": 50},
        ])
        por_nombre = {item["name"]: item for item in items}
        # (47,5 - 10) * 100 / 10 = 375.
        self.assertEqual(por_nombre["Ore"]["margen"], 375)
        self.assertEqual(por_nombre["Pérdida"]["margen"], -50)
        self.assertIsNone(por_nombre["Solo compra"]["margen"])
        self.assertIsNone(por_nombre["Solo venta"]["margen"])


def _dia(timestamp):
    return time.strftime("%Y-%m-%d", time.localtime(timestamp))


class DistributionTests(unittest.TestCase):
    def setUp(self):
        self.ledger = [
            {"t": 1_700_000_000, "char": "Ana", "kind": "sell", "name": "A", "qty": 1,
             "gross": 100, "cut": 5, "net": 95},
            {"t": 1_700_003_600, "char": "Beto", "kind": "buy", "name": "B", "qty": 2,
             "gross": 40, "net": -40},
            {"t": 1_700_000_000 + 86400, "char": "Ana", "kind": "buy", "name": "B", "qty": 1,
             "gross": 10, "net": -10},
            {"t": 1_600_000_000, "char": "Beto", "kind": "sell", "name": "Old", "qty": 1,
             "gross": 900, "cut": 0, "net": 900},
            {"t": 1_700_000_500, "char": "Beto", "kind": "return", "name": "A", "qty": 1,
             "net": 0},
        ]

    def test_por_dia_suma_lo_mismo_que_el_resumen(self):
        since = 1_650_000_000
        dias = comercio.by_day(self.ledger, since)
        resumen = comercio.summary(self.ledger, since)
        self.assertEqual(sum(fila["ventas_netas"] for fila in dias), resumen["net"])
        self.assertEqual(sum(fila["gastado"] for fila in dias), resumen["spent"])
        self.assertEqual(sum(fila["ventas_netas"] - fila["gastado"] for fila in dias),
                         resumen["balance"])
        self.assertEqual([fila["dia"] for fila in dias], sorted(fila["dia"] for fila in dias))
        # La compra de las 23:13 UTC cae en un día u otro según la zona horaria: se agrupa igual que el código.
        esperado = {}
        for t, ventas, gastado in ((1_700_000_000, 95, 0), (1_700_003_600, 0, 40), (1_700_000_000 + 86400, 0, 10)):
            fila = esperado.setdefault(_dia(t), {"dia": _dia(t), "ventas_netas": 0, "gastado": 0})
            fila["ventas_netas"] += ventas
            fila["gastado"] += gastado
        self.assertEqual(dias, [esperado[dia] for dia in sorted(esperado)])

    def test_por_personaje_suma_lo_mismo_que_el_resumen(self):
        since = 1_650_000_000
        por_pj = comercio.by_char(self.ledger, since)
        resumen = comercio.summary(self.ledger, since)
        self.assertEqual([fila["pj"] for fila in por_pj], ["Ana", "Beto"])
        self.assertEqual(sum(fila["ventas_netas"] for fila in por_pj), resumen["net"])
        self.assertEqual(sum(fila["gastado"] for fila in por_pj), resumen["spent"])
        self.assertEqual(sum(fila["balance"] for fila in por_pj), resumen["balance"])
        self.assertEqual(por_pj[0], {"pj": "Ana", "ventas_netas": 95, "gastado": 10,
                                     "balance": 85})
        self.assertEqual(por_pj[1], {"pj": "Beto", "ventas_netas": 0, "gastado": 40,
                                     "balance": -40})

    def test_por_personaje_respeta_el_filtro_de_fecha(self):
        self.assertEqual([fila["pj"] for fila in comercio.by_char(self.ledger, 1_700_000_001)],
                         ["Ana", "Beto"])

    def test_acumulado_suma_el_balance_de_cada_dia(self):
        dias = [
            {"dia": "2026-11-01", "ventas_netas": 100, "gastado": 40},
            {"dia": "2026-11-02", "ventas_netas": 0, "gastado": 30},
            {"dia": "2026-11-03", "ventas_netas": 10, "gastado": 0},
        ]
        self.assertEqual(comercio.cumulative(dias), [
            {"dia": "2026-11-01", "balance_dia": 60, "acumulado": 60},
            {"dia": "2026-11-02", "balance_dia": -30, "acumulado": 30},
            {"dia": "2026-11-03", "balance_dia": 10, "acumulado": 40},
        ])
        self.assertEqual(comercio.cumulative([]), [])
        self.assertEqual(comercio.cumulative(None), [])


class SessionsTests(unittest.TestCase):
    def setUp(self):
        self.prices = {"100": (900, 1000, 10), "200": (250, 300, 4)}
        self.vendor = {300: 400, 400: 0}
        self.sessions = [{
            "char": "Ana", "start": 300, "stop": 400, "active": 1360, "coin": 1000,
            "items": {"100": 2},
            "maps": {
                1: {"active": 1360, "coin": 1000, "items": {"100": 1}, "name": "Bosque"},
                2: {"active": 500, "coin": 100, "items": {"200": 2, "300": 1, "400": 3}},
            },
        }]

    def test_oro_por_hora_igual_que_sessions_rate(self):
        # Sessions.rate(3000, 1360) = floor(3000 / 1360 * 3600 + 0.5).
        self.assertEqual(comercio.sessions([], {}, {})["sesiones"], [])
        fila = comercio.sessions(self.sessions, self.prices, self.vendor)["sesiones"][0]
        self.assertEqual(fila["pj"], "Ana")
        self.assertEqual(fila["inicio"], 300)
        self.assertEqual(fila["activa_s"], 1360)
        self.assertEqual(fila["oro"], 1000)
        self.assertEqual(fila["valor_botin"], 2000)
        self.assertEqual(fila["total"], 3000)
        self.assertEqual(fila["oro_hora"], 7941)

    def test_zonas_agregadas_y_botin_con_precio_o_vendedor(self):
        zonas = comercio.sessions(self.sessions, self.prices, self.vendor)["zonas"]
        self.assertEqual(zonas, [
            {"mapa": "Zona 2", "activa_s": 500, "total": 1100, "oro_hora": 7920},
            {"mapa": "Bosque", "activa_s": 1360, "total": 2000, "oro_hora": 5294},
        ])

    def test_sin_precio_ni_vendedor_el_botin_vale_cero_y_sin_tiempo_no_hay_oro_por_hora(self):
        datos = [{"char": "Ana", "start": 10, "active": 0, "coin": 50,
                  "items": {"999": 2}, "maps": {}}]
        fila = comercio.sessions(datos, {}, {})["sesiones"][0]
        self.assertEqual(fila["valor_botin"], 0)
        self.assertEqual(fila["total"], 50)
        self.assertIsNone(fila["oro_hora"])

    def test_sesiones_mas_recientes_primero_y_como_mucho_treinta(self):
        datos = [{"char": "Ana", "start": numero, "active": 3600, "coin": 100}
                 for numero in range(35)]
        filas = comercio.sessions(datos, {}, {})["sesiones"]
        self.assertEqual(len(filas), comercio.MAX_SESIONES)
        self.assertEqual([fila["inicio"] for fila in filas[:3]], [34, 33, 32])

    def test_zonas_suman_varias_sesiones(self):
        datos = [
            {"char": "Ana", "start": 1, "active": 600, "coin": 600,
             "maps": {1: {"active": 600, "coin": 600, "items": {}}}},
            {"char": "Beto", "start": 2, "active": 600, "coin": 600,
             "maps": {1: {"active": 600, "coin": 600, "items": {}}}},
        ]
        zonas = comercio.sessions(datos, {}, {})["zonas"]
        self.assertEqual(zonas, [{"mapa": "Zona 1", "activa_s": 1200, "total": 1200,
                                  "oro_hora": 3600}])


if __name__ == "__main__":
    unittest.main()
