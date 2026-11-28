"""Persistencia local de snapshots y tendencias."""

import sqlite3

# Las ventas afinan la rotación cuanto más largas; el addon solo usa 7 días de precios diarios.
SALES_DAYS = 30
DAILY_DAYS = 7
ITEM_DAYS = 30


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
                    t INTEGER, missing INTEGER DEFAULT 0
                );
            """)
            self.connection.commit()
        except sqlite3.Error:
            self.connection.close()
            raise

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
                "INSERT OR REPLACE INTO items VALUES (?, NULL, NULL, NULL, NULL, NULL, ?, 1)",
                (item_id, now))
        else:
            self.connection.execute(
                "INSERT OR REPLACE INTO items VALUES (?, ?, ?, ?, ?, ?, ?, 0)",
                (item_id, data.get("name"), data.get("quality"), data.get("class"),
                 data.get("subclass"), data.get("vendor"), now))
        self.connection.commit()

    def item_names(self, ids):
        ids = list(ids)
        if not ids:
            return {}
        marks = ",".join("?" * len(ids))
        rows = self.connection.execute(
            f"SELECT id, name FROM items WHERE name IS NOT NULL AND id IN ({marks})", ids).fetchall()
        return dict(rows)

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

    def market_daily_medians(self, house, day):
        rows = self.connection.execute(
            "SELECT key, p50 FROM daily WHERE house=? AND day>? AND p50 IS NOT NULL ORDER BY key, day",
            (house, day - DAILY_DAYS)).fetchall()
        result = {}
        for key, price in rows:
            result.setdefault(key, []).append(price)
        return result

    def status(self):
        rows = self.connection.execute("SELECT house, flow, MAX(t) FROM snapshot GROUP BY house, flow ORDER BY house, flow").fetchall()
        result = []
        for house, flow, latest in rows:
            observed = self.connection.execute("SELECT COALESCE(SUM(observed), 0) FROM snapshot WHERE house=? AND flow=? AND t > ?", (house, flow, latest - SALES_DAYS * 86400)).fetchone()[0]
            result.append((house, flow, latest, observed / 3600))
        return result

    def close(self):
        self.connection.close()
