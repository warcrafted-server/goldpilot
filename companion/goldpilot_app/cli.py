"""Órdenes del programa local de GoldPilot."""

import argparse
import copy
import contextlib
import gzip
import json
import logging
import os
import sys
import tempfile
import time
from logging.handlers import RotatingFileHandler
from pathlib import Path

from . import diff, houses, market, snapshot, summary
from .api import ApiClient, ApiError
from .store import Store
from . import task


DEFAULT_CONFIG = {
    "game": r"C:\Wow\World of Warcraft\_forever_",
    "region": "eu",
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
        addon_prices = houses.read_addon_prices(houses.find_saved_variables(config["game"]))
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
    for faction in FACTIONS:
        house_id = config["houses"].get(faction)
        _print(f"{faction}: " + (f"casa {house_id}" if house_id is not None else "sin casa"))
    path = home / "goldpilot.sqlite"
    if not path.exists():
        _print("Sin base de datos todavía.")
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
                _print(f"{faction} {label}: {last} · {hours:g} h observadas")
    finally:
        store.close()
    _print(f"Base de datos: {path.stat().st_size / (1024 * 1024):.2f} MB")
    return 0


def main(argv=None, api_factory=None, home=None):
    parser = argparse.ArgumentParser(prog="goldpilot_app")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("once")
    house_parser = commands.add_parser("casa")
    house_parser.add_argument("faction", nargs="?", choices=FACTIONS)
    house_parser.add_argument("house_id", nargs="?")
    commands.add_parser("estado")
    task_parser = commands.add_parser("tarea")
    task_parser.add_argument("action", choices=("instalar", "quitar", "estado"))
    args = parser.parse_args(argv)
    if args.command == "casa" and ((args.faction is None) != (args.house_id is None)):
        parser.error("casa requiere facción e id, o ningún argumento")
    if args.command == "casa" and args.house_id is not None and args.house_id != "auto":
        try:
            if int(args.house_id) <= 0:
                raise ValueError
        except ValueError:
            parser.error("el id de casa debe ser un entero positivo o auto")
    home = Path(home) if home is not None else data_home()
    try:
        config = load_config(home)
        if args.command == "estado":
            return _state(home, config)
        if args.command == "tarea":
            try:
                _print(task.run(args.action))
                return 0
            except RuntimeError as error:
                _print(str(error))
                return 1
        if args.command == "casa" and args.faction:
            return _house(home, config, None, args.faction, args.house_id)
        if args.command == "casa":
            client_id, secret = load_credentials(home)
            api = (api_factory or ApiClient)(client_id, secret)
            return _house(home, config, api)
        logger = _logger(home)
        try:
            with _once_lock(home) as acquired:
                if not acquired:
                    _emit("Ya hay una pasada en curso.", logger)
                    return 0
                client_id, secret = load_credentials(home)
                api = (api_factory or ApiClient)(client_id, secret)
                return _once(home, config, api, logger)
        finally:
            _close(logger)
    except ApiError as error:
        _fail(home, str(error))
    except Exception as error:
        _fail(home, f"Error inesperado: {type(error).__name__}")
    return 1


@contextlib.contextmanager
def _once_lock(home):
    path = home / "once.lock"
    home.mkdir(parents=True, exist_ok=True)
    lock = path.open("a+b")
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
                acquired = False
        else:
            import fcntl
            try:
                fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                acquired = True
            except BlockingIOError:
                acquired = False
        yield acquired
    finally:
        if acquired:
            if os.name == "nt":
                lock.seek(0)
                import msvcrt
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock.fileno(), fcntl.LOCK_UN)
        lock.close()
