"""Receiver for poster/sld_poster.js: serves this folder and stores the exported SVG and PNG in it."""
import base64, http.server, os
OUT = os.path.dirname(os.path.abspath(__file__))
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k): super().__init__(*a, directory=OUT, **k)
    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "http://localhost:8034"); self.send_header("Cache-Control", "no-store"); super().end_headers()
    def do_POST(self):
        name = os.path.basename(self.path); data = self.rfile.read(int(self.headers["Content-Length"]))
        if not name.endswith((".png", ".svg")): return self.send_error(400)
        if name.endswith(".png"): data = base64.b64decode(data.split(b",", 1)[-1])
        open(os.path.join(OUT, name), "wb").write(data)
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
