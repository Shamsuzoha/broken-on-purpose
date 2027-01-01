"""Shop frontend. With FORCE_HTTPS=1 it sends every plain-HTTP visitor to HTTPS."""
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FORCE_HTTPS = os.environ.get("FORCE_HTTPS") == "1"
PAGE = b"<!doctype html>\n<title>Shop</title>\n<h1>The shop is open</h1>\n"


class Shop(BaseHTTPRequestHandler):
    server_version = "shop/1.0"

    def respond(self, with_body):
        # The app sits behind a reverse proxy, so the scheme the visitor used
        # is whatever the proxy reports in X-Forwarded-Proto.
        scheme = self.headers.get("X-Forwarded-Proto", "http")
        if FORCE_HTTPS and scheme != "https":
            host = self.headers.get("Host", "localhost")
            self.send_response(301)
            self.send_header("Location", f"https://{host}{self.path}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(PAGE)))
        self.end_headers()
        if with_body:
            self.wfile.write(PAGE)

    def do_GET(self):
        self.respond(with_body=True)

    def do_HEAD(self):
        self.respond(with_body=False)


if __name__ == "__main__":
    print(f"shop: listening on :8000, force HTTPS {'on' if FORCE_HTTPS else 'off'}", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Shop).serve_forever()
