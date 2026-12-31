const { test } = require('node:test');
const assert = require('node:assert/strict');
const { load, Store, DatabaseSchema, database, RdbForecastRepository } = require('./support/arkts-sqlite.cjs');
const { ForecastCalculator } = load('features/forecast/domain/ForecastCalculator.ets');
const { ExpenseForecastService } = load('features/forecast/application/ExpenseForecastService.ets');
const expense = (id,date,amountMinor,overrides={}) => ({id,date,amountMinor,category:'foods',recurring:false,excluded:false,...overrides});
const plan = (overrides={}) => ({id:1,name:'房租',amountMinor:100000,dayOfMonth:1,startsOn:'2020-01-01',endsOn:'',status:'active',nextPeriod:'2020-01',...overrides});
const calculate = (expenses,asOf='2026-12-30',lookback=3,plans=[],bills=[]) =>
  ForecastCalculator.calculate({expenses,plans,bills,invalidRecords:0},asOf,lookback);

test('ten calendar days at 10 yuan/day project target days plus recurring expenses', () => {
  const report=calculate([expense(1,'2026-12-21',10000)],'2026-12-30',3,[plan()]);
  assert.equal(report.historyDays,10);assert.equal(report.dailyAverageMinor,1000);
  assert.deepEqual(Array.from(report.months,m=>[m.period,m.days,m.variableMinor,m.fixedMinor,m.totalMinor]),[
    ['2027-01',31,31000,100000,131000],['2027-02',28,28000,100000,128000],['2027-03',31,31000,100000,131000]]);
});

test('zero-spend days and empty months count, but days before the first expense do not', () => {
  const report=calculate([expense(1,'2026-10-31',3000),expense(2,'2026-12-02',3000)],'2026-12-03');
  assert.deepEqual(Array.from(report.samples,s=>s.days),[1,30,3]);
  assert.deepEqual(Array.from(report.samples,s=>s.variableMinor),[3000,0,3000]);
  assert.equal(report.historyDays,34);assert.equal(report.dailyAverageMinor,6000/34);
});

test('month totals are divided by all days rather than averaging daily or monthly means equally', () => {
  const report=calculate([expense(1,'2024-02-01',29000),expense(2,'2024-03-01',62000)],'2024-03-31');
  assert.equal(report.historyDays,60);assert.equal(report.dailyAverageMinor,91000/60);
  assert.equal(report.months[0].days,30);assert.equal(report.months[0].variableMinor,45500);
});

test('forecast month lengths include leap February and cross-year boundaries', () => {
  const leap=calculate([expense(1,'2023-12-31',1000)],'2023-12-31');
  assert.deepEqual(Array.from(leap.months,m=>m.days),[31,29,31]);
  assert.deepEqual(Array.from(leap.months,m=>m.variableMinor),[31000,29000,31000]);
});

test('fractional cents in daily average are not rounded before monthly projection', () => {
  const report=calculate([expense(1,'2026-12-28',1)],'2026-12-30');
  assert.equal(report.dailyAverageMinor,1/3);
  assert.deepEqual(Array.from(report.months,m=>m.variableMinor),[10,9,10]);
});

test('recurring and manually excluded amounts are removed once without removing their calendar days', () => {
  const report=calculate([expense(1,'2026-12-01',10000),expense(2,'2026-12-02',100000,{recurring:true,excluded:true}),
    expense(3,'2026-12-03',300000,{excluded:true})],'2026-12-10',3,[plan()]);
  assert.equal(report.historyDays,10);assert.equal(report.historyVariableMinor,10000);
  assert.deepEqual([report.samples[0].totalMinor,report.samples[0].recurringMinor,report.samples[0].excludedMinor],[410000,100000,300000]);
  assert.equal(report.months[0].totalMinor,131000);
});

test('no historical expenses differs from known history with all variable amounts excluded', () => {
  for(const expenses of [[],[expense(1,'2027-01-01',5000)]]) {
    const report=calculate(expenses,'2026-12-30',3,[plan()]);
    assert.equal(report.hasHistory,false);assert.equal(report.historyDays,0);assert.equal(report.expenses.length,0);
    assert.equal(report.historyStartsOn,'');assert.equal(report.historyEndsOn,'');assert.equal(report.months[0].totalMinor,100000);
  }
  const excluded=calculate([expense(1,'2026-12-30',5000,{excluded:true})]);
  assert.equal(excluded.hasHistory,true);assert.equal(excluded.historyDays,1);assert.equal(excluded.dailyAverageMinor,0);
});

test('three/six-month windows clip history, count trailing zero days and ignore future records', () => {
  const expenses=[expense(1,'2026-07-01',1000),expense(2,'2026-10-01',2000),expense(3,'2026-12-30',900000)];
  const three=calculate(expenses,'2026-12-01',3),six=calculate(expenses,'2026-12-01',6);
  assert.equal(three.historyStartsOn,'2026-10-01');assert.equal(three.historyDays,62);assert.equal(three.historyVariableMinor,2000);
  assert.equal(six.historyStartsOn,'2026-07-01');assert.equal(six.historyDays,154);assert.equal(six.historyVariableMinor,3000);
  assert.deepEqual(Array.from(three.expenses,e=>e.id),[2]);
});

test('RDB read-through uses expenses only, honors recurring account links, and writes no ledger data', async () => {
  const store=new Store();await DatabaseSchema.ensure(store);
  await store.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:10000,time:'2026-12-21'});
  const linked=await store.insert('accountTable',{accountType:0,typeText:'house',amount_minor:100000,time:'2026-12-22'});
  await store.insert('accountTable',{accountType:1,typeText:'income',amount_minor:999999,time:'2026-12-01'});
  await store.insert('recurring_plans',{name:'房租',amount_minor:100000,category:'house',day_of_month:1,
    starts_on:'2026-01-01',ends_on:'',status:'active',next_period:'2027-01'});
  await store.insert('recurring_bills',{plan_id:1,period:'2026-12',due_date:'2026-12-01',name:'房租',
    amount_minor:100000,category:'house',status:'confirmed',account_id:linked});
  const before=JSON.stringify(store.db.prepare('SELECT * FROM accountTable ORDER BY id').all());
  const report=await new ExpenseForecastService(new RdbForecastRepository(database(store))).forecast(3,'2026-12-30');
  assert.equal(report.historyDays,10);assert.equal(report.historyVariableMinor,10000);assert.equal(report.months[0].totalMinor,131000);
  assert.equal(JSON.stringify(store.db.prepare('SELECT * FROM accountTable ORDER BY id').all()),before);
  store.db.close();
});
