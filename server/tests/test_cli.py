"""Exercise the documented python -m entry point with a local HTTP failure fixture."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from server.tests.test_app import start
from server.tests.test_analysis import facts


class InsufficientBalance(BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def do_POST(self):
        self.rfile.read(int(self.headers['Content-Length']))
        self.send_response(402)
        self.end_headers()


class CommandLineTests(unittest.TestCase):
    def test_analysis_errors_survive_actual_module_entrypoint(self):
        upstream = start(ThreadingHTTPServer(('127.0.0.1', 0), InsufficientBalance))
        with socket.socket() as listener:
            listener.bind(('127.0.0.1', 0))
            port = listener.getsockname()[1]
        env = dict(os.environ, DEEPSEEK_API_KEY='fixture-not-a-real-key', KNOWSURPLUS_TOKEN='',
                   DEEPSEEK_BASE_URL=f'http://127.0.0.1:{upstream.server_port}', DEEPSEEK_MODEL='deepseek-flash')
        process = subprocess.Popen([sys.executable, '-m', 'server.app', '--host', '127.0.0.1', '--port', str(port)],
                                   cwd=Path(__file__).resolve().parents[2], env=env,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        base = f'http://127.0.0.1:{port}'
        try:
            deadline = time.monotonic() + 10
            while True:
                try:
                    with urlopen(base + '/health', timeout=1) as response:
                        self.assertEqual(response.status, 200)
                    break
                except URLError:
                    if time.monotonic() > deadline or process.poll() is not None:
                        self.fail('CLI service did not start')
                    time.sleep(0.05)
            for route in ['/v1/ledger/parse', '/v1/analysis/plan', '/v1/analysis/explain']:
                with self.subTest(route=route):
                    body = dict(text='合成验收问题', referenceDate='2026-12-27', requestId='cli_acceptance_123')
                    if route.endswith('explain'): body['facts'] = facts()
                    request = Request(base + route, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
                    with self.assertRaises(HTTPError) as caught: urlopen(request, timeout=5)
                    self.assertEqual(caught.exception.code, 502)
                    self.assertEqual(json.load(caught.exception)['error']['message'], 'DeepSeek 余额不足')
            request = Request(base + '/v1/analysis/explain', data=json.dumps(dict(text='合成问题', referenceDate='2026-12-27',
                              requestId='cli_invalid_123', facts={})).encode(), headers={'Content-Type': 'application/json'})
            with self.assertRaises(HTTPError) as caught: urlopen(request, timeout=5)
            self.assertEqual(caught.exception.code, 400)
        finally:
            process.terminate()
            process.wait(timeout=5)
            upstream.shutdown()
            upstream.server_close()


if __name__ == '__main__': unittest.main()
