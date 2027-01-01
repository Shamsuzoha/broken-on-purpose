"""Quote API: answers every request with the greeting and a quote."""
import json
import os
import random
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

GREETING = os.environ.get("GREETING", "Hello")
QUOTES = [
    "Measure twice, cut once.",
    "A backup that was never restored is only a hope.",
    "If it hurts, do it more often.",
]


class Api(BaseHTTPRequestHandler):
    server_version = "quotes/1.0"

    def do_GET(self):
        body = json.dumps({"greeting": GREETING, "quote": random.choice(QUOTES)}).encode() + b"\n"
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    print("quotes: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Api).serve_forever()
