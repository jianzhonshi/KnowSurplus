"""One-process-tree HTTP integration test; never calls a real model."""
from pathlib import Path
import subprocess
import sys
from http.server import ThreadingHTTPServer
from server.app import Config, ParseServer
from server.tests.test_app import FakeModel, start

def main():
    upstream = start(ThreadingHTTPServer(('127.0.0.1', 8766), FakeModel))
    service = start(ParseServer(('127.0.0.1', 8765), Config(api_key='fixture-not-a-real-key', base_url='http://127.0.0.1:8766')))
    try:
        result = subprocess.run(['node', 'tests/assistant-http-smoke.cjs'], cwd=Path(__file__).resolve().parents[2], timeout=20)
        return result.returncode
    finally:
        for server in [service, upstream]:
            server.shutdown()
            server.server_close()

if __name__ == '__main__':
    sys.exit(main())
