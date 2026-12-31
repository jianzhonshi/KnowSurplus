const { test } = require('node:test');
const assert = require('node:assert/strict');
const { fs,path,vm,ts,root,load,Store,Rows,Predicates,kit,Money,LedgerDate,DatabaseSchema,
  RdbForecastRepository,RdbStatisticsRepository,RdbBillRepository,setActiveStore } = require('./support/arkts-sqlite.cjs');
const { MonthlySchedule } = load('features/recurring/domain/MonthlySchedule.ets');
const { RdbPlanRepository } = load('features/recurring/data/RdbPlanRepository.ets');
const { DatabaseConnection } = load('common/database/DatabaseConnection.ets');
const { ForecastCalculator } = load('features/forecast/domain/ForecastCalculator.ets');
const { ExpenseForecastService } = load('features/forecast/application/ExpenseForecastService.ets');
const { ForecastViewModel } = load('features/forecast/presentation/ForecastViewModel.ets');
const { RecurringBillsViewModel } = load('features/recurring/presentation/RecurringBillsViewModel.ets');
const { LedgerStatisticsViewModel } = load('features/ledger/presentation/LedgerStatisticsViewModel.ets');
function deferred() { let resolve,reject; const promise=new Promise((a,b)=>{resolve=a;reject=b;}); return {promise,resolve,reject}; }
function evaluate(source,bindings={}) {
  const exports={};
  vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
    {exports,Money,LedgerDate,...bindings});
  return exports;
}
function mainPage() {
  const source=fs.readFileSync(path.join(root,'pages/MainPage.ets'),'utf8');
  const methods=source.slice(source.indexOf('  private loadAccounts()'),source.indexOf('  private pickMonth()'));
  const {Page}=evaluate('export class Page {\n'+methods+'\n}');
  const page=new Page();
  Object.assign(page,{listRevision:0,searchText:'',accounts:[],selectedAccounts:[],isEdit:false,saving:false,deleting:false,message:'',
    statistics:{year:2026,month:12,selectMonth(y,m){this.year=y;this.month=m;},refresh(){}},table:{}});
  return page;
}
async function setup() {
  const store=new Store();setActiveStore(store);
  const connection=new DatabaseConnection();connection.configure({});
  await connection.run(async()=>{});
  return {store,connection,plans:new RdbPlanRepository(connection),bills:new RdbBillRepository(connection)};
}
const plan=(overrides={})=>({id:1,name:'会员',amountMinor:1850,category:'games',dayOfMonth:31,
  startsOn:'2024-01-01',endsOn:'',status:'active',nextPeriod:'2024-01',...overrides});
const expense=(id,date,amountMinor,overrides={})=>({id,date,amountMinor,category:'foods',recurring:false,excluded:false,...overrides});

