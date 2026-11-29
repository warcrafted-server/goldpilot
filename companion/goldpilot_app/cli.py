"""Órdenes del programa local de GoldPilot."""

import argparse
import copy
import contextlib
import gzip
import http.client
from io import StringIO
import json
import logging
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import webbrowser
from logging.handlers import RotatingFileHandler
from pathlib import Path

from . import cuenta, diff, houses, market, snapshot, summary
from .api import ApiClient, ApiError
from .store import Store


DEFAULT_CONFIG = {
    "game": r"C:\Wow\World of Warcraft\_forever_",
    "region": "eu",
    "locale": "es_ES",
    "houses": {},
}
FACTIONS = ("Alliance", "Horde")
FLOWS = ("objects", "commodities")


def data_home():
    return Path(os.environ.get("GOLDPILOT_HOME", Path.home() / ".goldpilot"))


def load_config(home):
    config = copy.deepcopy(DEFAULT_CONFIG)
    path = home / "config.json"
    if path.exists():
        try:
            loaded = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                config.update(loaded)
        except (OSError, ValueError) as error:
            raise ApiError("No se pudo leer config.json.") from error
    else:
        save_config(home, config)
    if not isinstance(config.get("houses"), dict):
        config["houses"] = {}
    return config


def save_config(home, config):
    home.mkdir(parents=True, exist_ok=True)
    path = home / "config.json"
    fd, temporary = tempfile.mkstemp(prefix="config-", suffix=".tmp", dir=home)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as output:
            json.dump(config, output, ensure_ascii=False, indent=2)
            output.write("\n")
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def load_credentials(home):
    path = home / "api.env"
    try:
        lines = path.read_text(encoding="utf-8-sig").splitlines()
    except OSError as error:
        raise ApiError(f"No se encuentra el archivo de credenciales: {path}") from error
    values = {}
    for line in lines:
        key, separator, value = line.partition("=")
        if separator and key.strip() in ("BLIZZARD_CLIENT_ID", "BLIZZARD_CLIENT_SECRET"):
            values[key.strip()] = value.strip().strip("\"'").strip()
    missing = [key for key in ("BLIZZARD_CLIENT_ID", "BLIZZARD_CLIENT_SECRET") if not values.get(key)]
    if missing:
        raise ApiError(f"Falta {', '.join(missing)} en {path}")
    return values["BLIZZARD_CLIENT_ID"], values["BLIZZARD_CLIENT_SECRET"]


def _logger(home):
    home.mkdir(parents=True, exist_ok=True)
    logger = logging.getLogger("goldpilot_app")
    logger.setLevel(logging.INFO)
    logger.propagate = False
    for handler in list(logger.handlers):
        logger.removeHandler(handler)
        handler.close()
    handler = RotatingFileHandler(home / "registro.log", maxBytes=512 * 1024, backupCount=1, encoding="utf-8")
    handler.setFormatter(logging.Formatter("%(asctime)s %(message)s"))
    logger.addHandler(handler)
    return logger


def _close(logger):
    for handler in list(logger.handlers):
        logger.removeHandler(handler)
        handler.close()


def _print(line):
    # Con pythonw no hay consola y sys.stdout es None.
    if sys.stdout is None:
        return
    try:
        encoding = (getattr(sys.stdout, "encoding", None) or "").lower()
        if hasattr(sys.stdout, "reconfigure") and encoding not in ("utf-8", "utf8"):
            sys.stdout.reconfigure(errors="replace")
        print(line)
    except (UnicodeError, OSError):
        pass


def _emit(line, logger):
    _print(line)
    logger.info(line)


def _fail(home, line):
    _print(line)
    try:
        logger = _logger(home)
    except OSError:
        return
    logger.error(line)
    _close(logger)


def _reason(error):
    # De un error ajeno solo el tipo: el mensaje podría arrastrar datos de la petición.
    return str(error) if isinstance(error, ApiError) else type(error).__name__


def _snapshot_path(home, house_id, flow):
    suffix = "objetos" if flow == "objects" else "materiales"
    return home / f"ultima-{house_id}-{suffix}.json.gz"


def _read_snapshot(path):
    if not path.exists():
        return None
    try:
        with gzip.open(path, "rt", encoding="utf-8") as source:
            data = json.load(source)
        return data if isinstance(data, dict) and isinstance(data.get("listings"), dict) else None
    except (OSError, EOFError, ValueError):
        return None


