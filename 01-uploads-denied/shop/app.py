"""Shop backend: serves and stores product photos in /srv/shop/data/uploads."""
import json
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

UPLOADS = Path("/srv/shop/data/uploads")
SAFE_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$")
TYPES = {".svg": "image/svg+xml", ".jpg": "image/jpeg", ".png": "image/png", ".txt": "text/plain"}
MAX_UPLOAD = 5_000_000


class Shop(BaseHTTPRequestHandler):
    server_version = "shop/1.0"

    def reply(self, code, body, ctype="application/json"):
        if isinstance(body, dict):
            body = json.dumps(body).encode() + b"\n"
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def photo_path(self):
        """The file a /uploads/NAME request refers to, or None."""
        if not self.path.startswith("/uploads/"):
            return None
        name = self.path.removeprefix("/uploads/")
        return UPLOADS / name if SAFE_NAME.match(name) else None

    def do_GET(self):
        if self.path == "/":
            return self.reply(200, {"shop": "open"})
        path = self.photo_path()
        if path is None:
            return self.reply(404, {"error": "Not found"})
        try:
            data = path.read_bytes()
        except FileNotFoundError:
            return self.reply(404, {"error": "Not found"})
        except OSError as err:
            print(f"ERROR could not read photo: {err}", file=sys.stderr)
            return self.reply(500, {"error": "Could not load photo"})
        self.reply(200, data, TYPES.get(path.suffix, "application/octet-stream"))

    def do_PUT(self):
        path = self.photo_path()
        if path is None:
            return self.reply(404, {"error": "Not found"})
        length = int(self.headers.get("Content-Length") or 0)
        if length > MAX_UPLOAD:
            return self.reply(413, {"error": "File too large"})
        data = self.rfile.read(length)
        try:
            path.write_bytes(data)
        except OSError as err:
            print(f"ERROR could not save upload: {err}", file=sys.stderr)
            return self.reply(500, {"error": "Upload failed"})
        self.reply(201, {"saved": path.name})


if __name__ == "__main__":
    print("shop: listening on :8000", file=sys.stderr)
    ThreadingHTTPServer(("0.0.0.0", 8000), Shop).serve_forever()
