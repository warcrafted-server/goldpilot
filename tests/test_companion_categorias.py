import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import categorias

DIA = 500 * 86400


class CategoriesTests(unittest.TestCase):
    def setUp(self):
        self.fotos = [DIA, DIA + 3600, DIA + 86400, DIA + 86400 + 3600]
        self.rows = [
            (self.fotos[0], "1", 10, 20, 5),
            (self.fotos[1], "1", 10, 22, 6),
            (self.fotos[2], "1", 10, 30, 2),
            (self.fotos[3], "1", 10, 40, 3),
            (self.fotos[0], "2:1-2", 5, 10, 1),
            (self.fotos[3], "2:1-2", 5, 12, 4),
            (self.fotos[0], "3", 1, 7, 10),
            (self.fotos[3], "3", 1, 8, 2),
            (self.fotos[3], "4", 1, 50, 1),
            # Venta de una clave que ya no se anuncia: sin mediana no hay punto en la serie.
            (self.fotos[2], "5", 1, None, 0),
        ]
        self.classes = {1: 2, 2: 2, 3: 7}

    def test_agrupa_por_clase_suma_la_ultima_foto_y_ordena_por_valor(self):
        resultado = categorias.categories(self.rows, self.classes)["categorias"]
        self.assertEqual([fila["nombre"] for fila in resultado],
                         ["Arma", categorias.SIN_CLASE, "Objeto comerciable"])
        arma = resultado[0]
        self.assertEqual(arma["clase"], 2)
        self.assertEqual(arma["valor_ahora"], 168)
        self.assertEqual(arma["subastas_ahora"], 7)
        self.assertEqual(arma["serie"], [
            [self.fotos[0], 110], [self.fotos[1], 132],
            [self.fotos[2], 60], [self.fotos[3], 168],
        ])
        # Claves de Arma: (40 - mediana(20, 22)) y (12 - 10), en %; mediana de ambas.
        self.assertEqual(arma["cambio"], 55)

    def test_sin_clase_conocida_va_a_sin_clasificar_y_sin_primer_dia_no_hay_cambio(self):
        resultado = categorias.categories(self.rows, self.classes)["categorias"]
        sin_clase = resultado[1]
        self.assertIsNone(sin_clase["clase"])
        self.assertEqual(sin_clase["nombre"], categorias.SIN_CLASE)
        self.assertEqual(sin_clase["valor_ahora"], 50)
        self.assertEqual(sin_clase["subastas_ahora"], 1)
        self.assertIsNone(sin_clase["cambio"])
        self.assertEqual(sin_clase["serie"], [[self.fotos[3], 50]])
        comerciable = resultado[2]
        self.assertEqual(comerciable["clase"], 7)
        self.assertEqual(comerciable["valor_ahora"], 16)
        self.assertEqual(comerciable["subastas_ahora"], 2)
        self.assertEqual(comerciable["cambio"], 14)
        self.assertEqual(comerciable["serie"], [[self.fotos[0], 70], [self.fotos[3], 16]])

    def test_clase_conocida_fuera_de_la_lista_va_a_otros(self):
        # Una clase que llega en los datos pero no está en CLASES va a «Otros»;
        # no es lo mismo que una clave todavía sin clase, que va a «Sin clasificar».
        resultado = categorias.categories([
            (self.fotos[0], "6", 1, 10, 2),
            (self.fotos[0], "7", 1, 30, 1),
        ], {6: 8})["categorias"]
        self.assertEqual([fila["nombre"] for fila in resultado],
                         [categorias.SIN_CLASE, categorias.OTROS])
        self.assertEqual(resultado[0]["valor_ahora"], 30)
        otros = resultado[1]
        self.assertIsNone(otros["clase"])
        self.assertEqual(otros["nombre"], categorias.OTROS)
        self.assertEqual(otros["valor_ahora"], 20)
        self.assertEqual(otros["subastas_ahora"], 2)
        self.assertEqual(otros["cambio"], 0)
        self.assertEqual(otros["serie"], [[self.fotos[0], 20]])

    def test_ultima_foto_por_clave_con_los_flujos_a_un_segundo(self):
        # Objetos y materiales se fotografían con un segundo de diferencia: la última
        # foto de cada flujo no puede dejar a cero las categorías del otro.
        objetos = [DIA, DIA + 3600]
        materiales = [DIA + 1, DIA + 3601]
        resultado = categorias.categories([
            (objetos[0], "1", 10, 20, 2),
            (materiales[0], "10", 1, 5, 4),
            (objetos[1], "1", 10, 30, 2),
            (materiales[1], "10", 1, 6, 4),
        ], {1: 2, 10: 5})["categorias"]
        self.assertEqual([fila["nombre"] for fila in resultado], ["Arma", "Componente"])
        self.assertEqual((resultado[0]["valor_ahora"], resultado[0]["subastas_ahora"]), (60, 2))
        self.assertEqual((resultado[1]["valor_ahora"], resultado[1]["subastas_ahora"]), (24, 4))
        self.assertEqual(resultado[0]["serie"], [[objetos[0], 40], [objetos[1], 60]])
        self.assertEqual(resultado[1]["serie"], [[materiales[0], 20], [materiales[1], 24]])

    def test_sin_filas_no_hay_categorias(self):
        self.assertEqual(categorias.categories([], {}), {"categorias": []})
        self.assertEqual(categorias.categories(None, None), {"categorias": []})


class PerformanceTests(unittest.TestCase):
    def test_siete_mil_claves_y_ciento_sesenta_y_ocho_fotos_en_menos_de_tres_segundos(self):
        fotos = [DIA + hora * 3600 for hora in range(168)]
        rows = [(t, str(numero), 1, 100, 10) for numero in range(7000) for t in fotos]
        classes = {numero: numero % 16 for numero in range(7000)}
        start = time.perf_counter()
        resultado = categorias.categories(rows, classes)["categorias"]
        elapsed = time.perf_counter() - start
        self.assertLess(elapsed, 3.0)
        self.assertEqual(sum(fila["subastas_ahora"] for fila in resultado), 7000 * 10)
        self.assertEqual(sum(1 for fila in resultado if fila["cambio"] == 0), len(resultado))


if __name__ == "__main__":
    unittest.main()