test('month-end scheduling handles leap years, short months, start/end boundaries',()=>{
  const leap=MonthlySchedule.collectDue(plan(),'2024-03-31');
  assert.deepEqual(Array.from(leap.bills,b=>b.dueDate),['2024-01-31','2024-02-29','2024-03-31']);
  assert.equal(leap.nextPeriod,'2024-04');
  assert.equal(MonthlySchedule.dueDate('2026-02',31),'2026-02-28');
  assert.equal(MonthlySchedule.firstPeriod('2026-01-15',1),'2026-02');
  const ended=MonthlySchedule.collectDue(plan({endsOn:'2024-02-28'}),'2024-03-31');
  assert.equal(ended.bills.length,1);
});
test('concurrent due checks generate each plan/month only once',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));
  await Promise.all([bills.generate(1,'2024-03-31'),bills.generate(1,'2024-03-31')]);
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM recurring_bills').get().n,3);
  assert.equal((await plans.get(1)).nextPeriod,'2024-04');store.db.close();
});
test('concurrent confirmation uses the actual connection queue and inserts once',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));await bills.generate(1,'2024-01-31');
  await Promise.all([bills.confirm(1),bills.confirm(1)]);
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,1);
  assert.equal(store.db.prepare('SELECT amount_minor FROM accountTable').get().amount_minor,1850);store.db.close();
});
test('confirmation rolls back the ledger insert when bill update fails and can retry',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));await bills.generate(1,'2024-01-31');
  const update=store.update.bind(store);store.update=async()=>{throw new Error('disk failure');};
  await assert.rejects(bills.confirm(1),/disk failure/);
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);
  assert.equal(store.db.prepare('SELECT status FROM recurring_bills').get().status,'pending');
  store.update=update;await bills.confirm(1);store.db.close();
});
test('skipped bills are idempotent, not regenerated, and cannot be confirmed',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));await bills.generate(1,'2024-01-31');
  await bills.skip(1);await bills.skip(1);await bills.generate(1,'2024-01-31');
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM recurring_bills').get().n,1);
  await assert.rejects(bills.confirm(1),/跳过/);store.db.close();
});
test('pause/resume skips intervening months, preserves pending bills, cancellation is final',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));await bills.generate(1,'2024-01-31');
  await plans.changeStatus(1,'paused','2024-02-01');await bills.generate(1,'2024-04-30');
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM recurring_bills').get().n,1);
  await plans.changeStatus(1,'active','2024-04-20');await bills.generate(1,'2024-04-30');
  assert.deepEqual(store.db.prepare('SELECT period FROM recurring_bills ORDER BY period').all().map(b=>b.period),['2024-01','2024-04']);
  await plans.changeStatus(1,'cancelled','2024-05-01');await plans.changeStatus(1,'cancelled','2024-05-01');
  await bills.generate(1,'2024-06-30');await assert.rejects(plans.changeStatus(1,'active','2024-06-01'),/取消/);
  await bills.confirm(1);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,1);store.db.close();
});
test('plan edits preserve generated snapshots and lifecycle cursor',async()=>{
  const {store,plans,bills}=await setup();await plans.save(plan({id:0}));await bills.generate(1,'2024-01-31');
  const existing=await plans.get(1);await plans.save({...existing,amountMinor:2500,dayOfMonth:28});
  await bills.generate(1,'2024-02-29');
  assert.deepEqual(store.db.prepare('SELECT amount_minor FROM recurring_bills ORDER BY period').all().map(b=>b.amount_minor),[1850,2500]);
  await assert.rejects(plans.save({...existing,startsOn:'2024-02-01'}),/起始日期/);store.db.close();
});
test('daily baseline includes current days, excludes future/out-of-window expenses and weights by calendar days',()=>{
  const report=ForecastCalculator.calculate({expenses:[expense(1,'2026-09-01',10000),
    expense(2,'2026-09-02',3000,{recurring:true}),expense(3,'2026-09-03',2000,{excluded:true}),
    expense(4,'2026-11-01',9000),expense(5,'2026-12-01',99999),expense(6,'2027-01-01',99999)],
    plans:[],bills:[],invalidRecords:0},'2026-12-27',3);
  assert.deepEqual(Array.from(report.samples,s=>s.variableMinor),[0,9000,99999]);
  assert.equal(report.historyDays,88);assert.equal(report.historyVariableMinor,108999);
  assert.equal(report.dailyAverageMinor,108999/88);assert.equal(report.expenses.length,2);
  assert.equal(report.historyStartsOn,'2026-10-01');assert.equal(report.historyEndsOn,'2026-12-27');
  assert.deepEqual(Array.from(report.months,m=>m.variableMinor),[Math.round(108999*31/88),Math.round(108999*28/88),Math.round(108999*31/88)]);
  assert.deepEqual(Array.from(report.months,m=>m.period),['2027-01','2027-02','2027-03']);
});
test('forecast snapshots override plan edits, skips suppress projections, no history stays explicit',()=>{
  const report=ForecastCalculator.calculate({expenses:[],plans:[plan({startsOn:'2026-01-01',nextPeriod:'2027-01'})],
    bills:[{planId:1,period:'2027-01',dueDate:'2027-01-31',name:'旧快照',amountMinor:990,status:'pending'},
      {planId:1,period:'2027-02',dueDate:'2027-02-28',name:'跳过',amountMinor:990,status:'skipped'}],invalidRecords:0},'2026-12-27',3);
  assert.equal(report.hasHistory,false);assert.deepEqual(Array.from(report.months,m=>m.fixedMinor),[990,0,1850]);
});
test('sample exclusions persist and restore without changing ledger totals',async()=>{
  const {store,connection}=await setup();const id=await store.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:5000,time:'2026-11-01'});
  const repo=new RdbForecastRepository(connection);const service=new ExpenseForecastService(repo);
  assert.equal((await service.forecast(3,'2026-12-27')).dailyAverageMinor,5000/57);
  await service.setExcluded(id,true);await service.setExcluded(id,true);
  assert.equal((await new ExpenseForecastService(new RdbForecastRepository(connection)).forecast(3,'2026-12-27')).dailyAverageMinor,0);
  assert.equal((await new RdbStatisticsRepository(connection).read(2026,11)).summary.expenseMinor,5000);
  await service.setExcluded(id,false);assert.equal((await service.forecast(3,'2026-12-27')).dailyAverageMinor,5000/57);store.db.close();
});
test('recurring save stays successful if only list reload fails and can recover',async()=>{
  let writes=0;const service={save:async()=>{writes++;},load:async()=>{throw new Error('read failure');}};
  const model=new RecurringBillsViewModel(service);
  assert.equal(await model.save({},0),true);assert.equal(writes,1);assert.match(model.errorMessage,/操作已完成/);assert.equal(model.stale,true);
  service.load=async()=>({plans:[],pending:[],history:[]});await model.refresh();
  assert.equal(model.loaded,true);assert.equal(model.stale,false);assert.equal(model.errorMessage,'');
});
test('recurring ViewModel rejects a second click while the first action is pending',async()=>{
  const gate=deferred();let writes=0;
  const model=new RecurringBillsViewModel({save:async()=>{writes++;await gate.promise;},load:async()=>({plans:[],pending:[],history:[]})});
  const first=model.save({},0);assert.equal(await model.save({},0),false);gate.resolve();await first;assert.equal(writes,1);
});
test('forecast distinguishes saved exclusions from failed recomputation, then recovers',async()=>{
  let writes=0;const report=ForecastCalculator.calculate({expenses:[],plans:[],bills:[],invalidRecords:0},'2026-12-27',3);
  const service={setExcluded:async()=>{writes++;},forecast:async()=>{throw new Error('read failure');}};
  const model=new ForecastViewModel(service);model.stale=false;model.loaded=true;
  await model.exclude(1,true);assert.equal(writes,1);assert.match(model.errorMessage,/已保存/);assert.equal(model.stale,true);
  await model.exclude(1,false);assert.equal(writes,1);
  service.forecast=async()=>report;await model.refresh();assert.equal(model.stale,false);assert.equal(model.errorMessage,'');
});
test('manual dialog ignores double clicks, retains failed drafts, closes only after success',async()=>{
  const source=fs.readFileSync(path.join(root,'view/DialogComponent.ets'),'utf8');
  const method=source.slice(source.indexOf('  private async submit()'),source.indexOf('  @Builder'));
  const {Dialog}=evaluate('export class Dialog {\n'+method+'\n}');
  const dialog=new Dialog();const gate=deferred();let writes=0,closed=0;
  Object.assign(dialog,{saving:false,inputAmount:'18.50',entryDate:'2026-12-27',curIndex:0,isInsert:true,
    newAccount:{id:0,accountType:0,typeText:'foods'},controller:{close(){closed++;}},
    confirm:async()=>{writes++;return gate.promise;}});
  const first=dialog.submit();await dialog.submit();assert.equal(writes,1);assert.equal(closed,0);
  gate.resolve(false);await first;assert.equal(dialog.inputAmount,'18.50');assert.equal(closed,0);assert.match(dialog.errorMessage,/已保留/);
  dialog.confirm=async(_,entry)=>{assert.equal(entry.amountMinor,1850);return true;};await dialog.submit();assert.equal(closed,1);
});
test('manual page save locks writes, reports failure, and does not retry an already committed save',async()=>{
  const page=mainPage();let writes=0,callback;
  page.table.insertData=(_,cb)=>{writes++;callback=cb;};
  const first=page.saveAccount(true,{});assert.equal(await page.saveAccount(true,{}),false);assert.equal(writes,1);
  callback(-1);assert.equal(await first,false);assert.equal(page.saving,false);
  const next=page.saveAccount(true,{});page.afterSaved=()=>{throw new Error('refresh failure');};callback(1);
  assert.equal(await next,true);assert.match(page.message,/已保存/);
});
test('list load failures stop loading and old responses cannot overwrite a newer query',()=>{
  const page=mainPage();const requests=[];
  page.table.query=(amount,ok,all,y,m,error)=>requests.push({ok,error});
  page.loadAccounts();assert.equal(page.accountsLoading,true);requests[0].error(new Error('read failed'));
  assert.equal(page.accountsLoading,false);assert.equal(page.listError,'read failed');
  page.loadAccounts();page.selectMonth(2027,1);requests[2].ok([]);requests[1].error(new Error('old failure'));
  assert.equal(page.listError,'');assert.equal(page.accountsLoading,false);assert.equal(page.accounts.length,0);
});
test('search submission uses the submitted text even when the stored input state is older',()=>{
  const page=mainPage();page.searchText='30';page.message='old warning';let queried;
  page.table.query=(amount,ok,all,year,month)=>{queried={amount,all,year,month};ok([]);};
  page.searchAccounts('18.50');assert.equal(queried.amount,1850);assert.equal(queried.all,false);
  assert.equal(queried.year,2026);assert.equal(queried.month,12);assert.equal(page.message,'');
});
test('empty deletion is blocked, concurrent deletion clicks do not enqueue twice',async()=>{
  const page=mainPage();let deletes=0,callback;page.loadAccounts=()=>{};
  page.table.deleteData=(_,cb)=>{deletes++;callback=cb;};
  await page.deleteSelected();assert.equal(deletes,0);assert.match(page.message,/勾选/);
  page.selectedAccounts=[{id:1}];const first=page.deleteSelected();await page.deleteSelected();assert.equal(deletes,1);
  callback(false);await first;assert.equal(page.deleting,false);assert.match(page.message,/部分账目/);
});
test('actual Rdb adapter forwards query/init failures and closes result sets after callback errors',async()=>{
  const source=fs.readFileSync(path.join(root,'common/database/Rdb.ets'),'utf8');
  const db={run:async()=>{throw new Error('database unavailable');}};
  const {default:Rdb}=evaluate(source,{require:name=>name==='@kit.ArkData'?kit:name==='./DatabaseConnection'?
    {DatabaseConnection:{shared:()=>db}}:{default:{error(){}}}});
  const adapter=new Rdb('accountTable','CREATE TABLE test(id INTEGER)',[]);
  const error=await new Promise(resolve=>adapter.query(new Predicates('accountTable'),()=>assert.fail(),resolve));assert.match(error.message,/unavailable/);
  await new Promise(resolve=>adapter.getRdbStore(()=>assert.fail(),resolve));
  let closed=false;db.run=operation=>operation({query:async()=>({close(){closed=true;}})});
  await new Promise(resolve=>adapter.query(new Predicates('accountTable'),()=>{throw new Error('bad row');},resolve));assert.equal(closed,true);
});
test('statistics ignores late responses after changing month',async()=>{
  const first=deferred(),second=deferred();let n=0;
  const model=new LedgerStatisticsViewModel({read:()=>++n===1?first.promise:second.promise});
  const one=model.selectMonth(2026,11),two=model.selectMonth(2026,12);
  const fresh={summary:{year:2026,month:12},categories:[],annual:[]};second.resolve(fresh);await two;first.reject(new Error('old failure'));await one;
  assert.equal(model.statistics,fresh);assert.equal(model.errorMessage,'');assert.equal(model.busy,false);
});
