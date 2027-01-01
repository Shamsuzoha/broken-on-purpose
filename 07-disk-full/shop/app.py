"""Shop backend: takes orders and writes an access log.

Orders are stored as files in /srv/shop/orders. The access log is
/srv/shop/log/access.log; send the process SIGHUP to make it reopen that file.
"""
import json
import os
import signal
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ORDERS = Path("/srv/shop/orders")
LOG_PATH = "/srv/shop/log/access.log"
LOG_FLAGS = os.O_WRONLY | os.O_APPEND | os.O_CREAT
STAMP = "%d/%b/%Y:%H:%M:%S +0000"

log_fd = os.open(LOG_PATH, LOG_FLAGS, 0o644)


def reopen_log(signum=None, frame=None):
    """Point the log descriptor at LOG_PATH again, for use after log rotation."""
    new = os.open(LOG_PATH, LOG_FLAGS, 0o644)
    os.dup2(new, log_fd)
    os.close(new)


def access_log(line):
    try:
        os.write(log_fd, line.encode() + b"\n")
    except OSError:
        pass  # a full disk must not take the shop down with it


class Shop(BaseHTTPRequestHandler):
    server_version = "shop/1.0"

    def log_message(self, fmt, *args):
        now = time.strftime(STAMP, time.gmtime())
        access_log(f"{self.address_string()} - - [{now}] {fmt % args}")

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
        self.reply(200, {"shop": "open", "orders": len(list(ORDERS.glob("*.json")))})

    def do_POST(self):
        if self.path != "/orders":
            return self.reply(404, {"error": "Not found"})
        length = int(self.headers.get("Content-Length") or 0)
        order = self.rfile.read(min(length, 10_000)) or b"{}"
        order_id = f"{time.time_ns():x}"
        path = ORDERS / f"{order_id}.json"
        try:
            path.write_bytes(order)
        except OSError as err:
            path.unlink(missing_ok=True)
            print(f"ERROR could not save order {order_id}: {err}", file=sys.stderr)
            return self.reply(500, {"error": "Could not save your order"})
        self.reply(201, {"order": order_id})


def seed_orders():
    """A few orders from before, so the shop is not empty."""
    if any(ORDERS.iterdir()):
        return
    for number, product in enumerate(["Green tea 100 g", "Teapot, cast iron", "Gift box"], start=1):
        (ORDERS / f"{number:04d}.json").write_text(json.dumps({"product": product, "qty": 1}) + "\n")


if __name__ == "__main__":
    seed_orders()
    if os.environ.get("LAB_STAGE") == "1":
        import stage_lab  # first boot only; that file is a spoiler

        stage_lab.run(log_fd)
    signal.signal(signal.SIGHUP, reopen_log)
    server = ThreadingHTTPServer(("0.0.0.0", 8000), Shop)
    print("shop: listening on :8000", file=sys.stderr)
    server.serve_forever()
