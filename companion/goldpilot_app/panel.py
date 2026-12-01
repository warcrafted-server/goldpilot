"""Panel web local de GoldPilot: solo se puede abrir desde este equipo."""

import gzip
import json
import re
import subprocess
import sys
import time
import zlib
from datetime import date
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

from . import __version__, categorias, cli, comercio, cuenta, mercado, negocio, patrones, vendedor
from .store import Store, fold


WEB = Path(__file__).resolve().parent / "web"
_NAME = re.compile(r"[A-Za-z0-9_.-]+")
_KEY = re.compile(r"\d+(:[0-9-]+)?")
_FOTO_MAXIMA = 64 * 1024 * 1024
_AHORA_MAXIMO = 200
_FRECUENCIA_MAXIMA = 100
_FRECUENCIA_HORAS = 30

_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".svg": "image/svg+xml; charset=utf-8",
}
_NOT_FOUND = "No encontrado.\n".encode("utf-8")
_FORBIDDEN = "Prohibido.\n".encode("utf-8")
_BAD_METHOD = "Método no permitido.\n".encode("utf-8")
_CSP = "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'"
_PERIODOS = ("7", "30", "todo")


def _estado(home):
    config = cli.load_config(home)
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    casas = [{"faccion": faction, "id": houses[faction]} for faction in cli.FACTIONS
             if houses.get(faction) is not None]
    fotos, nombres, base_mb = [], 0, 0.0
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            fotos = [{"casa": house, "flujo": flow, "t": timestamp, "horas": round(hours, 1)}
                     for house, flow, timestamp, hours in store.status()]
            nombres = store.connection.execute(
                "SELECT COUNT(*) FROM items WHERE name IS NOT NULL").fetchone()[0]
        finally:
            store.close()
        base_mb = round(database.stat().st_size / (1024 * 1024), 2)
    addon = None
    game = config.get("game")
    if isinstance(game, str) and game:
        account = cuenta.load_account(game)
        if account is not None:
            addon = {"archivo": Path(account["path"]).name, "actualizado": account["mtime"]}
    return {
        "version": __version__,
        "en_marcha": cli.is_running(home),
        "casas": casas,
        "fotos": fotos,
        "nombres": nombres,
        "base_mb": base_mb,
        "cuenta": addon,
    }


def _account(home):
    game = cli.load_config(home).get("game")
    if not isinstance(game, str) or not game:
        return None
    return cuenta.load_account(game)


def _buscar(home, text):
    text = (text or "").strip()
    if not text or len(text) > 60:
        return {"resultados": []}
    resultados, vistos = [], set()
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            for item in store.search_items(text, 30):
                resultados.append({"id": item["id"], "nombre": item["name"], "calidad": item["quality"]})
                vistos.add(str(item["id"]))
        finally:
            store.close()
    # Los nombres que el addon guarda cubren objetos que aún no se han pedido a la API.
    account = _account(home) if len(resultados) < 30 else None
    names = account.get("namesById") if account is not None else None
    if isinstance(names, dict):
        needle = fold(text)
        for item_id in sorted(names, key=str):
            name = names[item_id]
            if not isinstance(name, str) or not isinstance(item_id, int) or str(item_id) in vistos:
                continue
            if needle not in fold(name):
                continue
            resultados.append({"id": item_id, "nombre": name, "calidad": None})
            vistos.add(str(item_id))
            if len(resultados) >= 30:
                break
    return {"resultados": resultados}


def _otra_casa(store, houses, casa, clave, now):
    """Última foto y serie de 30 días de la otra facción, si tiene casa configurada."""
    for faction in cli.FACTIONS:
        if faction == casa or houses.get(faction) is None:
            continue
        if store is None:
            return {"casa": faction, "actual": None, "horas": []}
        house = houses[faction]
        latest = store.item_latest(house, clave)
        actual = None
        if latest is not None:
            actual = {"t": latest[0], "min": latest[1], "mediana": latest[2],
                      "cantidad": latest[3]}
        horas = [{"t": timestamp, "min": minimum, "mediana": mediana, "cantidad": quantity}
                 for timestamp, minimum, mediana, quantity
                 in store.item_history(house, clave, now - 30 * 86400)]
        return {"casa": faction, "actual": actual, "horas": horas}
    return None


