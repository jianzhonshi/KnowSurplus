const { test } = require('node:test');
const assert = require('node:assert/strict');
const { fs, path, vm, ts, root, load } = require('./support/arkts-sqlite.cjs');
const { AssistantValidation } = load('features/assistant/domain/AssistantValidation.ets');
function compile(relative, mocks, globals = {}) {
  const filename = path.join(root, relative), exports = {};
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(filename, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText,
    { exports, Uint8Array, ArrayBuffer, DataView, Math, Promise, Error, ...globals, require: name => {
      if (name in mocks) return mocks[name]; throw new Error('Missing mock: ' + name);
    } });
  return exports;
}
test('Audio Kit adapter records on emulator, loads current settings, then releases mic before upload', async () => {
  const events = [], { PcmVoiceEngine } = compile('features/voice/domain/PcmVoiceEngine.ets', {});
  let audioOptions, onData, settingReads = 0;
  const capturer = { state: 1, on(type, callback) { onData = callback; }, off() {},
    async start() { this.state = 2; events.push('record'); }, async stop() { this.state = 3; events.push('stop'); },
    async release() { events.push('release'); } };
  const audio = { AudioSamplingRate: { SAMPLE_RATE_16000: 16000 }, AudioChannel: { CHANNEL_1: 1 },
    AudioSampleFormat: { SAMPLE_FORMAT_S16LE: 1 }, AudioEncodingType: { ENCODING_TYPE_RAW: 0 },
    SourceType: { SOURCE_TYPE_MIC: 0 }, AudioState: { STATE_RUNNING: 2 }, async createAudioCapturer(value) { audioOptions = value; return capturer; } };
  class Gateway { constructor(connection) { assert.equal(connection.serverUrl, 'http://127.0.0.1:8765'); }
    async transcribe(pcm) { assert.equal(pcm.byteLength, 16000); events.push('upload'); return '午饭18.5'; } cancel() {} }
  const { AudioVoicePlatform } = compile('features/voice/data/AudioVoicePlatform.ets', {
    '@kit.AudioKit': { audio }, '../domain/PcmVoiceEngine': { PcmVoiceEngine },
    './MicrophoneAccess': { MicrophoneAccess: { async authorize() { events.push('permission'); return true; } } }, './LocalVoiceGateway': { LocalVoiceGateway: Gateway }
  }, { canIUse: capability => capability === 'SystemCapability.Multimedia.Audio.Capturer' });
  const platform = new AudioVoicePlatform({ async loadConnection() { ++settingReads; return { serverUrl: 'http://127.0.0.1:8765', accessToken: '' }; } });
  assert.equal(platform.supported(), true); assert.equal(platform.resultTimeout(), 125000); assert.equal(await platform.authorize(), true);
  const engine = await platform.create({ onStart() {}, onResult: (_, text) => events.push(text), onComplete() {}, onError: (_, __, message) => assert.fail(message) });
  engine.start('audio_test'); await new Promise(setImmediate); onData(new ArrayBuffer(16000)); engine.finish('audio_test'); await new Promise(setImmediate);
  assert.equal(audioOptions.streamInfo.samplingRate, 16000); assert.equal(audioOptions.streamInfo.channels, 1);
  assert.equal(settingReads, 1); assert.ok(events.indexOf('release') < events.indexOf('upload')); assert.ok(events.includes('午饭18.5'));
});

function gatewayFixture(reply) {
  let destroyed = 0, options, url, requests = 0;
  const network = { http: { RequestMethod: { POST: 'POST' }, HttpDataType: { STRING: 1 }, createHttp: () => ({
    async request(value, params) { ++requests; url = value; options = params; return typeof reply === 'function' ? reply() : reply; }, destroy() { ++destroyed; }
  }) } };
  const { LocalVoiceGateway } = compile('features/voice/data/LocalVoiceGateway.ets', { '@kit.NetworkKit': network,
    '../../assistant/domain/AssistantValidation': { AssistantValidation } });
  return { gateway: new LocalVoiceGateway({ serverUrl: 'http://127.0.0.1:8765', accessToken: 'fixture-token' }),
    get destroyed() { return destroyed; }, get options() { return options; }, get url() { return url; }, get requests() { return requests; } };
}
test('local gateway sends raw binary, service token and bounded timeout; validates local result', async () => {
  const f = gatewayFixture({ responseCode: 200, result: JSON.stringify({ schemaVersion: 1, mode: 'local', text: '午饭18.5' }) });
  const pcm = new ArrayBuffer(16000); assert.equal(await f.gateway.transcribe(pcm), '午饭18.5');
  assert.equal(f.options.extraData, pcm); assert.equal(f.options.header['Content-Type'], 'audio/pcm');
  assert.equal(f.options.header.Authorization, 'Bearer fixture-token'); assert.equal(f.options.readTimeout, 120000);
  assert.equal(f.url, 'http://127.0.0.1:8765/v1/voice/transcribe'); assert.equal(f.destroyed, 1);
});
test('local gateway rejects malformed responses and preserves actionable service errors', async () => {
  for (const body of [{ schemaVersion: 2, mode: 'local', text: '' }, { schemaVersion: 1, mode: 'test', text: '假结果' }, { schemaVersion: 1, mode: 'local', text: '字'.repeat(2001) }]) {
    const f = gatewayFixture({ responseCode: 200, result: JSON.stringify(body) }); await assert.rejects(f.gateway.transcribe(new ArrayBuffer(16000))); assert.equal(f.destroyed, 1);
  }
  const f = gatewayFixture({ responseCode: 503, result: JSON.stringify({ error: { message: '本地语音模型尚未下载' } }) });
  await assert.rejects(f.gateway.transcribe(new ArrayBuffer(16000)), /模型尚未下载/); assert.equal(f.destroyed, 1);
});
test('cancelled gateway destroys once and ignores a late successful response', async () => {
  let resolve; const reply = new Promise(value => resolve = value), f = gatewayFixture(() => reply);
  const pending = f.gateway.transcribe(new ArrayBuffer(16000)); f.gateway.cancel();
  resolve({ responseCode: 200, result: JSON.stringify({ schemaVersion: 1, mode: 'local', text: '迟到' }) });
  await assert.rejects(pending, /取消/); assert.equal(f.destroyed, 1);
  await assert.rejects(f.gateway.transcribe(new ArrayBuffer(16000)), /取消/); assert.equal(f.requests, 1);
});

test('unreachable voice service explains startup and reverse-port requirements', async () => {
  const f = gatewayFixture(() => { throw new Error('network error'); });
  await assert.rejects(f.gateway.transcribe(new ArrayBuffer(16000)), /start_voice.ps1.*HDC/);
  assert.equal(f.destroyed, 1);
});
