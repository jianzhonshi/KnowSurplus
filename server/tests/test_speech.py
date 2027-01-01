import array
import http.client
import json
from pathlib import Path
import tempfile
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from unittest.mock import patch, MagicMock
from types import SimpleNamespace
import importlib.util
from server.app import Config, ParseServer
from server.speech import LocalTranscriber, MAX_AUDIO_BYTES, validate_pcm
from server.errors import ServiceError
from server.tests.test_app import start


class FakeTranscriber:
    def __init__(self): self.received = []
    def status(self): return dict(provider='TEST-FIXTURE', configured=True, loaded=True)
    def transcribe(self, data):
        validate_pcm(data)
        self.received.append(data)
        return '午饭十八块五'


class SpeechTests(unittest.TestCase):
    def setUp(self):
        self.transcriber = FakeTranscriber()
        self.server = start(ParseServer(('127.0.0.1', 0), Config(service_token='voice-test-token'), self.transcriber))
        self.url = f'http://127.0.0.1:{self.server.server_port}'
    def tearDown(self):
        self.server.shutdown(); self.server.server_close()
    def post(self, data=b'\0' * 16000, token='voice-test-token', content_type='audio/pcm'):
        request = Request(self.url + '/v1/voice/transcribe', data=data,
                          headers={'Content-Type': content_type, 'Authorization': 'Bearer ' + token})
        try:
            with urlopen(request, timeout=5) as response: return response.status, json.load(response)
        except HTTPError as error: return error.code, json.load(error)
    def header_status(self, size=16000, token='voice-test-token', content_type='audio/pcm'):
        # Validate early rejection before sending a body. Closing an unread body can
        # otherwise race with urllib's sender and cause a Windows TCP reset.
        connection = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=5)
        try:
            connection.putrequest('POST', '/v1/voice/transcribe')
            connection.putheader('Content-Type', content_type)
            connection.putheader('Authorization', 'Bearer ' + token)
            connection.putheader('Content-Length', str(size))
            connection.endheaders()
            response = connection.getresponse()
            response.read()
            return response.status
        finally: connection.close()
    def test_binary_audio_and_local_label_do_not_need_deepseek_key(self):
        status, result = self.post()
        self.assertEqual(status, 200); self.assertEqual(result, dict(schemaVersion=1, mode='local', text='午饭十八块五'))
        self.assertEqual(self.transcriber.received, [b'\0' * 16000])
    def test_auth_and_content_type_are_checked_before_transcription(self):
        self.assertEqual(self.header_status(token='wrong'), 401)
        self.assertEqual(self.header_status(content_type='application/json'), 415)
        self.assertEqual(self.transcriber.received, [])
    def test_size_limits_and_even_pcm_frames(self):
        for size in [0, 15998, 16001, MAX_AUDIO_BYTES + 2]:
            self.assertEqual(self.header_status(size=size), 413)
        self.assertEqual(self.transcriber.received, [])
    def test_voice_busy_and_unavailable_errors_are_not_generic_500(self):
        for code in [429, 503]:
            with patch.object(self.transcriber, 'transcribe', side_effect=ServiceError(code, 'VOICE_TEST', '本地语音服务暂不可用')):
                self.assertEqual(self.post()[0], code)
        self.assertEqual(self.post()[0], 200)
    def test_health_reports_local_voice_state_without_paths(self):
        with urlopen(self.url + '/health') as response: result = json.load(response)
        self.assertEqual(result['speech']['provider'], 'TEST-FIXTURE')
        self.assertNotIn('path', result['speech']); self.assertFalse(result['configured'])
    def test_no_external_model_request_or_ledger_parse_during_transcription(self):
        with patch('server.app.model_json', side_effect=AssertionError('Must not call DeepSeek')):
            self.assertEqual(self.post()[0], 200)
    def test_pcm_validation_detects_silence_and_rejects_invalid_length(self):
        self.assertFalse(validate_pcm(b'\0' * 16000))
        self.assertTrue(validate_pcm(array.array('h', [500] * 8000).tobytes()))
        for value in [b'', b'1' * 16001]:
            with self.assertRaises(ServiceError): validate_pcm(value)
    def test_missing_model_and_concurrent_call_report_actionable_errors(self):
        with tempfile.TemporaryDirectory() as folder:
            transcriber = LocalTranscriber(Path(folder))
            self.assertFalse(transcriber.status()['configured'])
            with self.assertRaises(ServiceError) as caught: transcriber.transcribe(b'\0' * 16000)
            self.assertEqual(caught.exception.code, 'VOICE_NOT_CONFIGURED')
            transcriber.lock.acquire()
            try:
                with self.assertRaises(ServiceError) as caught: transcriber.transcribe(b'\0' * 16000)
                self.assertEqual(caught.exception.code, 'VOICE_BUSY')
            finally: transcriber.lock.release()

    def test_fast_decode_and_simplified_normalization_before_response(self):
        engine = LocalTranscriber()
        engine.model = MagicMock()
        engine.np = MagicMock()
        engine.converter = MagicMock()
        engine.model.transcribe.return_value = (iter([
            SimpleNamespace(text='午飯18.5元，今天打車20元', no_speech_prob=0.1, avg_logprob=-0.2)]), None)
        engine.converter.convert.return_value = '午饭18.5元，今天打车20元'
        result = engine.transcribe(array.array('h', [500] * 8000).tobytes())
        self.assertEqual(result, '午饭18.5元，今天打车20元')
        engine.converter.convert.assert_called_once_with('午飯18.5元，今天打車20元')
        options = engine.model.transcribe.call_args.kwargs
        self.assertEqual(options['beam_size'], 1)
        self.assertEqual(options['temperature'], 0)
        self.assertTrue(options['without_timestamps'])
        self.assertEqual(options['language'], 'zh')

    @unittest.skipUnless(importlib.util.find_spec('opencc'), 'voice optional dependency not installed')
    def test_real_converter_preserves_numbers_and_simplifies_chinese(self):
        from opencc import OpenCC
        text = '昨天午飯18.5元，今天打車20元，買了兩杯奶茶。'
        self.assertEqual(OpenCC('t2s').convert(text), '昨天午饭18.5元，今天打车20元，买了两杯奶茶。')

    def test_warmup_initializes_kernels_and_never_returns_fake_text(self):
        engine = LocalTranscriber()
        engine.model = MagicMock()
        engine.np = MagicMock()
        engine.converter = MagicMock()
        engine.model.transcribe.return_value = (iter([SimpleNamespace(text='unused')]), None)
        self.assertIsNone(engine.warmup())
        self.assertFalse(engine.warming)
        self.assertEqual(engine.model.transcribe.call_args.kwargs['max_new_tokens'], 1)
        engine.converter.convert.assert_not_called()

    def test_warmup_failure_resets_state_and_requests_report_loading(self):
        engine = LocalTranscriber()
        with patch.object(engine, '_prepare', side_effect=RuntimeError('test')):
            with self.assertRaises(RuntimeError): engine.warmup()
        self.assertFalse(engine.warming)
        engine.warming = True; engine.lock.acquire()
        try:
            with self.assertRaises(ServiceError) as caught: engine.transcribe(b'\0' * 16000)
            self.assertEqual(caught.exception.code, 'VOICE_WARMING')
        finally: engine.lock.release()


if __name__ == '__main__': unittest.main()
