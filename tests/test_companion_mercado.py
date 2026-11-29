import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.mercado import market

USUAL = [100, 100, 100]


class MercadoTests(unittest.TestCase):
    def test_subidas_y_bajadas_respetan_umbral_dias_y_cantidad(self):
        latest = {
            "1": (90, 115, 20),
            "2": (90, 85, 20),
            "3": (90, 114, 20),
            "4": (90, 86, 20),
            "5": (90, 200, 19),
            "6": (90, 200, 20),
            "7": (90, 200, 20),
        }
        medians = {
            "1": USUAL,
            "2": USUAL,
            "3": USUAL,
            "4": USUAL,
            "5": USUAL,
            "6": [100, 100],
            "7": [0, 0, 0],
        }
        result = market(latest, medians, {}, {}, {})
        self.assertEqual([row["clave"] for row in result["subidas"]], ["1"])
        self.assertEqual([row["clave"] for row in result["bajadas"]], ["2"])
        self.assertEqual(result["subidas"][0], {
            "clave": "1", "id": 1, "nombre": None, "min": 90, "mediana": 115,
            "cantidad": 20, "habitual": 100, "cambio": 15,
        })
        self.assertEqual(result["bajadas"][0]["cambio"], -15)

    def test_nombres_y_variantes_usan_la_base_del_id(self):
        latest = {"9:2-3": (90, 130, 25)}
        medians = {"9:2-3": USUAL}
        row = market(latest, medians, {}, {}, {9: "Espada"})["subidas"][0]
        self.assertEqual((row["clave"], row["id"], row["nombre"]), ("9:2-3", 9, "Espada"))
        self.assertIsNone(market(latest, medians, {}, {}, {})["subidas"][0]["nombre"])
        self.assertEqual(market(latest, medians, {}, {}, {"9": "Por cadena"})["subidas"][0]["nombre"],
                         "Por cadena")

    def test_vendidos_ordenan_por_unidades_y_calculan_el_valor(self):
        latest = {"1": (1, 10, 1), "2": (2, 20, 1), "3": (3, 30, 1)}
        result = market(latest, {}, {}, {"1": 5, "2": 0, "3": 9, "4": 7}, {})
        filas = result["vendidos"]
        self.assertEqual([(row["clave"], row["unidades"], row["valor"]) for row in filas],
                         [("3", 9, 270), ("1", 5, 50)])
        self.assertEqual(filas[0]["mediana"], 30)
        self.assertNotIn("cambio", filas[0])

    def test_reventas_filtran_rotacion_precio_y_ordenan_por_ganancia_total(self):
        latest = {
            "1": (60, 100, 10),
            "2": (60, 100, 10),
            "3": (60, 100, 10),
            "4": (71, 100, 10),
            "5": (100, 100, 10),
            "6": (1, 100, 10),
            "7": (60, 100, 10),
            "8": (70, 100, 10),
        }
        medians = {key: USUAL for key in latest}
        rates = {
            "1": (2.0, 4.0),
            "2": (2.0, 3.9),
            "3": (0, 4.0),
            "4": (2.0, 4.0),
            "5": (2.0, 4.0),
            "6": (0.25, 4.0),
            "8": (10.0, 4.0),
        }
        filas = market(latest, medians, rates, {}, {})["reventas"]
        self.assertEqual([row["clave"] for row in filas], ["8", "1", "6"])
        self.assertEqual(filas[0]["ganancia"], 25)
        self.assertEqual(filas[0]["unidades"], 10, "no más de las 10 que hay en venta")
        self.assertEqual(filas[1], {
            "clave": "1", "id": 1, "nombre": None, "min": 60, "mediana": 100,
            "cantidad": 10, "habitual": 100, "ventas_dia": 2.0, "ganancia": 35,
            "unidades": 4,
        })
        self.assertEqual(filas[2]["unidades"], 1)

    def test_cada_lista_se_limita_a_cincuenta(self):
        keys = [str(number) for number in range(60)]
        subidas = {key: (90, 120, 20) for key in keys}
        bajadas = {key: (90, 80, 20) for key in keys}
        medians = {key: USUAL for key in keys}
        self.assertEqual(len(market(subidas, medians, {}, {}, {})["subidas"]), 50)
        self.assertEqual(len(market(bajadas, medians, {}, {}, {})["bajadas"]), 50)
        sold24 = {key: number + 1 for number, key in enumerate(keys)}
        self.assertEqual(len(market(subidas, {}, {}, sold24, {})["vendidos"]), 50)
        rates = {key: (1.0, 4.0) for key in keys}
        reventas = {key: (60, 120, 20) for key in keys}
        self.assertEqual(len(market(reventas, medians, rates, {}, {})["reventas"]), 50)

    def test_market_con_33000_claves_tarda_menos_de_un_segundo(self):
        keys = [str(number) for number in range(33000)]
        medians = {key: [99, 100, 101] for key in keys}
        latest = {key: (60, 120, 25) for key in keys}
        rates = {key: (2.0, 10.0) for key in keys}
        sold24 = {key: number % 5 for number, key in enumerate(keys)}
        start = time.perf_counter()
        result = market(latest, medians, rates, sold24, {})
        elapsed = time.perf_counter() - start
        self.assertLess(elapsed, 1.0)
        self.assertEqual(len(result["subidas"]), 50)
        self.assertEqual(len(result["reventas"]), 50)


if __name__ == "__main__":
    unittest.main()
