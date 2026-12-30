const { test } = require('node:test');
const assert = require('node:assert/strict');
const { load, Store, setActiveStore, ts, fs, path, vm, root } = require('./support/arkts-sqlite.cjs');
const { VoiceViewModel } = load('features/voice/presentation/VoiceViewModel.ets');
const { VoiceLifecycle } = load('features/voice/VoiceLifecycle.ets');

class Clock {
  constructor() { this.next = 0; this.tasks = new Map(); }
  after(ms, callback) { const id = ++this.next; this.tasks.set(id, { ms, callback }); return id; }
  clear(id) { this.tasks.delete(id); }
  fire(ms) {
    const task = [...this.tasks.entries()].find(([, t]) => t.ms === ms);
    assert.ok(task, `Expected a ${ms}ms timer`);
    this.tasks.delete(task[0]); task[1].callback();
  }
}
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; }
function fixture(options = {}) {
  VoiceLifecycle.stop();
  const clock = new Clock();
  const calls = { auth: 0, create: 0, start: 0, finish: 0, cancel: 0, shutdown: 0 };
  let listener, id;
  const engine = {
    start(sessionId) { id = sessionId; ++calls.start; if (options.startError) throw new Error('start'); if (!options.noStart) listener.onStart(id); },
    finish() { ++calls.finish; if (options.finishError) throw new Error('finish'); },
    cancel() { ++calls.cancel; if (options.cancelError) throw new Error('cancel'); },
    shutdown() { ++calls.shutdown; }
  };
  const platform = {
    supported: () => options.supported !== false,
    unavailableReason: () => options.supported === false ? '此设备不支持系统语音识别，请使用文字输入。' : '',
    resultTimeout: () => options.resultTimeout || 8000,
    async authorize() { ++calls.auth; return options.permission ? options.permission.promise : options.granted !== false; },
    async create(value) { ++calls.create; listener = value; return options.creation ? options.creation.promise : engine; }
  };
  const model = new VoiceViewModel(platform, clock);
  return { model, clock, calls, engine,
    result: (text, final = true, sessionId = id) => listener.onResult(sessionId, text, final),
    complete: () => listener.onComplete(id), error: () => listener.onError(id, 1002200009) };
}

test('unsupported device and denied permission do not start microphone', async () => {
  const unsupported = fixture({ supported: false }); await unsupported.model.start();
  assert.equal(unsupported.calls.auth, 0); assert.match(unsupported.model.message, /不支持/);
  const denied = fixture({ granted: false }); await denied.model.start();
  assert.equal(denied.calls.create, 0); assert.equal(denied.model.active, false); assert.match(denied.model.message, /权限/);
});

test('hold release finishes once and returns a review signal without saving', async () => {
  const f = fixture(); await f.model.beginHold(); assert.equal(f.model.phase, 'listening');
  assert.equal(f.model.releaseHold(), true); assert.equal(f.model.phase, 'finishing');
  assert.equal(f.model.releaseHold(), false); assert.equal(f.calls.finish, 1);
  f.result('午饭18.50'); f.complete(); assert.equal(f.model.transcript, '午饭18.50');
});

test('release during permission cannot start recording after later approval', async () => {
  const permission = deferred(), f = fixture({ permission }); const start = f.model.beginHold();
  assert.equal(f.model.releaseHold(), true); permission.resolve(true); await start;
  assert.equal(f.calls.start, 0); assert.equal(f.model.active, false); assert.match(f.model.message, /授权/);
});

test('release during engine creation disposes the late engine and never captures', async () => {
  const creation = deferred(), f = fixture({ creation }); const start = f.model.beginHold();
  await new Promise(setImmediate); f.model.releaseHold(); creation.resolve(f.engine); await start;
  assert.equal(f.calls.start, 0); assert.equal(f.calls.shutdown, 1);
});

test('cancelled hold suppresses review and late results; next hold may start', async () => {
  const f = fixture(); await f.model.beginHold(); f.model.cancelHold();
  assert.equal(f.model.releaseHold(), false); f.result('迟到'); assert.equal(f.model.transcript, '');
  await f.model.beginHold(); assert.equal(f.calls.start, 2); f.model.cancelHold();
});

