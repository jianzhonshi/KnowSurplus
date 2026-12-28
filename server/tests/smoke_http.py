"""HTTP integration test. --live explicitly calls DeepSeek using synthetic data only."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
from http.server import ThreadingHTTPServer
from server.app import Config, ParseServer, load_env
from server.tests.test_app import FakeModel, start

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--live', action='store_true')
    parser.add_argument('--pcm', help='Optional synthetic 16kHz mono S16LE fixture, transcribed before parsing')
    args = parser.parse_args()
    if args.pcm and not args.live: parser.error('--pcm requires --live')
    upstream = None
    if args.live:
        load_env(Path(__file__).resolve().parents[1] / '.env')
        config = Config.from_env()
        if not config.api_key: parser.error('Configure DEEPSEEK_API_KEY locally first')
    else:
        upstream = start(ThreadingHTTPServer(('127.0.0.1', 0), FakeModel))
        config = Config(api_key='fixture-not-a-real-key', base_url=f'http://127.0.0.1:{upstream.server_port}')
    service = start(ParseServer(('127.0.0.1', 0), config))
    env = {key: value for key, value in os.environ.items() if key not in ('DEEPSEEK_API_KEY', 'KNOWSURPLUS_TOKEN')}
    env.update(KNOWSURPLUS_SMOKE_URL=f'http://127.0.0.1:{service.server_port}',
               KNOWSURPLUS_SMOKE_TOKEN=config.service_token, KNOWSURPLUS_SMOKE_LIVE='1' if args.live else '0',
               KNOWSURPLUS_SMOKE_PCM=str(Path(args.pcm).resolve()) if args.pcm else '')
    try:
        result = subprocess.run(['node', 'tests/assistant-http-smoke.cjs'], cwd=Path(__file__).resolve().parents[2], env=env, timeout=180 if args.live else 20)
        return result.returncode
    finally:
        for server in [service, upstream]:
            if server:
                server.shutdown()
                server.server_close()

if __name__ == '__main__':
    sys.exit(main())
