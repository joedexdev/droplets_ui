import assert from 'node:assert/strict';
import test from 'node:test';
import { runCatalogInteraction } from './catalog_interactions.mjs';

// Synthetic transport tests: model the pinned engine's actual disabled
// incrementable DOM proxy in pointer mode. No browser/runtime claim.
function fixture({focusWorks=true,proxyOwner=true,wrongEndpoint=false,staleNativeValues=false,missingStageEndpoint=false}={}){
  let start=20,end=70,selected=null,focus=false,pointerMode=false;
  const inputs=[];
  const row=(name,role,id,properties={})=>({name,role,backendDOMNodeId:id,properties});
  const api={
    viewport:{width:1200,height:900},
    articleOptions:{scrollAttempts:0},
    async axNames(){
      return [...await api.stageAXNames(),row('Range keyboard focus active','generic',99),
        ...(missingStageEndpoint?[row('', 'slider',2,{disabled:pointerMode})]:[])];
    },
    async stageAXNames(){return [row('', 'slider',1,{disabled:pointerMode}),
      ...(missingStageEndpoint?[]:[row('', 'slider',2,{disabled:pointerMode})]),
      row('Range keyboard focus '+(focus?'active':'inactive'),'generic',3),
      row(`${start} – ${end}`,'StaticText',4)];},
    page:{async send(method,args){
      if(method==='DOM.resolveNode')return {object:{objectId:String(args.backendNodeId)}};
      if(method==='Runtime.callFunctionOn')return {result:{value:(args.objectId==='1'?(staleNativeValues?20:start):(staleNativeValues?70:end))+'%'}};
      if(method==='Input.dispatchMouseEvent'&&args.type==='mousePressed'){
        selected=args.x<500?'start':'end';pointerMode=true;focus=focusWorks;
      }
      if(method==='Input.dispatchKeyEvent'&&args.type==='rawKeyDown'){
        inputs.push(args.key);
        if((selected==='start')!==wrongEndpoint)start+=5;else end+=5;
      }
      return {};
    }},
    async nodeRect(n){
      const x=n.backendDOMNodeId===1?400:600;
      return {left:x-24,right:x+24,top:300,bottom:348,width:48,height:48,
        geometryWitness:proxyOwner?{kind:'flutter-semantic-incrementable-owner',inputDisabled:pointerMode}:null};
    },
    visibleRect(){return true;},async pause(){},async wheel(){},
    async until(label,observe){const result=await observe();if(!result)throw Error('Timed out: '+label);return result;},
    async screenshot(){return {sha256:'fixture'};},
  };
  return {inputs,run:()=>runCatalogInteraction(api,{asset:'lib/catalog_demos/range_demo.dart',prefix:'range-fixture'})};
}

test('range keeps exact endpoint callbacks and framework focus despite disabled DOM proxies',async()=>{
  const {run,inputs}=fixture();const result=await run();
  assert.equal(result.status,'state-witnessed');
  assert.deepEqual(inputs,['ArrowRight','ArrowRight']);
  assert.equal(JSON.parse(result.steps[1].after[0]).name,'25 – 70');
  assert.equal(JSON.parse(result.steps[3].after[0]).name,'25 – 75');
  assert.equal(result.steps[2].target.node.properties.disabled,true);
  assert.ok(result.steps[1].focusWitness.length);
  assert.deepEqual(result.steps[1].nativeEndpointsBefore.map(n=>n.valueText),['20%','70%']);
  assert.deepEqual(result.steps[1].nativeEndpointsAfter.map(n=>n.valueText),['25%','70%']);
  assert.deepEqual(result.steps[3].nativeEndpointsAfter.map(n=>n.valueText),['25%','75%']);
});

test('stale outside-stage focus does not authorize a key',async()=>{
  const {run,inputs}=fixture({focusWorks:false});const result=await run();
  assert.equal(result.status,'partial');assert.equal(inputs.length,0);
  assert.match(result.steps[0].error,/start-focus/);
});

test('disabled node without actual owner geometry cannot become a pointer target',async()=>{
  const {run,inputs}=fixture({proxyOwner:false});const result=await run();
  assert.equal(result.status,'partial');assert.equal(inputs.length,1);
  assert.match(result.steps[2].error,/No unique visible semantic target/);
});

test('framework focus is insufficient if the real endpoint callback is wrong',async()=>{
  const {run,inputs}=fixture({wrongEndpoint:true});const result=await run();
  assert.equal(result.status,'partial');assert.equal(inputs.length,1);
  assert.match(result.steps[1].error,/start-step/);
});

test('correct callback text cannot substitute for stale native endpoint values',async()=>{
  const {run,inputs}=fixture({staleNativeValues:true});const result=await run();
  assert.equal(result.status,'partial');assert.equal(inputs.length,1);
  assert.match(result.steps[1].error,/native endpoint values after start-step/);
});

test('a whole-page slider outside current stage cannot supply the missing endpoint',async()=>{
  const {run,inputs}=fixture({missingStageEndpoint:true});const result=await run();
  assert.equal(result.status,'partial');assert.equal(inputs.length,0);
  assert.match(result.steps[1].error,/native endpoint values before start-step/);
});
