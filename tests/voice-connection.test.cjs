const {test}=require('node:test');
const assert=require('node:assert/strict');
const {fs,path,vm,ts,root,load}=require('./support/arkts-sqlite.cjs');
const {AssistantValidation}=load('features/assistant/domain/AssistantValidation.ets');
function checkFixture(response){
  const exports={};let destroyed=0,options,url;
  const http={RequestMethod:{GET:'GET'},HttpDataType:{STRING:1},createHttp:()=>({
    request:async(u,o)=>{url=u;options=o;if(response instanceof Error)throw response;return response},destroy:()=>destroyed++})};
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(root,'features/voice/data/VoiceServiceCheck.ets'),'utf8'),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
    {exports,Observed:x=>x,require:n=>n==='@kit.NetworkKit'?{http}:{AssistantValidation}});
  return {model:new exports.VoiceServiceCheck(),get destroyed(){return destroyed},get url(){return url},get options(){return options}};
}
const connection={serverUrl:'http://127.0.0.1:8765',accessToken:''};
test('device health check confirms configured ASR and uses bounded noncached GET',async()=>{
  const f=checkFixture({responseCode:200,result:JSON.stringify({status:'ok',configured:true,speech:{configured:true}})});
  await f.model.check(connection);assert.match(f.model.message,/连接正常/);assert.equal(f.url,connection.serverUrl+'/health');
  assert.equal(f.options.usingCache,false);assert.equal(f.options.readTimeout,4000);assert.equal(f.destroyed,1);assert.equal(f.model.busy,false);
});
test('loopback failure explains reverse forwarding; remote failure explains HTTPS connectivity',async()=>{
  const f=checkFixture(new Error('refused'));await f.model.check(connection);assert.match(f.model.message,/8765 反向转发/);assert.equal(f.destroyed,1);
  await f.model.check({serverUrl:'https://voice.example.com',accessToken:''});assert.match(f.model.message,/HTTPS/);
});
test('health check distinguishes missing ASR model and missing DeepSeek configuration',async()=>{
  const f=checkFixture({responseCode:200,result:JSON.stringify({status:'ok',configured:true,speech:{configured:false}})});
  await f.model.check(connection);assert.match(f.model.message,/模型未配置/);
  const g=checkFixture({responseCode:200,result:JSON.stringify({status:'ok',configured:false,speech:{configured:true}})});
  await g.model.check(connection);assert.match(g.model.message,/DeepSeek 密钥未配置/);
});
