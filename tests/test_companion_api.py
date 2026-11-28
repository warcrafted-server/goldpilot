import gzip
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app.api import ApiClient, ApiError


class ApiTests(unittest.TestCase):
    def test_token_gzip_headers_and_last_modified(self):
        calls = []

        def request(method, url, **kwargs):
            calls.append((method, url, kwargs))
            if method == "POST":
                return 200, {}, b'{"access_token":"token"}'
            return 200, {"Content-Encoding": "gzip", "Last-Modified": "Thu, 27 Nov 2026 16:00:00 GMT"}, gzip.compress(b'{"auctions":[{"id":1}]}')

        result = ApiClient("client", "secret", request).fetch("")
        self.assertEqual(result["auctions"], [{"id": 1}])
        self.assertEqual(result["modified"], "Thu, 27 Nov 2026 16:00:00 GMT")
        self.assertEqual(calls[0][2]["data"], b"grant_type=client_credentials")
        self.assertEqual(calls[1][2]["headers"]["Authorization"], "Bearer token")
        self.assertEqual(calls[1][2]["timeout"], 180)
        self.assertIn("locale=en_US", calls[1][1])
        self.assertTrue(calls[1][1].endswith("auctions/?namespace=dynamic-forever-eu&locale=en_US"))

    def test_304_and_single_401_refresh(self):
        statuses = [200, 401, 200, 304]
        calls = []

        def request(method, url, **kwargs):
            calls.append(method)
            status = statuses.pop(0)
            if method == "POST":
                return status, {}, b'{"access_token":"fresh"}'
            if status == 200:
                return status, {}, b'{"auctions":[]}'
            return status, {}, b""

        client = ApiClient("id", "secret", request)
        self.assertIsNone(client.fetch("3/commodities", "yesterday"))
        self.assertEqual(calls, ["POST", "GET", "POST", "GET"])

    def test_item_fields_url_and_missing_optionals(self):
        calls = []
        payload = {
            "name": "Madera simple",
            "quality": {"type": "COMMON", "name": "Común"},
            "item_class": {"id": 12, "name": "Recursos"},
            "item_subclass": {"id": 0, "name": "Madera"},
            "sell_price": 2,
        }

        def request(method, url, **kwargs):
            calls.append((method, url, kwargs))
            if method == "POST":
                return 200, {}, b'{"access_token":"token"}'
            return 200, {}, json.dumps(payload).encode("utf-8")

        result = ApiClient("client", "secret", request).item(4470, "es_ES")
        self.assertEqual(result, {"name": "Madera simple", "quality": "COMMON",
                                  "class": 12, "subclass": 0, "vendor": 2})
        self.assertEqual(calls[1][1],
                         "https://eu.api.blizzard.com/data/wow/item/4470?namespace=static-forever-eu&locale=es_ES")
        self.assertEqual(calls[1][2]["timeout"], 30)
        self.assertEqual(calls[1][2]["headers"]["Authorization"], "Bearer token")

        def minimal(method, url, **kwargs):
            if method == "POST":
                return 200, {}, b'{"access_token":"token"}'
            return 200, {}, b'{"name":"Madera simple"}'

        self.assertEqual(ApiClient("client", "secret", minimal).item(4470, "es_ES"),
                         {"name": "Madera simple", "quality": None, "class": None,
                          "subclass": None, "vendor": None})

    def test_item_404_and_single_401_refresh(self):
        statuses = [404]

        def missing(method, url, **kwargs):
            if method == "POST":
                return 200, {}, b'{"access_token":"token"}'
            return statuses.pop(0), {}, b""

        self.assertIsNone(ApiClient("client", "secret", missing).item(1, "es_ES"))

        calls = []
        statuses = [401, 200]

        def request(method, url, **kwargs):
            calls.append(method)
            if method == "POST":
                return 200, {}, b'{"access_token":"fresh"}'
            status = statuses.pop(0)
            return status, {}, b'{"name":"Madera simple"}' if status == 200 else b""

        client = ApiClient("client", "secret", request)
        self.assertEqual(client.item(4470, "es_ES")["name"], "Madera simple")
        self.assertEqual(calls, ["POST", "GET", "POST", "GET"])
        self.assertEqual(client.token, "fresh")

    def test_item_errors_do_not_expose_url_or_token(self):
        def request(method, url, **kwargs):
            if method == "POST":
                return 200, {}, b'{"access_token":"secret-token"}'
            return 500, {}, b""

        with self.assertRaises(ApiError) as caught:
            ApiClient("private-id", "private-secret", request).item(4470, "es_ES")
        message = str(caught.exception)
        self.assertNotIn("private-id", message)
        self.assertNotIn("private-secret", message)
        self.assertNotIn("secret-token", message)
        self.assertNotIn("https://", message)
        self.assertNotIn("4470", message)

    def test_api_errors_do_not_expose_credentials_or_token(self):
        def request(method, url, **kwargs):
            if method == "POST":
                return 200, {}, b'{"access_token":"secret-token"}'
            return 500, {}, b""

        with self.assertRaises(ApiError) as caught:
            ApiClient("private-id", "private-secret", request).fetch()
        message = str(caught.exception)
        self.assertNotIn("private-id", message)
        self.assertNotIn("private-secret", message)
        self.assertNotIn("secret-token", message)


if __name__ == "__main__":
    unittest.main()
