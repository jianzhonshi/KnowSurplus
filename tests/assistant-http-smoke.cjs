// Default uses a labelled fixture; --live explicitly enables synthetic real-model acceptance.
const assert=require('node:assert/strict');
const {fs,path,vm,ts,root,load,Store,DatabaseSchema,database}=require('./support/arkts-sqlite.cjs');
const {AssistantValidation}=load('features/assistant/domain/AssistantValidation.ets');
const {RdbAssistantRepository}=load('features/assistant/data/RdbAssistantRepository.ets');
const exportsObject={};
const network={http:{RequestMethod:{POST:'POST'},HttpDataType:{STRING:1},createHttp:()=>({
  request:async(url,options)=>{
    const body=typeof options.extraData==='string'?options.extraData:Buffer.from(options.extraData);
    const response=await fetch(url,{method:options.method,headers:options.header,body,signal:AbortSignal.timeout(process.env.KNOWSURPLUS_SMOKE_LIVE==='1'?120000:8000)});
    return {responseCode:response.status,result:await response.text()};
  },destroy(){}
})}};
const source=fs.readFileSync(path.join(root,'features/assistant/data/DeepSeekGateway.ets'),'utf8');
vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
  {exports:exportsObject,require:name=>name==='@kit.NetworkKit'?network:{AssistantValidation}});
(async()=>{
  const gateway=new exportsObject.DeepSeekGateway();
  const connection={serverUrl:process.env.KNOWSURPLUS_SMOKE_URL||'http://127.0.0.1:8765',accessToken:process.env.KNOWSURPLUS_SMOKE_TOKEN||''};
  let text='昨天午饭十八块五，今天打车二十元';
  if(process.env.KNOWSURPLUS_SMOKE_PCM){
    const voiceExports={};const voiceSource=fs.readFileSync(path.join(root,'features/voice/data/LocalVoiceGateway.ets'),'utf8');
    vm.runInNewContext(ts.transpileModule(voiceSource,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
      {exports:voiceExports,require:name=>name==='@kit.NetworkKit'?network:{AssistantValidation}});
    const bytes=fs.readFileSync(process.env.KNOWSURPLUS_SMOKE_PCM);
    text=await new voiceExports.LocalVoiceGateway(connection).transcribe(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength));
    assert.ok(/午[饭飯]|午餐/.test(text));assert.ok(/打[车車]/.test(text));
  }
  const session=await gateway.parse(text,'2026-12-27','http_smoke_batch_123',connection);
  assert.equal(session.mode,process.env.KNOWSURPLUS_SMOKE_LIVE==='1'?'deepseek':'test');
  assert.equal(session.entries.length,2);assert.equal(session.entries[0].date,'2026-12-26');
  assert.equal(session.entries[1].date,'2026-12-27');
  assert.equal(session.entries[0].amountText,'18.50');assert.equal(session.entries[1].amountText,'20.00');
  assert.equal(session.entries[0].category,'foods');assert.equal(session.entries[1].category,'travel');
  const store=new Store();await DatabaseSchema.ensure(store);const repo=new RdbAssistantRepository(database(store));
  await repo.saveDraft(session);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);
  const ids=await repo.importEntries(session);assert.equal(ids.length,2);
  await repo.importEntries(session);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,2);
  assert.equal(store.db.prepare('SELECT SUM(amount_minor) AS total FROM accountTable').get().total,3850);store.db.close();
  console.log('PASS: '+(process.env.KNOWSURPLUS_SMOKE_PCM?'real local ASR -> ':'')+'actual ArkTS gateway -> HTTP service -> '+session.mode+' model -> validated 18.50/20.00 drafts -> atomic test SQLite import; retry inserts no duplicates.');
})().catch(error=>{console.error(error.message);process.exitCode=1;});
