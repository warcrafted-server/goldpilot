#!/usr/bin/env python3
"""Genera Data/RecipesCatalog.lua desde wowdata (solo origen oficial db2/forever/juego/limitado).

Extrae recetas de fabricación con sus 4 umbrales de habilidad, reactivos, vendedores de
recetas (con UiMapID y coordenadas), instructores y precios oficiales de reactivos de
vendedor. Excluye estrictamente cualquier fila de Questie o fuentes de terceros.
"""
import argparse
import datetime
import os
import sqlite3

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_DB = r"C:\Users\msanc\Documents\Projectes\Wow\wowdata\datos\wow.sqlite"
ALLOWED_ORIGINS = ("db2", "forever", "juego", "limitado")
CRAFT_PROFESSIONS = (40, 129, 164, 165, 171, 185, 186, 197, 202, 333)


def abrir_db(path):
    return sqlite3.connect("file:" + os.path.abspath(path).replace("\\", "/") + "?mode=ro", uri=True)


def norm_faction(value):
    if value == "Alianza":
        return "A"
    if value == "Horda":
        return "H"
    return "N"


def lua_str(value):
    text = str(value or "")
    text = text.replace("\\", "\\\\").replace('"', '\\"').replace("\r", " ").replace("\n", " ")
    return '"' + text + '"'


def cargar_area_a_uimap(db):
    mapping = {}
    rows = db.execute(
        """
        SELECT a.AreaID, u.ID
        FROM UiMapAssignment a
        JOIN UiMap u ON u.ID = a.UiMapID
        WHERE a.AreaID IS NOT NULL AND u.Type = 3
        ORDER BY a.AreaID, a.OrderIndex, u.ID
        """
    )
    for area_id, map_id in rows:
        area_id = int(area_id)
        if area_id not in mapping:
            mapping[area_id] = int(map_id)
    return mapping


def cargar_cantidades(db):
    qty = {}
    rows = db.execute(
        """
        SELECT SpellID, EffectBasePointsF
        FROM SpellEffect
        WHERE Effect = 24 AND EffectBasePointsF IS NOT NULL
        """
    )
    for spell_id, base_points in rows:
        spell_id = int(spell_id)
        val = int(round(float(base_points)))
        if val >= 1 and spell_id not in qty:
            qty[spell_id] = val
    return qty


def cargar_bonding(db):
    bonding = {}
    for item_id, bind in db.execute("SELECT ID, Bonding FROM ItemSparse WHERE Bonding IS NOT NULL"):
        bonding[int(item_id)] = int(bind)
    return bonding


def cargar_vendedores_libros(db, area_map):
    # receta_id -> { faction -> best vendor dict }
    by_recipe = {}
    placeholders = ",".join("?" for _ in ALLOWED_ORIGINS)
    rows = db.execute(
        f"""
        SELECT receta_id, item_id, npc_nombre, zona_id, zona, x, y, faccion, precio
        FROM v_profesion_libro
        WHERE origen IN ({placeholders})
          AND fuente = 'vendedor'
          AND receta_id IS NOT NULL
        ORDER BY receta_id, COALESCE(precio, 999999999), npc_nombre
        """,
        ALLOWED_ORIGINS,
    )
    for receta_id, item_id, npc, zona_id, zona, x, y, faccion, precio in rows:
        receta_id = int(receta_id)
        fac = norm_faction(faccion)
        entry = {
            "n": npc or "",
            "z": zona or "",
            "m": area_map.get(int(zona_id)) if zona_id is not None else None,
            "x": round(float(x), 1) if x is not None else None,
            "y": round(float(y), 1) if y is not None else None,
            "f": fac,
            "p": int(precio) if precio is not None and int(precio) > 0 else 0,
            "plan": int(item_id) if item_id is not None else None,
        }
        rec_map = by_recipe.setdefault(receta_id, {})
        prev = rec_map.get(fac)
        # Prefer vendor with coordinates + mapID and lowest positive price
        def score(v):
            return (
                0 if (v["m"] and v["x"] is not None and v["y"] is not None) else 1,
                0 if v["p"] > 0 else 1,
                v["p"] if v["p"] > 0 else 999999999,
                v["n"],
            )
        if prev is None or score(entry) < score(prev):
            rec_map[fac] = entry
    return by_recipe