def _write_snapshot(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=path.stem + "-", suffix=".tmp", dir=path.parent)
    os.close(fd)
    try:
        with gzip.open(temporary, "wt", encoding="utf-8") as output:
            json.dump(data, output, ensure_ascii=False, separators=(",", ":"))
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def _market_folder(config):
    game = config.get("game")
    if not isinstance(game, str) or not game:
        return None
    game_path = Path(game)
    if not game_path.is_absolute():
        return None
    return game_path / "Interface" / "AddOns" / "GoldPilot_Market"


def _expire(home, config, now):
    cutoff = now - 30 * 86400
    def log_error(message, error):
        logger = logging.getLogger("goldpilot_app")
        temporary = not logger.handlers
        if temporary:
            try:
                logger = _logger(home)
            except OSError:
                return
        logger.error("%s: %s", message, type(error).__name__)
        if temporary:
            _close(logger)

    database = home / "goldpilot.sqlite"
    if database.exists():
        store = None
        try:
            store = Store(database)
            store.purge(now)
        except Exception as error:
            log_error("caducidad de base de datos", error)
        finally:
            if store:
                try:
                    store.close()
                except Exception as error:
                    log_error("cierre de base de datos", error)
    try:
        for path in home.glob("ultima-*.json.gz"):
            try:
                if path.stat().st_mtime < cutoff:
                    path.unlink()
            except OSError as error:
                log_error("caducidad de foto", error)
    except OSError as error:
        log_error("caducidad de fotos", error)
    addon = _market_folder(config)
    if addon is None:
        return
    market_lua = addon / "Market.lua"
    try:
        if market_lua.is_file() and market_lua.stat().st_mtime < cutoff:
            market_lua.unlink()
            (addon / "GoldPilot_Market.toc").unlink(missing_ok=True)
            try:
                addon.rmdir()
            except OSError:
                pass
    except OSError as error:
        log_error("caducidad del addon", error)


def _delete_data(home, config, confirm):
    paths = [home / "goldpilot.sqlite", *home.glob("ultima-*.json.gz"),
             home / "deteccion.json", home / "registro.log"]
    addon = _market_folder(config)
    if addon is not None and addon.exists():
        paths.append(addon)
    paths = [path for path in paths if path.exists()]
    if not confirm:
        _print("Se borrarían: " + (", ".join(str(path) for path in paths) if paths else "nada"))
        _print("Para hacerlo, añade --si.")
        return 0
    if is_running(home):
        _print("Para antes el programa con `parar`.")
        return 1
    deleted = []
    for path in paths:
        try:
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink()
            deleted.append(path)
        except OSError as error:
            logging.getLogger("goldpilot_app").error("borrado: %s", type(error).__name__)
    _print("Borrado: " + (", ".join(str(path) for path in deleted) if deleted else "nada"))
    _print("Se conservan api.env y config.json; bórralos a mano si ya no vas a usar el programa.")
    return 0


def _format_time(timestamp):
    return time.strftime("%H:%M", time.localtime(timestamp))


def _summary_for(listings):
    return {key: value for key, grouped in snapshot.group(listings).items() if (value := summary.summarize(grouped))}


