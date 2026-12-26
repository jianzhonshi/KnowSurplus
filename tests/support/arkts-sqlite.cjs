// Node 22.13+ and the DevEco SDK's TypeScript compiler; no app dependencies are installed.
const { DatabaseSync } = require('node:sqlite');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const sdk = process.env.DEVECO_SDK_HOME;
if (!sdk) throw new Error('Set DEVECO_SDK_HOME to the DevEco Studio sdk directory.');
const ts = require(path.join(sdk, 'default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'));
const root = path.join(__dirname, '../../entry/src/main/ets');
const cache = new Map();
let activeStore;
class Predicates {
  constructor(table) { this.table = table; this.parts = []; this.values = []; this.orders = []; this.limit = 0; }
  clause(text) {
    if (this.parts.length && !['(', 'OR'].includes(this.parts.at(-1))) this.parts.push('AND');
    this.parts.push(text); return this;
  }
  equalTo(column, value) { this.values.push(value); return this.clause(`${column} = ?`); }
  beginWrap() { return this.clause('('); }
  endWrap() { this.parts.push(')'); return this; }
  or() { this.parts.push('OR'); return this; }
  like(column, value) { this.values.push(value); return this.clause(`${column} LIKE ?`); }
  notEqualTo(column,value) { this.values.push(value); return this.clause(`${column} != ?`); }
  orderByAsc(column) { this.orders.push(`${column} ASC`); return this; }
  orderByDesc(column) { this.orders.push(`${column} DESC`); return this; }
  limitAs(value) { this.limit = value; return this; }
  suffix() { return (this.orders.length ? ' ORDER BY '+this.orders.join(',') : '') + (this.limit ? ' LIMIT '+this.limit : ''); }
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
    return this.querySql(`SELECT ${columns.join(',')} FROM ${predicates.table}${predicates.where()}${predicates.suffix()}`, predicates.values);
  }
  async insert(table, values, conflict) {
    const keys = Object.keys(values);
    const result = this.db.prepare(`INSERT ${conflict === 1 ? 'OR IGNORE ' : ''}INTO ${table} (${keys.join(',')}) VALUES (${keys.map(() => '?').join(',')})`).run(...keys.map(k => values[k]));
    return Number(result.lastInsertRowid);
  }
  async delete(predicates) {
    return this.db.prepare(`DELETE FROM ${predicates.table}${predicates.where()}`).run(...predicates.values).changes;
  }
  async update(values, predicates) {
    const keys = Object.keys(values);
    return this.db.prepare(`UPDATE ${predicates.table} SET ${keys.map(k => `${k} = ?`).join(',')}${predicates.where()}`)
      .run(...keys.map(k => values[k]), ...predicates.values).changes;
  }
}
const kit = { relationalStore: { SecurityLevel: { S1: 1 }, RdbPredicates: Predicates, ConflictResolution: { ON_CONFLICT_IGNORE: 1 }, getRdbStore: async () => activeStore } };
class RdbAdapter {
  constructor() {}
  getRdbStore(callback) { callback(); }
  query(predicates, callback, onError) { activeStore.query(predicates).then(callback, onError); }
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
  vm.runInNewContext(code, { exports, Date, Number, console, Observed: target => target, $r: value => value,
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


module.exports = { fs,path,vm,ts,root,load,Store,Rows,Predicates,kit,database,legacy,Money,LedgerDate,DatabaseSchema,AccountTable,RdbStatisticsRepository,RdbForecastRepository,RdbBillRepository, setActiveStore(store) { activeStore=store; } };
