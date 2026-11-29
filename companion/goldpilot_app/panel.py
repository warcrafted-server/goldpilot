"""Panel web local de GoldPilot: solo se puede abrir desde este equipo."""

import json
import re
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

from . import __version__, cli, cuenta
from .store import Store


WEB = Path(__file__).resolve().parent / "web"
_NAME = re.compile(r"[A-Za-z0-9_.-]+")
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
        path = urlsplit(self.path).path
        if path == "/":
            return self._file("index.html")
        if path == "/api/estado":
            try:
                state = _estado(self.server.home)
            except Exception:
                return self._json(500, {"error": "interno"})
            return self._json(200, state)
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
    return server
