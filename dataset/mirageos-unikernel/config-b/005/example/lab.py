#!/usr/bin/env python3
"""Each distinct request body receives 503 once, then 200. No dependencies."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Lock
import argparse
import time

counts = {}
lock = Lock()

class Lab(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', '0')))
        with lock:
            counts[body] = counts.get(body, 0) + 1
            attempt = counts[body]
        # Gives the demonstration time to observe an in-flight cancellation.
        time.sleep(2)
        code = 503 if attempt == 1 else 200
        payload = ('attempt=%d status=%d\n' % (attempt, code)).encode()
        self.send_response(code)
        self.send_header('Content-Length', str(len(payload)))
        self.send_header('Content-Type', 'text/plain')
        self.end_headers()
        self.wfile.write(payload)

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--port', type=int, default=9000)
    args = parser.parse_args()
    ThreadingHTTPServer(('0.0.0.0', args.port), Lab).serve_forever()
