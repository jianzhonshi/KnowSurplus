// Called by python -m server.tests.smoke_analysis [--live]; all ledger data is synthetic.
const assert=require('node:assert/strict');
const {fs,path,vm,ts,root,load,Store,DatabaseSchema,database}=require('./support/arkts-sqlite.cjs');
const {AssistantValidation}=load('features/assistant/domain/AssistantValidation.ets');
const {AnalysisValidation}=load('features/analysis/domain/AnalysisValidation.ets');
const {RdbAnalysisRepository}=load('features/analysis/data/RdbAnalysisRepository.ets');
const exportsObject={};const payloads=[];
const network={http:{RequestMethod:{POST:'POST'},HttpDataType:{STRING:1},createHttp:()=>({request:async(url,options)=>{
 payloads.push(options.extraData);const response=await fetch(url,{method:options.method,headers:options.header,body:options.extraData,signal:AbortSignal.timeout(60000)});
 return {responseCode:response.status,result:await response.text()};},destroy(){}})}};
const source=fs.readFileSync(path.join(root,'features/analysis/data/DeepSeekAnalysisGateway.ets'),'utf8');
vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
 {exports:exportsObject,require:name=>name==='@kit.NetworkKit'?network:name.includes('AssistantValidation')?{AssistantValidation}:{AnalysisValidation}});
(async()=>{
 const gateway=new exportsObject.DeepSeekAnalysisGateway();const connection={serverUrl:process.env.KNOWSURPLUS_SMOKE_URL,accessToken:process.env.KNOWSURPLUS_SMOKE_TOKEN||''};
 const question='2026年12月哪个分类支出最多？';const plan=await gateway.plan(question,'2026-12-27','analysis_smoke_plan_123',connection);
 assert.equal(plan.kind,'categories');assert.equal(plan.startDate,'2026-12-01');assert.equal(plan.endDate,'2026-12-31');assert.equal(plan.accountType,0);
 const store=new Store();await DatabaseSchema.ensure(store);
 for(const row of [{accountType:0,typeText:'foods',amount_minor:1850,time:'2026-12-01',note:'LOCAL_ONLY_NOTE'},
  {accountType:0,typeText:'foods',amount_minor:29,time:'2026-12-02'}, {accountType:0,typeText:'fuel',amount_minor:3000,time:'2026-12-03'},
  {accountType:1,typeText:'income',amount_minor:100000,time:'2026-12-01'}])await store.insert('accountTable',row);
 const before=store.db.prepare('SELECT * FROM accountTable ORDER BY id').all();
 const report=await new RdbAnalysisRepository(database(store)).read(plan);assert.equal(report.count,3);assert.equal(report.expenseMinor,4879);
 const explanation=await gateway.explain(question,'2026-12-27','analysis_smoke_explain_123',AnalysisValidation.facts(report),connection);
 assert.equal(explanation.mode,process.env.KNOWSURPLUS_SMOKE_LIVE==='1'?'deepseek':'test');assert.ok(explanation.observations.length);
 assert.equal(payloads.join('').includes('LOCAL_ONLY_NOTE'),false);assert.equal('records' in JSON.parse(payloads[1]).facts,false);
 assert.deepEqual(store.db.prepare('SELECT * FROM accountTable ORDER BY id').all(),before);store.db.close();
 console.log('PASS: '+explanation.mode+' analysis via actual ArkTS HTTP gateway -> plan -> read-only SQLite aggregates -> grounded explanation; raw notes remain local.');
})().catch(error=>{console.error(error.message);process.exitCode=1;});