def _objeto(home, config, clave, casa):
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    if casa not in cli.FACTIONS or houses.get(casa) is None:
        return None
    if not _KEY.fullmatch(clave or ""):
        return None
    house = houses[casa]
    item_id = int(clave.split(":", 1)[0])
    now = int(time.time())
    nombre = calidad = vendedor = None
    actual, rotacion, horas, dias, variantes = None, None, [], [], []
    datos_patrones = patrones.patterns([])
    otra = _otra_casa(None, houses, casa, clave, now)
    account = _account(home)
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            row = store.connection.execute(
                "SELECT name, quality, vendor FROM items WHERE id=?", (item_id,)).fetchone()
            if row is not None:
                nombre, calidad, _vendor = row
            prices = account.get("vendorPrices") if account is not None else None
            vendedor = store.vendor_prices([item_id], prices).get(item_id)
            latest = store.item_latest(house, clave)
            if latest is not None:
                actual = {"t": latest[0], "min": latest[1], "mediana": latest[2], "cantidad": latest[3]}
            historial = store.item_history(house, clave, now - 30 * 86400)
            horas = [{"t": timestamp, "min": minimum, "mediana": mediana, "cantidad": quantity}
                     for timestamp, minimum, mediana, quantity in historial]
            datos_patrones = patrones.patterns(historial)
            otra = _otra_casa(store, houses, casa, clave, now)
            dias = [{"dia": time.strftime("%Y-%m-%d", time.gmtime(day * 86400)), "min": minimum,
                     "mediana": mediana, "cantidad": quantity, "ventas": sold}
                    for day, minimum, mediana, quantity, sold, _likely
                    in store.item_daily(house, clave, now // 86400 - 6)]
            rate = store.rates(house, now).get(clave)
            if rate is not None:
                rotacion = {"ventas_dia": rate[0], "horas_observadas": rate[1]}
            variantes = [row[0] for row in store.connection.execute(
                "SELECT DISTINCT key FROM hourly WHERE house=? AND key<>? AND"
                " (CASE WHEN instr(key, ':') > 0 THEN substr(key, 1, instr(key, ':') - 1)"
                " ELSE key END) = ? ORDER BY key LIMIT 20",
                (house, clave, str(item_id))).fetchall()]
        finally:
            store.close()
    if nombre is None or vendedor is None:
        names = account.get("namesById") if account is not None else None
        if nombre is None and isinstance(names, dict):
            nombre = names.get(item_id)
            if not isinstance(nombre, str):
                nombre = None
        if vendedor is None:
            prices = account.get("vendorPrices") if account is not None else None
            price = prices.get(item_id) if isinstance(prices, dict) else None
            if isinstance(price, int) and not isinstance(price, bool) and price > 0:
                vendedor = price
    return {
        "clave": clave,
        "id": item_id,
        "nombre": nombre,
        "calidad": calidad,
        "vendedor": vendedor,
        "actual": actual,
        "horas": horas,
        "dias": dias,
        "rotacion": rotacion,
        "variantes": variantes,
        "patrones": datos_patrones,
        "otra_casa": otra,
    }


def _mercado(home, config, casa, now, con_categorias=False):
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    if casa not in cli.FACTIONS or houses.get(casa) is None:
        return None
    house = houses[casa]
    latest, medians, rates, sold24, history, photos = {}, {}, {}, {}, {}, []
    filas_categorias, clases = [], {}
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            latest = store.latest_prices(house)
            medians = store.market_daily_medians(house, now // 86400)
            rates = store.rates(house, now)
            sold24 = store.sold_since(house, now - 86400)
            since = now - 48 * 3600
            if con_categorias:
                # Una sola consulta de 7 días sirve para el histórico de 48 h y para
                # las categorías; con miles de claves, la segunda consulta pesa.
                detalle = store.hourly_detail(house, now - 7 * 86400)
                filas_categorias = []
                history = {}
                for t, key, minimum, median, qty, flow in detalle:
                    filas_categorias.append((t, key, minimum, median, qty))
                    if t >= since:
                        history.setdefault(key, (flow, []))[1].append((t, minimum, median))
                del detalle
                ids = {_base_id(clave) for clave in {fila[1] for fila in filas_categorias}}
                ids.discard(None)
                clases = store.item_classes(ids)
            else:
                history = store.hourly_since(house, since)
            photos = {flow: store.photo_times(house, since, flow)
                      for flow in {flow for flow, _rows in history.values()}}
        finally:
            store.close()
    result = mercado.market(latest, medians, rates, sold24, {})
    result.update(mercado.lasting(history, mercado.usuales(medians), photos, rates, now))
    ids = {row["id"] for rows in result.values() for row in rows if row["id"] is not None}
    names = {}
    if ids and database.is_file():
        store = Store(database)
        try:
            names = store.item_names(ids)
        finally:
            store.close()
    account = _account(home) if len(names) < len(ids) else None
    addon_names = account.get("namesById") if account is not None else None
    if not isinstance(addon_names, dict):
        addon_names = {}
    for rows in result.values():
        for row in rows:
            item_id = row["id"]
            name = names.get(item_id)
            if not isinstance(name, str) and item_id is not None:
                name = addon_names.get(item_id)
            row["nombre"] = name if isinstance(name, str) else None
    # Va al final: las categorías no son filas de objeto y no llevan nombre por id.
    if con_categorias:
        result.update(categorias.categories(filas_categorias, clases))
    return result


def _positivo(value):
    """Entero positivo, como validan Shopping.list y Shopping.add del addon."""
    if isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    if number <= 0 or not number.is_integer():
        return None
    return int(number)


def _cantidad(value):
    """Entero no negativo (unidades que faltan o compradas), o None si no hay dato."""
    if isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    if number < 0 or not number.is_integer():
        return None
    return int(number)


def _lista(account, prices):
    shopping = account.get("shopping")
    if isinstance(shopping, dict):
        entries = list(shopping.items())
    elif isinstance(shopping, list):
        entries = [(None, entry) for entry in shopping]
    else:
        entries = []
    names = account.get("namesById")
    names = names if isinstance(names, dict) else {}
    rows = []
    for key, entry in entries:
        if not isinstance(entry, dict):
            continue
        item_id = _positivo(entry.get("itemID"))
        if item_id is None:
            item_id = _positivo(key)
        maximo = _positivo(entry.get("max"))
        if item_id is None or maximo is None:
            continue
        name = names.get(item_id)
        price = prices.get(str(item_id))
        if price is None:
            price = prices.get(item_id)
        ahora = price[0] if price is not None else None
        rows.append({
            "id": item_id,
            "nombre": name if isinstance(name, str) else None,
            "max": maximo,
            "ahora": ahora,
            "comprar": ahora is not None and ahora <= maximo,
            "faltan": _cantidad(entry.get("qty")),
            "compradas": _cantidad(entry.get("bought")),
        })
    rows.sort(key=lambda row: (0 if row["comprar"] else 1, row["nombre"] or "", row["id"]))
    return rows


def _tiempo(entry):
    try:
        return float(entry.get("t"))
    except (TypeError, ValueError):
        return 0.0


def _comercio(home, periodo, pj, casa, now):
    account = _account(home)
    if account is None:
        return {"sin_datos": True}
    ledger = account.get("ledger")
    ledger = ledger if isinstance(ledger, list) else []
    char = (pj or "").strip() or None
    since = 0 if periodo == "todo" else max(0.0, now - int(periodo) * 86400)
    config = cli.load_config(home)
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    prices, vendor = {}, {}
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            home_house = houses.get(casa) if casa in cli.FACTIONS else None
            if home_house is not None:
                prices = store.latest_prices(home_house)
            vendor = {row[0]: row[1] for row in store.connection.execute(
                "SELECT id, vendor FROM items WHERE vendor IS NOT NULL AND vendor > 0")}
        finally:
            store.close()
    selected = [entry for entry in ledger if isinstance(entry, dict)
                and _tiempo(entry) >= since and (char is None or entry.get("char") == char)]
    resumen = comercio.summary(ledger, since, char)
    traded, totals = comercio.trading(selected, account.get("personal"))
    names = account.get("itemNames")
    names = names if isinstance(names, dict) else {}
    ordered = sorted(traded, key=lambda row: (-abs(row["resaleProfit"]), -row["last"], row["name"]))
    por_objeto = []
    for item in ordered[:200]:
        if item["itemID"] is None:
            known = names.get(item["name"])
            if isinstance(known, str) and known.isdigit():
                known = int(known)
            if isinstance(known, int) and not isinstance(known, bool):
                item["itemID"] = known
        por_objeto.append(item)
    personajes = sorted({entry["char"] for entry in ledger if isinstance(entry, dict)
                         and isinstance(entry.get("char"), str) and entry["char"]})
    sessions_data = account.get("sessions")
    por_dia = comercio.by_day(ledger, since, char)
    return {
        "periodo": periodo,
        "personajes": personajes,
        "resumen": resumen,
        "por_objeto": por_objeto,
        "totales_reventa": totals,
        "por_dia": por_dia,
        "acumulado": comercio.cumulative(por_dia),
        "por_pj": comercio.by_char(ledger, since),
        "devoluciones": resumen["returns"],
        "recoleccion": comercio.sessions(
            sessions_data if isinstance(sessions_data, list) else [], prices, vendor),
    }


def _resumen(home, config, casa, now):
    """Portada del panel: estado, balance de 30 días, mejores objetos, Mi lista y reventas."""
    estado = _estado(home)
    account = _account(home)
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    house = houses.get(casa) if casa in cli.FACTIONS else None
    latest = {}
    database = home / "goldpilot.sqlite"
    if house is not None and database.is_file():
        store = Store(database)
        try:
            latest = store.latest_prices(house)
        finally:
            store.close()
    balance = None
    acumulado = []
    mejores = []
    if account is not None:
        ledger = account.get("ledger")
        ledger = ledger if isinstance(ledger, list) else []
        since = max(0.0, now - 30 * 86400)
        balance = comercio.summary(ledger, since)
        acumulado = comercio.cumulative(comercio.by_day(ledger, since))
        mejores = [{"nombre": item["name"], "itemID": item["itemID"], "balance": item["balance"]}
                   for item in comercio.items(ledger, since) if item["balance"] > 0][:5]
        lista = _lista(account, latest)
    else:
        lista = []
    reventas = None
    if house is not None:
        market = _mercado(home, config, casa, now)
        if market is not None:
            reventas = market["reventas"][:5]
    foto = None
    if house is not None:
        fotos = [entrada["t"] for entrada in estado["fotos"] if entrada["casa"] == house]
        foto = max(fotos) if fotos else None
    return {
        "estado": estado,
        "balance_30": balance,
        "acumulado_30": acumulado,
        "mejores": mejores,
        "lista": lista,
        "reventas": reventas,
        "foto": foto,
    }


def _base_id(key):
    base = str(key).split(":", 1)[0]
    return int(base) if base.isdigit() else None


def _leer_foto(path):
    """Foto completa comprimida, o None si falta, es enorme o no se puede leer."""
    try:
        if not path.is_file() or path.stat().st_size > _FOTO_MAXIMA:
            return None
        with gzip.open(path, "rb") as source:
            raw = source.read(_FOTO_MAXIMA + 1)
    except (OSError, EOFError, ValueError, zlib.error):
        return None
    if len(raw) > _FOTO_MAXIMA:
        return None
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        return None
    if not isinstance(data, dict) or not isinstance(data.get("listings"), dict):
        return None
    return data


def _ledger_ids(ledger, item_names):
    ids = set()
    names = item_names if isinstance(item_names, dict) else {}
    for entry in ledger or ():
        if not isinstance(entry, dict):
            continue
        item_id = entry.get("itemID")
        if isinstance(item_id, int) and not isinstance(item_id, bool) and item_id > 0:
            ids.add(item_id)
            continue
        name = entry.get("name")
        if isinstance(name, str):
            item_id = names.get(name)
            if isinstance(item_id, int) and not isinstance(item_id, bool) and item_id > 0:
                ids.add(item_id)
    return ids


def _vendedor(home, config, casa, now):
    houses = config.get("houses") if isinstance(config.get("houses"), dict) else {}
    if casa not in cli.FACTIONS or houses.get(casa) is None:
        return None
    house = houses[casa]
    if not isinstance(house, int) or isinstance(house, bool) or house <= 0:
        return None

    listings, foto = {}, None
    for suffix in ("objetos", "materiales"):
        data = _leer_foto(home / f"ultima-{house}-{suffix}.json.gz")
        if data is None:
            continue
        timestamp = data.get("t")
        if isinstance(timestamp, (int, float)) and not isinstance(timestamp, bool):
            foto = timestamp if foto is None else max(foto, timestamp)
        listings.update(data["listings"])
    photo_ids = {_base_id(listing[0]) for listing in listings.values()
                 if isinstance(listing, (list, tuple)) and listing}
    photo_ids.discard(None)

    account = _account(home)
    ledger = account.get("ledger") if account is not None else []
    ledger = ledger if isinstance(ledger, list) else []
    profit = account.get("profit") if account is not None else None
    item_names = account.get("itemNames") if account is not None else None
    addon_vendor = account.get("vendorPrices") if account is not None else None
    addon_names = account.get("namesById") if account is not None else None
    addon_names = addon_names if isinstance(addon_names, dict) else {}

    profit_ids = negocio.item_ids(profit)
    ids = set(photo_ids) | _ledger_ids(ledger, item_names) | profit_ids
    vendor = {}
    if isinstance(addon_vendor, dict):
        vendor = {item_id: price for item_id, price in addon_vendor.items()
                  if item_id in ids and isinstance(price, int) and not isinstance(price, bool)
                  and price > 0}
    latest, hourly, names = {}, [], {}
    database = home / "goldpilot.sqlite"
    if database.is_file():
        store = Store(database)
        try:
            hourly = store.connection.execute(
                "SELECT key, t, min FROM hourly WHERE house=? AND t>=? AND min IS NOT NULL",
                (house, now - _FRECUENCIA_HORAS * 3600)).fetchall()
            for key, _timestamp, _minimum in hourly:
                item_id = _base_id(key)
                if item_id is not None:
                    ids.add(item_id)
            vendor = store.vendor_prices(ids, addon_vendor)
            names = store.item_names(ids)
            latest = store.latest_prices(house)
        finally:
            store.close()

    def nombre(item_id):
        name = names.get(item_id)
        if not isinstance(name, str):
            name = addon_names.get(item_id)
        return name if isinstance(name, str) else None

    ahora = vendedor.below_vendor(listings, vendor)
    for row in ahora:
        row["nombre"] = nombre(row["id"])
    total = {"ganancia": sum(row["ganancia"] for row in ahora),
             "coste": sum(row["coste"] for row in ahora),
             "claves": len(ahora)}

    frecuencia = vendedor.history(hourly, vendor)
    for row in frecuencia:
        row["nombre"] = nombre(row["id"])

    mias = None
    if account is not None:
        mias = vendedor.own_sales(ledger, latest, vendor, account.get("namesById"))
        for group in mias.values():
            for row in group:
                if row.get("nombre") is None:
                    row["nombre"] = nombre(row.get("id"))

    nombres_negocio = {item_id: nombre(item_id) for item_id in profit_ids
                       if nombre(item_id) is not None}
    negocio_datos = negocio.report(profit, date(*time.localtime(now)[:3]), vendor, nombres_negocio)

    return {
        "foto": foto,
        "ahora": ahora[:_AHORA_MAXIMO],
        "total": total,
        "frecuencia": frecuencia[:_FRECUENCIA_MAXIMA],
        "mias": mias,
        "sin_vendedor": len(photo_ids - set(vendor)),
        "negocio": negocio_datos,
    }


def _launch(launcher):
    executable = Path(sys.executable)
    pythonw = executable.with_name("pythonw.exe")
    command = pythonw if pythonw.is_file() else executable
    (launcher or subprocess.Popen)(
        [str(command), "-m", "goldpilot_app", "once"],
        cwd=str(Path(__file__).resolve().parents[1]),
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        creationflags=getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NO_WINDOW", 0))


class _Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    server_version = "GoldPilot"
    sys_version = ""

    def log_message(self, format, *args):
        return

    def handle_error(self):
        return

    def _host_ok(self):
        port = self.server.server_address[1]
        return self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}")

    def _send(self, status, body, content_type="text/plain; charset=utf-8"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Content-Security-Policy", _CSP)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if body:
            self.wfile.write(body)

    def _json(self, status, value):
        self._send(status, json.dumps(value, ensure_ascii=False).encode("utf-8"),
                   "application/json; charset=utf-8")

    def _file(self, name):
        # El nombre se valida en crudo: nada de decodificar %2e%2e para volver a comprobarlo.
        if not _NAME.fullmatch(name) or ".." in name:
            return self._send(404, _NOT_FOUND)
        path = WEB / name
        content_type = _TYPES.get(path.suffix.lower())
        try:
            content = path.read_bytes() if content_type and path.is_file() else None
        except OSError:
            content = None
        if content is None:
            return self._send(404, _NOT_FOUND)
        self._send(200, content, content_type)

    def do_GET(self):
        if not self._host_ok():
            return self._send(403, _FORBIDDEN)
        url = urlsplit(self.path)
        path = url.path
        query = parse_qs(url.query, keep_blank_values=True)
        if path == "/":
            return self._file("index.html")
        if path == "/api/estado":
            try:
                state = _estado(self.server.home)
            except Exception:
                return self._json(500, {"error": "interno"})
            return self._json(200, state)
        if path == "/api/buscar":
            try:
                result = _buscar(self.server.home, query.get("q", [""])[0])
            except Exception:
                return self._json(500, {"error": "interno"})
            return self._json(200, result)
        if path == "/api/objeto":
            try:
                config = cli.load_config(self.server.home)
                result = _objeto(self.server.home, config,
                                 query.get("clave", [""])[0], query.get("casa", [""])[0])
            except Exception:
                return self._json(500, {"error": "interno"})
            if result is None:
                return self._json(404, {"error": "no_encontrado"})
            return self._json(200, result)
        if path == "/api/mercado":
            try:
                config = cli.load_config(self.server.home)
                result = _mercado(self.server.home, config, query.get("casa", [""])[0],
                                  self.server.clock(), True)
            except Exception:
                return self._json(500, {"error": "interno"})
            if result is None:
                return self._json(404, {"error": "no_encontrado"})
            return self._json(200, result)
        if path == "/api/comercio":
            periodo = query.get("periodo", ["30"])[0] or "30"
            if periodo not in _PERIODOS:
                return self._json(400, {"error": "periodo"})
            try:
                result = _comercio(self.server.home, periodo, query.get("pj", [""])[0],
                                   query.get("casa", [""])[0], self.server.clock())
            except Exception:
                return self._json(500, {"error": "interno"})
            return self._json(200, result)
        if path == "/api/vendedor":
            try:
                config = cli.load_config(self.server.home)
                result = _vendedor(self.server.home, config, query.get("casa", [""])[0],
                                   self.server.clock())
            except Exception:
                return self._json(500, {"error": "interno"})
            if result is None:
                return self._json(404, {"error": "no_encontrado"})
            return self._json(200, result)
        if path == "/api/resumen":
            try:
                config = cli.load_config(self.server.home)
                result = _resumen(self.server.home, config, query.get("casa", [""])[0],
                                  self.server.clock())
            except Exception:
                return self._json(500, {"error": "interno"})
            return self._json(200, result)
        if path.startswith("/web/"):
            return self._file(path[len("/web/"):])
        self._send(404, _NOT_FOUND)

    def do_POST(self):
        if not self._host_ok():
            return self._send(403, _FORBIDDEN)
        path = urlsplit(self.path).path
        if path != "/api/actualizar":
            if path == "/" or path.startswith("/web/") or path == "/api/estado":
                return self._send(405, _BAD_METHOD)
            return self._send(404, _NOT_FOUND)
        # Solo una página propia puede mandar esta cabecera: el navegador pide permiso CORS antes
        # y aquí nunca se aprueba, así que una web ajena no llega a enviarla.
        if self.headers.get("X-GoldPilot") != "1":
            return self._json(403, {"error": "prohibido"})
        with cli._once_lock(self.server.home) as free:
            if not free:
                return self._json(409, {"error": "en_curso"})
        try:
            _launch(self.server.launcher)
        except OSError:
            return self._json(500, {"error": "interno"})
        self._json(202, {"lanzado": True})

    def _other(self):
        if not self._host_ok():
            return self._send(403, _FORBIDDEN)
        self._send(405, _BAD_METHOD)

    do_HEAD = do_PUT = do_PATCH = do_DELETE = do_OPTIONS = do_TRACE = _other


class _Server(ThreadingHTTPServer):
    # En Windows, SO_REUSEADDR deja abrir un puerto que ya usa otro programa: se desactiva para que
    # un puerto ocupado falle y se pruebe el siguiente.
    allow_reuse_address = False


def make_server(home, port=0, launcher=None):
    server = _Server(("127.0.0.1", port), _Handler)
    server.daemon_threads = True
    server.home = Path(home)
    server.launcher = launcher
    server.clock = time.time
    return server
