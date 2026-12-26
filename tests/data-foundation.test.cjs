// Node 22.13+ and the DevEco SDK's TypeScript compiler; no app dependencies are installed.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { DatabaseSync } = require('node:sqlite');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const sdk = process.env.DEVECO_SDK_HOME;
if (!sdk) throw new Error('Set DEVECO_SDK_HOME to the DevEco Studio sdk directory.');
const ts = require(path.join(sdk, 'default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'));
const root = path.join(__dirname, '../entry/src/main/ets');
const cache = new Map();
let activeStore;
class Predicates {
  constructor(table) { this.table = table; this.parts = []; this.values = []; }
  clause(text) {
    if (this.parts.length && !['(', 'OR'].includes(this.parts.at(-1))) this.parts.push('AND');
    this.parts.push(text); return this;
  }
  equalTo(column, value) { this.values.push(value); return this.clause(`${column} = ?`); }
  beginWrap() { return this.clause('('); }
  endWrap() { this.parts.push(')'); return this; }
  or() { this.parts.push('OR'); return this; }
  like(column, value) { this.values.push(value); return this.clause(`${column} LIKE ?`); }
  where() { return this.parts.length ? ' WHERE ' + this.parts.join(' ') : ''; }
}
class Rows {
  constructor(rows) { this.rows = rows; this.rowCount = rows.length; this.index = -1; this.columns = Object.keys(rows[0] || {}); }
  goToFirstRow() { this.index = 0; return this.rows.length > 0; }
  goToNextRow() { return ++this.index < this.rows.length; }
  getColumnIndex(column) { return column; }
  value(column) { return this.rows[this.index][typeof column === 'number' ? this.columns[column] : column]; }
  getLong(column) { return Number(this.value(column)); }
  getDouble(column) { return Number(this.value(column)); }
  getString(column) { return String(this.value(column)); }
  close() {}
}
class Store {
  constructor(db = new DatabaseSync(':memory:')) { this.db = db; }
  beginTransaction() { this.db.exec('BEGIN'); }
  commit() { this.db.exec('COMMIT'); }
  rollBack() { this.db.exec('ROLLBACK'); }
  async executeSql(sql, values = []) {
    if (this.failSQL && sql.startsWith(this.failSQL)) throw new Error('Injected migration failure');
    this.db.prepare(sql).run(...values);
  }
  async querySql(sql, values = []) { return new Rows(this.db.prepare(sql).all(...values)); }
  async query(predicates, columns = ['*']) {
    return this.querySql(`SELECT ${columns.join(',')} FROM ${predicates.table}${predicates.where()}`, predicates.values);
  }
  async insert(table, values) {
    const keys = Object.keys(values);
    const result = this.db.prepare(`INSERT INTO ${table} (${keys.join(',')}) VALUES (${keys.map(() => '?').join(',')})`).run(...keys.map(k => values[k]));
    return Number(result.lastInsertRowid);
  }
  async update(values, predicates) {
    const keys = Object.keys(values);
    return this.db.prepare(`UPDATE ${predicates.table} SET ${keys.map(k => `${k} = ?`).join(',')}${predicates.where()}`)
      .run(...keys.map(k => values[k]), ...predicates.values).changes;
  }
}
const kit = { relationalStore: { SecurityLevel: { S1: 1 }, RdbPredicates: Predicates } };
class RdbAdapter {
  constructor() {}
  getRdbStore(callback) { callback(); }
  query(predicates, callback) { activeStore.query(predicates).then(callback); }
  insertData(values, callback) { activeStore.insert('accountTable', values).then(callback); }
  updateData(predicates, values, callback) { activeStore.update(values, predicates).then(count => callback(count > 0)); }
}
function load(relative) {
  const filename = path.resolve(root, relative);
  if (cache.has(filename)) return cache.get(filename);
  if (filename === path.join(root, 'common/database/Rdb.ets')) return { default: RdbAdapter };
  const exports = {};
  const code = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText;
  vm.runInNewContext(code, { exports, Date, Number, console, $r: value => value,
    require: name => name === '@kit.ArkData' ? kit : load(path.resolve(path.dirname(filename), name + '.ets')) }, { filename });
  cache.set(filename, exports); return exports;
}
const { Money } = load('common/utils/Money.ets');
const { LedgerDate } = load('features/ledger/domain/LedgerDate.ets');
const { DatabaseSchema } = load('common/database/DatabaseSchema.ets');
const AccountTable = load('common/database/tables/AccountTable.ets').default;
const { RdbStatisticsRepository } = load('features/ledger/data/RdbStatisticsRepository.ets');
const { RdbForecastRepository } = load('features/forecast/data/RdbForecastRepository.ets');
const { RdbBillRepository } = load('features/recurring/data/RdbBillRepository.ets');
function database(store) {
  return { run: operation => operation(store), transaction: async operation => {
    store.beginTransaction(); try { const result = await operation(store); store.commit(); return result; }
    catch (error) { store.rollBack(); throw error; }
  } };
}
function legacy() {
  const store = new Store();
  store.db.exec(`CREATE TABLE accountTable(id INTEGER PRIMARY KEY AUTOINCREMENT, accountType INTEGER, typeText TEXT, amount INTEGER, time TEXT);
    INSERT INTO accountTable VALUES (2,0,'foods',18.50,'2026-12-1 星期二'),(4,0,'foods',0.29,'2026-12-03'),
    (6,1,'income',1000,'2026-11-1 星期日'),(9,0,'games',25,'bad historical date'),(50,0,'foods',1,'2026-1-1');
    DELETE FROM accountTable WHERE id=50;`);
  return store;
}

