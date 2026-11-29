"""Persistencia local de snapshots y tendencias."""

import sqlite3

# Las ventas afinan la rotación cuanto más largas; el addon solo usa 7 días de precios diarios.
SALES_DAYS = 30
DAILY_DAYS = 7
ITEM_DAYS = 30

_TILDES = str.maketrans("áàäâãéèëêíìïîóòöôõúùüûñç", "aaaaaeeeeiiiiooooouuuunc")


def fold(text):
    """Minúsculas y sin tildes: así el buscador no depende de cómo se escriba el nombre."""
    return str(text).lower().translate(_TILDES)


class Store:
    def __init__(self, path):
        self.connection = sqlite3.connect(path)
        try:
            self.connection.executescript("""
                CREATE TABLE IF NOT EXISTS snapshot (
                    house INTEGER, flow TEXT, t INTEGER, observed INTEGER,
                    PRIMARY KEY (house, flow, t)
                ) WITHOUT ROWID;
                CREATE TABLE IF NOT EXISTS hourly (
                    house INTEGER, key TEXT, t INTEGER, flow TEXT,
                    min INTEGER, p50 INTEGER, qty INTEGER, sold INTEGER, likely INTEGER,
                    PRIMARY KEY (house, key, t)
                ) WITHOUT ROWID;
                CREATE TABLE IF NOT EXISTS daily (
                    house INTEGER, key TEXT, day INTEGER,
                    min INTEGER, p50 INTEGER, qty INTEGER, sold INTEGER, likely INTEGER,
                    PRIMARY KEY (house, key, day)
                ) WITHOUT ROWID;
                CREATE TABLE IF NOT EXISTS items (
                    id INTEGER PRIMARY KEY, name TEXT, quality TEXT,
                    class INTEGER, subclass INTEGER, vendor INTEGER,
                    t INTEGER, missing INTEGER DEFAULT 0, folded TEXT
                );
            """)
            self._migrate()
            self.connection.commit()
        except sqlite3.Error:
            self.connection.close()
            raise

    def _migrate(self):
        columns = {row[1] for row in self.connection.execute("PRAGMA table_info(items)")}
        if "folded" in columns:
            return
        # Bases creadas antes del buscador: la columna va al final, como en el CREATE nuevo.
        self.connection.execute("ALTER TABLE items ADD COLUMN folded TEXT")
        rows = self.connection.execute("SELECT id, name FROM items WHERE name IS NOT NULL").fetchall()
        self.connection.executemany(
            "UPDATE items SET folded=? WHERE id=?", [(fold(name), item_id) for item_id, name in rows])

    def add(self, house, flow, t, summaries, changes, observed):
        db = self.connection
        try:
            db.execute("BEGIN")
            if db.execute("SELECT 1 FROM snapshot WHERE house=? AND flow=? AND t=?", (house, flow, t)).fetchone():
                db.rollback()
                return False
            db.execute("INSERT INTO snapshot VALUES (?, ?, ?, ?)", (house, flow, t, observed))
            db.execute("DELETE FROM hourly WHERE house=? AND flow=? AND t<? AND sold=0 AND likely=0", (house, flow, t))
            keys = set(summaries) | set(changes or {})
            for key in keys:
                summary = summaries.get(key)
                sold, likely = (changes or {}).get(key, (0, 0))
                values = (summary["min"], summary["p50"], summary["qty"]) if summary else (None, None, 0)
                db.execute("INSERT INTO hourly VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", (house, key, t, flow, *values, sold, likely))
                day = t // 86400
                old = db.execute("SELECT min, p50, qty, sold, likely FROM daily WHERE house=? AND key=? AND day=?", (house, key, day)).fetchone()
                if old:
                    min_price = min(value for value in (old[0], values[0]) if value is not None) if old[0] is not None or values[0] is not None else None
                    daily_values = (min_price, values[1] if values[1] is not None else old[1], values[2], old[3] + sold, old[4] + likely)
                    db.execute("UPDATE daily SET min=?, p50=?, qty=?, sold=?, likely=? WHERE house=? AND key=? AND day=?", (*daily_values, house, key, day))
                else:
                    db.execute("INSERT INTO daily VALUES (?, ?, ?, ?, ?, ?, ?, ?)", (house, key, day, *values, sold, likely))
            cutoff = t - SALES_DAYS * 86400
            db.execute("DELETE FROM hourly WHERE t < ?", (cutoff,))
            db.execute("DELETE FROM snapshot WHERE t < ?", (cutoff,))
            db.execute("DELETE FROM daily WHERE day <= ?", (t // 86400 - DAILY_DAYS,))
            db.commit()
            return True
        except Exception:
            db.rollback()
            raise

    def purge(self, now):
        cutoff = now - SALES_DAYS * 86400
        day_cutoff = now // 86400 - DAILY_DAYS
        cursor_hourly = self.connection.execute("DELETE FROM hourly WHERE t < ?", (cutoff,))
        cursor_snapshot = self.connection.execute("DELETE FROM snapshot WHERE t < ?", (cutoff,))
        cursor_daily = self.connection.execute("DELETE FROM daily WHERE day <= ?", (day_cutoff,))
        cursor_items = self.connection.execute("DELETE FROM items WHERE t < ?", (now - ITEM_DAYS * 86400,))
        self.connection.commit()
        return any(cursor.rowcount for cursor in (cursor_hourly, cursor_snapshot, cursor_daily, cursor_items))

    def missing_names(self, now, limit):
        """Ids base de hourly sin nombre reciente, los más recientes primero."""
        rows = self.connection.execute("""
            SELECT base, MAX(t) AS latest FROM (
                SELECT CASE WHEN instr(key, ':') > 0
                        THEN substr(key, 1, instr(key, ':') - 1) ELSE key END AS base, t
                FROM hourly
            )
            WHERE base GLOB '[0-9]*' AND base NOT GLOB '*[^0-9]*'
            GROUP BY base
            HAVING NOT EXISTS (
                SELECT 1 FROM items i
                WHERE i.id = CAST(base AS INTEGER) AND i.t >= ?
            )
            ORDER BY latest DESC, base
            LIMIT ?
        """, (now - ITEM_DAYS * 86400, limit)).fetchall()
        return [int(base) for base, _ in rows]

    def save_item(self, item_id, data, now):
        if data is None:
            # El objeto no existe: no se vuelve a pedir hasta que caduque.
            self.connection.execute(
                "INSERT OR REPLACE INTO items (id, name, quality, class, subclass, vendor, t, missing, folded)"
                " VALUES (?, NULL, NULL, NULL, NULL, NULL, ?, 1, NULL)",
                (item_id, now))
        else:
            name = data.get("name")
            self.connection.execute(
                "INSERT OR REPLACE INTO items (id, name, quality, class, subclass, vendor, t, missing, folded)"
                " VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)",
                (item_id, name, data.get("quality"), data.get("class"),
                 data.get("subclass"), data.get("vendor"), now,
                 fold(name) if name is not None else None))
        self.connection.commit()

    def search_items(self, text, limit=30):
        """Objetos por id exacto o por nombre sin distinguir mayúsculas ni tildes."""
        text = str(text or "").strip()
        if not text:
            return []
        limit = max(0, int(limit))
        if not limit:
            return []
        if text.isdigit():
            item_id = int(text)
            row = self.connection.execute(
                "SELECT id, name, quality FROM items WHERE id=?", (item_id,)).fetchone()
            if row is not None:
                return [{"id": row[0], "name": row[1], "quality": row[2]}]
            known = self.connection.execute(
                "SELECT 1 FROM hourly WHERE (CASE WHEN instr(key, ':') > 0"
                " THEN substr(key, 1, instr(key, ':') - 1) ELSE key END) = ? LIMIT 1",
                (text,)).fetchone()
            if known is not None:
                return [{"id": item_id, "name": None, "quality": None}]
            return []
        # Los comodines del LIKE se escapan: el texto se busca tal cual.
        escaped = fold(text).replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        rows = self.connection.execute(
            "SELECT id, name, quality FROM items WHERE name IS NOT NULL AND folded LIKE ? ESCAPE '\\'"
            " ORDER BY name LIMIT ?", ("%" + escaped + "%", limit)).fetchall()
        return [{"id": item_id, "name": name, "quality": quality} for item_id, name, quality in rows]

    def item_history(self, house, key, since):
        return self.connection.execute(
            "SELECT t, min, p50, qty FROM hourly WHERE house=? AND key=? AND t>=? ORDER BY t",
            (house, key, since)).fetchall()

    def item_daily(self, house, key, since_day):
        return self.connection.execute(
            "SELECT day, min, p50, qty, sold, likely FROM daily"
            " WHERE house=? AND key=? AND day>=? ORDER BY day",
            (house, key, since_day)).fetchall()

    def item_latest(self, house, key):
        # La última hora con precio es el precio vigente aunque después se haya quedado sin anuncios.
        return self.connection.execute(
            "SELECT t, min, p50, qty FROM hourly WHERE house=? AND key=? AND p50 IS NOT NULL"
            " ORDER BY t DESC LIMIT 1", (house, key)).fetchone()

    def item_names(self, ids):
        ids = list(ids)
        if not ids:
            return {}
        marks = ",".join("?" * len(ids))
        rows = self.connection.execute(
            f"SELECT id, name FROM items WHERE name IS NOT NULL AND id IN ({marks})", ids).fetchall()
        return dict(rows)

    def vendor_prices(self, ids, addon=None):
        """Precio de vendedor por unidad: el del addon manda sobre el de la API."""
        ids = list(dict.fromkeys(int(item_id) for item_id in ids))
        if not ids:
            return {}
        marks = ",".join("?" * len(ids))
        values = dict(self.connection.execute(
            f"SELECT id, vendor FROM items WHERE vendor IS NOT NULL AND vendor > 0 AND id IN ({marks})",
            ids).fetchall())
        addon = addon if isinstance(addon, dict) else {}
        result = {}
        for item_id in ids:
            price = addon.get(item_id)
            if not (isinstance(price, int) and not isinstance(price, bool) and price > 0):
                price = values.get(item_id)
            if isinstance(price, int) and not isinstance(price, bool) and price > 0:
                result[item_id] = price
        return result

    def rates(self, house, now):
        rows = self.connection.execute("""
            SELECT h.key, h.flow, SUM(h.sold + h.likely),
                (SELECT COALESCE(SUM(s.observed), 0) FROM snapshot s
                 WHERE s.house=h.house AND s.flow=h.flow AND s.t > ?)
            FROM hourly h
            WHERE h.house=? AND h.t > ? GROUP BY h.key, h.flow
        """, (now - SALES_DAYS * 86400, house, now - SALES_DAYS * 86400)).fetchall()
        return {key: ((sold / seconds * 86400) if seconds else 0, seconds / 3600) for key, _, sold, seconds in rows}

    def market_flows(self, house):
        """Devuelve la última hora y precios vigentes por flujo."""
        result = {}
        flows = self.connection.execute(
            "SELECT flow, MAX(t) FROM snapshot WHERE house=? GROUP BY flow", (house,)).fetchall()
        for flow, timestamp in flows:
            rows = self.connection.execute(
                "SELECT key, min, p50, qty FROM hourly WHERE house=? AND flow=? AND t=? AND p50 IS NOT NULL ORDER BY key",
                (house, flow, timestamp)).fetchall()
            result[flow] = (timestamp, rows)
        return result

    def sold_since(self, house, since):
        """Unidades vendidas por clave desde un instante, incluidas las probables."""
        rows = self.connection.execute(
            "SELECT key, SUM(sold + likely) FROM hourly WHERE house=? AND t>? GROUP BY key",
            (house, since)).fetchall()
        return {key: total for key, total in rows}

    def latest_prices(self, house):
        """Precios vigentes de la última foto, combinando objetos y materiales."""
        result = {}
        for _timestamp, rows in self.market_flows(house).values():
            for key, minimum, median, quantity in rows:
                result[key] = (minimum, median, quantity)
        return result

    def market_daily_medians(self, house, day):
        rows = self.connection.execute(
            "SELECT key, p50 FROM daily WHERE house=? AND day>? AND p50 IS NOT NULL ORDER BY key, day",
            (house, day - DAILY_DAYS)).fetchall()
        result = {}
        for key, price in rows:
            result.setdefault(key, []).append(price)
        return result

    def hourly_since(self, house, since):
        """Flujo, mínimos y medianas por clave desde un instante, ordenados por hora."""
        rows = self.connection.execute(
            "SELECT key, flow, t, min, p50 FROM hourly WHERE house=? AND t>=? ORDER BY key, t",
            (house, since)).fetchall()
        result = {}
        for key, flow, timestamp, minimum, median in rows:
            entry = result.get(key)
            if entry is None:
                entry = result[key] = (flow, [])
            entry[1].append((timestamp, minimum, median))
        return result

    def hourly_rows(self, house, since):
        """Filas (t, clave, mínimo, mediana, cantidad) desde un instante, por clave y hora."""
        return self.connection.execute(
            "SELECT t, key, min, p50, qty FROM hourly WHERE house=? AND t>=? ORDER BY key, t",
            (house, since)).fetchall()

    def hourly_detail(self, house, since):
        """Como hourly_rows, con el flujo al final, para no consultar dos veces lo mismo."""
        return self.connection.execute(
            "SELECT t, key, min, p50, qty, flow FROM hourly WHERE house=? AND t>=? ORDER BY key, t",
            (house, since)).fetchall()

    def item_classes(self, ids):
        """Clase de objeto (item_class.id) de los ids conocidos."""
        ids = list(dict.fromkeys(ids))
        result = {}
        # Por trozos: una casa puede tener miles de claves y SQLite limita los parámetros.
        for start in range(0, len(ids), 500):
            chunk = ids[start:start + 500]
            marks = ",".join("?" * len(chunk))
            result.update(self.connection.execute(
                f"SELECT id, class FROM items WHERE class IS NOT NULL AND id IN ({marks})",
                chunk).fetchall())
        return result

    def photo_times(self, house, since, flow=None):
        """Instantes distintos de las fotos de la casa; con flujo, solo las de ese flujo."""
        if flow is None:
            rows = self.connection.execute(
                "SELECT DISTINCT t FROM snapshot WHERE house=? AND t>=? ORDER BY t",
                (house, since)).fetchall()
        else:
            rows = self.connection.execute(
                "SELECT DISTINCT t FROM snapshot WHERE house=? AND flow=? AND t>=? ORDER BY t",
                (house, flow, since)).fetchall()
        return [timestamp for timestamp, in rows]

    def status(self):
        rows = self.connection.execute("SELECT house, flow, MAX(t) FROM snapshot GROUP BY house, flow ORDER BY house, flow").fetchall()
        result = []
        for house, flow, latest in rows:
            observed = self.connection.execute("SELECT COALESCE(SUM(observed), 0) FROM snapshot WHERE house=? AND flow=? AND t > ?", (house, flow, latest - SALES_DAYS * 86400)).fetchone()[0]
            result.append((house, flow, latest, observed / 3600))
        return result

    def close(self):
        self.connection.close()