test('automatic recording limit still allows release to review instead of aborting transcription', async () => {
  const f = fixture(); await f.model.beginHold(); f.clock.fire(55000);
  assert.equal(f.model.phase, 'finishing'); assert.equal(f.model.releaseHold(), true); assert.equal(f.calls.cancel, 0);
  f.result('识别结果'); f.complete(); assert.equal(f.model.transcript, '识别结果');
});

test('completed automatic result remains intact when finger is finally released', async () => {
  const f = fixture(); await f.model.beginHold(); f.clock.fire(55000); f.result('午饭'); f.complete();
  assert.equal(f.model.releaseHold(), true); assert.equal(f.model.transcript, '午饭');
  await f.model.beginHold(); assert.equal(f.calls.start, 1);
});

test('permission and engine creation are fenced against repeated starts', async () => {
  const permission = deferred(), f = fixture({ permission });
  const first = f.model.start(); await f.model.start(); assert.equal(f.calls.auth, 1);
  permission.resolve(true); await first; await f.model.start();
  assert.equal(f.calls.start, 1); f.model.cancel(); assert.equal(f.clock.tasks.size, 0);
});

test('cancel during permission request ignores later approval', async () => {
  const permission = deferred(), f = fixture({ permission }); const pending = f.model.start();
  f.model.cancel(); permission.resolve(true); await pending;
  assert.equal(f.calls.create, 0); assert.equal(f.model.phase, 'idle');
});

test('late engine after page exit is shut down without recording', async () => {
  const creation = deferred(), f = fixture({ creation }); const pending = f.model.start();
  await new Promise(setImmediate); assert.equal(f.calls.create, 1); f.model.cancel(); creation.resolve(f.engine); await pending;
  assert.equal(f.calls.start, 0); assert.equal(f.calls.shutdown, 1); assert.equal(f.clock.tasks.size, 0);
});

test('preparation timeout rejects late engine and releases resources', async () => {
  const creation = deferred(), f = fixture({ creation }); const pending = f.model.start();
  await new Promise(setImmediate); assert.equal(f.calls.create, 1); f.clock.fire(15000); creation.resolve(f.engine); await pending;
  assert.match(f.model.message, /超时/); assert.equal(f.calls.start, 0); assert.equal(f.calls.shutdown, 1);
});

test('no onStart callback times out and native start errors release engine', async () => {
  const slow = fixture({ noStart: true }); await slow.model.start(); slow.clock.fire(15000);
  assert.equal(slow.calls.cancel, 1); assert.equal(slow.calls.shutdown, 1);
  const failed = fixture({ startError: true }); await failed.model.start();
  assert.equal(failed.model.active, false); assert.equal(failed.calls.shutdown, 1);
});

test('interim text is replaced, final clauses are accumulated and duplicate final ignored', async () => {
  const f = fixture(); await f.model.start();
  f.result('午', false); f.result('午饭十八块五', false); f.result('午饭十八块五'); f.result('午饭十八块五');
  f.result('打车', false); f.result('，打车二十元');
  assert.equal(f.model.transcript, '午饭十八块五，打车二十元'); f.complete();
  assert.equal(f.model.active, false); assert.equal(f.calls.shutdown, 1); assert.equal(f.clock.tasks.size, 0);
});

test('finish waits for final recognition and deadline frees mic on stalled completion', async () => {
  const f = fixture(); await f.model.start(); f.result('午饭', false);
  f.model.finish(); f.model.finish(); assert.equal(f.calls.finish, 1); assert.equal(f.model.phase, 'finishing');
  f.result('午饭十八块五'); f.clock.fire(8000);
  assert.equal(f.model.transcript, '午饭十八块五'); assert.equal(f.model.active, false);
  assert.equal(f.calls.shutdown, 1); f.result('过期结果'); assert.equal(f.model.transcript, '午饭十八块五');
});

