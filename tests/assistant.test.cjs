const {test}=require('node:test');const assert=require('node:assert/strict');
const {load,Store,DatabaseSchema,AccountTable,setActiveStore}=require('./support/arkts-sqlite.cjs');
const {RdbAssistantRepository}=load('features/assistant/data/RdbAssistantRepository.ets');
const {AssistantValidation}=load('features/assistant/domain/AssistantValidation.ets');
const {AssistantViewModel}=load('features/assistant/presentation/AssistantViewModel.ets');
const {DatabaseConnection}=load('common/database/DatabaseConnection.ets');
function session(){return {batchId:'text_batch_123',text:'午饭18.50，打车20',referenceDate:'2026-12-27',mode:'test',warnings:[],entries:[
 {id:'1',accountType:0,category:'foods',amountText:'18.50',date:'2026-12-26',note:'午饭',selected:true,issues:[]},
 {id:'2',accountType:0,category:'travel',amountText:'20.00',date:'2026-12-27',note:'打车',selected:true,issues:[]}]};}
async function setup(){const store=new Store();setActiveStore(store);const connection=new DatabaseConnection();connection.configure({});
 await connection.run(async()=>{});return {store,repo:new RdbAssistantRepository(connection)};}
test('assistant schema upgrade keeps ledger IDs and amounts, initializes notes',async()=>{
 const store=new Store();store.db.exec("CREATE TABLE accountTable(id INTEGER PRIMARY KEY AUTOINCREMENT,accountType INTEGER,typeText TEXT,amount_minor INTEGER,time TEXT);INSERT INTO accountTable VALUES(4,0,'foods',1850,'2026-12-01');CREATE TABLE schema_migrations(version INTEGER PRIMARY KEY);INSERT INTO schema_migrations VALUES(1)");
 await DatabaseSchema.ensure(store);assert.equal(store.db.prepare('SELECT amount_minor FROM accountTable').get().amount_minor,1850);
 assert.equal(store.db.prepare('SELECT note FROM accountTable').get().note,'');await DatabaseSchema.ensure(store);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM schema_migrations').get().n,2);store.db.close();
});
test('draft restore does not write ledger and discard never creates records',async()=>{
 const {store,repo}=await setup();await repo.saveDraft(session());assert.equal((await repo.loadDraft()).entries.length,2);
 assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);await repo.discardDraft();assert.equal(await repo.loadDraft(),undefined);store.db.close();
});
test('confirm is atomic and concurrent retries import each selected entry once',async()=>{
 const {store,repo}=await setup();const draft=session();const [a,b]=await Promise.all([repo.importEntries(draft),repo.importEntries(draft)]);
 assert.deepEqual(Array.from(a),Array.from(b));assert.equal(a.length,2);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,2);
 assert.equal(store.db.prepare('SELECT SUM(amount_minor) AS n FROM accountTable').get().n,3850);
 assert.equal(store.db.prepare('SELECT source FROM accountTable LIMIT 1').get().source,'assistant');
 draft.entries[0].amountText='100';await assert.rejects(repo.importEntries(draft),/已入账/);store.db.close();
});
test('failed batch rolls back every record and can retry with the same ID',async()=>{
 const {store,repo}=await setup();const insert=store.insert.bind(store);let n=0;
 store.insert=async(table,value,...args)=>{if(table==='accountTable'&&++n===2)throw new Error('disk failure');return insert(table,value,...args);};
 await assert.rejects(repo.importEntries(session()),/disk/);assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);
 assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM assistant_batches').get().n,0);store.insert=insert;await repo.importEntries(session());store.db.close();
});
test('incomplete drafts cannot be committed; deselected drafts are skipped',async()=>{
 const {store,repo}=await setup();const draft=session();draft.entries[0].amountText='';
 assert.throws(()=>repo.importEntries(draft));draft.entries[0].selected=false;assert.equal((await repo.importEntries(draft)).length,1);store.db.close();
});
test('manual editing retains assistant notes and source',async()=>{
 const {store,repo}=await setup();const ids=await repo.importEntries(session());setActiveStore(store);const table=new AccountTable();
 await new Promise(resolve=>table.updateData({id:ids[0],accountType:0,typeText:'foods',amountMinor:2000,time:'2026-12-26'},resolve));
 const row=store.db.prepare('SELECT note,source FROM accountTable WHERE id=?').get(ids[0]);assert.equal(row.note,'午饭');assert.equal(row.source,'assistant');store.db.close();
});
test('response and connection validation reject malformed or unsafe fields',()=>{
 assert.throws(()=>AssistantValidation.response('{}','batch_123','text','2026-12-27'));
 for(const url of ['http://example.com','https://user:password@example.com','file:///test'])assert.throws(()=>AssistantValidation.connection({serverUrl:url,accessToken:''}));
 const draft=session();draft.entries[0].accountType=1;assert.throws(()=>AssistantValidation.entries(draft));
 draft.entries[0].category='income';draft.entries[0].date='2026-02-29';assert.throws(()=>AssistantValidation.entries(draft));
});
test('ViewModel parse never commits; confirmation and restoration recognize saved batches',async()=>{
 const {store,repo}=await setup();const model=new AssistantViewModel({parse:async()=>session()},repo);model.text='午饭18.50';
 await model.parse();assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,0);
 await model.confirm();await model.confirm();assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,2);
 const restored=new AssistantViewModel({},repo);await restored.restore();assert.equal(restored.saved,true);await restored.discard();assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM accountTable').get().n,2);store.db.close();
});
