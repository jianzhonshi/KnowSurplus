import json
import http.client
import sys
import threading
import unittest
from datetime import date, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from unittest.mock import patch
import re

from server.app import Config, ParseServer, ServiceError, amount_text, canonical_date, sanitize_result, parse_with_deepseek

SAMPLE = '昨天午饭十八块五，今天打车二十元'


class FakeModel(BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        self.server.received = request
        reference = re.search(r'参考日期为(\d{4}-\d{2}-\d{2})', request['messages'][0]['content'])[1]
        text = request['messages'][1]['content']
        entries = []
        if text == SAMPLE:
            entries = [dict(accountType=0,category='foods',amountText='18.50',date=(date.fromisoformat(reference)-timedelta(days=1)).isoformat(),note='午饭'),
                       dict(accountType=0,category='travel',amountText='20.00',date=reference,note='打车')]
        content = json.dumps({'entries': entries, 'warnings': []}, ensure_ascii=False) if text != 'bad json' else 'not json'
        data = json.dumps({'choices':[{'finish_reason':'stop','message':{'content':content}}]}).encode()
        self.send_response(200); self.send_header('Content-Length',str(len(data))); self.end_headers(); self.wfile.write(data)


def start(server):
    thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start();return server


class ServiceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.upstream=start(ThreadingHTTPServer(('127.0.0.1',0),FakeModel))
        cls.config=Config(api_key='fixture-not-a-real-key',base_url=f'http://127.0.0.1:{cls.upstream.server_port}',service_token='test-service-token')
        cls.service=start(ParseServer(('127.0.0.1',0),cls.config))
    @classmethod
    def tearDownClass(cls):
        for server in [cls.service,cls.upstream]:server.shutdown();server.server_close()
    def post(self,payload,token='test-service-token',raw=False):
        data=payload if raw else json.dumps(payload).encode()
        req=Request(f'http://127.0.0.1:{self.service.server_port}/v1/ledger/parse',data=data,
                    headers={'Content-Type':'application/json','Authorization':'Bearer '+token})
        try:
            with urlopen(req,timeout=5) as response:return response.status,json.load(response)
        except HTTPError as error:return error.code,json.load(error)
    def request(self,text=SAMPLE):return dict(text=text,referenceDate='2026-12-27',requestId='test_batch_123')
    def test_http_model_protocol_and_relative_dates(self):
        status,result=self.post(self.request())
        self.assertEqual(status,200);self.assertEqual(result['mode'],'test')
        self.assertEqual([x['date'] for x in result['entries']],['2026-12-26','2026-12-27'])
        self.assertEqual([x['amountText'] for x in result['entries']],['18.50','20.00'])
        self.assertEqual(self.upstream.received['model'],'deepseek-flash')
        self.assertEqual(self.upstream.received['thinking'],{'type':'disabled'})
        self.assertEqual(self.upstream.received['response_format'],{'type':'json_object'})
        self.assertEqual(len(self.upstream.received['messages']),2)
    def test_auth_and_input_validation(self):
        # Verify authentication from headers before sending a body. On Windows,
        # sending an unread body concurrently with early close can race with TCP reset.
        connection=http.client.HTTPConnection('127.0.0.1',self.service.server_port,timeout=5)
        try:
            connection.putrequest('POST','/v1/ledger/parse')
            connection.putheader('Content-Type','application/json')
            connection.putheader('Authorization','Bearer wrong')
            connection.putheader('Content-Length','2')
            connection.endheaders()
            response=connection.getresponse();response.read();self.assertEqual(response.status,401)
        finally:connection.close()
        for patch_value in [{'text':''},{'text':'a'*2001},{'referenceDate':'2026-02-29'},{'requestId':'bad'}]:
            self.assertEqual(self.post({**self.request(),**patch_value})[0],400)
        self.assertEqual(self.post(b'{',raw=True)[0],400)
    def test_invalid_model_output(self):
        self.assertEqual(self.post(self.request('bad json'))[0],502)
    def test_no_model_credentials(self):
        with self.assertRaises(ServiceError) as error:parse_with_deepseek(Config(),SAMPLE,'2026-12-27','batch_123')
        self.assertEqual(error.exception.status,503)
    def test_amounts_dates_and_missing_fields(self):
        for value in ['0','-1','1.005','1e2','10000000',18.5,True]:self.assertEqual(amount_text(value),'')
        self.assertEqual(amount_text('0.29'),'0.29');self.assertEqual(canonical_date('2024-02-29'),'2024-02-29')
        result=sanitize_result({'entries':[{'accountType':True,'category':'unknown','amountText':'about20','date':'tomorrow'}]},'batch_123','deepseek')
        self.assertEqual(len(result['entries'][0]['issues']),4)
        self.assertEqual(result['entries'][0]['amountText'],'')
    def test_invalid_structure_and_limits(self):
        for result in [None,{}, {'entries':[{}]*21},{'entries':['bad']}]:
            with self.assertRaises(ServiceError):sanitize_result(result,'batch_123','deepseek')
    def test_timeout_and_blank_json(self):
        with patch('server.app.urlopen',side_effect=TimeoutError()):
            with self.assertRaises(ServiceError) as error:parse_with_deepseek(self.config,SAMPLE,'2026-12-27','batch_123')
            self.assertEqual(error.exception.status,504)
    def test_endpoint_validation(self):
        for endpoint in ['http://example.com','https://secret@example.com','file:///tmp/test']:
            with self.assertRaises(ValueError):Config(base_url=endpoint).validate()


if __name__=='__main__':
    if '--serve-fixture' in sys.argv:
        upstream=start(ThreadingHTTPServer(('127.0.0.1',8766),FakeModel))
        service=ParseServer(('127.0.0.1',8765),Config(api_key='fixture-not-a-real-key',base_url='http://127.0.0.1:8766'))
        print('INTEGRATION FIXTURE ONLY: no real model. Input: '+SAMPLE,flush=True)
        try:service.serve_forever()
        except KeyboardInterrupt:pass
        finally:service.server_close();upstream.shutdown();upstream.server_close()
    else:unittest.main()
