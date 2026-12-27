"""Cross-language HTTP analysis smoke test. --live sends ONLY synthetic data to the configured model."""
from pathlib import Path
import argparse
import json
import os
import subprocess
import sys
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from server.app import Config,ParseServer,load_env
from server.tests.test_app import start
from server.tests.test_analysis import plan

class FakeAnalysisModel(BaseHTTPRequestHandler):
    def log_message(self,*_):pass
    def do_POST(self):
        body=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        assert 'LOCAL_ONLY_NOTE' not in json.dumps(body)
        system=body['messages'][0]['content']
        result=plan() if '查询规划器' in system else dict(observations=['summary','top_expense'],suggestions=['review_top'])
        data=json.dumps(dict(choices=[dict(finish_reason='stop',message=dict(content=json.dumps(result,ensure_ascii=False)))])).encode()
        self.send_response(200);self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--live',action='store_true');args=parser.parse_args()
    upstream=None
    if args.live:
        load_env(Path(__file__).resolve().parents[1]/'.env');config=Config.from_env()
        if not config.api_key:parser.error('DEEPSEEK_API_KEY must be configured locally')
    else:
        upstream=start(ThreadingHTTPServer(('127.0.0.1',0),FakeAnalysisModel))
        config=Config(api_key='fixture-not-a-real-key',base_url=f'http://127.0.0.1:{upstream.server_port}')
    service=start(ParseServer(('127.0.0.1',0),config))
    client_env={key:value for key,value in os.environ.items() if key not in ('DEEPSEEK_API_KEY','KNOWSURPLUS_TOKEN')}
    env={**client_env,'KNOWSURPLUS_SMOKE_URL':f'http://127.0.0.1:{service.server_port}',
         'KNOWSURPLUS_SMOKE_TOKEN':config.service_token,'KNOWSURPLUS_SMOKE_LIVE':'1' if args.live else '0'}
    try:
        return subprocess.run(['node','tests/analysis-http-smoke.cjs'],cwd=Path(__file__).resolve().parents[2],env=env,timeout=140).returncode
    finally:
        for server in [service,upstream]:
            if server:server.shutdown();server.server_close()

if __name__=='__main__':sys.exit(main())
