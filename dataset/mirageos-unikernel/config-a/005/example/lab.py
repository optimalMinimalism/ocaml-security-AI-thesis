#!/usr/bin/env python3
"""Per percorso: prima risposta 503, poi 200. Solo libreria standard."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Lock
import time

counts = {}
lock = Lock()

class Handler(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.0'

    def do_POST(self):
        self.rfile.read(int(self.headers.get('Content-Length', '0')))
        with lock:
            counts[self.path] = counts.get(self.path, 0) + 1
            attempt = counts[self.path]
        if self.path.startswith('/slow'):
            time.sleep(2)
        status = 503 if attempt == 1 else 200
        body = f'{self.path}: attempt={attempt}, status={status}\n'.encode()
        self.send_response(status)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

ThreadingHTTPServer(('0.0.0.0', 9000), Handler).serve_forever()
