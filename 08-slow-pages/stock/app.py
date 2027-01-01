"""Stock service of the warehouse: reports how many of each product are left."""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STOCK = {"Green tea 100 g": 42, "Oolong 50 g": 17, "Teapot, cast iron": 3, "Gift box": 11}


class Stock(BaseHTTPRequestHandler):
    server_version = "stock/1.0"

    def log_message(self, fmt, *args):
        pass  # do_GET writes its own log line, with timings

    def do_GET(self):
        started = time.monotonic()
        body = json.dumps(STOCK).encode() + b"\n"
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        took = time.monotonic() - started
        print(f'"{self.command} {self.path}" 200 in {took:.3f}s', file=sys.stderr)


if __name__ == "__main__":
    print("stock: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Stock).serve_forever()