test('yuan input converts exactly to cents and validates limits', () => {
  for (const [text, minor] of [['18.50',1850],['0.01',1],['0.29',29],['1.1',110],['9999999.99',999999999]]) {
    assert.equal(Money.parse(text), minor); assert.equal(Money.parse(Money.format(minor)), minor);
  }
  for (const text of ['0','-1','1.005','1e2','NaN','Infinity','01','10000000','']) assert.throws(() => Money.parse(text));
  assert.equal(Money.format(10 + 20), '0.30');
  assert.equal(Money.fromLegacyYuan('10000000'), 1000000000);
});
test('date storage is canonical and captions still understand legacy dates', () => {
  assert.equal(LedgerDate.storage(LedgerDate.parse('2026-1-2 星期五')), '2026-01-02');
  assert.equal(LedgerDate.caption('2026-01-02'), '2026年1月2日 星期五');
  assert.equal(LedgerDate.parse('2026-2-29'), undefined);
  assert.equal(LedgerDate.storage(LedgerDate.parse('2024-2-29')), '2024-02-29');
});
test('legacy migration preserves cents, IDs, invalid date text, links and deleted high IDs', async () => {
  const store = legacy();
  // Existing associations and exclusions must survive the ledger rebuild.
  await DatabaseSchema.ensure(store); // Build related tables and migrate.
  assert.deepEqual(store.db.prepare('SELECT id,amount_minor,time FROM accountTable ORDER BY id').all().map(row => ({...row})), [
    { id:2,amount_minor:1850,time:'2026-12-01' }, { id:4,amount_minor:29,time:'2026-12-03' },
    { id:6,amount_minor:100000,time:'2026-11-01' }, { id:9,amount_minor:2500,time:'bad historical date' }]);
  assert.equal(await store.insert('accountTable', { accountType:0,typeText:'foods',amount_minor:1,time:'2026-12-04' }),51);
  assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM schema_migrations').get().n,1);
  store.db.close();
});
test('reopening the same file never converts amounts a second time', async () => {
  const directory = fs.mkdtempSync(path.join(require('node:os').tmpdir(),'knowsurplus-test-'));
  const file = path.join(directory,'ledger.db');
  try {
    const store = new Store(new DatabaseSync(file));
    await DatabaseSchema.ensure(store);
    await store.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:1850,time:'2026-12-01'});
    store.db.close();
    const reopened = new Store(new DatabaseSync(file)); await DatabaseSchema.ensure(reopened);
    assert.equal(reopened.db.prepare('SELECT amount_minor FROM accountTable').get().amount_minor,1850);
    reopened.db.close();
  } finally {
    assert.equal(path.dirname(path.resolve(directory)), path.resolve(require('node:os').tmpdir()));
    assert.ok(path.basename(directory).startsWith('knowsurplus-test-'));
    fs.rmSync(directory,{recursive:true,force:true});
  }
});
test('failed migration rolls back even after replacing the old table', async () => {
  const store = legacy(); store.failSQL = 'ALTER TABLE';
  await assert.rejects(DatabaseSchema.ensure(store),/Injected/);
  assert.equal(store.db.prepare('SELECT amount FROM accountTable WHERE id=2').get().amount,18.5);
  assert.equal(store.db.prepare("SELECT COUNT(*) AS n FROM sqlite_master WHERE name='accountTable_v1'").get().n,0);
  store.failSQL = ''; await DatabaseSchema.ensure(store);
  assert.equal(store.db.prepare('SELECT amount_minor FROM accountTable WHERE id=2').get().amount_minor,1850);
  store.db.close();
});
test('unconvertible historical amounts leave the original data unchanged', async () => {
  const store = legacy(); store.db.exec('UPDATE accountTable SET amount=1.005 WHERE id=2');
  await assert.rejects(DatabaseSchema.ensure(store),/账目 2/);
  assert.equal(store.db.prepare('SELECT amount FROM accountTable WHERE id=2').get().amount,1.005);
  store.db.close();
});
test('empty legacy table retains the historical AUTOINCREMENT sequence', async () => {
  const store = legacy(); store.db.exec('DELETE FROM accountTable');
  await DatabaseSchema.ensure(store);
  assert.equal(await store.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:1,time:'2026-12-01'}),51);
  store.db.close();
});
test('decimal entry insert, edit, monthly search, statistics and forecast all use cents', async () => {
  const store = new Store(); await DatabaseSchema.ensure(store); activeStore = store;
  const table = new AccountTable();
  const draft = {id:0,accountType:0,typeText:'foods',amountMinor:Money.parse('18.50'),time:'2026-12-1 星期二'};
  const id = await new Promise(resolve => table.insertData(draft,resolve));
  await store.insert('accountTable',{accountType:0,typeText:'foods',amount_minor:1850,time:'2026-11-01'});
  let entries = await new Promise(resolve => table.query(1850,resolve,false,2026,12));
  assert.equal(entries.length,1); assert.equal(entries[0].time,'2026-12-01');
  assert.equal(entries[0].amountMinor,1850);
  assert.equal(await new Promise(resolve => table.updateData({...draft,id,amountMinor:29},resolve)),true);
  const stats = await new RdbStatisticsRepository(database(store)).read(2026,12);
  assert.equal(stats.summary.expenseMinor,29); assert.equal(stats.categories[0].amountMinor,29);
  assert.equal(stats.annual[11].expenseMinor,29);
  const forecast = await new RdbForecastRepository(database(store)).read();
  assert.equal(forecast.expenses.find(item => item.id === id).amountMinor,29);
  assert.throws(() => table.insertData({...draft,amountMinor:0.29},()=>{}));
  await assert.rejects(store.insert('accountTable',{amount_minor:0.5}), /CHECK/);
  store.db.close();
});
test('migration keeps existing recurring account links and forecast exclusions', async () => {
  const store = legacy();
  // Build existing related tables using a fresh store's schema first.
  const fresh = new Store(); await DatabaseSchema.ensure(fresh);
  for (const name of ['recurring_plans','recurring_bills','forecast_exclusions']) {
    store.db.exec(fresh.db.prepare('SELECT sql FROM sqlite_master WHERE name=?').get(name).sql);
  }
  await store.insert('recurring_bills',{plan_id:1,period:'2026-12',due_date:'2026-12-01',name:'会员',amount_minor:1850,category:'foods',status:'confirmed',account_id:2});
  await store.insert('forecast_exclusions',{account_id:4});
  await DatabaseSchema.ensure(store);
  const data = await new RdbForecastRepository(database(store)).read();
  assert.equal(data.expenses.find(row => row.id===2).recurring,true);
  assert.equal(data.expenses.find(row => row.id===4).excluded,true);
  store.db.close(); fresh.db.close();
});
test('recurring decimal bill confirms once in cents with canonical date', async () => {
  const store = new Store(); await DatabaseSchema.ensure(store);
  const id = await store.insert('recurring_bills',{plan_id:1,period:'2026-12',due_date:'2026-12-03',name:'会员',amount_minor:1850,category:'games',status:'pending',account_id:0});
  const repo = new RdbBillRepository(database(store)); await repo.confirm(id); await repo.confirm(id);
  const rows = store.db.prepare('SELECT amount_minor,time FROM accountTable').all();
  assert.equal(rows.length,1); assert.equal(rows[0].amount_minor,1850); assert.equal(rows[0].time,'2026-12-03');
  store.db.close();
});
test('month and amount filters retain ascending date/ID order and exclude other years', async () => {
  const store = new Store(); await DatabaseSchema.ensure(store); activeStore = store;
  for (const row of [
    {id:1,time:'2026-01-03',amount_minor:30}, {id:2,time:'2026-1-2',amount_minor:30},
    {id:3,time:'2026-01-03',amount_minor:30}, {id:4,time:'2026-01-03',amount_minor:50},
    {id:5,time:'2026-11-01',amount_minor:30}, {id:6,time:'2025-01-01',amount_minor:30}
  ]) await store.insert('accountTable',{accountType:0,typeText:'foods',...row});
  const table = new AccountTable();
  const entries = await new Promise(resolve => table.query(30,resolve,false,2026,1));
  assert.deepEqual(Array.from(entries,row=>row.id),[2,1,3]);
  const empty = await new Promise(resolve => table.query(0,resolve,true,2026,2));
  assert.equal(empty.length,0); store.db.close();
});
test('page search converts yuan text to cents and preserves stale-response protection', () => {
  const source = fs.readFileSync(path.join(root,'pages/MainPage.ets'),'utf8');
  const methods = source.slice(source.indexOf('  private loadAccounts()'),source.indexOf('  private saveAccount('));
  const exports = {};
  const code = ts.transpileModule('export class Page {\n'+methods+'\n}',{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
  }).outputText;
  vm.runInNewContext(code,{exports,Money,LedgerDate});
  const page = new exports.Page();
  const requests = [];
  Object.assign(page,{listRevision:0,searchText:'18.50',accounts:[],selectedAccounts:[],isEdit:false,
    statistics:{year:2026,month:12,selectMonth(year,month){this.year=year;this.month=month;},refresh(){}},
    table:{query(amount,callback,isAll,year,month){requests.push({amount,callback,isAll,year,month});}}});
  page.loadAccounts(); assert.equal(requests[0].amount,1850); assert.equal(requests[0].month,12);
  page.selectMonth(2027,1); requests[1].callback([{id:2}]); requests[0].callback([{id:1}]);
  assert.equal(page.accounts[0].id,2);
  page.afterSaved({time:'2026-11-01'}); assert.equal(requests[2].month,11); assert.equal(requests[2].isAll,true);
  page.searchText='1.005'; page.loadAccounts(); assert.equal(requests.length,3); assert.ok(page.message);
});
