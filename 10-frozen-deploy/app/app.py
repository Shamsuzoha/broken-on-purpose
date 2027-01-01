"""Shop backend on PostgreSQL.

GET /  the front page: orders and revenue of the last day
"""
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg

DATABASE_URL = os.environ["DATABASE_URL"]

LAST_DAY = """
    SELECT count(*), coalesce(sum(total_cents), 0) / 100.0
      FROM orders
     WHERE created_at > now() - interval '1 day'
"""


class Shop(BaseHTTPRequestHandler):
    server_version = "shop/1.0"

    def reply(self, code, payload):
        body = json.dumps(payload).encode() + b"\n"
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != "/":
            return self.reply(404, {"error": "Not found"})
        try:
            with psycopg.connect(DATABASE_URL, connect_timeout=5, application_name="shop") as conn:
                orders, revenue = conn.execute(LAST_DAY).fetchone()
        except psycopg.Error as err:
            message = " / ".join(str(err).split("\n"))
            print(f"ERROR database: {message}", file=sys.stderr)
            return self.reply(503, {"error": "The shop has trouble reaching its database"})
        try:
            self.reply(200, {"shop": "open", "orders_today": orders, "revenue_today": float(revenue)})
        except OSError:
            pass  # the visitor gave up waiting and closed the connection


if __name__ == "__main__":
    print("shop: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Shop).serve_forever()
