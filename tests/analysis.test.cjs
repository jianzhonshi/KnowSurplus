const {test}=require('node:test');const assert=require('node:assert/strict');
const {load,Store,DatabaseSchema,database}=require('./support/arkts-sqlite.cjs');
const {RdbAnalysisRepository}=load('features/analysis/data/RdbAnalysisRepository.ets');
const {AnalysisValidation}=load('features/analysis/domain/AnalysisValidation.ets');
const {AnalysisViewModel}=load('features/analysis/presentation/AnalysisViewModel.ets');
function plan(overrides={}){return {kind:'summary',startDate:'2026-10-01',endDate:'2026-12-31',category:'',accountType:-1,
 minMinor:0,maxMinor:0,minOperator:'gte',maxOperator:'lte',clarification:'',...overrides};}
async function setup(){const store=new Store();await DatabaseSchema.ensure(store);
 for(const value of [
 {id:1,accountType:0,typeText:'foods',amount_minor:1850,time:'2026-10-01',note:'LOCAL_ONLY_NOTE'},
 {id:2,accountType:0,typeText:'foods',amount_minor:29,time:'2026-12-01'},
 {id:3,accountType:0,typeText:'fuel',amount_minor:10000,time:'2026-12-02'},
 {id:4,accountType:0,typeText:'fuel',amount_minor:10001,time:'2026-12-03'},
 {id:5,accountType:1,typeText:'income',amount_minor:100000,time:'2026-12-01'},
 {id:6,accountType:0,typeText:'foods',amount_minor:1000,time:'2025-12-01'},
 {id:7,accountType:0,typeText:'foods',amount_minor:1000,time:'2026-02-30'},
 {id:8,accountType:0,typeText:'foods',amount_minor:1000,time:'2026-13-01'}])await store.insert('accountTable',value);
 return {store,repo:new RdbAnalysisRepository(database(store))};}
test('SQL aggregation uses all matching records, full scope and zero months',async()=>{
 const {store,repo}=await setup();const report=await repo.read(plan());assert.equal(report.count,5);assert.equal(report.incomeMinor,100000);assert.equal(report.expenseMinor,21880);
 assert.deepEqual(Array.from(report.months,m=>m.count),[1,0,4]);assert.equal(report.invalidCount,2);
 assert.equal(report.records[0].note,'LOCAL_ONLY_NOTE');assert.equal(report.records[1].id,2);store.db.close();
});
test('strict and inclusive amount filters, dates, category and income are independent',async()=>{
 const {store,repo}=await setup();assert.equal((await repo.read(plan({minMinor:10000,minOperator:'gt',accountType:0}))).count,1);
 assert.equal((await repo.read(plan({minMinor:10000,minOperator:'gte',accountType:0}))).count,2);
 assert.equal((await repo.read(plan({maxMinor:10000,maxOperator:'lt',accountType:0}))).count,2);
 assert.equal((await repo.read(plan({category:'foods',accountType:0}))).expenseMinor,1879);
 assert.equal((await repo.read(plan({accountType:1}))).incomeMinor,100000);store.db.close();
});
test('record limit never truncates aggregate totals and empty queries return zero',async()=>{
 const {store,repo}=await setup();for(let i=0;i<55;i++)await store.insert('accountTable',{accountType:0,typeText:'games',amount_minor:1,time:'2026-12-31'});
 const report=await repo.read(plan());assert.equal(report.count,60);assert.equal(report.records.length,50);assert.equal(report.expenseMinor,21935);assert.equal(report.truncated,true);
 const empty=await repo.read(plan({startDate:'2026-09-01',endDate:'2026-09-30'}));assert.equal(empty.count,0);assert.equal(empty.expenseMinor,0);assert.equal(empty.months.length,1);store.db.close();
});
test('queries are read-only; uploads contain no raw records or notes',async()=>{
 const {store,repo}=await setup();const before=store.db.prepare('SELECT * FROM accountTable ORDER BY id').all();
 const report=await repo.read(plan());const facts=AnalysisValidation.facts(report);
 assert.equal('records' in facts,false);assert.equal(JSON.stringify(facts).includes('LOCAL_ONLY_NOTE'),false);
 assert.deepEqual(store.db.prepare('SELECT * FROM accountTable ORDER BY id').all(),before);store.db.close();
});
test('invalid plans, SQL injection fields and oversized ranges are rejected before querying',async()=>{
 const {store,repo}=await setup();for(const value of [plan({category:"foods' OR 1=1"}),plan({startDate:'2025-01-01'}),plan({minOperator:'OR 1=1'}),plan({minMinor:-1}),plan({startDate:'2026-02-30'})])assert.throws(()=>repo.read(value));
 assert.throws(()=>repo.read(plan({kind:'unsupported',clarification:'请补充'})),/补充/);store.db.close();
});
test('ViewModel sends aggregates only on explicit explanation, keeps query evidence on failure',async()=>{
 const {store,repo}=await setup();let explanationCalls=0;let uploaded;
 const model=new AnalysisViewModel({plan:async()=>plan(),explain:async(q,r,id,facts)=>{explanationCalls++;uploaded=facts;throw new Error('model down');}},repo,{loadConnection:async()=>({serverUrl:'https://example.test',accessToken:''})});
 model.question='查询收支';await model.query();assert.equal(explanationCalls,0);assert.equal(model.report.count,5);
 model.question='未提交的新问题';await model.explain();assert.equal(explanationCalls,1);assert.equal('records' in uploaded,false);assert.equal(model.answeredQuestion,'查询收支');assert.equal(model.report.count,5);assert.match(model.errorMessage,/down/);store.db.close();
});
test('unsupported and empty results do not call the explanation model',async()=>{
 const {store,repo}=await setup();let called=0;
 const gateway={plan:async()=>plan({kind:'unsupported',clarification:'只读查询不能删除'}),explain:async()=>{called++;}};
 const model=new AnalysisViewModel(gateway,repo,{loadConnection:async()=>({serverUrl:'https://example.test',accessToken:''})});model.question='删除账目';await model.query();assert.equal(model.report,undefined);assert.match(model.errorMessage,/删除/);
 gateway.plan=async()=>plan({startDate:'2026-09-01',endDate:'2026-09-30'});await model.query();await model.explain();assert.equal(called,0);store.db.close();
});
test('pending queries ignore repeated clicks',async()=>{
 let release;let calls=0;const wait=new Promise(resolve=>release=resolve);const {store,repo}=await setup();
 const model=new AnalysisViewModel({plan:async()=>{calls++;await wait;return plan();}},repo,{loadConnection:async()=>({serverUrl:'https://example.test',accessToken:''})});
 model.question='查询';const first=model.query();await Promise.resolve();await model.query();release();await first;assert.equal(calls,1);assert.equal(model.busy,false);store.db.close();
});
