import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.mercado import lasting, market, usuales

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


class LastingTests(unittest.TestCase):
    def test_racha_que_sigue_suma_fotos_consecutivas(self):
        now = 100 * 86400
        photos = [now - 3 * 3600, now - 2 * 3600, now - 3600, now]
        rows = {"1": ("objects", [(photos[0], 60, 60), (photos[1], 65, 65),
                                  (photos[2], 70, 70), (photos[3], 55, 55)])}
        result = lasting(rows, {"1": 100}, {"objects": photos}, {"1": (2.0, 4.0)}, now)
        self.assertEqual(result, {"duran": [{
            "clave": "1", "id": 1, "horas": 4, "desde": photos[0], "hasta": photos[3],
            "sigue": True, "mejor_min": 55, "habitual": 100, "ganancia": 40,
            "ventas_dia": 2.0, "unidades": 4,
        }], "duracion": []})

    def test_una_foto_sin_la_clave_corta_la_racha_y_sigue_va_primero(self):
        now = 100 * 86400
        photos = [now - 3 * 3600, now - 2 * 3600, now - 3600, now]
        rows = {
            "1": ("objects", [(photos[0], 60, 60), (photos[1], 60, 60)]),
            "2": ("objects", [(photos[0], 50, 50), (photos[2], 50, 50)]),
            "3": ("objects", [(photos[2], 65, 65), (photos[3], 65, 65)]),
        }
        rates = {key: (2.0, 4.0) for key in rows}
        result = lasting(rows, {"1": 100, "2": 100, "3": 100}, {"objects": photos}, rates, now)
        self.assertEqual([(row["clave"], row["horas"], row["sigue"]) for row in result["duran"]],
                         [("3", 2, True), ("1", 2, False)])
        self.assertEqual([(row["clave"], row["rachas"], row["media_horas"], row["max_horas"])
                          for row in result["duracion"]],
                         [("2", 2, 1.0, 1)])

    def test_umbral_del_setenta_por_ciento(self):
        now = 100 * 86400
        photos = [now - 3600, now]
        rows = {"1": ("objects", [(photos[0], 70, 70), (photos[1], 70, 70)]),
                "2": ("objects", [(photos[0], 71, 71), (photos[1], 71, 71)])}
        rates = {"1": (2.0, 4.0), "2": (2.0, 4.0)}
        result = lasting(rows, {"1": 100, "2": 100}, {"objects": photos}, rates, now)
        self.assertEqual([row["clave"] for row in result["duran"]], ["1"])
        self.assertEqual(result["duracion"], [])

    def test_duran_exige_rotacion_conocida_ventas_y_una_unidad_minima(self):
        now = 100 * 86400
        photos = [now - 3 * 3600, now - 2 * 3600, now - 3600, now]
        prices = [(photos[0], 50, 50), (photos[1], 50, 50),
                  (photos[2], 90, 90), (photos[3], 50, 50)]
        rows = {key: ("objects", prices) for key in ("1", "2", "3", "4", "5")}
        usual = {key: 100 for key in rows}
        # 1: pocas horas observadas; 2: sin ventas; 3: rotación desconocida; 5: ventas muy bajas.
        rates = {"1": (2.0, 3.9), "2": (0.0, 4.0), "4": (2.0, 4.0), "5": (0.1, 4.0)}
        result = lasting(rows, usual, {"objects": photos}, rates, now)
        self.assertEqual([(row["clave"], row["ventas_dia"], row["unidades"])
                          for row in result["duran"]],
                         [("4", 2.0, 4), ("5", 0.1, 1)])
        self.assertEqual(sorted(row["clave"] for row in result["duracion"]),
                         ["1", "2", "3", "4", "5"], "duracion no depende de las ventas")

    def test_menos_de_tres_dias_de_historia_no_entra(self):
        now = 100 * 86400
        photos = [now - 3600, now]
        rows = {"1": ("objects", [(photos[0], 50, 50), (photos[1], 50, 50)])}
        self.assertEqual(usuales({"1": [90, 100], "2": [90, 100, 100], "3": [0, 0, 0]}),
                         {"2": 100})
        self.assertEqual(lasting(rows, {}, {"objects": photos}, {"1": (2.0, 4.0)}, now),
                         {"duran": [], "duracion": []})

    def test_fotos_de_flujos_con_un_segundo_de_diferencia_no_cortan_la_racha(self):
        now = 100 * 86400
        objects = [now - 7200, now - 3600]
        commodities = [now - 7199, now - 3599]
        rows = {
            "1": ("objects", [(objects[0], 50, 50), (objects[1], 50, 50)]),
            "2": ("commodities", [(commodities[0], 50, 50), (commodities[1], 50, 50)]),
        }
        result = lasting(rows, {"1": 100, "2": 100},
                         {"objects": objects, "commodities": commodities},
                         {"1": (2.0, 4.0), "2": (2.0, 4.0)}, now)
        self.assertEqual([(row["clave"], row["horas"], row["sigue"]) for row in result["duran"]],
                         [("1", 2, True), ("2", 2, True)])

    def test_habitual_de_reserva_con_veinticuatro_fotos(self):
        now = 100 * 86400
        photos = [now - (23 - index) * 3600 for index in range(24)]
        rows = {"1": ("objects", [(timestamp, 50, 90 if index % 2 else 110)
                                  for index, timestamp in enumerate(photos)])}
        result = lasting(rows, {}, {"objects": photos}, {"1": (2.0, 4.0)}, now)
        self.assertEqual(result["duran"], [{
            "clave": "1", "id": 1, "horas": 24, "desde": photos[0], "hasta": photos[-1],
            "sigue": True, "mejor_min": 50, "habitual": 100, "ganancia": 45,
            "ventas_dia": 2.0, "unidades": 4, "reserva": True,
        }])
        self.assertEqual(result["duracion"], [])

    def test_habitual_de_reserva_con_veintitres_fotos_no_entra(self):
        now = 100 * 86400
        photos = [now - (22 - index) * 3600 for index in range(23)]
        rows = {"1": ("objects", [(timestamp, 50, 100) for timestamp in photos])}
        self.assertEqual(lasting(rows, {}, {"objects": photos}, {"1": (2.0, 4.0)}, now),
                         {"duran": [], "duracion": []})

    def test_listas_limitadas_a_cincuenta(self):
        now = 100 * 86400
        photos = [now - 3 * 3600, now - 2 * 3600, now - 3600, now]
        rows, usual = {}, {}
        for number in range(60):
            key = str(number)
            rows[key] = ("objects", [(photos[0], 50, 50), (photos[1], 50, 50),
                                     (photos[2], 80, 80), (photos[3], 50, 50)])
            usual[key] = 100
        rates = {key: (1.0, 4.0) for key in rows}
        result = lasting(rows, usual, {"objects": photos}, rates, now)
        self.assertEqual(len(result["duran"]), 50)
        self.assertEqual(len(result["duracion"]), 50)


if __name__ == "__main__":
    unittest.main()
