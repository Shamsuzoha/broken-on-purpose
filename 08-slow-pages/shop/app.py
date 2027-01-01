"""Shop frontend: every page shows live stock levels from the stock service."""
import json
import sys
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STOCK_URL = "http://stock.internal:8000/stock"


class Shop(BaseHTTPRequestHandler):
    server_version = "shop/1.0"

    def log_message(self, fmt, *args):
        pass  # do_GET writes its own log line, with timings

    def do_GET(self):
        started = time.monotonic()
        try:
            with urllib.request.urlopen(STOCK_URL, timeout=30) as response:
                stock = json.load(response)
            code, payload = 200, {"shop": "open", "stock": stock}
        except OSError as err:
            print(f"ERROR stock service: {err}", file=sys.stderr)
            code, payload = 502, {"error": "Stock service unavailable"}
        stock_took = time.monotonic() - started

        body = json.dumps(payload).encode() + b"\n"
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        total = time.monotonic() - started
        print(f'"{self.command} {self.path}" {code} in {total:.3f}s (stock service: {stock_took:.3f}s)', file=sys.stderr)


if __name__ == "__main__":
    print("shop: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Shop).serve_forever()