def _detect(home, config, api, logger):
    """Fija las casas que faltan; devuelve (fotos de las elegidas, informes, hubo errores)."""
    missing = [faction for faction in FACTIONS if faction not in config["houses"]]
    if not missing:
        return {}, {}, False
    try:
        addon_prices = houses.read_addon_prices(cuenta.find_saved_variables(config["game"]))
        missing = [faction for faction in missing if addon_prices.get(faction)]
        if not missing:
            return {}, {}, False
        detection = _load_detection(home)
        marks = {faction: max(value[0] for value in addon_prices[faction].values()) for faction in missing}
        missing = [faction for faction in missing if detection.get(faction) != marks[faction]]
        if not missing:
            return {}, {}, False
        index = api.index()
        if index is None:
            raise ApiError("No se pudo actualizar el índice de casas.")
    except (ApiError, OSError) as error:
        logger.error("detección: %s", _reason(error))
        return {}, {}, True

    cached, reports, errors = {}, {}, False
    for faction in missing:
        downloaded = {}
        faction_error = False

        def fetch_mins(house_id):
            combined = {}
            for flow in FLOWS:
                response = api.auctions(house_id, flow)
                if response is None:
                    continue
                listings = snapshot.normalize(response.get("auctions", []))
                downloaded[(house_id, flow)] = {
                    "modified": response.get("modified"), "t": response["t"], "listings": listings}
                for key, grouped in snapshot.group(listings).items():
                    combined.setdefault(key, []).extend(grouped)
            return {key: values["min"] for key, grouped in combined.items()
                    if (values := summary.summarize(grouped))}

        others = {name: None for name in FACTIONS if name != faction}
        try:
            chosen, report = houses.detect(others, index, addon_prices, fetch_mins)
        except Exception as error:
            # Con una candidata sin descargar no se elige: podría ser la buena.
            errors = True
            faction_error = True
            logger.error("detección %s: %s", faction, _reason(error))
            continue
        reports.update(report)
        if faction in chosen:
            config["houses"][faction] = chosen[faction]
            save_config(home, config)
            detection.pop(faction, None)
            cached.update({key: value for key, value in downloaded.items() if key[0] == chosen[faction]})
        elif not faction_error:
            detection[faction] = marks[faction]
            _save_detection(home, detection)
    return cached, reports, errors


