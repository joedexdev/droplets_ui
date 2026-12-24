import assert from 'node:assert/strict';
import test from 'node:test';
import {runCatalogInteraction} from './catalog_interactions.mjs';

// Transport fixture only: verify sample requests and independent witness
// matching. It does not attest browser geometry, pixels or optical motion.
function fixture({activate=true}={}) {
  const asset='lib/catalog_variants/button_clear_demo.dart';
  let playing=false, held=false;
  const captures=[];
  const nodes=()=>[{name:playing?'Pause':'Play',role:'button',
    backendDOMNodeId:1,properties:{}}];
  const api={viewport:{width:1200,height:900},
    axNames:async()=>nodes(),
    page:{async send(method,params){
      if(method!=='Input.dispatchMouseEvent')throw Error('Unexpected fixture method '+method);
      if(params.type==='mousePressed')held=true;
      if(params.type==='mouseReleased'){
        if(held&&activate)playing=!playing;
        held=false;
      }
      return {};
    }},
    nodeRect:async()=>({left:300,top:200,right:400,bottom:248,width:100,height:48}),
    visibleRect:()=>true,pause:async()=>{},
    async until(label,observe){const actual=await observe();if(!actual)throw Error('Timed out: '+label);return actual;},
    async screenshot(name,sample){
      captures.push({name,sample,held,rows:sample.sampleWitness?.(nodes())??null});
      return {sha256:'fixture-only'};
    },
  };
  return {captures,asset,run:()=>runCatalogInteraction(api,{asset,prefix:'fixture-clear'})};
}

test('baseline, held and post-action requests preserve independent AX samples',async()=>{
  const {captures,asset,run}=fixture();
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  assert.deepEqual(captures.map(c=>c.sample.sampleKind),['baseline','held','post-action','post-action']);
  assert.ok(captures.every(c=>c.sample.asset===asset&&c.sample.prefix==='fixture-clear'));
  assert.equal(captures[0].sample.requestedPhase,null);
  assert.equal(captures[1].sample.requestedPhase,'press-release');
  assert.equal(captures[1].held,true);
  assert.deepEqual(captures[1].rows,[]);
  assert.equal(captures[2].held,false);
  assert.equal(JSON.parse(captures[2].rows[0]).name,'Pause');
  assert.equal(JSON.parse(captures[3].rows[0]).name,'Play');
  assert.equal(result.steps[0].heldFrame.sha256,'fixture-only');
});

test('blocked capture keeps requested witness and does not invent observed state',async()=>{
  const {captures,run}=fixture({activate:false});
  const result=await run();
  assert.equal(result.status,'partial');
  const blocked=captures.at(-1);
  assert.equal(blocked.sample.sampleKind,'blocked');
  assert.equal(blocked.sample.recipeStatus,'blocked');
  assert.equal(blocked.sample.witness.name,'Pause');
  assert.deepEqual(blocked.rows,[]);
  assert.equal(result.steps[0].blockedFrame.sha256,'fixture-only');
});
