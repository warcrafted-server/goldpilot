"""Cliente de la API de subastas de Blizzard."""

import base64
import gzip
import json
import time
import urllib.error
import urllib.parse
import urllib.request
from email.utils import parsedate_to_datetime


USER_AGENT = "goldpilot-app/0.1.0"


class ApiError(Exception):
    """Error de API sin datos de autenticación."""


def _http_request(method, url, data=None, headers=None, timeout=60):
    try:
        request = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return response.status, response.headers, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.headers, error.read()
    except Exception as error:
        raise ApiError("No se pudo conectar con la API de Blizzard.") from error


class ApiClient:
    def __init__(self, client_id, client_secret, request=None):
        self.client_id = client_id
        self.client_secret = client_secret
        self.request = request or _http_request
        self.token = None

    def _request(self, *args, **kwargs):
        try:
            return self.request(*args, **kwargs)
        except Exception as error:
            raise ApiError("No se pudo conectar con la API de Blizzard.") from error

    def _get_token(self):
        credentials = f"{self.client_id}:{self.client_secret}".encode("utf-8")
        headers = {
            "Authorization": "Basic " + base64.b64encode(credentials).decode("ascii"),
            "Content-Type": "application/x-www-form-urlencoded",
            "User-Agent": USER_AGENT,
        }
        status, _, body = self._request(
            "POST", "https://oauth.battle.net/token",
            data=urllib.parse.urlencode({"grant_type": "client_credentials"}).encode("ascii"),
            headers=headers, timeout=60,
        )
        if status != 200:
            raise ApiError("No se pudo obtener un token de Blizzard.")
        try:
            self.token = json.loads(body.decode("utf-8"))["access_token"]
            if not isinstance(self.token, str) or not self.token:
                raise ValueError("token vacío")
        except (ValueError, KeyError, UnicodeDecodeError, TypeError) as error:
            raise ApiError("La respuesta de autenticación no es válida.") from error

    @staticmethod
    def _response_body(headers, body):
        if str(headers.get("Content-Encoding", "")).lower() == "gzip":
            try:
                body = gzip.decompress(body)
            except (OSError, EOFError) as error:
                raise ApiError("La respuesta comprimida de Blizzard no es válida.") from error
        return body

    def fetch(self, path="", modified=None):
        query = urllib.parse.urlencode({"namespace": "dynamic-forever-eu", "locale": "en_US"})
        url = "https://eu.api.blizzard.com/data/wow/ruleset/1/auctions/" + path
        url += "?" + query
        for attempt in range(2):
            if not self.token:
                self._get_token()
            headers = {
                "Authorization": "Bearer " + self.token,
                "Accept-Encoding": "gzip",
                "User-Agent": USER_AGENT,
            }
            if modified:
                headers["If-Modified-Since"] = modified
            status, response_headers, body = self._request("GET", url, headers=headers, timeout=180)
            if status == 401 and attempt == 0:
                self.token = None
                continue
            if status == 304:
                return None
            if status != 200:
                raise ApiError("La API de Blizzard devolvió un error.")
            try:
                payload = json.loads(self._response_body(response_headers, body).decode("utf-8"))
            except (ValueError, UnicodeDecodeError, TypeError) as error:
                raise ApiError("La respuesta de subastas no es válida.") from error
            if not isinstance(payload, dict) or not isinstance(payload.get("auctions", []), list):
                raise ApiError("La respuesta de subastas no es válida.")
            modified_header = response_headers.get("Last-Modified")
            try:
                timestamp = int(parsedate_to_datetime(modified_header).timestamp()) if modified_header else int(time.time())
            except (TypeError, ValueError, OverflowError):
                timestamp = int(time.time())
            return {"modified": modified_header, "t": timestamp, "auctions": payload.get("auctions", [])}
        raise ApiError("La API de Blizzard rechazó la autenticación.")

    def item(self, item_id, locale):
        query = urllib.parse.urlencode({"namespace": "static-forever-eu", "locale": locale})
        url = f"https://eu.api.blizzard.com/data/wow/item/{item_id}?" + query
        for attempt in range(2):
            if not self.token:
                self._get_token()
            headers = {
                "Authorization": "Bearer " + self.token,
                "Accept-Encoding": "gzip",
                "User-Agent": USER_AGENT,
            }
            status, response_headers, body = self._request("GET", url, headers=headers, timeout=30)
            if status == 401 and attempt == 0:
                self.token = None
                continue
            if status == 404:
                return None
            if status != 200:
                raise ApiError("La API de Blizzard devolvió un error.")
            try:
                payload = json.loads(self._response_body(response_headers, body).decode("utf-8"))
            except (ValueError, UnicodeDecodeError, TypeError) as error:
                raise ApiError("La respuesta del objeto no es válida.") from error
            if not isinstance(payload, dict):
                raise ApiError("La respuesta del objeto no es válida.")
            quality = payload.get("quality") if isinstance(payload.get("quality"), dict) else {}
            item_class = payload.get("item_class") if isinstance(payload.get("item_class"), dict) else {}
            item_subclass = payload.get("item_subclass") if isinstance(payload.get("item_subclass"), dict) else {}
            return {
                "name": payload.get("name"),
                "quality": quality.get("type"),
                "class": item_class.get("id"),
                "subclass": item_subclass.get("id"),
                "vendor": payload.get("sell_price"),
            }
        raise ApiError("La API de Blizzard rechazó la autenticación.")

    def index(self):
        return self.fetch("")

    def auctions(self, house_id, flow, modified=None):
        path = str(house_id) + ("/commodities" if flow == "commodities" else "")
        return self.fetch(path, modified)