def _load_detection(home):
    try:
        value = json.loads((home / "deteccion.json").read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def _save_detection(home, value):
    home.mkdir(parents=True, exist_ok=True)
    temporary = home / "deteccion.json.tmp"
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(temporary, home / "deteccion.json")


def _process_flow(home, house_id, flow, api, downloaded):
    """Descarga y guarda un flujo; devuelve el texto de su estado."""
    path = _snapshot_path(home, house_id, flow)
    previous = _read_snapshot(path)
    data = downloaded
    if data is None:
        data = api.auctions(house_id, flow, previous.get("modified") if previous else None)
    if data is None or (previous and data.get("modified") and data.get("modified") == previous.get("modified")):
        return "sin cambios"
    listings = data.get("listings")
    if listings is None:
        listings = snapshot.normalize(data.get("auctions", []))
    if not listings:
        return "sin anuncios"
    changes = diff.compare(previous["listings"], listings, previous["t"], data["t"]) if previous else None
    observed = data["t"] - previous["t"] if changes is not None else 0
    store = Store(home / "goldpilot.sqlite")
    try:
        store.add(house_id, flow, data["t"], _summary_for(listings), changes, observed)
    finally:
        store.close()
    # La foto se guarda después de la base: si se corta entre medias, add() no cuenta doble.
    _write_snapshot(path, {"modified": data.get("modified"), "t": data["t"], "listings": listings})
    return f"nuevos ({_format_time(data['t'])})"


def _fill_names(home, config, api, logger, now, limit=300):
    """Guarda poco a poco los nombres de los objetos vistos en la subasta."""
    locale = config.get("locale")
    if not isinstance(locale, str) or not locale:
        locale = DEFAULT_CONFIG["locale"]
    store = None
    try:
        store = Store(home / "goldpilot.sqlite")
        failures = 0
        for item_id in store.missing_names(now, limit):
            try:
                data = api.item(item_id, locale)
                store.save_item(item_id, data, now)
            except Exception as error:
                failures += 1
                logger.error("nombres de objetos: %s", _reason(error))
                if failures >= 5:
                    break
            else:
                failures = 0
    except Exception as error:
        logger.error("nombres de objetos: %s", _reason(error))
    finally:
        if store is not None:
            try:
                store.close()
            except Exception:
                pass


def _once(home, config, api, logger):
    cached, reports, errors = _detect(home, config, api, logger)
    Store(home / "goldpilot.sqlite").close()
    new_snapshot = False
    for faction in FACTIONS:
        house_id = config["houses"].get(faction)
        if house_id is None:
            line = f"{faction}: sin casa; juega y escanea la subasta, o usa `casa {faction} <id>`"
        else:
            status = []
            for flow, label in zip(FLOWS, ("objetos", "materiales")):
                try:
                    result = _process_flow(home, house_id, flow, api, cached.get((house_id, flow)))
                    new_snapshot |= result.startswith("nuevos ")
                except Exception as error:
                    errors = True
                    logger.error("%s casa %s %s: %s", faction, house_id, label, _reason(error))
                    result = "error"
                status.append(f"{label} {result}")
            line = f"{faction}: casa {house_id} · " + ", ".join(status)
        scores = reports.get(faction, {}).get("scores", {})
        if scores:
            ordered = sorted(scores.items(), key=lambda pair: pair[1][0], reverse=True)
            line += "; candidatas: " + ", ".join(
                f"{candidate} {score:.0%} ({common} comunes)" for candidate, (score, common) in ordered)
        _emit(line, logger)
    addons_market = Path(config.get("game", "")) / "Interface" / "AddOns" / "GoldPilot_Market"
    if new_snapshot or not (addons_market / "Market.lua").is_file() or not (addons_market / "GoldPilot_Market.toc").is_file():
        store = Store(home / "goldpilot.sqlite")
        try:
            try:
                result = market.write_market(config.get("game", ""), config, store, int(time.time()))
                if result:
                    counts, folder = result
                    _emit("Datos para el juego: " + ", ".join(
                        f"{faction} {count} objetos" for faction, count in counts.items()) + f" ({folder})", logger)
            except Exception as error:
                errors = True
                reason = str(error) if isinstance(error, market.MarketError) else _reason(error)
                line = f"Datos para el juego: {reason}"
                _emit(line, logger)
        finally:
            store.close()
    _fill_names(home, config, api, logger, int(time.time()))
    if errors:
        _print(f"Hubo errores; detalle en {home / 'registro.log'}")
    return 1 if errors else 0


def _house(home, config, api, faction=None, house_id=None):
    if faction is None:
        index = api.index()
        if index is None:
            raise ApiError("No se pudo actualizar el índice de casas.")
        for name in FACTIONS:
            candidates = houses.candidates({"auctions": index.get("auctions", [])}, name)
            chosen = config["houses"].get(name)
            entries = [f"{value} {label}" + (" (fijada)" if str(value) == str(chosen) else "") for value, label in candidates]
            _print(f"{name}: " + (", ".join(entries) if entries else "sin candidatas"))
        return 0
    if house_id == "auto":
        config["houses"].pop(faction, None)
    else:
        config["houses"][faction] = int(house_id)
    detection = _load_detection(home)
    detection.pop(faction, None)
    _save_detection(home, detection)
    save_config(home, config)
    _print(f"{faction}: " + ("detección automática" if house_id == "auto" else f"casa {house_id}"))
    return 0


def _state(home, config):
    _print("Programa en marcha." if is_running(home) else "Programa parado.")
    for faction in FACTIONS:
        house_id = config["houses"].get(faction)
        _print(f"{faction}: " + (f"casa {house_id}" if house_id is not None else "sin casa"))
    path = home / "goldpilot.sqlite"
    if not path.exists():
        _print("Sin base de datos todavía.")
        _print("Datos de la casa de subastas: API de Blizzard Entertainment (se borran a los 30 días).")
        return 0
    store = Store(path)
    try:
        records = {(str(house_id), flow): (timestamp, hours) for house_id, flow, timestamp, hours in store.status()}
        for faction in FACTIONS:
            house_id = config["houses"].get(faction)
            if house_id is None:
                continue
            for flow, label in (("objects", "objetos"), ("commodities", "materiales")):
                record = records.get((str(house_id), flow))
                if record:
                    timestamp, hours = record
                    last = time.strftime("%Y-%m-%d %H:%M", time.localtime(timestamp))
                else:
                    last, hours = "sin foto", 0
                _print(f"{faction} {label}: {last} · {hours:.1f} h observadas")
        names = store.connection.execute("SELECT COUNT(*) FROM items WHERE name IS NOT NULL").fetchone()[0]
    finally:
        store.close()
    _print(f"Nombres de objetos: {names} guardados.")
    _print(f"Base de datos: {path.stat().st_size / (1024 * 1024):.2f} MB")
    _print("Datos de la casa de subastas: API de Blizzard Entertainment (se borran a los 30 días).")
    return 0


def _message(text):
    if os.name != "nt":
        return
    import ctypes
    ctypes.windll.user32.MessageBoxW(None, str(text), "GoldPilot", 0x40000 | 0x10000)


@contextlib.contextmanager
def _file_lock(home, name):
    """Bloqueo exclusivo sin espera; el sistema lo libera si el proceso muere."""
    home.mkdir(parents=True, exist_ok=True)
    lock = (home / name).open("a+b")
    acquired = False
    try:
        if os.name == "nt":
            import msvcrt
            # Se puede bloquear un byte más allá del final; leerlo fallaría si otro proceso ya lo tiene.
            lock.seek(0)
            try:
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                acquired = True
            except OSError:
                pass
        else:
            import fcntl
            try:
                fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                acquired = True
            except BlockingIOError:
                pass
        yield acquired
    finally:
        if acquired:
            if os.name == "nt":
                import msvcrt
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock.fileno(), fcntl.LOCK_UN)
        lock.close()


