import {test} from 'node:test';
import assert from 'node:assert/strict';
import {selectTransientFrame, TransientFrames} from './transient_frames.mjs';
import {runInNewContext} from 'node:vm';
const sample=(epoch,success,scrollY=0)=>({epoch,url:'http://localhost/docs/slide',
  scrollY,theme:'light',viewport:{w:393,h:852,dpr:2},states:{success}});
const frame=(epoch,width=786,height=1704)=>({metadata:{timestamp:epoch/1000},width,height});
test('selects only full DPR PNG frame timestamp bracketed by matching observed state',()=>{
  const samples=[sample(1000,false),sample(1100,true),sample(1200,true),sample(1300,false)];
  const chosen=selectTransientFrame([frame(1050),frame(1150,393,852),frame(1155),frame(1250)],samples,'success',786,1704);
  assert.equal(chosen.epoch,1155);
  assert.equal(chosen.before.epoch,1100);
  assert.equal(chosen.after.epoch,1200);
});
test('rejects state transition, stale bracket, shifted viewport and unknown timestamp',()=>{
  for(const samples of [[sample(1000,true),sample(1200,false)],
    [sample(1000,true),sample(1500,true)],[sample(1000,true),sample(1200,true,1)]]){
    assert.equal(selectTransientFrame([frame(1100)],samples,'success',786,1704),null);
  }
  assert.equal(selectTransientFrame([frame(NaN)],[sample(1000,true),sample(1200,true)],'success',786,1704),null);
});

test('rejects nonboolean state, duplicate and reversed sample clocks',()=>{
  for(const samples of [[sample(1000,1),sample(1200,true)],
    [sample(1000,true),sample(1000,true),sample(1200,true)],
    [sample(1200,true),sample(1000,true)]]){
    assert.equal(selectTransientFrame([frame(1100)],samples,'success',786,1704),null);
  }
});

test('synthetic page transport retains each real observer read and its interval',async()=>{
  const pending=[];
  let tick=10;
  const win={state:false,x:20};
  const context={window:win,location:{href:'http://fixture'},scrollY:0,
    document:{documentElement:{dataset:{theme:'light'}}},
    innerWidth:393,innerHeight:852,devicePixelRatio:2,
    performance:{timeOrigin:1000,now:()=>tick++},
    requestAnimationFrame:f=>pending.push(f)};
  const cdp={async send(method,args){
    if(method==='Runtime.evaluate')return {result:{value:runInNewContext(args.expression,context)}};
    return {};
  }};
  const inspect=function(id,action){
    if(action==='state')return window.state;
    return {t:performance.now(),stage:true,count:1,previewActive:true,theme:'light',
      rect:{x:window.x,y:100,w:200,h:200},clip:{left:0,top:0,right:393,bottom:852},
      visibleFraction:1,controls:[],text:'fixture',hosts:1,ready:1,canvases:[],
      animations:[],overlay:{}};
  };
  const recorder=new TransientFrames(cdp,async f=>runInNewContext('('+f.toString()+')()',context),
    inspect,'fixture',{success:{state:{}}});
  await recorder.start();
  win.state=true;
  pending.shift()();
  win.x=21;
  pending.shift()();
  await recorder.stop();
  const samples=recorder.trace.samples;
  assert.equal(samples.length,3);
  assert.equal(samples[0].stageObservation,undefined);
  assert.equal(samples[1].stageObservation.rect.x,20);
  assert.equal(samples[2].stageObservation.rect.x,21);
  assert.ok(samples[1].dom);
  assert.equal(samples[2].dom,undefined);
  for(const s of samples.slice(1)){
    assert.ok(s.observationInterval.startT<=s.stageObservation.t);
    assert.ok(s.stageObservation.t<=s.observationInterval.endT);
    assert.equal(s.stageObservation.sourceFrameSha256,null);
    assert.equal(s.stageObservation.rendererReady,null);
  }
});
