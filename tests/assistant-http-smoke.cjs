// Run via: python -m server.tests.smoke_http (an explicit local model fixture, never a real model).
const assert=require('node:assert/strict');
const {fs,path,vm,ts,root,load,Store,DatabaseSchema,database}=require('./support/arkts-sqlite.cjs');
const {AssistantValidation}=load('features/assistant/domain/AssistantValidation.ets');
const {RdbAssistantRepository}=load('features/assistant/data/RdbAssistantRepository.ets');
const exportsObject={};
const network={http:{RequestMethod:{POST:'POST'},HttpDataType:{STRING:1},createHttp:()=>({
  request:async(url,options)=>{
    const response=await fetch(url,{method:options.method,headers:options.header,body:options.extraData,signal:AbortSignal.timeout(8000)});
    return {responseCode:response.status,result:await response.text()};
  },destroy(){}
})}};
const source=fs.readFileSync(path.join(root,'features/assistant/data/DeepSeekGateway.ets'),'utf8');
vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
  {exports:exportsObject,require:name=>name==='@kit.NetworkKit'?network:{AssistantValidation}});
(async()=>{
  const gateway=new exportsObject.DeepSeekGateway();
  const session=await gateway.parse('昨天午饭十八块五，今天打车二十元','2026-12-27','http_smoke_batch_123',
    {serverUrl:'http://127.0.0.1:8765',accessToken:''});
  assert.equal(session.mode,'test','Smoke tests must use the explicitly labelled local fixture, not a paid model');
  assert.equal(session.entries.length,2);assert.equal(session.entries[0].date,'2026-12-26');
  const store=new Store();await DatabaseSchema.ensure(store);const repo=new RdbAssistantRepository(database(store));
  await repo.saveDraft(session);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);
  const ids=await repo.importEntries(session);assert.equal(ids.length,2);
  await repo.importEntries(session);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,2);
  assert.equal(store.db.prepare('SELECT SUM(amount_minor) AS total FROM accountTable').get().total,3850);store.db.close();
  console.log('PASS: actual ArkTS gateway -> HTTP service -> labelled model fixture -> validated draft -> atomic SQLite import, retry inserts no duplicates.');
})().catch(error=>{console.error(error.message);process.exitCode=1;});
