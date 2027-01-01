const {test}=require('node:test');
const assert=require('node:assert/strict');
const {load}=require('./support/arkts-sqlite.cjs');
const {VoiceViewModel}=load('features/voice/presentation/VoiceViewModel.ets');
const {HomeVoiceFlow}=load('features/voice/presentation/HomeVoiceFlow.ets');
function fixture(){
  let listener,id,finishes=0,parses=0;
  const platform={supported:()=>true,unavailableReason:()=>'',authorize:async()=>true,resultTimeout:()=>120000,
    create:async l=>{listener=l;return {start:x=>{id=x;l.onStart(x)},finish:()=>finishes++,cancel(){},shutdown(){}}}};
  const voice=new VoiceViewModel(platform,{after:()=>1,clear(){}});
  const assistant={busy:false,saved:false,text:'',restore:async()=>{},parse:async()=>{parses++}};
  const flow=new HomeVoiceFlow(voice,assistant);
  return {voice,assistant,flow,result:(text)=>listener.onResult(id,text,true),complete:()=>listener.onComplete(id),
    error:()=>listener.onError(id,1,'测试识别失败'),get finishes(){return finishes},get parses(){return parses}};
}
const tick=()=>new Promise(setImmediate);
test('home release waits for transcription, auto parses once, and never opens a separate page',async()=>{
  const f=fixture();f.flow.begin();await tick();assert.equal(f.voice.phase,'listening');assert.equal(f.flow.visible,true);
  const pending=f.flow.release();await f.flow.release();assert.equal(f.finishes,1);assert.equal(f.parses,0);assert.equal(f.flow.processing,true);
  f.result('午饭十八块五');f.complete();await pending;
  assert.equal(f.assistant.text,'午饭十八块五');assert.equal(f.parses,1);assert.equal(f.flow.processing,false);
});
test('closing while transcribing ignores late recognition and permits another hold',async()=>{
  const f=fixture();f.flow.begin();await tick();const pending=f.flow.release();f.flow.close();f.result('迟到文字');f.complete();await pending;
  assert.equal(f.parses,0);assert.equal(f.flow.visible,false);f.flow.begin();await tick();assert.equal(f.voice.phase,'listening');f.flow.close();
});
test('silence or failed partial recognition does not call the parser',async()=>{
  for(const failed of [false,true]){
    const f=fixture();f.flow.begin();await tick();const pending=f.flow.release();
    if(failed){f.result('不完整');f.error()}else f.complete();await pending;assert.equal(f.parses,0);f.flow.close();
  }
});
test('a completed automatic recording limit is consumed on release',async()=>{
  const f=fixture();f.flow.begin();await tick();f.voice.finish();f.result('早餐五元');f.complete();await f.flow.release();
  assert.equal(f.parses,1);assert.equal(f.assistant.text,'早餐五元');
});
test('pending drafts are shown without recording over them',async()=>{
  const f=fixture();f.assistant.session={entries:[{}]};f.flow.begin();await tick();await f.flow.release();
  assert.equal(f.voice.phase,'idle');assert.equal(f.parses,0);assert.equal(f.flow.visible,true);
});
test('release before permission completes cannot start a delayed recording',async()=>{
  const f=fixture();f.flow.begin();await f.flow.release();await tick();assert.equal(f.voice.active,false);assert.equal(f.parses,0);
});
