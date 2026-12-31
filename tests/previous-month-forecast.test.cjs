const {test}=require('node:test');
const assert=require('node:assert/strict');
const {load,Store,DatabaseSchema,database,RdbForecastRepository}=require('./support/arkts-sqlite.cjs');
const {ForecastCalculator}=load('features/forecast/domain/ForecastCalculator.ets');
const {ExpenseForecastService}=load('features/forecast/application/ExpenseForecastService.ets');
const e=(id,date,amountMinor,extra={})=>({id,date,amountMinor,category:'foods',recurring:false,excluded:false,...extra});
const plan={id:1,name:'会员',amountMinor:2500,dayOfMonth:1,startsOn:'2020-01-01',endsOn:'',status:'active',nextPeriod:'2020-01'};
const calc=(expenses,asOf='2027-01-01',plans=[])=>ForecastCalculator.calculate({expenses,plans,bills:[],invalidRecords:0},asOf);

test('previous month only includes both boundaries and excludes older/current/future records',()=>{
  const r=calc([e(1,'2026-11-30',99999),e(2,'2026-12-01',10000),e(3,'2026-12-31',21000),e(4,'2027-01-01',99999),e(5,'2027-02-01',99999)]);
  assert.equal(r.historyStartsOn,'2026-12-01');assert.equal(r.historyEndsOn,'2026-12-31');assert.equal(r.historyDays,31);
  assert.equal(r.dailyAverageMinor,1000);assert.deepEqual(Array.from(r.expenses,x=>x.id),[3,2]);assert.equal(r.samples.length,1);
  assert.deepEqual(Array.from(r.months,m=>[m.period,m.days,m.variableMinor]),[['2027-02',28,28000],['2027-03',31,31000],['2027-04',30,30000]]);
});
test('full prior month counts zero days before/after first expense regardless of current day',()=>{
  for(const asOf of ['2027-01-01','2027-01-20','2027-01-31']){
    const r=calc([e(1,'2026-12-14',31000),e(2,'2027-01-15',999999)],asOf);
    assert.equal(r.historyDays,31);assert.equal(r.dailyAverageMinor,1000);
  }
});
test('February sampling and target months honor leap years',()=>{
  for(const [year,days] of [[2024,29],[2026,28]]){
    const r=calc([e(1,`${year}-02-${days}`,days*1000)],`${year}-03-01`);
    assert.equal(r.historyDays,days);assert.equal(r.dailyAverageMinor,1000);assert.equal(r.historyEndsOn,`${year}-02-${days}`);
  }
  const r=calc([e(1,'2023-11-01',30000)],'2023-12-31');
  assert.deepEqual(Array.from(r.months,m=>m.days),[31,29,31]);assert.deepEqual(Array.from(r.months,m=>m.variableMinor),[31000,29000,31000]);
});
test('fractional-cent daily mean is rounded only after multiplying target days',()=>{
  const r=calc([e(1,'2026-12-31',1)]);assert.equal(r.dailyAverageMinor,1/31);
  assert.deepEqual(Array.from(r.months,m=>m.variableMinor),[1,1,1]);
});
test('recurring/manual amounts deducted once without removing days; future recurring added separately',()=>{
  const r=calc([e(1,'2026-12-14',31000),e(2,'2026-12-20',2500,{recurring:true,excluded:true}),e(3,'2026-12-21',5000,{excluded:true})],'2027-01-01',[plan]);
  assert.equal(r.historyDays,31);assert.equal(r.historyVariableMinor,31000);assert.equal(r.months[0].totalMinor,30500);
  assert.deepEqual([r.samples[0].totalMinor,r.samples[0].recurringMinor,r.samples[0].excludedMinor],[38500,2500,5000]);
});
test('no previous-month expenses never falls back; all excluded is a known zero baseline',()=>{
  for(const expenses of [[],[e(1,'2026-11-30',2000),e(2,'2027-01-01',3000),e(3,'2027-02-01',4000)]]){
    const r=calc(expenses,'2027-01-01',[plan]);assert.equal(r.hasHistory,false);assert.equal(r.historyDays,0);
    assert.equal(r.expenses.length,0);assert.equal(r.historyStartsOn,'');assert.equal(r.historyEndsOn,'');assert.equal(r.months[0].totalMinor,2500);
  }
  const r=calc([e(1,'2026-12-31',1000,{excluded:true})]);assert.equal(r.hasHistory,true);assert.equal(r.historyDays,31);assert.equal(r.dailyAverageMinor,0);
});
test('RDB service excludes income and linked bills and never writes ledger during forecast',async()=>{
  const s=new Store();await DatabaseSchema.ensure(s);
  await s.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:31000,time:'2026-12-14'});
  const id=await s.insert('accountTable',{accountType:0,typeText:'games',amount_minor:2500,time:'2026-12-22'});
  await s.insert('accountTable',{accountType:1,typeText:'income',amount_minor:999999,time:'2026-12-01'});
  await s.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:999999,time:'2027-01-01'});
  await s.insert('recurring_plans',{name:'会员',amount_minor:2500,category:'games',day_of_month:1,starts_on:'2026-01-01',ends_on:'',status:'active',next_period:'2027-01'});
  await s.insert('recurring_bills',{plan_id:1,period:'2026-12',due_date:'2026-12-01',name:'会员',amount_minor:2500,category:'games',status:'confirmed',account_id:id});
  const before=JSON.stringify(s.db.prepare('SELECT * FROM accountTable ORDER BY id').all());
  const r=await new ExpenseForecastService(new RdbForecastRepository(database(s))).forecast('2027-01-01');
  assert.equal(r.historyDays,31);assert.equal(r.historyVariableMinor,31000);assert.equal(r.months[0].totalMinor,30500);
  assert.equal(JSON.stringify(s.db.prepare('SELECT * FROM accountTable ORDER BY id').all()),before);s.db.close();
});