def cargar_instructores(db, area_map):
    by_prof = {}
    placeholders = ",".join("?" for _ in ALLOWED_ORIGINS)
    prof_ph = ",".join("?" for _ in CRAFT_PROFESSIONS)
    rows = db.execute(
        f"""
        SELECT profesion_id, nombre, habilidad_maxima_que_ensena, faccion, zone_id, zona, x, y
        FROM v_profesion_instructor
        WHERE origen IN ({placeholders})
          AND profesion_id IN ({prof_ph})
          AND nombre IS NOT NULL
        ORDER BY profesion_id, COALESCE(habilidad_maxima_que_ensena, 0) DESC, nombre
        """,
        ALLOWED_ORIGINS + CRAFT_PROFESSIONS,
    )
    # Keep best trainer per (profession, faction, max_skill_tier) with coordinates
    seen = {}
    for prof_id, nombre, max_skill, faccion, zone_id, zona, x, y in rows:
        prof_id = int(prof_id)
        fac = norm_faction(faccion)
        tier = int(max_skill or 0)
        map_id = area_map.get(int(zone_id)) if zone_id is not None else None
        if not (map_id and x is not None and y is not None):
            continue
        key = (prof_id, fac, tier)
        if key in seen:
            continue
        seen[key] = True
        by_prof.setdefault(prof_id, []).append({
            "n": nombre,
            "z": zona or "",
            "m": map_id,
            "x": round(float(x), 1),
            "y": round(float(y), 1),
            "f": fac,
            "max": tier,
        })
    return by_prof


def cargar_reactivos(db):
    by_recipe = {}
    rows = db.execute(
        """
        SELECT receta_id, item_id, cantidad
        FROM v_receta_reactivo
        WHERE receta_id IS NOT NULL AND item_id IS NOT NULL AND cantidad > 0
        ORDER BY receta_id, item_id
        """
    )
    for receta_id, item_id, cantidad in rows:
        by_recipe.setdefault(int(receta_id), []).append((int(item_id), int(cantidad)))
    return by_recipe


def cargar_reactivos_vendedor(db, used_reagents):
    if not used_reagents:
        return {}
    placeholders = ",".join("?" for _ in ALLOWED_ORIGINS)
    rows = db.execute(
        f"""
        SELECT item_id, precio, existencias
        FROM v_vendedor_objeto
        WHERE origen IN ({placeholders})
          AND item_id IS NOT NULL
          AND precio IS NOT NULL
          AND precio > 0
        """,
        ALLOWED_ORIGINS,
    )
    unlimited_min = {}
    limited_min = {}
    for item_id, precio, existencias in rows:
        item_id = int(item_id)
        if item_id not in used_reagents:
            continue
        precio = int(precio)
        if existencias is None or int(existencias) <= 0:
            if item_id not in unlimited_min or precio < unlimited_min[item_id]:
                unlimited_min[item_id] = precio
        else:
            if item_id not in limited_min or precio < limited_min[item_id]:
                limited_min[item_id] = precio
    result = {}
    for item_id in sorted(used_reagents):
        if item_id in unlimited_min:
            result[item_id] = (unlimited_min[item_id], True)
        elif item_id in limited_min:
            result[item_id] = (limited_min[item_id], False)
    return result


def cargar_catalogo(db):
    area_map = cargar_area_a_uimap(db)
    quantities = cargar_cantidades(db)
    bonding = cargar_bonding(db)
    book_vendors = cargar_vendedores_libros(db, area_map)
    reagents_map = cargar_reactivos(db)
    trainers = cargar_instructores(db, area_map)

    placeholders = ",".join("?" for _ in ALLOWED_ORIGINS)
    prof_ph = ",".join("?" for _ in CRAFT_PROFESSIONS)
    rows = db.execute(
        f"""
        SELECT profesion_id, receta_id, spell_id, habilidad_requerida,
               habilidad_amarillo, habilidad_verde, habilidad_gris,
               como_se_aprende, objeto_receta_id, objeto_id
        FROM v_receta
        WHERE origen IN ({placeholders})
          AND profesion_id IN ({prof_ph})
          AND objeto_id IS NOT NULL
        ORDER BY profesion_id, receta_id
        """,
        ALLOWED_ORIGINS + CRAFT_PROFESSIONS,
    )

    recipes = {}
    used_reagents = set()
    total_recipes = 0

    for (prof_id, receta_id, spell_id, req, yellow, green, gray,
         como, plan_id, output_id) in rows:
        prof_id = int(prof_id)
        receta_id = int(receta_id)
        spell_id = int(spell_id or receta_id)
        output_id = int(output_id)
        reagents = reagents_map.get(receta_id)
        if not reagents:
            continue
        for r_item, _ in reagents:
            used_reagents.add(r_item)

        req_i = max(0, int(req or 0))
        y_i = int(yellow) if yellow is not None and int(yellow) > 0 else req_i
        gr_i = int(gray) if gray is not None and int(gray) > 0 else y_i
        g_i = int(green) if green is not None and int(green) > 0 else (y_i + gr_i) // 2
        # Guarantee monotonic thresholds: req <= y <= g <= gr
        y_i = max(req_i, y_i)
        gr_i = max(y_i, gr_i)
        g_i = max(y_i, min(gr_i, g_i))

        plan_i = int(plan_id) if plan_id is not None and int(plan_id) > 0 else None
        vendors_dict = book_vendors.get(receta_id)
        vendors = []
        if vendors_dict:
            for fac in ("N", "A", "H"):
                if fac in vendors_dict:
                    vendors.append(vendors_dict[fac])
                    if not plan_i and vendors_dict[fac].get("plan"):
                        plan_i = vendors_dict[fac]["plan"]

        if como == "instructor":
            src = "T"
        elif vendors:
            src = "V"
        elif plan_i:
            src = "D" if bonding.get(plan_i, 0) == 1 else "A"
        else:
            src = "D"

        buy_prices = [v["p"] for v in vendors if v["p"] > 0]
        buy_price = min(buy_prices) if buy_prices else None

        recipes.setdefault(prof_id, []).append({
            "id": receta_id,
            "o": output_id,
            "q": quantities.get(spell_id, 1),
            "req": req_i,
            "y": y_i,
            "g": g_i,
            "gr": gr_i,
            "src": src,
            "plan": plan_i,
            "bp": buy_price,
            "v": vendors,
            "r": reagents,
        })
        total_recipes += 1

    vendor_reagents = cargar_reactivos_vendedor(db, used_reagents)
    return {
        "recipes": recipes,
        "trainers": trainers,
        "vendorReagents": vendor_reagents,
        "totalRecipes": total_recipes,
    }


