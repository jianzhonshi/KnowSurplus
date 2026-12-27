// Explicit real local ASR acceptance: node tests/voice-http-smoke.cjs <16kHz mono S16LE PCM>
// Use your own or synthetic speech fixture; does not invoke DeepSeek or write ledger data.
const assert = require('node:assert/strict');
const { fs, path, vm, ts, root, load } = require('./support/arkts-sqlite.cjs');
const { AssistantValidation } = load('features/assistant/domain/AssistantValidation.ets');
const network = { http: { RequestMethod: { POST: 'POST' }, HttpDataType: { STRING: 1 }, createHttp: () => {
  const abort = new AbortController();
  return { async request(url, options) {
    const response = await fetch(url, { method: options.method, headers: options.header,
      body: Buffer.from(options.extraData), signal: abort.signal });
    return { responseCode: response.status, result: await response.text() };
  }, destroy() { abort.abort(); } };
} } };
const exportsObject = {};
const source = fs.readFileSync(path.join(root, 'features/voice/data/LocalVoiceGateway.ets'), 'utf8');
vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText,
  { exports: exportsObject, require: name => name === '@kit.NetworkKit' ? network : { AssistantValidation } });
(async () => {
  if (!process.argv[2]) throw new Error('Supply a 16kHz mono S16LE PCM speech fixture path.');
  const bytes = fs.readFileSync(process.argv[2]);
  const gateway = new exportsObject.LocalVoiceGateway({ serverUrl: process.env.KNOWSURPLUS_SMOKE_URL || 'http://127.0.0.1:8765', accessToken: process.env.KNOWSURPLUS_SMOKE_TOKEN || '' });
  const started = Date.now();
  const text = await gateway.transcribe(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
  assert.ok(text.length > 0 && text.length <= 2000);
  console.log(JSON.stringify({ provider: 'real-local-ASR', audioSeconds: bytes.length / 32000, elapsedMs: Date.now() - started, text }));
})().catch(error => { console.error(error.message); process.exitCode = 1; });