def _once_lock(home):
    return _file_lock(home, "once.lock")


def _watch_lock(home):
    return _file_lock(home, "vigilar.lock")


def is_running(home):
    with _watch_lock(home) as free:
        return not free


def _watch(home, api_factory, clock, sleep, interval=600):
    signal = home / "parar.flag"
    signal.unlink(missing_ok=True)
    logger = _logger(home)
    try:
        while not signal.exists():
            try:
                config = load_config(home)
                _expire(home, config, clock())
                with _once_lock(home) as acquired:
                    if acquired:
                        client_id, secret = load_credentials(home)
                        _once(home, config, (api_factory or ApiClient)(client_id, secret), logger)
                    else:
                        logger.info("Ya hay una pasada en curso.")
            except Exception as error:
                logger.error("Pasada fallida: %s", _reason(error))
            deadline = clock() + interval
            while not signal.exists() and clock() < deadline:
                sleep(min(1, max(0, deadline - clock())))
    except KeyboardInterrupt:
        pass
    finally:
        signal.unlink(missing_ok=True)
        _close(logger)
    return 0


def _run_watch(home, api_factory, clock, sleep):
    # Una consulta de estado toma el bloqueo un instante: se insiste antes de darlo por ocupado.
    for _ in range(10):
        with _watch_lock(home) as acquired:
            if acquired:
                return _watch(home, api_factory, clock, sleep)
        sleep(0.2)
    _print("GoldPilot ya está en marcha.")
    return 0