test('maximum recording duration gracefully finishes and synchronous finish failure cancels', async () => {
  const f = fixture(); await f.model.start(); f.clock.fire(55000);
  assert.equal(f.calls.finish, 1); f.complete(); assert.equal(f.clock.tasks.size, 0);
  const broken = fixture({ finishError: true }); await broken.model.start(); broken.model.finish();
  assert.equal(broken.calls.cancel, 1); assert.equal(broken.calls.shutdown, 1); assert.equal(broken.model.active, false);
});

test('local CPU transcription uses a longer deadline and remains cancellable', async () => {
  const f = fixture({ resultTimeout: 125000 }); await f.model.start(); f.model.finish();
  assert.equal([...f.clock.tasks.values()].some(task => task.ms === 125000), true);
  assert.equal([...f.clock.tasks.values()].some(task => task.ms === 8000), false);
  f.model.cancel(); assert.equal(f.model.active, false); assert.equal(f.clock.tasks.size, 0); assert.equal(f.calls.shutdown, 1);
});

test('cancel clears only current voice text, ignores late callbacks, allows fresh session', async () => {
  const f = fixture({ cancelError: true }); await f.model.start(); f.result('未确认的语音');
  f.model.cancel(); f.result('迟到的结果'); f.complete();
  assert.equal(f.model.transcript, ''); assert.equal(f.calls.shutdown, 1);
  await f.model.start(); f.result('旧会话', true, 'old_id'); assert.equal(f.model.transcript, '');
  f.result('新会话'); f.complete(); assert.equal(f.model.transcript, '新会话');
});

test('background lifecycle stops capture and pending permission without auto restart', async () => {
  const f = fixture(); await f.model.start(); VoiceLifecycle.stop();
  assert.equal(f.calls.cancel, 1); assert.equal(f.model.active, false);
  const permission = deferred(), pending = fixture({ permission }); const start = pending.model.start();
  VoiceLifecycle.stop(); permission.resolve(true); await start; assert.equal(pending.calls.start, 0);
});

test('engine errors and empty completion recover without destroying recognized text', async () => {
  const f = fixture(); await f.model.start(); f.result('午饭十八块五'); f.error();
  assert.equal(f.model.transcript, '午饭十八块五'); assert.match(f.model.message, /1002200009/);
  await f.model.start(); assert.equal(f.calls.start, 1); f.model.discard(); await f.model.start(); f.complete();
  assert.match(f.model.message, /没有识别到/); assert.equal(f.model.active, false);
});

test('review and append preserve typed text and overflow keeps original input and transcript', async () => {
  const f = fixture(); await f.model.start(); f.result('午饭十八块五');
  assert.equal(f.model.appendTo('手动内容'), '手动内容'); f.complete();
  f.model.edit('午饭十九块五'); assert.equal(f.model.appendTo('手动内容'), '手动内容\n午饭十九块五');
  assert.equal(f.model.transcript, ''); f.model.edit('新语音');
  const typed = 'a'.repeat(2000); assert.equal(f.model.appendTo(typed), typed);
  assert.equal(f.model.transcript, '新语音'); assert.match(f.model.message, /超过/);
});

test('oversize recognition stops capture, bounds text and explicitly reports truncation', async () => {
  const f = fixture(); await f.model.start(); f.result('字'.repeat(2001));
  assert.equal(f.model.transcript.length, 2000); assert.equal(f.model.active, false);
  assert.match(f.model.message, /仅保留前/); assert.equal(f.calls.shutdown, 1);
});

