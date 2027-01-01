"""Shop backend on PostgreSQL.

GET /        the front page: how many orders came in during the last day
GET /report  the sales report: the ten best customers. It runs every night,
             and whenever someone in the office opens "Sales report".
"""
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg

DATABASE_URL = os.environ["DATABASE_URL"]

ORDERS_TODAY = "SELECT count(*) FROM orders WHERE created_at > now() - interval '1 day'"

SALES_REPORT = """
    SELECT customer,
           count(*)                   AS orders,
           sum(total_cents) / 100.0   AS spent,
           string_agg(product, ', ')  AS products
      FROM orders
     GROUP BY customer
     ORDER BY spent DESC
     LIMIT 10
"""


def query(sql):
    with psycopg.connect(DATABASE_URL, connect_timeout=5) as conn:
        return conn.execute(sql).fetchall()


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
        try:
            if self.path == "/":
                ((orders,),) = query(ORDERS_TODAY)
                return self.reply(200, {"shop": "open", "orders_today": orders})
            if self.path == "/report":
                best = [
                    {"customer": customer, "orders": orders, "spent": float(spent), "products": products}
                    for customer, orders, spent, products in query(SALES_REPORT)
                ]
                return self.reply(200, {"best_customers": best})
        except psycopg.Error as err:
            message = " / ".join(str(err).split("\n"))
            print(f"ERROR database: {message}", file=sys.stderr)
            return self.reply(503, {"error": "The shop has trouble reaching its database"})
        self.reply(404, {"error": "Not found"})


if __name__ == "__main__":
    print("shop: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Shop).serve_forever()