def _start(home, launcher, sleep):
    """Devuelve (código de salida, mensaje)."""
    if is_running(home):
        return 0, "GoldPilot ya está en marcha."
    load_credentials(home)
    pythonw = Path(sys.executable).with_name("pythonw.exe")
    if not pythonw.is_file():
        return 1, f"No se encuentra pythonw.exe junto a {sys.executable}."
    failed = f"GoldPilot no arrancó. Consulta {home / 'registro.log'}."
    try:
        (launcher or subprocess.Popen)(
            [str(pythonw), "-m", "goldpilot_app", "vigilar"], cwd=str(Path(__file__).resolve().parents[1]),
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            creationflags=getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except OSError:
        return 1, failed
    for _ in range(40):
        sleep(0.25)
        if is_running(home):
            return 0, "GoldPilot iniciado."
    return 1, failed


def _stop(home, sleep):
    if not is_running(home):
        return 0, "GoldPilot ya está parado."
    (home / "parar.flag").touch()
    # Si hay una pasada a medias, la parada llega cuando termina.
    for _ in range(90):
        sleep(1)
        if not is_running(home):
            return 0, "GoldPilot se ha parado."
    return 1, f"GoldPilot sigue en marcha; consulta {home / 'registro.log'}."


def _read_panel(home):
    try:
        value = json.loads((home / "panel.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    port = value.get("puerto") if isinstance(value, dict) else None
    if isinstance(port, bool) or not isinstance(port, int) or not 1 <= port <= 65535:
        return None
    return value


def _panel_alive(port):
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
    try:
        connection.request("GET", "/api/estado")
        return connection.getresponse().status == 200
    except (OSError, http.client.HTTPException):
        return False
    finally:
        connection.close()


def _port_busy(port):
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    probe.settimeout(0.25)
    try:
        return probe.connect_ex(("127.0.0.1", port)) == 0
    finally:
        probe.close()


def _panel(home, port, sin_navegador, launcher, opener):
    # La importación va aquí para que panel.py pueda usar cli sin un ciclo al cargar.
    from . import panel

    running = _read_panel(home)
    if running is not None and _panel_alive(running["puerto"]):
        url = f"http://127.0.0.1:{running['puerto']}/"
        if not sin_navegador:
            opener(url)
        _print(f"El panel ya está en marcha en {url}")
        return 0
    server = chosen = None
    for candidate in range(port, port + 11):
        if candidate > 65535 or _port_busy(candidate):
            continue
        try:
            server = panel.make_server(home, candidate, launcher)
        except OSError:
            continue
        chosen = candidate
        break
    if server is None:
        _print(f"No hay ningún puerto libre a partir del {port}.")
        return 1
    url = f"http://127.0.0.1:{chosen}/"
    try:
        home.mkdir(parents=True, exist_ok=True)
        (home / "panel.json").write_text(
            json.dumps({"puerto": chosen, "pid": os.getpid()}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8")
        if not sin_navegador:
            opener(url)
        _print(f"Panel de GoldPilot en {url} (Ctrl+C para salir).")
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        (home / "panel.json").unlink(missing_ok=True)
        server.server_close()
    return 0


def _dispatch(args, home, api_factory, launcher, sleep, clock, opener):
    config = load_config(home)
    if args.command != "parar":
        _expire(home, config, clock())
    if args.command == "borrar":
        return _delete_data(home, config, args.si)
    if args.command == "estado":
        return _state(home, config)
    if args.command in ("iniciar", "parar"):
        code, line = _start(home, launcher, sleep) if args.command == "iniciar" else _stop(home, sleep)
        _print(line)
        return code
    if args.command == "vigilar":
        return _run_watch(home, api_factory, clock, sleep)
    if args.command == "panel":
        return _panel(home, args.puerto, args.sin_navegador, launcher, opener)
    if args.command == "casa":
        if args.faction:
            return _house(home, config, None, args.faction, args.house_id)
        client_id, secret = load_credentials(home)
        return _house(home, config, (api_factory or ApiClient)(client_id, secret))
    logger = _logger(home)
    try:
        with _once_lock(home) as acquired:
            if not acquired:
                _emit("Ya hay una pasada en curso.", logger)
                return 0
            client_id, secret = load_credentials(home)
            return _once(home, config, (api_factory or ApiClient)(client_id, secret), logger)
    finally:
        _close(logger)


def main(argv=None, api_factory=None, home=None, launcher=None, sleep=time.sleep, clock=time.time, opener=None):
    parser = argparse.ArgumentParser(prog="goldpilot_app")
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("once", "iniciar", "parar", "estado", "casa", "vigilar", "borrar", "panel"):
        sub = commands.add_parser(command)
        if command not in ("vigilar", "panel"):
            sub.add_argument("--aviso", action="store_true", help="muestra el resultado en una ventana")
        if command == "borrar":
            sub.add_argument("--si", action="store_true", help="borra los datos locales")
        if command == "casa":
            sub.add_argument("faction", nargs="?", choices=FACTIONS)
            sub.add_argument("house_id", nargs="?")
        if command == "panel":
            sub.add_argument("--puerto", type=int, default=8765,
                             help="puerto local del panel (si está ocupado se prueba el siguiente)")
            sub.add_argument("--sin-navegador", action="store_true", help="no abre el navegador")
    args = parser.parse_args(argv)
    if args.command == "casa" and ((args.faction is None) != (args.house_id is None)):
        parser.error("casa requiere facción e id, o ningún argumento")
    if args.command == "casa" and args.house_id is not None and args.house_id != "auto":
        try:
            if int(args.house_id) <= 0:
                raise ValueError
        except ValueError:
            parser.error("el id de casa debe ser un entero positivo o auto")
    if args.command == "panel" and not 1 <= args.puerto <= 65535:
        parser.error("el puerto debe estar entre 1 y 65535")
    home = Path(home) if home is not None else data_home()

    def run():
        try:
            return _dispatch(args, home, api_factory, launcher, sleep, clock, opener or webbrowser.open)
        except ApiError as error:
            _fail(home, str(error))
        except Exception as error:
            _fail(home, f"Error inesperado: {type(error).__name__}")
        return 1

    if not getattr(args, "aviso", False):
        return run()
    output = StringIO()
    with contextlib.redirect_stdout(output):
        code = run()
    _message(output.getvalue().strip())
    return code
