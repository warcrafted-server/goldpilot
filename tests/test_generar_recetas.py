"""Pruebas del generador de Data/RecipesCatalog.lua desde wowdata."""
import os
import sqlite3
import tempfile

from tools import generar_recetas_wowdata as gen


def _crear_db_prueba():
    db = sqlite3.connect(":memory:")
    db.executescript(
        """
        CREATE TABLE UiMap (ID INTEGER, Type INTEGER);
        CREATE TABLE UiMapAssignment (AreaID INTEGER, UiMapID INTEGER, OrderIndex INTEGER);
        CREATE TABLE SpellEffect (SpellID INTEGER, Effect INTEGER, EffectBasePointsF REAL);
        CREATE TABLE ItemSparse (ID INTEGER, Bonding INTEGER);
        CREATE TABLE v_receta (
            profesion_id INTEGER, receta_id INTEGER, spell_id INTEGER,
            habilidad_requerida INTEGER, habilidad_amarillo INTEGER,
            habilidad_verde INTEGER, habilidad_gris INTEGER,
            como_se_aprende TEXT, objeto_receta_id INTEGER, objeto_id INTEGER, origen TEXT
        );
        CREATE TABLE v_receta_reactivo (receta_id INTEGER, item_id INTEGER, cantidad INTEGER);
        CREATE TABLE v_profesion_libro (
            receta_id INTEGER, item_id INTEGER, fuente TEXT,
            npc_nombre TEXT, zona_id INTEGER, zona TEXT, x REAL, y REAL,
            faccion TEXT, precio INTEGER, origen TEXT
        );
        CREATE TABLE v_profesion_instructor (
            profesion_id INTEGER, nombre TEXT, habilidad_maxima_que_ensena INTEGER,
            faccion TEXT, zone_id INTEGER, zona TEXT, x REAL, y REAL, origen TEXT
        );
        CREATE TABLE v_vendedor_objeto (
            item_id INTEGER, precio INTEGER, existencias INTEGER, origen TEXT
        );

        INSERT INTO UiMap VALUES (1453, 3), (1454, 3);
        INSERT INTO UiMapAssignment VALUES (1519, 1453, 0), (1637, 1454, 0);
        INSERT INTO SpellEffect VALUES (1001, 24, 2.0), (1002, 24, 1.0), (1003, 24, 1.0);
        INSERT INTO ItemSparse VALUES (9002, 0), (9003, 0), (9004, 1);

        -- Receta oficial de instructor (x2 unidades)
        INSERT INTO v_receta VALUES (171, 1001, 1001, 50, 75, 90, 105, 'instructor', NULL, 5001, 'db2');
        -- Receta oficial de vendedor (Alianza)
        INSERT INTO v_receta VALUES (171, 1002, 1002, 100, 120, 135, 150, 'objeto', 9002, 5002, 'db2');
        -- Receta comerciable en AH (BoE sin vendedor)
        INSERT INTO v_receta VALUES (171, 1003, 1003, 150, 175, 190, 205, 'objeto', 9003, 5003, 'db2');
        -- Receta BoP drop (no vendible en AH)
        INSERT INTO v_receta VALUES (171, 1004, 1004, 200, 220, 235, 250, 'objeto', 9004, 5004, 'db2');
        -- Receta de Questie: DEBE excluirse siempre
        INSERT INTO v_receta VALUES (171, 9999, 9999, 1, 10, 20, 30, 'instructor', NULL, 5999, 'questie');

        INSERT INTO v_receta_reactivo VALUES (1001, 3371, 1), (1002, 3371, 2), (1003, 3371, 1), (1004, 3371, 1), (9999, 3371, 1);
        INSERT INTO v_profesion_libro VALUES (1002, 9002, 'vendedor', 'Vendedor Oficial', 1519, 'Ventormenta', 50.5, 42.3, 'Alianza', 1800, 'forever');
        INSERT INTO v_profesion_libro VALUES (1003, 9003, 'vendedor', 'Vendedor Questie', 1519, 'Ventormenta', 10.0, 10.0, 'Alianza', 500, 'questie');
        INSERT INTO v_profesion_instructor VALUES (171, 'Lilyssia', 225, 'Alianza', 1519, 'Ventormenta', 55.6, 85.8, 'forever');
        INSERT INTO v_vendedor_objeto VALUES (3371, 5, NULL, 'forever'), (3371, 3, 2, 'forever'), (3371, 1, NULL, 'questie');
        """
    )
    return db


def test_genera_catalogo_excluyendo_questie():
    db = _crear_db_prueba()
    with tempfile.TemporaryDirectory() as tmp:
        data = gen.generar_desde_conexion(db, tmp, "2026-12-19")
        out_path = os.path.join(tmp, "Data", "RecipesCatalog.lua")
        assert os.path.exists(out_path)
        content = open(out_path, encoding="utf-8").read()

    assert data["totalRecipes"] == 4
    alch = {r["id"]: r for r in data["recipes"][171]}
    assert 9999 not in alch, "Questie debe quedar excluido"
    assert alch[1001]["src"] == "T" and alch[1001]["q"] == 2
    assert alch[1002]["src"] == "V" and alch[1002]["bp"] == 1800 and alch[1002]["v"][0]["m"] == 1453
    assert alch[1003]["src"] == "A" and alch[1003]["plan"] == 9003, "El vendedor de Questie no cuenta"
    assert alch[1004]["src"] == "D"
    # El reactivo 3371 debe elegir el ilimitado oficial (5c), no el limitado (3c) ni Questie (1c)
    assert data["vendorReagents"][3371] == (5, True)
    assert 'addon.RecipesCatalog = RecipesCatalog' in content
    assert 'Vendedor Questie' not in content