test('voice text uses real assistant draft and SQLite confirmation path without automatic import', async () => {
  const { DatabaseConnection } = load('common/database/DatabaseConnection.ets');
  const { RdbAssistantRepository } = load('features/assistant/data/RdbAssistantRepository.ets');
  const { AssistantViewModel } = load('features/assistant/presentation/AssistantViewModel.ets');
  const store = new Store(); setActiveStore(store); const connection = new DatabaseConnection(); connection.configure({});
  await connection.run(async () => {});
  let parseCalls = 0;
  const parser = { async parse(text, referenceDate, batchId) { ++parseCalls; return { text, referenceDate, batchId, mode: 'test', warnings: [], entries: [
    { id: '1', accountType: 0, category: 'foods', amountText: '18.50', date: '2026-12-26', note: '语音合成测试', selected: true, issues: [] }
  ] }; } };
  const assistant = new AssistantViewModel(parser, new RdbAssistantRepository(connection)); await assistant.restore();
  const f = fixture(); await f.model.start(); f.result('午饭十八块五'); f.complete();
  assistant.text = f.model.appendTo(assistant.text); assert.equal(parseCalls, 0);
  await assistant.parse(); assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n, 0);
  await assistant.confirm(); await assistant.confirm();
  const row = store.db.prepare('SELECT amount_minor,time,source FROM accountTable').get();
  assert.equal(row.amount_minor, 1850); assert.equal(row.time, '2026-12-26'); assert.equal(row.source, 'assistant');
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n, 1); store.db.close();
});

test('native adapter configures offline Mandarin, explicit microphone mode and permission', async () => {
  const calls = {}, deviceInfo = { productModel: 'test-phone' }, native = { setListener: value => calls.listener = value, startListening: value => calls.start = value,
    finish: id => calls.finish = id, cancel: id => calls.cancel = id, shutdown: () => calls.shutdown = true };
  const exports = {}, filename = path.join(root, 'features/voice/data/HarmonyVoicePlatform.ets');
  const code = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  vm.runInNewContext(code, { exports, canIUse: capability => { calls.capability = capability; return true; },
    require: name => name.includes('MicrophoneAccess') ? { MicrophoneAccess: { configure() {} } } : name === '@kit.BasicServicesKit' ? { deviceInfo } : name === '@kit.AbilityKit' ? { abilityAccessCtrl: { GrantStatus: { PERMISSION_GRANTED: 0 },
      createAtManager: () => ({ requestPermissionsFromUser: async (context, permissions) => { calls.permissions = permissions; calls.context = context; return { authResults: [0] }; } }) } }
      : { speechRecognizer: { createEngine: async params => { calls.create = params; return native; } } } });
  const platform = new exports.HarmonyVoicePlatform(); exports.HarmonyVoicePlatform.configure({ marker: 1 });
  assert.equal(platform.supported(), true); assert.equal(await platform.authorize(), true);
  const events = [], engine = await platform.create({ onStart: id => events.push(id), onResult: (...args) => events.push(args), onComplete() {}, onError() {} });
  assert.equal(calls.capability, 'SystemCapability.AI.SpeechRecognizer'); assert.equal(calls.permissions[0], 'ohos.permission.MICROPHONE');
  assert.equal(calls.create.language, 'zh-CN'); assert.equal(calls.create.online, 1); assert.equal(calls.create.extraParams.recognizerMode, 'short');
  engine.start('voice_test'); assert.equal(calls.start.extraParams.recognitionMode, 0); assert.equal(calls.start.extraParams.maxAudioDuration, 55000);
  assert.equal(calls.start.audioInfo.sampleRate, 16000); assert.equal(calls.start.audioInfo.sampleBit, 16); assert.equal(calls.start.audioInfo.soundChannel, 1);
  calls.listener.onStart('voice_test', ''); calls.listener.onResult('voice_test', { result: '午饭', isFinal: true, isLast: true });
  assert.equal(events[0], 'voice_test'); assert.deepEqual(events[1], ['voice_test', '午饭', true]);
  engine.finish('voice_test'); engine.cancel('voice_test'); engine.shutdown(); assert.equal(calls.shutdown, true);
  deviceInfo.productModel = 'emulator ';
  assert.equal(platform.supported(), false); assert.match(platform.unavailableReason(), /模拟器/);
  const voice = new VoiceViewModel(platform, new Clock());
  await voice.start(); assert.equal(voice.active, false); assert.match(voice.message, /真机/);
  assert.equal(calls.start.sessionId, 'voice_test'); // Unsupported start did not touch native engine.
});
