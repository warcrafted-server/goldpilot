import calendar
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import patrones


def foto(dia, hora, minuto, minimo, cantidad=1):
    """Instante UTC; las pruebas usan gmtime como hora local para no depender de la zona."""
    return (calendar.timegm((2026, 11, 2 + dia, hora, minuto, 0)), minimo, None, cantidad)


def agrupar(history):
    with patch("goldpilot_app.patrones.time.localtime", side_effect=time.gmtime):
        return patrones.patterns(history)


class PatronesTests(unittest.TestCase):
    def test_agrupa_por_hora_y_dia_y_busca_la_mejor_hora(self):
        history = []
        for hora in range(8, 14):
            for minuto, desfase in ((0, -10), (10, 0), (20, 10)):
                history.append(foto(0, hora, minuto, hora * 10 + 5 + desfase, 5))
        # Sin mínimo no cuenta como foto.
        history.append(foto(0, 8, 30, None, 1))
        resultado = agrupar(history)

        self.assertEqual([fila["hora"] for fila in resultado["por_hora"]], [8, 9, 10, 11, 12, 13])
        self.assertEqual(resultado["por_hora"][0],
                         {"hora": 8, "min": 85, "cantidad": 5, "fotos": 3})
        self.assertEqual(resultado["por_hora"][-1],
                         {"hora": 13, "min": 135, "cantidad": 5, "fotos": 3})
        self.assertEqual([fila["dia"] for fila in resultado["por_dia"]], [0])
        self.assertEqual(resultado["por_dia"][0]["fotos"], 18)
        self.assertEqual(resultado["por_dia"][0]["cantidad"], 5)

        self.assertEqual(resultado["mejor_compra"], 8)
        self.assertEqual(resultado["mejor_venta"], 13)
        self.assertEqual(resultado["diferencia"], 59)

    def test_necesita_tres_fotos_por_grupo(self):
        history = [foto(0, 8, minuto, 100, 4) for minuto in (0, 10, 20)]
        history += [foto(0, 7, minuto, 50, 2) for minuto in (0, 10)]
        resultado = agrupar(history)

        self.assertEqual([fila["hora"] for fila in resultado["por_hora"]], [8])
        self.assertEqual(resultado["por_hora"][0]["fotos"], 3)
        self.assertIsNone(resultado["mejor_compra"])
        self.assertIsNone(resultado["mejor_venta"])
        self.assertIsNone(resultado["diferencia"])

    def test_menos_de_seis_horas_distintas_da_null(self):
        history = [foto(0, hora, minuto, 100, 1)
                   for hora in range(6, 11) for minuto in (0, 10, 20)]
        resultado = agrupar(history)

        self.assertEqual(len(resultado["por_hora"]), 5)
        self.assertIsNone(resultado["mejor_compra"])
        self.assertIsNone(resultado["mejor_venta"])
        self.assertIsNone(resultado["diferencia"])

    def test_agrupa_por_dia_de_la_semana(self):
        history = [foto(0, 10, minuto, 100, 2) for minuto in (0, 10, 20)]
        history += [foto(1, 10, minuto, 150, 6) for minuto in (0, 10, 20)]
        history += [foto(2, 10, minuto, 200, 3) for minuto in (0, 10)]
        resultado = agrupar(history)

        self.assertEqual(resultado["por_dia"], [
            {"dia": 0, "min": 100, "cantidad": 2, "fotos": 3},
            {"dia": 1, "min": 150, "cantidad": 6, "fotos": 3},
        ])

    def test_sin_historia_devuelve_estructura_vacia(self):
        self.assertEqual(patrones.patterns([]), {
            "por_hora": [], "por_dia": [],
            "mejor_compra": None, "mejor_venta": None, "diferencia": None,
        })


if __name__ == "__main__":
    unittest.main()