def format_vendor(v):
    parts = [
        "n=" + lua_str(v["n"]),
        "z=" + lua_str(v["z"]),
        "f=" + lua_str(v["f"]),
    ]
    if v.get("m"):
        parts.append("m=%d" % v["m"])
    if v.get("x") is not None and v.get("y") is not None:
        parts.append("x=%.1f" % v["x"])
        parts.append("y=%.1f" % v["y"])
    if v.get("p"):
        parts.append("p=%d" % v["p"])
    if v.get("max"):
        parts.append("max=%d" % v["max"])
    return "{" + ",".join(parts) + "}"


def render_catalog(data, fecha):
    lines = [
        "-- Catálogo oficial de recetas, vendedores e instructores generado desde wowdata.",
        "-- Generado: %s | Origen: db2, forever, juego, limitado (sin datos de terceros/Questie)" % fecha,
        "-- Recetas: %d | Reactivos de vendedor: %d" % (data["totalRecipes"], len(data["vendorReagents"])),
        "local _, addon = ...",
        "",
        "local RecipesCatalog = {",
        "    vendorReagents = {",
    ]
    for item_id, (price, unlimited) in sorted(data["vendorReagents"].items()):
        lines.append("        [%d] = { p = %d, u = %s }," % (item_id, price, "true" if unlimited else "false"))
    lines.append("    },")
    lines.append("    trainers = {")
    for prof_id in sorted(data["trainers"].keys()):
        items = ",".join(format_vendor(t) for t in data["trainers"][prof_id])
        lines.append('        ["%d"] = {%s},' % (prof_id, items))
    lines.append("    },")
    lines.append("    recipes = {")
    for prof_id in sorted(data["recipes"].keys()):
        lines.append('        ["%d"] = {' % prof_id)
        for rec in data["recipes"][prof_id]:
            reag_str = ",".join("{q=%d,ids={%d}}" % (qty, item_id) for item_id, qty in rec["r"])
            parts = [
                "o=%d" % rec["o"],
                "q=%d" % rec["q"],
                "req=%d" % rec["req"],
                "y=%d" % rec["y"],
                "g=%d" % rec["g"],
                "gr=%d" % rec["gr"],
                "src=" + lua_str(rec["src"]),
            ]
            if rec["plan"]:
                parts.append("plan=%d" % rec["plan"])
            if rec["bp"]:
                parts.append("bp=%d" % rec["bp"])
            if rec["v"]:
                parts.append("v={" + ",".join(format_vendor(v) for v in rec["v"]) + "}")
            parts.append("r={" + reag_str + "}")
            lines.append("            [%d] = {%s}," % (rec["id"], ",".join(parts)))
        lines.append("        },")
    lines.append("    },")
    lines.append("}")
    lines.append("")
    lines.append("addon.RecipesCatalog = RecipesCatalog")
    lines.append("return RecipesCatalog")
    return "\n".join(lines) + "\n"


def generar_desde_conexion(db, addon_dir, fecha):
    data = cargar_catalogo(db)
    out_dir = os.path.join(addon_dir, "Data")
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "RecipesCatalog.lua")
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(render_catalog(data, fecha))
    print(
        "Recetas: %d | Reactivos vendedor: %d | RecipesCatalog.lua: %d bytes"
        % (data["totalRecipes"], len(data["vendorReagents"]), os.path.getsize(out_path))
    )
    return data


def generar(db_path, addon_dir, fecha):
    db = abrir_db(db_path)
    try:
        return generar_desde_conexion(db, addon_dir, fecha)
    finally:
        db.close()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default=os.environ.get("WOWDATA_DB", DEFAULT_DB))
    parser.add_argument("--fecha", default=datetime.date.today().isoformat())
    args = parser.parse_args(argv)
    generar(args.db, ROOT, args.fecha)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
