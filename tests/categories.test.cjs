const {test}=require('node:test');const assert=require('node:assert/strict');
const {load,Store,setActiveStore}=require('./support/arkts-sqlite.cjs');
const {Categories,BUILTIN_CATEGORIES}=load('common/categories/Categories.ets');
const {CategoryRepository}=load('common/categories/CategoryRepository.ets');
const {DatabaseConnection}=load('common/database/DatabaseConnection.ets');
const {RdbAssistantRepository}=load('features/assistant/data/RdbAssistantRepository.ets');
const {RdbAnalysisRepository}=load('features/analysis/data/RdbAnalysisRepository.ets');
test('preset expansion preserves keys and custom names validate income and expense separately',()=>{
 assert.equal(BUILTIN_CATEGORIES.filter(c=>c.accountType===0).length,19);assert.equal(BUILTIN_CATEGORIES.filter(c=>c.accountType===1).length,6);
 for(const key of ['foods','snacks','fuel','travel','games','pets'])assert.equal(Categories.valid(key,0),true);
 assert.equal(Categories.custom(' 餐饮 ',0).key,'foods');assert.notEqual(Categories.custom('露营',0).key,Categories.custom('露营',1).key);
 for(const name of ['', ' ', 'x'.repeat(17), 'a:b', 'a\nb'])assert.throws(()=>Categories.custom(name,0));
 assert.equal(Categories.valid('custom:0:露营',1),false);assert.equal(Categories.label('custom:0:露营'),'露营');
});
async function setup(){const store=new Store();setActiveStore(store);const db=new DatabaseConnection();db.configure({});await db.run(async()=>{});return {store,db};}
test('custom category is persistent and concurrent identical additions deduplicate without changing ledger',async()=>{
 const {store,db}=await setup();const repo=new CategoryRepository(db);
 const [a,b]=await Promise.all([repo.add('露营',0),repo.add(' 露营 ',0)]);assert.equal(a.key,b.key);
 const saved=await new CategoryRepository(db).list();assert.equal(saved.filter(c=>c.key===a.key).length,1);
 assert.equal(store.db.prepare('select count(*) as n from accountTable').get().n,0);store.db.close();
});
test('custom category confirmation and analysis preserve exact classification and amounts',async()=>{
 const {store,db}=await setup();const key=(await new CategoryRepository(db).add('露营',0)).key;
 await new RdbAssistantRepository(db).importEntries({batchId:'custom_batch_123',text:'合成测试',referenceDate:'2026-12-28',mode:'test',warnings:[],entries:[
 {id:'1',accountType:0,category:key,amountText:'12.50',date:'2026-12-28',note:'',selected:true,issues:[]}]});
 const report=await new RdbAnalysisRepository(db).read({kind:'categories',startDate:'2026-12-01',endDate:'2026-12-31',accountType:0,category:key,minMinor:0,maxMinor:0,minOperator:'gte',maxOperator:'lte',clarification:''});
 assert.equal(report.count,1);assert.equal(report.expenseMinor,1250);assert.equal(report.categories[0].category,key);assert.equal(report.records[0].typeText,key);store.db.close();
});
test('registry write failure does not corrupt existing categories and can retry',async()=>{
 const {store,db}=await setup();const repo=new CategoryRepository(db);await repo.add('露营',0);
 const execute=store.executeSql.bind(store);store.executeSql=async(sql,args)=>{if(sql.includes('INSERT OR REPLACE INTO assistant_state'))throw Error('disk failure');return execute(sql,args);};
 await assert.rejects(repo.add('摄影',0),/disk failure/);store.executeSql=execute;
 assert.equal((await repo.list()).some(c=>c.label==='摄影'),false);await repo.add('摄影',0);store.db.close();
});
