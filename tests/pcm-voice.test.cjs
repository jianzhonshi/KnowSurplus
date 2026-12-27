const { test } = require('node:test');
const assert = require('node:assert/strict');
const { fs, path, vm, ts, root } = require('./support/arkts-sqlite.cjs');
// Native-independent engine, real binary buffers shared with its adapters.
const filename = path.join(root, 'features/voice/domain/PcmVoiceEngine.ets'), exportsObject = {};
vm.runInNewContext(ts.transpileModule(fs.readFileSync(filename, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText,
  { exports: exportsObject, Uint8Array, DataView, ArrayBuffer, Math, Promise, Error });
const { PcmVoiceEngine } = exportsObject;
const tick = () => new Promise(setImmediate);
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { resolve, reject, promise }; }
function fixture(options = {}) {
  const events = [], counts = { start: 0, stop: 0, release: 0, upload: 0, cancel: 0 }; let callback, payload;
  const recorder = { async start(onData) { callback = onData; ++counts.start; if (options.start) await options.start.promise; },
    async stop() { ++counts.stop; }, async release() { ++counts.release; } };
  const transcriber = { async transcribe(data) { ++counts.upload; payload = data; if (options.result) return options.result.promise; return '午饭十八块五'; }, cancel() { ++counts.cancel; } };
  const listener = { onStart: id => events.push(['start', id]), onResult: (id, text) => events.push(['result', text]),
    onComplete: id => events.push(['complete', id]), onError: (id, code, message) => events.push(['error', message]),
    onProgress: (id, seconds, level) => events.push(['progress', seconds, level]) };
  const engine = new PcmVoiceEngine(recorder, transcriber, listener);
  return { engine, events, counts, data: data => callback(data), get payload() { return payload; } };
}
test('PCM frames are copied, progress measured, microphone released before one explicit upload', async () => {
  const f = fixture(); f.engine.start('1'); await tick();
  const chunk = new Int16Array(8000).fill(16384); f.data(chunk.buffer); chunk.fill(0);
  assert.ok(f.events.some(event => event[0] === 'progress' && event[1] === 0.5 && event[2] === 50));
  assert.equal(f.counts.upload, 0); f.engine.finish('1'); f.engine.finish('1'); await tick();
  assert.equal(new Int16Array(f.payload)[0], 16384); assert.equal(f.counts.release, 1); assert.equal(f.counts.upload, 1);
  assert.ok(f.events.some(event => event[0] === 'result')); f.engine.shutdown(); await tick(); assert.equal(f.counts.release, 1);
});
test('cancelled recording releases mic and never uploads audio', async () => {
  const f = fixture(); f.engine.start('1'); await tick(); f.data(new ArrayBuffer(32000)); f.engine.cancel('1'); f.engine.shutdown(); await tick();
  assert.equal(f.counts.release, 1); assert.equal(f.counts.upload, 0); assert.equal(f.counts.cancel, 1);
});
test('cancel while native start is pending releases only after start settles, never reports ready', async () => {
  const start = deferred(), f = fixture({ start }); f.engine.start('1'); f.engine.cancel('1'); assert.equal(f.counts.release, 0);
  start.resolve(); await tick(); assert.equal(f.counts.release, 1); assert.equal(f.counts.upload, 0); assert.equal(f.events.length, 0);
});
test('cancel during transcription aborts and ignores late recognition result', async () => {
  const result = deferred(), f = fixture({ result }); f.engine.start('1'); await tick(); f.data(new ArrayBuffer(32000));
  f.engine.finish('1'); await tick(); assert.equal(f.counts.upload, 1); assert.equal(f.counts.release, 1);
  f.engine.cancel('1'); result.resolve('迟到的识别结果'); await tick(); assert.equal(f.events.some(event => event[0] === 'result'), false);
});
test('short or absent capture reports a microphone hint and never uploads', async () => {
  const f = fixture(); f.engine.start('1'); await tick(); f.data(new ArrayBuffer(100)); f.engine.finish('1'); await tick();
  assert.match(f.events.find(event => event[0] === 'error')[1], /麦克风/); assert.equal(f.counts.upload, 0); assert.equal(f.counts.release, 1);
});
test('recording byte budget is bounded to 55 seconds and odd frames are ignored', async () => {
  const f = fixture(); f.engine.start('1'); await tick(); f.data(new ArrayBuffer(3)); f.data(new ArrayBuffer(1760000)); f.data(new ArrayBuffer(32000));
  f.engine.finish('1'); await tick(); assert.equal(f.payload.byteLength, 1760000);
});
test('service error stays actionable, releases microphone and does not invent text', async () => {
  const result = deferred(), f = fixture({ result }); f.engine.start('1'); await tick(); f.data(new ArrayBuffer(32000)); f.engine.finish('1'); await tick();
  result.reject(new Error('本地语音模型尚未下载')); await tick();
  assert.match(f.events.find(event => event[0] === 'error')[1], /模型尚未下载/); assert.equal(f.counts.release, 1); assert.equal(f.events.some(event => event[0] === 'result'), false);
});
